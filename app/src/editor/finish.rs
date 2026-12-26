use super::*;

pub(super) struct Finish {
    pub catalog: Vec<Value>,
    pub presets: Vec<Value>,
    page: &'static str,
    group: String,
    query: TextEdit,
    name: TextEdit,
    preset_query: TextEdit,
    preset_sort: &'static str,
    preset_rename: Option<String>,
    selected: Option<usize>,
    field: Option<(String, TextEdit)>,
    picture: Option<TextEdit>,
}
impl Default for Finish {
    fn default() -> Self {
        Self {
            catalog: vec![],
            presets: vec![],
            page: "Backdrop",
            group: String::new(),
            query: TextEdit::new(""),
            name: TextEdit::new(""),
            preset_query: TextEdit::new(""),
            preset_sort: "name",
            preset_rename: None,
            selected: None,
            field: None,
            picture: None,
        }
    }
}
fn background(e: &Editor) -> Value {
    if e.doc["backdrop"].is_object() {
        e.doc["backdrop"].clone()
    } else {
        json!({"kind":"solid","color":"#E6E8EB","pad":64,"radius":12,"shadow":0.4})
    }
}
fn set_background(s: &mut Window, back: Value) {
    let mut doc = s.editor.doc.clone();
    if back.is_null() {
        if let Some(map) = doc.as_object_mut() {
            map.remove("backdrop");
        }
    } else {
        doc["backdrop"] = back
    }
    s.edit(json!({"ask":"edit.apply","edit":doc}))
}
fn set_effects(s: &mut Window, effects: Vec<Value>) {
    let mut doc = s.editor.doc.clone();
    doc["effects"] = json!(effects);
    s.editor.finish.field = None;
    s.edit(json!({"ask":"edit.apply","edit":doc}))
}
fn add_picture(s: &mut Window, path: &str) {
    let mut doc = s.editor.doc.clone();
    let bg = background(&s.editor);
    let mut effects = rows(&doc, "effects");
    effects.push(json!({"kind":"rounded-corners","radius":bg["radius"].as_f64().unwrap_or(12.)}));
    effects.push(json!({"kind":"canvas","pad":bg["pad"].as_u64().unwrap_or(64),"color":"#00000000"}));
    let opacity = bg["shadow"].as_f64().unwrap_or(0.4);
    if opacity > 0. {
        effects.push(json!({"kind":"shadow","color":format!("#000000{:02X}",(opacity*255.) as u8),"x":0,"y":6}));
    }
    effects.push(json!({"kind":"background-image","path":path,"opacity":1}));
    doc["effects"] = json!(effects);
    doc.as_object_mut().unwrap().remove("backdrop");
    s.editor.finish.picture = None;
    s.editor.finish.page = "Effects";
    s.edit(json!({"ask":"edit.apply","edit":doc}))
}
pub(super) fn adjust(s: &mut Window, key: &str, value: f32) {
    let mut bg = background(&s.editor);
    bg[key] = if key == "shadow" {
        json!(value as f64 / 100.)
    } else if value.fract() == 0. {
        json!(value as u64)
    } else {
        json!(value)
    };
    set_background(s, bg)
}

fn backdrop(e: &Editor, k: Look) -> El {
    let bg = background(e);
    let mut swatches = row().w_full().justify_between();
    for (title, a, b) in [
        ("Mist", "#E6E8EB", "#E6E8EB"),
        ("Ink", "#202328", "#202328"),
        ("Sand", "#EBCBA3", "#EBCBA3"),
        ("Lagoon", "#BFF8CA", "#378EAE"),
        ("Dusk", "#FAC5A6", "#7963BE"),
        ("Slate", "#555F78", "#161827"),
    ] {
        let active = e.doc["backdrop"]["color"] == a || e.doc["backdrop"]["colors"][0] == a;
        swatches = swatches.child(
            control(k, &format!("backdrop-{}", title.to_lowercase()), title, move |s, _| {
                let mut v = background(&s.editor);
                let map = v.as_object_mut().unwrap();
                map.remove("color");
                map.remove("colors");
                if a == b {
                    v["kind"] = json!("solid");
                    v["color"] = json!(a)
                } else {
                    v["kind"] = json!("gradient");
                    v["colors"] = json!([a, b])
                }
                set_background(s, v)
            })
            .size(24., 24.)
            .radius(5.)
            .a11y_selected(active)
            .help(title)
            .border(1.5, if active { k.ink } else { rune::Color::TRANSPARENT })
            .child(inspector::swatch(k, a, b)),
        )
    }
    let mut panel = col().w_full().gap(8.).child(swatches);
    for (key, name, fallback, step, max) in
        [("pad", "Padding", 64., 8., 2048.), ("radius", "Corners", 12., 4., 512.), ("shadow", "Shadow", 0.4, 10., 100.)]
    {
        if bg["kind"] == "smart" && key != "pad" {
            continue;
        }
        let value = bg[key].as_f64().unwrap_or(fallback) as f32;
        panel = panel.child(inspector::stepper(e, k, key, name, if key == "shadow" { value * 100. } else { value }, step, max));
    }
    if let Some(path) = &e.finish.picture {
        let input = k
            .input(path, 13.)
            .w_full()
            .key("backdrop-path")
            .label("Picture path")
            .placeholder("Picture path", k.soft)
            .on_edit_opt(|s: &mut Window| s.editor.finish.picture.as_mut())
            .on_submit(|s: &mut Window, tx| {
                let Some(path) = s.editor.finish.picture.as_ref().map(|x| x.text.clone()) else { return };
                tx.blur();
                add_picture(s, &path)
            });
        panel = panel.child(field_box(k, input)).child(button(k, "choose-picture", "Choose picture…", false, |_, tx| {
            tx.open_file(rune::FileDialogOptions::new().filter("Picture", &["jpg", "png", "jpeg", "heic"]), |s: &mut Window, path, _| {
                if let Ok(Some(path)) = path {
                    add_picture(s, &path.to_string_lossy())
                }
            })
        }))
    }
    let mut footer = row().w_full().flex_wrap().gap(6.).child(button(k, "backdrop-picture", "Picture…", false, |s, tx| {
        s.editor.finish.picture = Some(TextEdit::new(""));
        tx.focus_when_shown("backdrop-path", false)
    }));
    if e.doc["backdrop"].is_object() {
        footer = footer.child(button(k, "backdrop-none", "None", false, |s, _| set_background(s, Value::Null)))
    }
    panel.child(footer)
}
fn field_box(k: Look, input: El) -> El {
    row().w_full().h(k.field_height()).px(8.).radius(6.).center_y().fill(k.mat).border(1., k.line).child(input)
}
fn save_field(s: &mut Window, i: usize, kind: &str, tx: &mut Tx) {
    let Some((key, edit)) = &s.editor.finish.field else { return };
    let value = match kind {
        "integer" | "number" => match serde_json::from_str::<Value>(edit.text.trim()) {
            Ok(n) if n.is_number() => n,
            _ => return s.fail("Enter a number.".into()),
        },
        "curve" | "weights" | "colors" | "area" => match serde_json::from_str::<Value>(edit.text.trim()) {
            Ok(values) if values.is_array() => values,
            _ => return s.fail("Enter a JSON list.".into()),
        },
        _ => json!(edit.text),
    };
    let mut effects = rows(&s.editor.doc, "effects");
    let Some(effect) = effects.get_mut(i) else { return };
    effect[key] = value;
    if key == "folder" && !effect[key].as_str().unwrap_or("").is_empty() {
        effect.as_object_mut().unwrap().remove("assets");
    }
    tx.blur();
    set_effects(s, effects)
}
fn set_stops(s: &mut Window, i: usize, stops: &[Value]) {
    let mut effects = rows(&s.editor.doc, "effects");
    let Some(effect) = effects.get_mut(i) else { return };
    effect["stops"] = json!(stops);
    set_effects(s, effects)
}
fn gradient_stops(e: &Editor, k: Look, i: usize, value: &Value) -> El {
    let mut body = col().gap(3.).w_full().child(k.label("Stops", k.soft, 12., 500.));
    let Some(stops) = value.as_array() else { return body };
    for (j, stop) in stops.iter().enumerate() {
        let position = stop[0].as_f64().unwrap_or_default();
        let color = stop[1].as_str().unwrap_or("#000000");
        let fixed = j == 0 || j + 1 == stops.len();
        let mut line = row().w_full().center_y().gap(4.);
        for (part, title, text) in [(0, "Position", format!("{}", (position * 1_000_000.).round() / 10_000.)), (1, "Color", color.to_owned())] {
            let key = format!("stop-{i}-{j}-{part}");
            if part == 0 && fixed {
                line = line.child(k.label(&format!("{text}%"), k.soft, 12., 500.).w(46.));
                continue;
            }
            if let Some((active, input)) = &e.finish.field
                && *active == key
            {
                let next = stops.clone();
                line = line.child(field_box(k, k.input(input, 12.)
                    .key("stop-value")
                    .label(title)
                    .w_full()
                    .on_edit_opt(|s: &mut Window| s.editor.finish.field.as_mut().map(|(_, f)| f))
                    .on_submit(move |s: &mut Window, tx| {
                        let Some((_, input)) = &s.editor.finish.field else { return };
                        let text = input.text.trim();
                        let mut updated = next.clone();
                        let value = if part == 0 {
                            let Some(percent) = text.trim_end_matches('%').parse::<f64>().ok().filter(|v| v.is_finite()) else {
                                return s.fail("Enter a position from 0 to 100%.".into());
                            };
                            json!(percent / 100.)
                        } else { json!(text) };
                        updated[j][part] = value;
                        if part == 0 {
                            updated.sort_by(|a, b| a[0].as_f64().unwrap_or_default().total_cmp(&b[0].as_f64().unwrap_or_default()));
                        }
                        tx.blur();
                        set_stops(s, i, &updated)
                    })));
            } else {
                let key_for_press = key.clone();
                let display = if part == 0 { format!("{text}%") } else { text.clone() };
                let mut control = control(k, &key, title, move |s, tx| {
                    s.editor.finish.field = Some((key_for_press.clone(), TextEdit::new(&text)));
                    tx.focus_when_shown("stop-value", true)
                }).justify_start().gap(5.).help(title);
                if part == 1 {
                    control = control.child(row().size(12., 12.).radius(3.).fill(rune::hex(color).unwrap_or(k.mat)))
                        .grow(1.).min_w(0.);
                } else {
                    control = control.w(46.);
                }
                line = line.child(control.child(k.label(&display, k.ink, 12., 500.).truncate().min_w(0.)));
            }
        }
        if !fixed {
            let next = stops.clone();
            line = line.child(glyph(k, &format!("stop-remove-{i}-{j}"), "Remove stop", &X, move |s, _| {
                let mut updated = next.clone();
                updated.remove(j);
                set_stops(s, i, &updated)
            }).w(24.));
        }
        body = body.child(line);
    }
    if stops.len() < 16 {
        let stops = stops.clone();
        body = body.child(button(k, &format!("stop-add-{i}"), "Add stop", false, move |s, _| {
            let gap = |pair: &[Value]| pair[1][0].as_f64().unwrap_or_default() - pair[0][0].as_f64().unwrap_or_default();
            let Some((j, pair)) = stops.windows(2).enumerate().max_by(|(_, a), (_, b)| gap(a).total_cmp(&gap(b))) else { return };
            let middle = pair[0][0].as_f64().unwrap_or_default() + gap(pair) / 2.;
            let mut next = stops.clone();
            next.insert(j + 1, json!([middle, pair[0][1]]));
            set_stops(s, i, &next)
        }));
    }
    body
}
fn properties(e: &Editor, k: Look, i: usize, effect: &Value) -> El {
    let mut body = col().gap(3.).w_full();
    let Some(spec) = e.finish.catalog.iter().find(|x| x["kind"] == effect["kind"]).and_then(|x| x["settings"].as_object()) else { return body };
    for (key, setting) in spec {
        if matches!(key.as_str(), "enabled" | "assets") {
            continue;
        }
        let kind = field(setting, "kind").to_owned();
        let value = effect.get(key).unwrap_or(&setting["default"]);
        if kind == "stops" {
            body = body.child(gradient_stops(e, k, i, value));
            continue;
        }
        let text = settings::display(value);
        let name = key.clone();
        let title = key.replace(['_', '-'], " ");
        let field_key = format!("effect-{i}-{key}");
        if let Some((active, input)) = &e.finish.field
            && active == key
        {
            body = body.child(k.label(&title, k.soft, 12., 400.)).child(field_box(
                k,
                k.input(input, 13.)
                    .key("effect-value")
                    .label(title)
                    .w_full()
                    .on_edit_opt(|s: &mut Window| s.editor.finish.field.as_mut().map(|(_, f)| f))
                    .on_submit(move |s: &mut Window, tx| save_field(s, i, &kind, tx)),
            ));
        } else {
            let shown = if kind == "boolean" {
                if value == true { "On" } else { "Off" }
            } else if key == "region" && value.as_array().is_some_and(Vec::is_empty) {
                "Whole picture"
            } else {
                &text
            };
            let shown = shown.to_owned();
            body = body.child(
                control(k, &field_key, &title, move |s, tx| {
                    if kind == "boolean" {
                        let mut effects = rows(&s.editor.doc, "effects");
                        effects[i][&name] = json!(text != "true");
                        set_effects(s, effects);
                    } else {
                        s.editor.finish.field = Some((name.clone(), TextEdit::new(text.clone())));
                        tx.focus_when_shown("effect-value", true)
                    }
                })
                .w_full()
                .justify_between()
                .gap(6.)
                .help(format!("{title} · {shown}"))
                .child(k.label(&title, k.soft, 12., 400.).truncate().min_w(0.))
                .child(k.label(&shown, k.ink, 12., 500.).truncate().min_w(0.)),
            )
        }
    }
    body
}
fn add_effect(s: &mut Window, tx: &mut Tx, key: &str, is_file: bool) {
    let mut list = rows(&s.editor.doc, "effects");
    s.editor.finish.selected = Some(list.len());
    if is_file {
        s.editor.finish.picture = Some(TextEdit::new(""));
        s.editor.finish.group = key.to_owned();
        tx.focus_when_shown("effect-path", false)
    } else {
        list.push(json!({"kind":key}));
        s.editor.finish.query = TextEdit::new("");
        s.editor.finish.group.clear();
        tx.blur();
        tx.scroll_to_y("inspector", 0.);
        set_effects(s, list)
    }
}
fn effects(e: &Editor, k: Look) -> El {
    let f = &e.finish;
    let list = rows(&e.doc, "effects");
    let mut body = col().w_full().gap(5.);
    for (i, effect) in list.iter().enumerate() {
        let label = field(effect, "label");
        let title = if label.is_empty() { kind(effect).replace('-', " ") } else { label.to_owned() };
        let on = f.selected == Some(i);
        let mut item = row().w_full().center_y().child(
            control(k, &format!("effect-{i}"), &title, move |s, _| {
                s.editor.finish.selected = if on { None } else { Some(i) };
                s.editor.finish.field = None
            })
            .grow(1.)
            .min_w(0.)
            .justify_start()
            .help(title.clone())
            .child(k.label(&title, if on { k.focus } else { k.ink }, 13., 500.).truncate().min_w(0.)),
        );
        for (id, name, icon, at) in [
            ("up", "Move up", &CHEVRONUP, i.checked_sub(1)),
            ("down", "Move down", &CHEVRONDOWN, (i + 1 < list.len()).then_some(i + 1)),
            ("remove", "Remove", &X, Some(i)),
        ] {
            if let Some(at) = at {
                item = item.child(
                    glyph(k, &format!("effect-{id}-{i}"), name, icon, move |s, _| {
                        let mut list = rows(&s.editor.doc, "effects");
                        if i == at {
                            list.remove(i);
                            s.editor.finish.selected = None
                        } else {
                            list.swap(i, at);
                            s.editor.finish.selected = Some(at)
                        }
                        set_effects(s, list)
                    })
                    .w(24.),
                )
            }
        }
        body = body.child(item);
        if on {
            body = body.child(properties(e, k, i, effect))
        }
    }
    let input = k
        .input(&f.query, 13.)
        .key("effect-search")
        .label("Search effects")
        .placeholder("Search effects", k.soft)
        .w_full()
        .on_edit(|s: &mut Window| &mut s.editor.finish.query);
    let mut choices = col().w_full().gap(5.);
    let mut submit = None;
    let search = f.query.text.trim().to_lowercase();
    let mut matches: Vec<_> = f
        .catalog
        .iter()
        .filter_map(|spec| {
            let key = kind(spec);
            let title = key.replace('-', " ");
            let score = if key == search || title == search {
                0
            } else if key.starts_with(&search) || title.starts_with(&search) {
                1
            } else if key.contains(&search) || title.contains(&search) {
                2
            } else {
                return None;
            };
            Some((score, spec))
        })
        .collect();
    matches.sort_by_key(|(rank, spec)| (*rank, kind(spec)));
    let groups = if search.is_empty() {
        e.finish.catalog.iter().map(|v| field(v, "group")).collect::<std::collections::BTreeSet<_>>()
    } else {
        std::collections::BTreeSet::from([""])
    };
    for group in groups {
        let group_name = group.to_owned();
        let show = f.group == group;
        if search.is_empty() {
            choices = choices.child(
                control(k, &format!("effects-{group}"), group, move |s, _| {
                    s.editor.finish.group = if show { String::new() } else { group_name.clone() }
                })
                .w_full()
                .justify_between()
                .child(k.label(&capitalize(group), k.ink, 13., 600.))
                .child(rune::icon(if show { &CHEVRONUP } else { &CHEVRONDOWN }, 13.).color(k.soft)),
            );
            if !show {
                continue;
            }
        }
        for (_, spec) in matches.iter().filter(|(_, v)| !search.is_empty() || field(v, "group") == group) {
            let key = kind(spec).to_string();
            let title = key.replace('-', " ");
            let is_file = spec["settings"]["path"]["required"] == true || spec["settings"].get("folder").is_some();
            if !search.is_empty() && (submit.is_none() || key == search || title == search) {
                submit = Some((key.clone(), is_file));
            }
            choices = choices.child(
                control(k, &format!("add-{key}"), &title, move |s, tx| add_effect(s, tx, &key, is_file))
                    .w_full()
                    .justify_start()
                    .gap(6.)
                    .child(rune::icon(&PLUS, 13.).color(k.soft))
                    .help(capitalize(&title))
                    .child(k.label(&capitalize(&title), k.ink, 13., 400.).truncate().min_w(0.)),
            )
        }
    }
    if !search.is_empty() && submit.is_none() {
        choices = choices.child(k.label("No matches", k.soft, 13., 400.))
    }
    let input = input.on_submit(move |s, tx| {
        if let Some((key, is_file)) = &submit {
            add_effect(s, tx, key, *is_file)
        }
    });
    body = body.child(field_box(k, input)).child(choices);
    if let Some(path) = &f.picture
        && let Some(spec) = f.catalog.iter().find(|v| v["kind"] == f.group &&
            (v["settings"]["path"]["required"] == true || v["settings"].get("folder").is_some()))
    {
        let folder = spec["settings"].get("folder").is_some();
        let path_label = if folder { "Picture folder" } else if f.group == "lookup-table" { "Lookup table path" } else { "Picture path" };
        body = body.child(field_box(
            k,
            k.input(path, 13.)
                .w_full()
                .key("effect-path")
                .label(path_label)
                .placeholder(path_label, k.soft)
                .on_edit_opt(|s: &mut Window| s.editor.finish.picture.as_mut())
                .on_submit(move |s: &mut Window, tx| {
                    let mut list = rows(&s.editor.doc, "effects");
                    let f = &mut s.editor.finish;
                    let Some(path) = f.picture.take() else { return };
                    let mut effect = json!({"kind":f.group});
                    effect[if folder { "folder" } else { "path" }] = json!(path.text);
                    list.push(effect);
                    f.group.clear();
                    f.query = TextEdit::new("");
                    tx.blur();
                    set_effects(s, list)
                }),
        ))
    }
    body
}
fn capitalize(text: &str) -> String {
    let mut c = text.chars();
    c.next().map_or(String::new(), |first| format!("{}{}", first.to_uppercase(), c.as_str()))
}
fn preset_request(finish: &Finish) -> Value {
    json!({"ask":"effects.preset.list","query":finish.preset_query.text.trim(),"sort":finish.preset_sort})
}
fn refresh_presets(s: &mut Window, change: Option<Value>) {
    let request = preset_request(&s.editor.finish);
    s.run(
        move || {
            if let Some(change) = change {
                ask(change)?;
            }
            ask(request)
        },
        |s, v| s.editor.finish.presets = rows(&v, "presets"),
    )
}
fn save_preset(s: &mut Window, tx: &mut Tx) {
    let name = s.editor.finish.name.text.trim().to_string();
    if name.is_empty() {
        return s.fail("Enter a preset name.".into());
    }
    let request = if let Some(from) = s.editor.finish.preset_rename.take() {
        json!({"ask":"effects.preset.rename","name":from,"to":name})
    } else {
        let effects = rows(&s.editor.doc, "effects");
        if effects.is_empty() {
            return s.fail("Choose effects for the preset.".into());
        }
        json!({"ask":"effects.preset.save","name":name,"effects":effects})
    };
    tx.blur();
    s.editor.finish.name = TextEdit::new("");
    refresh_presets(s, Some(request))
}
fn presets(e: &Editor, k: Look) -> El {
    let search = k.input(&e.finish.preset_query, 13.)
        .key("preset-search")
        .label("Search presets")
        .placeholder("Search presets", k.soft)
        .w_full()
        .on_edit(|s: &mut Window| &mut s.editor.finish.preset_query)
        .on_submit(|s: &mut Window, _| refresh_presets(s, None));
    let sort = match e.finish.preset_sort {
        "name" => "By name",
        "recent" => "Recent",
        _ => "Favorites first",
    };
    let mut body = col().w_full().gap(8.).child(field_box(k, search)).child(button(k, "preset-sort", sort, false, |s, _| {
        s.editor.finish.preset_sort = match s.editor.finish.preset_sort {
            "name" => "recent",
            "recent" => "favorite",
            _ => "name",
        };
        refresh_presets(s, None)
    }));
    if e.finish.presets.is_empty() {
        body = body.child(k.label(if e.finish.preset_query.text.is_empty() { "No presets" } else { "No matches" }, k.soft, 13., 400.).role("status"));
    }
    for entry in &e.finish.presets {
        let name = entry.as_str().unwrap_or_else(|| field(entry, "name"));
        let preset = name.to_owned();
        let star_name = preset.clone();
        let rename = preset.clone();
        let favorite = entry["favorite"] == true;
        body = body.child(
            row()
                .w_full()
                .center_y()
                .gap(3.)
                .child(
                    control(k, &format!("preset-{name}"), name, move |s, _| s.edit(json!({"ask":"effect.add","preset":preset})))
                        .grow(1.)
                        .min_w(0.)
                        .justify_start()
                        .help(name.to_owned())
                        .child(k.label(name, k.ink, 13., 500.).truncate().min_w(0.)),
                )
                .child(
                    control(k, &format!("preset-favorite-{name}"), if favorite { "Remove favorite" } else { "Favorite" }, move |s, _| {
                        refresh_presets(s, Some(json!({"ask":"effects.preset.favorite","name":star_name,"favorite":!favorite})))
                    })
                    .help(if favorite { "Remove favorite" } else { "Favorite" })
                    .w(24.)
                    .child(k.label(if favorite { "★" } else { "☆" }, if favorite { k.focus } else { k.soft }, 14., 500.)),
                )
                .child(
                    glyph(k, &format!("preset-rename-{name}"), "Rename", &PENLINE, move |s, tx| {
                        s.editor.finish.preset_rename = Some(rename.clone());
                        s.editor.finish.name = TextEdit::new(&rename);
                        tx.focus_when_shown("preset-name", true)
                    })
                    .w(24.),
                ),
        );
    }
    let input = k
        .input(&e.finish.name, 13.)
        .key("preset-name")
        .label("Preset name")
        .w_full()
        .placeholder("Preset name", k.soft)
        .on_edit(|s: &mut Window| &mut s.editor.finish.name)
        .on_submit(save_preset);
    let mut actions = row().gap(6.).flex_wrap().w_full().child(button(
        k,
        "save-preset",
        if e.finish.preset_rename.is_some() { "Rename" } else { "Save effects" },
        false,
        save_preset,
    ));
    if e.finish.preset_rename.is_some() {
        actions = actions.child(button(k, "cancel-preset-rename", "Cancel", false, |s, tx| {
            s.editor.finish.preset_rename = None;
            s.editor.finish.name = TextEdit::new("");
            tx.blur()
        }));
    }
    body.child(field_box(k, input)).child(actions)
}
pub(super) fn view(e: &Editor, k: Look) -> El {
    let mut tabs = row().key("finish-tabs").w_full().gap(2.).padding(2.).radius(6.).fill(k.mat);
    for title in ["Backdrop", "Effects", "Presets"] {
        let active = e.finish.page == title;
        let tab = control(k, &title.to_lowercase(), title, move |s, tx| {
            s.editor.finish.page = title;
            s.editor.finish.picture = None;
            s.editor.finish.field = None;
            tx.scroll_to_y("inspector", 0.);
            if title == "Presets" {
                refresh_presets(s, None)
            }
        })
        .a11y_selected(active)
        .w(0.)
        .grow(if title == "Backdrop" { 1.28 } else { 1. })
        .radius(4.)
        .fill(if active { k.page } else { rune::Color::TRANSPARENT })
        .border(1., if active { k.line } else { rune::Color::TRANSPARENT })
        .child(k.label(title, if active { k.ink } else { k.soft }, 12., 500.).a11y_hidden());
        tabs = tabs.child(tab)
    }
    col().w_full().gap(8.).child(tabs).child(match e.finish.page {
        "Effects" => effects(e, k),
        "Presets" => presets(e, k),
        _ => backdrop(e, k),
    })
}
