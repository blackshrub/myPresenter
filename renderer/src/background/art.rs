//! The works of the church year. The GLSL files are those of the prototype the owner chose, so the app
//! shows the same picture; one shader per style draws the whole of it, straight to the output.
use super::*;

const HEAD: &str = include_str!("art/head.glsl");
const SHARED: &str = include_str!("art/shared.glsl");
const FOOT: &str = include_str!("art/foot.glsl");
const VERTEX: &str = "@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {
    return vec4(vec2(f32(i & 1u), f32(i >> 1u)) * 4.0 - 1.0, 0.0, 1.0);
}";
/// The style as saved libraries name it, and its shader. The stored names are Indonesian and stay as they are.
macro_rules! styles { ($($key:literal => $file:literal),* $(,)?) => { &[$(($key, $file, include_str!(concat!("art/", $file, ".glsl")))),*] }; }
const STYLES: &[(&str, &str, &str)] = styles![
    "air" => "water", "arsiran" => "hatching", "awan" => "clouds", "balik" => "backlit", "batu" => "stone", "cakra" => "horizon",
    "emas" => "lines", "gerhana" => "eclipse", "gradasi" => "gradient", "gravir" => "engraving", "hujan" => "rain",
    "kaca" => "ribbed_glass", "kertas" => "paper", "lilin" => "candles", "lorong" => "hall", "patri" => "stained_glass",
    "pemandangan" => "landscape", "pusaran" => "wind", "relief" => "relief", "satugaris" => "one_line", "sketsa" => "pencil",
    "tanaman" => "foliage", "titik" => "points", "ubin" => "tiles",
];

/// Per symbol, the distance to its outline and lines, its colours in stained glass, and a wide smooth distance.
const SYMBOLS: &[u8] = include_bytes!("../../../assets/backgrounds/art/symbols.webp");
const COLOURS: &[u8] = include_bytes!("../../../assets/backgrounds/art/tones.webp");
const FAR: &[u8] = include_bytes!("../../../assets/backgrounds/art/distance.bin");
/// Side of one symbol in FAR.
const FAR_CELL: u32 = 96;
const GRAIN: u32 = 256;

/// What every work shares.
pub(super) struct Works {
    bind: wgpu::BindGroupLayout,
    layout: wgpu::PipelineLayout,
    point: wgpu::Sampler,
    vertex: wgpu::ShaderModule,
    /// Read for the first work, then kept for the next one and every output.
    pictures: Mutex<Option<Arc<Pictures>>>,
}
pub(super) type Pictures = [wgpu::TextureView; 4];

impl Works {
    pub(super) fn new(device: &wgpu::Device) -> Self {
        let visibility = wgpu::ShaderStages::FRAGMENT;
        let entry = |binding, ty| wgpu::BindGroupLayoutEntry { binding, visibility, ty, count: None };
        let mut entries = vec![
            entry(0, wgpu::BindingType::Buffer { ty: wgpu::BufferBindingType::Uniform, has_dynamic_offset: false, min_binding_size: None }),
            entry(1, wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering)),
            entry(2, wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering)),
        ];
        entries.extend((3..7).map(|n| entry(n, wgpu::BindingType::Texture {
            sample_type: wgpu::TextureSampleType::Float { filterable: true }, view_dimension: wgpu::TextureViewDimension::D2, multisampled: false })));
        let bind = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor { label: Some("work"), entries: &entries });
        Self {
            layout: device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor { label: Some("work"), bind_group_layouts: &[Some(&bind)], immediate_size: 0 }),
            point: device.create_sampler(&wgpu::SamplerDescriptor { address_mode_u: wgpu::AddressMode::Repeat, address_mode_v: wgpu::AddressMode::Repeat, ..Default::default() }),
            vertex: module(device, VERTEX),
            pictures: Default::default(),
            bind,
        }
    }

    pub(super) fn pictures(&self, kit: &Kit) -> Result<Arc<Pictures>, Full> {
        let mut kept = self.pictures.lock().unwrap();
        if let Some(p) = &*kept { return Ok(p.clone()); }
        let read = |bytes| image::load_from_memory_with_format(bytes, image::ImageFormat::WebP).expect("a picture of the program");
        let (symbols, colours, grain) = (read(SYMBOLS), read(COLOURS), grain());
        let raw = |format, w, h, bytes: &[u8]| kit.device.create_texture_with_data(&kit.queue, &wgpu::TextureDescriptor {
            label: Some("work"), size: extent(w, h), mip_level_count: 1, sample_count: 1, dimension: wgpu::TextureDimension::D2,
            format, usage: wgpu::TextureUsages::TEXTURE_BINDING, texture_binding_view_dimension: None, view_formats: &[],
        }, Default::default(), bytes);
        let (cols, rows) = (::background::CATALOG.art.cols as u32, ::background::CATALOG.art.rows as u32);
        // The shaders read the symbols at their full size, a half and a quarter.
        let made = room(&kit.device, || [kit.upload(symbols, 3), kit.upload(colours, 1),
            raw(wgpu::TextureFormat::R16Float, cols * FAR_CELL, rows * FAR_CELL, FAR), raw(wgpu::TextureFormat::R8Unorm, GRAIN, GRAIN, &grain)])?;
        Ok(kept.insert(Arc::new(made.map(|t| t.create_view(&Default::default())))).clone())
    }

    /// Gives the pictures back when no background uses them.
    pub(super) fn release(&self) {
        self.pictures.lock().unwrap().take_if(|p| Arc::strong_count(p) == 1);
    }

    pub(super) fn pipeline(&self, device: &wgpu::Device, style: &str) -> wgpu::RenderPipeline {
        let shader = wgpu::ShaderSource::Glsl { shader: source(style).into(), stage: wgpu::naga::ShaderStage::Fragment, defines: &[] };
        let fragment = device.create_shader_module(wgpu::ShaderModuleDescriptor { label: Some(style), source: shader });
        pipeline(device, &self.layout, &self.vertex, &fragment, "main", RAW)
    }

    pub(super) fn group(&self, kit: &Kit, uniforms: &wgpu::Buffer, pictures: &Pictures) -> wgpu::BindGroup {
        let mut entries = vec![
            wgpu::BindGroupEntry { binding: 0, resource: uniforms.as_entire_binding() },
            wgpu::BindGroupEntry { binding: 1, resource: wgpu::BindingResource::Sampler(&kit.sampler) },
            wgpu::BindGroupEntry { binding: 2, resource: wgpu::BindingResource::Sampler(&self.point) },
        ];
        entries.extend(pictures.iter().zip(3..).map(|(v, binding)| wgpu::BindGroupEntry { binding, resource: wgpu::BindingResource::TextureView(v) }));
        kit.device.create_bind_group(&wgpu::BindGroupDescriptor { label: Some("work"), layout: &self.bind, entries: &entries })
    }
}

/// The shader of one style: shared.glsl without the declarations of a web page, and the style with its own name defined.
fn source(style: &str) -> String {
    let (_, file, body) = STYLES.iter().find(|(key, ..)| *key == style).unwrap_or_else(|| panic!("no shader for {style}"));
    let shared = SHARED.lines().filter(|l| !["#version", "precision ", "uniform "].iter().any(|p| l.starts_with(p)));
    let mut head = HEAD.lines();
    let version = head.next().unwrap_or_default().to_owned();
    let mut out = version + "\n#define " + &file.to_uppercase();
    for line in head.chain(shared).chain(body.lines()).chain(FOOT.lines()) {
        out.push('\n');
        out.push_str(line);
    }
    out
}

/// Grain with little in it that is larger than a pixel, the same as on the page of the prototype.
fn grain() -> Vec<u8> {
    let mut s = 7u64;
    let noise: Vec<f64> = (0..GRAIN * GRAIN).map(|_| { s = s * 16807 % 2147483647; f64::from((s as f64 / 2147483647.) as f32) }).collect();
    let at = |x: u32, y: u32| noise[((y % GRAIN) * GRAIN + x % GRAIN) as usize];
    (0..GRAIN).flat_map(|y| (0..GRAIN).map(move |x| (x, y))).map(|(x, y)| {
        let around = at(x + 1, y) + at(x + GRAIN - 1, y) + at(x, y + 1) + at(x, y + GRAIN - 1);
        (128. + 170. * (at(x, y) - around / 4.)).clamp(0., 255.) as u8
    }).collect()
}
