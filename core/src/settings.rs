//! Per-computer settings: what differs between installations (the API's address and token, where
//! cue sound plays, the backup folder). Kept apart from the library store, which can move between
//! computers. JSON at %LOCALAPPDATA%\myPresenter\settings.json, written with defaults on first run;
//! missing fields take their defaults, so older files keep working.

use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};

#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct Settings {
    pub api: Api,
    pub audio: Audio,
    pub backup: Backup,
    /// This computer's outputs; empty: the library's screens (imported from ProPresenter).
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub screens: Vec<engine::model::Screen>,
    pub auto: Auto,
    pub ndi: Ndi,
    pub operator: Operator,
    /// Written when the core makes the file on a new computer; the first-run setup clears it.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub first_run: bool,
    /// The master clock and every output: "29.97", "30", "59.94" or "60" (vMix's master frame
    /// rate; the church's vMix runs at 30). Empty: the screens' rate, as files before it had it.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub frame_rate: String,
    pub stage: Stage,
    pub studio: Studio,
    pub update: Update,
    /// The library picture standby (F7) shows on screens other than Stage; empty: black.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub standby_picture: String,
    /// Cameras behind the lyrics (core::cameras).
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub cameras: Vec<crate::cameras::Camera>,
    /// MIDI and OSC (core::controllers).
    #[serde(skip_serializing_if = "off")]
    pub controllers: crate::controllers::Controllers,
    /// Kept by Windows (HKCU Run, crate::system), not in the file; the core fills it in.
    #[serde(skip)]
    pub start_at_sign_in: bool,
}

/// Where this copy's updates come from (docs/install/README.md).
#[derive(Serialize, Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct Update {
    /// Empty: the church's update feed built into this copy (core::update::feed). Else a folder (a
    /// USB stick, D:\mypresenter\releases\stable, \\server\share) or another https feed.
    pub source: String,
    /// Empty: the channel this copy was installed from; "beta" for test versions, "stable".
    pub channel: String,
}

/// vMix and OBS for the system health (core::studio). Empty: not checked, the universal default.
/// The OBS password is not here: secrets::obs_password.
#[derive(Serialize, Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct Studio {
    pub obs: StudioObs,
    pub vmix: StudioVmix,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct StudioObs {
    /// The computer that runs OBS ("192.0.2.20" at the church), or empty.
    pub host: String,
    /// obs-websocket's port (OBS's default 4455; the church's OBS uses 4444).
    pub port: u16,
}

impl Default for StudioObs {
    fn default() -> Self {
        StudioObs {
            host: String::new(),
            port: 4455,
        }
    }
}

#[derive(Serialize, Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct StudioVmix {
    /// vMix's web API, "http://127.0.0.1:8088/api" when vMix runs on this computer, or empty.
    pub url: String,
}

/// NDI output on this computer.
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct Ndi {
    /// A screen whose picture does not change sends its last frame every frame, and NDI compresses
    /// each one (about 5 ms of CPU per 1080p screen on the church PC). Off (owner, 2026-12-22): about
    /// once a second, except on a screen that carries sound (docs/perf/gpu-contention.md). Files from
    /// before 0.4.23 hold `still_once_a_second`, written as false by us and never a choice: not read.
    pub still_every_frame: bool,
}

/// The operator's own choices; the core keeps them for the UI.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct Operator {
    /// "en" (the default, owner) or "id".
    pub language: String,
    /// A click on a slide cues it and Space sends it (off: a click goes live, the owner's default).
    pub click_cues: bool,
    /// C, V, B, P, E, T jump to a group in Show (on by default, owner).
    pub jump_letters: bool,
    pub ctrl_tab: bool,
    pub text_percent: u32,
    pub high_contrast: bool,
    pub reduce_motion: bool,
}

impl Default for Operator {
    fn default() -> Self {
        Operator {
            language: "en".into(),
            click_cues: false,
            jump_letters: true,
            ctrl_tab: true,
            text_percent: 100,
            high_contrast: false,
            reduce_motion: false,
        }
    }
}

/// Stage screens on this computer.
#[derive(Serialize, Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct Stage {
    /// The screen a stage layout shows where it names an output this computer does not have (a
    /// screen id); empty: the main audience screen (engine Library::main_screen).
    pub fallback_screen: String,
}

/// The look and stage layouts chosen by what a slide shows (core::show::Kind). On by default; the
/// choices are learned from the library, and these replace them by name.
#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(default)]
pub struct Auto {
    pub on: bool,
    /// kind -> look name
    pub looks: std::collections::BTreeMap<crate::show::Kind, String>,
    /// stage screen id -> kind -> layout name
    pub stage_layouts:
        std::collections::BTreeMap<String, std::collections::BTreeMap<crate::show::Kind, String>>,
}

impl Default for Auto {
    fn default() -> Self {
        Auto {
            on: true,
            looks: Default::default(),
            stage_layouts: Default::default(),
        }
    }
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(default)]
pub struct Api {
    /// Address the API listens on: 127.0.0.1:4710 for this computer only (the default),
    /// 0.0.0.0:4710 for the church network (token required).
    pub listen: String,
    /// Clients on other computers must know it (see AuthChallenge in the API's .proto); clients on
    /// this computer are not asked. Generated on first run.
    pub token: String,
}

impl Default for Api {
    fn default() -> Self {
        Api {
            listen: "127.0.0.1:4710".into(),
            token: String::new(),
        }
    }
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(default)]
pub struct Audio {
    /// Where cue sound plays: "default" (the Windows default output), a device id or part of its
    /// name (the church PC: "Radial"), or "" for nowhere.
    pub output: String,
    /// Device channels (1-based) for left and right.
    pub channels: Vec<usize>,
    /// From the frame clock to hearing it; raise until sound matches the picture on the LED wall.
    pub delay_ms: f64,
    /// Level of everything sent to the device, in dB (0 = as mixed).
    pub gain_db: f32,
    /// Also embed the sound in every NDI screen (off: vMix gets sound from the mixer, not doubled).
    pub ndi: bool,
}

impl Default for Audio {
    fn default() -> Self {
        Audio {
            // A new Mac can be a laptop. Wait for the operator to choose an output.
            output: if cfg!(target_os = "macos") { String::new() } else { "default".into() },
            channels: vec![1, 2],
            delay_ms: 100.0,
            gain_db: 0.0,
            ndi: false,
        }
    }
}

#[derive(Serialize, Deserialize, Clone, Debug)]
#[serde(default)]
pub struct Backup {
    /// Folder for library backups; empty: D:\mypresenter\backups when there is a D: drive (another
    /// disk than the store), else beside the store.
    pub dir: String,
    pub keep: usize,
}

impl Default for Backup {
    fn default() -> Self {
        Backup {
            dir: String::new(),
            keep: 30,
        }
    }
}

/// The local booth store and settings, independent of the installed application.
pub fn data_dir() -> PathBuf {
    #[cfg(unix)]
    if let Some(path) = std::env::var_os("MYPRESENTER_TEST_PROFILE")
        && PathBuf::from(&path).is_absolute()
    {
        return path.into();
    }
    #[cfg(target_os = "macos")]
    {
        std::env::home_dir().expect("home folder").join("Library/Application Support/myPresenter")
    }
    #[cfg(not(target_os = "macos"))]
    std::env::var_os("LOCALAPPDATA")
        .map(|d| PathBuf::from(d).join("myPresenter"))
        .or_else(|| {
            std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share/mypresenter"))
        })
        .unwrap_or_else(|| PathBuf::from("."))
}

fn off(c: &crate::controllers::Controllers) -> bool { *c == Default::default() }

impl Settings {
    /// Reads `path`, or writes the defaults there when it does not exist. A token is generated
    /// (and the file rewritten) when there is none. A damaged file gives way to the settings of the
    /// last start that could read them and stays beside them. Without those it is an error: silently
    /// replacing it would lose the operator's settings.
    pub fn load_or_create(path: &Path) -> Result<Settings, String> {
        let mut s: Settings = match std::fs::read(path) {
            Ok(bytes) => match serde_json::from_slice(&bytes) {
                Ok(s) => {
                    let last = path.with_extension("last.json");
                    if std::fs::read(&last).ok().as_ref() != Some(&bytes)
                        && let Err(e) = crate::backup::atomic(&last, &bytes)
                    {
                        eprintln!("{}: {e}", last.display());
                    }
                    s
                }
                Err(e) => Settings::recover(path).ok_or_else(|| format!("{}: {e}", path.display()))?,
            },
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Settings {
                first_run: true,
                ..Settings::default()
            },
            Err(e) => return Err(format!("{}: {e}", path.display())),
        };
        if s.api.token.is_empty() || !path.exists() {
            if s.api.token.is_empty() {
                s.api.token = api::new_token();
            }
            s.save(path)?;
        }
        Ok(s)
    }

    fn recover(path: &Path) -> Option<Settings> {
        let bytes = std::fs::read(path.with_extension("last.json")).ok()?;
        let s = serde_json::from_slice(&bytes).ok()?;
        std::fs::copy(path, path.with_extension("damaged.json")).ok()?;
        crate::backup::atomic(path, &bytes).ok()?;
        eprintln!("{} is damaged: using the settings of the last start", path.display());
        Some(s)
    }

    /// Writes the file whole or not at all, and on the disk before it replaces the old one: after a
    /// power cut the computer has the old settings or the new ones.
    pub fn save(&self, path: &Path) -> Result<(), String> {
        if let Some(dir) = path.parent() {
            std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        }
        let json = serde_json::to_vec_pretty(self).expect("settings serialize");
        crate::backup::atomic(path, &json).map_err(|e| format!("{}: {e}", path.display()))
    }

    /// The backup folder: the configured one, else D:\mypresenter\backups on a PC with a D: drive,
    /// else beside the store.
    pub fn backup_dir(&self, store: &Path) -> PathBuf {
        if !self.backup.dir.is_empty() {
            return PathBuf::from(&self.backup.dir);
        }
        let d = Path::new("D:\\");
        if cfg!(windows) && d.exists() {
            d.join("mypresenter").join("backups")
        } else {
            store.parent().unwrap_or(Path::new(".")).join("backups")
        }
    }
}

impl Settings {
    /// A look renamed in the library: this computer's automatic choices follow it. True if any did.
    pub fn rename_look(&mut self, from: &str, to: &str) -> bool {
        let mut hit = false;
        for name in self.auto.looks.values_mut().filter(|n| *n == from) {
            *name = to.to_owned();
            hit = true;
        }
        hit
    }

    /// A stage layout renamed in the library: this computer's automatic choices and the layout its
    /// stage screens start on follow it. True if any did.
    pub fn rename_stage_layout(&mut self, from: &str, to: &str) -> bool {
        let mut hit = false;
        let names = self
            .auto
            .stage_layouts
            .values_mut()
            .flat_map(|k| k.values_mut());
        let starts = self
            .screens
            .iter_mut()
            .filter_map(|s| s.stage_layout.as_mut());
        for name in names.chain(starts).filter(|n| *n == from) {
            *name = to.to_owned();
            hit = true;
        }
        hit
    }

    /// As the API sends it; the token only to clients on this computer.
    pub fn to_pb(&self, with_token: bool) -> api::pb::Settings {
        api::pb::Settings {
            api: Some(api::pb::ApiSettings {
                listen: self.api.listen.clone(),
                token: if with_token {
                    self.api.token.clone()
                } else {
                    String::new()
                },
            }),
            audio: Some(api::pb::AudioSettings {
                output: self.audio.output.clone(),
                channels: self.audio.channels.iter().map(|&c| c as u32).collect(),
                delay_ms: self.audio.delay_ms,
                gain_db: self.audio.gain_db,
                ndi: self.audio.ndi,
            }),
            backup: Some(api::pb::BackupSettings {
                dir: self.backup.dir.clone(),
                keep: self.backup.keep as u32,
            }),
            screens: self.screens.iter().map(output_screen).collect(),
            auto: Some(api::pb::AutoSettings {
                on: self.auto.on,
                choices: self
                    .auto
                    .looks
                    .iter()
                    .map(|(k, name)| choice(*k, "", name))
                    .chain(
                        self.auto
                            .stage_layouts
                            .iter()
                            .flat_map(|(screen, by_kind)| {
                                by_kind
                                    .iter()
                                    .map(move |(k, name)| choice(*k, screen, name))
                            }),
                    )
                    .collect(),
            }),
            operator: Some(api::pb::OperatorSettings {
                language: self.operator.language.clone(),
                click_cues: self.operator.click_cues,
                jump_letters: self.operator.jump_letters,
                ctrl_tab: Some(self.operator.ctrl_tab),
                text_percent: Some(self.operator.text_percent),
                high_contrast: Some(self.operator.high_contrast),
                reduce_motion: Some(self.operator.reduce_motion),
            }),
            first_run: self.first_run,
            studio: Some(api::pb::StudioSettings {
                obs_host: self.studio.obs.host.clone(),
                obs_port: self.studio.obs.port.into(),
                vmix_url: self.studio.vmix.url.clone(),
            }),
            update: Some(api::pb::UpdateSettings {
                source: self.update.source.clone(),
                channel: self.update.channel.clone(),
            }),
            start_at_sign_in: self.start_at_sign_in,
            frame_rate: self.rate().to_string(), // empty in the file: the default, 29.97
            standby_picture: Some(self.standby_picture.clone()),
            cameras: Some(api::pb::CameraSettings {
                list: self.cameras.iter().map(|c| api::pb::Camera {
                    id: c.id.clone(), name: c.name.clone(), source: c.source.clone(),
                }).collect(),
            }),
            controllers: Some(api::pb::ControllerSettings {
                midi_device: self.controllers.midi.clone(),
                keys: self.controllers.keys.iter().map(|k| api::pb::ControllerKey { input: k.input.clone(), action: k.action.clone() }).collect(),
                osc: self.controllers.osc,
                osc_port: self.controllers.osc_port.into(),
            }),
        }
    }

    /// The settings a client asks for, checked field by field; the token stays (NewToken changes it).
    pub fn from_pb(&self, s: &api::pb::Settings) -> Result<Settings, String> {
        let (api, audio, backup) = (
            s.api.clone().unwrap_or_default(),
            s.audio.clone().unwrap_or_default(),
            s.backup.clone().unwrap_or_default(),
        );
        api.listen
            .parse::<std::net::SocketAddr>()
            .map_err(|e| format!("api.listen \"{}\": {e}", api.listen))?;
        if audio.channels.is_empty()
            || audio.channels.len() > 2
            || audio.channels.iter().any(|&c| c == 0 || c > 64)
        {
            return Err(format!(
                "audio.channels {:?}: one or two device channels, 1 to 64",
                audio.channels
            ));
        }
        if !(0.0..=2000.0).contains(&audio.delay_ms) {
            return Err(format!("audio.delay_ms {}: 0 to 2000", audio.delay_ms));
        }
        if !(-60.0..=12.0).contains(&audio.gain_db) {
            return Err(format!("audio.gain_db {}: -60 to +12", audio.gain_db));
        }
        if !(1..=1000).contains(&backup.keep) {
            return Err(format!("backup.keep {}: 1 to 1000", backup.keep));
        }
        // a client that does not know `auto` or `operator` leaves them as they are
        let auto = match &s.auto {
            None => self.auto.clone(),
            Some(a) => {
                let mut auto = Auto {
                    on: a.on,
                    ..Default::default()
                };
                for c in &a.choices {
                    let kind = kind_from_pb(c.kind)
                        .ok_or_else(|| format!("auto: kind {} is not a content kind", c.kind))?;
                    let name = c.name.trim();
                    if name.is_empty() {
                        return Err("auto: a choice needs a look or stage layout name".into());
                    }
                    match c.screen_id.trim() {
                        "" => auto.looks.insert(kind, name.to_owned()),
                        screen => auto
                            .stage_layouts
                            .entry(screen.to_owned())
                            .or_default()
                            .insert(kind, name.to_owned()),
                    };
                }
                auto
            }
        };
        let operator = match &s.operator {
            None => self.operator.clone(),
            Some(o) if !matches!(o.language.as_str(), "en" | "id") => {
                return Err(format!("operator.language \"{}\": en or id", o.language));
            }
            Some(o) if !matches!(o.text_percent, None | Some(100 | 115 | 130)) => {
                return Err("operator.text_percent: 100, 115 or 130".into());
            }
            Some(o) => Operator {
                language: o.language.clone(),
                click_cues: o.click_cues,
                jump_letters: o.jump_letters,
                ctrl_tab: o.ctrl_tab.unwrap_or(self.operator.ctrl_tab),
                text_percent: o.text_percent.unwrap_or(self.operator.text_percent),
                high_contrast: o.high_contrast.unwrap_or(self.operator.high_contrast),
                reduce_motion: o.reduce_motion.unwrap_or(self.operator.reduce_motion),
            },
        };
        // absent (a client that does not know it): unchanged
        let studio = s
            .studio
            .clone()
            .unwrap_or_else(|| self.to_pb(false).studio.unwrap_or_default());
        let obs_host = studio.obs_host.trim();
        if obs_host.contains(|c: char| c.is_whitespace() || "/:@?#".contains(c)) {
            return Err(format!(
                "studio.obs_host \"{obs_host}\": a computer name or IP address only"
            ));
        }
        let obs_port = match studio.obs_port {
            0 => 4455,
            p => u16::try_from(p).map_err(|_| format!("studio.obs_port {p}: 1 to 65535"))?,
        };
        // a client that does not know `update` leaves it as it is
        let update = s.update.as_ref().map_or_else(
            || Ok(self.update.clone()),
            |u| {
                let source = u.source.trim();
                let web = source.starts_with("https://") || source.starts_with("http://");
                if web && url::Url::parse(source).map_or(true, |u| u.host_str().is_none()) {
                    return Err(format!("update.source \"{source}\": not a web address"));
                }
                let ok = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-';
                if u.channel.len() > 32 || !u.channel.chars().all(ok) {
                    return Err(format!(
                        "update.channel \"{}\": lowercase letters, digits and -",
                        u.channel
                    ));
                }
                Ok(Update {
                    source: source.to_owned(),
                    channel: u.channel.clone(),
                })
            },
        )?;
        let vmix_url = studio.vmix_url.trim();
        if !vmix_url.is_empty() && !vmix_url.starts_with("http://") {
            return Err(format!(
                "studio.vmix_url \"{vmix_url}\": vMix's web API starts with http://"
            ));
        }
        let standby_picture = s.standby_picture.as_deref().map_or(self.standby_picture.as_str(), str::trim);
        if standby_picture.len() > 4096 || standby_picture.chars().any(char::is_control) {
            return Err("standby_picture: a picture path of the library".into());
        }
        let mut ids = std::collections::HashSet::new();
        for (i, sc) in s.screens.iter().enumerate() {
            let what = format!("screens[{i}] \"{}\"", sc.name);
            if sc.id.trim().is_empty() || !ids.insert(sc.id.as_str()) {
                return Err(format!("{what}: every screen needs its own id"));
            }
            if sc.name.trim().is_empty() {
                return Err(format!("screens[{i}]: a screen needs a name"));
            }
            let output_ok = sc.output == "none"
                || sc
                    .output
                    .strip_prefix("ndi:").or_else(|| sc.output.strip_prefix("omt:"))
                    .is_some_and(|n| !n.trim().is_empty())
                || sc
                    .output
                    .strip_prefix("display:").or_else(|| sc.output.strip_prefix("sdi:"))
                    .is_some_and(|d| !d.trim().is_empty());
            if !output_ok {
                return Err(format!(
                    "{what}: output \"{}\" must be ndi:<name>, omt:<name>, display:<id>, sdi:<card> or none",
                    sc.output
                ));
            }
            if sc.output.starts_with("omt:") && (sc.alpha || sc.width > 3840 || sc.height > 2160) {
                return Err(format!("{what}: OMT requires an opaque output at up to 3840 × 2160"));
            }
            if !(16..=7680).contains(&sc.width) || !(16..=4320).contains(&sc.height) {
                return Err(format!(
                    "{what}: size {} x {} must be 16 to 7680 by 16 to 4320",
                    sc.width, sc.height
                ));
            }
            if !(0.0..=240.0).contains(&sc.fps) {
                return Err(format!("{what}: fps {} must be 0 to 240", sc.fps));
            }
        }
        let cameras = match &s.cameras {
            None => self.cameras.clone(),
            Some(c) if c.list.len() > crate::cameras::MOST => return Err(format!("cameras: at most {}", crate::cameras::MOST)),
            Some(c0) => c0.list.iter().map(|c| {
                let (name, source) = (c.name.trim(), c.source.trim());
                if name.is_empty() || name.chars().count() > 80 || name.chars().any(char::is_control) {
                    return Err("cameras: a camera needs a name of up to 80 characters".to_owned());
                }
                let named = source.split_once(':').is_some_and(|(kind, name)| matches!(kind, "ndi" | "device") && !name.trim().is_empty());
                if !named || source.len() > 1000 || source.chars().any(char::is_control) {
                    return Err(format!("cameras: choose a source for \"{name}\""));
                }
                let id = if c.id.is_empty() { crate::cameras::new_id(source, &c0.list) } else { c.id.clone() };
                if !api::convert::made(&format!("{}{id}", crate::cameras::CAMERA)) { return Err("cameras: invalid id".to_owned()); }
                Ok(crate::cameras::Camera {
                    id, name: name.to_owned(), source: source.to_owned(),
                })
            }).collect::<Result<Vec<_>, _>>()?,
        };
        if cameras.iter().enumerate().any(|(i, c)| cameras[..i].iter().any(|b| b.id == c.id)) {
            return Err("cameras: two cameras have the same id".into());
        }
        let controllers = match &s.controllers {
            None => self.controllers.clone(),
            Some(c) => {
                let keys: Vec<_> = c.keys.iter().map(|k| crate::controllers::Key { input: k.input.clone(), action: k.action.trim().to_owned() }).collect();
                if keys.len() > crate::controllers::MOST { return Err(format!("controllers: at most {} keys", crate::controllers::MOST)); }
                if let Some(key) = keys.iter().find(|k| !crate::controllers::valid(k)) {
                    return Err(format!("controllers: \"{}\" cannot do \"{}\"", key.input, key.action));
                }
                if keys.iter().enumerate().any(|(i, k)| keys[..i].iter().any(|b| b.input == k.input)) {
                    return Err("controllers: one key has two actions".into());
                }
                if c.midi_device.len() > 500 || c.midi_device.chars().any(char::is_control) { return Err("controllers: invalid device".into()); }
                crate::controllers::Controllers {
                    midi: c.midi_device.clone(), keys,
                    osc: c.osc,
                    osc_port: u16::try_from(if c.osc_port == 0 { 9000 } else { c.osc_port }).ok().filter(|p| *p >= 1024)
                        .ok_or("controllers: choose a port from 1024 to 65535")?,
                }
            }
        };
        Ok(Settings {
            cameras,
            controllers,
            api: Api {
                listen: api.listen,
                token: self.api.token.clone(),
            },
            audio: Audio {
                output: audio.output.trim().to_owned(),
                channels: audio.channels.iter().map(|&c| c as usize).collect(),
                delay_ms: audio.delay_ms,
                gain_db: audio.gain_db,
                ndi: audio.ndi,
            },
            backup: Backup {
                dir: backup.dir.trim().to_owned(),
                keep: backup.keep as usize,
            },
            auto,
            ndi: self.ndi.clone(), // not in the API's settings yet: the file's own
            operator,
            first_run: s.first_run,
            stage: self.stage.clone(), // likewise
            studio: Studio {
                obs: StudioObs {
                    host: obs_host.to_owned(),
                    port: obs_port,
                },
                vmix: StudioVmix {
                    url: vmix_url.trim_end_matches('/').to_owned(),
                },
            },
            update,
            standby_picture: standby_picture.to_owned(),
            start_at_sign_in: s.start_at_sign_in,
            frame_rate: match s.frame_rate.trim() {
                "" => self.frame_rate.clone(), // a client that does not know it
                r => r.parse::<crate::rate::FrameRate>()?.to_string(),
            },
            screens: s
                .screens
                .iter()
                .map(|sc| engine::model::Screen {
                    id: sc.id.trim().to_owned(),
                    name: sc.name.trim().to_owned(),
                    stage: sc.stage,
                    output: sc.output.trim().to_owned(),
                    width: sc.width,
                    height: sc.height,
                    fps: sc.fps,
                    premultiplied_alpha: sc.premultiplied_alpha,
                    alpha: sc.alpha || key(sc).is_some(),
                    key: key(sc),
                    stage_layout: (!sc.stage_layout.trim().is_empty())
                        .then(|| sc.stage_layout.trim().to_owned()),
                })
                .collect(),
        })
    }

    /// The audio device to open, if sound should go to one.
    pub fn device_config(&self) -> Option<audio::device::Config> {
        let out = self.audio.output.trim();
        (!out.is_empty() && out != "none").then(|| audio::device::Config {
            device: if out == "default" {
                String::new()
            } else {
                out.to_owned()
            }, // empty: the Windows default output
            map: self
                .audio
                .channels
                .iter()
                .filter_map(|c| c.checked_sub(1))
                .collect(),
            delay: self.audio.delay_ms / 1e3,
            keep_trying: true, // an interface plugged in after the core started still gets the sound
            ..Default::default()
        })
    }

    /// The master frame rate this file asks for: frame_rate, else the first output's rate (what the
    /// system health wrote before frame_rate existed), else 29.97.
    pub fn rate(&self) -> crate::rate::FrameRate {
        use crate::rate::FrameRate;
        self.frame_rate.parse().ok().unwrap_or_else(|| {
            (self.screens.iter().filter(|s| !s.stage))
                .find_map(|s| FrameRate::from_fps(s.fps))
                .unwrap_or_default()
        })
    }
}

/// Only a monitor or SDI output has a key colour: NDI sends real transparency, and nobody keys the stage.
fn key(s: &api::pb::OutputScreen) -> Option<engine::model::KeyColor> {
    if s.stage || !["display:", "sdi:"].iter().any(|kind| s.output.trim().starts_with(kind)) { return None; }
    match s.key() {
        api::pb::KeyColor::Off => None,
        api::pb::KeyColor::Black => Some(engine::model::KeyColor::Black),
        api::pb::KeyColor::Green => Some(engine::model::KeyColor::Green),
    }
}

/// One output as the API sends it.
pub fn output_screen(s: &engine::model::Screen) -> api::pb::OutputScreen {
    api::pb::OutputScreen {
        id: s.id.clone(),
        name: s.name.clone(),
        stage: s.stage,
        output: s.output.clone(),
        width: s.width,
        height: s.height,
        fps: s.fps,
        premultiplied_alpha: s.premultiplied_alpha,
        alpha: s.alpha,
        key: match s.key {
            None => api::pb::KeyColor::Off,
            Some(engine::model::KeyColor::Black) => api::pb::KeyColor::Black,
            Some(engine::model::KeyColor::Green) => api::pb::KeyColor::Green,
        } as i32,
        stage_layout: s.stage_layout.clone().unwrap_or_default(),
    }
}

pub(crate) fn choice(kind: crate::show::Kind, screen_id: &str, name: &str) -> api::pb::KindChoice {
    api::pb::KindChoice {
        kind: kind_to_pb(kind) as i32,
        screen_id: screen_id.to_owned(),
        name: name.to_owned(),
    }
}

pub fn kind_to_pb(k: crate::show::Kind) -> api::pb::ContentKind {
    use crate::show::Kind;
    match k {
        Kind::FullPicture => api::pb::ContentKind::FullPicture,
        Kind::Lyrics => api::pb::ContentKind::Lyrics,
        Kind::Scripture => api::pb::ContentKind::Scripture,
        Kind::Presentation => api::pb::ContentKind::Presentation,
    }
}

fn kind_from_pb(k: i32) -> Option<crate::show::Kind> {
    use crate::show::Kind;
    match api::pb::ContentKind::try_from(k).ok()? {
        api::pb::ContentKind::FullPicture => Some(Kind::FullPicture),
        api::pb::ContentKind::Lyrics => Some(Kind::Lyrics),
        api::pb::ContentKind::Scripture => Some(Kind::Scripture),
        api::pb::ContentKind::Presentation => Some(Kind::Presentation),
        api::pb::ContentKind::Unspecified => None,
    }
}

/// A ProPresenter folder on this computer (Documents\ProPresenter, also under OneDrive) and how many
/// presentations its libraries hold, for the first run's library step.
pub fn find_propresenter() -> Option<(PathBuf, u32)> {
    // macOS protects Documents. Let the operator explicitly choose the source
    // with the file picker instead of prompting for access during startup.
    if cfg!(target_os = "macos") || std::env::var_os("MYPRESENTER_TEST_PROFILE").is_some() {
        return None;
    }
    let home = std::env::var_os("USERPROFILE").or_else(|| std::env::var_os("HOME"))?;
    let home = PathBuf::from(home);
    [
        home.join("Documents"),
        home.join("OneDrive").join("Documents"),
    ]
    .into_iter()
    .map(|d| d.join("ProPresenter"))
    .find(|d| d.join("Libraries").is_dir())
    .map(|d| {
        let pro = |dir: PathBuf| {
            std::fs::read_dir(dir)
                .into_iter()
                .flatten()
                .flatten()
                .filter(|e| e.path().extension().is_some_and(|x| x.eq_ignore_ascii_case("pro")))
                .count()
        };
        let n = std::fs::read_dir(d.join("Libraries"))
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| pro(e.path()))
            .sum::<usize>();
        (d, n as u32)
    })
}

/// The settings part of SetupInfo; [`add_machine`] adds what this computer has.
pub fn setup_info(settings: &Settings, local: bool) -> api::pb::SetupInfo {
    api::pb::SetupInfo {
        settings: Some(settings.to_pb(local)),
        test_library_available: local && crate::update::test_library_feed().is_some(),
        ..Default::default() // the rest come from the core's run (core/src/bin/mypresenter.rs)
    }
}

/// Audio devices and displays: listing them asks the system and can take tens of milliseconds, so
/// the core does it off the frame thread.
pub fn add_machine(info: &mut api::pb::SetupInfo) {
    info.audio_devices = audio::device::devices()
        .unwrap_or_default()
        .into_iter()
        .filter(|d| d.id != "null")
        .map(|d| api::pb::AudioDeviceInfo {
            id: d.id,
            name: d.name,
            channels: d.channels as u32,
            rate: d.rate,
            is_default: d.default,
        })
        .collect();
    info.sdi_cards = crate::sdi::cards().into_iter()
        .map(|c| api::pb::SdiCard { id: c.id, name: c.name, key_and_fill: c.key_and_fill })
        .collect();
    info.displays = display::monitors()
        .into_iter()
        .map(|m| api::pb::DisplayInfo {
            id: m.id,
            name: m.name,
            device: m.device,
            x: m.rect[0],
            y: m.rect[1],
            width: m.rect[2].max(0) as u32,
            height: m.rect[3].max(0) as u32,
            primary: m.primary,
        })
        .collect();
}

#[cfg(test)]
mod tests {
    // First run writes a file with a token; a second run reads the same token; fields missing from
    // an older file take their defaults; a broken file without earlier settings is refused, not overwritten.
    #[test]
    fn first_run_creates_settings_and_keeps_them() {
        let dir = std::env::temp_dir().join(format!("mp-settings-{}", std::process::id()));
        let path = dir.join("settings.json");
        let _ = std::fs::remove_dir_all(&dir);
        let a = super::Settings::load_or_create(&path).unwrap();
        assert_eq!(a.api.token.len(), 24);
        assert!(a.first_run, "a new computer starts the first-run setup");
        let b = super::Settings::load_or_create(&path).unwrap();
        assert_eq!(a.api.token, b.api.token);
        assert!(b.first_run, "until the setup finishes");
        // a monitor output for a video switcher; NDI and the stage never get a key colour
        let mut keyed = b.to_pb(true);
        keyed.screens = ["display:hdmi", "ndi:words", "display:stage"].map(|output| api::pb::OutputScreen {
            id: output.into(), name: output.into(), output: output.into(), stage: output == "display:stage",
            width: 1920, height: 1080, key: api::pb::KeyColor::Green as i32, ..Default::default()
        }).into();
        let screens = b.from_pb(&keyed).unwrap().screens;
        let green = engine::model::KeyColor::Green;
        assert_eq!(screens.iter().map(|s| (s.key, s.alpha)).collect::<Vec<_>>(), [(Some(green), true), (None, false), (None, false)]);
        assert_eq!(super::output_screen(&screens[0]).key(), api::pb::KeyColor::Green);
        // an SDI card sends the lyrics on a colour, or with their key beside them, and keeps that when it is saved again
        for (key, alpha) in [(api::pb::KeyColor::Green, true), (api::pb::KeyColor::Off, true), (api::pb::KeyColor::Off, false)] {
            let mut card = keyed.clone();
            card.screens.truncate(1);
            card.screens[0].output = "sdi:1a2b3c4d".into();
            (card.screens[0].key, card.screens[0].alpha) = (key as i32, alpha);
            let screen = &b.from_pb(&card).unwrap().screens[0];
            assert_eq!((screen.key.is_some(), screen.key_and_fill()), (key == api::pb::KeyColor::Green, alpha && key == api::pb::KeyColor::Off));
            assert_eq!(super::output_screen(screen).key(), key);
            assert_eq!(super::output_screen(screen).alpha, alpha);
        }
        // Saving another setting leaves a monitor that was transparent before as it is, so no output starts again.
        let mut before = b.clone();
        before.screens = vec![engine::model::Screen { key: None, alpha: true, ..screens[0].clone() }];
        assert_eq!(before.from_pb(&before.to_pb(true)).unwrap().screens, before.screens);
        // the operator's choices and the automatic looks: kept when a client leaves them out,
        // checked when it sends them; finishing the setup clears first_run
        let mut asked = b.to_pb(true);
        asked.first_run = false;
        let prefs = asked.operator.as_mut().unwrap();
        assert_eq!((prefs.ctrl_tab, prefs.text_percent), (Some(true), Some(100)));
        prefs.language = "id".into();
        prefs.ctrl_tab = Some(false);
        prefs.text_percent = Some(115);
        prefs.high_contrast = Some(true);
        prefs.reduce_motion = Some(true);
        asked.auto = Some(api::pb::AutoSettings {
            on: false,
            choices: vec![
                super::choice(crate::show::Kind::FullPicture, "", "Layar Penuh"),
                super::choice(crate::show::Kind::FullPicture, "stage", "Full"),
            ],
        });
        let set = b.from_pb(&asked).unwrap();
        assert_eq!(
            (
                set.first_run,
                set.operator.language.as_str(),
                set.auto.on,
                set.auto.stage_layouts["stage"][&crate::show::Kind::FullPicture].as_str()
            ),
            (false, "id", false, "Full")
        );
        assert_eq!(set.to_pb(true).auto, asked.auto);
        set.save(&path).unwrap();
        let reopened = super::Settings::load_or_create(&path).unwrap();
        assert_eq!(reopened.to_pb(true).operator, asked.operator);
        let (mut older, mut odd) = (asked.clone(), asked.clone());
        let prefs = older.operator.as_mut().unwrap();
        prefs.ctrl_tab = None;
        prefs.text_percent = None;
        prefs.high_contrast = None;
        prefs.reduce_motion = None;
        assert_eq!(set.from_pb(&older).unwrap().operator, set.operator);
        odd.operator.as_mut().unwrap().text_percent = Some(0);
        assert!(set.from_pb(&odd).unwrap_err().contains("text_percent"));
        odd = asked.clone();
        (older.auto, older.operator) = (None, None);
        assert_eq!(set.from_pb(&older).unwrap().operator, set.operator);
        odd.operator.as_mut().unwrap().language = "fr".into();
        assert!(set.from_pb(&odd).unwrap_err().contains("en or id"));
        odd = asked.clone();
        odd.auto.as_mut().unwrap().choices[0].kind = 0;
        assert!(set.from_pb(&odd).unwrap_err().contains("content kind"));
        std::fs::write(&path, r#"{"audio": {"output": "Radial"}}"#).unwrap();
        let c = super::Settings::load_or_create(&path).unwrap();
        assert_eq!(
            (
                c.audio.output.as_str(),
                c.audio.channels.as_slice(),
                c.api.listen.as_str()
            ),
            ("Radial", &[1, 2][..], "127.0.0.1:4710")
        );
        assert!(!c.api.token.is_empty());
        // what a client sends is checked; the token never comes from it
        let mut asked = c.to_pb(false);
        asked.audio.as_mut().unwrap().gain_db = 40.0;
        assert!(c.from_pb(&asked).unwrap_err().contains("gain_db"));
        asked.audio.as_mut().unwrap().gain_db = -6.0;
        asked.api.as_mut().unwrap().token = "stolen".into();
        let d = c.from_pb(&asked).unwrap();
        assert_eq!(
            (d.audio.gain_db, d.api.token.as_str()),
            (-6.0, c.api.token.as_str())
        );
        // outputs: each needs its own id and a known output kind; they survive the trip
        let screen = |id: &str, output: &str| api::pb::OutputScreen {
            id: id.into(),
            name: id.into(),
            output: output.into(),
            width: 1920,
            height: 1080,
            ..Default::default()
        };
        asked.screens = vec![
            screen("a", "display:\\\\?\\DISPLAY#X"),
            screen("a", "ndi:Lobby"),
        ];
        assert!(d.from_pb(&asked).unwrap_err().contains("own id"));
        asked.screens = vec![
            screen("a", "display:\\\\?\\DISPLAY#X"),
            screen("b", "hdmi:1"),
        ];
        assert!(d.from_pb(&asked).unwrap_err().contains("ndi:<name>"));
        asked.screens = vec![
            screen("a", "display:\\\\?\\DISPLAY#X"),
            screen("b", "ndi:Lobby"),
        ];
        let e = d.from_pb(&asked).unwrap();
        assert_eq!(
            (e.screens.len(), e.to_pb(false).screens),
            (2, asked.screens.clone())
        );
        // the frame rate: one of the four, kept when a client leaves it out
        let mut rate = e.to_pb(false);
        rate.frame_rate = "59.94".into();
        let f = e.from_pb(&rate).unwrap();
        assert_eq!(
            (f.frame_rate.as_str(), f.rate()),
            ("59.94", crate::rate::FrameRate::Fps59_94)
        );
        rate.frame_rate = String::new();
        assert_eq!(f.from_pb(&rate).unwrap().frame_rate, "59.94");
        let older = super::Settings {
            screens: vec![engine::model::Screen {
                fps: 30.0,
                ..Default::default()
            }],
            ..Default::default()
        };
        assert_eq!(
            older.rate(),
            crate::rate::FrameRate::Fps30,
            "a file from before frame_rate"
        );
        rate.frame_rate = "25".into();
        assert!(
            f.from_pb(&rate)
                .unwrap_err()
                .contains("29.97, 30, 59.94 or 60")
        );
        // ndi is the file's own (not in the API): what a client saves keeps it; off by default
        assert!(!e.ndi.still_every_frame);
        std::fs::write(&path, r#"{"ndi": {"still_once_a_second": false}}"#).unwrap();
        assert!(!super::Settings::load_or_create(&path).unwrap().ndi.still_every_frame, "a file from before");
        std::fs::write(&path, r#"{"ndi": {"still_every_frame": true}}"#).unwrap();
        let f = super::Settings::load_or_create(&path).unwrap();
        assert!(f.from_pb(&f.to_pb(false)).unwrap().ndi.still_every_frame);
        // the studio addresses: checked, port 0 means OBS's default
        asked.studio = Some(api::pb::StudioSettings {
            obs_host: "http://192.0.2.20".into(),
            ..Default::default()
        });
        assert!(e.from_pb(&asked).unwrap_err().contains("obs_host"));
        asked.studio = Some(api::pb::StudioSettings {
            obs_host: " 192.0.2.20 ".into(),
            obs_port: 0,
            vmix_url: "http://127.0.0.1:8088/api/".into(),
        });
        let g = e.from_pb(&asked).unwrap();
        assert_eq!(
            (
                g.studio.obs.host.as_str(),
                g.studio.obs.port,
                g.studio.vmix.url.as_str()
            ),
            ("192.0.2.20", 4455, "http://127.0.0.1:8088/api")
        );
        // updates: a client without `update` keeps it; a web source must be an address
        let mut f = g.clone();
        f.update.source = "E:\\myPresenter".into();
        let mut asked = f.to_pb(true);
        asked.update = None;
        assert_eq!(f.from_pb(&asked).unwrap().update, f.update);
        asked.update = Some(api::pb::UpdateSettings {
            source: "https://".into(),
            ..Default::default()
        });
        assert!(f.from_pb(&asked).unwrap_err().contains("web address"));
        asked.update = Some(api::pb::UpdateSettings {
            source: " D:\\mypresenter\\releases ".into(),
            channel: "Beta!".into(),
            ..Default::default()
        });
        assert!(f.from_pb(&asked).unwrap_err().contains("channel"));
        asked.update.as_mut().unwrap().channel = "beta".into();
        let h = f.from_pb(&asked).unwrap();
        assert_eq!(
            (h.update.source.as_str(), h.update.channel.as_str()),
            ("D:\\mypresenter\\releases", "beta")
        );
        // a power cut can leave an empty file: the last start's settings return, the damaged file stays
        h.save(&path).unwrap();
        let before = super::Settings::load_or_create(&path).unwrap();
        for damage in ["", "{ broken"] {
            std::fs::write(&path, damage).unwrap();
            assert_eq!(super::Settings::load_or_create(&path).unwrap().to_pb(true), before.to_pb(true));
            assert_eq!(std::fs::read_to_string(path.with_extension("damaged.json")).unwrap(), damage);
        }
        std::fs::remove_file(path.with_extension("last.json")).unwrap();
        std::fs::write(&path, "{ broken").unwrap();
        assert!(super::Settings::load_or_create(&path).is_err());
        assert_eq!(std::fs::read_to_string(&path).unwrap(), "{ broken");
        let _ = std::fs::remove_dir_all(&dir);
    }
}
