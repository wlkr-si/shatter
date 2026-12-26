use super::*;
use rune::el;

fn form(e: &Editor, cache: Option<&ImageCache>, k: Look, input: &Field, emoji: bool) -> El {
    let (title, hint, verb) = match input.key {
        "text" if emoji => ("Emoji", "Emoji", "Place"),
        "path" => ("Picture", "Picture path", "Place"),
        "out" => ("Export", "File path", "Export"),
        _ => ("Text", "Text", "Apply"),
    };
    let text_input = k
        .input(&input.edit, 13.)
        .key(format!("edit-{}", input.key))
        .label(hint)
        .w_full()
        .spellcheck(false)
        .placeholder(hint, k.soft)
        .on_edit_opt(|s: &mut Window| s.editor.input.as_mut().map(|f| &mut f.edit))
        .on_submit(|s: &mut Window, tx| s.submit(tx));
    let mut body = col().w_full().gap(10.).key(format!("form-{}", input.key)).panel(k, 1., 0.).child(k.label(title, k.ink, 14., 600.));
    if emoji {
        let mut choices = row().gap(2.);
        for (i, text) in ["👍", "👀", "✅", "🔥", "⚠️"].into_iter().enumerate() {
            choices = choices.child(
                control(k, &format!("emoji-{i}"), text, move |s, tx| {
                    if let Some(f) = &mut s.editor.input {
                        f.edit = TextEdit::new(text);
                        s.submit(tx)
                    }
                })
                .w(30.)
                .child(k.label(text, k.ink, 18., 400.)),
            )
        }
        body = body.child(choices)
    }
    if input.key == "path" && !e.stickers.is_empty() {
        body = body.child(k.label("Stickers", k.soft, 12., 500.));
        for line in e.stickers.chunks(2) {
            let mut choices = row().gap(4.).w_full();
            for item in line {
                let name = field(item, "name");
                let path = field(item, "path").to_owned();
                let thumb = cache.map(|c| c.file_scaled(std::path::Path::new(&path), 50., 2.));
                let image = el().size(34., 32.);
                let image = if let Some(thumb) = thumb { image.pixels_fit(thumb.pixels(), rune::SurfaceFit::Fit) } else { image };
                choices = choices.child(
                    control(k, &format!("sticker-{name}"), name, move |s, tx| {
                        if let Some(input) = &mut s.editor.input {
                            input.edit = TextEdit::new(path.clone());
                            s.submit(tx);
                        }
                    })
                    .grow(1.)
                    .min_w(0.)
                    .help(name.to_owned())
                    .child(col().center().gap(3.).min_w(0.).child(image).child(k.label(name, k.ink, 11., 400.).truncate().min_w(0.))),
                );
            }
            body = body.child(choices);
        }
    }
    if input.key == "out" {
        for line in e.export_formats.chunks(3) {
            let mut choices = row().gap(4.);
            for format in line {
                let value = format.clone();
                let name = ui::format_name(format);
                let selected = e.export_format == *format;
                choices = choices.child(
                    control(k, &format!("export-{format}"), &name, move |s, _| {
                        s.editor.export_format = if s.editor.export_format == value { String::new() } else { value.clone() };
                    })
                    .a11y_selected(selected)
                    .grow(1.)
                    .min_w(0.)
                    .child(k.label(&name, if selected { k.focus } else { k.ink }, 12., 500.)),
                );
            }
            body = body.child(choices);
        }
    }
    let body = body
        .w_full()
        .child(row().fill(k.mat).border(1., k.line).w_full().h(k.field_height()).px(8.).center_y().radius(6.).child(text_input))
        .child(row().gap(6.).child(button(k, "apply", verb, true, |s, tx| s.submit(tx))).child(button(k, "cancel", "Cancel", false, |s, tx| {
            tx.blur();
            s.editor.input = None
        })));
    if input.key == "path" && !input.edit.text.trim().is_empty() {
        body.child(button(k, "save-sticker", "Save sticker", false, |s, tx| s.save_sticker(tx)))
    } else {
        body
    }
}

fn colors(e: &Editor, k: Look) -> El {
    let active = e.style().map(|m| field(m, "color")).unwrap_or(&e.color);
    let mut bar = row().w_full().gap(2.);
    for (name, value) in [
        ("Red", "#FF3B30"),
        ("Amber", "#FF9500"),
        ("Yellow", "#FFE600"),
        ("Green", "#12C464"),
        ("Blue", "#007AFF"),
        ("Black", "#000000"),
        ("White", "#FFFFFF"),
    ] {
        let on = active.eq_ignore_ascii_case(value);
        bar = bar.child(
            control(k, &format!("color-{}", name.to_lowercase()), name, move |s, _| {
                if s.editor.current().is_some() { s.patch_mark(json!({"color":value})) } else { s.editor.color = value.into() }
            })
            .help(name)
            .min_w(19.)
            .max_w(24.)
            .grow(1.)
            .h(24.)
            .radius(11.)
            .a11y_selected(on)
            .border(1.5, if on { k.ink } else { rune::Color::TRANSPARENT })
            .child(el().size(15., 15.).radius(8.).fill(rune::hex(value).unwrap()).border(1., k.ink.alpha(0.45))),
        );
    }
    bar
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
    let title = match key {
        "size" => "Size",
        "zoom" => "Zoom",
        _ => "Width",
    };
    let limit = if key == "zoom" { 100. } else { 512. };
    let adjust = move |up: bool| {
        move |s: &mut Window, _: &mut Tx| {
            let step = if key == "size" { 2. } else { 1. };
            let next = (value + if up { step } else { -step }).clamp(1., limit);
            if s.editor.current().is_some() { s.patch_mark(json!({(key):next})) } else { s.editor.width = next }
        }
    };
    row().w_full().center_y().justify_between().child(k.label(title, k.soft, 13., 400.)).child(
        row()
            .center_y()
            .child(glyph(k, "thinner", "Decrease", &MINUS, adjust(false)))
            .child(k.label(&format!("{value:.0}"), k.ink, 13., 500.))
            .child(glyph(k, "thicker", "Increase", &PLUS, adjust(true))),
    )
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
        .child(k.label(title, if on { k.focus } else { k.ink }, 12., 500.).a11y_hidden())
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
    let mut line = row().gap(4.).w_full();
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
    let input = k
        .input(edit, 13.)
        .key("font-search")
        .label("Search fonts")
        .placeholder("Search fonts", k.soft)
        .w_full()
        .spellcheck(false)
        .on_edit_opt(|s: &mut Window| s.editor.font.as_mut());
    let mut body = col()
        .w_full()
        .gap(6.)
        .child(row().center_y().w_full().child(k.label("Font", k.ink, 15., 600.).grow(1.)).child(glyph(k, "close-fonts", "Done", &X, |s, tx| {
            s.editor.font = None;
            tx.blur()
        })))
        .child(row().fill(k.mat).border(1., k.line).w_full().h(k.field_height()).px(8.).center_y().radius(6.).child(input));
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

fn options(e: &Editor, k: Look) -> El {
    let mark = e.current();
    let tool = mark.map(kind).unwrap_or(e.tool);
    let title = TOOLS.iter().find(|t| t.0 == tool).map_or(tool, |t| t.1);
    let mut box_ = col().w_full().gap(12.).child(k.label(title, k.ink, 15., 600.).role("heading"));
    if tool == "words" {
        let words = e.selection();
        if !words.is_empty() {
            box_ = box_.child(k.label(&words, k.ink, 13., 400.).wrap().w_full()).child(button(k, "copy-words", "Copy", false, |s, _| s.copy_words()));
        }
        return box_;
    }
    if tool == "cut" {
        if mark.is_none() {
            let mut axes = row().gap(4.);
            for (columns, title) in [(false, "Rows"), (true, "Columns")] {
                axes = axes.child(button(k, &format!("cut-{}", title.to_lowercase()), title, e.cut_columns == columns, move |s, _| {
                    s.editor.cut_columns = columns
                }))
            }
            box_ = box_.child(axes)
        }
        let edge = mark.map(|m| m["edge"].as_str().unwrap_or("straight")).unwrap_or(e.cut_edge);
        let mut edges = row().gap(3.);
        for (id, name) in [("straight", "Straight"), ("torn", "Torn"), ("waved", "Waved")] {
            edges = edges.child(
                button(k, &format!("edge-{id}"), name, edge == id, move |s, _| {
                    if s.editor.current().is_some() { s.patch_mark(json!({"edge":id})) } else { s.editor.cut_edge = id }
                })
                .px(4.),
            )
        }
        box_ = box_.child(edges).child(button(k, "edge-sawtooth", "Sawtooth", edge == "sawtooth", |s, _| {
            if s.editor.current().is_some() { s.patch_mark(json!({"edge":"sawtooth"})) } else { s.editor.cut_edge = "sawtooth" }
        }));
    }
    if tool == "crop" && e.doc["crop"].is_object() {
        box_ = box_.child(button(k, "uncrop", "Remove crop", false, |s, _| s.edit(json!({"ask":"edit.crop","crop":null}))))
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
            | "pen"
            | "marker"
            | "text"
            | "callout"
            | "step"
            | "cursor"
            | "redact"
    ) {
        box_ = box_.child(colors(e, k))
    }
    if matches!(tool, "arrow" | "line" | "rect" | "ellipse" | "triangle" | "polygon" | "star" | "freeform" | "pen" | "marker") {
        box_ = box_.child(control_size(e, k, "width"))
    }
    if let Some(m) = mark {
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
            box_ = box_.child(finish(m, k));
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
                .child(k.label(name, k.ink, 13., 400.).truncate().min_w(0.))
                .child(rune::icon(&CHEVRONDOWN, 13.).color(k.soft)),
            );
        }
        if matches!(tool, "emoji" | "text" | "callout") {
            let text = field(m, "text").to_owned();
            box_ = box_.child(button(k, "change-text", "Edit text", false, move |s, tx| s.editor.edit_field("text", None, &text, tx)))
        }
        let locked = m["locked"] == true;
        let actions = row()
            .gap(4.)
            .child(glyph(k, "raise", "Move up", &CHEVRONUP, |s, _| s.edit(json!({"ask":"edit.order","mark_id":s.editor.selected,"index":"up"}))))
            .child(glyph(k, "lower", "Move down", &CHEVRONDOWN, |s, _| {
                s.edit(json!({"ask":"edit.order","mark_id":s.editor.selected,"index":"down"}))
            }))
            .child(glyph(k, "lock", if locked { "Unlock" } else { "Lock" }, if locked { &LOCK } else { &LOCKOPEN }, move |s, _| {
                s.patch_mark(json!({"locked":!locked}))
            }))
            .child(
                glyph(k, "duplicate", "Duplicate", &COPY, |s, _| s.edit(json!({"ask":"edit.duplicate","mark_id":s.editor.selected})))
                    .help(e.palette.help("duplicate", "Duplicate")),
            )
            .child(glyph(k, "remove", "Remove", &TRASH2, |s, _| s.edit(json!({"ask":"edit.remove","mark_id":s.editor.selected}))));
        box_ = box_.child(actions)
    }
    box_
}

pub fn view(e: &Editor, cache: Option<&ImageCache>, k: Look, pane: f32) -> El {
    if let Some(panel) = tools::inspector(e, k, pane) {
        return panel;
    }
    let mut body = ui::scroll("inspector").w(pane).min_w(pane).max_w(pane).pl(16.).pr(24.).pt(12.).pb(16.).gap(24.);
    if let Some(edit) = &e.font {
        return body.child(font_list(edit, k));
    }
    if e.removed && e.undo {
        body = body.child(ui::undo(k, "undo-remove", |s, _| s.edit(json!({"ask":"edit.undo"}))));
    }
    if let Some(input) = &e.input {
        body = body.child(form(e, cache, k, input, input.draft.as_ref().or_else(|| e.current()).is_some_and(|m| kind(m) == "emoji")))
    } else if e.current().is_some() || e.tool != "select" {
        body = body.child(options(e, k).key("mark-options"))
    } else {
        body = body.child(finish::view(e, k).key("picture-options"))
    }
    let mut stack = col().key("layers").gap(4.).w_full().child(
        row().w_full().center_y().justify_between().child(k.label("Layers", k.ink, 14., 600.).role("heading")).child(k.label(
            &e.marks().len().to_string(),
            k.soft,
            12.,
            400.,
        )),
    );
    for m in e.marks().iter().rev() {
        let id = field(m, "id").to_owned();
        let tool = kind(m);
        let Some((_, name, art)) = TOOLS.iter().find(|t| t.0 == tool) else { continue };
        let hidden = m["hidden"] == true;
        let on = e.selected == id;
        let title = if m["text"].is_string() { field(m, "text") } else { name };
        let select = id.clone();
        let show = id.clone();
        let item = control(k, &format!("layer-{id}"), &format!("{name} {id}"), move |s, tx| {
            tx.blur();
            s.editor.select(&select)
        })
        .a11y_selected(on)
        .grow(1.)
        .min_w(0.)
        .pl(6.)
        .gap(6.)
        .justify_start()
        .child(rune::icon(*art, 14.).color(if on { k.focus } else { k.soft }).a11y_hidden())
        .child(k.label(title, k.ink, 13., 400.).truncate().min_w(0.).a11y_hidden());
        let eye =
            glyph(k, &format!("visible-{id}"), if hidden { "Show layer" } else { "Hide layer" }, if hidden { &EYEOFF } else { &EYE }, move |s, _| {
                s.edit(json!({"ask":"edit.set","mark_id":show,"mark":{"hidden":!hidden}}))
            });
        stack = stack.child(
            row()
                .key(format!("row-{id}"))
                .w_full()
                .center_y()
                .radius(6.)
                .fill(if on { k.ink.alpha(0.07) } else { rune::Color::TRANSPARENT })
                .child(item)
                .child(eye),
        );
    }
    body.child(
        stack.child(
            control(k, "original", "Original", |s, _| s.editor.select(""))
                .w_full()
                .justify_start()
                .gap(6.)
                .pl(6.)
                .child(rune::icon(&IMAGE, 14.).color(k.soft))
                .child(k.label("Original", k.soft, 13., 400.)),
        ),
    )
}
