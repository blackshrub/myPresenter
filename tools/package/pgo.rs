//! Profile the native playback loop, with the exact toolchain, source and link
//! arguments of this build. Do not profile build scripts, dependencies or the signer.
use std::env;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::process::{self, Command};
use std::time::{Duration, Instant};

fn run(command: &mut Command) -> io::Result<()> {
    let status = command.status()?;
    if !status.success() {
        return Err(io::Error::other(format!(
            "{command:?} failed with {status}"
        )));
    }
    Ok(())
}

fn build(flag: &str, path: &Path) -> io::Result<()> {
    run(Command::new("cargo")
        .args([
            "rustc",
            "--locked",
            "--release",
            "--manifest-path",
            "core/Cargo.toml",
            "--bin",
            "mypresenter",
            "--",
        ])
        .args(env::args_os().skip(1))
        .arg(format!("-Cprofile-{flag}={}", path.display())))
}

fn train(dir: &Path, exe: &Path, profdata: &Path) -> io::Result<()> {
    let raw = dir.join("raw");
    fs::create_dir(&raw)?;
    build("generate", &raw)?;
    // Never open a display, NDI sender, real library, audio device or public port.
    // The program saves settings on startup, so it must use its own private copy.
    fs::copy("tools/package/pgo-settings.json", dir.join("settings.json"))?;
    let fixture = env::current_dir()?.join("core/tests/data/church-autolook.json");
    let mut child = Command::new(exe)
        .current_dir(dir)
        .env("LLVM_PROFILE_FILE", raw.join("%m.profraw"))
        .args([
            "--settings",
            "settings.json",
            "--api",
            "127.0.0.1:0",
            "--audio-device",
            "none",
            "--presentation",
            "Fajar Baru",
            "--ui-previews",
            "--seconds",
            "6",
            "--advance",
            "0.4",
            "--library",
        ])
        .arg(fixture)
        .spawn()?;
    let start = Instant::now();
    loop {
        if let Some(status) = child.try_wait()? {
            if !status.success() {
                return Err(io::Error::other(format!(
                    "PGO training failed with {status}"
                )));
            }
            break;
        }
        if start.elapsed() > Duration::from_secs(90) {
            let _ = child.kill();
            child.wait()?;
            return Err(io::Error::other("PGO training timed out"));
        }
        std::thread::sleep(Duration::from_millis(100));
    }
    let profile = dir.join("playback.profdata");
    run(Command::new(profdata)
        .args(["merge", "--failure-mode=any", "-o"])
        .arg(&profile)
        .arg(raw))?;
    build("use", &profile)
}

fn main() -> io::Result<()> {
    let version = Command::new("rustc").arg("-vV").output()?;
    let version = String::from_utf8_lossy(&version.stdout);
    let host = version
        .lines()
        .find_map(|s| s.strip_prefix("host: "))
        .expect("rustc host");
    let sysroot = Command::new("rustc")
        .args(["--print", "sysroot"])
        .output()?;
    let bin = PathBuf::from(String::from_utf8_lossy(&sysroot.stdout).trim())
        .join("lib/rustlib")
        .join(host)
        .join("bin");
    let profdata = bin.join(format!("llvm-profdata{}", env::consts::EXE_SUFFIX));
    if !profdata.is_file() {
        run(Command::new("rustup").args(["component", "add", "llvm-tools-preview"]))?;
    }
    let target =
        env::current_dir()?.join(env::var_os("CARGO_TARGET_DIR").expect("CARGO_TARGET_DIR"));
    let exe = target
        .join("release")
        .join(format!("mypresenter{}", env::consts::EXE_SUFFIX));
    let dir = target.join(format!(
        "pgo-{}-{}",
        process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir(&dir)?;
    let result = train(&dir, &exe, &profdata);
    fs::remove_dir_all(&dir)?;
    result
}
