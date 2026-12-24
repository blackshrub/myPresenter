//! Synthetic GPU load beside the core, standing in for vMix compositing (docs/perf/gpu-contention.md).
//! Each frame draws `--draws` full-screen layers into a 4K target, with the per-pixel work calibrated
//! at start so one frame costs `--ms` of GPU time on an otherwise idle GPU, `--fps` times a second.
//! Hardware video decoding is the workflow's job (FFmpeg D3D11VA), not this program's.
//!
//! Usage: gpu_load [--ms 6] [--draws 12] [--fps 60] [--seconds 600]

use std::time::{Duration, Instant};

const SHADER: &str = r"
struct P { iters: u32, a: u32, b: u32, c: u32 };
@group(0) @binding(0) var<uniform> p: P;
@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {
    let uv = vec2<f32>(f32((i << 1u) & 2u), f32(i & 2u));
    return vec4<f32>(uv * 2.0 - 1.0, 0.0, 1.0);
}
@fragment fn fs(@builtin(position) pos: vec4<f32>) -> @location(0) vec4<f32> {
    var v = pos.xy * 0.001;
    for (var k = 0u; k < p.iters; k++) {
        v = vec2<f32>(sin(v.x * 1.3 + v.y), cos(v.y * 1.7 - v.x));
    }
    return vec4<f32>(v * 0.5 + 0.5, 0.0, 0.02);
}
";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str, default: f64| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1)?.parse().ok())
            .unwrap_or(default)
    };
    let (target_ms, draws, fps, seconds) = (
        opt("--ms", 6.0),
        opt("--draws", 12.0) as u32,
        opt("--fps", 60.0),
        opt("--seconds", 600.0),
    );
    let instance =
        wgpu::Instance::new(wgpu::InstanceDescriptor::new_without_display_handle_from_env());
    let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
        power_preference: wgpu::PowerPreference::HighPerformance,
        ..Default::default()
    }))
    .expect("no GPU adapter");
    let (device, queue) =
        pollster::block_on(adapter.request_device(&Default::default())).expect("GPU device");
    let info = adapter.get_info();
    println!("gpu_load on {} ({:?})", info.name, info.backend);

    let target = device.create_texture(&wgpu::TextureDescriptor {
        label: Some("load target"),
        size: wgpu::Extent3d {
            width: 3840,
            height: 2160,
            depth_or_array_layers: 1,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format: wgpu::TextureFormat::Rgba8Unorm,
        usage: wgpu::TextureUsages::RENDER_ATTACHMENT,
        texture_binding_view_dimension: None, view_formats: &[],
    });
    let view = target.create_view(&Default::default());
    let module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("load"),
        source: wgpu::ShaderSource::Wgsl(SHADER.into()),
    });
    let pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some("load"),
        layout: None,
        vertex: wgpu::VertexState {
            module: &module,
            entry_point: Some("vs"),
            compilation_options: Default::default(),
            buffers: &[],
        },
        primitive: Default::default(),
        depth_stencil: None,
        multisample: Default::default(),
        fragment: Some(wgpu::FragmentState {
            module: &module,
            entry_point: Some("fs"),
            compilation_options: Default::default(),
            targets: &[Some(wgpu::ColorTargetState {
                format: wgpu::TextureFormat::Rgba8Unorm,
                blend: Some(wgpu::BlendState::ALPHA_BLENDING),
                write_mask: wgpu::ColorWrites::ALL,
            })],
        }),
        multiview_mask: None,
        cache: None,
    });
    let params = device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("load params"),
        size: 16,
        usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    });
    let bind = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: None,
        layout: &pipeline.get_bind_group_layout(0),
        entries: &[wgpu::BindGroupEntry {
            binding: 0,
            resource: params.as_entire_binding(),
        }],
    });
    // one frame: `draws` full-screen layers, then wait for the GPU; returns the GPU round trip
    let frame = |iters: Option<u32>| {
        if let Some(i) = iters {
            queue.write_buffer(&params, 0, bytemuck::cast_slice(&[i, 0u32, 0, 0]));
        }
        let t = Instant::now();
        let mut encoder = device.create_command_encoder(&Default::default());
        {
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                ..Default::default()
            });
            pass.set_pipeline(&pipeline);
            pass.set_bind_group(0, &bind, &[]);
            for _ in 0..draws {
                pass.draw(0..3, 0..1);
            }
        }
        queue.submit([encoder.finish()]);
        device
            .poll(wgpu::PollType::wait_indefinitely())
            .expect("GPU poll");
        t.elapsed().as_secs_f64() * 1e3
    };
    let median = |iters: u32| {
        frame(Some(iters));
        let mut v: Vec<f64> = (0..9).map(|_| frame(None)).collect();
        v.sort_by(f64::total_cmp);
        v[4]
    };
    // double until over the target, then bisect
    let (mut lo, mut hi) = (1u32, 2u32);
    while median(hi) < target_ms && hi < 1 << 20 {
        (lo, hi) = (hi, hi * 2);
    }
    while hi - lo > 1.max(lo / 64) {
        let mid = (lo + hi) / 2;
        if median(mid) < target_ms {
            lo = mid
        } else {
            hi = mid
        }
    }
    println!(
        "calibrated: {draws} draws x {lo} iterations = {:.1} ms GPU per frame alone, {fps} fps",
        median(lo)
    );
    frame(Some(lo));

    let start = Instant::now();
    let period = Duration::from_secs_f64(1.0 / fps);
    let (mut n, mut times, mut report) = (0u32, Vec::new(), 10.0);
    while start.elapsed().as_secs_f64() < seconds {
        n += 1;
        times.push(frame(None));
        let due = start + period * n;
        if let Some(left) = due.checked_duration_since(Instant::now()) {
            std::thread::sleep(left);
        }
        let t = start.elapsed().as_secs_f64();
        if t >= report {
            times.sort_by(f64::total_cmp);
            println!(
                "[{t:>5.0} s] gpu_load: {} frames, round trip median {:.1} ms p99 {:.1} ms",
                times.len(),
                times[times.len() / 2],
                times[(times.len() - 1) * 99 / 100]
            );
            times.clear();
            report += 30.0;
        }
    }
}
