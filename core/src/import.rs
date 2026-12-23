//! A speaker's deck into the library (docs/import/pptx.md). Every slide becomes a picture, with its
//! text kept in Slide.source_text for search and the stage:
//! - PDF: the pages drawn by pdfium, exactly as the speaker exported them, and their text layer;
//! - PPTX: our reader for text, notes, fonts and builds, the font check, and the pictures from
//!   PowerPoint once its test on the church PC has passed (`powerpoint`), until then from our own
//!   renderer, recorded as pictures that may differ.
//!
//! It runs on a thread of its own with its own renderer, like the pre-service check, and hands the
//! finished presentation to the frame thread as an ordinary edit, so it is stored, searchable and
//! sent to every client like any other.

use api::{DeckUpdates, pb, pb::deck_progress::Phase};
mod repair;
mod layout;
mod native;
mod motion;
mod artwork;
pub(crate) use motion::{artwork, page_number, pptx_page, can_animate, phase_slide, phase_path};
pub use layout::preview_page;
pub use motion::rehearsal_step;
type SourceDeck = api::library::Entry<Presentation>;
mod font_bank;
pub(crate) mod canva;
mod canva_sync;
mod canva_media;
pub use canva_media::{MediaSync, copy_attachment};
pub(crate) mod drive;
pub use drive::import_remote_media;
mod canva_package;
pub use canva_package::prepare_package;
pub use canva_sync::CanvaSync;
use crate::rate::FrameRate;
use engine::model::{
    DeckImport, DeckPictures, Element, Group, MissingFont, PptxPhase, Presentation, Slide, SourceText,
};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, mpsc::Sender};

// Share connections by origin across imports. Credentials, deadlines and
// status handling belong to individual requests. Never follow a redirect.
fn import_agent() -> &'static ureq::Agent {
    static CLIENT: std::sync::LazyLock<ureq::Agent> = std::sync::LazyLock::new(|| {
        crate::help::claude::tls();
        ureq::Agent::config_builder().proxy(None).max_redirects(0).build().into()
    });
    &CLIENT
}

/// Picture width; the height follows the deck's shape.
const WIDTH: u32 = 1920;

pub(crate) fn folder<'a>(dir: &Path, doc: &'a Presentation) -> Option<&'a Path> {
    let Element::Image { path, .. } = doc.groups.first()?.slides.first()?.elements.first()? else {
        return None;
    };
    let path = Path::new(path).parent()?;
    let name = path.file_name()?.to_str()?;
    let suffix = name.strip_prefix(&doc.id)?;
    (path.parent()? == dir
        && (suffix.is_empty()
            || suffix
                .strip_prefix('-')
                .is_some_and(|id| id.len() == 16 && id.bytes().all(|b| b.is_ascii_hexdigit()))))
    .then_some(path)
}

type MediaTask = Box<dyn FnOnce() -> Result<api::Answer, pb::Error> + Send>;

/// One worker per kind of disk operation. A long file copy must not block
/// reading the shelf, and neither queue may wait on the Live frame thread.
pub struct MediaWorker {
    tx: std::sync::mpsc::SyncSender<(api::Reply, MediaTask)>,
    stopped: std::sync::mpsc::Receiver<()>,
}

impl MediaWorker {
    const WAITING: usize = 6;

    pub fn spawn(name: &str) -> Self {
        let (tx, rx) = std::sync::mpsc::sync_channel::<(api::Reply, MediaTask)>(Self::WAITING);
        let (done, stopped) = std::sync::mpsc::channel();
        if let Err(e) = std::thread::Builder::new().name(name.into()).spawn(move || {
            #[cfg(not(windows))]
            crate::prep::lower_priority();
            IMPORT_WORKER.set(true);
            loop {
                // Release the private graphics device after an idle editing session.
                let job = if IMPORT_DEVICE.with_borrow(Option::is_some) {
                    match rx.recv_timeout(std::time::Duration::from_secs(60)) {
                        Ok(job) => job,
                        Err(_) => {
                            IMPORT_DEVICE.take();
                            continue;
                        }
                    }
                } else if let Ok(job) = rx.recv() {
                    job
                } else {
                    break;
                };
                let (reply, task) = job;
                if reply.is_closed() { continue; }
                let _ = reply.send(crate::system::background_io(task));
            }
            // The disconnected receive above releases IMPORT_DEVICE on this thread.
            let _ = done.send(());
        }) {
            eprintln!("{name}: {e}");
        }
        Self { tx, stopped }
    }

    /// Close the import renderer before the other GPU devices and the process
    /// unload the driver. An active network download must not hold up exit.
    pub fn shutdown(self) -> bool {
        drop(self.tx);
        self.stopped.recv_timeout(std::time::Duration::from_secs(2)).is_ok()
    }

    pub fn submit(&self, reply: api::Reply, task: impl FnOnce() -> Result<api::Answer, pb::Error> + Send + 'static) {
        use std::sync::mpsc::TrySendError;
        let (reply, message) = match self.tx.try_send((reply, Box::new(task))) {
            Ok(()) => return,
            Err(TrySendError::Full((reply, _))) => (reply, "The media library is busy. Try again after a file finishes."),
            Err(TrySendError::Disconnected((reply, _))) => (reply, "The media library is unavailable."),
        };
        let _ = reply.send(Err(api::library::error(pb::ErrorCode::Rejected, message)));
    }
}

pub struct Imported {
    pub doc: Presentation,
    /// Typefaces the file carries that were usable (licence allowing), for the result.
    pub embedded_fonts: Vec<String>,
}

/// One bounded deck worker per booth. Several simultaneous imports must
/// not start competing rasterizers while Live is drawing a frame.
pub fn submit_deck(
    worker: &MediaWorker,
    queue: Sender<(api::Command, api::Reply)>,
    request: pb::ImportDeck,
    progress: DeckUpdates,
    docs: api::Library,
    rate: FrameRate,
    system_fonts: bool,
    dir: PathBuf,
    access: Option<Arc<crate::remote::Access>>,
    reply: api::Reply,
) {
    if !request.canva_url.is_empty() {
        progress.report(Phase::CanvaQueued, "", 0, 0);
    }
    worker.submit(reply, move || {
        let saved = run(&queue, &request, system_fonts, &dir, None, &progress, Some((&docs, rate)), access.as_deref())
            .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e))?;
        if !request.canva_url.is_empty() && let Some(access) = access {
            let id = &saved.presentation_id;
            canva_sync::register_link(&access, &dir.join(id), id);
        }
        Ok(pb::response::Result::DeckImported(saved))
    });
}

fn run(
    queue: &Sender<(api::Command, api::Reply)>,
    request: &pb::ImportDeck,
    system_fonts: bool,
    dir: &Path,
    source: Option<(&str, &str)>,
    progress: &DeckUpdates,
    booth: Option<(&api::Library, FrameRate)>,
    access: Option<&crate::remote::Access>,
) -> Result<pb::DeckImported, String> {
    let current = booth.and_then(|(docs, _)| docs.presentation(&request.source_id));
    if request.library.trim().is_empty() {
        return Err("choose a library for the deck".into());
    }
    if request.edit_base == 0
        && (!request.styles.is_empty()
            || !request.page_edits.is_empty()
            || !request.inserts.is_empty()
            || !request.removals.is_empty()
            || request.edit_card.is_some())
    {
        return Err("Select a cached PowerPoint.".into());
    }
    let imported = if !request.drive_url.is_empty() {
        drive::prepare(request, access, system_fonts, dir, progress)?
    } else if !request.canva_url.is_empty() {
        if !canva::valid_request(request) || source.is_some() { return Err("Canva: link".into()); }
        let (docs, rate) = booth.ok_or("Canva: link")?;
        let capture = canva::Progress::default();
        capture.watch(progress.clone());
        capture.phase(Phase::CanvaLink);
        let mut link = canva_sync::PublicLink::new(canva::resolve(&request.canva_url)?);
        if let Some(saved) = canva_sync::already_saved(docs, dir, &mut link, rate) {
            return Ok(saved);
        }
        let imported = match access.and_then(|a| canva_package::cached(a, dir, &mut link, rate, &capture)) {
            Some(saved) => saved,
            None => canva::prepare(&link.url, dir, rate, &capture)?,
        };
        capture.phase(Phase::Saving);
        imported
    } else if request.source_id.is_empty() {
        if !request.moves.is_empty() || request.source_revision != 0 || request.edit_base != 0 { return Err("Select a cached PowerPoint.".into()); }
        import_named(Path::new(&request.path), "PPT", system_fonts, dir, source, None, progress)?
    } else {
        repair::rebuild(dir, request, system_fonts, progress, current)?
    };
    if imported.doc.deck.as_ref().is_some_and(|d| matches!(d.pictures, DeckPictures::Renderer | DeckPictures::PowerPoint)) {
        progress.report(Phase::Saving, "", 0, 0);
    }
    if request.edit_base != 0 {
        native::commit(queue, dir, request, current.ok_or(native::CHANGED)?, imported, access)
    } else {
        save_deck(queue, imported, 0)
    }
}

fn save_deck(
    queue: &Sender<(api::Command, api::Reply)>, imported: Imported, base_revision: u64,
) -> Result<pb::DeckImported, String> {
    let doc = imported.doc;
    let edit = pb::EditPresentation {
        id: doc.id.clone(),
        base_revision,
        ops: vec![pb::PresentationOp {
            op: Some(pb::presentation_op::Op::Replace(
                api::convert::presentation(&doc),
            )),
        }],
        ..Default::default()
    };
    let (saved, answer) = api::reply_channel();
    queue
        .send((api::Command::EditPresentation(edit), saved))
        .map_err(|_| "the core is closing".to_owned())?;
    let revision = match answer.blocking_recv() {
        Ok(Ok(pb::response::Result::Done(d))) => d.revision,
        Ok(Err(e)) => return Err(e.message),
        _ => return Err("the core did not save the deck".into()),
    };
    Ok(deck_result(&doc, revision, imported.embedded_fonts))
}

pub fn plan_deck_id(id: &str, version: &str) -> String {
    format!("plan-deck-{id}-{version}")
}

/// Only use the binding from the booth's verified manifest, never the import request.
pub fn attachment_deck_id(file: &pb::PlanAttachment) -> String {
    if file.presentation_id.is_empty() {
        plan_deck_id(&file.id, &file.version)
    } else {
        file.presentation_id.clone()
    }
}

/// Reusing the same verified batch keeps one library entry. Replacing a
/// picture or changing the file order creates a different source.
pub fn plan_images_id(files: &[pb::PlanAttachment]) -> String {
    use sha2::{Digest, Sha256};
    let mut hash = Sha256::new();
    for file in files {
        hash.update(file.id.as_bytes());
        hash.update(file.version.as_bytes());
    }
    format!("images-{:x}", hash.finalize())
}

pub fn plan_images(
    queue: &Sender<(api::Command, api::Reply)>, files: &[(pb::PlanAttachment, PathBuf)],
    id: String, title: String, dir: &Path,
) -> Result<pb::DeckImported, String> {
    if !(1..=100).contains(&files.len()) || title.trim().is_empty() || title.chars().count() > 160 {
        return Err("Select images and name the presentation.".into());
    }
    let mut slides = Vec::with_capacity(files.len());
    for (file, path) in files {
        if !matches!(file.mime.as_str(), "image/png" | "image/jpeg" | "image/webp") ||
            !engine::model::is_picture(&file.name) {
            return Err("Select only image files for this presentation.".into());
        }
        // Use the booth decoder, so corrupt files are not accepted on headers alone.
        let (img, _) = crate::slides::picture(path).map_err(|_| "Check the selected images.".to_owned())?;
        let (w, h) = (img.width() as f32, img.height() as f32);
        slides.push(Slide {
            id: format!("{id}-s{}", slides.len() + 1), enabled: true,
            label: file.name.clone(), size: [w, h],
            elements: vec![Element::Image { group: String::new(),
                name: file.name.clone(), rect: [0., 0., w, h], opacity: 1.,
                path: copy_plan_media(path, &file.name, &dir.join("media"))?,
            }],
            ..Default::default()
        });
    }
    let group = Group { id: format!("{id}-g"), name: "Slides".into(), slides, ..Default::default() };
    let doc = Presentation { id, name: title, library: "PPT".into(), groups: vec![group], ..Default::default() };
    save_deck(queue, Imported { doc, embedded_fonts: vec![] }, 0)
}

pub fn plan_deck(
    queue: &Sender<(api::Command, api::Reply)>,
    path: &Path,
    file: &pb::PlanAttachment,
    system_fonts: bool,
    dir: &Path,
    progress: &DeckUpdates,
) -> Result<pb::DeckImported, String> {
    let id = attachment_deck_id(file);
    let request = pb::ImportDeck { path: path.to_string_lossy().into_owned(), library: "PPT".into(), ..Default::default() };
    run(queue, &request, system_fonts, dir, Some((&file.name, &id)), progress, None, None)
}

pub fn deck_result(doc: &Presentation, revision: u64, embedded_fonts: Vec<String>) -> pb::DeckImported {
    pb::DeckImported {
        presentation_id: doc.id.clone(),
        revision,
        slides: doc.groups.iter().map(|g| g.slides.len() as u32).sum(),
        deck: doc.deck.as_ref().map(api::convert::deck),
        pptx_pages: doc.groups.last().and_then(|g| g.slides.last()).and_then(pptx_page).unwrap_or_default(),
        pptx_transitions: doc.groups.iter().flat_map(|g| &g.slides).filter(|s| pptx_page(s).is_some()
            && motion::step(s) == 0 && s.transition.as_ref().is_some_and(|t| t.duration > 0.)).count() as u32,
        canva_pages: doc.groups.last().and_then(|g| g.slides.last())
            .and_then(canva::page_number).unwrap_or_default(),
        canva_clips: doc.groups.iter().flat_map(|g| &g.slides)
            .filter(|s| s.elements.len() == 2 && canva::page_number(s).is_some()).count() as u32,
        embedded_fonts,
        ..Default::default()
    }
}

/// One slide's picture, its text and what else the deck says about it.
struct Page {
    alpha: bool,
    clips: Vec<engine::import::pptx::Clip>,
    tracks: Vec<engine::import::pptx::Track>,
    picture: PathBuf,
    transition: Option<engine::model::Transition>,
    opening: Vec<PptxPhase>,
    steps: Vec<Vec<PptxPhase>>,
    size: [f32; 2],
    text: SourceText,
    title: String,
    notes: String,
    hidden: bool,
}

/// The deck at `path` as a presentation in `library`, its pictures written under `dir`.
pub fn import(
    path: &Path,
    library: &str,
    system_fonts: bool,
    dir: &Path,
) -> Result<Imported, String> {
    import_named(path, library, system_fonts, dir, None, None, &DeckUpdates::default())
}

fn import_named(
    path: &Path, library: &str, system_fonts: bool, dir: &Path, source: Option<(&str, &str)>,
    revision: Option<&repair::Revision<'_>>,
    progress: &DeckUpdates,
) -> Result<Imported, String> {
    let fresh;
    let bytes = if let Some(data) = revision.and_then(|r| r.native.as_ref()) {
        data.as_slice()
    } else {
        fresh = std::fs::read(path).map_err(|e| format!("{}: {e}", path.display()))?;
        fresh.as_slice()
    };
    let edits = revision.map(|r| r.history);
    let file = edits.map(|e| e.path.clone()).or_else(|| source.map(|(name, _)| name.to_owned()))
        .or_else(|| path.file_name().map(|f| f.to_string_lossy().into_owned())).unwrap_or_default();
    let name = Path::new(&file)
        .file_stem()
        .map_or(file.clone(), |f| f.to_string_lossy().into_owned());
    let id = source.map(|(_, id)| id.to_owned()).unwrap_or_else(|| format!("deck-{:016x}", unique(&file, bytes.len())));
    // Never overwrite files referenced by the current card or an active cue.
    let (id, out) = if let Some(copy) = revision.filter(|r| r.native.is_some()) {
        let out = dir.join(format!("{}-{:016x}", copy.id, unique("pptx", 0)));
        (copy.id.to_owned(), out)
    } else {
        let out = dir.join(&id);
        (id, out)
    };
    std::fs::create_dir_all(&out).map_err(|e| format!("{}: {e}", out.display()))?;
    let ext = path
        .extension()
        .map_or(String::new(), |e| e.to_string_lossy().to_lowercase());
    let mut review = repair::Review::default();
    let (pages, pictures, missing_fonts, embedded_fonts) = match ext.as_str() {
        "pdf" => {
            let pages = pdf(bytes, &out)?;
            std::fs::write(out.join("source.pdf"), bytes).map_err(|e| e.to_string())?;
            (pages, DeckPictures::Pdf, Vec::new(), Vec::new())
        }
        "pptx" => {
            let result = pptx(path, bytes, &out, system_fonts, revision, &mut review, progress)?;
            if source.is_none() && revision.is_none() && review.editable {
                native::register(&out, path).map_err(|_| "Cannot link the original PowerPoint.")?;
            }
            result
        }
        _ => {
            return Err(
                "only PDF and PowerPoint (.pptx) files can be imported; save a .ppt as .pptx first"
                    .into(),
            );
        }
    };
    if pages.is_empty() {
        return Err(format!("{file} has no slides"));
    }
    let slides = pages
        .into_iter()
        .enumerate()
        .flat_map(|(i, p)| {
            let base = Slide {
                id: format!("{id}-s{}", i + 1),
                label: if p.title.is_empty() {
                    format!("{}", i + 1)
                } else {
                    p.title
                },
                enabled: !p.hidden,
                size: p.size,
                elements: vec![Element::Image { group: String::new(),
                    name: "Slide".into(),
                    rect: [0.0, 0.0, p.size[0], p.size[1]],
                    path: p.picture.to_string_lossy().into_owned(),
                    opacity: 1.0,
                }],
                notes: p.notes,
                transition: p.transition,
                pptx_phases: p.opening,
                pptx_alpha: p.alpha,
                source_text: Some(p.text),
                ..Default::default()
            };
            if pictures == DeckPictures::Renderer {
                let mut cues = motion::expand(base, i + 1, p.steps);
                for track in p.tracks {
                    if let Some(cue) = cues.get_mut(track.step) {
                        cue.pptx_track = track.frames;
                    }
                }
                for clip in p.clips.into_iter().filter(|clip| !clip.failed) {
                    let Some(cue) = clip.start.and_then(|step| cues.get_mut(step)) else {
                        continue;
                    };
                    let file = out
                        .join("media")
                        .join(clip.file.replace('/', "_"))
                        .to_string_lossy()
                        .into_owned();
                    if clip.audio {
                        cue.pptx_audio.push(file);
                    } else {
                        cue.elements.push(Element::Video {
                            path: file,
                            rect: clip.rect,
                            opacity: 1.,
                            looping: false,
                            name: "PowerPoint".into(),
                        });
                    }
                }
                cues
            } else {
                vec![base]
            }
        })
        .collect();
    Ok(Imported {
        doc: Presentation {
            id: id.clone(),
            name,
            library: library.to_owned(),
            groups: vec![Group {
                id: format!("{id}-g"),
                name: "Slides".into(),
                slides,
                ..Default::default()
            }],
            deck: Some(DeckImport {
                file,
                original_id: edits.map(|e| e.source_id.clone()).unwrap_or_default(),
                pictures,
                missing_fonts,
                editable_source: review.editable,
                review_pages: review.complex,
                overflow_pages: review.overflow,
            }),
            ..Default::default()
        },
        embedded_fonts,
    })
}

fn unique(file: &str, len: usize) -> u64 {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    (file, len, std::time::SystemTime::now()).hash(&mut h);
    h.finish()
}

fn save_png(path: &Path, rgba: &[u8], w: u32, h: u32) -> Result<(), String> {
    image::save_buffer(path, rgba, w, h, image::ExtendedColorType::Rgba8)
        .map_err(|e| format!("{}: {e}", path.display()))
}

// ------------------------------------------------------------------------------------------ PDF

/// pdfium, from next to myPresenter (the installer puts pdfium.dll there), MYPRESENTER_PDFIUM, or
/// the system.
fn pdfium() -> Result<pdfium_render::prelude::Pdfium, String> {
    use pdfium_render::prelude::{Pdfium, PdfiumError};
    let dirs = std::env::var_os("MYPRESENTER_PDFIUM")
        .map(PathBuf::from)
        .into_iter()
        .chain(
            std::env::current_exe()
                .ok()
                .and_then(|e| {
                    let dir = e.parent()?;
                    if cfg!(target_os = "macos") {
                        Some(dir.parent()?.join("Frameworks"))
                    } else {
                        Some(dir.to_path_buf())
                    }
                }),
        );
    let candidates = dirs
        .map(|dir| Pdfium::bind_to_library(Pdfium::pdfium_platform_library_name_at_path(&dir)))
        .chain(std::iter::once_with(Pdfium::bind_to_system_library));
    for bindings in candidates {
        match bindings {
            Ok(b) => return Ok(Pdfium::new(b)),
            // pdfium-render keeps the bindings for the process even after the
            // last import worker drops its handle. Reattach to that library.
            Err(PdfiumError::PdfiumLibraryBindingsAlreadyInitialized) => return Ok(Pdfium::default()),
            Err(_) => continue,
        }
    }
    Err("PDFium is unavailable at the booth.".into())
}

fn pdf(bytes: &[u8], out: &Path) -> Result<Vec<Page>, String> {
    use pdfium_render::prelude::PdfRenderConfig;
    let pdfium = pdfium()?;
    let doc = pdfium
        .load_pdf_from_byte_slice(bytes, None)
        .map_err(|e| format!("not a readable PDF: {e}"))?;
    let mut pages = Vec::new();
    for (i, page) in doc.pages().iter().enumerate() {
        let bmp = page
            .render_with_config(&PdfRenderConfig::new().set_target_width(WIDTH as i32))
            .map_err(|e| format!("page {}: {e}", i + 1))?;
        let img = bmp
            .as_image()
            .map_err(|e| format!("page {}: {e}", i + 1))?
            .into_rgba8();
        let picture = out.join(format!("{:03}.png", i + 1));
        save_png(&picture, &img, img.width(), img.height())?;
        let text =
            engine::import::pdf::source_text(&page.text().map(|t| t.all()).unwrap_or_default());
        pages.push(Page {
            alpha: false,
            clips: Vec::new(),
            tracks: Vec::new(),
            picture,
            transition: None,
            opening: vec![],
            steps: vec![],
            size: [
                WIDTH as f32,
                WIDTH as f32 * img.height() as f32 / img.width().max(1) as f32,
            ],
            title: text.paragraphs.first().cloned().unwrap_or_default(),
            text,
            notes: String::new(),
            hidden: false,
        });
    }
    Ok(pages)
}

// ----------------------------------------------------------------------------------------- PPTX

// The bounded import worker owns its device. It is never shared with Live.
// Drop the renderer on failure, and never retain a deck's media or fonts.
thread_local! {
    // Only the worker above drains its device before thread teardown.
    // Direct imports must drop it while wgpu's thread-local state is alive.
    static IMPORT_WORKER: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
    static IMPORT_DEVICE: std::cell::RefCell<Option<(bool, Box<renderer::Renderer>)>> = const { std::cell::RefCell::new(None) };
}

fn bundled_font() -> Vec<u8> {
    include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec()
}

fn import_device(system_fonts: bool) -> Box<renderer::Renderer> {
    match IMPORT_DEVICE.take() {
        Some((system, device)) if system == system_fonts => device,
        _ => Box::new(renderer::Renderer::for_slide_check(bundled_font(), system_fonts)),
    }
}

fn keep_device(mut device: Box<renderer::Renderer>, system_fonts: bool) {
    if !IMPORT_WORKER.get() { return; }
    device.reset_import(bundled_font(), system_fonts);
    IMPORT_DEVICE.set(Some((system_fonts, device)));
}

type PptxResult = (Vec<Page>, DeckPictures, Vec<MissingFont>, Vec<String>);

fn pptx(path: &Path, bytes: &[u8], out: &Path, system_fonts: bool, revision: Option<&repair::Revision<'_>>, review: &mut repair::Review, progress: &DeckUpdates) -> Result<PptxResult, String> {
    progress.report(Phase::Checking, "", 0, 0);
    let edits = revision.filter(|r| r.native.is_none()).map(|r| r.history);
    let mut deck = engine::import::pptx::read(bytes)?;
    let mut r = import_device(system_fonts);
    if let Some(edits) = edits {
        repair::apply(&mut deck, edits)?;
    }
    let (mut missing, embedded) = font_check(&deck, &mut r);
    // The installed app enables system fonts. Deterministic test renders
    // with only bundled fonts must stay independent of the machine and network.
    if system_fonts && !missing.is_empty() {
        font_bank::resolve(&out.with_file_name("font-cache"), &mut deck, &mut missing, &mut r, Some(progress));
    }
    if edits.is_some_and(|e| e.fonts.iter().any(|f| !r.has_font(&f.replacement))) {
        return Err("The selected font is unavailable on this booth.".into());
    }
    // A restored pre-build deck must not acquire extra cues during a text edit.
    // Give new decks a bounded expansion even for untrusted timing XML.
    let mut available = 250usize.saturating_sub(deck.slides.len());
    for page in &mut deck.slides {
        if page.snapshots() - 1 > available || revision.is_some_and(|r| !r.play_steps) {
            page.simplified_motion |= page.snapshots() > 1;
            page.opening = Default::default();
            page.builds.clear();
            page.missing_media |= !page.clips.is_empty();
            page.clips.clear();
            page.tracks.clear();
        }
        available -= page.snapshots() - 1;
    }
    repair::inspect(&deck, &mut missing, &mut r, review);
    review.editable = repair::cache(out, bytes, edits).is_ok();
    if revision.is_some() && !review.editable { return Err("Could not save the revised PowerPoint source.".into()); }
    let height = (WIDTH as f32 * deck.size_emu[1] as f32 / deck.size_emu[0].max(1) as f32).round();
    let (pictures, kind) = match revision.is_none().then(|| powerpoint(path, out)) {
        Some(Ok(p)) if p.len() == deck.slides.len() => (p, DeckPictures::PowerPoint),
        _ => (
            render(&mut deck, out, &mut r, height as u32, progress,
                path, &revision.map(|v| v.reusable(&missing, review)).unwrap_or_default())?,
            DeckPictures::Renderer,
        ),
    };
    // An embedded picture can exist in the ZIP but fail to decode. Flag only
    // pages affected by a confirmed failure, never a pending media request.
    for (i, page) in deck.slides.iter().enumerate() {
        if page.missing_media && !review.complex.contains(&(i as u32 + 1)) {
            review.complex.push(i as u32 + 1);
        }
    }
    review.complex.sort_unstable();
    keep_device(r, system_fonts);
    let pages = deck
        .slides
        .into_iter()
        .zip(pictures)
        .map(|(s, picture)| Page {
            alpha: s.slide.pptx_alpha,
            clips: s.clips,
            tracks: s.tracks,
            picture,
            transition: s.slide.transition,
            opening: s.opening.timings(),
            steps: s.builds.into_iter().map(|b| b.timings()).collect(),
            size: [WIDTH as f32, height],
            text: SourceText {
                clicks: if s.appear.iter().any(|&c| c > 0) {
                    s.appear
                } else {
                    Vec::new()
                },
                paragraphs: s.paragraphs,
            },
            title: s.title,
            notes: s.notes,
            hidden: s.hidden,
        })
        .collect();
    Ok((pages, kind, missing, embedded))
}

/// The fonts the deck's text uses that this computer lacks and the file does not carry, with the
/// slides that use them; and the usable embedded ones, which `r` can draw from now on. Text in a
/// missing font reflows in every program, PowerPoint included.
fn font_check(
    deck: &engine::import::pptx::Deck,
    r: &mut renderer::Renderer,
) -> (Vec<MissingFont>, Vec<String>) {
    let mut used: BTreeMap<&str, Vec<u32>> = BTreeMap::new();
    for (i, s) in deck.slides.iter().enumerate() {
        for f in &s.fonts {
            used.entry(f.as_str()).or_default().push(i as u32 + 1);
        }
    }
    let installed: Vec<bool> = used.keys().map(|f| r.has_font(f)).collect();
    let mut embedded: Vec<String> = Vec::new();
    for e in &deck.embedded {
        if let Some(data) = &e.data {
            r.add_font(data.clone());
            if !embedded.contains(&e.typeface) {
                embedded.push(e.typeface.clone());
            }
        }
    }
    let missing = used
        .into_iter()
        .zip(installed)
        .filter(|((family, _), installed)| {
            !installed && !embedded.iter().any(|e| e.eq_ignore_ascii_case(family))
        })
        .map(|((family, slides), _)| MissingFont {
            substitutes: Vec::new(),
            family: family.to_owned(),
            slides,
        })
        .collect();
    (missing, embedded)
}

/// PowerPoint's own pictures of every slide, on a never-shown desktop (tools/pptx-bench/powerpoint.ps1).
// shortcut: not enabled until that script's test passes on the church PC (docs/import/pptx.md, The
// PowerPoint test); then this runs its export and the deck's pictures are PowerPoint's
fn powerpoint(_path: &Path, _out: &Path) -> Result<Vec<PathBuf>, String> {
    Err("PowerPoint export is not enabled yet".into())
}

/// Check the start of each embedded stream once per job. This runs off-air,
/// without opening an output device. The poster alone cannot prove playability.
pub fn check_pptx_clips(pages: &mut [engine::import::pptx::DeckSlide], dir: &Path) {
    let mut results = BTreeMap::new();
    for page in pages {
        for clip in &mut page.clips {
            let ok = results.entry((clip.file.clone(), clip.audio)).or_insert_with(|| {
                let path = dir.join(clip.file.replace('/', "_"));
                if !clip.audio {
                    match renderer::video::poster(&path, false, Default::default()) {
                        Ok(video) if !video.has_audio_track => return true,
                        Ok(_) => {}
                        Err(_) => return false,
                    }
                }
                // Silence is valid. Test for decoded samples, never amplitude.
                audio::Source::open(&path, 30., false)
                    .is_ok_and(|mut audio| audio.read(&mut [0.; 64]) > 0 && audio.error().is_none())
            });
            clip.failed = !*ok;
            if clip.failed {
                page.missing_media = true;
            }
        }
    }
}

/// Our renderer's picture of every slide from the reader's elements.
fn render(
    deck: &mut engine::import::pptx::Deck,
    out: &Path,
    r: &mut renderer::Renderer,
    height: u32,
    progress: &DeckUpdates,
    source: &Path,
    reuse: &[u32],
) -> Result<Vec<PathBuf>, String> {
    let total = deck.slides.len() as u32;
    progress.report(Phase::Rendering, "", 0, total);
    let media = out.join("media");
    std::fs::create_dir_all(&media).map_err(|e| format!("{}: {e}", media.display()))?;
    for (part, data) in &deck.media {
        if !part.starts_with("ppt/") || part.contains(['\\', ':', '\0']) {
            return Err("PowerPoint media has an invalid filename.".into());
        }
        let file = media.join(part.replace('/', "_"));
        std::fs::write(&file, data).map_err(|e| format!("{}: {e}", file.display()))?;
    }
    check_pptx_clips(&mut deck.slides, &media);
    let mut target = r.output(WIDTH, height);
    let mut cache = crate::slides::Media::default();
    let mut pictures = Vec::new();
    for (i, s) in deck.slides.iter_mut().enumerate() {
        let name = format!("{:03}.png", i + 1);
        let picture = out.join(&name);
        let count = s.builds.len();
        let frames = motion::frames(s);
        if !s.slide.pptx_alpha && s.clips.is_empty() && s.tracks.is_empty() && reuse.binary_search(&(i as u32 + 1)).is_ok() && frames.iter().all(|frame| {
            let prior = frame.file(&source.with_file_name(&name), count);
            let next = frame.file(&picture, count);
            image::image_dimensions(&prior).ok() == Some((WIDTH, height))
                && std::fs::copy(prior, next).is_ok_and(|n| n > 0)
        }) {
            pictures.push(picture);
            progress.report(Phase::Rendering, "", pictures.len() as u32, total);
            continue;
        }
        for e in &mut s.slide.elements {
            if let Element::Image { path, .. } = e
                && let Some(p) = path.strip_prefix("pptx:")
            {
                *path = media
                    .join(p.replace('/', "_"))
                    .to_string_lossy()
                    .into_owned();
            }
        }
        let mut prior = Vec::new();
        for (n, frame) in frames.iter().enumerate() {
            let id = (i as u64 + 1) << 16 | n as u64;
            let slide = if frames.len() == 1
                && s.tracks.is_empty()
                && s.rich.is_empty()
                && s.gradients.is_empty()
                && s.background_gradient.is_none()
            {
                let (w, h) = (WIDTH as f32, height as f32);
                let (mut slide, complete) = crate::slides::render_slide(&s.slide, id, w, h, &mut cache);
                if !complete {
                    cache.finish(r);
                    slide = crate::slides::render_slide(&s.slide, id, w, h, &mut cache).0;
                }
                slide
            } else {
                motion::frame(s, frame, id, r, &mut cache, height)?
            };
            r.render(
                &mut target,
                &renderer::Scene {
                    slide_media: &[],
                    background: Some(renderer::Fill::Color([0.0, 0.0, 0.0, 1.0])),
                    slide: renderer::SlideState {
                        current: Some(&slide),
                        previous: None,
                        progress: 1.0,
                        transition: renderer::Transition::Cut,
                    },
                    props: None,
                    message: None,
                    backdrop: None,
                    column: &[],
                },
            );
            let px = r.read_rgba(&target, renderer::AlphaMode::Opaque);
            if let Some(timing) = frame.timing(s).filter(|p| motion::directional(p)) {
                timing.bounds = motion::changed_area(&prior, &px, WIDTH);
            }
            let path = frame.file(&picture, count);
            save_png(&path, &px, WIDTH, height)?;
            if !s.tracks.is_empty() && frame.last {
                motion::save_track(s, frame, &path, id, r, &mut cache, &mut target, height)?;
            }
            if s.slide.pptx_alpha || !s.clips.is_empty() {
                motion::save_outputs(s, frame, &path, &px, id, r, &mut cache, &mut target, height)?;
            }
            prior = px;
        }
        s.missing_media |= s
            .slide
            .elements
            .iter()
            .any(|item| matches!(item, Element::Image {path, ..} if cache.missing(path)));
        pictures.push(picture);
        progress.report(Phase::Rendering, "", pictures.len() as u32, total);
    }
    Ok(pictures)
}

// A restored library can refer to Windows files even on another platform.
// Keep both the lookup key and the actual file check on the original path.
fn shelf_name(path: &str) -> Option<String> {
    let file = path.rsplit(['/', '\\']).next()?;
    Some(Path::new(file).file_stem()?.to_string_lossy().into_owned())
}

/// The reusable media in the managed folder and referenced by the library.
pub fn media_shelf(dir: &Path, docs: &api::Library, playlists: &[engine::model::PlaylistNode]) -> Vec<api::pb::MediaAsset> {
    use engine::model::{Action, PlaylistItem, PlaylistNode};
    use std::collections::BTreeSet;

    fn collect(node: &PlaylistNode, paths: &mut BTreeSet<String>, backgrounds: &mut BTreeSet<String>) {
        for item in &node.items {
            match item {
                PlaylistItem::Media { path, .. } => { paths.insert(path.clone()); }
                PlaylistItem::Presentation { background_path: Some(path), .. } => { backgrounds.insert(path.clone()); }
                _ => {}
            }
        }
        for child in &node.children {
            collect(child, paths, backgrounds);
        }
    }

    let mut paths = BTreeSet::new();
    let mut backgrounds = BTreeSet::new();
    if let Ok(files) = dir.join("backgrounds").read_dir() {
        backgrounds.extend(files.flatten().filter(|f| f.file_type().is_ok_and(|t| t.is_file()))
            .map(|f| f.path().to_string_lossy().into_owned()));
    }
    if let Ok(files) = dir.read_dir() {
        for f in files.flatten() {
            if f.file_type().is_ok_and(|t| t.is_file()) {
                paths.insert(f.path().to_string_lossy().into_owned());
            }
        }
    }
    for node in playlists.iter().chain(docs.playlists()) {
        collect(node, &mut paths, &mut backgrounds);
    }
    for segment in docs.rundowns().into_iter().flat_map(|r| r.segments).chain(
        docs.templates().into_iter().flat_map(|t| t.segments)
    ) {
        if let Some(media) = segment.media {
            if let Some(logo) = media.logo { paths.insert(logo.path); }
            if !media.background_path.is_empty() { backgrounds.insert(media.background_path); }
        }
        for item in segment.items {
            match item.kind {
                Some(api::pb::item::Kind::Media(media)) => { paths.insert(media.path); }
                Some(api::pb::item::Kind::Presentation(p)) => backgrounds.extend(p.background_path),
                _ => {}
            }
        }
    }
    for entry in docs.presentations() {
        for group in &entry.doc.groups {
            for slide in &group.slides {
                for action in &slide.actions {
                    if let Action::Media { path, foreground, .. } = action {
                        if !*foreground { backgrounds.insert(path.clone()); }
                        else { paths.insert(path.clone()); }
                    }
                }
            }
        }
    }
    let mut out: Vec<_> = paths.union(&backgrounds).filter_map(|path| {
        let file = Path::new(&path);
        let ext = file.extension()?.to_str()?.to_ascii_lowercase();
        let video = crate::videos::is_video(&path);
        if !video && !matches!(ext.as_str(), "png" | "jpg" | "jpeg" | "gif" | "webp" | "bmp") {
            return None;
        }
        let name = shelf_name(path)?;
        Some(api::pb::MediaAsset {
            video, missing: !file.is_file(), name, path: path.clone(), background: backgrounds.contains(path),
            collection: String::new(), foreground: paths.contains(path),
        })
    }).collect();
    out.sort_by_cached_key(|asset| asset.name.to_lowercase());
    out
}

/// Audio has its own shelf: a soundtrack must not appear as a still picture.
pub fn music_shelf(dir: &Path, docs: &api::Library) -> Vec<api::pb::MediaAsset> {
    use api::pb::{self, playlist_item::Kind};
    use std::collections::BTreeSet;
    fn collect(node: &pb::PlaylistNode, paths: &mut BTreeSet<String>) {
        for item in &node.items {
            if let Some(Kind::Media(m)) = &item.kind { paths.insert(m.path.clone()); }
        }
        for child in &node.children { collect(child, paths); }
    }
    let mut paths = BTreeSet::new();
    if let Ok(files) = dir.read_dir() {
        paths.extend(files.flatten().filter(|f| f.file_type().is_ok_and(|t| t.is_file()))
            .map(|f| f.path().to_string_lossy().into_owned()));
    }
    for node in docs.audio_playlists.iter() { collect(node, &mut paths); }
    for segment in docs.rundowns().into_iter().flat_map(|r| r.segments)
        .chain(docs.templates().into_iter().flat_map(|t| t.segments))
    {
        if let Some(media) = segment.media { paths.extend(media.music_tracks); }
    }
    let mut out: Vec<_> = paths.into_iter().filter(|p| engine::model::is_soundtrack(p)).filter_map(|path| {
        let file = Path::new(&path);
        Some(pb::MediaAsset {
            name: shelf_name(&path)?,
            missing: !file.is_file(), path, ..Default::default()
        })
    }).collect();
    out.sort_by_cached_key(|asset| asset.name.to_lowercase());
    out
}

/// User labels live alongside the managed shelf. Renaming a collection never changes an asset path.
#[derive(Clone)]
pub struct MediaCollections {
    file: PathBuf,
    edits: Arc<Mutex<()>>,
}

impl MediaCollections {
    pub fn new(imports: &Path) -> Self {
        Self { file: imports.join("media-collections.json"), edits: Arc::default() }
    }

    fn read(&self) -> std::io::Result<BTreeMap<String, String>> {
        match std::fs::read(&self.file) {
            Ok(bytes) => Ok(serde_json::from_slice(&bytes)?),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(BTreeMap::new()),
            Err(e) => Err(e),
        }
    }

    pub fn populate(&self, assets: &mut [pb::MediaAsset]) {
        match self.read() {
            Ok(labels) => {
                for asset in assets {
                    if let Some(label) = labels.get(&asset.path) {
                        asset.collection.clone_from(label);
                    }
                }
            }
            Err(e) => eprintln!("media collection labels unavailable: {e}"),
        }
    }

    pub fn set(&self, edit: pb::SetMediaCollection, assets: &[pb::MediaAsset]) -> std::io::Result<()> {
        use std::io::{Error, ErrorKind, Write};
        let name = edit.collection.trim();
        if name.chars().count() > 80 || name.chars().any(char::is_control) || edit.paths.is_empty() {
            return Err(Error::new(ErrorKind::InvalidInput, "Invalid collection name or empty selection"));
        }
        let shelf_paths: std::collections::HashSet<_> = assets.iter().map(|asset| asset.path.as_str()).collect();
        if edit.paths.iter().any(|path| !shelf_paths.contains(path.as_str())) {
            return Err(Error::new(ErrorKind::NotFound, "A selected file is no longer on the media shelf"));
        }

        let _guard = self.edits.lock().expect("collection writer");
        let mut labels = self.read()?;
        let key = name.to_lowercase();
        let name = labels.values().find(|label| label.to_lowercase() == key)
            .cloned().unwrap_or_else(|| name.to_owned());
        for path in edit.paths {
            if name.is_empty() { labels.remove(&path); }
            else { labels.insert(path, name.clone()); }
        }

        std::fs::create_dir_all(self.file.parent().expect("collection directory"))?;
        let staging = self.file.with_extension(format!("{}.tmp", api::new_token()));
        let result = (|| {
            let mut file = std::fs::File::create_new(&staging)?;
            file.write_all(&serde_json::to_vec(&labels)?)?;
            file.sync_all()?;
            drop(file);
            std::fs::rename(&staging, &self.file)
        })();
        if result.is_err() { let _ = std::fs::remove_file(&staging); }
        result
    }
}

/// Copies a picture or video into `dir` (the imports' media folder) under its own name, or the name
/// with " 2", " 3"... when another file has it; the same file again is not copied twice. The copy's path.
pub fn copy_media(from: &Path, dir: &Path) -> Result<String, String> {
    copy_media_as(from, from, dir)
}

pub fn copy_plan_media(from: &Path, name: &str, dir: &Path) -> Result<String, String> {
    let name = Path::new(name);
    if name.file_name() != Some(name.as_os_str()) { return Err("Invalid attachment name".into()); }
    let stem = name.file_stem().unwrap_or_default().to_string_lossy().to_ascii_uppercase();
    let reserved = matches!(stem.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        || stem.strip_prefix("COM").or_else(|| stem.strip_prefix("LPT"))
            .is_some_and(|digit| digit.len() == 1 && digit.as_bytes()[0].is_ascii_digit());
    if cfg!(windows) && reserved {
        return copy_media_as(from, Path::new(&format!("myPlan-{}", name.display())), dir);
    }
    copy_media_as(from, name, dir)
}

fn copy_media_as(from: &Path, name: &Path, dir: &Path) -> Result<String, String> {
    use std::sync::{Mutex, atomic::{AtomicU64, Ordering}};
    static COPIES: Mutex<()> = Mutex::new(());
    static TEMP_ID: AtomicU64 = AtomicU64::new(0);
    let _copy = COPIES.lock().unwrap_or_else(|poisoned| poisoned.into_inner());
    let source = std::fs::metadata(from).map_err(|e| format!("{}: {e}", from.display()))?;
    if !source.is_file() {
        return Err(format!("{} is not a file", from.display()));
    }
    std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let stem = name.file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default();
    let ext = name.extension().map(|e| format!(".{}", e.to_string_lossy())).unwrap_or_default();
    for n in 1.. {
        let name = if n == 1 { format!("{stem}{ext}") } else { format!("{stem} {n}{ext}") };
        let to = dir.join(name);
        match std::fs::metadata(&to) {
            Ok(m) if m.is_file() && m.len() == source.len()
                && same_media(from, &to, source.len()).unwrap_or(false) =>
            {
                return Ok(to.to_string_lossy().into_owned());
            }
            Ok(_) => continue,
            Err(_) => {
                // The media shelf sees the destination name only after the file is complete.
                let temporary = dir.join(format!(
                    ".media-copy-{}-{}.part",
                    std::process::id(),
                    TEMP_ID.fetch_add(1, Ordering::Relaxed)
                ));
                let copied = std::fs::copy(from, &temporary).and_then(|_| std::fs::rename(&temporary, &to));
                if let Err(e) = copied {
                    let _ = std::fs::remove_file(&temporary);
                    return Err(format!("{}: {e}", to.display()));
                }
                return Ok(to.to_string_lossy().into_owned());
            }
        }
    }
    unreachable!()
}

fn same_media(first: &Path, second: &Path, mut remaining: u64) -> std::io::Result<bool> {
    use std::io::Read;
    let (mut first, mut second) = (std::fs::File::open(first)?, std::fs::File::open(second)?);
    let mut a = [0; 64 * 1024];
    let mut b = [0; 64 * 1024];
    while remaining != 0 {
        let len = remaining.min(a.len() as u64) as usize;
        first.read_exact(&mut a[..len])?;
        second.read_exact(&mut b[..len])?;
        if a[..len] != b[..len] {
            return Ok(false);
        }
        remaining -= len as u64;
    }
    Ok(true)
}

#[cfg(test)]
mod media_tests {
    use super::*;

    #[test]
    #[ignore = "requires a GPU or software Vulkan adapter"]
    fn a_direct_import_releases_the_graphics_device_before_the_thread_exits() {
        std::thread::spawn(|| {
            keep_device(import_device(false), false);
            assert!(IMPORT_DEVICE.with_borrow(Option::is_none));
        }).join().unwrap();
    }

    #[test]
    #[ignore = "requires a GPU or software Vulkan adapter"]
    fn shutdown_releases_the_cached_import_device_before_returning() {
        let worker = MediaWorker::spawn("test import");
        let (reply, saved) = api::reply_channel();
        worker.submit(reply, || {
            keep_device(import_device(false), false);
            assert!(IMPORT_DEVICE.with_borrow(Option::is_some));
            Ok(api::done(0))
        });
        assert!(saved.blocking_recv().unwrap().is_ok());
        assert!(worker.shutdown());
    }

    #[test]
    fn pptx_media_probes_distinguish_valid_silence_from_a_truncated_stream() {
        use engine::import::pptx::{Clip, DeckSlide};
        let dir = std::env::temp_dir().join(format!("mp-pptx-media-{}", api::new_token()));
        std::fs::create_dir(&dir).unwrap();
        let path = dir.join("ppt_media_sound.wav");
        // A quarter second of 16-bit, mono silence at 8000 Hz.
        let mut wav = b"RIFF\xc4\x0f\0\0WAVEfmt \x10\0\0\0\x01\0\x01\0\x40\x1f\0\0\x80\x3e\0\0\x02\0\x10\0data\xa0\x0f\0\0".to_vec();
        wav.resize(4044, 0);
        let page = || {
            let mut slide = DeckSlide::default();
            slide.clips.push(Clip {
                id: 1, overlay_start: 0, rect: [0.; 4], file: "ppt/media/sound.wav".into(),
                audio: true, failed: false, start: Some(1),
            });
            slide
        };
        std::fs::write(&path, &wav).unwrap();
        let mut good = [page(), page()];
        check_pptx_clips(&mut good, &dir);
        assert!(good.iter().all(|s| !s.missing_media && !s.clips[0].failed));
        std::fs::write(&path, &wav[..24]).unwrap();
        let mut broken = [page()];
        check_pptx_clips(&mut broken, &dir);
        assert!(broken[0].missing_media && broken[0].clips[0].failed);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn a_busy_copy_worker_never_blocks_the_shelf_or_the_cue_thread() {
        let copy = MediaWorker::spawn("test copy");
        let shelf = MediaWorker::spawn("test shelf");
        let (started, ready) = std::sync::mpsc::channel();
        let (release, blocked) = std::sync::mpsc::channel();
        let (reply, active) = api::reply_channel();
        copy.submit(reply, move || {
            started.send(()).unwrap();
            blocked.recv_timeout(std::time::Duration::from_secs(4)).unwrap();
            Ok(api::done(0))
        });
        ready.recv_timeout(std::time::Duration::from_secs(2)).unwrap();
        let mut waiting = Vec::new();
        for _ in 0..MediaWorker::WAITING {
            let (reply, answer) = api::reply_channel();
            copy.submit(reply, || Ok(api::done(0)));
            waiting.push(answer);
        }
        let (reply, mut busy) = api::reply_channel();
        copy.submit(reply, || panic!("a rejected copy must never start"));
        assert!(matches!(api::poll_reply(&mut busy), Some(Err(e)) if e.code == pb::ErrorCode::Rejected as i32));
        let (reply, list) = api::reply_channel();
        shelf.submit(reply, || Ok(api::done(0)));
        assert!(list.blocking_recv().unwrap().is_ok());
        release.send(()).unwrap();
        assert!(active.blocking_recv().unwrap().is_ok());
        for answer in waiting { assert!(answer.blocking_recv().unwrap().is_ok()); }
    }

    #[test]
    #[ignore = "needs the PDFium runtime, e.g. MYPRESENTER_PDFIUM"]
    fn pdf_workers_can_reopen_the_library_after_success_and_failure() {
        let open = || {
            let path = Path::new(env!("CARGO_MANIFEST_DIR")).join("../tools/pptx-bench/decks/church30-libreoffice.pdf");
            let pdfium = pdfium().unwrap();
            let doc = pdfium.load_pdf_from_file(&path, None).unwrap();
            assert_eq!(doc.pages().len(), 30);
        };
        std::thread::spawn(open).join().unwrap();
        assert!(pdf(b"not a PDF", Path::new("")).err().unwrap().starts_with("not a readable PDF"));
        let other = std::thread::spawn(open);
        open();
        other.join().unwrap();
    }

    #[test]
    fn shelf_names_keep_the_title_without_the_other_computers_folders() {
        assert_eq!(shelf_name(r"D:\Media\Pujian\Intro.02.mp4").as_deref(), Some("Intro.02"));
        assert_eq!(shelf_name(r"\\Booth\Audio\Lagu.mp3").as_deref(), Some("Lagu"));
        assert_eq!(shelf_name("/media/Sunday/Langit.jpg").as_deref(), Some("Langit"));
    }

    #[test]
    fn using_a_background_on_a_card_preserves_both_shelf_roles_and_one_path() {
        use engine::model::{PlaylistItem, PlaylistNode};
        let dir = std::env::temp_dir().join(format!("mp-shared-{}", api::new_token()));
        let shared = dir.join("backgrounds/shared.mp4");
        std::fs::create_dir_all(dir.join("backgrounds")).unwrap();
        std::fs::write(&shared, b"both").unwrap();
        std::fs::write(dir.join("backgrounds/sky.jpg"), b"background").unwrap();
        std::fs::write(dir.join("poster.png"), b"poster").unwrap();
        let node = PlaylistNode {
            items: vec![PlaylistItem::Media {
                path: shared.to_string_lossy().into_owned(), standalone: true, name: "Clip".into(),
                playback: None, display_preset_id: None, display_override: None,
            }],
            ..Default::default()
        };
        let docs = api::Library::from_model(&engine::model::Library::default());
        let shelf = media_shelf(&dir, &docs, &[node]);
        assert_eq!(shelf.iter().map(|a| (a.name.as_str(), a.background, a.foreground)).collect::<Vec<_>>(),
            [("poster", false, true), ("shared", true, true), ("sky", true, false)]);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn verified_plan_images_are_one_ordered_presentation_with_durable_pictures() {
        let base = std::env::temp_dir().join(format!("mp-images-{}", api::new_token()));
        std::fs::create_dir_all(&base).unwrap();
        let files: Vec<_> = (1..=15).map(|n| {
            let name = format!("slide-{n}.png");
            let path = base.join(&name);
            image::RgbImage::from_pixel(64, 36, image::Rgb([n, 0, 0])).save(&path).unwrap();
            (pb::PlanAttachment { name, id: format!("{n:032x}"), version: "a".repeat(32),
                mime: "image/png".into(), ..Default::default() }, path)
        }).collect();
        let mut refs: Vec<_> = files.iter().map(|f| f.0.clone()).collect();
        let id = plan_images_id(&refs);
        refs.swap(1, 2);
        assert_ne!(id, plan_images_id(&refs));
        let (tx, rx) = std::sync::mpsc::channel::<(api::Command, api::Reply)>();
        let receiver = std::thread::spawn(move || {
            let (api::Command::EditPresentation(edit), reply) = rx.recv().unwrap() else { panic!() };
            let Some(pb::presentation_op::Op::Replace(doc)) = &edit.ops[0].op else { panic!() };
            assert_eq!(doc.library, "PPT");
            assert_eq!(doc.groups[0].slides.len(), 15);
            assert_eq!(doc.groups[0].slides[9].label, "slide-10.png");
            reply.send(Ok(api::done(1))).unwrap();
        });
        let result = plan_images(&tx, &files, id, "Sermon".into(), &base).unwrap();
        receiver.join().unwrap();
        assert_eq!(result.slides, 15);
        std::fs::remove_file(&files[0].1).unwrap();
        assert!(base.join("media/slide-1.png").is_file());
        std::fs::remove_dir_all(base).unwrap();
    }

    #[test]
    fn media_collection_membership_survives_reload_without_moving_files() {
        let base = std::env::temp_dir().join(format!("mp-collections-{}", api::new_token()));
        let dir = base.join("media");
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(dir.join("cover.jpg"), b"one").unwrap();
        std::fs::write(dir.join("video.mp4"), b"two").unwrap();
        let docs = api::Library::from_model(&engine::model::Library::default());
        let read = || media_shelf(&dir, &docs, &[]);
        let store = MediaCollections::new(&base);
        let assets = read();
        let cover = assets[0].path.clone();
        let video = assets[1].path.clone();
        store.set(pb::SetMediaCollection { paths: vec![cover.clone()], collection: " Paskah ".into() }, &assets).unwrap();
        store.set(pb::SetMediaCollection { paths: vec![video.clone()], collection: "paskah".into() }, &assets).unwrap();
        let reopened = MediaCollections::new(&base);
        let mut assets = read();
        reopened.populate(&mut assets);
        assert_eq!(assets.iter().map(|asset| asset.collection.as_str()).collect::<Vec<_>>(), ["Paskah", "Paskah"]);
        assert!(reopened.set(pb::SetMediaCollection {
            paths: vec!["not on the shelf.jpg".into(), video.clone()], collection: "Advent".into(),
        }, &assets).is_err());
        reopened.set(pb::SetMediaCollection { paths: vec![cover.clone()], collection: String::new() }, &assets).unwrap();
        let mut assets = read();
        reopened.populate(&mut assets);
        assert_eq!(assets[0].path, cover);
        assert_eq!(assets[1].path, video);
        assert_eq!(assets[0].collection, "");
        assert_eq!(assets[1].collection, "Paskah");
        std::fs::remove_dir_all(base).unwrap();
    }

    #[test]
    fn a_file_is_copied_once_and_another_with_its_name_gets_a_number() {
        let base = std::env::temp_dir().join(format!("mp-media-{}", std::process::id()));
        let (src, dir) = (base.join("src"), base.join("media"));
        std::fs::create_dir_all(&src).unwrap();
        std::fs::write(src.join("poster.jpg"), b"one").unwrap();
        let first = super::copy_media(&src.join("poster.jpg"), &dir).unwrap();
        assert_eq!(super::copy_media(&src.join("poster.jpg"), &dir).unwrap(), first);
        std::fs::write(src.join("poster.jpg"), b"two").unwrap();
        assert!(super::copy_media(&src.join("poster.jpg"), &dir).unwrap().ends_with("poster 2.jpg"));
        std::fs::remove_dir_all(base).unwrap();
    }
}
