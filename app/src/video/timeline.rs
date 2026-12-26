use super::*;
use crate::{
    icons::*,
    ui::{control, glyph, scroll},
};
use rune::{Icon, Shape, canvas};

const TOOLS: [(&str, &str, &Icon); 6] = [
    ("redact", "Redact", &RECTANGLEHORIZONTAL),
    ("pixelate", "Pixelate", &GRID2X2),
    ("arrow", "Arrow", &ARROWUPRIGHT),
    ("text", "Text", &TYPE),
    ("zoom", "Zoom", &ZOOMIN),
    ("crop", "Crop", &CROP),
];

fn number(v: &Value, name: &str) -> f64 {
    v[name].as_f64().unwrap_or_default()
}

impl Movie {
    pub(crate) fn revision(&self) -> &Value {
        &self.state["revision"]
    }
    fn marks(&self) -> &[Value] {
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
    fn range(&self) -> Value {
        json!({"from":self.original(self.from,false),"to":self.original(self.to,true)})
    }
    fn point(&self, d: &Drag, x: f32, y: f32) -> [f64; 2] {
        let [w, h] = self.output;
        let scale = (d.w as f64 / w).min(d.h as f64 / h);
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
        [map(x, d.w, w, left, cw, "x"), map(y, d.h, h, top, ch, "y")]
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
    let [x, y] = v.point(d, d.start_x, d.start_y);
    let [x2, y2] = v.point(d, d.x, d.y);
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
    s.movie_request(json!({"action":"add","mark":mark}))
}

fn select(s: &mut Window, id: &str, tx: &mut Tx) {
    let Some(v) = s.movie.as_mut() else { return };
    v.tool = "";
    if v.selected == id {
        v.selected.clear();
        return;
    }
    v.selected = id.to_owned();
    if let Some(m) = v.selected() {
        let time = v.playback(number(m, "from"));
        let end = v.playback(m["to"].as_f64().unwrap_or(number(&v.state, "duration")));
        let at = if m["kind"] == "zoom" { (time + end) / 2. } else { time };
        v.seek(at);
        tx.scroll_into_view("movie-edit-controls")
    }
}

fn tools(v: &Movie, k: Look) -> El {
    let mut panel = scroll("movie-tools").grow(0.).gap(4.).pt(4.).w(32.).min_w(32.).max_w(32.);
    for (kind, name, icon) in TOOLS {
        let active = v.tool == kind;
        panel = panel.child(
            glyph(k, &format!("movie-{kind}"), name, icon, move |s, _| {
                if let Some(v) = &mut s.movie {
                    v.player.pause();
                    v.selected.clear();
                    v.label = None;
                    v.export = None;
                    v.tool = if active { "" } else { kind };
                }
            })
            .a11y_selected(active)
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
    apply(k, &format!("movie-{kind}"), title, action)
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

fn inspector(v: &Movie, k: Look, width: f32) -> El {
    let title = |name: &str| k.label(name, k.ink, 13., 600.);
    let mut pane = scroll("movie-edits").grow(0.).w(width).min_w(width).max_w(width).gap(7.).pt(6.).pb(12.);
    if v.removed {
        pane = pane.child(ui::undo(k, "undo-remove-edit", |s, _| s.movie_request(json!({"action":"undo"}))));
    }
    pane = pane.child(title("Presets")).child(
        row().gap(6.).child(apply(k, "movie-demo", "Demo", json!({"action":"add","preset":"demo"}))).child(apply(
            k,
            "movie-pr",
            "Pull request",
            json!({"action":"add","preset":"pr"}),
        )),
    );
    pane = pane.child(row().w_full().center_y().justify_between().pt(7.).child(title("Selection")).child(k.label(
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
            .child(apply(k, "movie-mute", if number(&v.state["plan"], "volume") == 0. { "Unmute" } else { "Mute" }, mute).w(column))
            .child(apply(k, "movie-idle", "Cut stills", json!({"action":"add","idle":"cut"})).w(2. * column + 6.)),
    );
    pane = pane.child(row().w_full().center_y().justify_between().pt(7.).child(title("Edits")).child(k.label(
        &v.marks().len().to_string(),
        k.soft,
        12.,
        500.,
    )));
    if let Some(m) = v.selected() {
        let kind = field(m, "kind");
        let id = &m["id"];
        let mut edit = col().key("movie-edit-controls").gap(4.).w_full().pb(12.);
        match kind {
            "zoom" => edit = edit.child(adjust(k, m, "zoom", "Zoom", [1.65, 0.1, 1.1, 12.])),
            "speed" => edit = edit.child(adjust(k, m, "rate", "Speed", [2., 0.25, 0.25, 32.])),
            "pointer" => edit = edit.child(adjust(k, m, "size", "Size", [36., 4., 4., 512.])),
            "audio" => edit = edit.child(adjust(k, m, "volume", "Volume", [1., 0.1, 0., 1.])),
            "backdrop" => edit = edit.child(adjust(k, m, "pad", "Padding", [64., 8., 0., 1024.])),
            "text" | "pixelate" => edit = edit.child(adjust(k, m, "size", "Size", [24., 4., 8., 512.])),
            _ => {}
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
        if matches!(kind, "zoom" | "speed" | "text" | "arrow" | "redact" | "pixelate" | "trim") {
            actions = actions.child(apply(k, "apply-range", "Set range", json!({"action":"set","mark_id":id,"mark":v.range()})).px(6.));
        }
        let remove = json!({"action":"remove","mark_id":id});
        pane = pane.child(edit.child(actions.child(glyph(k, "remove-edit", "Remove edit", &TRASH2, move |s, tx| {
            tx.scroll_to_y("movie-edits", 0.);
            s.movie_request(remove.clone())
        }))))
    }
    for m in v.marks() {
        let id = field(m, "id").to_owned();
        let on = id == v.selected;
        let name = match field(m, "kind") {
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
            _ => "Backdrop",
        };
        let when = if m["from"].is_number() { format!("{:.2} s", number(m, "from")) } else { String::new() };
        pane = pane.child(
            control(k, &format!("movie-edit-{id}"), &format!("{name} {when}"), move |s, tx| select(s, &id, tx))
                .px(7.)
                .w_full()
                .justify_between()
                .a11y_selected(on)
                .fill(if on { k.focus.alpha(0.12) } else { rune::Color::TRANSPARENT })
                .child(k.label(name, if on { k.focus } else { k.ink }, 13., 500.))
                .child(k.label(&when, k.soft, 12., 400.)),
        )
    }
    if v.marks().is_empty() {
        pane = pane.child(k.label("Original", k.soft, 13., 400.))
    }
    pane
}

fn title_bar(s: &Window, v: &Movie, k: Look, small: bool) -> El {
    let name = s.library.selected.as_ref().map(library::name).unwrap_or("Recording");
    let mut bar =
        row().w_full().center_y().h(36_f32.max(k.field_height())).gap(6.).child(k.label(name, k.ink, 16., 600.).truncate().min_w(0.).grow(1.));
    for (key, name, icon) in [("undo", "Undo", &UNDO2), ("redo", "Redo", &REDO2)] {
        let enabled = number(&v.state, key) > 0.;
        bar = bar.child(
            glyph(k, &format!("movie-{key}"), name, icon, move |s, _| {
                if enabled {
                    s.movie_request(json!({"action":key}))
                }
            })
            .opacity(if enabled { 1. } else { 0.3 }),
        )
    }
    for (key, label) in
        [("frame", if small { "Frame" } else { "Export frame…" }), ("gif", if small { "GIF" } else { "Export GIF…" }), ("trim", "Export")]
    {
        bar = bar.child(button(k, key, label, key == "trim", move |s, tx| s.video_output(key, tx)))
    }
    bar
}

fn stage(v: &Movie, k: Look, id: &str) -> El {
    let mut stage = el().picture(id).grow(1.).min_w(0.).h_full().fill(k.mat).clip_rounded(6.).key("movie").label("Video").role("image");
    if v.updating {
        return stage.center().child(k.label("Rendering…", k.soft, 13., 500.));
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
    if v.full { stage } else { stage.on_drag(draw) }
}

fn lanes(v: &Movie, k: Look, w: f32) -> El {
    let mut strip = el().w(w);
    let mut ends = Vec::new();
    let scale = w / v.length as f32;
    let mut marks: Vec<_> = v.marks().iter().collect();
    marks.sort_by(|a, b| number(a, "from").total_cmp(&number(b, "from")));
    for m in marks {
        let kind = field(m, "kind");
        if !matches!(kind, "speed" | "zoom" | "redact" | "pixelate" | "text" | "arrow" | "cut") {
            continue;
        }
        let x = scale * v.playback(number(m, "from")) as f32;
        let end = scale * v.playback(m["to"].as_f64().unwrap_or(number(&v.state, "duration"))) as f32;
        let x = x.min(w - 4.);
        let width = (end - x).max(4.).min(w - x);
        let row = ends.iter().position(|&right| right <= x).unwrap_or(ends.len());
        if row == ends.len() {
            ends.push(0.);
        }
        ends[row] = x + width;
        let id = field(m, "id").to_owned();
        let active = v.selected == id;
        let lower = matches!(kind, "redact" | "pixelate" | "arrow" | "text");
        let color = if active {
            k.focus
        } else if lower {
            k.ink.alpha(0.58)
        } else {
            k.soft.alpha(0.44)
        };
        strip = strip.child(
            el().key(format!("movie-range-{id}"))
                .role("button")
                .feedback(k)
                .label(format!("{kind} {id}"))
                .help(kind.to_owned())
                .a11y_selected(active)
                .size(width, 6.)
                .absolute(x, row as f32 * 8.)
                .radius(2.)
                .fill(color)
                .on_press(move |s: &mut Window, tx: &mut Tx| select(s, &id, tx)),
        )
    }
    let height = ends.len().max(2) as f32 * 8. - 2.;
    col().key("movie-ranges").size(w, height.min(46.)).scroll(rune::ScrollSpec::default()).child(strip.h(height).min_h(height))
}

fn add_label(s: &mut Window, tx: &mut Tx) {
    let Some(v) = &mut s.movie else { return };
    let Some((mut mark, input)) = v.label.take() else { return };
    tx.blur();
    if input.text.trim().is_empty() {
        return;
    }
    mark["text"] = json!(input.text);
    s.movie_request(json!({"action":"add","mark":mark}))
}

fn volume(v: &Movie, k: Look) -> El {
    let value = v.volume;
    let caption = if value == 0. { "Muted".to_owned() } else { format!("{:.0}%", value * 100.) };
    let sound = control(k, "player-sound", if value == 0. { "Unmute playback" } else { "Mute playback" }, |s, _| {
        if let Some(v) = &mut s.movie {
            v.set_volume(if v.volume == 0. { v.unmuted } else { 0. })
        }
    })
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

pub(super) fn page(s: &Window, v: &Movie, k: Look, width: f32) -> El {
    let small = width < 900. * k.scale;
    let side = (if small { 176. } else { 196. }) * k.scale.min(1.55);
    let w = width - 40.;
    let frame = stage(v, k, s.library.selected.as_ref().map_or("movie", |m| field(m, "id")));
    let mut body = row().w_full().min_h(0.).grow(1.).gap(14.);
    let mut page = col().w_full().grow(1.).min_h(0.).px(20.).pb(14.).gap(7.);
    if v.full {
        body = body.child(frame);
    } else {
        page = page.child(title_bar(s, v, k, small));
        body = body.child(tools(v, k)).child(frame).child(inspector(v, k, side));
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
    let mut actions = row()
        .gap(12.)
        .center_y()
        .child(button(k, "play", if v.player.is_playing() { "Pause" } else { "Play" }, true, |s, _| {
            if let Some(v) = &mut s.movie {
                v.toggle()
            }
        }))
        .child(k.label(&format!("{:.2} / {:.2} s", v.at, v.length), k.ink, 13., 500.).key("movie-time"));
    if !v.full && !small && !v.tool.is_empty() {
        let name = TOOLS.iter().find(|t| t.0 == v.tool).map_or("Move zoom", |t| t.1);
        actions = actions.child(k.label(name, k.focus, 13., 500.))
    }
    let range = row().gap(8.).center_y().child(k.label(&format!("{:.2} – {:.2} s", v.from, v.to), k.soft, 13., 500.).key("trim-range")).child(
        button(k, "movie-all", "All", false, |s, _| {
            if let Some(v) = &mut s.movie {
                v.from = 0.;
                v.to = v.length;
                v.bytes = None;
                v.export = None
            }
        }),
    );
    if !v.updating {
        if !v.full {
            page = page.child(lanes(v, k, w))
        }
        page = page.child(track(v, k, w))
    }
    let mut right = row().gap(12.).center_y();
    if !v.full || v.from > 0. || v.to < v.length {
        right = right.child(range);
    }
    if v.full || !v.has_form() {
        let full_size = button(k, "movie-full-size", if v.full { "Exit full size" } else { "Full size" }, false, |s, tx| {
            tx.blur();
            if let Some(v) = &mut s.movie {
                v.full = !v.full;
                v.drawing = None
            }
        });
        if v.full {
            return page.child(row().w_full().center_y().gap(12.).child(full_size).child(actions).child(volume(v, k)).child(right))
        }
        right = right.child(full_size);
    }
    page.child(row().w_full().center_y().justify_between().child(actions).child(volume(v, k)).child(right))
}
