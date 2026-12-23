//! State-sync models on the real library: plain serde structs with field events / JSON Patch /
//! whole-document replace, event sourcing replay, and the CRDTs Loro, Automerge and Yrs
//! (one document per presentation). Heap from the counting allocator, times from single runs.
//! Run: cargo run --release --bin sync

use api_bench::*;
use engine::model::{Element, Library, Presentation};
use serde_json::{Map, Value};
use std::time::Instant;

#[global_allocator]
static A: Counting = Counting;

fn mb(b: isize) -> String {
    format!("{:.1} MB", b as f64 / 1e6)
}
fn ms(t: Instant) -> String {
    format!("{:.1} ms", t.elapsed().as_secs_f64() * 1e3)
}

/// Runs `edit` (returns the update bytes) and `apply` 51 times; median sizes and times.
fn edits(mut edit: impl FnMut(usize) -> Vec<u8>, mut apply: impl FnMut(&[u8])) -> (usize, String, String) {
    let (mut sz, mut te, mut ta) = (vec![], vec![], vec![]);
    for i in 0..51 {
        let t = Instant::now();
        let u = edit(i);
        te.push(t.elapsed().as_secs_f64() * 1e6);
        let t = Instant::now();
        apply(&u);
        ta.push(t.elapsed().as_secs_f64() * 1e6);
        sz.push(u.len());
    }
    let med = |v: &mut Vec<f64>| {
        v.sort_by(|a, b| a.partial_cmp(b).unwrap());
        format!("{:.1} us", v[v.len() / 2])
    };
    sz.sort();
    (sz[sz.len() / 2], med(&mut te), med(&mut ta))
}
/// Characters to delete in edit number `i`: the first edit replaces 4, later ones re-type the inserted word.
fn del(i: usize) -> usize {
    if i == 0 { EDIT_DEL } else { EDIT_INS.chars().count() }
}

/// Keys whose strings are edited by hand and get a text CRDT (character-level merge).
fn is_text(k: &str) -> bool {
    k == "text" || k == "notes"
}

/// The edit everywhere: replace 4 characters at position 8 in the first text box of the median song.
const DATA: &str = "/scratch/work/api-research-data";
const EDIT_AT: usize = 8;
const EDIT_DEL: usize = 4;
const EDIT_INS: &str = "Yesus";
fn edited(s: &str) -> String {
    // shortcut: assumes the first EDIT_AT+EDIT_DEL characters exist (true for the median song)
    let c: Vec<char> = s.chars().collect();
    let mut o: String = c[..EDIT_AT].iter().collect();
    o.push_str(EDIT_INS);
    o.extend(&c[EDIT_AT + EDIT_DEL..]);
    o
}

/// (group, slide, element) of the first text box in a presentation.
fn first_text(p: &Presentation) -> (usize, usize, usize) {
    for (g, gr) in p.groups.iter().enumerate() {
        for (s, sl) in gr.slides.iter().enumerate() {
            if let Some(e) = sl.elements.iter().position(|e| matches!(e, Element::Text(_))) {
                return (g, s, e);
            }
        }
    }
    panic!("no text")
}

fn main() {
    let raw = std::fs::read(LIBRARY).unwrap();
    println!("library.json: {} bytes\n", raw.len());

    // ---------- plain serde structs ----------
    let h0 = heap() as isize;
    let t = Instant::now();
    let mut lib: Library = serde_json::from_slice(&raw).unwrap();
    println!("plain structs: load {} , heap {}", ms(t), mb(heap() as isize - h0));
    let h0 = heap() as isize;
    let t = Instant::now();
    let generic: Value = serde_json::from_slice(&raw).unwrap();
    println!("serde_json::Value tree: load {} , heap {}", ms(t), mb(heap() as isize - h0));
    drop(generic);

    let pi = lib.presentations.iter().position(|p| p.id == MEDIAN_SONG).unwrap();
    let (g, s, e) = first_text(&lib.presentations[pi]);
    let old_text = match &lib.presentations[pi].groups[g].slides[s].elements[e] {
        Element::Text(t) => t.text.clone(),
        _ => unreachable!(),
    };
    let new_text = edited(&old_text);
    let slide_id = lib.presentations[pi].groups[g].slides[s].id.clone();

    // field-level event, with the old value so it can be undone (event sourcing keeps these)
    let ev = serde_json::json!({"seq": 48213, "type": "text_changed", "presentation_id": MEDIAN_SONG,
        "slide_id": slide_id, "element": e, "text": new_text, "old": old_text});
    let ev_bytes = serde_json::to_vec(&ev).unwrap();
    let index: std::collections::HashMap<String, usize> = lib.presentations.iter().enumerate().map(|(i, p)| (p.id.clone(), i)).collect();
    let apply = |lib: &mut Library, ev: &Value| {
        let p = &mut lib.presentations[index[ev["presentation_id"].as_str().unwrap()]];
        let sid = ev["slide_id"].as_str().unwrap();
        let slide = p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).find(|s| s.id == sid).unwrap();
        if let Element::Text(t) = &mut slide.elements[ev["element"].as_u64().unwrap() as usize] {
            t.text = ev["text"].as_str().unwrap().to_owned();
        }
    };
    let n = 100_000;
    let t = Instant::now();
    for _ in 0..n {
        let v: Value = serde_json::from_slice(&ev_bytes).unwrap();
        apply(&mut lib, &v);
    }
    println!(
        "field event: {} bytes JSON (with undo value), decode+apply {:.2} us each; event-sourcing replay of {n} = {}",
        ev_bytes.len(),
        t.elapsed().as_secs_f64() * 1e6 / n as f64,
        ms(t)
    );

    // JSON Patch between the old and new presentation
    let mut before = serde_json::to_value(&lib.presentations[pi]).unwrap();
    before["groups"][g]["slides"][s]["elements"][e]["text"] = Value::String(old_text.clone());
    let mut after = before.clone();
    after["groups"][g]["slides"][s]["elements"][e]["text"] = Value::String(new_text.clone());
    let patch = json_patch::diff(&before, &after);
    let diff_us = time_us(201, || json_patch::diff(&before, &after));
    let patch_bytes = serde_json::to_vec(&patch).unwrap();
    let mut replica = before.clone();
    let apply_us = time_us(201, || {
        let p2: json_patch::Patch = serde_json::from_slice(&patch_bytes).unwrap();
        json_patch::patch(&mut replica, &p2).unwrap();
    });
    println!("JSON Patch: {} bytes, diff {diff_us:.1} us, decode+apply {apply_us:.1} us  ({})", patch_bytes.len(), String::from_utf8_lossy(&patch_bytes).chars().take(60).collect::<String>());
    assert_eq!(replica, after);

    // whole presentation replaced
    let whole = serde_json::to_vec(&lib.presentations[pi]).unwrap();
    let rep_us = time_us(201, || lib.presentations[pi] = serde_json::from_slice(&whole).unwrap());
    println!("whole-presentation replace: {} bytes, decode+replace {rep_us:.1} us\n", whole.len());

    // ---------- CRDTs ----------
    let docs: Vec<Value> = serde_json::from_slice::<Value>(&raw).unwrap()["presentations"].as_array().unwrap().clone();
    let song = docs.iter().position(|p| p["id"] == MEDIAN_SONG).unwrap();
    let path = (g, s, e);
    loro_bench(&docs, song, path, &old_text);
    automerge_bench(&docs, song, path, &old_text);
    yrs_bench(&docs, song, path, &old_text);
}

/// Prints the shared report lines of one CRDT.
fn report(name: &str, build: (String, isize), snap_bytes: usize, snap_t: String, load: (String, isize), mat: (String, isize), upd: usize, upd_t: String, apply_t: String) {
    println!("{name}: build from JSON {} (heap {}), snapshots {} total in {snap_t}", build.0, mb(build.1), mb(snap_bytes as isize));
    println!("{name}: load all snapshots {} (heap {}), read every doc into typed structs {} (heap after {})", load.0, mb(load.1), mat.0, mb(mat.1));
    println!("{name}: edit -> update {upd} bytes in {upd_t}, replica applies it in {apply_t}\n");
}

fn typed(v: Value) -> Presentation {
    serde_json::from_value(v).unwrap()
}

// ----- Loro -----
fn loro_bench(docs: &[Value], song: usize, (g, s, e): (usize, usize, usize), old: &str) {
    use loro::{ExportMode, LoroDoc, LoroList, LoroMap, LoroText, LoroValue};
    fn scalar(v: &Value) -> LoroValue {
        match v {
            Value::Null => LoroValue::Null,
            Value::Bool(b) => (*b).into(),
            Value::Number(n) => n.as_i64().map(LoroValue::from).unwrap_or_else(|| n.as_f64().unwrap().into()),
            Value::String(s) => s.as_str().into(),
            Value::Array(a) => a.iter().map(scalar).collect::<Vec<_>>().into(),
            Value::Object(_) => unreachable!(),
        }
    }
    /// Non-empty lists of numbers or strings (rects, colours, ids) stay plain values; empty lists
    /// become containers, since elements or actions get added to them later.
    fn is_scalar_array(a: &[Value]) -> bool {
        !a.is_empty() && a.iter().all(|x| !x.is_object() && !x.is_array())
    }
    fn put_map(m: &LoroMap, o: &Map<String, Value>) {
        for (k, v) in o {
            match v {
                Value::Object(o) => put_map(&m.insert_container(k, LoroMap::new()).unwrap(), o),
                Value::Array(a) if !is_scalar_array(a) => put_list(&m.insert_container(k, LoroList::new()).unwrap(), a),
                Value::String(x) if is_text(k) => m.insert_container(k, LoroText::new()).unwrap().insert(0, x).unwrap(),
                v => m.insert(k, scalar(v)).unwrap(),
            }
        }
    }
    fn put_list(l: &LoroList, a: &[Value]) {
        for v in a {
            match v {
                Value::Object(o) => put_map(&l.push_container(LoroMap::new()).unwrap(), o),
                Value::Array(a) => put_list(&l.push_container(LoroList::new()).unwrap(), a),
                v => l.push(scalar(v)).unwrap(),
            }
        }
    }
    let h0 = heap() as isize;
    let t = Instant::now();
    let built: Vec<LoroDoc> = docs
        .iter()
        .map(|p| {
            let d = LoroDoc::new();
            put_map(&d.get_map("p"), p.as_object().unwrap());
            d.commit();
            d
        })
        .collect();
    let build = (ms(t), heap() as isize - h0);
    let t = Instant::now();
    let snaps: Vec<Vec<u8>> = built.iter().map(|d| d.export(ExportMode::Snapshot).unwrap()).collect();
    let snap_t = ms(t);
    drop(built);
    let h0 = heap() as isize;
    let t = Instant::now();
    let loaded: Vec<LoroDoc> = snaps.iter().map(|b| LoroDoc::from_snapshot(b).unwrap()).collect();
    let load = (ms(t), heap() as isize - h0);
    let t = Instant::now();
    let n: usize = loaded.iter().map(|d| typed(serde_json::to_value(d.get_map("p").get_deep_value()).unwrap()).groups.len()).sum();
    let mat = (ms(t), heap() as isize - h0);
    assert!(n > 0);

    // edit on the song, replicate to a second copy
    let a = &loaded[song];
    let b = LoroDoc::from_snapshot(&snaps[song]).unwrap();
    let text = |d: &LoroDoc| -> LoroText {
        let root = d.get_map("p");
        let path = format!("groups/{g}/slides/{s}/elements/{e}/text");
        let _ = root;
        d.get_by_str_path(&format!("p/{path}")).unwrap().into_container().unwrap().into_text().unwrap()
    };
    assert_eq!(text(a).to_string(), old);
    let (upd, upd_t, apply_t) = edits(
        |i| {
            let vv = a.oplog_vv();
            text(a).splice(EDIT_AT, del(i), EDIT_INS).unwrap();
            a.commit();
            a.export(ExportMode::updates(&vv)).unwrap()
        },
        |u| {
            b.import(u).unwrap();
        },
    );
    assert_eq!(text(&b).to_string(), edited(old));
    report("Loro", build, snaps.iter().map(Vec::len).sum(), snap_t, load, mat, upd, upd_t, apply_t);
}

// ----- Automerge -----
fn automerge_bench(docs: &[Value], song: usize, (g, s, e): (usize, usize, usize), old: &str) {
    use automerge::{transaction::Transactable, AutoCommit, ObjId, ObjType, ReadDoc, ScalarValue, ROOT};
    fn scalar(v: &Value) -> ScalarValue {
        match v {
            Value::Null => ScalarValue::Null,
            Value::Bool(b) => ScalarValue::Boolean(*b),
            Value::Number(n) => n.as_i64().map(ScalarValue::Int).unwrap_or_else(|| ScalarValue::F64(n.as_f64().unwrap())),
            Value::String(s) => ScalarValue::Str(s.as_str().into()),
            _ => unreachable!(),
        }
    }
    fn put_map(d: &mut AutoCommit, m: &ObjId, o: &Map<String, Value>) {
        for (k, v) in o {
            match v {
                Value::Object(o) => {
                    let c = d.put_object(m, k.as_str(), ObjType::Map).unwrap();
                    put_map(d, &c, o)
                }
                Value::Array(a) => {
                    let c = d.put_object(m, k.as_str(), ObjType::List).unwrap();
                    put_list(d, &c, a)
                }
                Value::String(x) if is_text(k) => {
                    let t = d.put_object(m, k.as_str(), ObjType::Text).unwrap();
                    d.splice_text(&t, 0, 0, x).unwrap();
                }
                v => d.put(m, k.as_str(), scalar(v)).unwrap(),
            }
        }
    }
    fn put_list(d: &mut AutoCommit, l: &ObjId, a: &[Value]) {
        for (i, v) in a.iter().enumerate() {
            match v {
                Value::Object(o) => {
                    let c = d.insert_object(l, i, ObjType::Map).unwrap();
                    put_map(d, &c, o)
                }
                Value::Array(a) => {
                    let c = d.insert_object(l, i, ObjType::List).unwrap();
                    put_list(d, &c, a)
                }
                v => d.insert(l, i, scalar(v)).unwrap(),
            }
        }
    }
    let h0 = heap() as isize;
    let t = Instant::now();
    let mut built: Vec<AutoCommit> = docs
        .iter()
        .map(|p| {
            let mut d = AutoCommit::new();
            put_map(&mut d, &ROOT, p.as_object().unwrap());
            d.commit();
            d
        })
        .collect();
    let build = (ms(t), heap() as isize - h0);
    let t = Instant::now();
    let snaps: Vec<Vec<u8>> = built.iter_mut().map(|d| d.save()).collect();
    let snap_t = ms(t);
    drop(built);
    let h0 = heap() as isize;
    let t = Instant::now();
    let mut loaded: Vec<AutoCommit> = snaps.iter().map(|b| AutoCommit::load(b).unwrap()).collect();
    let load = (ms(t), heap() as isize - h0);
    let t = Instant::now();
    let n: usize = loaded.iter().map(|d| typed(serde_json::to_value(automerge::AutoSerde::from(d)).unwrap()).groups.len()).sum();
    let mat = (ms(t), heap() as isize - h0);
    assert!(n > 0);

    let mut b = AutoCommit::load(&snaps[song]).unwrap();
    fn text_obj(d: &AutoCommit, g: usize, s: usize, e: usize) -> ObjId {
        let get = |o: &ObjId, p: automerge::Prop| d.get(o, p).unwrap().unwrap().1;
        let groups = get(&ROOT, "groups".into());
        let gr = get(&groups, g.into());
        let slides = get(&gr, "slides".into());
        let sl = get(&slides, s.into());
        let els = get(&sl, "elements".into());
        let el = get(&els, e.into());
        get(&el, "text".into())
    }
    let a = &mut loaded[song];
    let ta = text_obj(a, g, s, e);
    assert_eq!(a.text(&ta).unwrap(), old);
    let (upd, upd_t, apply_t) = edits(
        |i| {
            let heads = a.get_heads();
            a.splice_text(&ta, EDIT_AT, del(i) as isize, EDIT_INS).unwrap();
            a.commit();
            a.save_after(&heads)
        },
        |u| {
            b.load_incremental(u).unwrap();
        },
    );
    let tb = text_obj(&b, g, s, e);
    assert_eq!(b.text(&tb).unwrap(), edited(old));
    report("Automerge", build, snaps.iter().map(Vec::len).sum(), snap_t, load, mat, upd, upd_t, apply_t);
}

// ----- Yrs -----
fn yrs_bench(docs: &[Value], song: usize, (g, s, e): (usize, usize, usize), old: &str) {
    use yrs::updates::decoder::Decode;
    use yrs::types::ToJson;
    use yrs::{Any, Array, ArrayPrelim, Doc, GetString, In, Map as _, MapPrelim, Out, ReadTxn, StateVector, Text, TextPrelim, Transact, Update};
    fn any(v: &Value) -> Any {
        match v {
            Value::Null => Any::Null,
            Value::Bool(b) => Any::Bool(*b),
            Value::Number(n) => Any::Number(n.as_i64().map(yrs::any::Number::Int).unwrap_or_else(|| yrs::any::Number::Float(n.as_f64().unwrap()))),
            Value::String(s) => Any::String(s.as_str().into()),
            Value::Array(a) => Any::Array(a.iter().map(any).collect::<Vec<_>>().into()),
            Value::Object(_) => unreachable!(),
        }
    }
    fn input(k: &str, v: &Value) -> In {
        match v {
            Value::Object(o) => In::Map(o.iter().map(|(k, v)| (k.as_str(), input(k, v))).collect::<MapPrelim>()),
            // same rule as Loro: only non-empty scalar lists stay plain values
            Value::Array(a) if a.is_empty() || a.iter().any(|x| x.is_object() || x.is_array()) => {
                In::Array(a.iter().map(|x| input("", x)).collect::<ArrayPrelim>())
            }
            Value::String(x) if is_text(k) => TextPrelim::new(x.as_str()).into(),
            v => In::Any(any(v)),
        }
    }
    let h0 = heap() as isize;
    let t = Instant::now();
    let built: Vec<Doc> = docs
        .iter()
        .map(|p| {
            let d = Doc::new();
            let root = d.get_or_insert_map("p");
            let mut txn = d.transact_mut();
            for (k, v) in p.as_object().unwrap() {
                root.insert(&mut txn, k.as_str(), input(k, v));
            }
            drop(txn);
            d
        })
        .collect();
    let build = (ms(t), heap() as isize - h0);
    let t = Instant::now();
    let snaps: Vec<Vec<u8>> = built.iter().map(|d| d.transact().encode_state_as_update_v1(&StateVector::default())).collect();
    let snap_t = ms(t);
    drop(built);
    let load_doc = |b: &[u8]| {
        let d = Doc::new();
        d.get_or_insert_map("p");
        d.transact_mut().apply_update(Update::decode_v1(b).unwrap()).unwrap();
        d
    };
    let h0 = heap() as isize;
    let t = Instant::now();
    let loaded: Vec<Doc> = snaps.iter().map(|b| load_doc(b)).collect();
    let load = (ms(t), heap() as isize - h0);
    let t = Instant::now();
    let n: usize = loaded
        .iter()
        .map(|d| {
            let root = d.get_or_insert_map("p");
            typed(serde_json::to_value(root.to_json(&d.transact())).unwrap()).groups.len()
        })
        .sum();
    let mat = (ms(t), heap() as isize - h0);
    assert!(n > 0);

    let text_of = |d: &Doc| -> yrs::TextRef {
        let root = d.get_or_insert_map("p"); // before the read txn: it takes a write lock
        let txn = d.transact();
        let nth = |o: Out, i: usize| match o {
            Out::YArray(a) => a.get(&txn, i as u32).unwrap(),
            _ => panic!(),
        };
        let field = |o: Out, k: &str| match o {
            Out::YMap(m) => m.get(&txn, k).unwrap(),
            _ => panic!(),
        };
        let el = nth(field(nth(field(nth(root.get(&txn, "groups").unwrap(), g), "slides"), s), "elements"), e);
        match field(el, "text") {
            Out::YText(t) => t,
            _ => panic!(),
        }
    };
    std::fs::write(format!("{DATA}/yrs_song_snapshot.bin"), &snaps[song]).unwrap();
    let all: Vec<u8> = snaps.iter().flat_map(|b| (b.len() as u32).to_le_bytes().into_iter().chain(b.iter().copied())).collect();
    std::fs::write(format!("{DATA}/yrs_all_snapshots.bin"), all).unwrap();
    let a = &loaded[song];
    let b = load_doc(&snaps[song]);
    let ta = text_of(a);
    assert_eq!(ta.get_string(&a.transact()), old);
    let (upd, upd_t, apply_t) = edits(
        |i| {
            let sv = a.transact().state_vector();
            {
                let mut txn = a.transact_mut();
                // yrs indexes text in UTF-8 bytes by default; the lyric prefix is ASCII.
                ta.remove_range(&mut txn, EDIT_AT as u32, del(i) as u32);
                ta.insert(&mut txn, EDIT_AT as u32, EDIT_INS);
            }
            let u = a.transact().encode_diff_v1(&sv);
            if i == 0 {
                std::fs::write(format!("{DATA}/yrs_song_edit.bin"), &u).unwrap(); // for the Dart interop probe
            }
            u
        },
        |u| b.transact_mut().apply_update(Update::decode_v1(u).unwrap()).unwrap(),
    );
    let tb = text_of(&b);
    assert_eq!(tb.get_string(&b.transact()), edited(old));
    report("Yrs", build, snaps.iter().map(Vec::len).sum(), snap_t, load, mat, upd, upd_t, apply_t);
}
