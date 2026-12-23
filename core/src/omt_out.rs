//! Optional OMT for opaque outputs. Encoding and network I/O stay off the frame clock.
use crate::ndi_out::{Audio, AudioQueue};
use openmediatransport::{Codec, ColorSpace, Discovery, FrameType, MediaFrame, Sender};
use renderer::{NetworkTexture, ndi::Tally};
use std::time::Instant;
use std::sync::{Arc, Condvar, Mutex};

struct Frame {
    texture: Arc<NetworkTexture>,
    rate: (i32, i32),
    timecode: i64,
}

#[derive(Default)]
struct State {
    frame: Option<Frame>,
    audio: AudioQueue,
    tally: Tally,
    dropped: u64,
    stop: bool,
    #[cfg(test)]
    port: u16,
}

pub struct OmtOut(Arc<(Mutex<State>, Condvar)>);

impl OmtOut {
    pub fn open(name: String) -> Self {
        let inner = Arc::new((Mutex::new(State::default()), Condvar::new()));
        let worker = Arc::clone(&inner);
        std::thread::Builder::new()
            .name("omt-out".into())
            .spawn(move || {
                if let Err(error) = run(&worker, &name) {
                    eprintln!("OMT {name}: {error}");
                }
            })
            .expect("OMT worker");
        Self(inner)
    }

    pub fn send(
        &self,
        texture: Arc<NetworkTexture>,
        rate: (i32, i32),
        timecode: i64,
        audio: Option<Audio>,
    ) {
        let mut s = self.0.0.lock().expect("OMT state");
        if s.frame
            .replace(Frame {
                texture,
                rate,
                timecode,
            })
            .is_some()
        {
            s.dropped += 1;
        }
        if let Some(audio) = audio {
            s.audio.push(audio);
        }
        self.0.1.notify_one();
    }

    pub fn state(&self) -> (Tally, u64, u64) {
        let s = self.0.0.lock().expect("OMT state");
        (s.tally, s.dropped, s.audio.recent_gap(Instant::now()))
    }
}

impl Drop for OmtOut {
    fn drop(&mut self) {
        self.0.0.lock().expect("OMT state").stop = true;
        self.0.1.notify_one();
    }
}

fn run(shared: &(Mutex<State>, Condvar), name: &str) -> Result<(), Box<dyn std::error::Error>> {
    let mut sender = Sender::create(
        name,
        FrameType::VIDEO | FrameType::AUDIO | FrameType::METADATA,
    )?;
    let mut discovery = Discovery::new()?;
    discovery.register(name, sender.port())?;
    #[cfg(test)]
    {
        shared.0.lock().expect("OMT state").port = sender.port();
    }
    sender.enable_audio_output();
    let mut codec = None::<((i32, i32), vmx::Codec)>;
    let mut cached = None::<Arc<NetworkTexture>>;
    let mut bitstream = Vec::new();
    let mut used = 0;
    loop {
        let (frame, (audio, skipped)) = {
            let s = shared.0.lock().expect("OMT state");
            let mut s = shared
                .1
                .wait_while(s, |s| s.frame.is_none() && !s.stop)
                .expect("OMT state");
            if s.stop {
                return Ok(());
            }
            (
                s.frame.take().expect("OMT frame"),
                s.audio.drain(Instant::now()),
            )
        };
        if skipped > 0 {
            eprintln!("OMT output {name}: skipped {skipped} audio samples after a sender stall");
        }
        sender.poll_accept()?;
        sender.poll_peer_metadata()?;
        if sender.video_subscribed() {
            let size = frame.texture.texture.size();
            let (w, h) = (size.width as i32, size.height as i32);
            if codec.as_ref().is_none_or(|(size, _)| *size != (w, h)) {
                let encoder = vmx::Codec::new(vmx::Config {
                    width: w,
                    height: h,
                    profile: vmx::Profile::OmtSq,
                    color_space: vmx::ColorSpace::Bt709,
                })?;
                codec = Some(((w, h), encoder));
                bitstream.resize(w as usize * h as usize * 4, 0);
            }
            if cached
                .as_ref()
                .is_none_or(|prev| !Arc::ptr_eq(prev, &frame.texture))
            {
                let (_, encoder) = codec.as_mut().expect("VMX encoder");
                encoder.set_quality(95);
                encoder.encode_from_texture_opaque(
                    &frame.texture.device,
                    &frame.texture.queue,
                    &frame.texture.texture,
                )?;
                used = encoder.save_to(&mut bitstream)?;
                cached = Some(Arc::clone(&frame.texture));
            }
            sender.send_video(MediaFrame {
                frame_type: FrameType::VIDEO,
                timestamp: frame.timecode,
                codec: Codec::Vmx1 as i32,
                width: w,
                height: h,
                frame_rate_n: frame.rate.0,
                frame_rate_d: frame.rate.1,
                color_space: ColorSpace::Bt709,
                aspect_ratio: w as f32 / h as f32,
                data: bitstream[..used].to_vec(),
                ..MediaFrame::default()
            })?;
        }
        for audio in audio.into_iter().filter(|audio| audio.samples != 0) {
            sender.send_audio(MediaFrame {
                frame_type: FrameType::AUDIO,
                timestamp: audio.timecode,
                codec: Codec::Fpa1 as i32,
                sample_rate: 48_000,
                channels: 2,
                samples_per_channel: audio.samples as i32,
                data: bytemuck::cast_slice(&audio.planar).to_vec(),
                ..MediaFrame::default()
            })?;
        }
        let tally = sender.tally();
        shared.0.lock().expect("OMT state").tally = Tally {
            receivers: sender.connection_count().try_into().unwrap_or(u32::MAX),
            program: tally.program != 0,
            preview: tally.preview != 0,
        };
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    #[ignore = "requires a GPU and an isolated local network"]
    fn a_receiver_reads_the_gpu_picture_and_still_repeats() {
        let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
        let mut renderer = renderer::Renderer::new(font, false);
        let mut image = renderer.output(640, 360);
        renderer.render(
            &mut image,
            &renderer::Scene {
                background: Some(renderer::Fill::Color([1.0, 0.0, 0.0, 1.0])),
                slide_media: &[],
                props: None,
                message: None,
                backdrop: None,
                slide: renderer::SlideState {
                    current: None,
                    previous: None,
                    progress: 1.0,
                    transition: renderer::Transition::Cut,
                },
                column: &[],
            },
        );
        let mut pool = Vec::new();
        let picture = renderer.network_texture(&image, &mut pool).unwrap();
        let out = OmtOut::open("Isolated myPresenter OMT".to_owned());
        let started = std::time::Instant::now();
        let port = loop {
            let port = out.0.0.lock().unwrap().port;
            if port != 0 {
                break port;
            }
            assert!(started.elapsed() < std::time::Duration::from_secs(3));
            std::thread::sleep(std::time::Duration::from_millis(10));
        };
        let session = openmediatransport::ReceiverSession::connect(
            &format!("omt://127.0.0.1:{port}"),
            openmediatransport::ReceiverConfig {
                frame_types: FrameType::VIDEO,
                ..Default::default()
            },
        )
        .unwrap();
        let mut received = 0;
        let mut last = -1;
        for n in 1..60 {
            out.send(Arc::clone(&picture), (30, 1), n * 333333, None);
            if let Some(frame) = session.recv_video_timeout(std::time::Duration::from_millis(48)) {
                assert_eq!((frame.width, frame.height), (640, 360));
                assert!(frame.pixels[2] > 200 && frame.pixels[0] < 30 && frame.pixels[1] < 30);
                assert!(frame.timestamp > last);
                last = frame.timestamp;
                received += 1;
                if received == 3 {
                    break;
                }
            }
        }
        assert_eq!(received, 3);
        session.disconnect();
    }
}
