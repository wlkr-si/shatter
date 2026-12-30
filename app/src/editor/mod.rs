mod canvas;
pub(super) use canvas::coast;
mod finish;
mod geometry;
mod inspector;
mod text;
mod tools;
use super::*;
use geometry::*;
use icons::*;
use line::{ask, field, rows};
use rune::Pixels;
use std::collections::{HashSet, VecDeque};
use std::sync::OnceLock;
use std::time::{Duration, Instant};
use tools::{Palette, Panel};
use ui::{control, glyph};

const TOOLS: [(&str, &str, &Art); 27] = [
    ("select", "Select", &SELECT),
    ("hand", "Pan", &HAND),
    ("arrow", "Arrow", &ARROW),
    ("line", "Line", &LINE),
    ("rect", "Rectangle", &RECT),
    ("ellipse", "Ellipse", &ELLIPSE),
    ("triangle", "Triangle", &TRIANGLE),
    ("polygon", "Polygon", &POLYGON),
    ("star", "Star", &STAR),
    ("freeform", "Freeform", &FREEFORM),
    ("pen", "Pen", &PEN),
    ("marker", "Highlighter", &MARKER),
    ("text", "Text", &TEXT),
    ("callout", "Callout", &CALLOUT),
    ("step", "Step", &STEP),
    ("cursor", "Cursor", &CURSOR),
    ("redact", "Redact", &REDACT),
    ("pixelate", "Pixelate", &PIXELATE),
    ("blur", "Blur", &BLUR),
    ("spotlight", "Spotlight", &SPOTLIGHT),
    ("magnify", "Magnify", &MAGNIFY),
    ("erase", "Erase", &ERASE),
    ("image", "Picture", &IMAGE),
    ("crop", "Crop", &CROP),
    ("emoji", "Emoji", &EMOJI),
    ("cut", "Cut", &CUT),
    ("words", "Select words", &WORDS),
];

struct Field {
    key: &'static str,
    edit: TextEdit,
    draft: Option<Value>,
    revision: Option<u64>,
    directory: Option<u64>,
    preview: text::Preview,
}

pub(super) fn caption(mut raw: &str) -> String {
    let mut text = String::new();
    while !raw.is_empty() {
        let (part, rest) = raw.split_at(raw.floor_char_boundary(raw.len().min(256)));
        text.push_str(&library::display_text(part));
        raw = rest;
    }
    text
}

fn no_captures() -> bool {
    std::fs::read_dir(line::home().join("captures")).is_ok_and(|mut entries| entries.next().is_none())
}

struct PendingEdit {
    command: String,
    targets: Vec<String>,
    mark: Value,
    preview: bool,
    writing: bool,
    saved: Arc<OnceLock<SavedEdit>>,
}

struct SavedEdit {
    revision: u64,
    directory: u64,
    image_version: String,
}

struct Word {
    text: String,
    area: Bounds,
    line: usize,
    prefix: String,
}

struct ReviewPosition {
    id: String,
    review: inspector::Review,
    color: String,
    zoom: Option<f32>,
    turns: u8,
    viewport: Point,
    backing_scale: f32,
}

#[derive(Default)]
pub struct Editor {
    empty: bool,
    id: String,
    name: String,
    doc: Value,
    label_sizes: Value,
    outside_crop: HashSet<String>,
    step_labels: Value,
    revision: Option<u64>,
    directory: Option<u64>,
    image_version: String,
    copied_until: Option<Instant>,
    image: Option<Picture>,
    poster: Option<rune::Image>,
    poster_size: Point,
    before_effects: Option<Picture>,
    editing: bool,
    selected: String,
    others: HashSet<String>,
    tool: &'static str,
    palette: Palette,
    turns: u8,
    font: Option<TextEdit>,
    number: Option<(&'static str, TextEdit)>,
    crop_shape: &'static str,
    cut_columns: bool,
    cut_edge: &'static str,
    color: String,
    width: f32,
    zoom: Option<f32>,
    pan: Point,
    coast: Option<canvas::Coast>,
    viewport: Point,
    canvas_origin: Point,
    backing_scale: f32,
    pointer: Option<(Point, Point)>,
    pending_mark: Option<Value>,
    edits: VecDeque<PendingEdit>,
    cursor: Option<ui::KeyCursor>,
    drag: Option<canvas::Gesture>,
    input: Option<Field>,
    stickers: Vec<Value>,
    export_formats: Vec<String>,
    export_format: String,
    words: Vec<Word>,
    reading: String,
    picked: Vec<usize>,
    finish: finish::Finish,
    removed: bool,
    history: [u64; 2],
    undo: bool,
    redo: bool,
    earlier_copy: String,
    weak_filters: Vec<String>,
    review: inspector::Review,
    resume_review: Option<ReviewPosition>,
    source_size: Point,
}
impl Editor {
    pub fn new() -> Self {
        Self {
            poster_size: [1., 1.],
            tool: "select",
            crop_shape: "rectangle",
            cut_edge: "straight",
            color: "#FF3B30".into(),
            width: 4.,
            backing_scale: 1.,
            finish: finish::Finish::new(),
            ..Self::default()
        }
    }
    pub fn loading(&self) -> bool {
        self.poster.is_some()
    }
    pub(super) fn leave_page(&mut self) {
        let previous = std::mem::replace(self, Self::new());
        self.resume_review = if previous.revision.is_none() {
            previous.resume_review
        } else if previous.tool == "redact" && !line::items(&previous.doc, "review").is_empty() {
            Some(ReviewPosition {
                id: previous.id,
                review: previous.review,
                color: previous.color,
                zoom: previous.zoom,
                turns: previous.turns,
                viewport: previous.viewport,
                backing_scale: previous.backing_scale,
            })
        } else {
            None
        };
    }
    fn editing_marks(&self) -> bool {
        self.before_effects.is_some() && (self.editing || self.current().is_some() || !matches!(self.tool, "select" | "hand" | "words"))
    }
    fn displayed(&self) -> Option<&Picture> {
        self.text_picture().or_else(|| if self.editing_marks() { self.before_effects.as_ref() } else { self.image.as_ref() })
    }
    fn size(&self) -> Point {
        self.displayed().map_or(self.poster_size, |picture| picture.size)
    }
    fn short_side(&self) -> f32 {
        self.source_size[0].min(self.source_size[1])
    }
    pub fn cancel_drag(&mut self) {
        self.coast = None;
        self.drag = None;
        if let Some(cursor) = &mut self.cursor {
            cursor.start = None;
        }
    }
    fn marks(&self) -> &[Value] {
        self.doc["marks"].as_array().map_or(&[], Vec::as_slice)
    }
    fn current(&self) -> Option<&Value> {
        self.marks().iter().find(|v| field(v, "id") == self.selected)
    }
    pub(super) fn step_label(&self, m: &Value) -> String {
        self.step_labels[field(m, "id")].as_str().map(str::to_owned).unwrap_or_else(|| m["n"].as_u64().unwrap_or(1).to_string())
    }
    fn repeating(&self) -> bool {
        matches!(self.tool, "arrow" | "step")
    }
    fn can_copy(&self) -> bool {
        self.image.is_some()
            && self.drag.is_none()
            && self.input.as_ref().is_none_or(|f| f.key == "out" || f.key == "text" && !f.edit.text.trim().is_empty())
            && (self.tool != "words" || !self.picked.is_empty())
    }
    fn copy_title(&self) -> &'static str {
        if self.tool == "words" { "Copy words" } else { "Copy picture" }
    }
    fn poll_copy(&mut self, tx: &mut Tx) -> bool {
        let Some(until) = self.copied_until else { return false };
        if let Some(delay) = until.checked_duration_since(Instant::now()) {
            tx.wake_after(delay);
            return false;
        }
        self.copied_until = None;
        tx.instant();
        true
    }
    fn update_history(&mut self) {
        let [mut undo, mut redo] = self.history;
        for edit in &self.edits {
            match edit.command.as_str() {
                "edit.undo" => {
                    undo = undo.saturating_sub(1);
                    redo += 1;
                }
                "edit.redo" => {
                    redo = redo.saturating_sub(1);
                    undo += 1;
                }
                _ => {
                    undo += 1;
                    redo = 0;
                }
            }
        }
        self.undo = undo > 0;
        self.redo = redo > 0;
    }
    fn select(&mut self, id: &str) {
        self.cancel_drag();
        self.copied_until = None;
        self.tool = "select";
        self.number = None;
        self.font = None;
        self.palette.dismiss();
        self.input = None;
        self.selected = id.into();
        self.others.clear();
        self.picked.clear()
    }
    fn editable(m: &Value) -> bool {
        m["hidden"] != true && m["locked"] != true
    }
    fn on_canvas(&self, m: &Value) -> bool {
        Self::editable(m) && m["opacity"].as_f64() != Some(0.) && !self.outside_crop.contains(field(m, "id"))
    }
    fn includes(&self, id: &str) -> bool {
        self.selected == id || self.others.contains(id)
    }
    fn multiple(&self) -> bool {
        !self.others.is_empty()
    }
    fn members(&self) -> impl DoubleEndedIterator<Item = &Value> {
        self.marks().iter().filter(|m| self.includes(field(m, "id")))
    }
    fn select_marks(&mut self, mut ids: Vec<String>) {
        let primary = ids.pop().unwrap_or_default();
        self.select(&primary);
        self.others.extend(ids);
        self.others.remove(&primary);
    }
    fn pick_layer(&mut self, id: &str, range: bool, toggle: bool) {
        if !(range || toggle) || self.current().is_none_or(|m| !Self::editable(m)) {
            self.select(id);
            return;
        }
        if !self.marks().iter().any(|m| field(m, "id") == id && Self::editable(m)) {
            return;
        }
        let mut ids = Vec::new();
        if range {
            let index = |key: &str| self.marks().iter().position(|m| field(m, "id") == key).unwrap_or_default();
            let (a, b) = (index(&self.selected), index(id));
            for (i, m) in self.marks().iter().enumerate() {
                let key = field(m, "id");
                if key != id && Self::editable(m) && ((a.min(b)..=a.max(b)).contains(&i) || toggle && self.includes(key)) {
                    ids.push(key.to_owned());
                }
            }
            ids.push(id.into());
        } else {
            ids.extend(self.members().map(|m| field(m, "id")).filter(|&key| key != id).map(str::to_owned));
            if !self.includes(id) {
                ids.push(id.into());
            }
        }
        self.select_marks(ids);
    }
    fn for_selection(&self, mut request: Value) -> Value {
        if self.multiple() {
            request["mark_ids"] = self.members().map(|m| m["id"].clone()).collect();
        } else {
            request["mark_id"] = json!(self.selected);
        }
        request
    }
    fn can_order(&self, up: bool) -> bool {
        self.marks().windows(2).any(|pair| self.includes(field(&pair[0], "id")) == up && self.includes(field(&pair[1], "id")) != up)
    }
    fn reconcile_selection(&mut self) {
        if !self.multiple() {
            return;
        }
        let mut ids: Vec<String> = self.members().filter(|m| Self::editable(m)).map(|m| field(m, "id").to_owned()).collect();
        if ids.len() == self.others.len() + 1 {
            return;
        }
        if !ids.iter().any(|id| id == &self.selected) {
            self.selected = ids.pop().unwrap_or_default();
        }
        self.others = ids.into_iter().filter(|id| id != &self.selected).collect();
    }
    fn edit_field(&mut self, key: &'static str, draft: Option<Value>, text: &str, tx: &mut Tx) {
        self.number = None;
        self.font = None;
        self.palette.hidden = false;
        tx.scroll_to_instant("inspector", 0., 0.);
        self.input = Some(Field {
            key,
            draft,
            edit: TextEdit::new(text.to_owned()),
            revision: self.revision,
            directory: self.directory,
            preview: text::Preview::default(),
        });
        tx.focus_when_shown(format!("edit-{key}"), true)
    }
    fn fit_zoom(&self, [w, h]: Point) -> f32 {
        let [iw, ih] = self.oriented();
        ((w - 32.) / iw).min((h - 32.) / ih).max(0.00001) * self.backing_scale
    }
    fn view_zoom(&self) -> f32 {
        self.zoom.unwrap_or_else(|| self.fit_zoom(self.viewport))
    }
    fn zoom_range(&self) -> [f32; 2] {
        let fit = self.fit_zoom(self.viewport);
        [(fit / 10.).min(0.1), (fit * 8.).max(8.)]
    }
    fn set_zoom(&mut self, zoom: Option<f32>) {
        self.coast = None;
        if let Some(next) = zoom {
            let [min, max] = self.zoom_range();
            let next = next.clamp(min, max);
            let factor = next / self.view_zoom();
            self.zoom = Some(next);
            let [w, h] = self.viewport;
            self.pan = Frame::new(self, w, h).clamp_pan(self.pan.map(|p| p * factor));
        } else {
            self.zoom = None;
            self.pan = [0., 0.];
        }
    }
    fn zoom(&mut self, factor: f32) {
        self.set_zoom((factor > 0.).then(|| self.view_zoom() * factor));
    }
    fn zoom_at_pointer(&mut self, factor: f32, tx: &mut Tx) {
        if let Some((size, at)) = self.pointer {
            canvas::magnify(self, size, at, factor, tx);
        } else {
            self.zoom(factor)
        }
    }
    fn style(&self) -> Option<&Value> {
        self.pending_mark.as_ref().filter(|m| !self.selected.is_empty() && m["id"] == self.selected).or_else(|| self.current())
    }
    fn selection(&self) -> String {
        let mut out = String::new();
        let mut previous = None;
        for word in self.picked.iter().filter_map(|i| self.words.get(*i)) {
            if let Some(row) = previous {
                out.push_str(if word.line == row {
                    " "
                } else if word.line == row + 1 && !word.prefix.is_empty() {
                    &word.prefix
                } else {
                    "\n"
                });
            }
            out.push_str(&word.text);
            previous = Some(word.line);
        }
        out
    }
    pub(super) fn read_words(&mut self, page: &Value) {
        if field(page, "id") != self.id || self.id.is_empty() {
            return;
        }
        self.reading = field(page, "reading").to_owned();
        self.picked.clear();
        self.words.clear();
        for (line, row) in line::items(page, "lines").iter().enumerate() {
            let prefix = field(row, "prefix");
            self.words.extend(line::items(row, "words").iter().map(|word| Word {
                text: field(word, "text").to_owned(),
                area: bounds(word),
                line,
                prefix: prefix.to_owned(),
            }));
        }
    }
}

struct Picture {
    size: Point,
    tiles: Vec<(Point, Pixels)>,
}
impl Picture {
    fn new(w: u32, h: u32, rgba: Vec<u8>) -> Self {
        const TILE: usize = 2048;
        let size = [w as f32, h as f32];
        if w <= TILE as u32 && h <= TILE as u32 {
            return Self { size, tiles: vec![([0., 0.], Pixels::from_rgba(w, h, rgba))] };
        }
        let (w, h) = (w as usize, h as usize);
        let mut tiles = Vec::new();
        for y in (0..h).step_by(TILE) {
            for x in (0..w).step_by(TILE) {
                let tw = (w - x).min(TILE);
                let th = (h - y).min(TILE);
                let mut bytes = Vec::with_capacity(tw * th * 4);
                for row in y..y + th {
                    let start = (row * w + x) * 4;
                    bytes.extend_from_slice(&rgba[start..start + tw * 4]);
                }
                tiles.push(([x as f32, y as f32], Pixels::from_rgba(tw as u32, th as u32, bytes)));
            }
        }
        Self { size, tiles }
    }
}

fn edit_picture(reply: &Value) -> Reply<(Picture, Option<Picture>)> {
    let finished = read_picture(reply)?;
    let doc = &reply["edit"];
    let cuts = line::items(doc, "marks").iter().any(|m| kind(m) == "cut" && m["hidden"] != true);
    let perspective = doc["crop"]["points"].is_array() && doc["crop"]["shape"].is_null();
    let smart_pad = doc["backdrop"]["kind"] == "smart";
    if !cuts
        && !perspective
        && !smart_pad
        && !line::items(doc, "effects").iter().any(|v| {
            v["enabled"] != false
                && matches!(
                    kind(v),
                    "auto-crop"
                        | "canvas"
                        | "crop"
                        | "flip"
                        | "force-proportions"
                        | "resize"
                        | "rotate"
                        | "scale"
                        | "skew"
                        | "border"
                        | "reflection"
                        | "shadow"
                        | "glow"
                        | "outline"
                        | "torn-edge"
                        | "wave-edge"
                )
        })
    {
        return Ok((finished, None));
    }
    let doc = annotation_view(doc.clone());
    let plain = preview_picture(field(reply, "id"), reply["revision"].as_u64(), doc)?;
    Ok((finished, Some(plain)))
}
fn annotation_view(mut doc: Value) -> Value {
    let perspective = doc["crop"]["points"].is_array() && doc["crop"]["shape"].is_null();
    let smart_pad = doc["backdrop"]["kind"] == "smart";
    if let Some(marks) = doc["marks"].as_array_mut() {
        marks.retain(|m| kind(m) != "cut");
    }
    if let Some(fields) = doc.as_object_mut() {
        if perspective {
            fields.remove("crop");
        }
        if smart_pad {
            fields.remove("backdrop");
        }
    }
    doc["effects"] = json!([]);
    doc
}
fn preview_picture(id: &str, revision: Option<u64>, doc: Value) -> Reply<Picture> {
    let path = line::temporary("png");
    let rendered = ask(json!({"ask":"render","id":id,"if_revision":revision,"edit":doc,"original":true,"out":path})).and_then(|v| read_picture(&v));
    let _ = std::fs::remove_file(path);
    rendered
}
fn updated_tile(reply: &Value) -> Option<Value> {
    if reply["edited"] != true && reply["changed"] != true {
        return None;
    }
    let meta = ask(json!({"ask":"history.show","id":reply["id"]})).ok()?;
    if meta["edited"] != true {
        return None;
    }
    Some(meta)
}
fn read_picture(reply: &Value) -> Reply<Picture> {
    let shown = field(reply, "path");
    let path = if shown.ends_with(".png") && std::path::Path::new(shown).is_file() {
        shown.to_owned()
    } else {
        field(&ask(json!({"ask":"render","id":reply["id"],"if_revision":reply["revision"]}))?, "path").to_owned()
    };
    let bytes = std::fs::read(path).map_err(|_| "Could not open the picture.")?;
    let (w, h, pixels) = rune::image::png_rgba_bytes_srgb(&bytes).ok_or("Could not decode the picture.")?;
    Ok(Picture::new(w, h, pixels))
}

fn capture_directory(id: &str) -> Option<u64> {
    library::stamp(&line::home().join("captures").join(id)).map(|(inode, _)| inode)
}

#[derive(Clone)]
pub struct Watch {
    id: String,
    revision: Option<u64>,
    directory: Option<u64>,
    source: Option<String>,
    generation: u64,
}
pub(super) fn watch(handle: AppHandle<Window>) -> mpsc::Sender<Option<Watch>> {
    let (send, receive) = mpsc::channel::<Option<Watch>>();
    std::thread::spawn(move || {
        let mut active = None;
        let mut checked = None;
        let folder = line::home().join("captures");
        loop {
            let update = if active.is_some() {
                receive.recv_timeout(Duration::from_millis(850))
            } else {
                receive.recv().map_err(|_| mpsc::RecvTimeoutError::Disconnected)
            };
            match update {
                Ok(next) => {
                    active = next;
                    checked = None;
                }
                Err(mpsc::RecvTimeoutError::Disconnected) => return,
                Err(mpsc::RecvTimeoutError::Timeout) => {
                    let Some(Watch { id, revision, directory, source, generation }) = active.clone() else { continue };
                    let observed = capture_directory(&id);
                    let replaced = directory.is_some() && observed != directory;
                    let entry = folder.join(&id);
                    let missing = !entry.is_dir() || source.as_ref().is_some_and(|path| !std::path::Path::new(path).is_file());
                    if source.is_some() && entry.is_dir() {
                        let stamp = ["edit-history.json", "meta.json"].map(|name| library::stamp(&entry.join(name)));
                        if !missing && !replaced && checked == Some(stamp) {
                            continue;
                        }
                        if let Ok(reply) = ask(json!({"ask":"video.edit","action":"show","id":id})) {
                            checked = Some(stamp);
                            let revision = reply["revision"].clone();
                            handle.update(move |s, _| {
                                if s.editor_generation() == generation
                                    && s.editor.id == id
                                    && s.movie.as_ref().is_some_and(|v| missing || replaced || v.revision() != &revision)
                                {
                                    s.reload_movie();
                                }
                            });
                            continue;
                        }
                    }
                    if missing {
                        handle.update(move |s, _| {
                            if s.editor_generation() == generation && s.editor.id == id {
                                s.check_open_capture(source.as_deref());
                            }
                        });
                        continue;
                    }
                    let Some(revision) = revision else { continue };
                    let stamp = ["edit-history.json", "meta.json"].map(|name| library::stamp(&entry.join(name)));
                    if !replaced && checked == Some(stamp) {
                        continue;
                    }
                    let expected = if replaced { None } else { Some(revision) };
                    let Ok(reply) = ask(json!({"ask":"edit.show","id":id,"if_revision":expected})) else { continue };
                    if reply["unchanged"] == true {
                        if reply["saved_pending"] != true {
                            checked = Some(stamp);
                        }
                        let warning = field(&reply, "earlier_copy").to_owned();
                        handle.update(move |s, _| {
                            if s.editor_generation() == generation && s.editor.id == id && s.editor.revision == Some(revision) {
                                s.editor.earlier_copy = warning;
                            }
                        });
                        continue;
                    }
                    let Ok(picture) = edit_picture(&reply) else { continue };
                    let Ok(current) = ask(json!({"ask":"edit.show","id":id,"if_revision":reply["revision"]})) else { continue };
                    if current["unchanged"] != true || capture_directory(&id) != observed {
                        continue;
                    }
                    let tile = if replaced { ask(json!({"ask":"history.show","id":id})).ok() } else { updated_tile(&reply) };
                    handle.update(move |s, _| {
                        if s.editor_generation() != generation {
                            return;
                        }
                        let editor = &mut s.editor;
                        if editor.id == id && editor.revision == Some(revision) && s.pending == 0 && editor.drag.is_none() {
                            let input = editor.input.take();
                            editor.load(&reply, picture, tile.as_ref(), observed);
                            if let (Some(cache), Some(meta)) = (&s.cache, tile)
                                && meta["edited"] == true
                            {
                                s.library.refresh_render(cache, meta);
                            }
                            if editor.selected.is_empty() || editor.current().is_some() || input.as_ref().is_some_and(|f| f.key == "text") {
                                editor.input = input;
                            } else {
                                editor.selected.clear();
                            }
                            s.watch_editor();
                        }
                    });
                }
            }
        }
    });
    send
}

impl Editor {
    pub(super) fn picture_current(&self) -> bool {
        self.directory.is_none() || self.directory == capture_directory(&self.id)
    }

    fn load(&mut self, reply: &Value, (picture, plain): (Picture, Option<Picture>), tile: Option<&Value>, directory: Option<u64>) {
        if self.name.is_empty() {
            self.name = tile.map_or_else(|| "Picture".into(), |meta| caption(library::name(meta)));
        }
        self.number = None;
        self.font = None;
        if let Some(position) = self.resume_review.take()
            && position.id == self.id
            && !line::items(reply, "review").is_empty()
        {
            self.tool = "redact";
            self.color = position.color;
            self.zoom = position.zoom;
            self.turns = position.turns;
            if self.viewport == [0.; 2] {
                self.viewport = position.viewport;
                self.backing_scale = position.backing_scale;
            }
            self.palette.fit = false;
            self.review = position.review;
        }
        self.review = self.review.at_reply(reply);
        self.doc = reply["edit"].clone();
        self.outside_crop = line::items(reply, "outside_crop").iter().filter_map(|id| id.as_str().map(str::to_owned)).collect();
        self.reconcile_selection();
        self.label_sizes = reply["label_sizes"].clone();
        self.step_labels = reply["step_labels"].clone();
        self.revision = reply["revision"].as_u64();
        self.directory = directory;
        self.image_version = field(reply, "image_version").into();
        self.copied_until = None;
        self.before_effects = plain;
        self.image = Some(picture);
        self.poster = None;
        self.removed = false;
        self.history = ["undo", "redo"].map(|key| reply[key].as_u64().unwrap_or_default());
        self.update_history();
        self.earlier_copy = field(reply, "earlier_copy").into();
        self.weak_filters = line::items(reply, "weak_filters").iter().filter_map(|v| v.as_str().map(str::to_owned)).collect();
        self.words.clear();
        self.picked.clear();
        self.input = None;
    }
}

impl Window {
    pub(crate) fn watch_editor(&self) {
        if let Some(watch) = &self.editor_watch {
            let _ = watch.send(Some(Watch {
                id: self.editor.id.clone(),
                generation: self.editor_generation(),
                revision: self.editor.revision,
                directory: if self.movie.is_some() { capture_directory(&self.editor.id) } else { self.editor.directory },
                source: self.movie.as_ref().map(|movie| movie.path().to_owned()),
            }));
        }
    }

    fn check_open_capture(&mut self, source: Option<&str>) -> bool {
        let removed = !line::home().join("captures").join(&self.editor.id).is_dir();
        let missing_video = source.is_some_and(|path| !std::path::Path::new(path).is_file());
        if removed || missing_video {
            self.show_page("Library");
            self.fail(if removed { "This capture was removed." } else { "The video file is missing." }.into());
        }
        removed || missing_video
    }

    pub(super) fn retry_editor_after_restart(&mut self) {
        if self.editor.image.is_none() && self.movie.is_none() {
            self.editor_generation.fetch_add(1, Ordering::Relaxed);
            self.open_editor();
        }
    }

    pub fn open_editor(&mut self) {
        let generation = self.editor_generation();
        let active = self.editor_generation.clone();
        let id = self
            .initial_editor
            .take()
            .or_else(line::editor_target)
            .unwrap_or_else(|| self.library.picture().map_or("latest", |v| field(v, "id")).to_owned());
        if let Some(meta) = self.library.picture().filter(|v| field(v, "id") == id) {
            self.editor.name = caption(library::name(meta));
            self.editor.poster_size = [n(meta, "w").max(1.), n(meta, "h").max(1.)];
            self.editor.poster = self.cache.as_ref().and_then(|cache| self.library.poster(cache));
            self.editor.id = id.clone();
            self.watch_editor();
        }
        self.library.end_preview();
        self.run(
            move || {
                if active.load(Ordering::Relaxed) != generation {
                    return Ok(None);
                }
                Ok(Some((|| -> Reply<_> {
                    Ok((
                        ask(json!({"ask":"history.show","id":id}))?,
                        ask(json!({"ask":"effects.list"}))?,
                        ask(json!({"ask":"effects.preset.list"}))?,
                        ask(json!({"ask":"settings.list"}))?,
                    ))
                })()))
            },
            move |s, result| {
                if s.editor_generation() != generation {
                    return;
                }
                let (meta, catalog, presets, settings) = match result {
                    Some(Ok(data)) => data,
                    Some(Err(_)) if s.editor.id.is_empty() && no_captures() => {
                        s.editor.empty = true;
                        return;
                    }
                    Some(Err(reason)) => {
                        if s.editor.id.is_empty() || !s.check_open_capture(None) {
                            s.fail(reason);
                        }
                        return;
                    }
                    None => return,
                };
                s.editor.id = field(&meta, "id").into();
                if meta["kind"] == "video" {
                    return s.load_movie(meta);
                }
                s.editor.palette.load(&settings);
                s.editor.palette.fit = s.editor.palette.on("editor_auto_fit");
                s.editor.finish.catalog = rows(&catalog, "items");
                s.editor.finish.presets = rows(&presets, "items");
                s.editor.name = caption(library::name(&meta));
                s.editor.source_size = [n(&meta, "w"), n(&meta, "h")];
                s.editor.width = (s.editor.short_side() / 200.).round().max(2.);
                s.library.selected = Some(meta);
                s.edit(json!({"ask":"edit.show"}))
            },
        );
    }

    fn edit(&mut self, action: Value) {
        if self.finish_text() {
            self.save_edit(action, None);
        }
    }

    fn save_edit(&mut self, mut action: Value, text: Option<text::Submission>) {
        if self.editor.id.is_empty() || (self.editor.revision.is_none() && action["ask"] != "edit.show") {
            return;
        }
        let id = self.editor.id.clone();
        let generation = self.editor_generation();
        let active = self.editor_generation.clone();
        let opening = self.editor.revision.is_none();
        let mut directory = self.editor.directory;
        action["id"] = json!(id);
        if action["ask"] != "edit.show" {
            action["if_revision"] = json!(self.editor.revision);
        }
        if matches!(field(&action, "ask"), "edit.apply" | "effect.add") {
            self.editor.editing = false
        }
        let command = field(&action, "ask");
        let writing = text.is_some();
        let targets = action["mark_id"]
            .as_str()
            .into_iter()
            .chain(line::items(&action, "mark_ids").iter().filter_map(Value::as_str))
            .map(str::to_owned)
            .collect::<Vec<_>>();
        let copies = if command == "edit.duplicate" { targets.len() } else { 1 };
        let add = matches!(command, "edit.add" | "edit.duplicate");
        let series = (command == "edit.add" && self.editor.repeating() && kind(&action["mark"]) == self.editor.tool).then_some(self.editor.tool);
        let drawing = series.is_some() || command == "edit.add" && matches!(kind(&action["mark"]), "pen" | "marker");
        let redacting = command == "edit.add" && kind(&action["mark"]) == "redact";
        let history = matches!(command, "edit.undo" | "edit.redo");
        let preview = !drawing && matches!(command, "edit.add" | "edit.set" | "edit.move");
        let ordered = match command {
            "edit.add" => kind(&action["mark"]) != "cut" && action["mark"]["on"].is_null() && action["mark"]["path"].is_null(),
            "edit.move" | "edit.duplicate" | "edit.remove" | "edit.order" | "edit.align" | "edit.set" => {
                !targets.is_empty() && action["mark"]["path"].is_null()
            }
            _ => history,
        };
        let previous = self.editor.edits.back().filter(|_| ordered).map(|item| item.saved.clone());
        let submitted = ordered.then(|| {
            let saved = Arc::new(OnceLock::new());
            let mark = if drawing { action["mark"].clone() } else { Value::Null };
            self.editor.edits.push_back(PendingEdit { command: command.into(), targets, mark, preview, writing, saved: saved.clone() });
            self.editor.update_history();
            saved
        });
        let completed = submitted.clone();
        let crop = action["ask"] == "edit.crop";
        let remaining = self.editor.review.after(&action, &self.editor.color);
        let removing = matches!(field(&action, "ask"), "edit.remove" | "edit.clear")
            || (crop && action["crop"].is_null())
            || (action["ask"] == "edit.apply"
                && (line::items(&action["edit"], "effects").len() < line::items(&self.editor.doc, "effects").len()
                    || (self.editor.doc["backdrop"].is_object() && !action["edit"]["backdrop"].is_object())));
        self.run(
            move || {
                Ok((|| -> Reply<_> {
                    let id = field(&action, "id").to_owned();
                    if opening && active.load(Ordering::Relaxed) != generation {
                        return Ok(None);
                    }
                    if let Some(previous) = previous {
                        let saved = previous.get().ok_or("The previous edit could not be saved. Check the picture.")?;
                        directory = Some(saved.directory);
                        action["if_revision"] = json!(saved.revision);
                    }
                    if !opening && directory.is_some() && capture_directory(&id) != directory {
                        return Err("This capture changed. Open it again before editing.".into());
                    }
                    let mut reply =
                        if action["mark"]["path"].is_string() || line::items(&action["edit"], "effects").iter().any(|x| x["path"].is_string()) {
                            if let Some(path) = action["mark"]["path"].as_str()
                                && !std::path::Path::new(path).is_absolute()
                            {
                                let path = std::path::absolute(path).map_err(|_| "Could not find the picture.")?;
                                action["mark"]["path"] = json!(path);
                            }
                            line::file_command(&["ask", &action.to_string()])?
                        } else {
                            ask(action)?
                        };
                    if opening && active.load(Ordering::Relaxed) != generation {
                        return Ok(None);
                    }
                    let mut observed = capture_directory(&id);
                    let mut picture = edit_picture(&reply)?;
                    let mut removed = removing && reply["changed"] != false;
                    let stable = capture_directory(&id) == observed;
                    let expected = stable.then_some(reply["revision"].clone());
                    let current = ask(json!({"ask":"edit.show","id":reply["id"],"if_revision":expected}))?;
                    let same = current["unchanged"] == true;
                    if !same {
                        removed = false;
                        reply = current;
                        observed = capture_directory(&id);
                        picture = edit_picture(&reply)?;
                        let latest = ask(json!({"ask":"edit.show","id":reply["id"],"if_revision":reply["revision"]}))?;
                        if latest["unchanged"] != true || capture_directory(&id) != observed {
                            return Err("This capture changed. Open it again.".into());
                        }
                    } else {
                        reply["earlier_copy"] = current["earlier_copy"].clone();
                        if !field(&current, "image_version").is_empty() {
                            reply["image_version"] = current["image_version"].clone();
                        }
                        if let (Some(saved), Some(revision), Some(inode)) = (completed, reply["revision"].as_u64(), observed) {
                            let _ = saved.set(SavedEdit { revision, directory: inode, image_version: field(&reply, "image_version").into() });
                        }
                    }
                    let tile = updated_tile(&reply);
                    Ok(Some((reply, picture, removed, same, tile, observed)))
                })())
            },
            move |s, result| {
                if s.editor_generation() != generation || s.editor.id != id {
                    return;
                }
                if let Some(ticket) = submitted {
                    let queue = &mut s.editor.edits;
                    let Some(at) = queue.iter().position(|item| Arc::ptr_eq(&item.saved, &ticket)) else { return };
                    if at + 1 < queue.len() && ticket.get().is_some_and(|saved| capture_directory(&id) != Some(saved.directory)) {
                        return;
                    }
                    queue.drain(..=at);
                    s.editor.update_history();
                }
                if preview && !s.editor.edits.iter().any(|edit| edit.preview) {
                    s.editor.pending_mark = None;
                }
                let (reply, picture, removed, same, tile, observed) = match result {
                    Ok(Some(data)) => data,
                    Err(reason) => {
                        if !s.check_open_capture(None) {
                            if let Some(text) = text {
                                text.restore(&mut s.editor);
                            }
                            s.fail(reason);
                        }
                        return;
                    }
                    _ => return,
                };
                if s.check_open_capture(None) {
                    return;
                }
                if capture_directory(&id) != observed || writing && !same {
                    if let Some(text) = text {
                        text.restore(&mut s.editor);
                    }
                    s.fail("This capture changed. Open it again.".into());
                    return;
                }
                let e = &mut s.editor;
                let input = if drawing || writing || e.writing() { e.input.take() } else { None };
                e.load(&reply, picture, tile.as_ref(), observed);
                if let Some(mut input) = input {
                    if same {
                        input.revision = e.revision;
                        input.directory = e.directory;
                    }
                    e.input = Some(input);
                }
                e.removed = removed;
                if let (Some(cache), Some(meta)) = (&s.cache, tile) {
                    s.library.refresh_render(cache, meta);
                }
                if let Some(counts) = reply["counts"].as_object() {
                    let covered: u64 = counts.values().filter_map(Value::as_u64).sum();
                    s.notice = if reply["incomplete"] == true {
                        format!("Covered {covered}. Reading incomplete. Check before sharing.")
                    } else if let Some(review) = reply["review"].as_array() {
                        let places = if review.len() == 1 { "place" } else { "places" };
                        format!("Covered {covered}. Check {} {places} before sharing.", review.len())
                    } else {
                        format!("Covered {covered}. Check the whole picture before sharing.")
                    };
                    e.start_review(&reply, None);
                } else if same && remaining.is_some() {
                    e.start_review(&reply, remaining);
                    s.notice = "Redacted. Check the whole picture before sharing.".into();
                } else if (redacting || history || opening) && !line::items(&reply, "review").is_empty() {
                    e.start_review(&reply, None);
                } else if writing {
                    if add && e.input.is_none() && e.drag.is_none() && e.edits.is_empty() && e.tool == "select" && e.selected.is_empty() {
                        e.selected = e.marks().last().map(|m| field(m, "id").to_owned()).unwrap_or_default();
                    }
                } else if drawing
                    || !e.edits.is_empty()
                    || e.drag.is_some()
                    || e.writing()
                    || (history && (e.repeating() || matches!(e.tool, "pen" | "marker")))
                {
                    if same && (series == Some(e.tool) || history && e.repeating()) && e.drag.is_none() && e.edits.is_empty() {
                        let last = e.marks().iter().rev().find(|m| kind(m) == e.tool && m["hidden"] != true);
                        e.selected = last.map(|m| field(m, "id").to_owned()).unwrap_or_default();
                    } else if e.current().is_none() {
                        e.selected.clear();
                    }
                } else if add {
                    let new = e.marks().iter().rev().take(copies).rev().map(|m| field(m, "id").to_owned()).collect();
                    e.select_marks(new);
                } else if crop || e.current().is_none() {
                    e.select("")
                }
                if crop {
                    e.zoom(0.)
                }
                s.watch_editor();
            },
        )
    }

    pub(super) fn flush_on_leave(&mut self) {
        if self.page != "Editor" || self.editor.revision.is_none() {
            return;
        }
        let id = self.editor.id.clone();
        let destination = self.editor_generation() + 1;
        self.request(json!({"ask":"edit.flush","id":id}), move |s, reply| {
            if s.editor_generation() == destination
                && let Err(why) = reply
            {
                s.fail(why);
            }
        });
    }

    pub(crate) fn flush_editor(&mut self, then: impl FnOnce(&mut Window) + Send + 'static) -> bool {
        if self.page != "Editor" || self.editor.revision.is_none() {
            return false;
        }
        if !self.finish_text() {
            return true;
        }
        if let Some(save) = self.editor.text_save() {
            self.after_text(save, move |s| {
                s.flush_editor(then);
            });
            return true;
        }
        let id = self.editor.id.clone();
        let generation = self.editor_generation();
        self.request(json!({"ask":"edit.flush","id":id}), move |s, reply| {
            if s.page == "Editor" && s.editor_generation() == generation {
                match reply {
                    Ok(reply) => {
                        s.editor.earlier_copy = field(&reply, "earlier_copy").into();
                        then(s)
                    }
                    Err(why) => {
                        then(s);
                        s.fail(why)
                    }
                }
            }
        });
        true
    }

    fn reveal_earlier_copy(&mut self) {
        if rune::is_headless() || !self.focused {
            self.fail("Bring Shatter forward to reveal the saved copy.".into());
            return;
        }
        let path = std::path::PathBuf::from(&self.editor.earlier_copy);
        self.run(
            move || {
                let target = if path.is_file() { &path } else { path.parent().ok_or("The saved folder is missing.")? };
                ask(json!({"ask":"reveal","path":target,"front":true}))
            },
            |_, _| {},
        );
    }

    fn patch_mark(&mut self, changes: Value) {
        let e = &mut self.editor;
        if !e.multiple()
            && (e.repeating()
                || changes["color"].is_string()
                || changes["width"].is_number()
                || changes["size"].is_number()
                || changes["zoom"].is_number())
            && let Some(m) = e.style()
        {
            e.pending_mark = Some(preview(m, changes.clone()));
        }
        let fit = !e.multiple()
            && e.current().is_some_and(|m| matches!(kind(m), "text" | "callout" | "emoji" | "step") && e.on_canvas(m))
            && ["size", "font", "bold", "italic", "vertical", "outline", "fill", "rotate"].iter().any(|&key| changes.get(key).is_some());
        self.edit(self.editor.for_selection(json!({"ask":"edit.set","mark":changes,"fit":fit})))
    }
    fn choose(&mut self, tool: &'static str, tx: &mut Tx) {
        if !self.finish_text() {
            return;
        }
        tx.blur();
        tx.instant();
        let e = &mut self.editor;
        e.select("");
        e.editing = tool == "select";
        tx.scroll_to_instant("inspector", 0., 0.);
        e.tool = tool;
        if tx.by_keys() && tool != "select" {
            tx.focus_when_shown("canvas", true);
        }
        e.color = match tool {
            "marker" => "#FFE600",
            "text" => "#FFFFFF",
            "step" | "callout" => "#D52C24",
            "redact" | "cursor" => "#000000",
            _ => "#FF3B30",
        }
        .into();
        e.width = (e.short_side() / 200.).round().max(2.) * if tool == "marker" { 4. } else { 1. };
        if matches!(tool, "pen" | "marker")
            && let Some(mark) = e.edits.iter().rev().map(|s| &s.mark).chain(e.marks().iter().rev()).find(|m| kind(m) == tool)
        {
            let color = field(mark, "color").to_owned();
            let width = n(mark, "width");
            if !color.is_empty() {
                e.color = color;
            }
            if width > 0. {
                e.width = width;
            }
        }
        if tool == "words" {
            let id = e.id.clone();
            let revision = e.revision;
            e.words.clear();
            e.picked.clear();
            e.reading.clear();
            self.run(
                move || {
                    let read = ask(json!({"ask":"text.view","id":id}))?;
                    Ok((id, revision, read))
                },
                |s, (id, revision, read)| {
                    let e = &mut s.editor;
                    if e.id != id || e.revision != revision || e.tool != "words" {
                        return;
                    }
                    e.read_words(&read);
                    if e.words.is_empty() {
                        s.notice = "No words found".into()
                    }
                },
            )
        }
    }
    fn copy_editor(&mut self) {
        if !self.finish_text() {
            return;
        }
        self.editor.copied_until = None;
        let e = &self.editor;
        if !e.can_copy() {
            return;
        }
        let generation = self.editor_generation();
        let text = e.tool == "words";
        let copied = move |s: &mut Window, _: Value| {
            if s.editor_generation() == generation && (s.editor.tool == "words") == text {
                s.editor.copied_until = Some(Instant::now() + Duration::from_millis(1400));
            }
        };
        if text {
            let words: Vec<_> = e.picked.iter().map(|i| i + 1).collect();
            let mut copy = json!({"ask":"text.copy","id":e.id,"reading":e.reading,"words":words});
            words::private_board(&mut copy);
            return self.run(move || ask(copy), copied);
        }
        let id = e.id.clone();
        let latest = e.edits.back().map(|edit| edit.saved.clone());
        let directory = e.directory;
        let version = e.image_version.clone();
        self.run(
            move || {
                let (directory, version) = if let Some(ticket) = &latest {
                    let saved = ticket.get().ok_or("The previous edit could not be saved. Check the picture.")?;
                    (Some(saved.directory), &saved.image_version)
                } else {
                    (directory, &version)
                };
                if directory.is_none() || capture_directory(&id) != directory || version.is_empty() {
                    return Err("This capture changed. Open it again before copying.".into());
                }
                ask(json!({"ask":"clipboard.write","paths":[id],"if_unchanged":[version]}))
            },
            copied,
        )
    }
    fn reload_stickers(&mut self) {
        let generation = self.editor_generation();
        self.run(
            || ask(json!({"ask":"stickers.list"})),
            move |s, result| {
                if s.editor_generation() == generation {
                    s.editor.stickers = rows(&result, "items");
                }
            },
        )
    }

    fn save_sticker(&mut self, tx: &mut Tx) {
        let Some(input) = self.editor.input.as_ref() else { return };
        let path = input.edit.text.trim().to_owned();
        let Some(name) = std::path::Path::new(&path).file_stem().and_then(|name| name.to_str()).map(str::to_owned) else { return };
        let generation = self.editor_generation();
        tx.blur();
        self.run(
            move || {
                line::file_command(&["stickers", "add", &name, &path])?;
                ask(json!({"ask":"stickers.list"}))
            },
            move |s, result| {
                if s.editor_generation() == generation {
                    s.editor.stickers = rows(&result, "items");
                    s.notice = "Sticker saved".into();
                }
            },
        )
    }

    fn submit(&mut self, tx: &mut Tx) {
        let Some(input) = &self.editor.input else { return };
        let value = input.edit.text.trim().to_owned();
        if value.is_empty() {
            self.fail("Enter a value.".into());
            return;
        }
        tx.blur();
        if input.key == "text" {
            self.finish_text();
        } else if input.key == "out" {
            let (Some(revision), Some(directory)) = (input.revision, input.directory) else {
                self.fail("Wait for the picture to load, then open Export again.".into());
                return;
            };
            let id = self.editor.id.clone();
            let format = self.editor.export_format.clone();
            let generation = self.editor_generation();
            let pending = self.editor.text_save();
            self.run(
                move || {
                    let (revision, directory) = if let Some(ticket) = pending {
                        let saved = ticket.get().ok_or("The text could not be saved. Check the picture.")?;
                        (saved.revision, saved.directory)
                    } else {
                        (revision, directory)
                    };
                    if capture_directory(&id) != Some(directory) {
                        return Err("This capture changed. Check it and open Export again.".into());
                    }
                    let revision = revision.to_string();
                    if format.is_empty() {
                        line::file_command(&["export", &id, "--if-revision", &revision, "--out", &value])
                    } else {
                        let path = std::path::Path::new(&value).with_extension(if format == "jpeg" { "jpg" } else { &format });
                        let path = path.to_str().ok_or("Choose a file path.")?;
                        line::file_command(&["export", &id, "--if-revision", &revision, "--out", path, "--format", &format])
                    }
                },
                move |s, answer| {
                    if generation != s.editor_generation() {
                        return;
                    }
                    s.editor.input = None;
                    s.notice = format!("Exported {}", field(&answer, "path"))
                },
            )
        } else if let Some(mut mark) = input.draft.clone() {
            mark[input.key] = json!(value);
            self.edit(json!({"ask":"edit.add","mark":mark}))
        } else {
            self.patch_mark(json!({(input.key):value}))
        }
    }

    fn export_field(&mut self, tx: &mut Tx) {
        if !self.finish_text() {
            return;
        }
        self.editor.export_format.clear();
        self.editor.edit_field("out", None, "", tx);
        self.run(
            || ask(json!({"ask":"image.formats"})),
            |s, reply| {
                s.editor.export_formats = line::strings(&reply, "formats").map(str::to_owned).collect();
            },
        );
    }
}

pub(super) fn tool_name(id: &str) -> Option<&'static str> {
    TOOLS.iter().find(|tool| tool.0 == id).map(|tool| tool.1)
}

pub(super) fn open_settings_panel(s: &mut Window, shortcuts: bool, tx: &mut Tx) {
    let panel = if shortcuts { Panel::Keys } else { Panel::Layout };
    s.show_menu(panel, tx);
    s.run(
        || ask(json!({"ask":"settings.list"})),
        move |s, reply| {
            if s.page == "Settings" && s.editor.palette.panel == Some(panel) {
                s.editor.palette.load(&reply);
            }
        },
    )
}

pub(super) fn settings_panel(s: &Window, k: Look, width: f32) -> Option<El> {
    tools::inspector(&s.editor, k, width)
}

pub(super) fn settings_key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    s.editor.palette.panel.is_some() && (event.key == Key::Escape || s.editor.palette.recording_key()) && tools::key(s, event, tx)
}

pub(super) fn shortcut(event: &KeyEvent, tx: &Tx) -> Option<String> {
    tools::chord(event, tx)
}

pub fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    if s.editor.loading() && event.key != Key::Escape {
        return false;
    }
    if tools::key(s, event, tx) {
        return true;
    }
    match &event.key {
        Key::Escape => {
            tx.blur();
            if s.editor.font.take().is_some() {
                tx.focus_when_shown("fonts", true);
                return true;
            }
            if let Some(input) = s.editor.input.take() {
                tx.focus_when_shown(if input.key == "out" { "export" } else { "editor-menu" }, true);
                return true;
            }
            if s.editor.drag.is_some() || s.editor.tool != "select" || !s.editor.selected.is_empty() {
                s.editor.select("");
                tx.focus_when_shown("editor-menu", true);
            } else if s.editor.palette.hidden {
                s.editor.palette.hidden = false;
                tx.focus_when_shown("editor-menu", true);
            } else {
                tx.unclipped_flights();
                s.library.restore_scroll(tx);
                s.go("Library")
            }
        }
        Key::Left | Key::Right if s.editor.current().is_none() && s.editor.drag.is_none() => {
            if s.library.adjacent(event.key == Key::Right, true) {
                s.go("Editor")
            }
        }
        Key::Left | Key::Right | Key::Up | Key::Down if s.editor.current().is_some_and(|m| m["locked"] != true) => {
            let step = if event.mods.shift { 10 } else { 1 };
            let (mut dx, mut dy) = match event.key {
                Key::Left => (-step, 0),
                Key::Right => (step, 0),
                Key::Up => (0, -step),
                _ => (0, step),
            };
            for _ in 0..s.editor.turns {
                (dx, dy) = (dy, -dx);
            }
            let mut action = s.editor.for_selection(json!({"ask":"edit.move","dx":dx,"dy":dy}));
            if !s.editor.multiple() && s.editor.current().is_some_and(anchored) {
                action["keep_tip"] = json!(true);
            }
            s.edit(action)
        }
        _ => return false,
    }
    true
}

pub fn cancel_number(s: &mut Window, tx: &mut Tx) -> bool {
    let Some((key, _)) = s.editor.number.take() else { return false };
    s.notice.clear();
    s.error = false;
    tx.focus_when_shown(format!("{key}-value"), true);
    true
}

fn copy_button(e: &Editor, k: Look, width: f32) -> El {
    let copied = e.copied_until.is_some();
    let words = e.tool == "words";
    let label = match (copied, words) {
        (true, true) => "Copied words",
        (true, false) => "Copied picture",
        _ => e.copy_title(),
    };
    let mut copy = control(k, "copy", label, |s, _| s.copy_editor())
        .help(e.palette.help("copy", e.copy_title()))
        .live_region(rune::LiveRegion::Polite)
        .disabled(!e.can_copy())
        .opacity(if e.can_copy() { 1. } else { 0.32 });
    if !words && width < 760. && (e.before_effects.is_some() || k.scale > 1.1) {
        let (icon, color) = if copied { (&CHECK, k.focus) } else { (&COPY, k.ink) };
        copy = copy.size(30., 30.).child(rune::icon(icon, 16.).color(color).a11y_hidden());
    } else {
        let text = k.label(if words { "Copy words" } else { "Copy" }, k.ink, 13., 500.).opacity(if copied { 0. } else { 1. }).a11y_hidden();
        copy = copy.px(12.).fill(k.ink.alpha(0.055)).child(text);
        if copied {
            copy = copy.child(row().absolute(0., 0.).w_full().h_full().center().inert().a11y_hidden().child(rune::icon(&CHECK, 16.).color(k.focus)));
        }
    }
    copy
}

pub fn view(s: &Window, k: Look, width: f32, height: f32) -> El {
    let e = &s.editor;
    if e.image.is_none() && (e.poster.is_none() || s.error) {
        let mut empty = col().grow(1.).w_full().center().gap(14.).child(light::page(k));
        if e.empty {
            empty = empty.child(k.label("No captures", k.soft, 16., 500.).role("status"))
        }
        return empty.child(button(k, "back", "Library", false, |s, _| s.go("Library")));
    }
    let pane: f32 = if k.scale > 1.5 {
        322.
    } else if width >= 950. || k.scale > 1.1 {
        256.
    } else {
        228.
    };
    let pane = if e.palette.hidden {
        0.
    } else if matches!(e.palette.panel, Some(Panel::Layout | Panel::Keys)) {
        pane.max(288_f32)
    } else {
        pane
    };
    let warning_height = if e.earlier_copy.is_empty() { 0. } else { 36. * k.scale };
    let stacked = k.scale > 1.35 && width < 1050.;
    let toolbar_height = if e.palette.hidden {
        0.
    } else if stacked {
        k.field_height() * 2.
    } else {
        46.
    };
    let h = (height - 52. - toolbar_height - 16. - warning_height).max(100.);
    let [min_zoom, max_zoom] = e.zoom_range();
    let zoom = e.view_zoom();
    let percent = zoom * 100.;
    let display = if percent < 10. { (percent * 100.).round() / 100. }
        else if percent < 100.5 { (percent * 10.).round() / 10. }
        else { percent.round() };
    let mut actions = row()
        .center_y()
        .gap(4.)
        .child(
            glyph(k, "undo", "Undo", &UNDO2, |s, _| s.edit(json!({"ask":"edit.undo"})))
                .help(e.palette.help("undo", "Undo"))
                .disabled(!e.undo)
                .opacity(if e.undo { 1. } else { 0.32 }),
        )
        .child(
            glyph(k, "redo", "Redo", &REDO2, |s, _| s.edit(json!({"ask":"edit.redo"})))
                .help(e.palette.help("redo", "Redo"))
                .disabled(!e.redo)
                .opacity(if e.redo { 1. } else { 0.32 }),
        )
        .child(
            glyph(k, "zoom-out", "Zoom out", &MINUS, |s, _| s.editor.zoom(0.8))
                .help(e.palette.help("zoom-out", "Zoom out"))
                .disabled(zoom <= min_zoom)
                .opacity(if zoom <= min_zoom { 0.32 } else { 1. })
                .ml(12.),
        )
        .child(inspector::number(e, k, "view", "Zoom", display, 100. * min_zoom, 100. * max_zoom))
        .child(
            glyph(k, "zoom-in", "Zoom in", &PLUS, |s, _| s.editor.zoom(1.25))
                .help(e.palette.help("zoom-in", "Zoom in"))
                .disabled(zoom >= max_zoom)
                .opacity(if zoom >= max_zoom { 0.32 } else { 1. }),
        )
        .child(
            control(k, "fit", "Fit", |s, _| s.editor.zoom(0.))
                .w(36. * k.scale)
                .help(e.palette.help("fit", "Fit picture"))
                .child(k.label("Fit", k.ink, 13., 500.)),
        )
        .child(glyph(k, "editor-menu", "Editor menu", &MORE, |s, tx| s.show_menu(Panel::Actions, tx)));
    if e.before_effects.is_some() {
        actions = actions.child(button(k, "toggle-result", if e.editing_marks() { "Show result" } else { "Edit marks" }, false, |s, tx| {
            if !s.finish_text() {
                return;
            }
            tx.blur();
            let e = &mut s.editor;
            e.editing = !e.editing_marks();
            e.select("");
        }));
    }
    let actions = actions
        .child(copy_button(e, k, width).ml(12.))
        .child(button(k, "export", "Export", true, |s, tx| s.export_field(tx)).help(e.palette.help("export", "Export")));
    let title = row()
        .center_y()
        .gap(10.)
        .min_w(0.)
        .grow(1.)
        .child(k.label(&e.name, k.ink, 16., 600.).help(e.name.clone()).truncate().min_w(0.).shrink_by(1.))
        .child(inspector::measure(k, &format!("{} × {}", e.size()[0], e.size()[1]), k.soft).shrink_by(0.));
    let actions = actions.shrink_by(0.);
    let toolbar = if stacked {
        col().px(24.).w_full().h(toolbar_height).justify_between().child(title).child(actions)
    } else {
        row().px(24.).center_y().gap(16.).w_full().h(toolbar_height).child(title).child(actions)
    };
    let mut page = col().key("editor").w_full().grow(1.);
    if !e.palette.hidden {
        page = page.child(toolbar.key("editor-title"));
    }
    if !e.earlier_copy.is_empty() {
        page = page.child(
            row()
                .key("saved-copy-warning")
                .w_full()
                .h(warning_height)
                .px(24.)
                .gap(8.)
                .center_y()
                .justify_between()
                .child(k.label("The saved copy may still show what you covered.", k.ink, 13., 500.).min_w(0.).wrap().role("status"))
                .child(button(k, "reveal-saved-copy", "Reveal", false, |s, _| s.reveal_earlier_copy())),
        );
    }
    page = page.child(tools::workspace(s, k, width, h, pane, height));
    if let Some(menu) = tools::menu(e, k, width, height) {
        page = page.child(menu);
    }
    if e.loading() { page.inert() } else { page }
}
