//! How the core should hold library snapshots it shares with the API thread: imbl vs rpds vs plain
//! Arc-shared structs, on the real library. Run: cargo run --release --example snapshots
//! (MYPRESENTER_LIBRARY names a library.json)

use engine::model::{Element, Library, Presentation};
use std::alloc::{GlobalAlloc, Layout, System};
use std::collections::HashMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering::Relaxed};
use std::time::Instant;

struct Counting;
static HEAP: AtomicUsize = AtomicUsize::new(0);
unsafe impl GlobalAlloc for Counting {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        HEAP.fetch_add(l.size(), Relaxed);
        unsafe { System.alloc(l) }
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        HEAP.fetch_sub(l.size(), Relaxed);
        unsafe { System.dealloc(p, l) }
    }
    unsafe fn realloc(&self, p: *mut u8, l: Layout, n: usize) -> *mut u8 {
        HEAP.fetch_add(n, Relaxed);
        HEAP.fetch_sub(l.size(), Relaxed);
        unsafe { System.realloc(p, l, n) }
    }
}
#[global_allocator]
static A: Counting = Counting;
fn heap() -> isize {
    HEAP.load(Relaxed) as isize
}

/// What every option stores per presentation.
#[derive(Clone)]
struct Entry {
    revision: u64,
    doc: Arc<Presentation>,
}

/// Median of many runs, in microseconds.
fn us<T>(runs: usize, mut f: impl FnMut() -> T) -> f64 {
    let mut v: Vec<f64> = (0..runs)
        .map(|_| {
            let t = Instant::now();
            std::hint::black_box(f());
            t.elapsed().as_secs_f64() * 1e6
        })
        .collect();
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    v[v.len() / 2]
}

/// The edit every option applies: new text in the first text box, as a new Arc'd document.
fn edited(p: &Presentation, n: usize) -> Presentation {
    let mut p = p.clone();
    'outer: for g in &mut p.groups {
        for s in &mut g.slides {
            for e in &mut s.elements {
                if let Element::Text(t) = e {
                    t.text = format!("edit {n}");
                    break 'outer;
                }
            }
        }
    }
    p
}

trait Store: Clone {
    fn build(ps: &[Arc<Presentation>]) -> Self;
    fn get(&self, id: &str) -> Option<&Entry>;
    fn put(&mut self, id: &str, e: Entry);
}

/// Plain: a Vec of Arc'd entries plus a shared id index; an edit copies the Vec of pointers.
#[derive(Clone)]
struct PlainVec {
    items: Arc<Vec<Entry>>,
    index: Arc<HashMap<Arc<str>, usize>>,
}
impl Store for PlainVec {
    fn build(ps: &[Arc<Presentation>]) -> Self {
        PlainVec {
            items: Arc::new(ps.iter().map(|d| Entry { revision: 1, doc: d.clone() }).collect()),
            index: Arc::new(ps.iter().enumerate().map(|(i, p)| (Arc::from(p.id.as_str()), i)).collect()),
        }
    }
    fn get(&self, id: &str) -> Option<&Entry> {
        self.index.get(id).map(|&i| &self.items[i])
    }
    fn put(&mut self, id: &str, e: Entry) {
        let i = self.index[id];
        Arc::make_mut(&mut self.items)[i] = e; // copies the Vec when a snapshot still holds it
    }
}

/// Plain: one Arc'd HashMap; an edit copies the map (keys are Arc<str>, so no string copies).
#[derive(Clone)]
struct PlainMap(Arc<HashMap<Arc<str>, Entry>>);
impl Store for PlainMap {
    fn build(ps: &[Arc<Presentation>]) -> Self {
        PlainMap(Arc::new(ps.iter().map(|d| (Arc::from(d.id.as_str()), Entry { revision: 1, doc: d.clone() })).collect()))
    }
    fn get(&self, id: &str) -> Option<&Entry> {
        self.0.get(id)
    }
    fn put(&mut self, id: &str, e: Entry) {
        *Arc::make_mut(&mut self.0).get_mut(id).unwrap() = e;
    }
}

#[derive(Clone)]
struct Imbl(imbl::HashMap<Arc<str>, Entry>);
impl Store for Imbl {
    fn build(ps: &[Arc<Presentation>]) -> Self {
        Imbl(ps.iter().map(|d| (Arc::from(d.id.as_str()), Entry { revision: 1, doc: d.clone() })).collect())
    }
    fn get(&self, id: &str) -> Option<&Entry> {
        self.0.get(id)
    }
    fn put(&mut self, id: &str, e: Entry) {
        self.0.insert(Arc::from(id), e);
    }
}

#[derive(Clone)]
struct ImblOrd(imbl::OrdMap<Arc<str>, Entry>);
impl Store for ImblOrd {
    fn build(ps: &[Arc<Presentation>]) -> Self {
        ImblOrd(ps.iter().map(|d| (Arc::from(d.id.as_str()), Entry { revision: 1, doc: d.clone() })).collect())
    }
    fn get(&self, id: &str) -> Option<&Entry> {
        self.0.get(id)
    }
    fn put(&mut self, id: &str, e: Entry) {
        self.0.insert(Arc::from(id), e);
    }
}

#[derive(Clone)]
struct Rpds(rpds::HashTrieMapSync<Arc<str>, Entry>);
impl Store for Rpds {
    fn build(ps: &[Arc<Presentation>]) -> Self {
        let mut m = rpds::HashTrieMapSync::new_sync();
        for d in ps {
            m.insert_mut(Arc::from(d.id.as_str()), Entry { revision: 1, doc: d.clone() });
        }
        Rpds(m)
    }
    fn get(&self, id: &str) -> Option<&Entry> {
        self.0.get(id)
    }
    fn put(&mut self, id: &str, e: Entry) {
        self.0.insert_mut(Arc::from(id), e);
    }
}

fn bench<S: Store>(name: &str, ps: &[Arc<Presentation>], song: &str) {
    let h0 = heap();
    let t = Instant::now();
    let store = S::build(ps);
    let build_ms = t.elapsed().as_secs_f64() * 1e3;
    let container = heap() - h0;

    let clone_us = us(2001, || store.clone());
    let get_us = us(2001, || store.get(song).map(|e| e.revision));

    // One edit while the API thread still holds the previous snapshot: the realistic case.
    let doc = store.get(song).unwrap().doc.clone();
    let mut n = 0;
    let mut live = store.clone();
    let apply_us = us(2001, || {
        let held = live.clone(); // the snapshot the API thread has
        n += 1;
        live.put(song, Entry { revision: n as u64, doc: Arc::new(edited(&doc, n)) });
        held
    });
    // Extra memory for keeping the old snapshot next to the edited one (beyond the edited document).
    let h1 = heap();
    let held = live.clone();
    live.put(song, Entry { revision: 0, doc: doc.clone() });
    let shared_extra = heap() - h1;
    drop(held);
    println!(
        "| {name} | {:.1} | {:.1} | {build_ms:.2} | {clone_us:.2} | {get_us:.3} | {apply_us:.1} | {:.1} |",
        container as f64 / 1e3,
        container as f64 / ps.len() as f64,
        shared_extra as f64 / 1e3
    );
}

fn main() {
    let lib: Library = serde_json::from_slice(&std::fs::read(std::env::var("MYPRESENTER_LIBRARY").expect("MYPRESENTER_LIBRARY")).unwrap()).unwrap();
    let ps: Vec<Arc<Presentation>> = lib.presentations.into_iter().map(Arc::new).collect();
    let song = "91b153cd-e588-4a9b-9aa0-1f53d5a08822";
    let doc = ps.iter().find(|p| p.id == song).unwrap();
    println!("{} presentations; editing one costs a deep clone of it: {:.1} us\n", ps.len(), us(2001, || edited(doc, 1)));
    println!("| option | container KB | bytes per entry | build ms | snapshot clone us | lookup us | edit while a snapshot is held, us | extra KB to keep the old snapshot |");
    println!("|---|---|---|---|---|---|---|---|");
    bench::<PlainVec>("plain Arc<Vec> + index", &ps, song);
    bench::<PlainMap>("plain Arc<HashMap>", &ps, song);
    bench::<Imbl>("imbl::HashMap", &ps, song);
    bench::<ImblOrd>("imbl::OrdMap", &ps, song);
    bench::<Rpds>("rpds::HashTrieMapSync", &ps, song);
}
