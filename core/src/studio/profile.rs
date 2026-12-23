//! Read the selected local OBS profile without opening OBS, its connection
//! credentials, its stream service or any scene content. No writes or fixes.
use super::{Obs, PARAMS, snap};
use std::path::Path;

fn setting<'a>(ini: &'a str, section: &str, key: &str) -> Option<&'a str> {
    let mut inside = false;
    for line in ini.trim_start_matches('\u{feff}').lines().map(str::trim) {
        if line.starts_with('[') {
            inside = line.strip_prefix('[').and_then(|s| s.strip_suffix(']')) == Some(section);
        } else if inside
            && let Some((k, v)) = line.split_once('=')
            && k.trim() == key
        {
            return Some(v.trim());
        }
    }
    None
}

fn rate(ini: &str) -> Option<(u32, u32)> {
    let video = |key| setting(ini, "Video", key);
    let ratio = match video("FPSType").unwrap_or("0") {
        "0" => {
            let value = video("FPSCommon")?.parse::<f64>().ok()?;
            if !value.is_finite() || !(1.0..=1000.0).contains(&value) {
                return None;
            }
            snap(((value * 1000.0).round() as u32, 1000))
        }
        "1" => (video("FPSInt")?.parse().ok()?, 1),
        "2" => (
            video("FPSNum")?.parse().ok()?,
            video("FPSDen")?.parse().ok()?,
        ),
        _ => return None,
    };
    (ratio.0 > 0 && ratio.1 > 0).then_some(ratio)
}

fn small(path: &Path) -> Option<String> {
    let info = path.symlink_metadata().ok()?;
    if !info.is_file() || info.len() > 512 * 1024 {
        return None;
    }
    std::fs::read_to_string(path).ok()
}

pub(super) fn read(dir: &Path) -> Option<Obs> {
    let selected = ["user.ini", "global.ini"].iter().find_map(|name| {
        let data = small(&dir.join(name))?;
        setting(&data, "Basic", "ProfileDir").map(str::to_owned)
    })?;
    // ProfileDir is one folder name, never a relative path or a network share.
    if selected.is_empty()
        || matches!(selected.as_str(), "." | "..")
        || selected.contains(['/', '\\', ':'])
    {
        return None;
    }
    let folder = dir.join("basic/profiles").join(selected);
    if !folder.symlink_metadata().ok()?.is_dir() {
        return None;
    }
    let ini = small(&folder.join("basic.ini"))?;
    let size = |key| {
        setting(&ini, "Video", key)?
            .parse::<u32>()
            .ok()
            .filter(|&n| n > 0)
    };
    let mut o = Obs {
        fps: rate(&ini)?,
        base: (size("BaseCX")?, size("BaseCY")?),
        output: (size("OutputCX")?, size("OutputCY")?),
        ..Default::default()
    };
    for &(section, key) in PARAMS {
        if let Some(v) = setting(&ini, section, key).filter(|s| s.len() <= 80) {
            o.params.insert(format!("{section}.{key}"), v.into());
        }
    }
    if setting(&ini, "Output", "Mode") == Some("Advanced")
        && let Some(data) = small(&folder.join("streamEncoder.json"))
        && let Ok(values) =
            serde_json::from_str::<serde_json::Value>(data.trim_start_matches('\u{feff}'))
    {
        for key in ["bitrate", "keyint_sec"] {
            if let Some(n) = values[key]
                .as_u64()
                .filter(|&v| v > 0 && v < u32::MAX as u64)
            {
                o.params.insert(format!("Stream.{key}"), n.to_string());
            }
        }
    }
    Some(o)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::studio::{Own, Scan, VmixFormat, check, score};
    use api::pb::{FixState, HealthLevel};
    use std::fs;

    #[test]
    fn reads_active_rate_and_encoder_only_and_never_offers_saved_profile_writes() {
        let dir = std::env::temp_dir().join(format!("mp-obs-profile-{}", std::process::id()));
        let p = dir.join("basic/profiles/Live");
        fs::create_dir_all(&p).unwrap();
        fs::write(dir.join("user.ini"), "[Basic]\nProfileDir=Live\n").unwrap();
        let ini = "[Video]\nFPSType=0\nFPSInt=30\nFPSCommon=60\nBaseCX=1920\nBaseCY=1080\nOutputCX=1920\nOutputCY=1080\n[Output]\nMode=Advanced\n[AdvOut]\nEncoder=obs_nvenc_h264_tex\n[SimpleOutput]\nVBitrate=60000";
        fs::write(p.join("basic.ini"), ini).unwrap();
        fs::write(
            p.join("streamEncoder.json"),
            r#"{"keyint_sec":5,"bitrate":2200}"#,
        )
        .unwrap();
        let o = read(&dir).unwrap();
        assert_eq!(o.fps, (60, 1));
        let mut scan = Scan {
            saved_obs: Some(o),
            own: Own {
                rate: (60000, 1001),
                ..Default::default()
            },
            ..Default::default()
        };
        let (f, _) = check(&scan);
        assert!(f.iter().all(|x| x.fix.is_none() && !x.finding.safe));
        for (key, value) in [
            ("keyframe.obs", "5"),
            ("bitrate.obs", "2200"),
            ("frame_rate.obs_profile", "60"),
        ] {
            assert!(
                f.iter()
                    .any(|x| x.finding.id == key && x.finding.actual == value),
                "{key}"
            );
        }
        scan.own.rate = (60, 1);
        let mut advice: Vec<_> = check(&scan).0.into_iter().map(|f| f.finding).collect();
        assert_eq!(advice.len(), 2);
        assert_eq!(score(&advice), (100, HealthLevel::Ok));
        advice[0].set_state(FixState::Failed);
        assert_eq!(score(&advice).1, HealthLevel::Warning);
        advice[0].critical = true;
        assert_eq!(score(&advice).1, HealthLevel::Critical);

        // A fractional mismatch is still a real issue even with stream advice.
        scan.vmix_format = Some(VmixFormat {
            rate: (60000, 1001),
            ..Default::default()
        });
        scan.own.rate = (60000, 1001);
        let mixed: Vec<_> = check(&scan).0.into_iter().map(|f| f.finding).collect();
        assert!(
            mixed
                .iter()
                .any(|f| f.id == "frame_rate.obs" && f.expected == "59.94")
        );
        assert_eq!(score(&mixed), (85, HealthLevel::Warning));
        scan.vmix_format = None;
        scan.own.rate = (60, 1);
        fs::write(
            p.join("streamEncoder.json"),
            r#"{"keyint_sec":2,"bitrate":17000}"#,
        )
        .unwrap();
        scan.saved_obs = read(&dir);
        assert!(check(&scan).0.is_empty());
        fs::write(p.join("basic.ini"), ini.replace("Advanced", "Simple")).unwrap();
        assert!(!read(&dir).unwrap().params.contains_key("Stream.keyint_sec"));
        assert_eq!(
            rate("[Video]\nFPSType=2\nFPSNum=60000\nFPSDen=1001"),
            Some((60000, 1001))
        );
        assert_eq!(rate("[Video]\nFPSType=1\nFPSInt=30"), Some((30, 1)));
        assert_eq!(rate("[Video]\nFPSType=2\nFPSNum=60\nFPSDen=0"), None);
        fs::write(dir.join("user.ini"), "[Basic]\nProfileDir=../Live").unwrap();
        assert!(read(&dir).is_none());
        fs::remove_dir_all(dir).unwrap();
    }
}
