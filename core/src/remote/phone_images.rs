//! Send each settled still once per live revision over a separate connection.
//! A slow upload never queues a click, clock update or position confirmation.
use super::*;
use crate::draft_output::{Ask, Job, PreviewWorker};
use engine::model::{Action, Element, Screen, SlideRange};

enum Preview {
    Picture(PathBuf),
    Composed(Box<pb::Slide>, String),
}

// PhoneView runs this on a blocking worker. Use the isolated editor compositor
// for text, shapes and layered slides. No control request enters the Live queue.
fn compose(worker: &PreviewWorker, slide: &pb::Slide, background: &str) -> Option<Vec<u8>> {
    let [w, h] = slide.size.as_slice() else { return None; };
    let scale = 512. / w.max(*h);
    let screen = Screen {
        id: "remote".into(), width: (w * scale).round().clamp(1., 512.) as u32,
        height: (h * scale).round().clamp(1., 512.) as u32, ..Default::default()
    };
    let request = pb::RenderOutput {
        screen_id: screen.id.clone(), width: screen.width, slide: Some(slide.clone()),
        background_path: background.to_owned(), ..Default::default()
    };
    let (reply, result) = api::reply_channel();
    let ask = Ask::Output { request: Box::new(request), stage_fallback: None };
    worker.upgrade()?.try_send(Job { ask, screens: vec![screen], backgrounds: vec![], reply }).ok()?;
    let api::Answer::OutputPicture(frame) = result.blocking_recv().ok()?.ok()? else { return None };
    let image = image::load_from_memory(&frame.png).ok()?;
    if let Some(rgba) = image.as_rgba8()
        && let Some(jpeg) = super::turbojpeg::rgba(
            rgba, rgba.width(), rgba.height(), rgba.width() as usize * 4, 85, 192 * 1024,
        )
    {
        return Some(jpeg);
    }
    let image = image.into_rgb8();
    let mut jpeg = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpeg, 85).encode_image(&image).ok()?;
    Some(jpeg)
}

// Resolve images from the booth's confirmed playing order, never a path
// supplied by a phone. A split card must not expose the rest of the deck.
pub(super) fn album(
    imports: &Path, worker: PreviewWorker, doc: &engine::model::Presentation, live: &pb::Telemetry,
) -> Option<api::PhoneAlbum> {
    if !crate::cue::Cue::speaker_deck(doc) || !(1..=250).contains(&live.slides) { return None; }
    let range = live.slide_range.as_ref().map(|r| SlideRange {
        first_slide_id: r.first_slide_id.clone(), last_slide_id: r.last_slide_id.clone(), verses: vec![], slide_order: r.slide_order.clone(),
    });
    let order = crate::show::playing_range(doc, live.arrangement.as_deref(), &live.group_order, range.as_ref());
    if order.len() != live.slides as usize { return None; }
    let id = api::new_id().replace('-', "");
    if doc.id.starts_with("canva-") {
        let all = crate::import::CanvaSync::phone_album(imports, doc)?;
        let labels = order.iter().map(|&(_, i)| all.labels[i].clone()).collect();
        return Some(api::PhoneAlbum {
            id, labels, image: Box::new(move |i| (all.image)(order.get(i)?.1)),
        });
    }
    let mut labels = Vec::new();
    let mut images = Vec::new();
    for (n, (g, i)) in order.into_iter().enumerate() {
        let slide = &doc.groups[g].slides[i];
        if !slide.enabled || slide.actions.iter().any(|a| matches!(a, Action::SlideDestination { stage_only: true })) {
            labels.push(String::new());
            images.push(None);
            continue;
        }
        labels.push(if crate::import::pptx_page(slide).is_some() {
            slide.label.clone()
        } else if live.deck_navigation.as_ref().is_some_and(|nav| nav.pages > 0) {
            (i + 1).to_string()
        } else {
            (n + 1).to_string()
        });
        let background = slide.actions.iter().rev().find_map(|a| match a {
            Action::Media { foreground: false, path, .. } => Some(path.clone()),
            _ => None,
        }).unwrap_or_default();
        let [w, h] = slide.size;
        images.push(Some(match slide.elements.as_slice() {
            [Element::Image { path, rect, opacity, .. }] if *opacity == 1. && *rect == [0., 0., w, h]
                && background.is_empty() && slide.background.is_none() => Preview::Picture(path.into()),
            _ => {
                let mut visual = api::convert::slide(slide);
                visual.notes.clear();
                visual.actions.clear();
                Preview::Composed(Box::new(visual), background)
            }
        }));
    }
    Some(api::PhoneAlbum {
        id, labels,
        image: Box::new(move |i| match images.get(i)?.as_ref()? {
            Preview::Picture(path) => {
                if !path.symlink_metadata().ok()?.is_file() { return None; }
                crate::import::canva::thumbnail(path)
            }
            Preview::Composed(slide, background) => compose(&worker, slide, background),
        }),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model::{Group, Presentation, Slide, TextBox};

    #[test]
    #[ignore = "requires a graphics device"]
    fn mixed_previews_render_only_the_enabled_slides_of_the_live_excerpt() {
        let (tx, ready, thread) = crate::draft_output::spawn(false);
        let tx = Arc::new(tx);
        ready.recv().unwrap();
        let slide = |id: &str, enabled| Slide {
            id: id.into(), enabled, size: [1280., 720.], notes: "Operator only".into(),
            elements: vec![
                Element::Shape { name: "Box".into(), rect: [0., 0., 1280., 720.], color: [1., 0., 0., 1.], style: None },
                Element::Text(TextBox { text: "Sunday".into(), rect: [0., 0., 1280., 720.],
                    size: 120., color: [1.; 4], ..Default::default() }),
            ],
            ..Default::default()
        };
        let doc = Presentation {
            id: "talk".into(), library: "PPT".into(),
            groups: vec![Group { id: "one".into(), slides: vec![slide("a", true), slide("b", true),
                slide("c", false), slide("d", true)], ..Default::default() }], ..Default::default()
        };
        let live = pb::Telemetry {
            deck_navigation: Some(pb::DeckNavigation { page: 2, pages: 4, ..Default::default() }),
            slides: 2, slide_range: Some(pb::SlideRange {
                first_slide_id: Some("b".into()), last_slide_id: Some("c".into()), ..Default::default()
            }), ..Default::default()
        };
        let set = album(Path::new("."), Arc::downgrade(&tx), &doc, &live).unwrap();
        assert_eq!(set.labels, ["2", ""]);
        assert!((set.image)(1).is_none() && (set.image)(2).is_none());
        let jpeg = (set.image)(0).unwrap();
        let rgb = image::load_from_memory(&jpeg).unwrap().into_rgb8();
        assert_eq!(rgb.dimensions(), (512, 288));
        assert!(rgb.pixels().any(|p| p[0] > 200 && p[1] < 30));
        assert!(rgb.pixels().any(|p| p[1] > 200));
        drop(tx);
        thread.join().unwrap();
        assert!((set.image)(0).is_none());
    }
}

pub(super) async fn publish(
    gateway: Url,
    digest: String,
    mut updates: watch::Receiver<Option<api::PhoneView>>,
) {
    let Ok(endpoint) = gateway.join("/agent/slide-images") else {
        return;
    };
    let mut album = String::new();
    let mut sent = Vec::new();
    let mut failures = 0;
    while updates.changed().await.is_ok() {
        loop {
            let Some(view) = updates.borrow_and_update().clone() else {
                break;
            };
            if view.album.id != album {
                album = view.album.id.clone();
                sent = vec![false; view.album.labels.len()];
                failures = 0;
            }
            if sent.iter().all(|done| *done) {
                break;
            }
            if let Some(()) = upload(&endpoint, &digest, &mut updates, &album, &mut sent).await {
                break;
            }
            if updates.has_changed().is_err() {
                return;
            }
            failures += 1;
            if failures > 3 {
                failures = 0;
                break;
            }
            tokio::time::sleep(Duration::from_millis(400 * failures)).await;
        }
    }
}

async fn upload(
    url: &Url,
    digest: &str,
    updates: &mut watch::Receiver<Option<api::PhoneView>>,
    album: &str,
    sent: &mut [bool],
) -> Option<()> {
    let mut request = url.as_str().into_client_request().ok()?;
    request
        .headers_mut()
        .insert("authorization", format!("Bearer {digest}").parse().ok()?);
    let (mut socket, _) = tokio::time::timeout(
        Duration::from_secs(5),
        connect_async_with_config(request, None, true),
    )
    .await
    .ok()?
    .ok()?;
    loop {
        updates.has_changed().ok()?;
        let view = updates.borrow_and_update().clone()?;
        if view.album.id != album {
            updates.mark_changed();
            break;
        }
        // Re-evaluate priority on every frame, including operator jumps.
        let index = [Some(view.current), view.next]
            .into_iter()
            .flatten()
            .chain(view.current..sent.len())
            .chain(0..view.current)
            .find(|&i| sent.get(i) == Some(&false));
        let Some(i) = index else { break };
        let mut packet = album.as_bytes().to_vec();
        packet.push(i as u8);
        if let Some(jpeg) = view.thumbnail(i).await
            && jpeg.len() <= 192 * 1024
        {
            packet.extend(jpeg);
        }
        updates.has_changed().ok()?;
        tokio::time::timeout(Duration::from_secs(6), async {
            socket.send(Message::Binary(packet.into())).await.ok()?;
            loop {
                match socket.next().await?.ok()? {
                    Message::Binary(ack) if ack.as_ref() == [i as u8] => return Some(()),
                    Message::Ping(_) => socket.flush().await.ok()?,
                    _ => return None,
                }
            }
        })
        .await
        .ok()??;
        sent[i] = true;
    }
    let _ = socket.close(None).await;
    Some(())
}
