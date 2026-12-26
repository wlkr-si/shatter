mod actions;
use super::*;
use chrono::{DateTime, Local};
use line::{ask, field, rows};
use rune::{DragItem, Image, Mods, SurfaceFit, Transition, el, icon};
use std::{
    cell::{Cell, RefCell},
    collections::{BTreeSet, VecDeque},
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    rc::Rc,
    sync::{
        Arc,
        atomic::{AtomicU64, Ordering},
    },
    time::Duration,
};
use ui::{glyph, scroll};

struct Item {
    meta: Value,
    path: PathBuf,
    edited: bool,
    day: String,
    time: String,
    duration: String,
}
impl Item {
    fn id(&self) -> &str {
        field(&self.meta, "id")
    }
    fn values(&self, i: usize) -> Vec<&str> {
        match i {
            0 => vec![field(&self.meta, "app")],
            1 => vec![if self.meta["kind"] == "video" { "Video" } else { "Image" }],
            2 => self.meta["tags"].as_array().into_iter().flatten().filter_map(Value::as_str).collect(),
            _ => vec![&self.day],
        }
    }
    fn date(&mut self, now: DateTime<Local>) {
        let Ok(at) = DateTime::parse_from_rfc3339(field(&self.meta, "at")) else { return };
        let at = at.with_timezone(&Local);
        let mins = (now - at).num_minutes();
        let days = (now.date_naive() - at.date_naive()).num_days();
        self.day = match days {
            0 => "Today".into(),
            1 => "Yesterday".into(),
            _ => at.format("%a, %b %-d, %Y").to_string(),
        };
        self.time = match days {
            0 if mins < 1 => "Now".into(),
            0 if mins < 60 => format!("{mins} min"),
            1 => at.format("Yesterday %H:%M").to_string(),
            _ => at.format("%H:%M").to_string(),
        };
    }
}
type Grid = Rc<Vec<(usize, usize, bool)>>;
pub struct Library {
    pub denied: bool,
    shortcut: String,
    query: TextEdit,
    items: Vec<Item>,
    pub selected: Option<Value>,
    pub undo: Vec<String>,
    shared: BTreeSet<String>,
    picks: BTreeSet<String>,
    anchor: String,
    details: bool,
    large: bool,
    tag: Option<TextEdit>,
    filters: [String; 4],
    choices: [Vec<String>; 4],
    menu: Option<usize>,
    visible: Vec<usize>,
    columns: Cell<usize>,
    layout: RefCell<Grid>,
    layout_version: u64,
    images: RefCell<VecDeque<(PathBuf, Image)>>,
    latest: String,
    generation: Arc<AtomicU64>,
}
impl Library {
    pub fn picture(&self) -> Option<&Value> {
        self.selected.as_ref().or_else(|| self.visible.first().map(|&i| &self.items[i].meta))
    }
    pub fn new() -> Self {
        Self {
            denied: false,
            shortcut: String::new(),
            query: TextEdit::new(""),
            items: vec![],
            selected: None,
            undo: vec![],
            shared: BTreeSet::new(),
            picks: BTreeSet::new(),
            anchor: String::new(),
            details: false,
            large: false,
            tag: None,
            filters: Default::default(),
            choices: Default::default(),
            menu: None,
            visible: vec![],
            columns: Cell::new(1),
            layout: RefCell::default(),
            layout_version: 0,
            images: RefCell::default(),
            latest: String::new(),
            generation: Arc::default(),
        }
    }
    fn layout(&self, cols: usize) -> Grid {
        if self.columns.get() == cols && !self.layout.borrow().is_empty() {
            return self.layout.borrow().clone();
        }
        self.columns.set(cols);
        let mut plan = vec![];
        let mut pos = 0;
        while pos < self.visible.len() {
            let day = &self.items[self.visible[pos]].day;
            let count = self.visible[pos..].iter().take_while(|&&i| self.items[i].day == *day).count();
            for start in (0..count).step_by(cols) {
                plan.push((pos + start, pos + (start + cols).min(count), start == 0));
            }
            pos += count;
        }

        let grid = Rc::new(plan);
        *self.layout.borrow_mut() = grid.clone();
        grid
    }
    fn filter(&mut self) {
        self.layout_version += 1;
        self.layout.take();
        self.visible = self
            .items
            .iter()
            .enumerate()
            .filter(|(_, item)| self.filters.iter().enumerate().all(|(i, f)| f.is_empty() || item.values(i).contains(&f.as_str())))
            .map(|(i, _)| i)
            .collect();
        let ids: BTreeSet<_> = self.visible.iter().map(|&i| self.items[i].id()).collect();
        self.picks.retain(|id| ids.contains(id.as_str()));
        if let Some(v) = &self.selected {
            self.selected = self.visible.iter().find(|&&i| self.items[i].meta["id"] == v["id"]).map(|&i| self.items[i].meta.clone());
        }
        if self.selected.is_none() {
            self.details = false;
            self.large = false
        }
        if self.picks.is_empty() {
            self.tag = None;
        }
    }
    fn update(&mut self, entries: Vec<Item>) {
        self.latest = entries
            .first()
            .filter(|e| !self.items.is_empty() && self.items.first().is_some_and(|old| e.id() > old.id()))
            .map_or(String::new(), |v| v.id().into());
        self.items = entries;
        self.images.borrow_mut().clear();
        self.dates();
    }
    fn dates(&mut self) {
        let now = Local::now();
        for item in &mut self.items {
            item.date(now)
        }
        for (i, choices) in self.choices.iter_mut().enumerate() {
            let mut seen = BTreeSet::new();
            *choices = self.items.iter().flat_map(|it| it.values(i)).filter(|s| !s.is_empty() && seen.insert(*s)).map(str::to_owned).collect();
            if i != 3 {
                choices.sort()
            }
        }
        self.filter()
    }
    fn pick(&mut self, i: usize, extend: bool, toggle: bool) {
        let Some(item) = self.items.get(i) else { return };
        let id = item.id().to_owned();
        self.selected = Some(item.meta.clone());
        if !toggle {
            self.picks.clear()
        }
        if extend
            && let Some(start) = self.visible.iter().position(|&j| self.items[j].id() == self.anchor)
            && let Some(end) = self.visible.iter().position(|&j| i == j)
        {
            for &j in &self.visible[start.min(end)..=start.max(end)] {
                self.picks.insert(self.items[j].id().into());
            }
        } else {
            self.anchor = id.clone();
            if !self.picks.insert(id.clone()) {
                self.picks.remove(&id);
                self.selected = self.visible.iter().map(|&j| &self.items[j]).find(|v| self.picks.contains(v.id())).map(|v| v.meta.clone());
            }
        }
        if self.picks.is_empty() {
            self.tag = None;
            self.selected = None;
            self.details = false
        }
    }
}

pub fn stamp(path: &Path) -> Option<(u64, std::time::SystemTime)> {
    let meta = path.metadata().ok()?;
    Some((meta.ino(), meta.modified().ok()?))
}

pub fn watch(handle: AppHandle<Window>) {
    use notify::{Event, RecursiveMode, Watcher};
    std::thread::spawn(move || {
        let root = line::home();
        let dir = root.join("captures");
        let edits = root.join("run/library-edits");
        let uploads = root.join("uploaders");
        let socket = root.join("run/shatter.sock");
        let (send, events) = mpsc::channel::<()>();
        let captures = dir.clone();
        let mut watcher = notify::recommended_watcher(move |event: notify::Result<Event>| {
            let relevant = event.map_or(true, |event| {
                !event.kind.is_access()
                    && (event.need_rescan()
                        || event.paths.iter().any(|path| {
                            let Ok(path) = path.strip_prefix(&captures) else { return false };
                            path.components().count() <= 1
                                || path
                                    .file_name()
                                    .is_some_and(|name| matches!(name.to_str(), Some("meta.json" | "original.mp4" | "original.png" | "text.json")))
                        }))
            });
            if relevant {
                let _ = send.send(());
            }
        })
        .ok();
        if let Some(watcher) = &mut watcher {
            let _ = watcher.watch(&dir, RecursiveMode::Recursive);
        }
        let modified = || [&dir, &edits, &uploads].map(|path| stamp(path));
        let mut last = modified();
        let mut resident = stamp(&socket);
        let mut minute = Local::now().timestamp() / 60;
        loop {
            std::thread::sleep(Duration::from_millis(550));
            let rescanned = events.try_iter().count() != 0;
            let next = modified();
            let next_resident = stamp(&socket);
            let restarted = next_resident.is_some() && resident != next_resident;
            resident = next_resident;
            let now = Local::now().timestamp() / 60;
            if rescanned || restarted || next != last || minute != now {
                let changed = rescanned || next[..2] != last[..2];
                let shared = next[2] != last[2];
                last = next;
                minute = now;
                handle.update(move |s, _| {
                    if s.page == "Library" {
                        if restarted {
                            s.library();
                            return;
                        }
                        if changed {
                            s.search();
                        } else {
                            s.library.dates();
                        }
                        if shared {
                            s.shared()
                        }
                    } else if s.page == "Uploaders" && shared {
                        s.uploaders();
                    }
                });
            }
        }
    });
}

impl Window {
    pub fn library(&mut self) {
        self.run(
            || {
                let denied = ask(json!({"ask":"screen.permission"}))?["granted"] == false;
                let hotkey = ask(json!({"ask":"settings.get","key":"hotkey_region"}))?;
                Ok((denied, field(&hotkey, "value").to_owned()))
            },
            |s, (denied, hotkey)| {
                s.library.denied = denied;
                s.library.shortcut = hotkey
            },
        );
        self.search();
        self.shared()
    }
    fn shared(&mut self) {
        self.run(
            || ask(json!({"ask":"window.shared"})),
            |s, result| s.library.shared = rows(&result, "ids").iter().filter_map(Value::as_str).map(str::to_owned).collect(),
        )
    }
    pub fn search(&mut self) {
        let query = self.library.query.text.clone();
        let current = self.library.generation.clone();
        let generation = current.fetch_add(1, Ordering::Relaxed) + 1;
        let request = json!({"ask":if query.trim().is_empty(){"history.list"}else{"history.search"},"query":query.trim(),"limit":1000});
        self.run(
            move || {
                if generation != current.load(Ordering::Relaxed) {
                    return Ok(Vec::new());
                }
                let mut answer = ask(request)?;
                let Value::Array(entries) = answer["captures"].take() else { return Err("Cannot read the capture list.".into()) };
                let root = line::home().join("captures");
                Ok(entries
                    .into_iter()
                    .map(|meta| {
                        let dir = root.join(field(&meta, "id"));
                        let render = dir.join("render.png");
                        let edited = dir.join("edit.json").is_file();
                        if edited && !render.is_file() && meta["kind"] != "video" {
                            let _ = ask(json!({"ask":"render","id":meta["id"]}));
                        }
                        let path = if edited { render } else { dir.join("thumb.jpg") };
                        let duration = if meta["kind"] == "video" {
                            let path = field(&meta, "original");
                            if edited {
                                ask(json!({"ask":"video.edit","id":meta["id"],"action":"show"}))
                                    .ok()
                                    .and_then(|v| v["plan"]["duration"].as_f64())
                                    .map(|seconds| {
                                        let n = seconds.round() as u64;
                                        format!("▶ {}:{:02}", n / 60, n % 60)
                                    })
                                    .unwrap_or_else(|| "Unavailable".into())
                            } else if !Path::new(path).is_file() {
                                "Missing video".into()
                            } else if let Some(seconds) = ask(json!({"ask":"video.info","path":path})).ok().and_then(|v| v["duration"].as_f64()) {
                                let seconds = seconds.round() as u64;
                                format!("▶ {}:{:02}", seconds / 60, seconds % 60)
                            } else {
                                "Video".into()
                            }
                        } else {
                            String::new()
                        };
                        Item { meta, edited, path, day: String::new(), time: String::new(), duration }
                    })
                    .collect())
            },
            move |s, items| {
                if generation == s.library.generation.load(Ordering::Relaxed) && s.page == "Library" {
                    s.library.update(items)
                }
            },
        );
    }
    fn open_capture(&mut self, i: usize) {
        self.library.pick(i, false, false);
        self.library.large = false;
        self.go("Editor")
    }
}
pub fn name(v: &Value) -> &str {
    let filename = field(v, "name");
    let id = field(v, "id");
    let source = field(v, "source");
    let generated =
        filename.strip_prefix("Shatter-").and_then(|rest| rest.strip_prefix(id)).is_some_and(|suffix| matches!(suffix, "" | ".png" | ".mp4"))
            || matches!(source, "region" | "file-region" | "window" | "screen" | "display" | "all") && filename.strip_suffix(".png") == Some(source)
            || source == "overlay" && filename == "Selection.png";
    if !filename.trim().is_empty() && !generated {
        return filename;
    }
    ["title", "app"].into_iter().map(|key| field(v, key)).find(|x| !x.trim().is_empty()).unwrap_or_else(|| match source {
        "region" | "file-region" | "overlay" => "Area",
        "screen" | "display" | "all" => "Screen",
        "window" => "Window",
        _ if v["kind"] == "video" => "Recording",
        _ => "Screen",
    })
}

fn details(k: Look, v: &Value) -> El {
    let mut pane = scroll("details")
        .w(212.)
        .min_w(212.)
        .grow(0.)
        .gap(16.)
        .px(16.)
        .pt(12.)
        .child(row().w_full().center_y().justify_between().child(k.label("Details", k.ink, 14., 600.)).child(glyph(
            k,
            "close-details",
            "Close details",
            &icons::X,
            |s, _| s.library.details = false,
        )))
        .child(k.label(name(v), k.ink, 16., 500.).wrap());
    for (title, item) in [
        ("File name", field(v, "name").to_owned()),
        ("Size", format!("{} × {}", v["w"], v["h"])),
        ("App", field(v, "app").to_owned()),
        ("Window", field(v, "title").to_owned()),
        ("Captured", field(v, "at").split('.').next().unwrap_or_default().replace('T', " ")),
        ("Source", field(v, "source").to_owned()),
        ("Saved", field(v, "saved").to_owned()),
        ("Tags", rows(v, "tags").iter().filter_map(Value::as_str).collect::<Vec<_>>().join(", ")),
    ] {
        if !item.is_empty() {
            pane = pane.child(col().gap(2.).w_full().child(k.label(title, k.soft, 12., 400.)).child(k.label(&item, k.ink, 13., 400.).wrap()))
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

fn image(s: &Window, k: Look, item: &Item, large: bool) -> El {
    let mut panel = el().fill(k.mat).radius(5.).border(1., k.line);
    let Some(cache) = &s.cache else { return panel };
    if large {
        let path = if item.edited || item.meta["kind"] == "video" { item.path.clone() } else { field(&item.meta, "original").into() };
        let img = cache.file_scaled(path, 1280., 2.);
        return panel.pixels_fit(img.pixels(), SurfaceFit::Fit);
    }
    let mut images = s.library.images.borrow_mut();
    if let Some(i) = images.iter().position(|(p, _)| *p == item.path) {
        let found = images.remove(i).unwrap();
        images.push_front(found);
    } else {
        images.push_front((item.path.clone(), cache.file_scaled(&item.path, 260., 2.)));
        images.truncate(64);
    }
    panel = panel.pixels_fit(images[0].1.pixels(), SurfaceFit::Fit);
    panel
}
fn tile(s: &Window, k: Look, i: usize, w: f32) -> El {
    let item = &s.library.items[i];
    let v = &item.meta;
    let id = item.id();
    let selected = s.library.picks.contains(id);
    let title = name(v);
    let drag_id = id.to_owned();
    let video = v["kind"] == "video";
    let ext = if video { "mp4" } else { "png" };
    let filename = format!("{id}.{ext}");
    let mut tile = col()
        .key(format!("capture-{id}"))
        .label(title.to_owned())
        .help(title.to_owned())
        .role("button")
        .a11y_selected(selected)
        .focusable(true)
        .press_on_return()
        .w(w)
        .padding(3.)
        .radius(7.)
        .border(2., if selected { k.focus } else { rune::Color::TRANSPARENT })
        .hover(k.ink.alpha(0.055))
        .on_press(move |s: &mut Window| s.open_capture(i))
        .on_key(move |s: &mut Window, event, tx| {
            if matches!(event.key, Key::Left | Key::Right | Key::Up | Key::Down) {
                if s.library.selected.as_ref().is_none_or(|meta| meta["id"] != s.library.items[i].meta["id"]) {
                    s.library.pick(i, false, false);
                }
                return actions::key(s, event, tx);
            }
            false
        })
        .on_press_with(Mods::CMD, move |s: &mut Window| s.library.pick(i, false, true))
        .on_press_with(Mods::SHIFT, move |s: &mut Window| s.library.pick(i, true, false))
        .on_secondary_press(move |s: &mut Window, p, tx| actions::menu(s, i, p, tx))
        .drag_out(move |_: &Window| {
            let capture = drag_id.clone();
            Some(DragItem::new().promise(&filename, move |destination| {
                let reply = ask(json!({"ask":"render","id":capture})).map_err(std::io::Error::other)?;
                std::fs::copy(field(&reply, "path"), destination).map(|_| ())
            }))
        })
        .child(image(s, k, item, false).size(w - 6., (w - 6.) * 0.59));
    if id == s.library.latest {
        tile = tile.transition(Transition::offset(0., -9.).combined(Transition::opacity()))
    }
    let mut caption = row().center_y().gap(5.).grow(1.).min_w(0.).child(k.label(title, k.ink, 13., 500.).truncate().min_w(0.));
    if item.edited {
        caption = caption.child(icon(&icons::PENLINE, 12.).color(k.soft).label("Edited"))
    }
    if s.library.shared.contains(id) || !field(v, "shared").is_empty() {
        caption = caption.child(icon(&icons::ARROWUPRIGHT, 13.).color(k.soft).label("Shared"))
    }
    let split_caption = k.scale > 1.5;
    if video && !split_caption {
        caption = caption.child(k.label(&item.duration, k.soft, 12., 500.))
    }
    let opacity = if s.library.picks.is_empty() { 0. } else { 1. };
    let select = ui::control(k, &format!("select-{id}"), &format!("Select {title}"), move |s, _| s.library.pick(i, false, true))
        .absolute(8., 8.)
        .size(26., 26.)
        .fill(k.page)
        .a11y_selected(selected)
        .child(if selected { icon(&icons::CHECK, 15.).color(k.focus) } else { icon(&icons::CIRCLE, 12.).color(k.soft) })
        .group_opacity(opacity, 1.);
    let details = glyph(k, &format!("details-{id}"), &format!("Details for {title}"), &icons::INFO, move |s, _| {
        s.library.pick(i, false, false);
        s.library.details = true
    })
    .absolute(w - 34., 8.)
    .size(26., 26.)
    .fill(k.page)
    .group_opacity(opacity, 1.);
    let time = k.label(&item.time, k.soft, 12., 400.);
    let mut line = row().w_full().px(3.).min_h(28.).center_y().gap(8.).child(caption);
    let mut card = col().w(w).hover_group().child(tile);
    if split_caption {
        let mut description = row().w_full().px(3.).gap(8.).center_y().child(time);
        if video {
            description = description.child(k.label(&item.duration, k.soft, 12., 500.));
        }
        card = card.child(line).child(description);
    } else {
        line = line.child(time);
        card = card.child(line);
    }
    card.child(select).child(details)
}
fn grid(s: &Window, k: Look, free: f32) -> El {
    let l = &s.library;
    let cols = ((free + 14.) / (218. * k.scale.min(1.4))).floor().max(1.) as usize;

    let w = ((free + 14.) / cols as f32 - 14.).floor();
    let h = (w - 6.) * 0.59 + if k.scale > 1.5 { k.field_height() + 17. * k.scale + 12. } else { 48. };
    let plan = l.layout(cols);
    let (key, heights) = (plan.clone(), plan.clone());
    let strips = col()
        .key("capture-rows")
        .growth(rune::GrowthSpec::default())
        .w_full()
        .px(24.)
        .pb(18.)
        .virtual_rows(
            plan.len(),
            h,
            move |s: &Window, i| std::borrow::Cow::Borrowed(s.library.items[s.library.visible[key[i].0]].id()),
            move |s: &Window, i| {
                let (start, end, first) = plan[i];
                let ids = &s.library.visible[start..end];
                let mut r = row().gap(14.).h(h);
                for &j in ids {
                    r = r.child(tile(s, k, j, w))
                }
                let mut strip = col();
                if first {
                    strip = strip.child(row().h(34.).center_y().child(k.label(&s.library.items[ids[0]].day, k.ink, 14., 600.).role("heading")))
                }
                strip.child(r)
            },
        )
        .virtual_rows_version((l.layout_version, cols))
        .virtual_row_heights(move |_: &Window, i| h + if heights[i].2 { 34. } else { 0. })
        .virtual_overscan(0.6, 0.15);
    scroll("captures").max_w(free + 48.).min_w(free + 48.).child(strips)
}
fn filters(l: &Library, k: Look, width: f32) -> El {
    let mut bar = row().center_y().gap(6.).min_w(0.);
    for (i, title) in ["App", "Kind", "Tag", "Date"].into_iter().enumerate() {
        let value = &l.filters[i];
        if (l.choices[i].len() < 2 && !(i == 2 && !l.choices[i].is_empty())) && value.is_empty() {
            continue;
        }
        let active = !value.is_empty();
        bar = bar.child(
            ui::control(k, &format!("filter-{}", title.to_lowercase()), title, move |s, _| {
                s.library.menu = if s.library.menu == Some(i) { None } else { Some(i) };
            })
            .px(8.)
            .gap(4.)
            .max_w((width / 7.).min(160.))
            .fill(if active { k.focus.alpha(0.1) } else { k.mat })
            .child(k.label(if active { value } else { title }, if active { k.focus } else { k.ink }, 13., 500.).min_w(0.).truncate())
            .child(icon(&icons::CHEVRONDOWN, 12.).color(k.soft)),
        );
    }
    bar
}
fn permission(k: Look) -> El {
    row().center().gap(14.).h(48.).w_full().child(k.label("Shatter needs Screen Recording access to capture.", k.ink, 14., 500.)).child(button(
        k,
        "screen-settings",
        "Open System Settings",
        true,
        |s, _| {
            if !s.focused {
                return s.fail("Bring Shatter forward to open System Settings.".into());
            }
            s.run(|| ask(json!({"ask":"window.permission","front":true})), |_, _| {})
        },
    ))
}
pub fn view(s: &Window, k: Look, width: f32) -> El {
    let l = &s.library;
    if l.large
        && let Some(it) = l.items.iter().find(|it| l.selected.as_ref().is_some_and(|v| it.meta["id"] == v["id"]))
    {
        return col()
            .w_full()
            .grow(1.)
            .px(24.)
            .pb(20.)
            .child(row().w_full().justify_between().center_y().child(k.label(name(&it.meta), k.ink, 14., 500.).min_w(0.).truncate()).child(glyph(
                k,
                "close-preview",
                "Close preview",
                &icons::X,
                |s, _| s.library.large = false,
            )))
            .child(image(s, k, it, true).w_full().min_h(0.).grow(1.));
    }
    if l.items.is_empty() && l.query.text.is_empty() && l.undo.is_empty() {
        let body = col().w_full().grow(1.).center().pb(52.);
        return if l.denied {
            body.child(permission(k))
        } else if !l.shortcut.is_empty() && s.pending == 0 {
            body.child(k.label(&settings::symbols(&l.shortcut), k.soft, 28., 500.).role("status").key("capture-shortcut"))
        } else {
            body
        };
    }
    let input = k
        .input(&l.query, 13.)
        .key("search")
        .label("Search captures")
        .min_w(0.)
        .grow(1.)
        .spellcheck(false)
        .placeholder("Search", k.soft)
        .on_edit(|s: &mut Window| &mut s.library.query)
        .on_input_change(|s: &mut Window, tx| {
            tx.scroll_to_y("captures", 0.);
            s.search()
        })
        .on_submit(|s: &mut Window, tx| {
            tx.blur();
            if let Some(&i) = s.library.visible.first() {
                s.open_capture(i)
            }
        });
    let mut search = row()
        .center_y()
        .gap(8.)
        .pl(10.)
        .pr(6.)
        .h(k.field_height())
        .w(if width < 870. { 158. } else { 224. })
        .fill(k.mat)
        .radius(6.)
        .child(icon(&icons::SEARCH, 15.).color(k.soft))
        .child(input);
    if !l.query.text.is_empty() {
        search = search.child(glyph(k, "clear-search", "Clear search", &icons::X, |s, _| {
            s.library.query = TextEdit::new("");
            s.search()
        }))
    }
    let heading = row().gap(10.).center_y().child(k.label("Captures", k.ink, 21., 600.).role("heading")).child(k.label(
        &l.visible.len().to_string(),
        k.soft,
        14.,
        400.,
    ));
    let mut page = col().grow(1.).min_h(0.).w_full();
    if k.scale > 1.35 && width < 1000. {
        page = page.child(row().w_full().px(24.).h(56.).center_y().justify_between().child(heading).child(search));
        let filter = filters(l, k, width);
        if l.choices.iter().any(|choices| choices.len() > 1) || !l.choices[2].is_empty() {
            page = page.child(row().px(24.).pb(8.).child(filter))
        }
    } else {
        page = page.child(
            row()
                .w_full()
                .px(24.)
                .h(50.)
                .center_y()
                .justify_between()
                .child(heading)
                .child(row().gap(12.).center_y().child(filters(l, k, width)).child(search)),
        );
    }
    if l.denied {
        page = page.child(permission(k))
    }
    if let Some(i) = l.menu {
        let mut choices = scroll("choices").max_h(150.).px(24.).gap(2.);
        for (j, option) in std::iter::once(String::new()).chain(l.choices[i].iter().cloned()).enumerate() {
            let text = if j == 0 { "All" } else { &option.clone() };
            choices = choices.child(button(k, &format!("choice-{j}"), text, l.filters[i] == option, move |s, tx| {
                s.library.filters[i] = option.clone();
                s.library.menu = None;
                s.library.filter();
                tx.scroll_to_y("captures", 0.);
            }));
        }
        page = page.child(choices)
    }
    if !l.picks.is_empty() || !l.undo.is_empty() {
        page = page.child(actions::bar(l, k))
    }
    let free = width - 48. - if l.details { 212. } else { 0. };
    let mut body = row().grow(1.).min_h(0.).w_full();
    if l.visible.is_empty() {
        if s.pending == 0 && (!l.query.text.is_empty() || !l.items.is_empty()) {
            body = body.center().child(k.label("No matches", k.soft, 16., 500.))
        }
    } else {
        body = body.child(grid(s, k, free))
    }
    if l.details
        && let Some(v) = &l.selected
    {
        body = body.child(details(k, v))
    }
    page.child(body)
}
pub use actions::key;
