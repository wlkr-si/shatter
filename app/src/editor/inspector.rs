use super::*;
use rune::el;

fn form(e: &Editor, cache: Option<&ImageCache>, k: Look, input: &Field, emoji: bool) -> El {
    let (title, hint, verb) = match input.key {
        "text" if emoji => ("Emoji", "Emoji", "Place"),
        "path" => ("Picture", "Picture path", "Place"),
        "out" => ("Export", "File path", "Export"),
        _ => ("Text", "Text", "Apply"),
    };
    let multiline = input.key == "text" && !emoji;
    let text_input = if multiline {
        rune::text_input(&input.edit, k.text(13., 400.)).color(k.ink).wrap_anywhere().min_h(46.).focus_ring(2., 2., k.focus)
    } else {
        k.input(&input.edit, 13.)
    };
    let text_input = text_input
        .key(format!("edit-{}", input.key))
        .label(hint)
        .w_full()
        .spellcheck(false)
        .placeholder(hint, k.soft)
        .on_edit_opt(|s: &mut Window| s.editor.input.as_mut().map(|f| &mut f.edit))
        .on_key_preview(|s: &mut Window, event, tx| {
            if tools::label_shortcut(s, event, tx) {
                return true;
            }
            if event.key != Key::Enter || event.mods.shift {
                return false;
            }
            s.submit(tx);
            true
        })
        .on_submit(|s: &mut Window, tx| s.submit(tx));
    let mut heading = k.label(title, k.ink, 14., 600.);
    if input.key == "out" && !e.review.places.is_empty() {
        let count = e.review.places.len();
        let label = if count == 1 { "Review 1 place".into() } else { format!("Review {count} places") };
        let review = control(k, "review-places", &label, |s, tx| {
            tx.blur();
            if s.editor.tool != "redact" {
                s.choose("redact", tx);
            }
            s.editor.input = None;
            s.editor.show_place();
            tx.scroll_to_instant("inspector", 0., 0.);
            tx.instant();
        })
        .px(7.)
        .fill(k.danger.alpha(0.09))
        .child(k.label(&label, k.danger, 12., 600.).a11y_hidden());
        heading = row().w_full().center_y().justify_between().gap(4.).flex_wrap().child(heading).child(review);
    }
    let mut body = col().w_full().gap(8.).key(format!("form-{}", input.key)).panel(k, 1., 0.).child(heading);
    if emoji {
        let mut choices = row().w_full().justify_between();
        for (i, text) in ["👍", "👀", "✅", "🔥", "⚠️"].into_iter().enumerate() {
            choices = choices.child(
                control(k, &format!("emoji-{i}"), text, move |s, tx| {
                    if let Some(f) = &mut s.editor.input {
                        f.edit = TextEdit::new(text);
                        s.submit(tx)
                    }
                })
                .w(32.)
                .fill(k.mat)
                .child(k.label(text, k.ink, 18., 400.)),
            )
        }
        body = body.child(choices)
    }
    if input.key == "out" {
        let mut formats = col().key("export-formats").w_full().gap(8.).min_h(3. * (k.field_height() - 2.) + 16.);
        for (i, line) in e.export_formats.chunks(3).enumerate() {
            let mut choices = row().key(format!("formats-{i}")).w_full().gap(4.);
            for format in line {
                let value = format.clone();
                let name = ui::format_name(format);
                let selected = e.export_format == *format;
                choices = choices.child(
                    control(k, &format!("export-{format}"), &name, move |s, _| {
                        s.editor.export_format = if s.editor.export_format == value { String::new() } else { value.clone() };
                    })
                    .a11y_selected(selected)
                    .fill(if selected { k.focus.alpha(0.12) } else { k.mat })
                    .w(0.)
                    .grow(1.)
                    .min_w(0.)
                    .child(k.label(&name, k.ink, 12., 500.)),
                );
            }
            formats = formats.child(choices);
        }
        body = body.child(formats);
    }
    let field_box = if multiline {
        ui::scroll("mark-text").min_h(76.).max_h(76.).py(6.).clip_rounded(6.).focus_within_ring(2., -2., k.focus)
    } else {
        row().key("form-input").h(k.field_height()).center_y()
    };
    let mut body = body.w_full().child(field_box.fill(k.mat).border(1., k.line).w_full().px(8.).radius(6.).child(text_input)).child(
        row().w_full().flex_wrap().gap(6.).child(button(k, "apply", verb, true, |s, tx| s.submit(tx))).child(button(
            k,
            "cancel",
            "Cancel",
            false,
            |s, tx| {
                tx.blur();
                s.editor.input = None
            },
        )),
    );
    if input.key == "path" && !input.edit.text.trim().is_empty() {
        body = body.child(button(k, "save-sticker", "Save sticker", false, |s, tx| s.save_sticker(tx)));
    }
    if input.key == "path" && !e.stickers.is_empty() {
        body = body.child(k.label("Stickers", k.soft, 12., 500.));
        for item in &e.stickers {
            let name = field(item, "name");
            let path = field(item, "path").to_owned();
            let thumb = cache.map(|c| c.file_scaled(std::path::Path::new(&path), 50., 2.));
            let image = el().size(34., 32.).shrink_by(0.).a11y_hidden();
            let image = if let Some(thumb) = thumb { image.pixels_fit(thumb.pixels(), rune::SurfaceFit::Fit) } else { image };
            body = body.child(
                control(k, &format!("sticker-{name}"), name, move |s, tx| {
                    if let Some(input) = &mut s.editor.input {
                        input.edit = TextEdit::new(path.clone());
                        s.submit(tx);
                    }
                })
                .w_full()
                .h(36.)
                .gap(8.)
                .justify_start()
                .help(name.to_owned())
                .child(image)
                .child(k.label(name, k.ink, 13., 400.).truncate().min_w(0.).grow(1.).a11y_hidden()),
            );
        }
    }
    body
}

fn colors(e: &Editor, k: Look) -> El {
    let active = e.style().map(|m| field(m, "color")).unwrap_or(&e.color);
    let red = if matches!(e.style().map(kind).unwrap_or(e.tool), "callout" | "step") { "#D52C24" } else { "#FF3B30" };
    let mut bar = row().key("mark-colors").w_full().justify_between();
    for (name, value) in [
        ("Red", red),
        ("Amber", "#FF9500"),
        ("Yellow", "#FFE600"),
        ("Green", "#12C464"),
        ("Blue", "#007AFF"),
        ("Black", "#000000"),
        ("White", "#FFFFFF"),
    ] {
        let on = active.eq_ignore_ascii_case(value) && (!e.multiple() || e.members().all(|m| field(m, "color").eq_ignore_ascii_case(value)));
        bar = bar.child(
            control(k, &format!("color-{}", name.to_lowercase()), name, move |s, _| {
                if s.editor.current().is_some() { s.patch_mark(json!({"color":value})) } else { s.editor.color = value.into() }
            })
            .help(name)
            .size(24., 24.)
            .radius(5.)
            .a11y_selected(on)
            .border(1.5, if on { k.ink } else { rune::Color::TRANSPARENT })
            .child(swatch(k, value, value)),
        );
    }
    bar
}

pub(super) fn measure(k: Look, text: &str, color: rune::Color) -> El {
    k.label(text, color, 12., 400.).spans(vec![rune::Span::new(0, text.len()).mono()])
}

fn set_number(s: &mut Window, key: &'static str, value: f32) {
    match key {
        "view" => s.editor.set_zoom(Some(value / 100.)),
        "shadow" | "pad" | "radius" => finish::adjust(s, key, value),
        "step-number" => s.patch_mark(json!({"n":value as u32})),
        _ if s.editor.current().is_some() => s.patch_mark(json!({(key):value})),
        _ => s.editor.width = value,
    }
}

fn number_input(e: &Editor, k: Look, key: &'static str, title: &'static str, width: f32) -> Option<El> {
    let (active, field) = e.number.as_ref()?;
    if *active != key {
        return None;
    }
    Some(
        k.input(field, 13.)
            .key(format!("edit-{key}"))
            .label(title)
            .w(width)
            .align(rune::Align::Center)
            .spellcheck(false)
            .fill(k.mat)
            .on_edit_opt(move |s: &mut Window| s.editor.number.as_mut().filter(|(id, _)| *id == key).map(|(_, edit)| edit))
            .on_focus_change(move |s: &mut Window, focus, _| {
                if !focus && s.editor.number.as_ref().is_some_and(|(id, _)| *id == key) {
                    s.editor.number = None;
                }
            }),
    )
}

fn begin_number(e: &mut Editor, tx: &mut Tx, key: &'static str, text: &str) {
    let mut edit = TextEdit::new(text);
    edit.set_selection(0, edit.text.len());
    e.number = Some((key, edit));
    tx.focus_when_shown(format!("edit-{key}"), true)
}

pub(super) fn number(e: &Editor, k: Look, key: &'static str, title: &'static str, value: f32, min: f32, max: f32) -> El {
    let suffix = match key {
        "shadow" | "view" => "%",
        "zoom" => "×",
        _ => "",
    };
    let width = 58. * k.scale;
    let text = value.to_string();
    let precision = if value < 1000. {
        100.
    } else if value < 10000. {
        10.
    } else {
        1.
    };
    let display = format!("{}{suffix}", (value * precision).round() / precision);
    if let Some(input) = number_input(e, k, key, title, width) {
        let apply = move |s: &mut Window| {
            let Some((_, edit)) = &s.editor.number else { return false };
            let raw = edit.text.trim();
            let next = if key == "step-number" {
                raw.parse::<u32>().ok().map(|v| v as f32)
            } else {
                raw.strip_suffix(suffix).unwrap_or(raw).trim().replace(',', ".").parse::<f32>().ok()
            };
            let Some(next) = next.filter(|v| v.is_finite() && (min..=max).contains(v)) else {
                s.fail(if key == "step-number" {
                    format!("Enter a whole number from {min} to {max}.")
                } else {
                    format!("Enter a value from {min} to {max:.2}.")
                });
                return false;
            };
            s.editor.number = None;
            s.notice.clear();
            s.error = false;
            if next != value {
                set_number(s, key, next)
            }
            true
        };
        return input.on_key_preview(move |s: &mut Window, event, _| event.key == Key::Tab && !apply(s)).on_submit(move |s, tx| {
            if apply(s) {
                tx.focus_when_shown(format!("{key}-value"), true);
            }
        });
    }
    control(k, &format!("{key}-value"), &format!("{title} {display}"), move |s, tx| begin_number(&mut s.editor, tx, key, &text))
        .help(format!("Edit {title} · {display}"))
        .w(width)
        .h(k.field_height() - 4.)
        .fill(k.mat)
        .border(1., k.line)
        .child(measure(k, &display, k.ink).truncate().min_w(0.).a11y_hidden())
}

pub(super) fn stepper(e: &Editor, k: Look, key: &'static str, title: &'static str, value: f32, step: f32, max: f32) -> El {
    let named = matches!(key, "pad" | "radius" | "shadow" | "step-number");
    let min = match key {
        "zoom" | "size" => 0.01,
        "step-number" => e.style().map_or(0., |m| *step_range(field(m, "style")).start()),
        _ => 0.,
    };
    let adjust = |up: bool| {
        let id = if named { format!("{key}-{}", if up { "more" } else { "less" }) } else { (if up { "thicker" } else { "thinner" }).to_owned() };
        let floor = if named { min } else { 1. };
        let next = (value + if up { step } else { -step }).clamp(floor, max);
        let disabled = if up { value >= max } else { value <= floor };
        glyph(
            k,
            &id,
            &format!("{} {}", if up { "Increase" } else { "Decrease" }, title.to_lowercase()),
            if up { &PLUS } else { &MINUS },
            move |s, _| set_number(s, key, next),
        )
        .size(26., 28.)
        .disabled(disabled)
        .opacity(if disabled { 0.35 } else { 1. })
    };
    row()
        .key(format!("number-{key}"))
        .w_full()
        .center_y()
        .justify_between()
        .child(k.label(title, k.ink, 13., 400.))
        .child(row().gap(2.).center_y().child(adjust(false)).child(number(e, k, key, title, value, min, max)).child(adjust(true)))
}

fn step_range(style: &str) -> std::ops::RangeInclusive<f32> {
    match style {
        "roman" | "lower-roman" => 1.0..=3999.,
        "letters" | "lower-letters" => 1.0..=999999.,
        _ => 0.0..=999999.,
    }
}

fn step_style(m: &Value, k: Look) -> El {
    let mut choices =
        row().key("step-style").role("radiogroup").label("Number style").focus_group().focus_follows().tab_always(true).w_full().gap(4.);
    for (value, sample, title) in [
        ("decimal", "1", "Decimal numbers"),
        ("letters", "A", "Uppercase letters"),
        ("lower-letters", "a", "Lowercase letters"),
        ("roman", "IV", "Uppercase Roman numerals"),
        ("lower-roman", "iv", "Lowercase Roman numerals"),
    ] {
        let selected = m["style"].as_str().unwrap_or("decimal") == value;
        let disabled = !step_range(value).contains(&n(m, "n"));
        choices = choices.child(
            control(k, &format!("step-style-{value}"), title, move |s, _| {
                if !selected {
                    s.patch_mark(json!({"style":value}));
                }
            })
            .role("radio")
            .checked(selected)
            .focus_selected(selected)
            .disabled(disabled)
            .opacity(if disabled { 0.35 } else { 1. })
            .help(title)
            .w(0.)
            .min_w(0.)
            .grow(1.)
            .fill(if selected { k.focus.alpha(0.12) } else { k.mat })
            .child(k.label(sample, if selected { k.focus } else { k.ink }, 13., 500.).a11y_hidden()),
        );
    }
    choices
}

fn control_size(e: &Editor, k: Look, key: &'static str) -> El {
    let value = e
        .style()
        .map(|m| match key {
            "size" if !m["size"].is_number() => (n(m, "h") / 3.).ceil().max(8.),
            "zoom" if !m["zoom"].is_number() => 2.,
            _ => n(m, key),
        })
        .unwrap_or(e.width);
    let (title, step, limit) = match key {
        "size" => ("Size", 2., 8192.),
        "zoom" => ("Zoom", 1., 100.),
        _ => ("Width", 1., 32768.),
    };
    stepper(e, k, key, title, value, step, limit)
}

pub(super) fn swatch(k: Look, a: &str, b: &str) -> El {
    el().size(18., 18.).radius(3.).border(1., k.ink.alpha(0.22)).gradient(rune::hex(a).unwrap(), rune::hex(b).unwrap()).a11y_hidden()
}

fn toggle(k: Look, key: &'static str, title: &str, on: bool) -> El {
    let activate = move |s: &mut Window, _: &mut Tx| {
        let value = match key {
            "shape" => json!(if on { "rect" } else { "ellipse" }),
            "heads" => json!(if on { "end" } else { "both" }),
            _ => json!(!on),
        };
        s.patch_mark(json!({(key):value}))
    };
    control(k, &format!("style-{key}"), title, activate)
        .role("checkbox")
        .checked(on)
        .grow(1.)
        .fill(if on { k.focus.alpha(0.12) } else { k.mat })
        .child(k.label(title, k.ink, 12., 500.).a11y_hidden())
}

fn finish(m: &Value, k: Look) -> El {
    let tool = kind(m);
    let mut line = row().gap(4.).w_full();
    if matches!(tool, "text" | "callout") {
        return line.child(toggle(k, "bold", "Bold", m["bold"] == true)).child(toggle(k, "italic", "Italic", m["italic"] == true)).child(toggle(
            k,
            "outline",
            "Outline",
            m["outline"] == true || m["outline"].is_string(),
        ));
    }
    if tool == "spotlight" {
        return line.child(toggle(k, "shape", "Ellipse", m["shape"] == "ellipse"));
    }
    if matches!(tool, "rect" | "ellipse" | "triangle" | "polygon" | "star" | "freeform" | "arrow" | "line") {
        line = line.child(toggle(k, "dash", "Dash", m["dash"] == true || m["dash"].is_array()))
    }
    if tool == "arrow" {
        line = line.child(toggle(k, "heads", "Double", m["heads"] == "both"))
    }
    line.child(toggle(k, "shadow", "Shadow", m["shadow"] != false))
}

fn arrow_sample(value: &str, color: rune::Color) -> El {
    let width = if matches!(value, "classic" | "tapered") { 48. } else { 24. };
    let end = width - 2.;
    let shaft = if value == "tapered" {
        rune::Shape::new().fill([[2., 9.], [end - 7., 6.], [end - 7., 12.]], color)
    } else {
        let stop = if value == "open" { end } else { end - 7. };
        rune::Shape::new().stroke([[2., 9.], [stop, 9.]], 2., color)
    };
    let shape = match value {
        "open" => shaft.stroke([[end - 6., 3.], [end, 9.], [end - 6., 15.]], 2., color),
        "circle" => shaft.rounded_rect([end - 10., 4., 10., 10.], 5., color),
        "diamond" => shaft.fill([[end - 12., 9.], [end - 6., 3.], [end, 9.], [end - 6., 15.]], color),
        _ => shaft.fill([[end - 9., 3.], [end, 9.], [end - 9., 15.]], color),
    };
    rune::canvas(shape).size(width, 18.).a11y_hidden()
}

fn arrow_choices(m: &Value, k: Look, key: &'static str, choices: &[(&'static str, &str)]) -> El {
    let mut line = row().key(format!("arrow-{key}")).gap(4.).w_full();
    for &(value, title) in choices {
        let selected = m[key].as_str().unwrap_or(if key == "head" { "filled" } else { "tapered" }) == value;
        line = line.child(
            control(k, &format!("arrow-{value}"), title, move |s, _| s.patch_mark(json!({(key):value})))
                .a11y_selected(selected)
                .grow(1.)
                .min_w(0.)
                .fill(if selected { k.focus.alpha(0.12) } else { k.mat })
                .help(title.to_owned())
                .child(arrow_sample(value, if selected { k.focus } else { k.ink })),
        );
    }
    line
}

fn font_list(edit: &TextEdit, k: Look) -> El {
    let input = k.prompted(edit, "font-search", "Search fonts")
        .spellcheck(false)
        .on_edit_opt(|s: &mut Window| s.editor.font.as_mut());
    let mut body = col()
        .w_full()
        .gap(6.)
        .child(row().center_y().w_full().child(k.label("Font", k.ink, 15., 600.).grow(1.)).child(glyph(k, "close-fonts", "Done", &X, |s, tx| {
            s.editor.font = None;
            tx.blur()
        })))
        .child(k.field(row().w_full().center_y().child(input)));
    let query = edit.text.trim().to_lowercase();
    let mut found = false;
    for family in rune::text::installed_families() {
        let name = family.name();
        if !name.to_lowercase().contains(&query) {
            continue;
        }
        found = true;
        body = body.child(
            control(k, &format!("font-{}", name.to_lowercase().replace(' ', "-")), name, move |s, tx| {
                s.editor.font = None;
                tx.blur();
                s.patch_mark(json!({"font":name}));
            })
            .w_full()
            .justify_start()
            .help(name)
            .child(k.label(name, k.ink, 13., 400.).min_w(0.).truncate()),
        );
    }
    if !found {
        body = body.child(k.label("No fonts found", k.soft, 13., 400.))
    }
    body
}

#[derive(Default, Clone)]
pub(super) struct Review {
    places: Vec<Value>,
    step: usize,
}

impl Review {
    pub(super) fn read(reply: &Value) -> Self {
        Self { places: line::items(reply, "review").to_vec(), step: 0 }
    }

    pub(super) fn at_reply(&self, reply: &Value) -> Self {
        let mut review = Self::read(reply);
        let Some(current) = self.places.get(self.step) else { return review };
        review.step = self.step.min(review.places.len().saturating_sub(1));
        let [x, y, w, h] = bounds(current).rect();
        let mut best = 1. / 3.;
        for (index, place) in review.places.iter().enumerate() {
            if place["reason"] != current["reason"] {
                continue;
            }
            let [l, t, width, height] = bounds(place).rect();
            if [x, y, w, h] == [l, t, width, height] {
                review.step = index;
                break;
            }
            let overlap = ((x + w).min(l + width) - x.max(l)).max(0.) * ((y + h).min(t + height) - y.max(t)).max(0.);
            let score = overlap / (w * h + width * height - overlap).max(1.);
            if score > best {
                best = score;
                review.step = index;
            }
        }
        review
    }

    pub(super) fn redaction(&self, color: &str) -> Option<Value> {
        let place = self.places.get(self.step)?;
        if place["reason"] == "Incomplete reading" {
            return None;
        }
        Some(json!({"kind":"redact","color":color,"x":place["x"],"y":place["y"],"w":place["w"],"h":place["h"]}))
    }

    pub(super) fn after(&self, action: &Value, color: &str) -> Option<Self> {
        if action["ask"] != "edit.add" || self.redaction(color)? != action["mark"] {
            return None;
        }
        let mut remaining = self.clone();
        remaining.places.remove(self.step);
        if remaining.step == remaining.places.len() {
            remaining.step = 0;
        }
        Some(remaining)
    }
}

impl Editor {
    pub(super) fn start_review(&mut self, reply: &Value, remaining: Option<Review>) {
        let redacting = self.tool == "redact";
        self.select("");
        if let Some(remaining) = remaining {
            self.review = remaining.at_reply(reply);
        }
        if !self.review.places.is_empty() {
            if !redacting {
                self.color = "#000000".into();
            }
            self.tool = "redact";
            self.show_place();
        }
    }

    pub(super) fn show_place(&mut self) {
        let Some(place) = self.review.places.get(self.review.step) else { return };
        let [w, h] = self.viewport;
        if w <= 32. || h <= 32. {
            return;
        }
        self.coast = None;
        self.pan = [0.; 2];
        let f = Frame::new(self, w, h);
        let b = if place["reason"] == "Incomplete reading" { f.crop } else { bounds(place) };
        let [_, _, width, height] = Bounds(f.map(b.0), f.map(b.1)).rect();
        let fit = ((w - 32.) / width.max(1.)).min((h - 32.) / height.max(1.));
        if fit < 1. {
            self.zoom(fit);
        }
        let f = Frame::new(self, w, h);
        let [x, y] = f.map(b.center());
        self.pan = f.clamp_pan([w / 2. - x, h / 2. - y]);
    }

    fn step_place(&mut self, next: bool, tx: &mut Tx) {
        let count = self.review.places.len();
        if count > 1 {
            self.review.step = (self.review.step + if next { 1 } else { count - 1 }) % count;
            self.show_place();
            tx.instant();
        }
    }

    pub(super) fn pick_place(&mut self, at: Point, frame: Frame, tx: &mut Tx) {
        let hit = self.review.places.iter().enumerate().filter_map(|(index, place)| {
            let b = bounds(place);
            if place["reason"] == "Incomplete reading" || !b.contains(at, 3. / frame.scale) {
                return None;
            }
            let [_, _, w, h] = b.rect();
            Some((index, !b.contains(at, 0.), w * h))
        });
        if let Some((index, ..)) = hit.min_by(|a, b| a.1.cmp(&b.1).then_with(|| a.2.total_cmp(&b.2))) {
            self.review.step = index;
            tx.scroll_to_instant("inspector", 0., 0.);
            tx.instant();
        }
    }
}

pub(super) fn outlines(e: &Editor, frame: Frame, k: Look) -> rune::Shape {
    let mut shape = rune::Shape::new();
    if e.tool != "redact" || e.drag.is_some() {
        return shape;
    }
    for active in [false, true] {
        for (i, place) in e.review.places.iter().enumerate() {
            if (i == e.review.step) != active {
                continue;
            }
            let b = if place["reason"] == "Incomplete reading" { frame.crop } else { bounds(place) };
            let [x, y, w, h] = Bounds(frame.map(b.0), frame.map(b.1)).rect();
            let [a, b, c, d] = Bounds([x - 2., y - 2.], [x + w + 2., y + h + 2.]).corners();
            let line = [a, b, c, d, a];
            if active {
                shape = shape.stroke(line, 4.5, k.page).stroke(line, 2.5, k.danger);
            } else {
                shape = shape.stroke(line, 2.5, k.page.alpha(0.75)).stroke(line, 1., k.ink.alpha(0.75));
            }
        }
    }
    shape
}

fn private_places(e: &Editor, k: Look, body: El) -> El {
    let review = &e.review;
    let Some(place) = review.places.get(review.step) else { return body };
    let count = review.places.len();
    let title = format!("Check {} of {count}", review.step + 1);
    let mut header = row().w_full().center_y().child(k.label(&title, k.ink, 14., 600.).key("review-count").role("status").grow(1.));
    if count > 1 {
        header = header.child(glyph(k, "review-previous", "Previous place", &CHEVRONLEFT, |s, tx| s.editor.step_place(false, tx))).child(glyph(
            k,
            "review-next",
            "Next place",
            &CHEVRONRIGHT,
            |s, tx| s.editor.step_place(true, tx),
        ));
    }
    header = header.child(glyph(k, "review-done", "Finish review", &X, |s, _| s.edit(json!({"ask":"edit.finish-review"}))));
    let mut section = col()
        .key("private-review")
        .w_full()
        .gap(6.)
        .child(header)
        .child(k.label(field(place, "message"), k.danger, 13., 500.).key("review-reason").role("status").wrap().w_full());
    if place["reason"] != "Incomplete reading" {
        section = section.child(
            button(k, "redact-place", "Redact this place", true, |s, _| {
                if s.pending == 0
                    && let Some(mark) = s.editor.review.redaction(&s.editor.color)
                {
                    s.edit(json!({"ask":"edit.add","mark":mark}))
                }
            })
            .w_full(),
        );
    }
    body.child(section)
}

fn has_color(tool: &str) -> bool {
    matches!(
        tool,
        "arrow"
            | "line"
            | "rect"
            | "ellipse"
            | "triangle"
            | "polygon"
            | "star"
            | "freeform"
            | "pen"
            | "marker"
            | "text"
            | "callout"
            | "step"
            | "cursor"
            | "redact"
    )
}

fn layer_actions(e: &Editor, k: Look) -> El {
    let mut actions = row().key("layer-actions").w_full().justify_between();
    for (id, label, art, enabled) in [
        ("raise", "Move up", &CHEVRONUP, e.can_order(true)),
        ("lower", "Move down", &CHEVRONDOWN, e.can_order(false)),
        ("lock", "Lock", &LOCKOPEN, true),
        ("duplicate", "Duplicate", &COPY, true),
        ("remove", "Remove", &TRASH2, true),
    ] {
        actions = actions.child(
            glyph(k, id, label, art, move |s, tx| s.editor_action(id, tx)).help(e.palette.help(id, label)).disabled(!enabled).opacity(if enabled {
                1.
            } else {
                0.35
            }),
        );
    }
    actions
}

fn alignments(e: &Editor, k: Look) -> El {
    let mut controls = col().key("align-marks").w_full().gap(2.);
    let turns = e.turns as usize;
    let axes = [
        [
            ("left", "Align left edges", &ALIGN_LEFT, ["left", "bottom", "right", "top"][turns]),
            ("center-x", "Align horizontal centers", &ALIGN_CENTER_X, ["center-x", "center-y"][turns % 2]),
            ("right", "Align right edges", &ALIGN_RIGHT, ["right", "top", "left", "bottom"][turns]),
            ("space-x", "Space centers evenly across", &SPACE_X, ["space-x", "space-y"][turns % 2]),
        ],
        [
            ("top", "Align top edges", &ALIGN_TOP, ["top", "left", "bottom", "right"][turns]),
            ("center-y", "Align vertical centers", &ALIGN_CENTER_Y, ["center-y", "center-x"][turns % 2]),
            ("bottom", "Align bottom edges", &ALIGN_BOTTOM, ["bottom", "right", "top", "left"][turns]),
            ("space-y", "Space centers evenly down", &SPACE_Y, ["space-y", "space-x"][turns % 2]),
        ],
    ];
    for axis in axes {
        let mut bar = row().w_full().justify_between();
        for (key, name, icon, mode) in axis {
            let enabled = !key.starts_with("space-") || e.others.len() >= 2;
            bar = bar.child(
                glyph(k, &format!("align-{key}"), name, icon, move |s, _| {
                    if s.editor.multiple() {
                        s.edit(s.editor.for_selection(json!({"ask":"edit.align","alignment":mode})));
                    }
                })
                .disabled(!enabled)
                .opacity(if enabled { 1. } else { 0.35 }),
            );
        }
        controls = controls.child(bar);
    }
    controls
}

fn options(e: &Editor, k: Look) -> El {
    if e.multiple() {
        let title = format!("{} selected", e.others.len() + 1);
        let mut group =
            col().key("selection-options").w_full().gap(8.).child(k.label(&title, k.ink, 15., 600.).key("selection-count").role("heading"));
        if e.members().all(|m| has_color(kind(m))) {
            group = group.child(colors(e, k));
        }
        if e.members().all(|m| kind(m) != "cut") {
            group = group.child(alignments(e, k));
        }
        return group.child(layer_actions(e, k));
    }
    let mark = e.current();
    let tool = mark.map(kind).unwrap_or(e.tool);
    let title = TOOLS.iter().find(|t| t.0 == tool).map_or(tool, |t| t.1);
    let mut box_ = col().w_full().gap(8.).child(k.label(title, k.ink, 15., 600.).role("heading"));
    if matches!(tool, "blur" | "pixelate") && e.weak_filters.contains(&format!("{title} {}", e.selected)) {
        box_ = box_.child(
            k.label(&format!("{title} may leave text readable. Use Redact for private words."), k.danger, 13., 500.)
                .key("weak-filter-warning")
                .role("status")
                .wrap()
                .w_full(),
        );
    }
    if mark.is_some_and(|m| m["locked"] == true) {
        return box_.child(button(k, "lock", "Unlock layer", false, |s, _| s.patch_mark(json!({"locked":false}))));
    }
    if tool == "words" {
        let words = e.selection();
        if !words.is_empty() {
            box_ = box_.child(k.label(&words, k.ink, 13., 400.).wrap().w_full());
        }
        return box_;
    }
    if tool == "cut" {
        if mark.is_none() {
            let mut axes = row().key("cut-axis").w_full().gap(4.);
            for (columns, title) in [(false, "Rows"), (true, "Columns")] {
                axes = axes.child(
                    button(k, &format!("cut-{}", title.to_lowercase()), title, e.cut_columns == columns, move |s, _| s.editor.cut_columns = columns)
                        .w(0.)
                        .grow(1.)
                        .a11y_selected(e.cut_columns == columns),
                )
            }
            box_ = box_.child(axes)
        }
        let edge = mark.map(|m| m["edge"].as_str().unwrap_or("straight")).unwrap_or(e.cut_edge);
        for pair in [[("straight", "Straight"), ("torn", "Torn")], [("waved", "Waved"), ("sawtooth", "Sawtooth")]] {
            let mut edges = row().key(format!("edges-{}", pair[0].0)).w_full().gap(4.);
            for (id, title) in pair {
                edges = edges.child(
                    control(k, &format!("edge-{id}"), title, move |s, _| {
                        if s.editor.current().is_some() { s.patch_mark(json!({"edge":id})) } else { s.editor.cut_edge = id }
                    })
                    .w(0.)
                    .grow(1.)
                    .a11y_selected(edge == id)
                    .fill(if edge == id { k.focus.alpha(0.14) } else { k.mat })
                    .child(k.label(title, k.ink, 12., 500.)),
                );
            }
            box_ = box_.child(edges);
        }
    }
    if tool == "redact" && mark.is_none() {
        box_ = private_places(e, k, box_);
        box_ = box_.child(button(k, "redact-private", "Redact private words", false, |s, tx| {
            tx.scroll_to_instant("inspector", 0., 0.);
            s.edit(json!({"ask":"edit.add","mark":{"kind":"redact","color":s.editor.color,"on":{"pattern":"private"}}}))
        }))
    }
    if tool == "crop" {
        let mut shapes = col().key("crop-shapes").w_full().gap(2.);
        for (kind, label, icon) in [("rectangle", "Rectangle", &RECT), ("ellipse", "Ellipse", &ELLIPSE), ("freehand", "Freehand", &FREEFORM)] {
            let chosen = e.crop_shape == kind;
            shapes = shapes.child(
                control(k, &format!("crop-{kind}"), label, move |s, tx| {
                    s.editor.cancel_drag();
                    s.editor.crop_shape = kind;
                    if tx.by_keys() {
                        tx.focus_when_shown("canvas", true);
                    }
                })
                .a11y_selected(chosen)
                .w_full()
                .justify_start()
                .gap(8.)
                .px(8.)
                .fill(if chosen { k.focus.alpha(0.14) } else { k.mat })
                .child(ui::art(k, icon, 16., chosen))
                .child(k.label(label, k.ink, 13., 500.).grow(1.).min_w(0.).truncate())
                .child(rune::icon(&CHECK, 14.).color(k.focus).opacity(if chosen { 1. } else { 0. }).a11y_hidden()),
            );
        }
        box_ = box_.child(shapes);
        if e.doc["crop"].is_object() {
            box_ = box_.child(button(k, "uncrop", "Remove crop", false, |s, _| s.edit(json!({"ask":"edit.crop","crop":null}))))
        }
    }
    if has_color(tool) {
        box_ = box_.child(colors(e, k))
    }
    if matches!(tool, "arrow" | "line" | "rect" | "ellipse" | "triangle" | "polygon" | "star" | "freeform" | "pen" | "marker") {
        box_ = box_.child(control_size(e, k, "width"))
    }
    if let Some(m) = mark {
        if tool == "step" {
            let step = e.style().unwrap_or(m);
            let max = *step_range(field(step, "style")).end();
            box_ = box_.child(stepper(e, k, "step-number", "Number", n(step, "n"), 1., max)).child(step_style(step, k));
        }
        if m["size"].is_number() || tool == "pixelate" {
            box_ = box_.child(control_size(e, k, "size"))
        }
        if tool == "magnify" {
            box_ = box_.child(control_size(e, k, "zoom"))
        }
        if matches!(
            tool,
            "arrow"
                | "line"
                | "rect"
                | "ellipse"
                | "triangle"
                | "polygon"
                | "star"
                | "freeform"
                | "step"
                | "cursor"
                | "spotlight"
                | "text"
                | "callout"
        ) {
            box_ = box_.child(finish(m, k).key("mark-style"));
        }
        if tool == "arrow" {
            box_ = box_.child(arrow_choices(m, k, "style", &[("tapered", "Tapered"), ("classic", "Classic")])).child(arrow_choices(
                m,
                k,
                "head",
                &[("filled", "Filled"), ("open", "Open"), ("circle", "Circle"), ("diamond", "Diamond")],
            ));
        }
        if matches!(tool, "text" | "callout") {
            let name = m["font"].as_str().unwrap_or("System font");
            box_ = box_.child(
                control(k, "fonts", "Font", |s, tx| {
                    s.editor.font = Some(TextEdit::new(""));
                    tx.focus_when_shown("font-search", true)
                })
                .w_full()
                .fill(k.mat)
                .justify_between()
                .px(8.)
                .help(name.to_owned())
                .child(k.label(name, k.ink, 13., 400.).truncate().min_w(0.))
                .child(rune::icon(&CHEVRONDOWN, 13.).color(k.soft)),
            );
        }
        if matches!(tool, "emoji" | "text" | "callout") {
            let text = field(m, "text").to_owned();
            box_ = box_.child(button(k, "change-text", "Edit text", false, move |s, tx| s.editor.edit_field("text", None, &text, tx)))
        }
        box_ = box_.child(layer_actions(e, k))
    }
    box_
}

const VIRTUAL_THRESHOLD: usize = 80;

pub(super) fn reveal(e: &Editor, tx: &mut Tx) {
    tx.scroll_into_view(if e.marks().len() > VIRTUAL_THRESHOLD { format!("layer-rows/{}", e.selected) } else { format!("row-{}", e.selected) });
}

fn layer_count(e: &Editor, k: Look) -> El {
    let count = e.marks().len();
    let label = measure(k, &count.to_string(), k.soft);
    if count < 2 {
        return label;
    }
    if let Some(input) = number_input(e, k, "layer", "Layer ID", 88. * k.scale) {
        return input.placeholder("Layer ID", k.soft).on_submit(|s: &mut Window, tx| {
            let Some((_, field)) = &s.editor.number else { return };
            let ids = field.text.split(',').map(|raw| format!("m{}", raw.trim().trim_start_matches('m'))).collect::<Vec<_>>();
            let available =
                s.editor.marks().iter().filter(|m| ids.len() == 1 || Editor::editable(m)).map(|m| line::field(m, "id")).collect::<HashSet<_>>();
            if ids.iter().any(|id| !available.contains(id.as_str())) {
                return s.fail(if ids.len() == 1 { "Enter an existing layer ID." } else { "Choose visible, unlocked layers." }.into());
            }
            if !s.finish_text() {
                return;
            }
            tx.blur();
            s.editor.select_marks(ids);
            tx.scroll_to_instant("inspector", 0., 0.);
            reveal(&s.editor, tx);
        });
    }
    control(k, "go-to-layer", &format!("{count} layers, go to layer"), |s, tx| {
        begin_number(&mut s.editor, tx, "layer", "");
    })
    .help("Go to a layer or select several IDs separated by commas")
    .min_w(32.)
    .h(24.)
    .justify_end()
    .child(label.a11y_hidden())
}

pub fn view(e: &Editor, cache: Option<&ImageCache>, k: Look, pane: f32, height: f32) -> El {
    if let Some(panel) = tools::inspector(e, k, pane) {
        return panel;
    }
    let mut body = col()
        .key("inspector")
        .shrink()
        .scroll(rune::ScrollSpec::default())
        .scroll_edge_fade(10.)
        .w(pane)
        .min_w(pane)
        .max_w(pane)
        .pl(16.)
        .pr(24.)
        .pt(6.)
        .pb(10.)
        .gap(10.);
    if let Some(edit) = &e.font {
        return body.grow(1.).child(font_list(edit, k));
    }
    if e.removed && e.undo {
        body = body.child(ui::undo(k, "undo-remove", |s, tx| {
            tx.focus_when_shown("redo", true);
            s.edit(json!({"ask":"edit.undo"}))
        }));
    }
    if let Some(input) = &e.input {
        body = body.child(form(e, cache, k, input, input.draft.as_ref().or_else(|| e.current()).is_some_and(|m| kind(m) == "emoji")))
    } else if e.current().is_some() || e.tool != "select" {
        body = body.child(options(e, k).key("mark-options"))
    } else {
        body = body.child(finish::view(e, k).key("picture-options"))
    }
    let count = e.marks().len();
    let head = row().w_full().center_y().justify_between().child(k.label("Layers", k.ink, 14., 600.).role("heading")).child(layer_count(e, k));
    let mut list = ui::scroll("layer-list").w_full().gap(2.).pb(8.);
    if count > VIRTUAL_THRESHOLD {
        let h = k.field_height();
        list = list.child(
            col()
                .w_full()
                .key("layer-rows")
                .growth(rune::GrowthSpec::default())
                .virtual_rows(
                    count + 1,
                    h,
                    |s: &Window, i| std::borrow::Cow::Borrowed(s.editor.marks().iter().rev().nth(i).map_or("original", |m| field(m, "id"))),
                    move |s: &Window, i| {
                        let row = s.editor.marks().iter().rev().nth(i).map_or_else(|| original(k), |m| layer(&s.editor, k, m));
                        col().w_full().h(h).child(row)
                    },
                )
                .virtual_rows_version((e.revision, count, h.to_bits()))
                .virtual_overscan(0.25, 0.1),
        );
    } else {
        for mark in e.marks().iter().rev() {
            list = list.child(layer(e, k, mark));
        }
        list = list.child(original(k));
    }
    let layers = col().key("layers").w_full().grow(1.).min_h(0.).gap(6.).pl(16.).pr(24.).child(head).child(list);
    let reserve = if count == 0 { 74. } else { 114. };
    col().w(pane).min_w(pane).max_w(pane).h(height).gap(6.).child(body.max_h((height - reserve).max(90.))).child(layers)
}

fn original(k: Look) -> El {
    control(k, "original", "Original", |s, tx| {
        if !s.finish_text() {
            return;
        }
        tx.blur();
        tx.scroll_to_instant("inspector", 0., 0.);
        s.editor.select("")
    })
    .w_full()
    .justify_start()
    .gap(6.)
    .pl(6.)
    .child(ui::art(k, &IMAGE, 16., false))
    .child(k.label("Original", k.soft, 13., 400.))
}

fn layer(e: &Editor, k: Look, m: &Value) -> El {
    let id = field(m, "id");
    let Some(&(_, name, art)) = TOOLS.iter().find(|t| t.0 == kind(m)) else { return el() };
    let hidden = m["hidden"] == true;
    let locked = m["locked"] == true;
    let on = e.includes(id);
    let step = kind(m) == "step";
    let title = if step { format!("{name} {}", e.step_label(m)) } else { caption(&e.label_text(m).unwrap_or(name).replace(['\n', '\r'], " ")) };
    let select = id.to_owned();
    let show = select.clone();
    let label = if step { format!("{title} {id}") } else { format!("{name} {id}") };
    let mut item = control(k, &format!("layer-{id}"), &label, move |s, tx| {
        if !s.finish_text() {
            return;
        }
        tx.blur();
        tx.scroll_to_instant("inspector", 0., 0.);
        s.editor.pick_layer(&select, tx.mods().shift, tx.mods().cmd);
        if !s.editor.selected.is_empty() {
            reveal(&s.editor, tx);
        }
    })
    .help(if step || title == name { label } else { format!("{label} · {title}") })
    .a11y_selected(on)
    .grow(1.)
    .min_w(0.)
    .px(6.)
    .gap(6.)
    .justify_start()
    .child(ui::art(k, art, 16., on).opacity(if hidden { 0.4 } else { 1. }))
    .child(k.label(&title, if hidden { k.soft } else { k.ink }, 13., if on { 500. } else { 400. }).truncate().min_w(0.).grow(1.).a11y_hidden());
    if locked {
        item = item.child(rune::icon(&LOCK, 12.).color(k.soft).label("Locked"));
    }
    item = item.child(measure(k, id, if on { k.ink } else { k.soft }).shrink_by(0.));
    let action = if hidden { "Show" } else { "Hide" };
    let eye = glyph(k, &format!("visible-{id}"), &format!("{action} layer {id}"), if hidden { &EYEOFF } else { &EYE }, move |s, _| {
        s.edit(json!({"ask":"edit.set","mark_id":show,"mark":{"hidden":!hidden}}))
    })
    .disabled(locked)
    .opacity(if locked { 0.35 } else { 1. });
    row()
        .key(format!("row-{id}"))
        .w_full()
        .center_y()
        .radius(6.)
        .fill(if on { k.focus.alpha(0.12) } else { rune::Color::TRANSPARENT })
        .child(item)
        .child(eye)
}
