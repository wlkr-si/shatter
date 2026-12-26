use super::*;
use line::{ask, field, rows};
use rune::{DragItem, Image, SurfaceFit, TextStyle, el, icon, text_input};
use ui::{glyph, scroll};

pub struct Library {
    query: TextEdit,
    entries: Vec<(Value, Option<Image>)>,
    pub selected: Option<Value>,
    limit: usize,
}

impl Library {
    pub fn picture(&self) -> Option<&Value> {
        self.selected.as_ref().filter(|v| v["kind"] != "video").or_else(|| self.entries.iter().map(|(v, _)| v).find(|v| v["kind"] != "video"))
    }
    pub fn new() -> Self {
        Self { query: TextEdit::new(""), entries: vec![], selected: None, limit: 60 }
    }
}

impl Window {
    pub fn search(&mut self) {
        let query = self.library.query.text.clone();
        let limit = self.library.limit;
        let request = if query.trim().is_empty() {
            json!({"ask":"history.list","limit":(limit+1).min(1000)})
        } else {
            json!({"ask":"history.search","query":query,"limit":(limit+1).min(1000)})
        };
        self.run(
            move || {
                let answer = ask(request)?;
                let root = line::home().join("captures");
                Ok(rows(&answer, "captures")
                    .into_iter()
                    .map(|entry| {
                        let dir = root.join(field(&entry, "id"));
                        let render = dir.join("render.png");
                        let path = field(&entry, "thumb");
                        let file = if render.is_file() {
                            render
                        } else if path.is_empty() {
                            dir.join("thumb.jpg")
                        } else {
                            path.into()
                        };
                        (entry, file)
                    })
                    .collect::<Vec<_>>())
            },
            move |s, entries| {
                if s.library.query.text != query || s.library.limit != limit {
                    return;
                }
                s.library.entries.clear();
                s.library.entries = entries
                    .into_iter()
                    .map(|(entry, file)| {
                        let image = s.cache.as_ref().map(|cache| cache.file_scaled(file, 320., 2.));
                        (entry, image)
                    })
                    .collect();
            },
        );
    }

    fn open_capture(&mut self, entry: Value) {
        if entry["kind"] == "video" {
            self.details(entry)
        } else {
            self.library.selected = Some(entry);
            self.go("Editor")
        }
    }

    fn details(&mut self, entry: Value) {
        let id = field(&entry, "id").to_owned();
        self.library.selected = Some(entry);
        self.run(
            move || ask(json!({"ask":"history.show","id":id})),
            |s, reply| {
                let entry = reply.get("capture").unwrap_or(&reply);
                if s.library.selected.as_ref().map(|v| &v["id"]) == Some(&entry["id"]) {
                    s.library.selected = Some(entry.clone());
                }
            },
        )
    }
}

fn name(v: &Value) -> &str {
    ["name", "title", "app", "id"].iter().map(|key| field(v, key)).find(|x| !x.is_empty()).unwrap_or("Capture")
}

fn details(k: Look, v: &Value) -> El {
    let mut pane = scroll("details")
        .w(212.)
        .min_w(212.)
        .grow(0.)
        .gap(16.)
        .px(16.)
        .pt(12.)
        .child(row().w_full().center_y().justify_between().child(label("Details", k.ink, 14., 600.)).child(glyph(
            k,
            "close-details",
            "Close details",
            &icons::X,
            |s, _| s.library.selected = None,
        )))
        .child(label(name(v), k.ink, 16., 500.).wrap());
    for (title, item) in [
        ("Size", format!("{} × {}", v["w"], v["h"])),
        ("App", field(v, "app").to_owned()),
        ("Window", field(v, "title").to_owned()),
        ("Captured", field(v, "at").split('.').next().unwrap_or_default().replace('T', " ")),
        ("Source", field(v, "source").to_owned()),
        ("Saved", field(v, "saved").to_owned()),
        ("Tags", rows(v, "tags").iter().filter_map(Value::as_str).collect::<Vec<_>>().join(", ")),
    ] {
        if !item.is_empty() {
            pane = pane.child(col().gap(2.).w_full().child(label(title, k.soft, 12., 400.)).child(label(&item, k.ink, 13., 400.).wrap()))
        }
    }
    if v["kind"] == "video" {
        let id = field(v, "id").to_owned();
        pane.child(button(k, "save-video", "Save copy", true, move |s, _| {
            let capture = id.clone();
            s.run(move || line::file_command(&["save", &capture]), |s, response| s.notice = format!("Saved {}", field(&response, "path")))
        }))
    } else {
        pane.child(button(k, "edit", "Edit", true, |s, _| s.go("Editor")))
    }
}

fn tile(s: &Window, k: Look, v: &Value, img: &Option<Image>, w: f32) -> El {
    let id = field(v, "id").to_owned();
    let selected = s.library.selected.as_ref().is_some_and(|p| p["id"] == v["id"]);
    let (entry, info) = (v.clone(), v.clone());
    let mut picture = el().size(w - 6., (w - 6.) * 0.63).fill(k.mat).border(1., k.line).radius(4.);
    if let Some(image) = img {
        picture = picture.pixels_fit(image.pixels(), SurfaceFit::Fit)
    }
    let title = name(v);
    let drag_id = id.clone();
    let video = v["kind"] == "video";
    let ext = if video { field(v, "original").rsplit('.').next().unwrap_or("mp4") } else { "png" };
    let filename = format!("{id}.{ext}");
    let preview = col()
        .key(format!("capture-{id}"))
        .label(title.to_owned())
        .role("button")
        .focusable(true)
        .w(w)
        .padding(3.)
        .radius(6.)
        .border(2., if selected { k.focus } else { rune::Color::TRANSPARENT })
        .hover(k.ink.alpha(0.055))
        .on_press(move |s: &mut Window| s.open_capture(entry.clone()))
        .drag_out(move |_: &Window| {
            let capture = drag_id.clone();
            Some(DragItem::new().promise(&filename, move |destination| {
                let op = if video { "history.show" } else { "render" };
                let reply = ask(json!({"ask":op,"id":capture})).map_err(std::io::Error::other)?;
                let source = field(&reply, if video { "original" } else { "path" });
                std::fs::copy(source, destination).map(|_| ())
            }))
        })
        .child(picture);
    col().w(w).child(preview).child(
        row().w_full().pl(4.).center_y().justify_between().child(label(title, k.ink, 13., 500.).min_w(0.).truncate()).child(glyph(
            k,
            &format!("details-{id}"),
            &format!("Details for {title}"),
            &icons::INFO,
            move |s, _| s.details(info.clone()),
        )),
    )
}

pub fn view(s: &Window, k: Look, width: f32) -> El {
    let lib = &s.library;
    let input = text_input(&lib.query, TextStyle::new(13., 400.))
        .key("search")
        .label("Search captures")
        .single_line()
        .min_w(0.)
        .grow(1.)
        .color(k.ink)
        .spellcheck(false)
        .placeholder("Search", k.soft)
        .on_edit(|s: &mut Window| &mut s.library.query)
        .on_input_change(|s: &mut Window, _| {
            s.library.limit = 60;
            s.search()
        })
        .on_submit(|s: &mut Window, _| {
            if let Some((first, _)) = s.library.entries.first() {
                s.open_capture(first.clone())
            }
        });
    let mut search =
        row().center_y().gap(8.).pl(10.).pr(6.).h(32.).w(240.).fill(k.mat).radius(6.).child(icon(&icons::SEARCH, 15.).color(k.soft)).child(input);
    if !lib.query.text.is_empty() {
        search = search.child(glyph(k, "clear-search", "Clear search", &icons::X, |s, _| {
            s.library.query = TextEdit::new("");
            s.search()
        }))
    }
    let more = lib.entries.len() > lib.limit;
    let count = lib.entries.len().min(lib.limit);
    let bar = row()
        .w_full()
        .px(24.)
        .h(52.)
        .center_y()
        .justify_between()
        .child(row().gap(10.).center_y().child(label("Captures", k.ink, 22., 600.).role("heading")).child(label(
            &format!("{count}{}", if more { "+" } else { "" }),
            k.soft,
            14.,
            400.,
        )))
        .child(row().gap(8.).center_y().child(search).child(glyph(k, "refresh", "Refresh", &icons::ROTATECW, |s, _| s.search())));
    let free = width - 48. - if lib.selected.is_some() { 212. } else { 0. };
    let cols = ((free + 14.) / 228.).floor().max(1.) as usize;
    let w = ((free + 14.) / cols as f32 - 14.).floor();
    let mut list = scroll("captures").min_w(free + 48.).max_w(free + 48.).px(24.).pt(12.).pb(24.).gap(14.);
    for chunk in lib.entries[..count].chunks(cols) {
        let mut strip = row().gap(14.);
        for (v, img) in chunk {
            strip = strip.child(tile(s, k, v, img, w))
        }
        list = list.child(strip);
    }
    if more {
        list = list.child(button(k, "more", "Show more", false, |s, _| {
            s.library.limit = (s.library.limit + 60).min(1000);
            s.search()
        }))
    }
    if count == 0 && s.pending == 0 {
        list = list.center().child(label(if lib.query.text.is_empty() { "No captures" } else { "No matches" }, k.soft, 16., 500.));
    }
    let mut body = row().grow(1.).min_h(0.).w_full().child(list);
    if let Some(v) = &lib.selected {
        body = body.child(details(k, v))
    }
    col().grow(1.).min_h(0.).w_full().child(bar).child(body)
}
