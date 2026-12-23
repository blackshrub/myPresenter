//! Build machine only. Sign Velopack packages with a dedicated Ed25519 key.
//! Do not put this program, or the key file, in the installation directory.
use base64::{Engine, engine::general_purpose::STANDARD};
use ring::signature::{ED25519, Ed25519KeyPair, KeyPair, UnparsedPublicKey};
use sha2::{Digest, Sha256};
use std::{env, fs, io::Write, path::Path};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args = env::args_os().skip(1).collect::<Vec<_>>();
    let usage = "mypresenter-seal create KEY | public KEY [OUTPUT] | sign KEY PACKAGE.nupkg";
    let key = Path::new(args.get(1).ok_or(usage)?);
    if args[0] == "create" && args.len() == 2 {
        let mut options = fs::OpenOptions::new();
        #[cfg(unix)]
        {
            use std::os::unix::fs::OpenOptionsExt;
            options.mode(0o600);
        }
        let mut seed = [0u8; 32];
        getrandom::fill(&mut seed).map_err(|_| "OS randomness unavailable")?;
        let mut file = options.create_new(true).write(true).open(key)?;
        file.write_all(&seed)?;
        file.sync_all()?;
        return Ok(());
    }
    let meta = key.symlink_metadata()?;
    if !meta.is_file() || meta.len() != 32 {
        return Err("Expected a regular file with a 32-byte signing seed".into());
    }
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        if meta.permissions().mode() & 0o077 != 0 {
            return Err("The update key must be readable by its owner only".into());
        }
    }
    let pair =
        Ed25519KeyPair::from_seed_unchecked(&fs::read(key)?).map_err(|_| "Invalid update key")?;
    match (args[0].to_str(), args.len()) {
        (Some("public"), 2) => println!("{}", STANDARD.encode(pair.public_key())),
        (Some("public"), 3) => {
            fs::File::create_new(&args[2])?.write_all(pair.public_key().as_ref())?;
        }
        (Some("sign"), 3) => {
            let path = Path::new(&args[2]);
            let name = path.file_name().and_then(|f| f.to_str()).ok_or(usage)?;
            if !name.ends_with(".nupkg") || name.contains(['\n', '\r']) {
                return Err(usage.into());
            }
            let mut digest = Sha256::new();
            std::io::copy(&mut fs::File::open(path)?, &mut digest)?;
            let msg = format!("{name}\n{:x}", digest.finalize());
            let sig = pair.sign(msg.as_bytes());
            UnparsedPublicKey::new(&ED25519, pair.public_key())
                .verify(msg.as_bytes(), sig.as_ref())
                .map_err(|_| "Signature verification failed")?;
            let out = path.with_extension("nupkg.sig");
            fs::File::create_new(out)?.write_all(sig.as_ref())?;
        }
        _ => return Err(usage.into()),
    }
    Ok(())
}
