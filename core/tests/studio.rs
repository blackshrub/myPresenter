//! System health against a fake vMix web API and a fake obs-websocket 5 server: the auth flow, the
//! requests sent (never GetStreamServiceSettings, never a change without approval), each check found
//! and fixed, fixes that wait while on air, undo, and the checks on the real scans of 2026-12-11.

use api::pb::{self, FixState, HealthCheck as Check};
use core::studio::{self, Config, Found, Obs, Own, Scan, Studio};
use serde_json::{Value, json};
use std::collections::HashMap;
use std::io::{BufRead, BufReader, Write};
use std::net::TcpListener;
use std::sync::{Arc, Mutex, mpsc};

// ---------------------------------------------------------------- fake OBS

#[derive(Default)]
struct ObsState {
    password: String,
    fps: (u32, u32),
    streaming: bool,
    recording: bool,
    skipped: u64,
    params: HashMap<String, String>,
    /// (name, settings, active)
    inputs: Vec<(String, Value, bool)>,
    /// Optional loopback from the NDI Preview sender, without hardware.
    preview: Option<(core::diagnostics::Probe, engine::model::Screen)>,
    /// every request type received, in order
    log: Vec<String>,
    /// connections whose password was wrong
    refused: u32,
    /// close the open connection (OBS quit and started again)
    restart: bool,
}

fn fake_obs(state: Arc<Mutex<ObsState>>) -> u16 {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let port = listener.local_addr().unwrap().port();
    std::thread::spawn(move || {
        for stream in listener.incoming().flatten() {
            let state = state.clone();
            std::thread::spawn(move || serve_obs(stream, state));
        }
    });
    port
}

fn serve_obs(stream: std::net::TcpStream, state: Arc<Mutex<ObsState>>) {
    use tungstenite::Message;
    use tungstenite::handshake::server::{Request, Response};
    stream
        .set_read_timeout(Some(std::time::Duration::from_millis(100)))
        .unwrap();
    let mut ws = tungstenite::accept_hdr(stream, |req: &Request, mut resp: Response| {
        let proto = req
            .headers()
            .get("Sec-WebSocket-Protocol")
            .map(|v| v.to_str().unwrap().to_owned());
        assert_eq!(
            proto.as_deref(),
            Some("obswebsocket.json"),
            "the client asks for the JSON protocol"
        );
        resp.headers_mut().insert(
            "Sec-WebSocket-Protocol",
            "obswebsocket.json".parse().unwrap(),
        );
        Ok(resp)
    })
    .unwrap();
    let send = |ws: &mut tungstenite::WebSocket<_>, v: Value| {
        ws.send(Message::text(v.to_string())).unwrap()
    };
    send(
        &mut ws,
        json!({"op": 0, "d": {"obsWebSocketVersion": "5.7.6", "rpcVersion": 1, "authentication": {"challenge": "ch4ll3nge", "salt": "s4lt"}}}),
    );
    let recv =
        |ws: &mut tungstenite::WebSocket<_>, state: &Arc<Mutex<ObsState>>| -> Option<Value> {
            loop {
                if state.lock().unwrap().restart {
                    return None;
                }
                match ws.read() {
                    Ok(Message::Text(t)) => return serde_json::from_str(&t).ok(),
                    Ok(_) => {}
                    Err(tungstenite::Error::Io(e))
                        if e.kind() == std::io::ErrorKind::WouldBlock
                            || e.kind() == std::io::ErrorKind::TimedOut => {}
                    Err(_) => return None,
                }
            }
        };
    let Some(identify) = recv(&mut ws, &state) else {
        return;
    };
    let want = api::auth_response(&state.lock().unwrap().password, "s4lt", "ch4ll3nge");
    assert_eq!(identify["op"], 1);
    if identify["d"]["authentication"] != want.as_str() {
        state.lock().unwrap().refused += 1;
        let _ = ws.close(Some(tungstenite::protocol::CloseFrame {
            code: 4009.into(),
            reason: "Authentication failed.".into(),
        }));
        let _ = ws.flush();
        return;
    }
    send(&mut ws, json!({"op": 2, "d": {"negotiatedRpcVersion": 1}}));
    while let Some(m) = recv(&mut ws, &state) {
        assert_eq!(m["op"], 6);
        let (kind, id, data) = (
            m["d"]["requestType"].as_str().unwrap().to_owned(),
            m["d"]["requestId"].clone(),
            m["d"]["requestData"].clone(),
        );
        let mut s = state.lock().unwrap();
        s.log.push(kind.clone());
        let ok = |d: Value| json!({"op": 7, "d": {"requestType": kind, "requestId": id, "requestStatus": {"result": true, "code": 100}, "responseData": d}});
        let fail = |code: i64, comment: &str| json!({"op": 7, "d": {"requestType": kind, "requestId": id, "requestStatus": {"result": false, "code": code, "comment": comment}}});
        let answer = match kind.as_str() {
            "GetVersion" => ok(json!({"obsVersion": "33.0.3", "obsWebSocketVersion": "5.7.6"})),
            "GetStats" => ok(json!({"cpuUsage": 3.1})),
            "GetVideoSettings" => ok(
                json!({"fpsNumerator": s.fps.0, "fpsDenominator": s.fps.1, "baseWidth": 1920, "baseHeight": 1080, "outputWidth": 1920, "outputHeight": 1080}),
            ),
            "GetCurrentProgramScene" => ok(json!({"currentProgramSceneName": "Sunday"})),
            "GetSceneItemList" if s.preview.is_some() => ok(json!({"sceneItems":[]})),
            "GetSourceScreenshot" if s.preview.is_some() => {
                use base64::{Engine as _, engine::general_purpose::STANDARD};
                let (probe, screen) = s.preview.as_ref().unwrap();
                let pixels = if data["sourceName"] == "Sunday" {
                    vec![75; 640 * 360]
                } else {
                    assert_eq!(data["sourceName"], "Slides");
                    probe.pattern(screen, || true).unwrap().iter().copied().skip(1).step_by(2).collect()
                };
                let mut jpeg = Vec::new();
                jpeg_encoder::Encoder::new(&mut jpeg, 70)
                    .encode(&pixels, 640, 360, jpeg_encoder::ColorType::Luma).unwrap();
                ok(json!({"imageData":format!("data:image/jpeg;base64,{}", STANDARD.encode(jpeg))}))
            }
            "GetStreamStatus" => ok(
                json!({"outputActive": s.streaming, "outputSkippedFrames": s.skipped, "outputTotalFrames": 1000, "outputBytes": 0, "outputCongestion": 0.0}),
            ),
            "GetRecordStatus" => ok(json!({"outputActive": s.recording, "outputPaused":s.recording})),
            "GetProfileParameter" => {
                let k = format!(
                    "{}.{}",
                    data["parameterCategory"].as_str().unwrap(),
                    data["parameterName"].as_str().unwrap()
                );
                ok(json!({"parameterValue": s.params.get(&k), "defaultParameterValue": null}))
            }
            "GetInputList" => ok(
                json!({"inputs": s.inputs.iter().map(|i| json!({"inputName": i.0, "inputKind": "ndi_source"})).collect::<Vec<_>>()}),
            ),
            "GetInputSettings" => ok(
                json!({"inputSettings": s.inputs.iter().find(|i| i.0 == data["inputName"]).unwrap().1, "inputKind": "ndi_source"}),
            ),
            "GetSourceActive" => ok(
                json!({"videoActive": s.inputs.iter().find(|i| i.0 == data["sourceName"]).unwrap().2, "videoShowing": false}),
            ),
            "SetVideoSettings" if s.streaming || s.recording => fail(
                500,
                "Video settings cannot be changed while an output is active.",
            ),
            "SetVideoSettings" => {
                s.fps = (
                    data["fpsNumerator"].as_u64().unwrap() as u32,
                    data["fpsDenominator"].as_u64().unwrap() as u32,
                );
                ok(Value::Null)
            }
            "SetProfileParameter" => {
                let k = format!(
                    "{}.{}",
                    data["parameterCategory"].as_str().unwrap(),
                    data["parameterName"].as_str().unwrap()
                );
                s.params
                    .insert(k, data["parameterValue"].as_str().unwrap().to_owned());
                ok(Value::Null)
            }
            "SetInputSettings" => {
                assert_eq!(data["overlay"], true, "only the given settings change");
                let input = s
                    .inputs
                    .iter_mut()
                    .find(|i| i.0 == data["inputName"])
                    .unwrap();
                for (k, v) in data["inputSettings"].as_object().unwrap() {
                    input.1[k] = v.clone();
                }
                ok(Value::Null)
            }
            _ => fail(204, "Your request type is not valid."),
        };
        drop(s);
        send(&mut ws, answer);
    }
    state.lock().unwrap().restart = false;
}

// ---------------------------------------------------------------- fake vMix

#[derive(Default)]
struct VmixState {
    /// (key, number, title)
    inputs: Vec<(String, u32, String)>,
    active: u32,
    /// every Function call: (function, input, value)
    calls: Vec<(String, String, String)>,
}

fn decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::new();
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%' {
            out.push(u8::from_str_radix(&s[i + 1..i + 3], 16).unwrap());
            i += 3;
        } else {
            out.push(if b[i] == b'+' { b' ' } else { b[i] });
            i += 1;
        }
    }
    String::from_utf8(out).unwrap()
}

fn fake_vmix(state: Arc<Mutex<VmixState>>) -> String {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("http://{}/api", listener.local_addr().unwrap());
    std::thread::spawn(move || {
        for mut stream in listener.incoming().flatten() {
            let mut line = String::new();
            let mut reader = BufReader::new(stream.try_clone().unwrap());
            reader.read_line(&mut line).unwrap();
            loop {
                let mut h = String::new();
                if reader.read_line(&mut h).unwrap() == 0 || h == "\r\n" {
                    break;
                }
            }
            let path = line.split(' ').nth(1).unwrap_or("").to_owned();
            let mut s = state.lock().unwrap();
            let body = if let Some(q) = path.split_once('?').map(|p| p.1) {
                let p: HashMap<String, String> = q
                    .split('&')
                    .filter_map(|kv| kv.split_once('='))
                    .map(|(k, v)| (k.to_owned(), decode(v)))
                    .collect();
                let (f, input, value) = (
                    p["Function"].clone(),
                    p.get("Input").cloned().unwrap_or_default(),
                    p.get("Value").cloned().unwrap_or_default(),
                );
                if f == "NDISelectSourceByName" {
                    s.inputs.iter_mut().find(|i| i.0 == input).unwrap().2 = value.clone();
                }
                s.calls.push((f, input, value));
                "Function completed successfully.".to_owned()
            } else {
                let inputs: String = s
                    .inputs
                    .iter()
                    .map(|(k, n, t)| {
                        format!(
                            r#"<input key="{k}" number="{n}" type="NDI" title="{t}">{t}</input>"#
                        )
                    })
                    .collect();
                format!(
                    "<vmix><version>28.0.0.42</version><edition>4K</edition><streaming>True</streaming><recording>False</recording><inputs>{inputs}</inputs><overlays><overlay number=\"1\" /></overlays><preview>1</preview><active>{}</active></vmix>",
                    s.active
                )
            };
            drop(s);
            let _ = write!(
                stream,
                "HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}",
                body.len()
            );
        }
    });
    url
}

// ---------------------------------------------------------------- the church's setup

fn church() -> Own {
    let lib: engine::model::Library =
        serde_json::from_slice(&std::fs::read("tests/data/church-autolook.json").unwrap()).unwrap();
    Own {
        rate: (30000, 1001),
        host: "BOOTH-PC".into(),
        screens: lib.screens,
        looks: lib.looks,
        library: Default::default(),
    }
}

const BROADCAST: &str = "f0d9b569-1302-47f0-831b-571ff12c1214";
const SCREEN: &str = "cc102f91-68b4-4ada-8d54-650bdd10db15";

fn ids(r: &pb::HealthReport) -> Vec<(String, FixState)> {
    r.findings
        .iter()
        .map(|f| (f.id.clone(), f.state()))
        .collect()
}

fn state_of(r: &pb::HealthReport, id: &str) -> Option<FixState> {
    r.findings.iter().find(|f| f.id == id).map(|f| f.state())
}

fn apply(studio: &mut Studio, ids: &[&str]) -> pb::HealthReport {
    studio.apply(&pb::ApplyFixes {
        ids: ids.iter().map(|s| s.to_string()).collect(),
        all_safe: false,
    });
    studio.report()
}

#[test]
fn a_vmix_approval_and_undo_belong_to_the_reviewed_mixer_and_input() {
    let previous = "BOOTH-PC (booth-pc - VMix)";
    let mixer = |active| {
        let state = Arc::new(Mutex::new(VmixState {
            inputs: vec![("k-screen".into(), 3, previous.into())],
            active,
            ..Default::default()
        }));
        let config = Config {
            vmix: Some(fake_vmix(state.clone())),
            ..Default::default()
        };
        (state, config)
    };
    let (first, a) = mixer(3);
    let (second, b) = mixer(1);
    let id = format!("ndi_source.vmix.{SCREEN}");
    let mut studio = Studio::new(a.clone(), church(), Default::default(), None);
    studio.poll(true);
    assert_eq!(state_of(&apply(&mut studio, &[&id]), &id), Some(FixState::Waiting));

    // Same input ID and title, different mixer. The operator has to approve again.
    studio.set_config(b);
    studio.poll(true);
    assert!(second.lock().unwrap().calls.is_empty());
    assert_eq!(state_of(&studio.report(), &id), Some(FixState::Open));
    second.lock().unwrap().active = 3;
    studio.poll(true);
    assert_eq!(state_of(&apply(&mut studio, &[&id]), &id), Some(FixState::Waiting));
    {
        let mut s = second.lock().unwrap();
        s.active = 1;
        s.inputs[0].0 = "other-input".into();
    }
    studio.poll(false);
    assert!(second.lock().unwrap().calls.is_empty());
    assert_eq!(state_of(&studio.report(), &id), Some(FixState::Open));

    apply(&mut studio, &[&id, &id]);
    assert_eq!(second.lock().unwrap().calls.len(), 1);
    studio.undo(&id).unwrap();
    assert_eq!(second.lock().unwrap().inputs[0].2, previous);

    // An independent change after the poll is already correct. No undo is owed.
    let target = "BOOTH-PC (myPresenter Screen)";
    second.lock().unwrap().inputs[0].2 = target.into();
    apply(&mut studio, &[&id]);
    assert!(studio.undo(&id).is_err());
    second.lock().unwrap().inputs[0].2 = previous.into();
    studio.poll(true);
    apply(&mut studio, &[&id]);
    assert_eq!(state_of(&studio.report(), &id), Some(FixState::Fixed));
    studio.set_config(a);
    studio.poll(true);
    assert!(studio.undo(&id).is_err());
    assert!(first.lock().unwrap().calls.is_empty());
}

#[test]
fn health_finds_fixes_and_checks_again() {
    let obs = Arc::new(Mutex::new(ObsState {
        password: "pa55word".into(),
        fps: (25, 1), // vMix's master is 30
        params: [
            ("Output.Mode", "Simple"),
            ("SimpleOutput.StreamEncoder", "x264"),
            ("SimpleOutput.VBitrate", "2500"),
            ("Audio.SampleRate", "44100"),
            ("Video.ColorFormat", "I444"),
            ("Video.ColorSpace", "601"),
            ("Video.ColorRange", "Full"),
        ]
        .into_iter()
        .map(|(k, v)| (k.to_owned(), v.to_owned()))
        .collect(),
        inputs: vec![
            // ProPresenter's broadcast output, which our Broadcast screen replaces
            (
                "Lirik".into(),
                json!({"ndi_source_name": "BOOTH-PC (booth-pc - NDI 1)"}),
                true,
            ),
            // ours, at the lowest bandwidth, network sync, low latency, full range
            (
                "Lirik 2".into(),
                json!({"ndi_source_name": "BOOTH-PC (myPresenter Broadcast)", "ndi_bw_mode": 1, "ndi_sync": 1, "latency": 1, "yuv_range": 2}),
                true,
            ),
            // a camera: none of our business
            (
                "PTZ 1".into(),
                json!({"ndi_source_name": "PTZ TENGAH (NDI HX3, 192.0.2.11)", "ndi_bw_mode": 1}),
                true,
            ),
        ],
        ..Default::default()
    }));
    let port = fake_obs(obs.clone());
    let vmix = Arc::new(Mutex::new(VmixState {
        inputs: vec![
            (
                "k-screen".into(),
                3,
                "BOOTH-PC (booth-pc - VMix)".into(),
            ),
            ("k-cam".into(), 1, "CAM 1 (NDI HX3)".into()),
        ],
        active: 3, // the lyrics input is on program
        ..Default::default()
    }));
    let vmix_url = fake_vmix(vmix.clone());

    // the core's side: our settings change through its queue
    let (queue, commands) = mpsc::channel::<(api::Command, api::Reply)>();
    let stored = Arc::new(Mutex::new(core::settings::Settings::default()));
    {
        let stored = stored.clone();
        std::thread::spawn(move || {
            for (c, reply) in commands {
                let mut s = stored.lock().unwrap();
                let answer = match c {
                    api::Command::GetSetup { local: true } => {
                        Ok(api::Answer::Setup(pb::SetupInfo {
                            settings: Some(s.to_pb(true)),
                            ..Default::default()
                        }))
                    }
                    api::Command::SetSettings {
                        settings,
                        local: true,
                    } => {
                        *s = s.from_pb(&settings).unwrap();
                        Ok(api::Answer::Setup(pb::SetupInfo {
                            settings: Some(s.to_pb(true)),
                            ..Default::default()
                        }))
                    }
                    other => panic!("the health check sent {other:?}"),
                };
                let _ = reply.send(answer);
            }
        });
    }
    let mut own = church();
    own.screens
        .iter_mut()
        .find(|s| s.id == SCREEN)
        .unwrap()
        .alpha = false; // vMix's lyric key without alpha
    let outputs = studio::Outputs::default();
    *outputs.lock().unwrap() = vec![pb::OutputState {
        screen_id: BROADCAST.into(),
        receivers: 0,
        ..Default::default()
    }];
    // vMix's own settings: its master frame rate (30 fps), size and sound, as on the church PC
    let vmix_settings = std::env::temp_dir().join(format!("mp-vmix-{}.config", std::process::id()));
    std::fs::write(
        &vmix_settings,
        r#"<configuration><userSettings><vMix.My.MySettings>
        <setting name="OutputSize" serializeAs="String"><value>1920x1080</value></setting>
        <setting name="FrameRate" serializeAs="String"><value>333333</value></setting>
        <setting name="SampleRate" serializeAs="String"><value>48000</value></setting>
        </vMix.My.MySettings></userSettings></configuration>"#,
    )
    .unwrap();
    let config = Config {
        obs: Some(("127.0.0.1".into(), port)),
        obs_password: Some("wrong".into()),
        vmix: Some(vmix_url),
        audio_output: String::new(),
        vmix_settings: Some(vmix_settings.clone()),
    };
    let mut studio = Studio::new(config.clone(), own, outputs.clone(), Some(queue));

    // a wrong password: OBS refuses, the finding says so
    studio.poll(true);
    let r = studio.report();
    let unreachable = r
        .findings
        .iter()
        .find(|f| f.id == "unreachable.obs")
        .expect("OBS unreachable");
    assert!(
        unreachable.actual.contains("refused the password"),
        "{}",
        unreachable.actual
    );
    assert_eq!(obs.lock().unwrap().refused, 1);
    assert!(
        obs.lock().unwrap().log.is_empty(),
        "no request before Identified"
    );

    // the right one: everything is read, nothing changed
    studio.set_config(Config {
        obs_password: Some("pa55word".into()),
        ..config
    });
    for _ in 0..3 {
        studio.poll(true);
    }
    let r = studio.report();
    let found: Vec<&str> = r.findings.iter().map(|f| f.id.as_str()).collect();
    let rate = |app| {
        let s = r.sources.iter().find(|s| s.app() == app).unwrap();
        (s.fps_numerator, s.fps_denominator, s.saved_rate, s.render_seconds)
    };
    let streaming = |r: &pb::HealthReport, app| r.sources.iter().find(|s| s.app() == app).unwrap().streaming;
    assert_eq!(streaming(&r, pb::StudioApp::Vmix), Some(true));
    assert_eq!(streaming(&r, pb::StudioApp::Obs), Some(false));
    let scene = r.sources.iter().find(|s| s.app() == pb::StudioApp::Obs).unwrap();
    assert_eq!(scene.program, "Sunday");
    assert_eq!(scene.recording, Some(false));
    assert_eq!(rate(pb::StudioApp::Vmix), (30, 1, true, 0));
    assert_eq!(rate(pb::StudioApp::Obs), (25, 1, false, 0)); // GetStats omitted the counters
    for id in [
        "frame_rate.obs",
        "frame_rate.mypresenter",
        "ndi_bw_mode.obs.Lirik 2",
        "latency.obs.Lirik 2",
        "ndi_sync.obs.Lirik 2",
        "colour.obs.Lirik 2",
        "colour.obs",
        "sample_rate.obs",
        "bitrate.obs",
        "encoder.obs",
        &format!("ndi_source.obs.{BROADCAST}"),
        &format!("ndi_source.vmix.{SCREEN}"),
        &format!("alpha.{SCREEN}"),
        &format!("no_receiver.{BROADCAST}"),
    ] {
        assert!(found.contains(&id), "{id} not found in {found:?}");
    }
    assert!(
        !found.iter().any(|f| f.contains("PTZ")),
        "cameras are not ours: {found:?}"
    );
    assert_eq!(r.level(), pb::HealthLevel::Critical);
    assert_eq!(r.score, 0);
    let bitrate = r.findings.iter().find(|f| f.id == "bitrate.obs").unwrap();
    assert_eq!(
        (
            bitrate.actual.as_str(),
            bitrate.expected.as_str(),
            bitrate.weight,
            bitrate.safe
        ),
        ("2500", "14000", 10, false)
    );
    let encoder = r.findings.iter().find(|f| f.id == "encoder.obs").unwrap();
    assert_eq!(
        (encoder.fix(), encoder.expected.as_str()),
        (pb::FixKind::Manual, "570")
    );
    {
        let s = obs.lock().unwrap();
        assert!(
            s.log.iter().all(|k| studio::READS.contains(&k.as_str())),
            "only reads without approval: {:?}",
            s.log
        );
        assert!(!s.log.iter().any(|k| k == "GetStreamServiceSettings"));
    }
    assert!(
        vmix.lock().unwrap().calls.is_empty(),
        "no vMix function without approval"
    );
    assert!(
        stored.lock().unwrap().screens.is_empty(),
        "no settings change without approval"
    );

    // "apply all safe": the OBS settings and our alpha, never the source switches (cutover is by hand)
    studio.apply(&pb::ApplyFixes {
        ids: vec![],
        all_safe: true,
    });
    let r = studio.report();
    for id in [
        "frame_rate.obs",
        "ndi_bw_mode.obs.Lirik 2",
        "latency.obs.Lirik 2",
        "ndi_sync.obs.Lirik 2",
        "colour.obs.Lirik 2",
        "colour.obs",
    ] {
        assert_eq!(
            state_of(&r, id),
            Some(FixState::Fixed),
            "{id}: {:?}",
            ids(&r)
        );
    }
    assert_eq!(
        state_of(&r, "sample_rate.obs"),
        Some(FixState::Restart),
        "OBS must start again for its sample rate"
    );
    assert_eq!(
        state_of(&r, &format!("alpha.{SCREEN}")),
        Some(FixState::Fixed),
        "our screens apply at once and the check sees it"
    );
    assert_eq!(
        state_of(&r, &format!("ndi_source.obs.{BROADCAST}")),
        Some(FixState::Open)
    );
    assert_eq!(state_of(&r, "bitrate.obs"), Some(FixState::Open));
    {
        let s = obs.lock().unwrap();
        assert_eq!(s.fps, (30, 1), "OBS follows vMix's master");
        assert_eq!(s.params["Video.ColorSpace"], "709");
        assert_eq!(s.inputs[1].1["ndi_bw_mode"], 0);
        assert_eq!(
            s.inputs[0].1["ndi_source_name"], "BOOTH-PC (booth-pc - NDI 1)",
            "not switched by apply all safe"
        );
        assert_eq!(s.inputs[2].1["ndi_bw_mode"], 1, "the camera is left alone");
        let colour = s.log.iter().rposition(|k| k == "SetVideoSettings").unwrap();
        let param = s
            .log
            .iter()
            .rposition(|k| k == "SetProfileParameter")
            .unwrap();
        assert!(
            colour > param,
            "the video reset follows the colour parameters"
        );
    }
    let alpha_screen = stored
        .lock()
        .unwrap()
        .screens
        .iter()
        .find(|s| s.id == SCREEN)
        .map(|s| s.alpha);
    assert_eq!(alpha_screen, Some(true), "our screen sends alpha");
    assert_eq!(
        state_of(&r, "frame_rate.mypresenter"),
        Some(FixState::Open),
        "myPresenter's own rate changes every output: never in apply all safe"
    );
    let r = apply(&mut studio, &["frame_rate.mypresenter"]);
    assert_eq!(
        state_of(&r, "frame_rate.mypresenter"),
        Some(FixState::Fixed),
        "the master clock changes at once: checked again, fixed"
    );
    let rate = stored.lock().unwrap().rate();
    assert_eq!(rate.to_string(), "30", "every output at vMix's 30 fps");
    assert!(
        r.findings
            .iter()
            .filter(|f| f.state() == FixState::Fixed)
            .count()
            >= 6
    );

    // OBS started again: its sample rate counts as fixed
    obs.lock().unwrap().restart = true;
    std::thread::sleep(std::time::Duration::from_millis(300));
    studio.poll(true); // the read fails: the connection was closed
    studio.poll(true); // connects again
    assert_eq!(
        state_of(&studio.report(), "sample_rate.obs"),
        Some(FixState::Fixed),
        "{:?}",
        ids(&studio.report())
    );

    // undo puts the earlier frame rate back; the finding is open again
    studio.undo("frame_rate.obs").unwrap();
    assert_eq!(obs.lock().unwrap().fps, (25, 1));
    assert_eq!(
        state_of(&studio.report(), "frame_rate.obs"),
        Some(FixState::Open)
    );

    // An operator may repurpose a source between the check and the click.
    let source = format!("ndi_source.obs.{BROADCAST}");
    let original = obs.lock().unwrap().inputs[0].1["ndi_source_name"].clone();
    obs.lock().unwrap().inputs[0].1["ndi_source_name"] = json!("Camera");
    apply(&mut studio, &[&source]);
    assert_eq!(obs.lock().unwrap().inputs[0].1["ndi_source_name"], "Camera");
    obs.lock().unwrap().inputs[0].1["ndi_source_name"] = original.clone();
    studio.poll(true);

    // Recording starts after the scan. OBS accepts both writes during recording.
    obs.lock().unwrap().recording = true;
    let r = apply(&mut studio, &[&source, "bitrate.obs"]);
    assert_eq!(state_of(&r, &source), Some(FixState::Waiting));
    assert_eq!(state_of(&r, "bitrate.obs"), Some(FixState::Waiting));
    assert_eq!(obs.lock().unwrap().inputs[0].1["ndi_source_name"], original);
    assert_eq!(obs.lock().unwrap().params["SimpleOutput.VBitrate"], "2500");

    // A change to the reviewed value during recording needs another approval.
    {
        let mut s = obs.lock().unwrap();
        s.params.insert("SimpleOutput.VBitrate".into(), "3000".into());
        s.recording = false;
        s.inputs[0].1["ndi_source_name"] = json!("Camera");
    }
    studio.poll(false);
    assert_eq!(state_of(&studio.report(), "bitrate.obs"), Some(FixState::Open));
    assert_eq!(obs.lock().unwrap().inputs[0].1["ndi_source_name"], "Camera");
    assert_eq!(obs.lock().unwrap().params["SimpleOutput.VBitrate"], "3000");
    obs.lock().unwrap().inputs[0].1["ndi_source_name"] = original;
    studio.poll(true);

    // while OBS streams, an approved fix waits and says why; it runs once the stream ends
    obs.lock().unwrap().streaming = true;
    obs.lock().unwrap().recording = true;
    studio.poll(false);
    assert_eq!(streaming(&studio.report(), pb::StudioApp::Obs), Some(true));
    assert!(studio.report().sources.iter().any(|s| s.recording_paused));
    obs.lock().unwrap().recording = false;
    let r = apply(
        &mut studio,
        &[
            "frame_rate.obs",
            "bitrate.obs",
            &format!("ndi_source.obs.{BROADCAST}"),
        ],
    );
    for id in [
        "frame_rate.obs",
        "bitrate.obs",
        &format!("ndi_source.obs.{BROADCAST}"),
    ] {
        let f = r.findings.iter().find(|f| f.id == id).unwrap();
        assert_eq!(
            (f.state(), f.note.as_str()),
            (FixState::Waiting, "OBS is streaming or recording"),
            "{id}"
        );
    }
    assert_eq!(obs.lock().unwrap().fps, (25, 1));
    studio.poll(false);
    assert_eq!(
        state_of(&studio.report(), "frame_rate.obs"),
        Some(FixState::Waiting)
    );
    obs.lock().unwrap().streaming = false;
    studio.poll(false);
    let r = studio.report();
    for id in [
        "frame_rate.obs",
        "bitrate.obs",
        &format!("ndi_source.obs.{BROADCAST}"),
    ] {
        assert_eq!(
            state_of(&r, id),
            Some(FixState::Fixed),
            "{id}: {:?}",
            ids(&r)
        );
    }
    assert_eq!(obs.lock().unwrap().params["SimpleOutput.VBitrate"], "14000");
    assert_eq!(
        obs.lock().unwrap().inputs[0].1["ndi_source_name"],
        "BOOTH-PC (myPresenter Broadcast)"
    );

    obs.lock().unwrap().recording = true;
    assert!(studio.undo("bitrate.obs").is_err());
    assert_eq!(obs.lock().unwrap().params["SimpleOutput.VBitrate"], "14000");
    obs.lock().unwrap().recording = false;

    // A later scan must not make Undo overwrite the operator's new input or bitrate.
    {
        let mut s = obs.lock().unwrap();
        s.inputs[0].1["ndi_source_name"] = json!("Camera");
        s.params.insert("SimpleOutput.VBitrate".into(), "16000".into());
    }
    studio.poll(true);
    assert!(studio.undo(&source).is_err());
    assert_eq!(obs.lock().unwrap().inputs[0].1["ndi_source_name"], "Camera");
    assert!(studio.undo("bitrate.obs").is_err());
    assert_eq!(obs.lock().unwrap().params["SimpleOutput.VBitrate"], "16000");

    // Only the values written by the fix may be reverted.
    {
        let mut s = obs.lock().unwrap();
        s.inputs[0].1["ndi_source_name"] = json!("BOOTH-PC (myPresenter Broadcast)");
        s.params.insert("SimpleOutput.VBitrate".into(), "14000".into());
    }
    studio.undo(&source).unwrap();
    studio.undo("bitrate.obs").unwrap();
    assert_eq!(obs.lock().unwrap().inputs[0].1["ndi_source_name"], "BOOTH-PC (booth-pc - NDI 1)");
    assert_eq!(obs.lock().unwrap().params["SimpleOutput.VBitrate"], "3000");

    // vMix: the lyrics input is on program, so switching it waits; off air, it runs
    let id = format!("ndi_source.vmix.{SCREEN}");
    // Move the lyrics to program after the scan, before the operator approves.
    vmix.lock().unwrap().active = 1;
    studio.poll(false);
    vmix.lock().unwrap().active = 3;
    let r = apply(&mut studio, &[&id]);
    assert_eq!(state_of(&r, &id), Some(FixState::Waiting));
    assert!(vmix.lock().unwrap().calls.is_empty());
    vmix.lock().unwrap().active = 1;
    studio.poll(false);
    assert_eq!(state_of(&studio.report(), &id), Some(FixState::Fixed));
    assert_eq!(
        vmix.lock().unwrap().calls,
        vec![(
            "NDISelectSourceByName".to_owned(),
            "k-screen".to_owned(),
            "BOOTH-PC (myPresenter Screen)".to_owned()
        )]
    );

    // a manual finding has nothing to run
    let before = obs.lock().unwrap().log.len();
    apply(&mut studio, &["encoder.obs"]);
    let s = obs.lock().unwrap();
    assert!(
        s.log[before..]
            .iter()
            .all(|k| studio::READS.contains(&k.as_str()))
    );
    assert!(
        s.log
            .iter()
            .all(|k| studio::READS.contains(&k.as_str()) || studio::WRITES.contains(&k.as_str())),
        "{:?}",
        s.log
    );
    assert!(!s.log.iter().any(|k| k == "GetStreamServiceSettings"));
}

/// The checks on the real scans of 2026-12-11: OBS 33.0.3 on the streaming PC (obs-scan 48728301027,
/// then obs-set-bitrate 48736674535: 5000 -> 14000 kbit/s, owner-approved), vMix 30.0.0.42 with its
/// web API on and two Blank inputs (studio-scan 48737286759), vMix's master format from its
/// user.config (pc-run 48737493455-and-after: FrameRate 333333 = 30 fps, 1920x1080, 48 kHz), the
/// link (net-check 48728306280), and the church's screens and looks.
#[test]
fn the_real_scan() {
    let ndi = |name: &str, source: &str| studio::NdiSource {
        name: name.into(),
        settings: json!({"ndi_source_name": source, "ndi_fix_alpha_blending": false}),
        active: false,
    };
    let pp = "BOOTH-PC (booth-pc - NDI 1)";
    let obs = Obs {
        version: "33.0.3".into(),
        websocket: "5.7.6".into(),
        fps: (30, 1),
        base: (1920, 1080),
        output: (1920, 1080),
        cpu: 3.1,
        params: [
            ("Output.Mode", "Simple"),
            ("SimpleOutput.StreamEncoder", "nvenc"),
            ("SimpleOutput.VBitrate", "14000"),
            ("AdvOut.Encoder", "obs_nvenc_h264_tex"),
            ("Audio.SampleRate", "48000"),
            ("Video.ColorFormat", "NV12"),
            ("Video.ColorSpace", "709"),
            ("Video.ColorRange", "Partial"),
        ]
        .into_iter()
        .map(|(k, v)| (k.to_owned(), v.to_owned()))
        .collect(),
        ndi: vec![
            studio::NdiSource {
                name: "Audio (NDI)".into(),
                settings: json!({"ndi_source_name": "BROADCAST-AUDIO-MAC.LOCAL (NO SENDER NAME SET [2 channels])", "ndi_bw_mode": 2, "ndi_sync": 1}),
                active: true,
            },
            ndi("NDI™ Source", pp),
            ndi("NDI™ Source 2", pp),
            ndi("NDI™ Source 3", pp),
            ndi("PTZ 1 (PIP 2)", "PTZ TENGAH (NDI HX3, 192.0.2.12)"),
            ndi("NDI™ Source PIP", pp),
            ndi(
                "NDI™ Source 4",
                "BOOTH-PC (NVIDIA GeForce RTX 3080 Ti 2)",
            ),
        ],
        ..Default::default()
    };
    let scan = Scan {
        own: church(),
        obs: Some(Ok(obs)),
        vmix: Some(Ok(studio::parse_vmix(
            r#"<vmix><version>30.0.0.42</version><edition>Pro</edition><preset></preset><inputs><input key="a" number="1" type="Blank" title="Blank">Blank</input><input key="b" number="2" type="Blank" title="Blank">Blank</input></inputs><overlays><overlay number="1" /></overlays><preview>1</preview><active>2</active></vmix>"#,
        )
        .unwrap())),
        vmix_format: Some(studio::VmixFormat {
            rate: (30, 1),
            size: (1920, 1080),
            sample_rate: 48000,
        }),
        link: Some(studio::Link {
            name: "Ethernet".into(),
            mbps: Some(2500),
        }),
        ..Default::default()
    };
    let (found, not_checked) = studio::check(&scan);
    let by = |id: &str| -> &Found {
        found
            .iter()
            .find(|f| f.finding.id == id)
            .unwrap_or_else(|| panic!("{id}"))
    };
    let ids: Vec<&str> = found.iter().map(|f| f.finding.id.as_str()).collect();
    println!("real findings: {ids:?}");
    assert_eq!(found.len(), 2, "{ids:?}");
    // vMix's master is 30: OBS at 30 agrees; myPresenter's 29.97 is the one to change
    let fr = &by("frame_rate.mypresenter").finding;
    assert_eq!(
        (fr.actual.as_str(), fr.expected.as_str(), fr.weight, fr.safe),
        ("29.97", "30", 15, false)
    );
    assert!(!ids.contains(&"frame_rate.obs") && !ids.contains(&"bitrate.obs"));
    let src = &by(&format!("ndi_source.obs.{BROADCAST}")).finding;
    assert_eq!(
        src.subject,
        "NDI™ Source, NDI™ Source 2, NDI™ Source 3, NDI™ Source PIP"
    );
    assert_eq!(
        (src.actual.as_str(), src.expected.as_str(), src.safe),
        (pp, "BOOTH-PC (myPresenter Broadcast)", false)
    );
    let not: Vec<(Check, String)> = not_checked
        .iter()
        .map(|n| (n.kind(), n.expected.clone()))
        .collect();
    assert!(
        not.contains(&(Check::Encoder, "570".into())),
        "NVENC set, unknown whether it works: {not:?}"
    );
    assert!(not.contains(&(Check::Keyframe, "2".into())));
    assert!(
        !not.iter().any(|n| n.0 == Check::FrameRate),
        "vMix's rate is read from its settings"
    );
    let findings: Vec<pb::HealthFinding> = found.iter().map(|f| f.finding.clone()).collect();
    assert_eq!(studio::score(&findings), (75, pb::HealthLevel::Warning));

    // without vMix's settings nothing is judged: OBS at 30 is right while ProPresenter feeds it
    let (found, not_checked) = studio::check(&Scan {
        vmix_format: None,
        ..scan
    });
    assert!(!found.iter().any(|f| f.finding.kind() == Check::FrameRate));
    assert!(not_checked.iter().any(|n| n.kind() == Check::FrameRate));
}

#[test]
fn sender_gaps_count_once_and_only_for_active_screens() {
    let mut scan = Scan { own: church(), ..Default::default() };
    let first = &scan.own.screens[0];
    let second = &scan.own.screens[1];
    let affected = format!("{}, {}", first.name, second.name);
    scan.receivers = vec![
        pb::OutputState { screen_id: first.id.clone(), receivers: 1, recent_audio_gap: 12_837, ..Default::default() },
        pb::OutputState { screen_id: second.id.clone(), program: true, recent_audio_gap: 96, ..Default::default() },
        pb::OutputState { screen_id: BROADCAST.into(), recent_audio_gap: 100_000, ..Default::default() },
    ];
    let gaps = |s: &Scan| studio::check(s).0.into_iter()
        .map(|f| f.finding)
        .filter(|f| f.kind() == Check::OutputAudioGap)
        .collect::<Vec<_>>();
    let findings = gaps(&scan);
    assert_eq!(findings.len(), 1);
    assert_eq!(findings[0].subject, affected);
    assert_eq!(findings[0].actual, "268");
    assert!(!findings[0].critical);
    scan.receivers[0].recent_audio_gap = 0;
    scan.receivers[1].recent_audio_gap = 0;
    assert!(gaps(&scan).is_empty());
    scan.receivers[0].video_overrun_permille = 25;
    scan.receivers[1].video_overrun_permille = 41;
    scan.receivers[2].video_overrun_permille = 600; // no receiver
    let delayed = |s: &Scan| studio::check(s).0.into_iter()
        .map(|f| f.finding)
        .filter(|f| f.kind() == Check::OutputVideoOverrun)
        .collect::<Vec<_>>();
    let video = delayed(&scan);
    assert_eq!(video.len(), 1);
    assert_eq!(video[0].subject, affected);
    assert_eq!(video[0].actual, "4.1");
    assert!(!video[0].critical);
    assert!(gaps(&scan).is_empty());
    for output in &mut scan.receivers {
        output.video_overrun_permille = 0;
    }
    assert!(delayed(&scan).is_empty());
}

#[test]
fn physical_outputs_follow_their_own_window_and_never_disclose_device_paths() {
    let mut scan = Scan::default();
    let mut stage = church().screens.remove(0);
    stage.output = "display:private-monitor-path".into();
    stage.name = "Stage Screen".into();
    let link = pb::DisplayLink {
        screen_id: stage.id.clone(),
        ..Default::default()
    };
    scan.own.screens = vec![stage];
    scan.booth = Some(pb::BoothHealth::default());
    let findings = |scan: &Scan| {
        studio::check(scan)
            .0
            .into_iter()
            .map(|f| f.finding)
            .filter(|f| f.kind() == Check::DisplayUnavailable)
            .collect::<Vec<_>>()
    };
    assert!(findings(&scan).is_empty()); // headless or older booth
    scan.booth.as_mut().unwrap().displays = vec![link.clone()];
    let missing = findings(&scan);
    assert_eq!(missing.len(), 1);
    assert_eq!(missing[0].subject, "Stage Screen");
    assert_eq!(missing[0].actual, "missing");
    assert_eq!(missing[0].fix(), pb::FixKind::Manual);
    assert!(!missing[0].safe);
    assert_eq!(studio::score(&missing), (85, pb::HealthLevel::Warning));
    assert!(
        !serde_json::to_string(&missing)
            .unwrap()
            .contains("private-monitor-path")
    );

    let b = scan.booth.as_mut().unwrap();
    b.displays[0].width = 1024;
    b.displays[0].height = 768;
    assert!(findings(&scan).is_empty());
    scan.booth.as_mut().unwrap().displays[0].window_failed = true;
    assert_eq!(findings(&scan)[0].actual, "window");
    scan.booth.as_mut().unwrap().stale = true;
    assert!(findings(&scan).is_empty());
    scan.booth.as_mut().unwrap().stale = false;
    scan.own.screens[0].output = "ndi:Stage".into();
    assert!(findings(&scan).is_empty());
}

#[test]
fn booth_checks_are_current_actionable_and_count_an_overrun_once() {
    let mut scan = Scan {
        own: church(),
        booth: Some(pb::BoothHealth {
            frame_budget_us: 16_667,
            work_p99_us: 23_100,
            frames: 100,
            audio: pb::AudioSink::Disabled.into(),
            software_videos: 1,
            ..Default::default()
        }),
        ..Default::default()
    };
    let checks = |s: &Scan| studio::check(s).0.into_iter()
        .map(|f| f.finding)
        .filter(|f| matches!(f.kind(), Check::FrameBudget | Check::AudioSink | Check::Renderer
            | Check::Decoder | Check::RenderStalled | Check::OutputVideoOverrun))
        .collect::<Vec<_>>();
    assert!(checks(&scan).is_empty());
    let b = scan.booth.as_mut().unwrap();
    b.frames = 500;
    b.audio = pb::AudioSink::Unavailable.into();
    b.software_renderer = true;
    b.failed_videos = 2;
    let findings = checks(&scan);
    assert_eq!(findings.len(), 4);
    assert_eq!(findings.iter().filter(|f| f.critical).count(), 2);
    assert_eq!(studio::score(&findings), (30, pb::HealthLevel::Critical));
    let budget = findings.iter().find(|f| f.kind() == Check::FrameBudget).unwrap();
    assert_eq!((&budget.actual[..], &budget.expected[..]), ("23.1", "16.7"));
    scan.receivers.push(pb::OutputState {
        screen_id: scan.own.screens[0].id.clone(),
        preview: true,
        video_overrun_permille: 25,
        ..Default::default()
    });
    assert!(!checks(&scan).iter().any(|f| f.kind() == Check::FrameBudget));
    scan.receivers.clear();
    scan.booth.as_mut().unwrap().stale = true;
    let findings = checks(&scan);
    assert_eq!(findings.len(), 1);
    assert_eq!(findings[0].kind(), Check::RenderStalled);
    scan.booth = None;
    assert!(checks(&scan).is_empty());
}

/// Checks that need a stream running for a minute or values no fake gives: straight on a scan.
#[test]
fn checks_on_measured_values() {
    let mut own = church();
    own.screens.retain(|s| s.id == BROADCAST);
    let mut obs = Obs {
        version: "33.0.3".into(),
        fps: (30000, 1001),
        base: (1280, 720),
        output: (1280, 720),
        streaming: true,
        cpu: 41.0,
        params: [
            ("Output.Mode", "Advanced"),
            ("AdvOut.Encoder", "obs_nvenc_h264_tex"),
        ]
        .into_iter()
        .map(|(k, v)| (k.to_owned(), v.to_owned()))
        .collect(),
        ndi: vec![studio::NdiSource {
            name: "Lirik".into(),
            settings: json!({"ndi_source_name": "BOOTH-PC (myPresenter Broadcast)"}),
            active: true,
        }],
        ..Default::default()
    };
    obs.stream.congestion = 0.3;
    let scan = Scan {
        own,
        receivers: vec![pb::OutputState {
            screen_id: BROADCAST.into(),
            receivers: 0,
            ..Default::default()
        }],
        obs: Some(Ok(obs)),
        link: Some(studio::Link {
            name: "Ethernet".into(),
            mbps: Some(100),
        }),
        stream_window: Some((60.0, 45, 1800, 15_000_000)), // 2.5 % skipped, 2 Mbit/s
        device: Some(("Radial USB Pro".into(), 44_100)),
        ..Default::default()
    };
    let (found, _) = studio::check(&scan);
    let by = |id: &str| -> pb::HealthFinding {
        found
            .iter()
            .find(|f| f.finding.id == id)
            .unwrap_or_else(|| panic!("{id}"))
            .finding
            .clone()
    };
    assert_eq!(
        (
            by("skipped_frames.obs").actual,
            by("skipped_frames.obs").critical
        ),
        ("2.5".into(), true)
    );
    assert_eq!(by("congestion.obs").actual, "30");
    assert_eq!(
        by("bitrate.obs").actual,
        "2000",
        "Advanced mode: measured from the stream"
    );
    assert_eq!(by("bitrate.obs").fix(), pb::FixKind::Manual);
    assert!(by("encoder.obs").actual.contains("CPU 41 %"));
    assert_eq!(
        (by("link_speed").actual, by("link_speed").subject),
        ("100".into(), "Ethernet".into())
    );
    assert_eq!(
        by(&format!("resolution.obs.{BROADCAST}")).actual,
        "1280x720"
    );
    assert_eq!(by(&format!("no_receiver.{BROADCAST}")).expected, "Lirik");
    assert_eq!(by("sample_rate.mypresenter").actual, "44100");
    assert!(!found.iter().any(|f| f.finding.id == "frame_rate.obs"));
    let mut scan = scan;
    scan.receivers[0].program = true;
    assert!(!studio::check(&scan).0.iter().any(|f| f.finding.kind() == Check::NoReceiver));
    let mismatch = |scan: &Scan| studio::check(scan).0.into_iter()
        .find(|f| f.finding.id == "frame_rate.obs_input");
    scan.own.rate = (60, 1);
    scan.obs.as_mut().unwrap().as_mut().unwrap().fps = (60000, 1001);
    let rate = mismatch(&scan).unwrap();
    assert_eq!((rate.finding.actual.as_str(), rate.finding.expected.as_str()), ("59.94", "60"));
    assert!(rate.fix.is_none(), "Never change the active LED path automatically");
    scan.obs.as_mut().unwrap().as_mut().unwrap().ndi[0].active = false;
    assert!(mismatch(&scan).is_none());
    let input = &mut scan.obs.as_mut().unwrap().as_mut().unwrap().ndi[0];
    input.active = true;
    input.settings = json!({"ndi_source_name": "OTHER (myPresenter Broadcast)"});
    assert!(mismatch(&scan).is_none());
}

#[test]
fn preview_frames_round_trip_only_off_air_and_program_is_private() {
    let probe = core::diagnostics::Probe::default();
    probe.publish(pb::BoothHealth { frame_budget_us: 33333, ..Default::default() });
    let screen = engine::model::Screen {
        id: "main".into(), name: "Screen".into(), output: "ndi:main".into(),
        width: 640, height: 360, ..Default::default()
    };
    let obs = Arc::new(Mutex::new(ObsState {
        password: "demo".into(), fps: (30,1),
        inputs: vec![("Slides".into(), json!({"ndi_source_name":"BOOTH (myPresenter Screen)"}), true)],
        preview: Some((probe.clone(), screen.clone())),
        ..Default::default()
    }));
    let config = Config {
        obs: Some(("127.0.0.1".into(), fake_obs(obs.clone()))),
        obs_password: Some("demo".into()), ..Default::default()
    };
    let own = Own { rate:(30,1), host:"BOOTH".into(), screens:vec![screen.clone()], ..Default::default() };
    let outputs = studio::Outputs::default();
    outputs.lock().unwrap().push(pb::OutputState {
        screen_id: "main".into(), preview:true, receivers:1, last_video_ms:Some(10),
        ..Default::default()
    });
    let firewall = Arc::new(std::sync::atomic::AtomicBool::new(true)); // the rule exists
    let tx = studio::spawn(config, own, outputs, probe.clone(), firewall, None, mpsc::channel().0);
    let check = |test:bool, program_return:bool| {
        let (reply, response) = api::reply_channel();
        tx.send(if test {
            studio::Msg::TestSignal {screen_id:"main".into(), reply}
        } else {
            studio::Msg::Get {recheck:false, program_return, reply}
        }).unwrap();
        response.blocking_recv().unwrap().map(|answer| {
            let api::Answer::Health(r) = answer else { panic!("expected a health report") };
            r.sources.into_iter().find(|s| s.app() == pb::StudioApp::Obs).unwrap()
        })
    };
    let before = check(false,false).unwrap();
    assert!(before.return_jpeg.is_empty());
    assert!(before.paths[0].can_test, "{before:?}");
    let result = check(true,false).unwrap();
    assert!(result.paths[0].pattern_at_ms > 0);
    assert!(probe.pattern(&screen,||true).is_none());
    probe.set_live(true);
    assert!(check(true,false).is_err());
    assert!(check(false,true).unwrap().return_jpeg.starts_with(&[0xff,0xd8]));
    assert!(check(false,false).unwrap().return_jpeg.is_empty());
    let state = obs.lock().unwrap();
    assert_eq!(state.log.iter().filter(|s| *s=="GetSourceScreenshot").count(),3);
    assert!(state.log.iter().all(|s| s.starts_with("Get")));
}
