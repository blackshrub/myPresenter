//! A PIC selects a stored slide or a temporary Bible passage. Only the local
//! core supplies slide elements and file references to the off-air compositor.
use serde_json::{Value, json};

pub(super) struct Selection {
    screen: String,
    index: usize,
    stored: Option<(String, u64)>,
    card: Option<Card>,
    after_lookup: Option<Value>,
    lyric: Option<Words>,
}

// Only plain words and typed translations may cross the preview boundary.
// Layout, imagery and the template always come from the local editor.
struct Words {
    boxes: Vec<String>,
    languages: Option<api::pb::LyricLanguages>,
}

impl Words {
    fn read(value: &Value) -> Option<Self> {
        let boxes: Vec<String> = serde_json::from_value(value.get("words")?.clone()).ok()?;
        if boxes.is_empty() || boxes.len() > 128 || boxes.iter().any(|s| s.len() > 65536) { return None; }
        let languages = value.get("languages").map(|v| serde_json::from_value(v.clone())).transpose().ok()?;
        if value.as_object()?.len() != 1 + usize::from(languages.is_some()) { return None; }
        Some(Self { boxes, languages })
    }

    fn apply(&self, slide: &mut Value) -> Result<(), &'static str> {
        let invalid = "The lyric slide changed. Reopen the preview.";
        let paired = slide.get("lyricLanguages").is_some();
        let mut boxes = self.boxes.iter();
        for element in slide["elements"].as_array_mut().ok_or(invalid)? {
            let Some(text) = element.get_mut("text") else { continue };
            if text["name"] == engine::model::FIXED_TEMPLATE_TEXT ||
                paired && text["text"].as_str().unwrap_or_default().trim().is_empty() { continue; }
            text["text"] = json!(boxes.next().ok_or(invalid)?);
        }
        if boxes.next().is_some() { return Err(invalid); }
        if let Some(languages) = &self.languages {
            slide["lyricLanguages"] = serde_json::to_value(languages).map_err(|_| invalid)?;
        } else if paired { return Err(invalid); }
        Ok(())
    }
}

struct Card {
    link: Value,
    segment: Option<Value>,
}

impl Card {
    fn resolve(snapshot: &str, card: &Value, presentation: &str) -> Option<Self> {
        if card.as_object()?.len() != 3 { return None; }
        let message: Value = serde_json::from_str(snapshot).ok()?;
        let plan = ["rundowns", "templates"].iter()
            .flat_map(|key| message["snapshot"][key].as_array().into_iter().flatten())
            .find(|doc| doc["id"] == card["documentId"] && doc["revision"] == card["revision"])?;
        for group in plan["segments"].as_array()? {
            for item in group["items"].as_array().into_iter().flatten() {
                if item["id"] == card["itemId"] && item["presentation"]["presentationId"] == presentation {
                    return Some(Self { link: item["presentation"].clone(), segment: group.get("media").cloned() });
                }
            }
        }
        None
    }

    fn paginate(&self, source: &Value) -> Result<Option<Value>, &'static str> {
        if self.link["slideRange"].get("verses").is_none() { return Ok(None); }
        let invalid = "The passage changed. Reopen the card.";
        let link = serde_json::from_value(self.link.clone()).map_err(|_| invalid)?;
        let kind = api::pb::playlist_item::Kind::Presentation(link);
        let engine::model::PlaylistItem::Presentation { slide_range, .. } =
            api::convert::playlist_item_back(&kind).map_err(|_| invalid)? else { return Err(invalid); };
        let doc = serde_json::from_value(source.clone()).map_err(|_| invalid)?;
        let pages = engine::bible::paginate(api::convert::presentation_back(&doc).into(), slide_range.as_ref())?;
        serde_json::to_value(api::convert::presentation(&pages)).map(Some).map_err(|_| invalid)
    }
}

pub(super) fn select(message: &Value, snapshot: Option<&str>) -> Option<(Selection, Value)> {
    let request = message.get("request")?;
    let args = request.get("previewSlide")?;
    if message.as_object()?.len() != 1 || request.as_object()?.len() != 2 || request["id"] != "1" {
        return None;
    }
    let screen = args["screen"].as_str()?;
    let index = args["index"].as_u64()?;
    if screen.is_empty()
        || screen.len() > 128
        || screen.chars().any(char::is_control)
        || index >= 10000
    {
        return None;
    }
    let lyric = match args.get("lyric") {
        Some(value) => Some(Words::read(value)?),
        None => None,
    };
    let mut card = None;
    let (stored, mut read) = if let Some(id) = args["presentation"].as_str() {
        if let Some(key) = args.get("card") {
            card = Some(Card::resolve(snapshot?, key, id)?);
        }
        if args.as_object()?.len() != 4 + usize::from(card.is_some()) + usize::from(lyric.is_some())
            || id.is_empty()
            || id.len() > 96
            || id.chars().any(char::is_control)
        {
            return None;
        }
        let revision = args["revision"].as_str()?.parse::<u64>().ok()?;
        (
            Some((id.to_owned(), revision)),
            json!({"request":{"id":"1","getPresentation":{"id":id}}}),
        )
    } else if lyric.is_some() {
        if args.as_object()?.len() != 3 || index != 0 { return None; }
        // Ask the editor for a single new slide in its own house style.
        (None, json!({"request":{"id":"1","proposeSong":{"text":"Preview","library":"Song","reviewOnly":true}}}))
    } else {
        let passage = args.get("passage")?;
        if args.as_object()?.len() != 3 || passage["preview"] != true {
            return None;
        }
        (None, json!({"request":{"id":"1","makeScripture":passage}}))
    };
    if !super::plan_request(&read) {
        return None;
    }
    // A preset list is consumed here and never leaves the booth.
    let after_lookup = card.as_ref().filter(|c| c.link.get("displayOverride").is_none()
        && c.link["displayPresetId"].as_str().is_some_and(|id| !id.is_empty()))
        .map(|_| std::mem::replace(&mut read, json!({"request":{"id":"1","getDisplayPresets":{}}})));
    Some((
        Selection {
            screen: screen.to_owned(),
            index: index as usize,
            stored, card, after_lookup, lyric,
        },
        read,
    ))
}

impl Selection {
    pub(super) fn after_presets(&mut self, response: &Value) -> Option<Value> {
        let read = self.after_lookup.take()?;
        let card = self.card.as_mut()?;
        if let Some(preset) = response["displayPresets"]["presets"].as_array().into_iter().flatten()
            .find(|p| p["look"]["id"] == card.link["displayPresetId"])
        {
            card.link["displayOverride"] = preset.clone();
        }
        Some(read)
    }

    pub(super) fn render(&self, response: &Value) -> Result<Value, &'static str> {
        let source = &response["presentation"];
        let presentation = if self.stored.is_none() && self.lyric.is_some() {
            &response["songProposal"]["presentation"]
        } else { &source["presentation"] };
        if let Some((id, revision)) = &self.stored {
            let current = source["revision"]
                .as_str()
                .and_then(|s| s.parse().ok())
                .or_else(|| source["revision"].as_u64())
                .unwrap_or(0);
            if presentation["id"].as_str() != Some(id) || current != *revision {
                return Err("The library item changed. Open the preview again.");
            }
        }
        if self.lyric.is_some() {
            if !matches!(presentation["library"].as_str(), Some("Song" | "SING")) {
                return Err("The booth could not prepare the song.");
            }
        } else if self.stored.is_none() && presentation["library"] != "Ayat" {
            return Err("The booth could not prepare this passage.");
        }
        let pages = self.card.as_ref().map(|c| c.paginate(presentation)).transpose()?.flatten();
        let presentation = pages.as_ref().unwrap_or(presentation);
        // The authored index identifies a part, even on an audience screen
        // where all parts of that same reading page remain visible together.
        let mut slide = presentation["groups"]
            .as_array()
            .into_iter()
            .flatten()
            .flat_map(|group| group["slides"].as_array().into_iter().flatten())
            .nth(self.index)
            .ok_or("The booth could not find this slide.")?;
        let page;
        if presentation["liturgyScreenId"].as_str().is_some_and(|id| !id.is_empty() && id != self.screen) {
            let doc: api::pb::Presentation = serde_json::from_value(presentation.clone())
                .map_err(|_| "The booth could not read the liturgy.")?;
            let section = doc.groups.iter().position(|g| g.slides.iter().any(|part| slide["id"] == part.id))
                .ok_or("The reading page changed.")?;
            let pages = api::convert::presentation_back(&doc).liturgy_pages()?;
            let source = pages.get(section).ok_or("The reading page changed.")?;
            page = serde_json::to_value(api::convert::slide(source)).map_err(|_| "The reading page changed.")?;
            slide = &page;
        }
        // The renderer drops actions and transitions. No path or override
        // from the remote request reaches RenderOutput.
        let mut output = json!({"screenId":self.screen, "slide":slide, "width":960});
        if let Some(lyric) = &self.lyric { lyric.apply(&mut output["slide"])?; }
        if let Some(card) = &self.card {
            if let Some(segment) = &card.segment { output["segment"] = segment.clone(); }
            if let Some(path) = card.link.get("backgroundPath") { output["backgroundPath"] = path.clone(); }
            if let Some(preset) = card.link.get("displayOverride") { output["preset"] = preset.clone(); }
        }
        Ok(json!({"request":{"id":"1","renderOutput":output}}))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn draft_words_keep_local_layers_and_the_house_template() {
        let mut request = json!({"request":{"id":"1","previewSlide":{"index":0,"screen":"main",
            "lyric":{"words":["Pagi"],"languages":{"source":"id","primary":"id","translations":[{"language":"en","text":"Morning"}]}}}}});
        let (new, read) = select(&request, None).unwrap();
        assert_eq!(read["request"]["proposeSong"]["reviewOnly"], true);
        let song = json!({"library":"Song","id":"s","groups":[{"slides":[{"elements":[
            {"text":{"name":"@fixed-text","text":"Local"}},{"text":{"text":"Old","font":"House"}}]}]}]});
        let frame = new.render(&json!({"songProposal":{"presentation":song}})).unwrap();
        let slide = &frame["request"]["renderOutput"]["slide"];
        assert_eq!(slide["elements"][0]["text"]["text"], "Local");
        assert_eq!(slide["elements"][1]["text"], json!({"text":"Pagi","font":"House"}));
        assert_eq!(slide["lyricLanguages"]["translations"][0]["text"], "Morning");
        request["request"]["previewSlide"]["presentation"] = json!("s");
        request["request"]["previewSlide"]["revision"] = json!("3");
        let (saved, _) = select(&request, None).unwrap();
        assert!(saved.render(&json!({"presentation":{"revision":"2","presentation":song}})).is_err());
        assert!(saved.render(&json!({"presentation":{"revision":"3","presentation":song}})).is_ok());
        request["request"]["previewSlide"]["lyric"]["backgroundPath"] = json!("ignored");
        assert!(select(&request, None).is_none());
    }

    #[test]
    fn preview_liturgy_selects_the_parent_only_outside_the_parts_screen() {
        let part = |id: &str| json!({"id":id,"enabled":true,"elements":[{"text":{"text":id}}]});
        let doc = json!({"presentation":{"revision":"2","presentation":{
            "id":"creed","library":"Liturgi","liturgyScreenId":"stream",
            "groups":[{"id":"first","slides":[part("A"),part("B")]},{"id":"next","slides":[part("C")]}]
        }}});
        for (screen, index, expected) in [("hall", 1, "A\nB"), ("stream", 1, "B"), ("hall", 2, "C")] {
            let select = Selection { screen: screen.into(), index, stored: Some(("creed".into(), 2)), card: None, after_lookup: None, lyric: None };
            let result = select.render(&doc).unwrap();
            assert_eq!(result["request"]["renderOutput"]["slide"]["elements"][0]["text"]["text"], expected);
        }
    }

    #[test]
    fn card_preview_only_uses_the_local_revision_and_local_preset() {
        let snapshot = json!({"snapshot":{"rundowns":[{"id":"doc","revision":"3","segments":[{
            "media":{"stageTimerSeconds":60},"items":[{"id":"one","presentation":{
                "presentationId":"song","backgroundPath":"local.png","displayPresetId":"main"
            }}]
        }]}]}}).to_string();
        let mut request = json!({"request":{"id":"1","previewSlide":{"screen":"qa","index":0,
            "presentation":"song","revision":"2","card":{"documentId":"doc","itemId":"one","revision":"3"}
        }}});
        let (mut choice, read) = select(&request, Some(&snapshot)).unwrap();
        assert!(read["request"]["getDisplayPresets"].is_object());
        let get = choice.after_presets(&json!({"displayPresets":{"presets":[
            {"look":{"id":"other"}},{"look":{"id":"main"}}
        ]}})).unwrap();
        assert_eq!(get["request"]["getPresentation"]["id"], "song");
        let render = choice.render(&json!({"presentation":{"revision":"2","presentation":{
            "id":"song","groups":[{"slides":[{"id":"first"}]}]
        }}})).unwrap();
        let output = &render["request"]["renderOutput"];
        assert_eq!(output["preset"]["look"]["id"], "main");
        assert_eq!(output["backgroundPath"], "local.png");
        assert_eq!(output["segment"]["stageTimerSeconds"], 60);
        assert!(select(&request, None).is_none());
        let key = &mut request["request"]["previewSlide"]["card"];
        key["backgroundPath"] = json!("injected.png");
        assert!(select(&request, Some(&snapshot)).is_none());
        request["request"]["previewSlide"]["card"] = json!({"documentId":"doc","itemId":"one","revision":"4"});
        assert!(select(&request, Some(&snapshot)).is_none());
    }

    #[test]
    fn preview_uses_only_the_selected_local_slide_and_exact_revision() {
        let mut message = json!({"request":{"id":"1","previewSlide":{
            "screen":"projector","index":1,"presentation":"song","revision":"41"
        }}});
        let (choice, read) = select(&message, None).unwrap();
        assert_eq!(read["request"]["getPresentation"]["id"], "song");
        let mut response = json!({"presentation":{"revision":"41","presentation":{
            "id":"song","groups":[{"slides":[{"id":"A"}]},{"slides":[{"id":"B"}]}]
        }}});
        let command = choice.render(&response).unwrap();
        assert_eq!(command["request"]["renderOutput"]["slide"]["id"], "B");
        assert!(!super::super::plan_request(&command));
        response["presentation"]["revision"] = json!("42");
        assert!(choice.render(&response).is_err());
        message["request"]["previewSlide"]["backgroundPath"] = json!("unexpected");
        assert!(select(&message, None).is_none());
        message["request"]["previewSlide"] = json!({"screen":"projector","index":0,"passage":{
            "bible":"TB","library":"Ayat","reference":"Yoh 1:1","fitOutputs":true,
            "translationInReference":true,"verseNumbers":true,"preview":false,"slideParts":0
        }});
        assert!(select(&message, None).is_none());
        message["request"]["previewSlide"]["passage"]["preview"] = json!(true);
        assert!(select(&message, None).is_some());
    }
}
