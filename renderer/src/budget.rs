//! Soft limits for reusable artwork. Driver calls stay off the output thread.
use super::{Element, Fill, MediaId, Output, Renderer, Scene, Slide};
use std::collections::HashSet;
use std::sync::{Arc, atomic::{AtomicU32, Ordering}, mpsc};
use std::time::Duration;

const MIB: u64 = 1 << 20;
const STEP: u64 = 48 * MIB;
const DEFAULT: u32 = 24; // 768 MiB of images + 384 MiB of composited layers

#[derive(Clone, Copy, Debug)]
pub struct CacheBudget {
    pub image_bytes: u64,
    pub layer_bytes: u64,
}

#[derive(Clone, Copy, Debug)]
struct Memory {
    budget: u64,
    usage: u64,
}

impl Memory {
    fn target(self) -> u32 {
        // Leave most of the application's allowance to live output, decoders,
        // staging and the rest of the desktop. Never grow to fill spare VRAM.
        let free = self.budget.saturating_sub(self.usage);
        ((self.budget / 4).min(free / 2) / STEP).clamp(4, 48) as u32
    }
}

#[derive(Default)]
struct Policy {
    current: u32,
    recovery: u8,
}

impl Policy {
    fn sample(&mut self, m: Memory) -> u32 {
        let target = m.target();
        // Shed cold textures promptly. Recover only after sustained headroom,
        // so a driver returning a just-freed allocation cannot trigger a refill.
        if self.current == 0 || target < self.current {
            self.current = target;
            self.recovery = 0;
        } else if target >= self.current + (self.current / 4).max(2) {
            self.recovery += 1;
            if self.recovery == 3 {
                self.current = target;
                self.recovery = 0;
            }
        } else {
            self.recovery = 0;
        }
        self.current
    }
}

fn read_memory(adapter: &wgpu::Adapter) -> Option<Memory> {
    #[cfg(windows)]
    // SAFETY: borrow the selected adapter only for the driver query.
    if let Some(dx) = unsafe { adapter.as_hal::<wgpu::hal::api::Dx12>() } {
        use windows::Win32::Graphics::Dxgi::DXGI_MEMORY_SEGMENT_GROUP_LOCAL;
        let m = dx.raw_adapter().query_video_memory_info(DXGI_MEMORY_SEGMENT_GROUP_LOCAL).ok()?;
        return (m.Budget > 0).then_some(Memory { budget: m.Budget, usage: m.CurrentUsage });
    }

    #[cfg(any(windows, target_os = "linux"))]
    // SAFETY: the guard owns the borrow of the instance and physical device
    // throughout this read-only query. Check both entry point and extension.
    if let Some(vk) = unsafe { adapter.as_hal::<wgpu::hal::api::Vulkan>() } {
        use ash::vk;
        let instance = vk.shared_instance();
        if instance.instance_api_version() < vk::API_VERSION_1_1
            || !vk.physical_device_capabilities().supports_extension(ash::ext::memory_budget::NAME)
        {
            return None;
        }
        let mut budget = vk::PhysicalDeviceMemoryBudgetPropertiesEXT::default();
        let mut props = vk::PhysicalDeviceMemoryProperties2::default().push_next(&mut budget);
        unsafe {
            instance.raw_instance().get_physical_device_memory_properties2(vk.raw_physical_device(), &mut props);
        }
        // Do not add system RAM or a smaller host-visible BAR heap to VRAM.
        let memory = props.memory_properties;
        let (i, heap) = memory.memory_heaps[..memory.memory_heap_count as usize].iter().enumerate()
            .filter(|(_, heap)| heap.flags.contains(vk::MemoryHeapFlags::DEVICE_LOCAL))
            .max_by_key(|(_, heap)| heap.size)?;
        let total = budget.heap_budget[i].min(heap.size);
        return (total > 0).then_some(Memory { budget: total, usage: budget.heap_usage[i] });
    }
    let _ = adapter;
    None
}

type Key = (u64, u32, u32);

#[derive(Default)]
struct Pins {
    images: HashSet<MediaId>,
    layers: HashSet<Key>,
}

impl Pins {
    fn clear(&mut self) {
        self.images.clear();
        self.layers.clear();
    }

    fn slide(&mut self, slide: &Slide, w: u32, h: u32) {
        if !self.layers.insert((slide.id, w, h)) { return; }
        for element in &slide.elements {
            match element {
                Element::Image { media, .. } | Element::Watermark { media, .. } => { self.images.insert(*media); }
                Element::Layer { slide, size, .. } => self.slide(slide, size[0], size[1]),
                _ => {}
            }
        }
    }
}

#[derive(Default)]
pub(super) struct Cache {
    // Zero also means that this renderer has no monitor (editor, tools).
    limit: Arc<AtomicU32>,
    monitor: Option<(mpsc::Sender<()>, std::thread::JoinHandle<()>)>,
    live: Pins,
    next: Pins,
}

impl Renderer {
    /// Start once for the booth. A worker retains only the selected adapter
    /// between queries and exits when this renderer is dropped.
    pub fn monitor_cache_budget(&mut self) {
        if self.cache.limit.load(Ordering::Relaxed) != 0 { return; }
        self.cache.limit.store(DEFAULT, Ordering::Relaxed);
        if self.software_renderer() { return; }
        let adapter = self.adapter.clone();
        let limit = self.cache.limit.clone();
        let (stop, stopped) = mpsc::channel();
        let worker = std::thread::Builder::new().name("GPU memory".into()).spawn(move || {
            let mut policy = Policy::default();
            while let Some(m) = read_memory(&adapter) {
                limit.store(policy.sample(m), Ordering::Relaxed);
                if stopped.recv_timeout(Duration::from_secs(2)) != Err(mpsc::RecvTimeoutError::Timeout) {
                    break;
                }
            }
        });
        self.cache.monitor = worker.ok().map(|thread| (stop, thread));
    }

    pub(super) fn stop_cache_monitor(&mut self) {
        if let Some((stop, worker)) = self.cache.monitor.take() {
            let _ = stop.send(());
            let _ = worker.join();
        }
    }

    pub fn cache_budget(&self) -> CacheBudget {
        let steps = self.cache.limit.load(Ordering::Relaxed);
        let layers = u64::from(if steps == 0 { DEFAULT } else { steps }) * STEP / 3;
        CacheBudget { image_bytes: layers * 2, layer_bytes: layers }
    }

    pub fn begin_cache_frame(&mut self) {
        self.cache.live.clear();
    }

    /// Include held frames even when their output texture needs no redraw.
    pub fn protect_scene(&mut self, out: &Output, scene: &Scene) {
        let pins = &mut self.cache.live;
        for slide in [scene.slide.current, scene.slide.previous, scene.props, scene.message].into_iter().flatten() {
            pins.slide(slide, out.width, out.height);
        }
        for verse in scene.column { pins.slide(&verse.slide, out.width, out.height); }
        pins.images.extend(scene.slide_media.iter().map(|m| m.0));
        match scene.background {
            Some(Fill::Media(id) | Fill::Living(id, _)) => { pins.images.insert(id); }
            Some(Fill::Blend(a, b, ..)) => pins.images.extend([a, b]),
            _ => {}
        }
    }

    pub fn clear_preload_pins(&mut self) {
        self.cache.next.clear();
    }

    pub(super) fn protect_preload(&mut self, out: &Output, slide: &Slide) {
        if self.cache.limit.load(Ordering::Relaxed) != 0 {
            self.cache.next.slide(slide, out.width, out.height);
        }
    }

    // A cue awaiting this decode cannot name its image ID until the next frame.
    pub(super) fn protect_upload(&mut self, id: MediaId) {
        if self.cache.limit.load(Ordering::Relaxed) != 0 {
            self.cache.live.images.insert(id);
        }
    }

    pub fn image_in_use(&self, id: MediaId) -> bool {
        self.cache.live.images.contains(&id) || self.cache.next.images.contains(&id)
    }

    pub(super) fn make_layer_room(&mut self, width: u32, height: u32) {
        self.trim_layers(u64::from(width) * u64::from(height) * 4, 1);
    }

    /// Also called during slack on a held frame, so pressure relief never
    /// requires a new slide. Release only one extra cold layer per tick.
    pub fn trim_layer_cache(&mut self) {
        self.trim_layers(0, 0);
    }

    fn trim_layers(&mut self, added: u64, count: usize) {
        let limit = self.cache_budget().layer_bytes;
        let max_layers = (limit / (8 * MIB)).max(12) as usize;
        let mut total = self.layer_cache_bytes() + added;
        while total > limit || self.layers.len() + count > max_layers {
            let Some(cost) = self.evict_layer() else { break; };
            // Standalone tools have no frame tick to finish trimming.
            if self.cache.limit.load(Ordering::Relaxed) != 0 { break; }
            total -= cost;
        }
    }

    fn evict_layer(&mut self) -> Option<u64> {
        let key = *self.layers.iter()
            .filter(|(key, _)| !self.cache.live.layers.contains(*key) && !self.cache.next.layers.contains(*key))
            .min_by_key(|(_, layer)| layer.used)?.0;
        self.layers.remove(&key);
        Some(u64::from(key.1) * u64::from(key.2) * 4)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pressure_reduces_the_limit_immediately_and_recovery_waits_for_headroom() {
        let mut p = Policy::default();
        let ample = Memory { budget: 12_288 * MIB, usage: 2048 * MIB };
        let low = Memory { budget: 2048 * MIB, usage: 2200 * MIB };
        assert_eq!(p.sample(ample), 48);
        assert_eq!(p.sample(low), 4);
        assert_eq!(p.sample(ample), 4);
        assert_eq!(p.sample(ample), 4);
        assert_eq!(p.sample(low), 4);
        for _ in 0..10 {
            assert_eq!(p.sample(Memory { usage: 1568 * MIB, ..low }), 4);
        }
        assert_eq!(p.sample(ample), 4);
        assert_eq!(p.sample(ample), 4);
        assert_eq!(p.sample(ample), 48);
        assert_eq!(p.sample(Memory { usage: 0, ..low }), 10);
    }

    #[test]
    fn closing_the_renderer_joins_the_memory_monitor() {
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let limit = Arc::downgrade(&r.cache.limit);
        r.monitor_cache_budget();
        if !r.software_renderer() {
            assert!(r.cache.monitor.is_some());
        }
        drop(r);
        assert!(limit.upgrade().is_none());
    }

    #[test]
    fn held_and_preloaded_artwork_survive_pressure_across_frames() {
        use crate::{SlideState, Transition};
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let out = r.output(1024, 1024);
        assert_eq!(r.cache_budget().image_bytes, 768 * MIB);
        assert_eq!(r.cache_budget().layer_bytes, 384 * MIB);
        if let Some(m) = read_memory(&r.adapter) {
            eprintln!("{}: budget {} MiB, usage {} MiB, cache {} MiB", r.adapter(),
                m.budget / MIB, m.usage / MIB, m.target() * 48);
        }
        let image = |media| Slide { id: media as u64, elements: vec![Element::Image { media, rect: [0., 0., 4., 4.] }] };
        let live = image(r.upload_image(1, 1, &[255; 4]));
        let next = image(r.upload_image(1, 1, &[100; 4]));
        let scene = Scene {
            background: Some(Fill::Blend(5, 6, 0.5, [0.; 2])), slide_media: &[],
            slide: SlideState { current: Some(&live), previous: None, progress: 1., transition: Transition::Cut },
            props: None, message: None, backdrop: None,
            column: &[],
        };
        r.cache.limit.store(DEFAULT, Ordering::Relaxed);
        r.protect_scene(&out, &scene);
        r.ensure_layer(&live, out.width, out.height);
        r.preload(&out, &next);
        for id in 1_000_000..1_000_016 {
            r.ensure_layer(&Slide { id, elements: vec![] }, out.width, out.height);
        }
        r.wait();
        assert_eq!(r.layer_cache_bytes(), 72 * MIB);
        r.cache.limit.store(4, Ordering::Relaxed);
        r.trim_layer_cache();
        assert_eq!(r.layer_cache_bytes(), 68 * MIB);
        r.begin_cache_frame();
        r.protect_scene(&out, &scene);
        r.trim_layer_cache();
        assert_eq!(r.layer_cache_bytes(), 64 * MIB);
        for slide in [&live, &next] {
            assert!(r.layers.contains_key(&(slide.id, out.width, out.height)));
            assert!(r.image_in_use(slide.id as MediaId));
        }
        assert!(r.image_in_use(5) && r.image_in_use(6));
        r.clear_preload_pins();
        assert!(!r.image_in_use(next.id as MediaId));
        assert!(r.image_in_use(live.id as MediaId));
    }
}
