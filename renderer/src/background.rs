//! Backgrounds made of layers and filters, and works of the church year (crate `background`), drawn live. Each output has its own
//! pictures, so the light behind its words follows the words of that output. Shaders and objects are
//! made ready on a worker: a background that is still coming is not drawn, and the caller keeps the
//! picture before it.
use super::*;
mod art;
use ::background::{Moment, Phases, Picture, Recipe, SIZE, START};
use std::{
    path::{Path, PathBuf},
    sync::{Arc, LazyLock, Mutex, Weak, mpsc},
    time::{Duration, Instant},
};

const HDR: wgpu::TextureFormat = wgpu::TextureFormat::Rgba16Float;
/// The last pass writes encoded colours; the compositor reads the same texture as sRGB.
const RAW: wgpu::TextureFormat = wgpu::TextureFormat::Rgba8Unorm;
/// Height of the small copies the glow and every blur are made of.
const SMALL: u32 = 512;
/// Shaders used last, kept for a quick way back while someone edits.
const RECENT: usize = 12;

const SCENE: &str = concat!(include_str!("background/common.wgsl"), include_str!("background/scene.wgsl"));
const LENS: &str = concat!(include_str!("background/common.wgsl"), include_str!("background/lens.wgsl"));

/// The rendered objects: beside the program on Windows, in the Mac app's resources, and the source
/// folder in development.
static OBJECTS: LazyLock<Option<PathBuf>> = LazyLock::new(|| {
    let program = std::env::current_exe().ok()?.parent()?.to_path_buf();
    [program.join("backgrounds"), program.join("../Resources/data/backgrounds"),
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../assets/backgrounds/objects")]
        .into_iter().find(|d| d.is_dir())
});

type Shaders = (Vec<u32>, Vec<u32>);

/// What one pipeline is made of: patterns and bending filters, or the style of a work.
#[derive(Clone, PartialEq)]
enum Program { Layers(Shaders), Work(&'static str) }

/// The work of a recipe, and what goes over it.
fn programs(recipe: &Recipe) -> [Option<Program>; 2] {
    [recipe.art.as_ref().and_then(|a| a.style()).map(Program::Work), (!recipe.alone()).then(|| Program::Layers(recipe.shaders()))]
}

/// What every background shares, and the shaders and objects now in use.
struct Kit {
    device: wgpu::Device,
    queue: wgpu::Queue,
    bind: wgpu::BindGroupLayout,
    layout: wgpu::PipelineLayout,
    sampler: wgpu::Sampler,
    empty: wgpu::TextureView,
    trail: wgpu::RenderPipeline,
    down: wgpu::RenderPipeline,
    mip: wgpu::RenderPipeline,
    mip_raw: wgpu::RenderPipeline,
    glow: wgpu::RenderPipeline,
    last: wgpu::RenderPipeline,
    scenes: Mutex<Vec<(Program, Arc<wgpu::RenderPipeline>)>>,
    works: art::Works,
    pictures: Mutex<HashMap<PathBuf, Weak<Object>>>,
    /// One picture is read at a time: many small previews ask for the same large one at once.
    reading: Mutex<()>,
}

/// The picture of an object or of the church, with its smaller copies.
struct Object { view: wgpu::TextureView, ratio: f64 }

/// A recipe with everything it needs on the GPU.
struct Ready {
    kit: Arc<Kit>,
    recipe: Arc<Recipe>,
    /// None: the work is the whole picture.
    scene: Option<Arc<wgpu::RenderPipeline>>,
    objects: Vec<Option<Arc<Object>>>,
    work: Option<(Arc<wgpu::RenderPipeline>, Arc<art::Pictures>)>,
}

pub(super) struct Made {
    ready: Option<Ready>,
    /// The recipe asked for last.
    wanted: Arc<Recipe>,
    coming: Option<mpsc::Receiver<Ready>>,
    /// The worker got nothing: the graphics card was full. When to ask again.
    retry: Option<Instant>,
    /// Joined before the device goes away.
    pub(super) worker: Option<std::thread::JoinHandle<()>>,
    clock: f64,
    phases: Phases,
    parts: [f64; 2],
    /// Renderer time of the last draw: it only moves while someone sees it.
    drawn: Option<f64>,
    updated: f64,
    step: f64,
}

/// Textures of one size, used by one background at a time.
struct Scratch {
    scene: wgpu::TextureView,
    /// Level by level, and all of them.
    small: Vec<wgpu::TextureView>,
    small_all: wgpu::TextureView,
    glow: wgpu::TextureView,
}

/// A background on one output.
pub(super) struct Stage {
    id: MediaId,
    size: (u32, u32),
    /// Only with layers, filters or a look: a work by itself is drawn straight to the target.
    scratch: Option<Arc<Scratch>>,
    /// The work under them: its numbers, where it is drawn, and how it is read.
    under: Option<(wgpu::Buffer, [wgpu::TextureView; 2])>,
    uniforms: wgpu::Buffer,
    target: wgpu::TextureView,
    bind: wgpu::BindGroup,
    trails: Option<[wgpu::TextureView; 2]>,
    at: usize,
    words: [f64; 4],
    words_shown: f64,
    drawn: Option<f64>,
}

#[derive(Default)]
pub(super) struct Shared { kit: Arc<Mutex<Option<Arc<Kit>>>>, scratch: HashMap<(u32, u32), Weak<Scratch>> }

fn extent(width: u32, height: u32) -> wgpu::Extent3d { wgpu::Extent3d { width, height, depth_or_array_layers: 1 } }

impl Kit {
    fn new(device: &wgpu::Device, queue: &wgpu::Queue) -> Self {
        let visibility = wgpu::ShaderStages::FRAGMENT;
        let mut entries = vec![
            wgpu::BindGroupLayoutEntry { binding: 0, visibility, count: None,
                ty: wgpu::BindingType::Buffer { ty: wgpu::BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None } },
            wgpu::BindGroupLayoutEntry { binding: 1, visibility, count: None, ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering) },
        ];
        entries.extend((2..6).map(|binding| wgpu::BindGroupLayoutEntry { binding, visibility, count: None, ty: wgpu::BindingType::Texture {
            sample_type: wgpu::TextureSampleType::Float { filterable: true }, view_dimension: wgpu::TextureViewDimension::D2, multisampled: false } }));
        let bind = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor { label: Some("background"), entries: &entries });
        let layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor { label: Some("background"), bind_group_layouts: &[Some(&bind)], immediate_size: 0 });
        let lens = module(device, LENS);
        let make = |entry, format| pipeline(device, &layout, &lens, &lens, entry, format);
        let empty = device.create_texture_with_data(queue, &wgpu::TextureDescriptor {
            label: Some("background empty"), size: extent(1, 1), mip_level_count: 1, sample_count: 1, dimension: wgpu::TextureDimension::D2,
            format: RAW, usage: wgpu::TextureUsages::TEXTURE_BINDING, texture_binding_view_dimension: None, view_formats: &[],
        }, Default::default(), &[0; 4]).create_view(&Default::default());
        Self {
            trail: make("fs_trail", HDR), down: make("fs_down", HDR), mip: make("fs_mip", HDR), mip_raw: make("fs_mip", RAW),
            glow: make("fs_glow", HDR), last: make("fs_final", RAW),
            sampler: device.create_sampler(&wgpu::SamplerDescriptor { mag_filter: wgpu::FilterMode::Linear, min_filter: wgpu::FilterMode::Linear,
                mipmap_filter: wgpu::MipmapFilterMode::Linear, ..Default::default() }),
            device: device.clone(), queue: queue.clone(), bind, layout, empty, scenes: Default::default(), works: art::Works::new(device), pictures: Default::default(), reading: Default::default(),
        }
    }

    fn group(&self, uniforms: &wgpu::Buffer, [a, b, c]: [&wgpu::TextureView; 3]) -> wgpu::BindGroup { self.over(uniforms, [a, b, c, &self.empty]) }

    /// The last picture is the work under the layers.
    fn over(&self, uniforms: &wgpu::Buffer, views: [&wgpu::TextureView; 4]) -> wgpu::BindGroup {
        let mut entries = vec![
            wgpu::BindGroupEntry { binding: 0, resource: uniforms.as_entire_binding() },
            wgpu::BindGroupEntry { binding: 1, resource: wgpu::BindingResource::Sampler(&self.sampler) },
        ];
        entries.extend(views.iter().zip(2..).map(|(v, binding)| wgpu::BindGroupEntry { binding, resource: wgpu::BindingResource::TextureView(v) }));
        self.device.create_bind_group(&wgpu::BindGroupDescriptor { label: Some("background"), layout: &self.bind, entries: &entries })
    }

    fn uniforms(&self) -> wgpu::Buffer {
        self.device.create_buffer(&wgpu::BufferDescriptor { label: Some("background"), size: (SIZE * 4) as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST, mapped_at_creation: false })
    }

    fn texture(&self, width: u32, height: u32, levels: u32, format: wgpu::TextureFormat, views: &[wgpu::TextureFormat]) -> wgpu::Texture {
        self.device.create_texture(&wgpu::TextureDescriptor {
            label: Some("background"), size: extent(width, height), mip_level_count: levels, sample_count: 1, dimension: wgpu::TextureDimension::D2, format,
            usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST, texture_binding_view_dimension: None, view_formats: views,
        })
    }

    /// The pipeline of the patterns and bending filters of one recipe, or of one style of a work. With
    /// every pattern in it a driver needs seconds.
    fn scene(&self, program: Program) -> Arc<wgpu::RenderPipeline> {
        let find = |list: &mut Vec<(Program, Arc<wgpu::RenderPipeline>)>| {
            let i = list.iter().position(|(s, _)| *s == program)?;
            let found = list.remove(i);
            let p = found.1.clone();
            list.push(found);
            Some(p)
        };
        if let Some(p) = find(&mut self.scenes.lock().unwrap()) { return p; }
        let made = Arc::new(match &program {
            Program::Work(style) => self.works.pipeline(&self.device, style),
            Program::Layers(shaders) => {
                let module = module(&self.device, &only(shaders));
                pipeline(&self.device, &self.layout, &module, &module, "fs", HDR)
            }
        });
        let mut list = self.scenes.lock().unwrap();
        if let Some(p) = find(&mut list) { return p; }
        if list.len() >= RECENT { list.remove(0); }
        list.push((program, made.clone()));
        made
    }

    /// Err: the graphics card is full. None: the file is gone or unreadable.
    fn object(&self, picture: &Picture) -> Result<Option<Arc<Object>>, Full> {
        let path = match picture {
            Picture::Object(key) => match OBJECTS.as_ref() { Some(dir) => dir.join(format!("{key}.webp")), None => return Ok(None) },
            Picture::File(path) => PathBuf::from(path),
        };
        let _reading = self.reading.lock().unwrap();
        if let Some(o) = self.pictures.lock().unwrap().get(&path).and_then(Weak::upgrade) { return Ok(Some(o)); }
        let Ok(img) = image::open(&path).inspect_err(|e| eprintln!("background picture {}: {e}", path.display())) else { return Ok(None) };
        // An object is a sheet of 3 x 3 pictures: keep its cells whole when this card takes no larger one.
        let most = self.device.limits().max_texture_dimension_2d;
        let img = if img.width().max(img.height()) > most {
            let k = f64::from(most) / f64::from(img.width().max(img.height()));
            let side = |v: u32| ((f64::from(v) * k) as u32 / 3 * 3).max(3);
            img.resize_exact(side(img.width()), side(img.height()), image::imageops::FilterType::Triangle)
        } else { img };
        let (w, h) = (img.width(), img.height());
        let texture = room(&self.device, || self.upload(img, w.max(h).ilog2() + 1))?;
        let object = Arc::new(Object { view: texture.create_view(&Default::default()), ratio: f64::from(w) / f64::from(h) });
        let mut pictures = self.pictures.lock().unwrap();
        pictures.retain(|_, o| o.strong_count() > 0);
        pictures.insert(path, Arc::downgrade(&object));
        Ok(Some(object))
    }

    /// A picture on the graphics card, with this many copies that each are half the size of the one before.
    fn upload(&self, img: image::DynamicImage, levels: u32) -> wgpu::Texture {
        let img = img.into_rgba8();
        let (w, h) = img.dimensions();
        let texture = self.texture(w, h, levels, RAW, &[]);
        self.queue.write_texture(texture.as_image_copy(), &img,
            wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(w * 4), rows_per_image: None }, extent(w, h));
        let mut encoder = self.device.create_command_encoder(&Default::default());
        self.shrink(&mut encoder, &self.mip_raw, &self.uniforms(), &levels_of(&texture, levels));
        self.queue.submit([encoder.finish()]);
        texture
    }

    fn shrink(&self, encoder: &mut wgpu::CommandEncoder, pipeline: &wgpu::RenderPipeline, uniforms: &wgpu::Buffer, levels: &[wgpu::TextureView]) {
        for pair in levels.windows(2) {
            draw(encoder, &pair[1], pipeline, &self.group(uniforms, [&pair[0], &self.empty, &self.empty]));
        }
    }

    fn scratch(&self, (w, h): (u32, u32)) -> Scratch {
        let high = SMALL.min(h.next_power_of_two());
        let wide = 1 << (f64::from(high) * f64::from(w) / f64::from(h)).log2().round().clamp(1., 11.) as u32;
        let levels = u32::max(wide, high).ilog2() + 1;
        let small = self.texture(wide, high, levels, HDR, &[]);
        let one = |w, h| self.texture(w, h, 1, HDR, &[]).create_view(&Default::default());
        Scratch { scene: one(w, h), glow: one((w / 4).max(2), (h / 4).max(2)), small: levels_of(&small, levels), small_all: small.create_view(&Default::default()) }
    }

    fn ready(self: &Arc<Self>, recipe: Arc<Recipe>) -> Result<Ready, Full> {
        let objects = recipe.pictures().iter().map(|p| self.object(p)).collect::<Result<_, _>>()?;
        let [work, scene] = programs(&recipe);
        let make = |p: Option<Program>| p.map(|p| room(&self.device, || self.scene(p)).inspect_err(|_| self.scenes.lock().unwrap().clear())).transpose();
        let work = if work.is_none() { None } else {
            // The first work reads its pictures while its shader is made.
            let (pictures, shader) = std::thread::scope(|s| { let pictures = s.spawn(|| self.works.pictures(self)); let shader = make(work); (pictures.join().unwrap(), shader) });
            shader?.zip(Some(pictures?))
        };
        let scene = make(scene)?;
        Ok(Ready { scene, objects, work, recipe, kit: self.clone() })
    }
}

/// The graphics card has no memory left, also when other programs hold it.
struct Full;

/// Makes something on the graphics card and says when there is no room for it. Nothing may use it then.
fn room<T>(device: &wgpu::Device, make: impl FnOnce() -> T) -> Result<T, Full> {
    let scope = device.push_error_scope(wgpu::ErrorFilter::OutOfMemory);
    let made = make();
    match pollster::block_on(scope.pop()) {
        None => Ok(made),
        Some(e) => { eprintln!("background: {e}"); Err(Full) }
    }
}

fn levels_of(texture: &wgpu::Texture, levels: u32) -> Vec<wgpu::TextureView> {
    (0..levels).map(|n| texture.create_view(&wgpu::TextureViewDescriptor { base_mip_level: n, mip_level_count: Some(1), ..Default::default() })).collect()
}

fn module(device: &wgpu::Device, source: &str) -> wgpu::ShaderModule {
    device.create_shader_module(wgpu::ShaderModuleDescriptor { label: Some("background"), source: wgpu::ShaderSource::Wgsl(source.into()) })
}

fn pipeline(device: &wgpu::Device, layout: &wgpu::PipelineLayout, vertex: &wgpu::ShaderModule, module: &wgpu::ShaderModule, entry: &str, format: wgpu::TextureFormat) -> wgpu::RenderPipeline {
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some(entry), layout: Some(layout),
        vertex: wgpu::VertexState { module: vertex, entry_point: Some("vs"), compilation_options: Default::default(), buffers: &[] },
        fragment: Some(wgpu::FragmentState { module, entry_point: Some(entry), compilation_options: Default::default(),
            targets: &[Some(wgpu::ColorTargetState { format, blend: None, write_mask: wgpu::ColorWrites::ALL })] }),
        primitive: Default::default(), depth_stencil: None, multisample: Default::default(), multiview_mask: None, cache: None,
    })
}

/// The shader with only these patterns and filters. In scene.wgsl each case of shape() and bend() is one line.
fn only((patterns, filters): &Shaders) -> String {
    let (mut keep, mut out) = (None, String::with_capacity(SCENE.len()));
    for line in SCENE.lines() {
        if line.starts_with("fn shape(") { keep = Some(patterns); }
        else if line.starts_with("fn bend(") { keep = Some(filters); }
        else if line == "}" { keep = None; }
        let case = line.trim_start().strip_prefix("case ").and_then(|l| l.split('u').next()?.parse().ok());
        if let (Some(keep), Some(case)) = (keep, case) && !keep.contains(&case) { continue; }
        out.push_str(line);
        out.push('\n');
    }
    out
}

fn draw(encoder: &mut wgpu::CommandEncoder, to: &wgpu::TextureView, pipeline: &wgpu::RenderPipeline, bind: &wgpu::BindGroup) {
    let mut pass = begin_load(encoder, to, wgpu::LoadOp::Clear(wgpu::Color::BLACK));
    pass.set_pipeline(pipeline);
    pass.set_bind_group(0, bind, &[]);
    pass.draw(0..3, 0..1);
}

impl Made {
    fn new(recipe: Arc<Recipe>) -> Self {
        Self { ready: None, wanted: recipe, coming: None, retry: None, worker: None, clock: 0., phases: START, parts: [0.; 2], drawn: None, updated: 0., step: 0. }
    }

    fn ask(&mut self, shared: &Shared, device: &wgpu::Device, queue: &wgpu::Queue) {
        let (send, receive) = mpsc::channel();
        let (kit, recipe) = (shared.kit.clone(), self.wanted.clone());
        let (device, queue) = (device.clone(), queue.clone());
        let work = move || {
            // When the card is full nothing is sent, and the output keeps what it shows until there is room.
            let kit = {
                let mut kept = kit.lock().unwrap();
                match &*kept {
                    Some(kit) => kit.clone(),
                    None => {
                        let Ok(new) = room(&device, || Arc::new(Kit::new(&device, &queue))) else { return };
                        kept.insert(new).clone()
                    }
                }
            };
            if let Ok(ready) = kit.ready(recipe) { let _ = send.send(ready); }
        };
        match std::thread::Builder::new().name("background".into()).spawn(work) {
            Ok(worker) => self.worker = Some(worker),
            Err(e) => eprintln!("background worker: {e}"),
        }
        self.coming = Some(receive);
        self.retry = None;
    }

    /// Takes what the worker finished. A recipe changed since then is asked for again.
    fn collect(&mut self, wait: bool) -> bool {
        let Some(coming) = &self.coming else { return false };
        let got = if wait { coming.recv().ok() } else {
            match coming.try_recv() { Ok(r) => Some(r), Err(mpsc::TryRecvError::Empty) => return false, Err(_) => None }
        };
        self.coming = None;
        let Some(mut got) = got else {
            self.retry = Some(Instant::now() + Duration::from_secs(2));
            return false;
        };
        let current = fits(&got.recipe, &self.wanted);
        if current { got.recipe = self.wanted.clone(); }
        // While someone goes back and forth, the picture on screen can be the wanted one already.
        if current || !self.ready.as_ref().is_some_and(|r| fits(&r.recipe, &self.wanted)) { self.ready = Some(got); }
        !self.ready.as_ref().is_some_and(|r| fits(&r.recipe, &self.wanted))
    }

    fn seen(&self, time: f64) -> bool { self.drawn.is_some_and(|at| (0. ..2.).contains(&(time - at))) }

    fn advance(&mut self, time: f64) {
        // Hidden backgrounds rest. A long gap (a stalled frame) does not make the picture jump.
        self.step = if self.seen(time) { (time - self.updated).clamp(0., 0.25) } else { 0. };
        if self.step > 0. { self.updated = time; }
        self.clock += self.step;
        if let Some(r) = &self.ready { r.recipe.advance(&mut self.phases, self.step, self.parts); }
    }
}

/// The same shaders and pictures: only numbers changed.
fn fits(a: &Recipe, b: &Recipe) -> bool { programs(a) == programs(b) && a.pictures() == b.pictures() }

impl Renderer {
    /// Adds a background made of layers or a work. It is drawn once [`Renderer::made_ready`]; ask for that
    /// after each [`Renderer::update`].
    pub fn add_made(&mut self, recipe: Arc<Recipe>) -> MediaId {
        let mut made = Made::new(recipe);
        made.ask(&self.background, &self.device, &self.queue);
        self.insert_media(Media::Made(Box::new(made)))
    }

    /// Changes a background in place: it keeps moving from where it is.
    pub fn set_made(&mut self, id: MediaId, recipe: Arc<Recipe>) {
        let Some(Media::Made(made)) = self.media.get_mut(&id) else { return };
        if *made.wanted == *recipe { return; }
        made.wanted = recipe;
        if let Some(r) = &mut made.ready && fits(&r.recipe, &made.wanted) {
            r.recipe = made.wanted.clone();
        } else if made.coming.is_none() {
            made.ask(&self.background, &self.device, &self.queue);
        }
    }

    pub fn made_ready(&self, id: MediaId) -> bool {
        matches!(self.media.get(&id), Some(Media::Made(m)) if m.ready.is_some())
    }

    /// Whether the background shown is not the one asked for last yet.
    pub fn made_pending(&self, id: MediaId) -> bool {
        matches!(self.media.get(&id), Some(Media::Made(m)) if m.coming.is_some() || m.retry.is_some())
    }

    /// Waits for the worker: stills and checks, never a live output.
    pub fn finish_made(&mut self, id: MediaId) {
        while let Some(Media::Made(made)) = self.media.get_mut(&id) {
            if made.coming.is_none() || !made.collect(true) { return; }
            made.ask(&self.background, &self.device, &self.queue);
        }
    }

    pub(super) fn update_made(&mut self, time: f64) {
        for media in self.media.values_mut() {
            let Media::Made(made) = media else { continue };
            if made.collect(false) || made.retry.is_some_and(|at| at <= Instant::now()) { made.ask(&self.background, &self.device, &self.queue); }
            made.advance(time);
        }
    }

    /// Where the words of an output are (centre from the middle, half width and height, in screen heights).
    pub(super) fn words_box(&mut self, slides: &[(&Slide, [f32; 4])], w: u32, h: u32) -> Option<[f64; 4]> {
        let mut b: Option<[f32; 4]> = None;
        for (slide, [x, y, width, _]) in slides {
            let k = width / w as f32;
            for [x0, y0, x1, y1, _] in self.text_lines(slide, w, h) {
                let l = [x + x0 * k, y + y0 * k, x + x1 * k, y + y1 * k];
                b = Some(b.map_or(l, |b| [b[0].min(l[0]), b[1].min(l[1]), b[2].max(l[2]), b[3].max(l[3])]));
            }
        }
        let [x0, y0, x1, y1] = b?.map(f64::from);
        let (w, h) = (f64::from(w), f64::from(h));
        Some([(x0 + x1 - w) / 2. / h, (y0 + y1 - h) / 2. / h, (x1 - x0) / 2. / h, (y1 - y0) / 2. / h])
    }

    /// The background with the light behind the words, and without the words themselves.
    fn under_words(&mut self, made: MediaId, (w, h): (u32, u32), parts: [f32; 2], words: Option<[f64; 4]>) -> Option<Vec<u8>> {
        let mut out = self.offscreen_output(w, h);
        let mut e = self.device.create_command_encoder(&Default::default());
        let bind = self.draw_made(&mut e, &mut out, made, parts, words)?;
        let globals = self.globals_for(w, h);
        let q = self.instances(&[quad([0., 0., w as f32, h as f32], [1.; 4], false)]);
        let view = out.target.create_view(&Default::default());
        {
            let mut pass = begin(&mut e, &view, true);
            pass.set_bind_group(0, &globals, &[]);
            pass.set_bind_group(1, &bind, &[]);
            pass.set_pipeline(&self.quad_over);
            pass.set_vertex_buffer(0, q.slice(..));
            pass.draw(0..4, 0..1);
        }
        self.queue.submit([e.finish()]);
        Some(self.read_rgba(&out, AlphaMode::Opaque))
    }

    /// Contrast of white words on this background, where `part` of the area under them may be brighter (WCAG).
    /// None: the slide has no words, or the background is not ready.
    pub fn white_on_made(&mut self, made: MediaId, slide: &Slide, (w, h): (u32, u32), parts: [f32; 2], part: f64) -> Option<f64> {
        let words = self.words_box(&[(slide, [0., 0., w as f32, h as f32])], w, h)?;
        let (w, h) = (640usize, 360usize);
        let px = self.under_words(made, (w as u32, h as u32), parts, Some(words))?;
        let [cx, cy, bw, bh] = words.map(|v| v * h as f64);
        let (cx, cy) = (cx + w as f64 / 2., cy + h as f64 / 2.);
        let of = |v: u8| { let v = f64::from(v) / 255.; if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) } };
        let mut light: Vec<f64> = ((cy - bh).max(0.) as usize..((cy + bh) as usize).min(h)).flat_map(|y| ((cx - bw).max(0.) as usize..((cx + bw) as usize).min(w)).map(move |x| y * w + x))
            .map(|i| { let p = &px[i * 4..]; 0.2126 * of(p[0]) + 0.7152 * of(p[1]) + 0.0722 * of(p[2]) }).collect();
        let last = light.len().checked_sub(1)?;
        let at = last - ((light.len() as f64 * part) as usize).min(last);
        Some(1.05 / (*light.select_nth_unstable_by(at, f64::total_cmp).1 + 0.05))
    }

    /// Draws background `id` for this output, and gives it as a picture for the compositor.
    pub(super) fn draw_made(&mut self, encoder: &mut wgpu::CommandEncoder, out: &mut Output, id: MediaId, parts: [f32; 2], words: Option<[f64; 4]>) -> Option<wgpu::BindGroup> {
        let time = self.time;
        let Some(Media::Made(made)) = self.media.get_mut(&id) else { return None };
        made.parts = parts.map(|p| if p.is_finite() { f64::from(p.clamp(0., 1.)) } else { 0. });
        if !made.seen(time) { made.updated = time; }
        made.drawn = Some(time);
        let ready = made.ready.as_ref()?;
        let kit = &ready.kit;
        let size = (out.width, out.height);
        let at = out.made.iter().position(|s| s.id == id).unwrap_or_else(|| {
            let target = kit.texture(size.0, size.1, 1, FORMAT, &[RAW]);
            let seen = target.create_view(&Default::default());
            out.made.push(Stage {
                id, size, scratch: None, under: None, uniforms: kit.uniforms(), bind: Self::tex_bind(&self.device, &self.tex_layout, &seen, &seen),
                target: target.create_view(&wgpu::TextureViewDescriptor { format: Some(RAW), ..Default::default() }),
                trails: None, at: 0, words: words.unwrap_or_default(), words_shown: if words.is_some() { 1. } else { 0. }, drawn: None,
            });
            out.made.len() - 1
        });
        let s = &mut out.made[at];
        let since = s.drawn.replace(time).map_or(0., |at| (time - at).clamp(0., 0.25));
        // The light behind the words follows them; it does not snap from verse to verse.
        let k = 1. - (-since * 5.).exp();
        if let Some(to) = words {
            if s.words_shown < 0.01 { s.words = to; }
            for (v, to) in s.words.iter_mut().zip(to) { *v += (to - *v) * k; }
        }
        s.words_shown += (if words.is_some() { 1. } else { 0. } - s.words_shown) * k;
        let mut ratios = [0.; 3];
        for (r, o) in ratios.iter_mut().zip(&ready.objects) { *r = o.as_ref().map_or(0., |o| o.ratio); }
        let moment = Moment { size: [s.size.0, s.size.1], time: made.clock, dt: made.step, parts: made.parts, phases: made.phases,
            words: s.words, words_shown: s.words_shown, ratios };
        let work = |encoder: &mut _, uniforms: &wgpu::Buffer, to: &wgpu::TextureView| {
            if let (Some((shader, pictures)), Some(data)) = (&ready.work, ready.recipe.pack_art(&moment)) {
                kit.queue.write_buffer(uniforms, 0, bytemuck::cast_slice(&data));
                draw(encoder, to, shader, &kit.works.group(kit, uniforms, pictures));
            }
        };
        let Some(scene) = &ready.scene else {
            (s.scratch, s.trails, s.under) = (None, None, None);
            work(encoder, &s.uniforms, &s.target);
            return Some(s.bind.clone());
        };
        if ready.work.is_none() { s.under = None; } else {
            let (uniforms, [to, _]) = s.under.get_or_insert_with(|| {
                let picture = kit.texture(size.0, size.1, 1, FORMAT, &[RAW]);
                (kit.uniforms(), [RAW, FORMAT].map(|f| picture.create_view(&wgpu::TextureViewDescriptor { format: Some(f), ..Default::default() })))
            });
            work(encoder, uniforms, to);
        }
        let mut data = [0f32; SIZE];
        ready.recipe.pack(&mut data, &moment);
        kit.queue.write_buffer(&s.uniforms, 0, bytemuck::cast_slice(&data));
        let scratch = &*s.scratch.get_or_insert_with(|| {
            self.background.scratch.get(&size).and_then(Weak::upgrade).unwrap_or_else(|| {
                let made = Arc::new(kit.scratch(size));
                self.background.scratch.retain(|_, s| s.strong_count() > 0);
                self.background.scratch.insert(size, Arc::downgrade(&made));
                made
            })
        });

        let none = &kit.empty;
        let object = |i: usize| ready.objects.get(i).and_then(Option::as_ref).map_or(none, |o| &o.view);
        let under = s.under.as_ref().map_or(none, |(_, [_, read])| read);
        draw(encoder, &scratch.scene, scene, &kit.over(&s.uniforms, [object(0), object(1), object(2), under]));
        let mut picture = &scratch.scene;
        if data[339] > 0. {
            if s.trails.is_none() {
                let one = || kit.texture(s.size.0, s.size.1, 1, HDR, &[]).create_view(&Default::default());
                s.trails = Some([one(), one()]);
            }
            let trails = s.trails.as_ref().unwrap();
            s.at ^= 1;
            draw(encoder, &trails[s.at], &kit.trail, &kit.group(&s.uniforms, [none, picture, &trails[s.at ^ 1]]));
            picture = &trails[s.at];
        } else {
            s.trails = None;
        }
        let glow = [335, 344, 346].iter().any(|&i| data[i] > 0.);
        if glow || [337, 340, 342, 348, 350, 352].iter().any(|&i| data[i] > 0.) {
            draw(encoder, &scratch.small[0], &kit.down, &kit.group(&s.uniforms, [none, picture, none]));
            kit.shrink(encoder, &kit.mip, &s.uniforms, &scratch.small);
        }
        if glow { draw(encoder, &scratch.glow, &kit.glow, &kit.group(&s.uniforms, [&scratch.small_all, none, none])); }
        let light = if glow { &scratch.glow } else { none };
        draw(encoder, &s.target, &kit.last, &kit.group(&s.uniforms, [&scratch.small_all, picture, light]));
        Some(s.bind.clone())
    }
}

impl Shared {
    pub(super) fn release(&self) {
        if let Some(kit) = &*self.kit.lock().unwrap() { kit.works.release(); }
    }
}

impl Stage {
    pub(super) fn keep(list: &mut Vec<Self>, ids: &[MediaId]) { list.retain(|s| ids.contains(&s.id)); }
}

#[cfg(test)]
mod tests {
    use super::*;

    const FONT: &[u8] = include_bytes!("../../assets/fonts/NotoSans-Black.ttf");

    fn scene(background: Fill, lyric: Option<&Slide>) -> Scene<'_> {
        Scene { background: Some(background), slide_media: &[], props: None, message: None, backdrop: None, column: &[],
            slide: SlideState { current: lyric, previous: None, progress: 1., transition: Transition::Cut } }
    }

    #[test]
    fn a_background_of_every_kind_moves_and_keeps_white_words_readable() {
        let mut r = Renderer::for_slide_check(FONT.to_vec(), false);
        let ready = |id: &str| ::background::ready(id).unwrap().recipe.clone();
        let object = |kind: &str| Recipe::parse(&format!(r#"{{"palette":"emas","layers":[{{"kind":"asap"}},{{"kind":"{kind}"}}]}}"#)).unwrap();
        let mut list: Vec<(String, Recipe)> = ["gunung-pagi", "kaca-patri", "laut-tenang"].map(|id| (id.into(), ready(id))).into();
        // Backgrounds of the church keep the objects that the ready ones no longer use.
        list.extend(["golgota", "salibkayu"].map(|kind| (kind.into(), object(kind))));
        for style in &::background::CATALOG.art.styles {
            let of = |r: &Recipe| r.art.as_ref().is_some_and(|a| a.style == style.key);
            let work = ::background::CATALOG.ready.iter().find(|b| of(&b.recipe)).unwrap_or_else(|| panic!("no work in {}", style.key));
            list.push((work.id.clone(), work.recipe.clone()));
        }
        // A bright layer and filters over a work.
        let mut around = ready("jumat-agung-tiga-salib");
        let over = Recipe::parse(r#"{"layers":[{"kind":"asap","blend":1,"light":1.6},{"kind":"debu-cahaya","blend":1}],"filters":[{"kind":"buram"}]}"#).unwrap();
        (around.layers, around.filters, around.glow) = (over.layers, over.filters, 0.6);
        list.push(("around a work".into(), around));
        let (w, h) = (640, 360);
        let mut out = r.offscreen_output(w, h);
        for (id, recipe) in list {
            let work = recipe.alone();
            let mut lyric = demo_lyric(1, "TO GOD BE THE GLORY,\nGREAT THINGS HE HATH DONE");
            if let Some(Element::Text { rect, max_size, .. }) = lyric.elements.first_mut() {
                *rect = rect.map(|v| v / 3.);
                *max_size /= 3.;
            }
            let made = r.add_made(Arc::new(recipe));
            r.finish_made(made);
            assert!(r.made_ready(made) && r.is_moving(made), "{id}");
            let mut frames = vec![];
            // A filter that leaves a trail needs its pictures in between.
            let (last, pace) = if work { (3, 4.) } else { (11, 10.) };
            for n in 0..=last {
                r.update(f64::from(n) / pace);
                r.render(&mut out, &scene(Fill::Living(made, [f32::from(n > last / 2), 0.]), None));
                if n % last == 0 { frames.push(r.read_rgba(&out, AlphaMode::Opaque)); }
            }
            let moved = frames[0].iter().zip(&frames[1]).filter(|(a, b)| a.abs_diff(**b) > 2).count();
            assert!(moved > 500, "{id} stands still: {moved}");
            assert!(frames[1].chunks(4).any(|p| p[..3].iter().any(|v| *v > 60)), "{id} is dark");
            let ratio = r.white_on_made(made, &lyric, (w, h), [1., 0.], 0.).expect("words");
            assert!(ratio >= 7., "{id}: {ratio:.2}:1");
            r.unload(made);
        }
    }

    #[test]
    fn numbers_change_in_place_and_a_new_picture_waits_for_its_shader() {
        let mut r = Renderer::for_slide_check(FONT.to_vec(), false);
        let first = ::background::ready("laut-tenang").unwrap().recipe.clone();
        let id = r.add_made(Arc::new(first.clone()));
        r.finish_made(id);
        r.set_made(id, Arc::new(Recipe { light: 0.4, ..first.clone() }));
        let shown = |r: &Renderer| { let Some(Media::Made(m)) = r.media.get(&id) else { panic!() }; (m.coming.is_some(), m.ready.as_ref().unwrap().recipe.clone()) };
        assert!(matches!(shown(&r), (false, now) if now.light == 0.4));
        let mut out = r.offscreen_output(320, 180);
        let mut draw = |r: &mut Renderer| { r.render(&mut out, &scene(Fill::Living(id, [0.; 2]), None)); r.read_rgba(&out, AlphaMode::Opaque) };
        let layers = draw(&mut r);
        let work = ::background::ready("jumat-agung-tiga-salib").unwrap().recipe.clone();
        r.set_made(id, Arc::new(work.clone()));
        assert!(r.made_ready(id) && draw(&mut r) == layers, "the picture before stays up");
        // Changed again while the worker is busy: the last one wins.
        r.set_made(id, Arc::new(first.clone()));
        r.finish_made(id);
        assert_eq!(*shown(&r).1, first);
        r.set_made(id, Arc::new(work.clone()));
        r.finish_made(id);
        let drawn = draw(&mut r);
        assert_ne!(drawn, layers);
        // Another symbol or colour of a work is only other numbers.
        let mut other = work;
        other.art.as_mut().unwrap().palette = "pagi".into();
        r.set_made(id, Arc::new(other.clone()));
        assert!(matches!(shown(&r), (false, now) if *now == other));
        assert_ne!(draw(&mut r), drawn);
    }

    #[test]
    fn a_work_looks_the_same_until_something_goes_over_it() {
        let mut r = Renderer::for_slide_check(FONT.to_vec(), false);
        let mut out = r.offscreen_output(320, 180);
        let mut draw = |recipe: &Recipe, lyric: Option<&Slide>| {
            let id = r.add_made(Arc::new(recipe.clone()));
            r.finish_made(id);
            r.render(&mut out, &scene(Fill::Living(id, [0.; 2]), lyric));
            let px = r.read_rgba(&out, AlphaMode::Opaque);
            r.unload(id);
            px
        };
        let far = |a: &[u8], b: &[u8]| a.iter().zip(b).map(|(a, b)| u64::from(a.abs_diff(*b))).sum::<u64>() as f64 / a.len() as f64;
        for style in &::background::CATALOG.art.styles {
            let ready = ::background::CATALOG.ready.iter().find(|b| b.recipe.art.as_ref().is_some_and(|a| a.style == style.key)).unwrap();
            // The maker opens a work with these three at 0.
            let alone = Recipe { glow: 0., edge: 0., grain: 0., ..ready.recipe.clone() };
            let around = |more: &str| {
                let more = Recipe::parse(&format!(r#"{{"layers":[{{"kind":"asap","blend":1}}],"filters":[{more}]}}"#)).unwrap();
                Recipe { filters: more.filters, ..alone.clone() }
            };
            // One that is hidden changes nothing, and the picture does not jump when it is shown.
            let before = draw(&alone, None);
            let hidden = far(&before, &draw(&around(r#"{"kind":"buram","on":false}"#), None));
            assert!(hidden < 0.8, "{}: {hidden:.2}", ready.id);
            let blurred = far(&before, &draw(&around(r#"{"kind":"buram","amount":0.9}"#), None));
            assert!(blurred > hidden + 0.4, "{}: {blurred:.2}", ready.id);
            assert!(far(&before, &draw(&Recipe { hue: 120., ..alone.clone() }, None)) > 1., "{}", ready.id);
        }
    }
}
