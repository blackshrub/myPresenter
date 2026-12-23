//! The same portable, chunk-addressed library is used over LAN, disk and the gateway.
//! Only typed library documents are imported. Never execute a downloaded SQLite schema.
use super::*;
use engine::model::{self as m, Library, Look, StageLayout};
use engine::store::{SqliteStore, Store};
use flate2::{Compression, bufread::GzDecoder, write::GzEncoder};
use std::collections::{BTreeMap, BTreeSet};
use std::io::{BufRead, BufReader, BufWriter, Seek, SeekFrom};

pub const BLOCK: usize = 4 * 1024 * 1024;
const BUFFER: usize = 64 * 1024;
const LIBRARY_LIMIT: u64 = 1024 * 1024 * 1024;

#[derive(Clone, Copy)]
pub enum Format {
    Gzip = 1,
    Zstd = 2,
}

impl Format {
    pub fn for_gateway(status: &Value) -> Self {
        if status["libraryVersion"] == 2 {
            Self::Zstd
        } else {
            Self::Gzip
        }
    }

    fn filename(self) -> &'static str {
        match self {
            Self::Gzip => "library.gz",
            Self::Zstd => "library.zst",
        }
    }

    fn write(self, file: &mut fs::File, data: &LibraryData) -> Result<()> {
        match self {
            Self::Gzip => {
                let mut encoder = GzEncoder::new(file, Compression::fast());
                write_library(&mut encoder, data)?;
                encoder.finish()?;
            }
            Self::Zstd => {
                let mut encoder = zstd::stream::write::Encoder::new(file, 3)?;
                encoder.include_checksum(true)?;
                write_library(&mut encoder, data)?;
                encoder.finish()?;
            }
        }
        Ok(())
    }

    fn read(self, file: fs::File) -> Result<LibraryData> {
        let mut input = BufReader::with_capacity(BUFFER, file);
        let data = match self {
            Self::Gzip => read_library(GzDecoder::new(&mut input), LIBRARY_LIMIT)?,
            Self::Zstd => {
                let mut decoder =
                    zstd::stream::read::Decoder::with_buffer(&mut input)?.single_frame();
                decoder.window_log_max(23)?; // 8 MiB, including streams without a declared size.
                read_library(decoder, LIBRARY_LIMIT)?
            }
        };
        if !input.fill_buf()?.is_empty() {
            return Err("Unexpected data after the library".into());
        }
        Ok(data)
    }
}

// Refuse to publish a snapshot that the receiver would have to reject.
struct LimitedWriter<'a> {
    inner: &'a mut dyn Write,
    remaining: u64,
}

impl Write for LimitedWriter<'_> {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        if buf.len() as u64 > self.remaining {
            return Err(std::io::Error::other("Library exceeds the backup limit"));
        }
        let n = self.inner.write(buf)?;
        self.remaining -= n as u64;
        Ok(n)
    }

    fn flush(&mut self) -> std::io::Result<()> {
        self.inner.flush()
    }
}

fn write_library(encoder: &mut dyn Write, data: &LibraryData) -> Result<()> {
    let writer = LimitedWriter {
        inner: encoder,
        remaining: LIBRARY_LIMIT,
    };
    let mut buffered = BufWriter::with_capacity(BUFFER, writer);
    serde_json::to_writer(&mut buffered, data)?;
    buffered.into_inner().map_err(|e| e.into_error())?;
    Ok(())
}

fn read_library(reader: impl Read, limit: u64) -> Result<LibraryData> {
    // Read through the checksum. A plain take(limit) can turn an overlong
    // stream with a complete JSON prefix into an apparently valid backup.
    let mut bounded = reader.take(limit + 1);
    let data = serde_json::from_reader(BufReader::with_capacity(BUFFER, &mut bounded))?;
    if bounded.limit() == 0 {
        return Err("Library exceeds the backup limit".into());
    }
    Ok(data)
}

#[test]
fn a_complete_json_prefix_does_not_bypass_the_library_limit() {
    let mut json = serde_json::to_vec(&LibraryData {
        library: Library::default(),
        history: vec![],
        settings: Settings::default(),
        collections: BTreeMap::new(),
        selected: String::new(),
        name: String::new(),
    })
    .unwrap();
    let limit = json.len() as u64;
    read_library(&json[..], limit).unwrap();
    json.push(b' ');
    assert!(read_library(&json[..], limit).is_err());
}

#[derive(Serialize, Deserialize)]
pub struct Manifest {
    pub version: u8,
    pub mode: String,
    pub booth: String,
    pub label: String,
    pub active: String,
    pub files: Vec<Entry>,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct Entry {
    source: String,
    target: String,
    size: u64,
    parts: Vec<String>,
}

#[derive(Serialize, Deserialize)]
struct LibraryData {
    library: Library,
    history: Vec<(u64, Look, Option<StageLayout>)>,
    settings: Settings,
    collections: BTreeMap<String, String>,
    #[serde(default)]
    selected: String,
    name: String,
}

pub type Index = BTreeMap<String, (PathBuf, u64, usize)>;
pub type Cache = BTreeMap<PathBuf, (u64, std::time::SystemTime, Vec<String>)>;

pub struct Package {
    pub manifest: Manifest,
    pub index: Index,
    pub missing: Vec<String>,
}

pub fn hash(data: &[u8]) -> String {
    format!("{:x}", Sha256::digest(data))
}

// The destination needs the original bytes. Only scan existing files if
// free space alone is insufficient. A partial copy is reused in place.
pub fn check_space(
    root: &Path,
    total: u64,
    files: impl Iterator<Item = (PathBuf, u64)>,
    job: &Job,
) -> Result<()> {
    let Ok(mut free) = fs4::available_space(root) else {
        return Ok(()); // Some network volumes cannot report free space.
    };
    if free >= total {
        return Ok(());
    }
    for (path, size) in files {
        job.check()?;
        if let Ok(meta) = fs::metadata(path)
            && meta.is_file()
        {
            free = free.saturating_add(meta.len().min(size));
            if free >= total {
                return Ok(());
            }
        }
    }
    Err("diskFull".into())
}

fn portable(name: &str) -> bool {
    !name.is_empty()
        && !name.contains(['\\', ':', '\0'])
        && name.split('/').all(|part| {
            !part.is_empty() && !part.ends_with(['.', ' ']) && !matches!(part, "." | "..")
        })
}

fn media(path: &str) -> bool {
    m::is_picture(path)
        || m::is_video(path)
        || m::is_soundtrack(path)
        || path.to_lowercase().ends_with(".pdf")
        || path.to_lowercase().ends_with(".pptx")
}

fn walk(folder: &Path, files: &mut BTreeSet<PathBuf>) -> Result<()> {
    if !folder.exists() {
        return Ok(());
    }
    for f in fs::read_dir(folder)? {
        let f = f?;
        let kind = f.file_type()?;
        let path = f.path();
        if kind.is_symlink() || path.is_symlink() {
            continue;
        }
        if kind.is_dir() {
            walk(&path, files)?;
        } else if kind.is_file()
            && !matches!(
                f.file_name().to_str(),
                Some("origin.json" | "media-collections.json")
            )
            && !matches!(
                path.extension().and_then(|s| s.to_str()),
                Some("tmp" | "part" | "partial")
            )
        {
            files.insert(path);
        }
    }
    Ok(())
}

// In particular, never treat a lyric or a note that resembles a path as a file.
fn paths(v: &mut Value, key: &str, visit: &mut impl FnMut(&mut String)) {
    match v {
        Value::Object(map) => {
            for (k, value) in map {
                paths(value, k, visit);
            }
        }
        Value::Array(list) => {
            for value in list {
                paths(value, key, visit);
            }
        }
        Value::String(s)
            if matches!(key, "path" | "background_path" | "music_tracks" | "pptx_audio" | "file")
                && background::current(s).is_none()
                && media(s) =>
        {
            visit(s)
        }
        _ => {}
    }
}

fn collect(value: &impl Serialize, files: &mut BTreeSet<PathBuf>) -> Result<()> {
    paths(&mut serde_json::to_value(value)?, "", &mut |p| {
        files.insert(PathBuf::from(&*p));
    });
    Ok(())
}

pub fn active<'a>(lib: &'a Library, chosen: &str, date: &str) -> Option<&'a m::Rundown> {
    let all = lib.rundowns.iter().filter(|r| !r.archived);
    all.clone()
        .find(|r| !chosen.is_empty() && r.id == chosen)
        .or_else(|| {
            all.filter(|r| r.date.as_str() >= date)
                .min_by_key(|r| (&r.date, r.start_minute.unwrap_or(0)))
        })
}

fn service(lib: &Library, plan: &m::Rundown, files: &mut BTreeSet<PathBuf>) -> Result<()> {
    let template = lib
        .templates
        .iter()
        .find(|t| Some(&t.id) == plan.template_id.as_ref());
    let mut docs = BTreeSet::new();
    let mut presets = BTreeSet::new();
    for segment in &plan.segments {
        let base = template.and_then(|t| t.segments.iter().find(|s| s.id == segment.id));
        collect(
            &segment
                .media
                .as_ref()
                .or_else(|| base.and_then(|b| b.media.as_ref())),
            files,
        )?;
        for item in segment
            .before
            .iter()
            .chain(base.into_iter().flat_map(|b| &b.items))
            .chain(&segment.after)
        {
            collect(item, files)?;
            match &item.kind {
                m::PlaylistItem::Presentation {
                    presentation_id,
                    display_preset_id,
                    ..
                } => {
                    docs.extend(presentation_id);
                    presets.extend(display_preset_id);
                }
                m::PlaylistItem::Media {
                    display_preset_id, ..
                } => presets.extend(display_preset_id),
                _ => {}
            }
        }
    }
    for doc in lib.presentations.iter().filter(|p| docs.contains(&p.id)) {
        collect(doc, files)?;
        for action in doc
            .groups
            .iter()
            .flat_map(|g| &g.slides)
            .flat_map(|s| &s.actions)
        {
            match action {
                m::Action::AudienceLook { name } => {
                    presets.insert(name);
                }
                m::Action::Prop { name } => {
                    if let Some(prop) = lib.props.iter().find(|p| &p.name == name) {
                        collect(prop, files)?;
                    }
                }
                _ => {}
            }
        }
    }
    for preset in &lib.looks {
        if presets.contains(&preset.id) || presets.contains(&preset.name) {
            collect(preset, files)?;
        }
    }
    Ok(())
}

fn attachments(root: &Path, plan: &str, files: &mut BTreeSet<PathBuf>) -> Result<()> {
    let cards = root.join("cards");
    if !cards.exists() {
        return Ok(());
    }
    for dir in fs::read_dir(cards)? {
        let dir = dir?;
        if !dir.file_type()?.is_dir() {
            continue;
        }
        for record in fs::read_dir(dir.path())? {
            let record = record?;
            if !record.file_type()?.is_file()
                || record.path().extension().is_none_or(|s| s != "json")
            {
                continue;
            }
            let meta: Value = serde_json::from_slice(&fs::read(record.path())?)?;
            if meta["document"] != plan {
                continue;
            }
            let (id, version) = (
                meta["id"].as_str().unwrap_or(""),
                meta["version"].as_str().unwrap_or(""),
            );
            if [id, version]
                .iter()
                .all(|s| s.len() == 32 && s.bytes().all(|c| c.is_ascii_hexdigit()))
            {
                files.insert(record.path());
                walk(&root.join(id).join(version), files)?;
            }
        }
    }
    Ok(())
}

pub fn block(index: &Index, key: &str) -> Result<Vec<u8>> {
    let (path, offset, size) = index.get(key).ok_or("Unknown block")?;
    let mut file = fs::File::open(path)?;
    file.seek(SeekFrom::Start(*offset))?;
    let mut bytes = vec![0; *size];
    file.read_exact(&mut bytes)?;
    if hash(&bytes) != key {
        return Err("Source changed during transfer".into());
    }
    Ok(bytes)
}

fn file_parts(
    path: &Path,
    cache: &mut Cache,
    step: &mut impl FnMut() -> Result<()>,
) -> Result<(u64, Vec<String>)> {
    let mut file = fs::File::open(path)?;
    let meta = file.metadata()?;
    let (size, modified) = (meta.len(), meta.modified()?);
    if let Some((n, time, parts)) = cache.get(path)
        && (*n, *time) == (size, modified)
    {
        return Ok((size, parts.clone()));
    }
    let mut parts = vec![];
    let mut buf = vec![0; size.min(BLOCK as u64) as usize];
    for off in (0..size).step_by(BLOCK) {
        step()?;
        let end = (size - off).min(BLOCK as u64) as usize;
        file.read_exact(&mut buf[..end])?;
        parts.push(hash(&buf[..end]));
    }
    cache.insert(path.into(), (size, modified, parts.clone()));
    Ok((size, parts))
}

impl Package {
    fn add(
        &mut self,
        source: &Path,
        target: String,
        cache: &mut Cache,
        step: &mut impl FnMut() -> Result<()>,
    ) -> Result<()> {
        if !portable(&target) {
            return Err("Invalid media path".into());
        }
        let (size, parts) = file_parts(source, cache, step)?;
        for (i, k) in parts.iter().enumerate() {
            let offset = (i * BLOCK) as u64;
            self.index.entry(k.clone()).or_insert_with(|| {
                (
                    source.into(),
                    offset,
                    (size - offset).min(BLOCK as u64) as usize,
                )
            });
        }
        self.manifest.files.push(Entry {
            source: if target == self.manifest.format()?.filename() {
                String::new()
            } else {
                source.to_string_lossy().into_owned()
            },
            target,
            size,
            parts,
        });
        Ok(())
    }

    pub fn build(
        base: &Path,
        mode: &str,
        chosen: &str,
        format: Format,
        cache: &mut Cache,
        mut step: impl FnMut() -> Result<()>,
    ) -> Result<Self> {
        let work = base.join("sync");
        let access = read_json(&base.join("settings.access.json"))?;
        let mut settings: Settings =
            serde_json::from_slice(&fs::read(base.join("settings.json"))?)?;
        settings.api = Default::default();
        settings.update = Default::default();
        settings.backup.dir.clear();
        let copy = work.join("read.db");
        for ext in ["db-wal", "db-shm"] {
            flag(&copy.with_extension(ext), false);
        }
        fs::copy(work.join("snapshot.db"), &copy)?;
        let db = SqliteStore::open(&copy)?;
        let library = db.load()?;
        let mut history = vec![];
        for look in &library.looks {
            history.extend(db.preset_history(&look.id)?);
        }
        drop(db);
        fs::remove_file(copy)?;
        let imports = base.join("imports");
        let plan_files = base.join("myPlan-attachments");
        let mut files = BTreeSet::new();
        let mut manifest = Manifest {
            version: format as u8,
            mode: mode.into(),
            booth: access["access_id"].as_str().ok_or("No Booth ID")?.into(),
            label: String::new(),
            active: String::new(),
            files: vec![],
        };
        if let Some(r) = active(&library, chosen, &today()) {
            manifest.label = r.name.clone();
            manifest.active = r.id.clone();
            if mode == "event" {
                service(&library, r, &mut files)?;
                attachments(&plan_files, &r.id, &mut files)?;
                if let Some(template) = &r.template_id {
                    attachments(&plan_files, template, &mut files)?;
                }
                let mut decks = BTreeSet::new();
                for path in files.clone() {
                    // The deck's sibling frames and editable source are required offline.
                    if let Ok(rest) = path.strip_prefix(&imports)
                        && let Some(dir) = rest.iter().next()
                        && rest.components().count() > 1
                        && !matches!(
                            dir.to_str(),
                            Some("media" | "music" | "external" | ".." | ".")
                        )
                    {
                        decks.insert(imports.join(dir));
                    }
                }
                for deck in decks {
                    walk(&deck, &mut files)?;
                }
            }
        }
        let full = matches!(mode, "move" | "local" | "lan");
        if full {
            collect(&library, &mut files)?;
            walk(&imports, &mut files)?;
            walk(&plan_files, &mut files)?;
            walk(&base.join("bibles"), &mut files)?;
        }
        let labels = imports.join("media-collections.json");
        let collections = if labels.exists() {
            serde_json::from_slice(&fs::read(labels)?)?
        } else {
            BTreeMap::new()
        };
        let data = LibraryData {
            library,
            history,
            settings,
            collections,
            selected: fs::read_to_string(work.join("selected")).unwrap_or_default(),
            name: access["name"].as_str().unwrap_or("").into(),
        };
        let file = work.join(format.filename());
        atomic_with(&file, |out| format.write(out, &data))?;
        let mut pack = Self {
            manifest,
            index: Index::new(),
            missing: vec![],
        };
        pack.add(
            &file,
            format.filename().into(),
            &mut Cache::new(),
            &mut step,
        )?;
        for file in files {
            step()?;
            if !file.is_absolute() || file.is_symlink() || !file.is_file() {
                pack.missing.push(file.display().to_string());
                continue;
            }
            let target = if let Ok(p) = file.strip_prefix(base)
                && matches!(
                    p.iter().next().and_then(|s| s.to_str()),
                    Some("imports" | "myPlan-attachments" | "bibles")
                ) {
                p.to_string_lossy().replace('\\', "/")
            } else {
                let key = hash(file.to_string_lossy().as_bytes());
                let shelf = if m::is_soundtrack(&file.to_string_lossy()) {
                    "music"
                } else {
                    "media"
                };
                format!(
                    "imports/{shelf}/{}-{}",
                    &key[..12],
                    file.file_name()
                        .ok_or("Missing file name")?
                        .to_string_lossy()
                )
            };
            pack.add(&file, target, cache, &mut step)?;
        }
        Ok(pack)
    }
}

impl Manifest {
    fn format(&self) -> Result<Format> {
        match self.version {
            1 => Ok(Format::Gzip),
            2 => Ok(Format::Zstd),
            _ => Err("Unsupported backup format. Update myPresenter before restoring.".into()),
        }
    }

    pub fn validate(&self, mode: &str) -> Result<()> {
        let library = self.format()?.filename();
        if self.mode != mode
            || self.booth.len() != 20
            || !self
                .booth
                .bytes()
                .all(|x| x.is_ascii_uppercase() || x.is_ascii_digit())
        {
            return Err("Unrecognised transfer".into());
        }
        let mut targets = BTreeSet::new();
        for entry in &self.files {
            let name = &entry.target;
            if !portable(name)
                || !targets.insert(name.to_lowercase())
                || name == library && entry.size == 0
                || !(name == library
                    || name.starts_with("imports/")
                    || name.starts_with("myPlan-attachments/")
                    || name.starts_with("bibles/"))
                || entry.parts.len() as u64 != entry.size.div_ceil(BLOCK as u64)
                || entry
                    .parts
                    .iter()
                    .any(|key| key.len() != 64 || !key.bytes().all(|c| c.is_ascii_hexdigit()))
            {
                return Err("Invalid file list".into());
            }
        }
        if !targets.contains(library) || mode == "data" && targets.len() != 1 {
            return Err("Library missing".into());
        }
        Ok(())
    }

    pub fn bytes(&self) -> u64 {
        self.files.iter().map(|e| e.size).sum()
    }

    /// Resume verified prefixes directly in the staging directory. No second 300 GB cache.
    pub fn unpack(
        &self,
        base: &Path,
        job: &mut Job,
        mut get: impl FnMut(&str, usize, &Job) -> Result<(Vec<u8>, usize)>,
    ) -> Result<()> {
        let work = base.join("sync");
        let dir = work.join("incoming");
        let revision = hash(&serde_json::to_vec(self)?);
        if dir.exists()
            && fs::read_to_string(work.join("incoming-id")).unwrap_or_default() != revision
        {
            fs::remove_dir_all(&dir)?;
        }
        fs::create_dir_all(&dir)?;
        check_space(
            &dir,
            self.bytes(),
            self.files.iter().map(|f| (dir.join(&f.target), f.size)),
            job,
        )?;
        atomic(&work.join("incoming-id"), revision.as_bytes())?;
        let mut names = BTreeMap::new();
        let mut verified = BTreeMap::new();
        job.start("downloading", self.bytes());
        for entry in &self.files {
            let path = dir.join(&entry.target);
            fs::create_dir_all(path.parent().unwrap())?;
            let mut file = fs::OpenOptions::new()
                .read(true)
                .write(true)
                .create(true)
                .truncate(false)
                .open(path)?;
            let mut pos = 0;
            for key in &entry.parts {
                job.check()?;
                let len = (entry.size - pos).min(BLOCK as u64) as usize;
                let mut buf = vec![0; len];
                let mut sent = 0;
                if file.read_exact(&mut buf).is_err() || hash(&buf) != *key {
                    // Reuse a previously verified copy in place. A library can
                    // contain the same background under many different names.
                    let local = verified.get(key).is_some_and(|(name, off)| {
                        fs::File::open(dir.join(name))
                            .and_then(|mut f| {
                                f.seek(SeekFrom::Start(*off))?;
                                f.read_exact(&mut buf)
                            })
                            .is_ok()
                            && hash(&buf) == *key
                    });
                    let data = if local {
                        buf
                    } else {
                        let (data, wire) = get(key, len, job)?;
                        sent = wire;
                        data
                    };
                    if data.len() != len || hash(&data) != *key {
                        return Err("Corrupted transfer".into());
                    }
                    file.seek(SeekFrom::Start(pos))?;
                    file.write_all(&data)?;
                }
                verified.insert(key, (&entry.target, pos));
                pos += len as u64;
                job.confirm(len as u64, sent)?;
            }
            if file.metadata()?.len() != pos {
                file.set_len(pos)?;
            }
            // A successful cloud claim releases the only full server copy.
            file.sync_all()?;
            if !entry.source.is_empty() {
                names.insert(
                    entry.source.clone(),
                    base.join(entry.target.split('/').collect::<PathBuf>())
                        .to_string_lossy()
                        .into_owned(),
                );
            }
        }
        job.phase("verifying");
        let format = self.format()?;
        let mut data = format.read(fs::File::open(dir.join(format.filename()))?)?;
        let mut value = serde_json::to_value((&data.library, &data.history))?;
        paths(&mut value, "", &mut |p| {
            if let Some(new) = names.get(p) {
                *p = new.clone();
            }
        });
        (data.library, data.history) = serde_json::from_value(value)?;
        let path = dir.join("library.db");
        for ext in ["db", "db-wal", "db-shm"] {
            let p = path.with_extension(ext);
            if p.exists() {
                fs::remove_file(p)?;
            }
        }
        let mut store = SqliteStore::open(&path)?;
        store.import(&data.library)?;
        store.load_preset_versions(&data.history)?;
        store.load()?;
        drop(store);
        fs::create_dir_all(dir.join("imports"))?;
        let collections: BTreeMap<_, _> = data
            .collections
            .into_iter()
            .map(|(path, name)| (names.get(&path).cloned().unwrap_or(path), name))
            .collect();
        write_json(&dir.join("imports/media-collections.json"), &collections)?;
        if !data.selected.is_empty() {
            atomic(&dir.join("selected"), data.selected.as_bytes())?;
        }
        // Credentials and remote update paths always belong to the destination.
        data.settings.api = Default::default();
        data.settings.update = Default::default();
        data.settings.backup.dir.clear();
        // A Windows default endpoint may be a USB mixer. On a different Mac
        // "default" could play the service on the laptop before setup finishes.
        #[cfg(target_os = "macos")]
        data.settings.audio.output.clear();
        data.settings.first_run = true;
        data.settings.save(&dir.join("settings.json"))?;
        let access = dir.join("settings.access.json");
        if !access.exists() {
            write_json(
                &access,
                &json!({"enabled":false,"name":data.name,"access_id":self.booth,
                "passcode":crate::remote::new_passcode(),"token":format!("{}{}{}",id(),id(),id())}),
            )?;
        }
        Ok(())
    }
}

/// Only the supervisor may install a transfer, before opening the store. The original
/// files stay in a rollback directory until the operator has reviewed the new hardware.
pub fn install(base: &Path) -> Result<bool> {
    let sync = base.join("sync");
    let stage = sync.join("incoming");
    let ready = sync.join("install");
    if !ready.is_file() {
        return Ok(false);
    }
    let old = sync.join("before-transfer");
    fs::create_dir_all(&old)?;
    if !old.join("settings.json").exists()
        && !read_json(&base.join("settings.json"))?["first_run"]
            .as_bool()
            .unwrap_or(false)
    {
        return Err("Only a new installation can accept a transfer".into());
    }
    for name in [
        "settings.json",
        "settings.access.json",
        "library.db-wal",
        "library.db-shm",
        "library.db",
        "imports",
        "bibles",
        "myPlan-attachments",
    ] {
        let src = stage.join(name);
        let dst = base.join(name);
        if !src.exists() && !name.ends_with("-wal") && !name.ends_with("-shm") {
            continue;
        }
        if dst.exists() && !old.join(name).exists() {
            fs::rename(&dst, old.join(name))?;
        }
        if src.exists() {
            fs::rename(src, &dst)?;
        }
    }
    for marker in ["adopt", "selected", "linked"] {
        if stage.join(marker).exists() {
            fs::rename(stage.join(marker), sync.join(marker))?;
        }
    }
    for name in [
        "snapshot.db",
        "progress.json",
        "refresh",
        "command.json",
        "booth",
        "live",
        "incoming-id",
        "code",
        "handoff",
        "resume.json",
        "result.json",
        "failed",
    ] {
        let _ = fs::remove_file(sync.join(name));
    }
    fs::write(sync.join("review"), [])?;
    fs::remove_file(ready)?;
    let _ = fs::remove_dir_all(stage);
    Ok(true)
}
