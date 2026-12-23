//! CPU per 1080p frame of vmx-rs (community Rust VMX1 codec, github.com/MikanseiLaboratory/vmx-rs),
//! on the CPU and with its wgpu path (FDCT and quantisation on the GPU, entropy coding on the CPU),
//! for docs/perf/omt.md. Run from a vmx-rs checkout:
//!   cp vmxrs_cpu_gpu.rs <vmx-rs>/examples/ && cargo run --release --features wgpu \
//!     --example vmxrs_cpu_gpu -- <frames.rgba> <alpha 0|1> <reps>
use std::time::Instant;
use vmx::{Codec, Config, Profile, gpu};

const W: u32 = 1920;
const H: u32 = 1080;

/// Process CPU time (all threads) in ms, from /proc/self/stat (utime + stime, 100 ticks a second).
fn cpu_ms() -> f64 {
    let s = std::fs::read_to_string("/proc/self/stat").unwrap();
    let f: Vec<&str> = s.rsplit_once(')').unwrap().1.split_whitespace().collect();
    (f[11].parse::<f64>().unwrap() + f[12].parse::<f64>().unwrap()) * 10.0
}

fn codec() -> Codec {
    Codec::new(Config { width: W as i32, height: H as i32, profile: Profile::OmtSq, color_space: Default::default() })
        .unwrap()
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let (path, alpha, reps) = (&a[0], a[1] == "1", a[2].parse::<usize>().unwrap());
    let mut frames: Vec<Vec<u8>> = std::fs::read(path)
        .unwrap()
        .chunks_exact((W * H * 4) as usize)
        .map(|f| f.chunks_exact(4).flat_map(|p| [p[2], p[1], p[0], p[3]]).collect()) // RGBA to BGRA
        .collect();
    let n = frames.len();
    while frames.len() < 16 {
        frames.push(frames[frames.len() % n].clone()); // more than the cache holds, as libvmx's bench
    }
    let mut out = vec![0u8; (W * H * 4) as usize];
    let mut c = codec();
    let (t, cpu) = (Instant::now(), cpu_ms());
    let mut bytes = 0;
    for i in 0..reps {
        let f = &frames[i % frames.len()];
        if alpha { c.encode_bgra(f, W as usize * 4) } else { c.encode_bgrx(f, W as usize * 4) }.unwrap();
        bytes += c.save_to(&mut out).unwrap();
    }
    println!(
        "vmx-rs cpu {}: {:.2} ms per frame, {:.2} ms of CPU, {} bytes per frame",
        if alpha { "BGRA" } else { "BGRX" },
        t.elapsed().as_secs_f64() * 1e3 / reps as f64,
        (cpu_ms() - cpu) / reps as f64,
        bytes / reps
    );

    let (_i, adapter, device, queue) = gpu::request_headless_device().expect("GPU");
    println!("adapter: {:?}", adapter.get_info().name);
    // the frames already live on the GPU in the renderer, so uploads are outside the measurement
    let textures: Vec<_> = frames.iter().map(|f| gpu::upload_bgra_texture(&device, &queue, W, H, f)).collect();
    let mut g = codec();
    for (pipelined, label) in [(false, "synchronous"), (true, "pipelined, 2 in flight")] {
        for tex in textures.iter().take(4) {
            g.encode_from_texture_submit(&device, &queue, tex, alpha).unwrap();
            g.encode_submitted_finish(&device).unwrap();
        }
        let (t, cpu) = (Instant::now(), cpu_ms());
        let mut bytes = 0;
        for i in 0..reps {
            g.encode_from_texture_submit(&device, &queue, &textures[i % textures.len()], alpha).unwrap();
            if !pipelined || g.pending_encode_frames() > 1 {
                g.encode_submitted_finish(&device).unwrap();
                bytes += g.save_to(&mut out).unwrap();
            }
        }
        while g.pending_encode_frames() > 0 {
            g.encode_submitted_finish(&device).unwrap();
            bytes += g.save_to(&mut out).unwrap();
        }
        println!(
            "vmx-rs gpu {label} {}: {:.2} ms per frame, {:.2} ms of CPU, {} bytes per frame",
            if alpha { "with alpha" } else { "opaque" },
            t.elapsed().as_secs_f64() * 1e3 / reps as f64,
            (cpu_ms() - cpu) / reps as f64,
            bytes / reps
        );
    }
}
