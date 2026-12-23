//! Serve the shared lyric and Bible pipelines to myPlan when a booth is offline.

use api::{Command, Reply, library::error, pb::ErrorCode};
use core::{editors, prep};
use engine::model::{Library, Presentation, Screen};
use std::error::Error;
use std::net::{Ipv4Addr, SocketAddr};
use std::path::PathBuf;
use std::sync::{Arc, mpsc};

fn main() -> Result<(), Box<dyn Error>> {
    let mut args = std::env::args_os().skip(1);
    let usage = "Usage: mypresenter-lyric-worker <127.0.0.1:port> <data directory>";
    let address: SocketAddr = args
        .next()
        .and_then(|arg| arg.into_string().ok())
        .ok_or(usage)?
        .parse()?;
    let data = PathBuf::from(args.next().ok_or(usage)?);
    if address.ip() != Ipv4Addr::LOCALHOST || args.next().is_some() {
        return Err(usage.into());
    }

    let house = engine::spelling::House::load(&data)?;
    let sheets = api::Library::from_model(&Library::default());
    let (queue, commands) = mpsc::channel::<(Command, Reply)>();
    let (api, server) = api::start(
        api::Config {
            addr: address,
            ..Default::default()
        },
        &sheets,
        Arc::new(queue.clone()),
    )?;
    api.set_spelling(engine::spelling::net::Net::new(house, &Library::default()));
    api.set_bible_files(prep::bible_files(&[data.join("bibles")]));
    let review = prep::spawn_lyric_review(api);
    let editing = editors::spawn(false);
    let stage = Library {
        screens: vec![Screen {
            name: "Default lyric layout".into(),
            width: 1920,
            height: 1080,
            ..Default::default()
        }],
        ..Default::default()
    };
    println!("api: ws://{}/api", server.addr);

    for (command, reply) in commands {
        let draft = match command {
            Command::ReviewLyrics {
                check,
                draft: Some(draft),
            } => {
                if let Some(doc) = song(&draft) {
                    if let Err(unavailable) = review.try_send((doc, 0, check, reply)) {
                        let (mpsc::TrySendError::Full((_, _, _, reply))
                        | mpsc::TrySendError::Disconnected((_, _, _, reply))) = unavailable;
                        let _ = reply.send(Err(error(
                            ErrorCode::Rejected,
                            "The lyric checker is busy. Try again.",
                        )));
                    }
                } else {
                    let _ = reply.send(Err(error(ErrorCode::BadRequest, "Select a song.")));
                }
                continue;
            }
            Command::FitScripture(presentation) => Some(editors::Job::Scripture {
                presentation,
                stage: stage.clone(),
                auto: Vec::new(),
                reply,
            }),
            Command::ReflowSong(proposal) => Some(editors::Job::Reflow {
                song: proposal,
                stage: stage.clone(),
                auto: Vec::new(),
                reply,
            }),
            Command::FitSavedLyrics(mut request) if request.base_revision == 0 => {
                let doc = request.draft.take().as_ref().and_then(song);
                if let Some(doc) = doc {
                    Some(editors::Job::FitSaved {
                        request,
                        doc,
                        revision: 0,
                        stage: stage.clone(),
                        auto: Vec::new(),
                        queue: queue.clone(),
                        reply,
                    })
                } else {
                    let _ = reply.send(Err(error(ErrorCode::BadRequest, "Select a song.")));
                    None
                }
            }
            _ => {
                let _ = reply.send(Err(error(
                    ErrorCode::BadRequest,
                    "This worker prepares lyric and Bible drafts.",
                )));
                None
            }
        };
        if let Some(job) = draft {
            let _ = editing.send(job);
        }
    }
    Ok(())
}

fn song(draft: &api::pb::Presentation) -> Option<Arc<Presentation>> {
    let doc = api::convert::presentation_back(draft);
    (matches!(doc.library.as_str(), "Song" | "SING") && doc.bible_reference.is_none())
        .then(|| Arc::new(doc))
}
