use super::*;
use crate::{
    icons::*,
    ui::{art, control, glyph, scroll},
};
use rune::{Shape, canvas};

const TOOLS: [(&str, &str, &Art); 6] = [
    ("redact", "Redact", &REDACT),
    ("pixelate", "Pixelate", &PIXELATE),
    ("arrow", "Arrow", &ARROW),
    ("text", "Text", &TEXT),
    ("zoom", "Zoom", &MAGNIFY),
    ("crop", "Crop", &CROP),
];

fn number(v: &Value, name: &str) -> f64 {
    v[name].as_f64().unwrap_or_default()
}

#[derive(Default)]
pub(super) struct SelectionHistory {
    undo: Vec<[f64; 3]>,
    redo: Vec<[f64; 3]>,
}

impl Movie {
    pub(crate) fn revision(&self) -> &Value {
        &self.state["revision"]
    }
    pub(super) fn marks(&self) -> &[Value] {
        self.state["edit"]["marks"].as_array().map_or(&[], Vec::as_slice)
    }
    fn find(&self, kind: &str) -> Option<&Value> {
        self.marks().iter().find(|m| m["kind"] == kind)
    }
    fn selected(&self) -> Option<&Value> {
        self.marks().iter().find(|m| m["id"] == self.selected)
    }
    fn spans(&self) -> &[Value] {
        self.state["plan"]["spans"].as_array().map_or(&[], Vec::as_slice)
    }
    fn original(&self, t: f64, end: bool) -> f64 {
        for part in self.spans().iter().rev() {
            let at = number(part, "at");
            if t > at || (!end && t == at) {
                return (number(part, "from") + (t - at) * number(part, "rate")).min(number(part, "to"));
            }
        }
        self.spans().first().map_or(0., |m| number(m, "from"))
    }
    fn playback(&self, t: f64) -> f64 {
        for part in self.spans() {
            if t <= number(part, "to") {
                return number(part, "at") + (t - number(part, "from")).max(0.) / number(part, "rate");
            }
        }
        self.length
    }
    pub(super) fn restore_timeline(&mut self, previous: &mut Movie, action: &str) {
        if action != "show" || self.revision() == previous.revision() {
            self.selections = std::mem::take(&mut previous.selections);
        }
        let before = [previous.from, previous.to, previous.at];
        let [from, to, at] = if self.spans() == previous.spans() {
            before
        } else {
            let saved = match action {
                "undo" => {
                    self.selections.redo.push(before);
                    self.selections.undo.pop()
                }
                "redo" => {
                    self.selections.undo.push(before);
                    self.selections.redo.pop()
                }
                _ => {
                    if self.state["changed"] == true {
                        self.selections.undo.push(before);
                    }
                    None
                }
            };
            saved.unwrap_or_else(|| {
                let map = |t, end| self.playback(previous.original(t, end));
                [map(previous.from, false), map(previous.to, true), map(previous.at, false)]
            })
        };
        for (key, stack) in [("undo", &mut self.selections.undo), ("redo", &mut self.selections.redo)] {
            let keep = self.state[key].as_u64().unwrap_or_default() as usize;
            stack.drain(..stack.len().saturating_sub(keep));
        }
        if from < to.min(self.length) {
            self.from = from;
            self.to = to.min(self.length);
        }
        if at > 0. {
            self.seek(at)
        }
    }
    pub(super) fn section_starts(&self) -> Vec<f64> {
        let mut starts = vec![self.original(self.from, false)];
        for span in self.spans() {
            let t = number(span, "at");
            if t > self.from && t < self.to {
                starts.push(number(span, "from"))
            }
        }
        starts
    }
    fn range(&self) -> Value {
        json!({"from":self.original(self.from,false),"to":self.original(self.to,true)})
    }
    fn point(&self, [width, height]: [f32; 2], [x, y]: [f32; 2]) -> [f64; 2] {
        let [w, h] = self.output;
        let scale = (width as f64 / w).min(height as f64 / h);
        let mut area = [0., 0., number(&self.state, "w"), number(&self.state, "h")];
        if let Some(m) = self.find("crop") {
            area = ["x", "y", "w", "h"].map(|key| number(m, key))
        }
        let [left, top, cw, ch] = area;
        let pad = self.find("backdrop").map_or(0., |m| m["pad"].as_f64().unwrap_or(64.).round());
        let inset = (pad * (number(&self.state["plan"], "width") / (cw + 2. * pad)).min(4096. / (ch + 2. * pad)).min(1.)).round();
        let t = self.original(self.at, false);
        let view = self.marks().iter().rev().find(|m| m["kind"] == "zoom" && t >= number(m, "from") && t < number(m, "to"));
        let map = |p: f32, axis: f32, size: f64, offset: f64, extent: f64, key: &str| {
            let f = (((p as f64 - axis as f64 / 2.) / scale + size / 2. - inset) / (size - 2. * inset)).clamp(0., 1.);
            let pos = if let Some(m) = view {
                let u = ((t - number(m, "from")).min(number(m, "to") - t) / 0.32).clamp(0., 1.);
                let zoom = 1. + (number(m, "zoom") - 1.) * u * u * (3. - 2. * u);
                f / zoom + ((number(m, key) - offset) / extent).clamp(0., 1.) * (1. - 1. / zoom)
            } else {
                f
            };
            (offset + extent * pos).round().clamp(offset, offset + extent)
        };
        [map(x, width, w, left, cw, "x"), map(y, height, h, top, ch, "y")]
    }
}

fn draw(s: &mut Window, d: &mut Drag, tx: &mut Tx) {
    let Some(v) = s.movie.as_mut() else { return };
    if v.updating || v.tool.is_empty() {
        return;
    }
    tx.instant();
    v.player.pause();
    v.drawing = None;
    if d.cancelled() {
        return;
    }
    if d.phase != Phase::Up {
        v.drawing = Some([d.start_x, d.start_y, d.x, d.y]);
        return;
    }
    place(s, [d.w, d.h], [d.start_x, d.start_y], [d.x, d.y], tx)
}

fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(v) = &mut s.movie else { return false };
    let Some(cursor) = &mut v.cursor else { return false };
    if event.key == Key::Escape && cursor.start.take().is_some() {
        v.drawing = None;
        return true;
    }
    if event.key == Key::Enter {
        if tx.key_repeat() {
            return true;
        }
        if let Some(start) = cursor.start.take() {
            let at = cursor.at;
            let size = v.viewport;
            v.drawing = None;
            place(s, size, start, at, tx);
            return true;
        }
        cursor.start = Some(cursor.at);
    } else if !cursor.move_by_key(event, [0.; 2], v.viewport) {
        return false;
    }
    tx.instant();
    if let Some([x, y]) = cursor.start {
        v.drawing = Some([x, y, cursor.at[0], cursor.at[1]]);
    }
    true
}

fn place(s: &mut Window, size: [f32; 2], start: [f32; 2], end: [f32; 2], tx: &mut Tx) {
    let Some(v) = &mut s.movie else { return };
    let [x, y] = v.point(size, start);
    let [x2, y2] = v.point(size, end);
    let kind = v.tool;
    let mut mark = if kind == "crop" { json!({}) } else { v.range() };
    mark["kind"] = json!(kind);
    let w = number(&v.state, "w");
    let h = number(&v.state, "h");
    match kind {
        "zoom" | "move" | "text" => {
            let patch = json!({"x":x.min(w-1.),"y":y.min(h-1.)});
            if kind == "move" {
                let id = v.selected.clone();
                return s.movie_request(json!({"action":"set","mark_id":id,"mark":patch}));
            }
            mark["x"] = patch["x"].clone();
            mark["y"] = patch["y"].clone();
            if kind == "text" {
                mark["color"] = json!("#FFFFFF");
                v.label = Some((mark, TextEdit::new("")));
                tx.focus_when_shown("movie-title", true);
                return;
            }
            mark["zoom"] = json!(1.65);
        }
        "arrow" => {
            if x == x2 && y == y2 {
                return;
            }
            mark["x"] = json!(x);
            mark["y"] = json!(y);
            mark["x2"] = json!(x2);
            mark["y2"] = json!(y2);
        }
        _ => {
            if x == x2 || y == y2 {
                return;
            }
            mark["x"] = json!(x.min(x2));
            mark["y"] = json!(y.min(y2));
            mark["w"] = json!((x - x2).abs());
            mark["h"] = json!((y - y2).abs());
        }
    }
    if kind == "crop"
        && let Some(old) = v.find("crop")
    {
        let id = old["id"].clone();
        mark.as_object_mut().unwrap().remove("kind");
        return s.movie_request(json!({"action":"set","mark_id":id,"mark":mark}));
    }
    if tx.by_keys() {
        tx.focus_when_shown(format!("movie-{kind}"), true);
    }
    s.movie_request(json!({"action":"add","mark":mark}))
}

pub(super) fn select(s: &mut Window, id: &str, tx: &mut Tx) {
    let Some(v) = s.movie.as_mut() else { return };
    v.tool = "";
    v.message = None;
    if v.selected == id {
        v.selected.clear();
        return;
    }
    v.selected = id.to_owned();
    v.label = None;
    v.close_export(None);
    if let Some(m) = v.selected() {
        let time = v.playback(number(m, "from"));
        let end = v.playback(m["to"].as_f64().unwrap_or(number(&v.state, "duration")));
        let at = if m["kind"] == "zoom" { (time + end) / 2. } else { time };
        v.seek(at);
        tx.scroll_into_view(format!("movie-range-{id}"));
        tx.scroll_into_view("movie-edit-controls")
    }
}

fn tools(v: &Movie, k: Look, horizontal: bool) -> El {
    let mut panel = if horizontal {
        row().key("movie-tools").center_y().h(32.).shrink_by(0.)
    } else {
        scroll("movie-tools").grow(0.).pt(4.).w(32.).min_w(32.).max_w(32.)
    }
    .gap(4.);
    for (kind, name, icon) in TOOLS {
        let active = v.tool == kind;
        panel = panel.child(
            control(k, &format!("movie-{kind}"), name, move |s, tx| {
                if let Some(v) = &mut s.movie {
                    v.player.pause();
                    v.selected.clear();
                    v.label = None;
                    v.close_export(None);
                    v.message = None;
                    v.tool = if active { "" } else { kind };
                    if !active && tx.by_keys() {
                        tx.focus_when_shown("movie", true);
                    }
                }
            })
            .size(30., 30.)
            .help(name.to_owned())
            .child(art(k, icon, 18., active))
            .a11y_selected(active)
            .border(if active { 1.5 } else { 0. }, k.focus)
            .fill(if active { k.focus.alpha(0.14) } else { rune::Color::TRANSPARENT }),
        )
    }
    panel
}

fn apply(k: Look, key: &str, name: &str, action: Value) -> El {
    button(k, key, name, false, move |s, _| s.movie_request(action.clone())).px(9.)
}

fn timed(k: Look, v: &Movie, kind: &str, title: &str) -> El {
    let mut mark = v.range();
    let action = if kind == "trim"
        && let Some(previous) = v.find(kind)
    {
        json!({"action":"set","mark_id":previous["id"],"mark":mark})
    } else {
        mark["kind"] = json!(kind);
        if kind == "speed" {
            mark["rate"] = json!(2)
        }
        json!({"action":"add","mark":mark})
    };
    let disabled = kind != "speed" && v.from == 0. && v.to == v.length;
    apply(k, &format!("movie-{kind}"), title, action).disabled(disabled).opacity(if disabled { 0.5 } else { 1. })
}

fn adjust(k: Look, m: &Value, key: &str, label: &str, [fallback, step, min, max]: [f64; 4]) -> El {
    let n = m[key].as_f64().unwrap_or(fallback);
    let delta = |sign: f64| {
        let act = json!({"action":"set","mark_id":m["id"],"mark":{(key):((n+sign*step).clamp(min,max)*100.).round()/100.}});
        move |s: &mut Window, _: &mut Tx| s.movie_request(act.clone())
    };
    let value = match key {
        "volume" => format!("{:.0}%", n * 100.),
        "zoom" | "rate" => format!("{n:.2}×"),
        _ => format!("{n:.0}"),
    };
    row().w_full().center_y().justify_between().child(k.label(label, k.soft, 13., 400.)).child(
        row()
            .center_y()
            .child(glyph(k, &format!("movie-{key}-less"), &format!("Decrease {label}"), &MINUS, delta(-1.)).w(24.))
            .child(k.label(&value, k.ink, 13., 500.))
            .child(glyph(k, &format!("movie-{key}-more"), &format!("Increase {label}"), &PLUS, delta(1.)).w(24.)),
    )
}

fn is_timed(kind: &str) -> bool {
    !matches!(kind, "pointer" | "audio" | "size" | "crop" | "backdrop")
}

fn mark_name(kind: &str) -> &'static str {
    match kind {
        "trim" => "Trim",
        "cut" => "Cut",
        "speed" => "Speed",
        "zoom" => "Zoom",
        "pointer" => "Pointer",
        "audio" => "Volume",
        "size" => "Width",
        "crop" => "Crop",
        "arrow" => "Arrow",
        "redact" => "Redact",
        "pixelate" => "Pixelate",
        "text" => "Text",
        "rect" => "Rectangle",
        "ellipse" => "Ellipse",
        "step" => "Step",
        "line" => "Line",
        "callout" => "Callout",
        "pen" => "Pen",
        "triangle" => "Triangle",
        "polygon" => "Polygon",
        "star" => "Star",
        "freeform" => "Freeform",
        "emoji" => "Emoji",
        "cursor" => "Cursor",
        "backdrop" => "Backdrop",
        _ => "Mark",
    }
}
fn inspector(v: &Movie, k: Look, width: f32) -> El {
    let sound = number(&v.state, "audio_tracks") > 0.;
    let title = |name: &str| k.label(name, k.ink, 13., 600.);
    let mut pane = scroll("movie-edits").grow(0.).w(width).min_w(width).max_w(width).gap(7.).pt(6.).pb(12.);
    if v.removed {
        pane = pane.child(ui::undo(k, "undo-remove-edit", |s, tx| {
            tx.focus_when_shown("movie-redo", true);
            s.movie_request(json!({"action":"undo"}))
        }));
    }
    pane = pane.child(row().w_full().center_y().justify_between().child(title("Selection")).child(k.label(
        &format!("{:.2} s", v.to - v.from),
        k.soft,
        12.,
        400.,
    )));
    let column = (width - 12.) / 3.;
    pane = pane.child(
        row()
            .gap(6.)
            .child(timed(k, v, "trim", "Trim").w(column))
            .child(timed(k, v, "cut", "Cut").w(column))
            .child(timed(k, v, "speed", "2×").w(column)),
    );
    let mute = if let Some(m) = v.find("audio") {
        json!({"action":"set","mark_id":m["id"],"mark":{"volume":if number(m,"volume")==0. {1} else {0}}})
    } else {
        json!({"action":"add","mark":{"kind":"audio","volume":0}})
    };
    pane = pane.child(
        row()
            .gap(6.)
            .child(
                apply(
                    k,
                    "movie-mute",
                    if !sound {
                        "Silent"
                    } else if number(&v.state["plan"], "volume") == 0. {
                        "Unmute"
                    } else {
                        "Mute"
                    },
                    mute,
                )
                .px(4.)
                .w(column)
                .disabled(!sound),
            )
            .child(apply(k, "movie-idle", "Cut stills", json!({"action":"add","idle":"cut"})).w(2. * column + 6.)),
    );
    if !v.marks().is_empty() {
        pane = pane.child(row().w_full().center_y().justify_between().pt(7.).child(title("Edits")).child(clock(v, k, Time::Edit, 0.)));
    }
    if let Some(m) = v.selected() {
        let kind = field(m, "kind");
        let id = &m["id"];
        let mut edit = col().key("movie-edit-controls").gap(4.).w_full().pb(12.);
        let filter = format!("Pixelate {}", v.selected);
        if kind == "pixelate" && line::items(&v.state, "weak_filters").iter().any(|warning| warning.as_str() == Some(filter.as_str())) {
            edit = edit.child(
                k.label("Pixelate may leave text readable. Use Redact for private words.", k.danger, 13., 500.)
                    .key("weak-filter-warning")
                    .role("status")
                    .wrap()
                    .w_full(),
            );
        }
        match kind {
            "zoom" => edit = edit.child(adjust(k, m, "zoom", "Zoom", [1.65, 0.1, 1.1, 12.])),
            "speed" => edit = edit.child(adjust(k, m, "rate", "Speed", [2., 0.25, 0.1, 32.])),
            "pointer" => edit = edit.child(adjust(k, m, "size", "Size", [36., 4., 4., 512.])),
            "audio" => edit = edit.child(adjust(k, m, "volume", "Volume", [1., 0.1, 0., 1.])),
            "backdrop" => edit = edit.child(adjust(k, m, "pad", "Padding", [64., 8., 0., 1024.])),
            "text" | "pixelate" => edit = edit.child(adjust(k, m, "size", "Size", [24., 4., 8., 512.])),
            _ => {}
        }
        if is_timed(kind) {
            edit = edit
                .child(row().w_full().center_y().justify_between().child(title(&format!("{} {}", mark_name(kind), v.selected))).child(k.label(
                    "Original time",
                    k.soft,
                    12.,
                    400.,
                )))
                .child(
                    row()
                        .w_full()
                        .gap(4.)
                        .center_y()
                        .child(clock(v, k, Time::OriginalStart, number(m, "from")))
                        .child(k.label("–", k.soft, 12., 400.))
                        .child(clock(v, k, Time::OriginalEnd, m["to"].as_f64().unwrap_or(number(&v.state, "duration")))),
                );
        }
        let mut actions = row().gap(4.).center_y();
        if kind == "zoom" {
            actions = actions.child(
                button(k, "move-zoom", "Move", v.tool == "move", |s, _| {
                    if let Some(v) = &mut s.movie {
                        v.tool = if v.tool == "move" { "" } else { "move" }
                    }
                })
                .px(7.),
            )
        }
        if is_timed(kind) && kind != "cut" {
            actions = actions.child(apply(k, "apply-range", "Set range", json!({"action":"set","mark_id":id,"mark":v.range()})).px(6.));
        }
        let remove = json!({"action":"remove","mark_id":id});
        pane = pane.child(edit.child(actions.child(glyph(k, "remove-edit", "Remove edit", &TRASH2, move |s, tx| {
            tx.scroll_to_y("movie-edits", 0.);
            tx.focus_when_shown("undo-remove-edit", true);
            s.movie_request(remove.clone())
        }))))
    }
    for m in v.marks() {
        let id = field(m, "id").to_owned();
        let on = id == v.selected;
        let name = mark_name(field(m, "kind"));
        let numbered = format!("{}  {name}", id.trim_start_matches('m'));
        let when = if m["from"].is_number() { format!("{:.2} s", v.playback(number(m, "from"))) } else { String::new() };
        let caption = format!("{name} {id} {when}");
        pane = pane.child(
            control(k, &format!("movie-edit-{id}"), &caption, move |s, tx| select(s, &id, tx))
                .help(caption)
                .px(7.)
                .w_full()
                .justify_between()
                .a11y_selected(on)
                .border(if on { 1.5 } else { 0. }, k.focus)
                .fill(if on { k.focus.alpha(0.12) } else { rune::Color::TRANSPARENT })
                .child(k.label(&numbered, k.ink, 13., 500.))
                .child(k.label(&when, k.soft, 12., 400.)),
        )
    }
    pane.child(title("Presets").pt(7.)).child(
        row().gap(6.).child(apply(k, "movie-demo", "Demo", json!({"action":"add","preset":"demo"}))).child(apply(
            k,
            "movie-pr",
            "Pull request",
            json!({"action":"add","preset":"pr"}),
        )),
    )
}

fn title_bar(s: &Window, v: &Movie, k: Look, small: bool) -> El {
    let name = editor::caption(s.library.selected.as_ref().map(library::name).unwrap_or("Recording"));
    let mut bar = row()
        .w_full()
        .center_y()
        .h(36_f32.max(k.field_height()))
        .gap(6.)
        .child(k.label(&name, k.ink, 16., 600.).help(name).truncate().min_w(0.).grow(1.));
    for (key, name, icon) in [("undo", "Undo", &UNDO2), ("redo", "Redo", &REDO2)] {
        let enabled = number(&v.state, key) > 0.;
        bar = bar.child(
            glyph(k, &format!("movie-{key}"), name, icon, move |s, _| {
                if enabled {
                    s.movie_request(json!({"action":key}))
                }
            })
            .disabled(!enabled)
            .opacity(if enabled { 1. } else { 0.3 }),
        )
    }
    bar = bar.child(button(k, "keep-frame", "Keep frame", false, Window::keep_frame));
    for (key, label) in [("frame", "Export frame…"), ("gif", if small { "GIF…" } else { "Export GIF…" }), ("trim", "Export")] {
        bar = bar.child(button(k, key, label, key == "trim", move |s, tx| s.video_output(key, tx)))
    }
    bar
}

fn stage(v: &Movie, k: Look, id: &str, name: String) -> El {
    let mut stage = el().picture(id).grow(1.).min_w(0.).h_full().fill(k.mat).clip_rounded(6.).key("movie").label(name).role("image");
    if v.updating {
        return stage.center().child(k.status("Rendering…", 13.));
    }
    if matches!(v.player.state(), rune::PlayerState::Failed(_)) {
        return stage.center().child(col().center().gap(8.).child(k.failure("Cannot play this video")).child(button(
            k,
            "retry-video",
            "Try again",
            false,
            |s, _| s.reload_movie(),
        )));
    }
    stage = stage.video(&v.player, SurfaceFit::Fit);
    if let Some([x, y, u, t]) = v.drawing {
        let rect = [x.min(u), y.min(t), (x - u).abs(), (y - t).abs()];
        let shape = if v.tool == "arrow" {
            Shape::new().stroke([[x, y], [u, t]], 2., k.focus)
        } else if v.tool == "redact" {
            Shape::new().rect(rect, rune::Color::BLACK)
        } else {
            Shape::new().rect(rect, k.focus.alpha(0.24)).stroke([[x, y], [u, y], [u, t], [x, t], [x, y]], 2., k.focus)
        };
        stage = stage.child(canvas(shape).absolute(0., 0.).w_full().h_full().a11y_hidden())
    }
    if v.full {
        return stage;
    }
    stage = stage.on_drag(draw);
    if v.tool.is_empty() {
        return stage;
    }
    ui::KeyCursor::view(stage, k, v.cursor, |p| v.point(v.viewport, p).map(|x| x as f32), key)
        .on_layout(|s: &mut Window, [_, _, w, h]| {
            if let Some(v) = &mut s.movie
                && v.viewport != [w, h]
            {
                v.viewport = [w, h];
                if v.cursor.is_some() {
                    v.cursor = Some(ui::KeyCursor::center(v.viewport));
                    v.drawing = None;
                }
            }
        })
        .on_focus_change(|s: &mut Window, on, _| {
            if let Some(v) = &mut s.movie {
                v.cursor = on.then(|| ui::KeyCursor::center(v.viewport));
                if !on {
                    v.drawing = None;
                }
            }
        })
}

fn lanes(v: &Movie, k: Look, w: f32) -> El {
    let mut strip = el().w(w);
    let mut ends = Vec::new();

    let mut marks: Vec<_> = v.marks().iter().collect();
    marks.sort_by(|a, b| number(a, "from").total_cmp(&number(b, "from")));
    for m in marks {
        let kind = field(m, "kind");
        if !is_timed(kind) {
            continue;
        }
        let x = v.position(v.playback(number(m, "from")), w);
        let until = v.playback(m["to"].as_f64().unwrap_or(number(&v.state, "duration")));
        let end = v.position(until, w);
        if end < 0. || x > w {
            continue;
        }
        let x = x.clamp(0., w - 24.);
        let width = (end - x).max(24.).min(w - x);
        let lane = ends.iter().position(|&right| right <= x).unwrap_or(ends.len());
        if lane == ends.len() {
            ends.push(0.);
        }
        ends[lane] = x + width;
        let id = field(m, "id").to_owned();
        let active = v.selected == id;
        let tone = if active { k.focus } else { k.ink };
        let label = format!("{}  {}", id.trim_start_matches('m'), mark_name(kind));
        let bar = if width >= (label.len() as f32 * 8. + 16.) * k.scale {
            row()
                .w_full()
                .h(21.)
                .center_y()
                .px(7.)
                .fill(tone.alpha(if active { 0.2 } else { 0.09 }))
                .radius(4.)
                .child(k.label(&label, tone, 12., 550.))
        } else {
            el().w_full().h(if active { 9. } else { 6. }).fill(if active { tone } else { tone.alpha(0.55) }).radius(2.)
        };
        strip = strip.child(
            el().key(format!("movie-range-{id}"))
                .role("button")
                .feedback(k)
                .label(format!("{} {id}, {:.2} to {:.2} seconds", mark_name(kind), v.playback(number(m, "from")), until))
                .help(format!("{} {id} · {:.2} s", mark_name(kind), v.playback(number(m, "from"))))
                .a11y_selected(active)
                .size(width, 24.)
                .focus_ring(2., -2., k.focus)
                .absolute(x, lane as f32 * 26.)
                .radius(2.)
                .center_y()
                .child(bar)
                .on_press(move |s: &mut Window, tx: &mut Tx| select(s, &id, tx)),
        )
    }
    let height = ends.len() as f32 * 26.;
    col().key("movie-ranges").size(w, height.min(52.)).scroll(rune::ScrollSpec::default()).child(strip.h(height).min_h(height))
}

fn add_label(s: &mut Window, tx: &mut Tx) {
    let Some(v) = &mut s.movie else { return };
    let Some((mut mark, input)) = v.label.take() else { return };
    tx.focus_when_shown("movie-text", true);
    if input.text.trim().is_empty() {
        return;
    }
    mark["text"] = json!(input.text);
    s.movie_request(json!({"action":"add","mark":mark}))
}

fn volume(v: &Movie, k: Look) -> El {
    if number(&v.state, "audio_tracks") == 0. || number(&v.state["plan"], "volume") == 0. {
        return k.label(if number(&v.state, "audio_tracks") == 0. { "No audio" } else { "Audio muted" }, k.soft, 12., 500.).key("player-silent");
    }
    let value = v.volume;
    let caption = if value == 0. { "Muted".to_owned() } else { format!("{:.0}%", value * 100.) };
    let sound = control(k, "player-sound", if value == 0. { "Unmute playback" } else { "Mute playback" }, |s, _| {
        if let Some(v) = &mut s.movie {
            v.set_volume(if v.volume == 0. { v.unmuted } else { 0. })
        }
    })
    .label(format!("{caption}, {} playback", if value == 0. { "unmute" } else { "mute" }))
    .w(54. * k.scale)
    .child(k.label(&caption, k.ink, 13., 500.));
    let slider = el()
        .key("player-volume")
        .label(format!("Playback volume {:.0}%", value * 100.))
        .role("slider")
        .focusable(true)
        .range_value((value * 100.) as f64, 0., 100.)
        .range_step(5.)
        .size(84., 26.)
        .radius(4.)
        .focus_ring(2., 1., k.focus)
        .child(el().absolute(6., 11.).size(72., 4.).radius(2.).fill(k.line))
        .child(el().absolute(6., 11.).size(value * 72., 4.).radius(2.).fill(k.ink))
        .child(el().absolute(value * 72., 7.).size(12., 12.).radius(6.).fill(k.ink))
        .on_step(|s: &mut Window, n, _| {
            if let Some(v) = &mut s.movie {
                v.set_volume(v.volume + n as f32 * 0.05)
            }
        })
        .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
            tx.instant();
            if let Some(v) = &mut s.movie {
                if d.phase == Phase::Down {
                    d.data = value;
                }
                v.set_volume(if d.cancelled() { d.data } else { (d.x - 6.) / 72. });
            }
        });
    row().center_y().gap(4.).child(sound).child(slider)
}

pub(super) fn page(s: &Window, v: &Movie, k: Look, width: f32, height: f32) -> El {
    let small = width < 900. * k.scale;
    let side = (if small { 204. } else { 216. }) * k.scale.min(1.55);
    let w = width - 40.;
    let name = editor::caption(s.library.selected.as_ref().map(library::name).unwrap_or("Recording"));
    let frame = stage(v, k, s.library.selected.as_ref().map_or("movie", |m| field(m, "id")), name);
    let mut body = row().w_full().min_h(0.).grow(1.).gap(14.);
    let mut page = col().w_full().grow(1.).min_h(0.).px(20.).pb(14.).gap(7.);
    if v.full {
        body = body.child(frame);
    } else {
        page = page.child(title_bar(s, v, k, small));
        let horizontal = height < if v.has_form() { 580. * k.scale } else { 500. * k.scale };
        if horizontal {
            page = page.child(tools(v, k, true));
        } else {
            body = body.child(tools(v, k, false));
        }
        body = body.child(frame).child(inspector(v, k, side));
    }
    page = page.child(body);
    if let Some((_, input)) = &v.label {
        page = page.child(
            row()
                .w_full()
                .gap(8.)
                .center_y()
                .child(
                    row().grow(1.).min_w(0.).center_y().h(k.field_height()).px(10.).radius(6.).fill(k.mat).child(
                        k.input(input, 13.)
                            .key("movie-title")
                            .label("Text")
                            .placeholder("Text", k.soft)
                            .w_full()
                            .on_edit_opt(|s: &mut Window| s.movie.as_mut()?.label.as_mut().map(|(_, input)| input))
                            .on_submit(add_label),
                    ),
                )
                .child(button(k, "apply-title", "Add text", true, add_label)),
        )
    }
    let actions = row()
        .gap(6.)
        .center_y()
        .child(
            button(k, "play", if v.player.is_playing() { "Pause" } else { "Play" }, true, |s, _| {
                if let Some(v) = &mut s.movie {
                    v.toggle()
                }
            })
            .w(62. * k.scale)
            .px(4.),
        )
        .child(clock(v, k, Time::Head, v.at))
        .child(k.label(&format!("/ {:.2} s", v.length), k.soft, 12., 400.).font(k.text(12., 400.).mono()).key("movie-time"));
    let range = row()
        .key("trim-range")
        .center_y()
        .gap(5.)
        .child(clock(v, k, Time::Start, v.from))
        .child(k.label("–", k.soft, 12., 400.))
        .child(clock(v, k, Time::End, v.to))
        .child(
            button(k, "movie-all", "All", false, |s, tx| {
                tx.instant();
                s.change_range(false, |v| {
                    v.from = 0.;
                    v.to = v.length;
                })
            })
            .px(8.),
        );
    if !v.full && v.marks().iter().any(|m| is_timed(field(m, "kind"))) {
        page = page.child(row().px(timing::GRIP).child(lanes(v, k, w - 2. * timing::GRIP)))
    }
    let mut ruler = row()
        .w_full()
        .center_y()
        .justify_between()
        .child(k.label(&format!("{:.2} s", v.left), k.soft, 12., 400.).font(k.text(12., 400.).mono()))
        .child(timing::zoom_controls(v, k))
        .child(k.label(&format!("{:.2} s", v.left + v.span), k.soft, 12., 400.).font(k.text(12., 400.).mono()));
    let full_size = button(k, "movie-full-size", if v.full { "Exit full size" } else { "Full size" }, false, |s, tx| {
        tx.focus_when_shown("movie-full-size", true);
        if let Some(v) = &mut s.movie {
            v.full = !v.full;
            v.drawing = None
        }
    })
    .px(8.);
    let stacked = width < 690. * k.scale;
    if stacked {
        ruler = ruler.child(volume(v, k));
    }
    if let Some((text, error)) = &v.message {
        ruler = row()
            .w_full()
            .h(k.field_height() - 2.)
            .gap(8.)
            .center_y()
            .child(
                k.label(text, if *error { k.danger } else { k.ink }, 13., 500.)
                    .key(if *error { "video-error" } else { "video-notice" })
                    .role(if *error { "alert" } else { "status" })
                    .live_region(if *error { rune::LiveRegion::Assertive } else { rune::LiveRegion::Polite })
                    .help(text.clone())
                    .truncate()
                    .grow(1.)
                    .min_w(0.),
            )
            .child(button(k, "dismiss", "Dismiss", false, |s, _| {
                if let Some(v) = &mut s.movie {
                    v.message = None
                }
            }));
    }
    page = page.child(ruler).child(track(v, k, w));
    let mut bottom = row().w_full().center_y().justify_between().child(actions);
    if !stacked {
        bottom = bottom.child(volume(v, k))
    }
    bottom = bottom.child(range);
    if !v.has_form() || v.full {
        bottom = bottom.child(full_size)
    }
    let page = page.child(bottom);
    if v.updating { page.inert() } else { page }
}
