//! Physical monitor outputs: a swapchain per output window. Mailbox where the driver offers it
//! (never waits for vblank, so the frame clock is never held), else Fifo with one frame queued.
//! Not Immediate: tearing shows on a projector.

use crate::{Output, Renderer};
#[cfg(not(target_os = "macos"))]
use wgpu::rwh::{RawDisplayHandle, RawWindowHandle as WindowHandle, WindowsDisplayHandle};
// The core's AppKit thread owns the layer for the lifetime of this swapchain.
#[cfg(target_os = "macos")]
type WindowHandle = *mut std::ffi::c_void;

pub struct Display {
    window: WindowHandle,
    surface: wgpu::Surface<'static>,
    config: wgpu::SurfaceConfiguration,
    view_format: wgpu::TextureFormat,
    layout: wgpu::BindGroupLayout,
    pipeline: wgpu::RenderPipeline,
    /// Bind group for the output last shown, and that output's texture.
    bind: Option<(wgpu::Texture, wgpu::BindGroup)>,
    /// Frames not shown because the swapchain had no image ready (timeout, occluded, lost).
    pub skipped: u64,
}

impl Display {
    pub fn present_mode(&self) -> wgpu::PresentMode {
        self.config.present_mode
    }
}

impl Renderer {
    /// A swapchain on `window`, `width` x `height` pixels.
    ///
    /// # Safety
    /// The window must stay alive as long as the returned Display.
    pub unsafe fn display(
        &self,
        window: WindowHandle,
        width: u32,
        height: u32,
    ) -> Result<Display, String> {
        // SAFETY: the caller keeps the window alive.
        let surface = unsafe { self.surface(window) }?;
        let caps = surface.get_capabilities(&self.adapter);
        let mut config = surface
            .get_default_config(&self.adapter, width, height)
            .ok_or("this GPU cannot present to the window")?;
        config.present_mode = if caps.present_modes.contains(&wgpu::PresentMode::Mailbox) {
            wgpu::PresentMode::Mailbox
        } else {
            wgpu::PresentMode::Fifo
        };
        config.alpha_mode = if caps.alpha_modes.contains(&wgpu::CompositeAlphaMode::Opaque) {
            wgpu::CompositeAlphaMode::Opaque
        } else {
            caps.alpha_modes[0]
        };
        config.desired_maximum_frame_latency = 1;
        let view_format = config.format.add_srgb_suffix();
        if view_format != config.format {
            config.view_formats = vec![view_format];
        }
        surface.configure(&self.device, &config);

        let layout = self
            .device
            .create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
                label: Some("blit"),
                entries: &[
                    wgpu::BindGroupLayoutEntry {
                        binding: 0,
                        visibility: wgpu::ShaderStages::FRAGMENT,
                        ty: wgpu::BindingType::Texture {
                            sample_type: wgpu::TextureSampleType::Float { filterable: true },
                            view_dimension: wgpu::TextureViewDimension::D2,
                            multisampled: false,
                        },
                        count: None,
                    },
                    wgpu::BindGroupLayoutEntry {
                        binding: 1,
                        visibility: wgpu::ShaderStages::FRAGMENT,
                        ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                        count: None,
                    },
                ],
            });
        let module = self
            .device
            .create_shader_module(wgpu::include_wgsl!("blit.wgsl"));
        let pipeline_layout = self
            .device
            .create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                label: Some("blit"),
                bind_group_layouts: &[Some(&layout)],
                immediate_size: 0,
            });
        let pipeline = self
            .device
            .create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some("blit"),
                layout: Some(&pipeline_layout),
                vertex: wgpu::VertexState {
                    module: &module,
                    entry_point: Some("vs"),
                    compilation_options: Default::default(),
                    buffers: &[],
                },
                fragment: Some(wgpu::FragmentState {
                    module: &module,
                    entry_point: Some("fs"),
                    compilation_options: Default::default(),
                    targets: &[Some(wgpu::ColorTargetState {
                        format: view_format,
                        blend: Some(wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING),
                        write_mask: wgpu::ColorWrites::ALL,
                    })],
                }),
                primitive: Default::default(),
                depth_stencil: None,
                multisample: Default::default(),
                multiview_mask: None,
                cache: None,
            });
        Ok(Display {
            window,
            surface,
            config,
            view_format,
            layout,
            pipeline,
            bind: None,
            skipped: 0,
        })
    }

    unsafe fn surface(&self, window: WindowHandle) -> Result<wgpu::Surface<'static>, String> {
        #[cfg(target_os = "macos")]
        let target = wgpu::SurfaceTargetUnsafe::CoreAnimationLayer(window);
        #[cfg(not(target_os = "macos"))]
        let target = wgpu::SurfaceTargetUnsafe::RawHandle {
            raw_display_handle: matches!(window, WindowHandle::Win32(_))
                .then(|| RawDisplayHandle::Windows(WindowsDisplayHandle::new())),
            raw_window_handle: window,
        };
        // SAFETY: forwarded from display().
        unsafe { self.instance.create_surface_unsafe(target) }.map_err(|e| e.to_string())
    }

    /// After the window changed size (display settings changed).
    pub fn resize_display(&self, d: &mut Display, width: u32, height: u32) {
        if (d.config.width, d.config.height) != (width, height) && width > 0 && height > 0 {
            d.config.width = width;
            d.config.height = height;
            d.surface.configure(&self.device, &d.config);
        }
    }

    /// Shows `out` on the display, scaled to its size, with `behind` (sRGB) where it is transparent.
    /// Skips the frame when no image is ready.
    pub fn present(&self, d: &mut Display, out: &Output, behind: [u8; 3]) -> bool {
        let frame = match d.surface.get_current_texture() {
            wgpu::CurrentSurfaceTexture::Success(f) => f,
            wgpu::CurrentSurfaceTexture::Suboptimal(f) => {
                // wgpu cannot reconfigure with a live SurfaceTexture.
                drop(f);
                d.surface.configure(&self.device, &d.config);
                d.skipped += 1;
                return false;
            }
            wgpu::CurrentSurfaceTexture::Outdated => {
                d.surface.configure(&self.device, &d.config);
                d.skipped += 1;
                return false;
            }
            wgpu::CurrentSurfaceTexture::Lost => {
                // SAFETY: same window as when the Display was made, still alive per display()'s contract.
                if let Ok(s) = unsafe { self.surface(d.window) } {
                    s.configure(&self.device, &d.config);
                    d.surface = s;
                }
                d.skipped += 1;
                return false;
            }
            _ => {
                d.skipped += 1; // timeout, occluded or a validation error: try again next frame
                return false;
            }
        };
        if d.bind.as_ref().is_none_or(|(t, _)| t != &out.target) {
            let view = out.target.create_view(&Default::default());
            let bind = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("blit"),
                layout: &d.layout,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: wgpu::BindingResource::TextureView(&view),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: wgpu::BindingResource::Sampler(&self.sampler),
                    },
                ],
            });
            d.bind = Some((out.target.clone(), bind));
        }
        let view = frame.texture.create_view(&wgpu::TextureViewDescriptor {
            format: Some(d.view_format),
            ..Default::default()
        });
        let mut encoder = self.device.create_command_encoder(&Default::default());
        {
            let mut pass = encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("blit"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &view,
                    depth_slice: None,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color {
                            r: linear(behind[0]), g: linear(behind[1]), b: linear(behind[2]), a: 1.0,
                        }),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                ..Default::default()
            });
            pass.set_pipeline(&d.pipeline);
            pass.set_bind_group(0, &d.bind.as_ref().expect("blit bind group").1, &[]);
            pass.draw(0..3, 0..1);
        }
        self.queue.submit([encoder.finish()]);
        self.queue.present(frame);
        true
    }
}

fn linear(srgb: u8) -> f64 {
    let v = f64::from(srgb) / 255.0;
    if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
}
