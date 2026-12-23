//! Robustness sweep: every slide of every presentation through the core path (show, looks and
//! themes, props, stage layouts, renderer) for each screen of the church's configuration, without
//! NDI or windows. Reports panics, the slowest slides, memory and media counts, so problems show up
//! here and not during a service.
//!
//! Usage: sweep --library library.json [--filter <library or name>] [--system-fonts]

use core::show::{self, Cache, Show};
use engine::model::Library;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::time::Instant;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
            .cloned()
    };
    let path = opt("--library").expect("--library library.json");
    let filter = opt("--filter").unwrap_or_default().to_lowercase();
    let lib: Library = serde_json::from_slice(&std::fs::read(&path).expect("read library"))
        .expect("parse library");
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, args.iter().any(|a| a == "--system-fonts"));
    println!("adapter: {}", r.adapter());
    let screens: Vec<_> = lib
        .screens
        .iter()
        .filter(|s| s.output != "none" && s.width >= 4 && s.height > 0)
        .map(|s| {
            let mut s = s.clone();
            s.width -= s.width % 4;
            s
        })
        .collect();
    let mut outs: Vec<_> = screens
        .iter()
        .map(|s| r.output(s.width, s.height))
        .collect();
    let mut cache = Cache::default();
    let presentations: Vec<_> = lib
        .presentations
        .iter()
        .filter(|p| {
            filter.is_empty()
                || p.library.to_lowercase() == filter
                || p.name.to_lowercase().contains(&filter)
        })
        .collect();
    println!(
        "{} presentations, {} screens",
        presentations.len(),
        screens.len()
    );
    let (mut slides, mut failures, mut slowest) = (0usize, Vec::new(), Vec::<(f64, String)>::new());
    let started = Instant::now();
    for (n, p) in presentations.iter().enumerate() {
        let result = catch_unwind(AssertUnwindSafe(|| {
            let mut show = Show::new(&lib, std::sync::Arc::new((*p).clone()), 1);
            for i in 0..show.len() {
                let t = Instant::now();
                show.go(i, i as f64 * 10.0); // 10 s apart: every transition has finished at +5 s
                // convert once so its images start decoding, wait for them, as the core's slack does
                for screen in &screens {
                    show::frame(
                        &show,
                        screen,
                        i as f64 * 10.0 + 5.0,
                        30000.0 / 1001.0,
                        &mut cache,
                        &mut r,
                    );
                }
                cache.finish_media(&mut r);
                for (screen, out) in screens.iter().zip(outs.iter_mut()) {
                    let frame = show::frame(
                        &show,
                        screen,
                        i as f64 * 10.0 + 5.0,
                        30000.0 / 1001.0,
                        &mut cache,
                        &mut r,
                    );
                    r.render(out, &frame.scene());
                }
                r.wait();
                slides += 1;
                slowest.push((
                    t.elapsed().as_secs_f64() * 1e3,
                    format!("{} / {} #{}", p.library, p.name, i + 1),
                ));
            }
        }));
        if let Err(e) = result {
            let msg = e
                .downcast_ref::<String>()
                .cloned()
                .or_else(|| e.downcast_ref::<&str>().map(|s| s.to_string()))
                .unwrap_or_default();
            failures.push(format!("{} / {}: {msg}", p.library, p.name));
        }
        if (n + 1) % 100 == 0 || n + 1 == presentations.len() {
            let (images, videos) = cache.loaded();
            println!(
                "{:>5} presentations, {slides} slides, {:.0} s, memory {} MB, images on GPU {images}, videos {videos}",
                n + 1,
                started.elapsed().as_secs_f64(),
                core::mem::resident_mb().map_or("?".into(), |m| m.to_string())
            );
        }
    }
    slowest.sort_by(|a, b| b.0.total_cmp(&a.0));
    println!("slowest slides (all screens, layout + render):");
    for (ms, what) in slowest.iter().take(8) {
        println!("  {ms:7.1} ms  {what}");
    }
    println!("{} failures", failures.len());
    for f in &failures {
        println!("  {f}");
    }
}
