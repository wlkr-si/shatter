use super::*;
use line::{ask, field, rows};
use rune::el;
use ui::{control, glyph, scroll};

#[derive(Default)]
pub struct Settings {
    fields: Vec<Setting>,
    formats: Vec<String>,
    recording: Option<usize>,
    clash: Option<(usize, String)>,
    choices: Option<usize>,
    workflows: Vec<Value>,
    profiles: Vec<Value>,
    active: String,
    folder: Option<usize>,
    search: TextEdit,
    menu_items: Vec<Value>,
    displays: Vec<(String, String)>,
    pointer: Option<&'static str>,
}
struct Setting {
    key: String,
    kind: String,
    title: String,
    meaning: String,
    value: Value,
    cleared: Option<String>,
    edit: TextEdit,
}

pub fn display(value: &Value) -> String {
    value.as_str().map(str::to_owned).unwrap_or_else(|| value.to_string())
}

fn title(key: &str) -> String {
    match key {
        "hotkey_region" => return "Capture area".into(),
        "hotkey_screen" => return "Capture screen".into(),
        "hotkey_last" => return "Capture last area".into(),
        "hotkey_record" => return "Record area".into(),
        "hotkey_text" => return "Read text".into(),
        "keep_days" => return "Keep captures for".into(),
        "keep_bytes" => return "Keep up to".into(),
        "after_select" => return "When I let go".into(),
        "index_text" => return "Read words and codes for search".into(),
        "toast_corner" => return "Corner".into(),
        "toast_display" => return "Display".into(),
        "toast_size" => return "Preview size".into(),
        "toast_seconds" => return "Show for (seconds)".into(),
        "toast_fade_ms" => return "Fade (milliseconds)".into(),
        "toast_clicks" => return "Pointer actions".into(),
        "toast_buttons" => return "Preview buttons".into(),
        "tray_hidden" => return "Visible menu items".into(),
        "ui_spacing" => return "Spacing".into(),
        "sound_capture" => return "Capture sound".into(),
        "sound_copy" => return "Copy sound".into(),
        "sound_share" => return "Share sound".into(),
        "sound_error" => return "Error sound".into(),
        "toast" => return "Preview after capture".into(),
        "sound" => return "Sound effects".into(),
        "sound_actions" => return "Play sounds for".into(),
        "sound_volume" => return "Sound volume (%)".into(),
        "optimize_png" => return "Optimize PNG size".into(),
        "update_saved_copy" => return "Update saved copies after editing".into(),
        _ => {}
    }
    let mut name = key.replace('_', " ");
    if let Some(first) = name.get_mut(0..1) {
        first.make_ascii_uppercase()
    }
    name
}

impl Window {
    pub fn settings(&mut self) {
        self.run(
            || {
                Ok((
                    ask(json!({"ask":"settings.list"}))?,
                    ask(json!({"ask":"workflow.list"}))?,
                    ask(json!({"ask":"uploader.list"}))?,
                    ask(json!({"ask":"image.formats"}))?,
                    ask(json!({"ask":"tray.state"})).unwrap_or_default(),
                    ask(json!({"ask":"displays"})).unwrap_or_default(),
                ))
            },
            |s, (v, workflows, profiles, formats, tray, displays)| {
                ui::appearance_settings(&v);
                s.settings = Settings {
                    formats: rows(&formats, "formats").iter().filter_map(Value::as_str).map(ui::format_name).collect(),
                    workflows: rows(&workflows, "items"),
                    profiles: rows(&profiles, "items"),
                    active: field(&profiles, "active").into(),
                    menu_items: rows(&tray, "choices"),
                    displays: rows(&displays, "displays").iter().map(|d| (d["id"].to_string(), field(d, "name").to_owned())).collect(),
                    ..Default::default()
                };
                s.settings.fields = rows(&v, "settings")
                    .into_iter()
                    .filter(|item| item["key"] != "history_limit")
                    .map(|item| {
                        let key = field(&item, "key").to_owned();
                        let value = item["value"].clone();
                        Setting {
                            title: title(&key),
                            key,
                            meaning: field(&item, "meaning").to_owned(),
                            kind: field(&item, "kind").to_owned(),
                            cleared: None,
                            edit: TextEdit::new(display(&value)),
                            value,
                        }
                    })
                    .collect()
            },
        )
    }
    fn save_setting(&mut self, index: usize, tx: &mut Tx) {
        let Some(item) = self.settings.fields.get(index) else { return };
        let key = item.key.clone();
        let value = match item.kind.as_str() {
            "boolean" => json!(item.value != true),
            "string" => json!(item.edit.text),
            _ => match serde_json::from_str(&item.edit.text) {
                Ok(val) => val,
                Err(_) => {
                    self.fail(format!("Enter a number for {}.", item.title));
                    return;
                }
            },
        };
        tx.blur();
        self.settings.folder = None;
        let requested = key.clone();
        self.run(
            move || Ok(ask(json!({"ask":"settings.set","key":key,"value":value})).and_then(|_| ask(json!({"ask":"settings.get","key":key})))),
            move |s, result| {
                let reply = match result {
                    Ok(v) => v,
                    Err(why) if requested.starts_with("hotkey_") => {
                        s.settings.clash = Some((index, why));
                        return;
                    }
                    Err(why) => return s.fail(why),
                };
                s.settings.clash = None;
                if let Some(item) = s.settings.fields.get_mut(index)
                    && item.key == requested
                {
                    if requested.starts_with("hotkey_") && item.value != reply["value"] {
                        item.cleared = (reply["value"] == "").then(|| display(&item.value));
                    }
                    item.value = reply["value"].clone();
                    ui::appearance_setting(&requested, &item.value);
                    item.edit = TextEdit::new(display(&item.value));
                }
            },
        )
    }
}

pub fn page(width: f32, k: Look, title: &str, extra: El, body: El) -> El {
    let w = (width - 72.).min(740.);
    let header = row().w_full().h(56.).center_y().justify_between().child(k.label(title, k.ink, 22., 600.).role("heading")).child(extra);
    scroll(&format!("scroll-{}", title.to_lowercase())).w_full().items_center().pb(32.).child(col().w(w).gap(12.).child(header).child(body))
}
pub fn field_box(k: Look, w: f32, field: El) -> El {
    row().w(w).h(k.field_height()).px(10.).center_y().radius(6.).fill(k.mat).border(1., k.line).child(field)
}

pub fn symbols(chord: &str) -> String {
    if chord.is_empty() {
        return "None".into();
    }
    let lower = chord.to_lowercase();
    let parts: Vec<_> = lower.split('+').collect();
    let mut shown = String::new();
    for (a, b, mark) in [("ctrl", "control", "⌃"), ("alt", "option", "⌥"), ("shift", "shift", "⇧"), ("cmd", "command", "⌘")] {
        if parts.contains(&a) || parts.contains(&b) {
            shown.push_str(mark)
        }
    }
    shown.push_str(&parts.last().unwrap_or(&"").to_uppercase());
    shown
}
pub fn chord_text(shown: &str) -> String {
    let mut text = shown.trim().to_owned();
    for (mark, name) in [("⌃", "ctrl+"), ("⌥", "alt+"), ("⇧", "shift+"), ("⌘", "cmd+")] {
        text = text.replace(mark, name)
    }
    text
}
pub fn chord(e: &KeyEvent) -> Option<String> {
    let key = match &e.key {
        Key::Text(t) if t == " " => "space".into(),
        Key::Text(t) if t.len() == 1 => t.to_ascii_lowercase(),
        Key::Command(c) => c.to_ascii_lowercase().to_string(),
        Key::Function(n) => format!("f{n}"),
        _ => return None,
    };
    let mut parts = vec![];
    if e.mods.cmd || matches!(e.key, Key::Command(_)) {
        parts.push("cmd")
    }
    if e.mods.ctrl {
        parts.push("ctrl")
    }
    if e.mods.alt {
        parts.push("alt")
    }
    if parts.is_empty() && !matches!(e.key, Key::Function(_)) {
        return None;
    }
    if e.mods.shift {
        parts.push("shift")
    }
    parts.push(&key);
    Some(parts.join("+"))
}
pub fn record(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(i) = s.settings.recording else { return false };
    s.settings.recording = None;
    let shortcut = match e.key {
        Key::Escape => return true,
        Key::Delete | Key::Backspace => String::new(),
        _ => match chord(e) {
            Some(v) => v,
            None => {
                s.settings.clash = Some((i, "Include ⌘, ⌃ or ⌥".into()));
                return true;
            }
        },
    };
    if !shortcut.is_empty() {
        let taken = s
            .settings
            .fields
            .iter()
            .enumerate()
            .find(|(j, x)| *j != i && x.key.starts_with("hotkey_") && symbols(&display(&x.value)) == symbols(&shortcut))
            .map(|(_, x)| x.title.as_str())
            .or_else(|| s.settings.workflows.iter().find(|w| symbols(field(w, "hotkey")) == symbols(&shortcut)).map(|w| field(w, "name")));
        if let Some(name) = taken {
            s.settings.clash = Some((i, format!("{} in use by {name}", symbols(&shortcut))));
            return true;
        }
    }
    s.settings.fields[i].edit = TextEdit::new(shortcut);
    s.save_setting(i, tx);
    true
}
fn group(key: &str) -> &'static str {
    if matches!(key, "appearance" | "accent" | "ui_spacing") {
        "Appearance"
    } else if key == "toast" || key.starts_with("toast_") {
        "Preview"
    } else if key == "sound" || key.starts_with("sound_") {
        "Sounds"
    } else if key.starts_with("tray_") {
        "Menu"
    } else if key.starts_with("overlay_") {
        "Selection"
    } else if key.starts_with("library_") || key.starts_with("viewer_") {
        "Library"
    } else if key.starts_with("hotkey_") {
        "Shortcuts"
    } else if key.contains("record") || key.starts_with("gif_") {
        "Recording"
    } else if key.starts_with("keep_")
        || key == "update_saved_copy"
        || key == "optimize_png"
        || key.contains("folder")
        || key.contains("history")
        || key.contains("format")
        || key.contains("pattern")
    {
        "Files"
    } else if key.contains("upload") || key.contains("share") {
        "Sharing"
    } else {
        "After capture"
    }
}
fn choices<'a>(s: &'a Window, key: &str) -> Vec<(&'a str, &'a str)> {
    match key {
        "after_select" => vec![("capture", "Take the picture"), ("adjust", "Let me adjust it")],
        "appearance" => vec![("system", "System"), ("light", "Light"), ("dark", "Dark")],
        "ui_spacing" => vec![("compact", "Compact"), ("roomy", "Roomy")],
        "toast_corner" => {
            vec![("top-left", "Top left"), ("top-right", "Top right"), ("bottom-left", "Bottom left"), ("bottom-right", "Bottom right")]
        }
        "toast_size" => vec![("small", "Small"), ("standard", "Standard"), ("large", "Large")],
        "toast_display" => {
            let mut options = vec![("capture", "Capture display"), ("pointer", "Pointer display"), ("main", "Main display")];
            options.extend(s.settings.displays.iter().map(|(id, name)| (id.as_str(), name.as_str())));
            options
        }
        "default_uploader" => s.settings.profiles.iter().filter_map(Value::as_str).map(|name| (name, name)).collect(),
        "default_workflow" => std::iter::once(("", "Use settings below"))
            .chain(s.settings.workflows.iter().map(|v| {
                let name = field(v, "name");
                (name, name)
            }))
            .collect(),
        _ => vec![],
    }
}

fn sound_choice(key: &str) -> bool {
    matches!(key, "sound_capture" | "sound_copy" | "sound_share" | "sound_error")
}

fn menu(s: &Window, k: Look, i: usize, active: &str, w: f32) -> El {
    let profile = i == s.settings.fields.len();
    let key = if profile { "default_uploader" } else { s.settings.fields[i].key.as_str() };
    let names = choices(s, key);
    let shown =
        names.iter().find(|(value, _)| *value == active).map_or(if profile && active.is_empty() { "None" } else { active }, |(_, title)| *title);
    let label = format!("{}, {shown}", title(key));
    let open = s.settings.choices == Some(i);
    let choices = col().gap(4.).w(w).child(
        control(k, &format!("setting-{key}"), &label, move |s, _| s.settings.choices = if open { None } else { Some(i) })
            .w_full()
            .px(9.)
            .gap(6.)
            .fill(k.mat)
            .justify_between()
            .child(k.label(shown, k.ink, 13., 500.).truncate().min_w(0.))
            .child(rune::icon(&icons::CHEVRONDOWN, 13.).color(k.soft)),
    );
    if !open {
        return choices;
    }
    if names.is_empty() {
        return choices.child(button(k, "manage-uploaders", "Add uploader…", false, |s, _| s.go("Uploaders")));
    }
    let mut menu = col().w_full().gap(4.).key(format!("options-{key}")).panel(k, 0.5, 0.);
    for (name, title) in names {
        let value = name.to_owned();
        menu = menu.child(
            control(k, &format!("choose-{key}-{name}"), title, move |s, tx| {
                s.settings.choices = None;
                if profile {
                    let id = value.clone();
                    s.run(move || ask(json!({"ask":"uploader.set","id":id})), |s, _| s.settings())
                } else {
                    s.settings.fields[i].edit = TextEdit::new(value.clone());
                    s.save_setting(i, tx)
                }
            })
            .w_full()
            .justify_start()
            .px(9.)
            .child(k.label(title, if name == active { k.focus } else { k.ink }, 13., 500.).min_w(0.).truncate()),
        )
    }
    choices.child(menu)
}
fn retention(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let days = item.key == "keep_days";
    let choices: &[(u64, &str)] = if days {
        &[(0, "Always"), (30, "30 days"), (90, "90 days"), (365, "1 year")]
    } else {
        &[(0, "No limit"), (5_000_000_000, "5 GB"), (20_000_000_000, "20 GB"), (50_000_000_000, "50 GB")]
    };
    let active = item.value.as_u64();
    let shown = choices.iter().find(|(value, _)| Some(*value) == active).map_or_else(
        || {
            let value = active.unwrap_or_default();
            if days {
                format!("{value} {}", if value == 1 { "day" } else { "days" })
            } else {
                let digits = value.to_string();
                let mut groups = Vec::new();
                for chunk in digits.as_bytes().rchunks(3).rev() {
                    groups.push(std::str::from_utf8(chunk).unwrap_or_default());
                }
                format!("{} {}", groups.join(","), if value == 1 { "byte" } else { "bytes" })
            }
        },
        |(_, title)| (*title).to_owned(),
    );
    let open = s.settings.choices == Some(i);
    let mut menu = col().gap(4.).w(w).child(
        control(k, &format!("setting-{}", item.key), &format!("{}, {shown}", item.title), move |s, _| {
            s.settings.choices = if open { None } else { Some(i) }
        })
        .w_full()
        .px(9.)
        .gap(6.)
        .fill(k.mat)
        .justify_between()
        .help(item.meaning.clone())
        .child(k.label(&shown, k.ink, 13., 500.).min_w(0.).truncate())
        .child(rune::icon(&icons::CHEVRONDOWN, 13.).color(k.soft)),
    );
    if open {
        for &(value, title) in choices {
            let key = format!("choose-{}-{value}", item.key);
            menu = menu.child(
                button(k, &key, title, active == Some(value), move |s, tx| {
                    s.settings.choices = None;
                    s.settings.fields[i].edit = TextEdit::new(value.to_string());
                    s.save_setting(i, tx)
                })
                .w_full()
                .justify_start(),
            )
        }
    }
    menu
}

fn setting_label(k: Look, title: &str) -> El {
    k.label(title, k.ink, 14., 400.).wrap().min_w(0.).self_start().min_h(k.field_height()).align_y(rune::Align::Center)
}

fn disclosure(k: Look, key: &str, label: &str, open: bool, i: usize, w: f32) -> El {
    control(k, key, label, move |s, _| {
        s.settings.choices = if open { None } else { Some(i) };
        s.settings.pointer = None;
    })
    .w(w)
    .px(9.)
    .fill(k.mat)
    .justify_between()
    .child(k.label(label, k.ink, 13., 500.).truncate())
    .child(rune::icon(&icons::CHEVRONDOWN, 13.).color(k.soft))
}

fn select_many(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let hidden = item.key == "tray_hidden";
    let open = s.settings.choices == Some(i);
    let items: Vec<(&str, &str)> = if hidden {
        s.settings.menu_items.iter().map(|row| (field(row, "name"), field(row, "title"))).collect()
    } else {
        vec![("edit", "Edit"), ("copy", "Copy"), ("pin", "Pin"), ("close", "Close")]
    };
    let current = item.value.as_array().map(Vec::as_slice).unwrap_or_default();
    let count = items.iter().filter(|(key, _)| hidden != current.iter().any(|v| v == *key)).count();
    let label = format!("{count} of {} shown", items.len());
    let mut list = col().w(w).gap(4.).child(disclosure(k, &format!("setting-{}", item.key), &label, open, i, w));
    if open {
        let mut panel = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (key, label) in items {
            let selected = hidden != current.iter().any(|v| v == key);
            let option = key.to_owned();
            panel = panel.child(
                control(k, &format!("show-{key}"), label, move |s, tx| {
                    let item = &mut s.settings.fields[i];
                    let mut values = item.value.as_array().cloned().unwrap_or_default();
                    if values.iter().any(|v| v == &option) {
                        values.retain(|v| v != &option)
                    } else {
                        values.push(json!(option))
                    }
                    item.edit = TextEdit::new(json!(values).to_string());
                    s.save_setting(i, tx)
                })
                .role("switch")
                .checked(selected)
                .justify_between()
                .px(9.)
                .child(k.label(label, k.ink, 13., 500.).min_w(0.).truncate())
                .child(k.label(if selected { "✓" } else { "" }, k.focus, 13., 600.)),
            )
        }
        list = list.child(panel);
    }
    list
}

fn pointer_actions(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let open = s.settings.choices == Some(i);
    let mut list = col().w(w).gap(4.).child(disclosure(k, "setting-toast_clicks", "Configure…", open, i, w));
    let actions = [("open", "Open"), ("edit", "Edit"), ("copy", "Copy"), ("pin", "Pin"), ("close", "Close"), ("none", "None")];
    if open {
        let mut panel = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (name, title) in [("left", "Left"), ("right", "Right"), ("middle", "Middle"), ("back", "Back"), ("forward", "Forward")] {
            let value = item.value[name].as_str().unwrap_or(if name == "left" { "open" } else { "none" });
            let label = actions.iter().find(|(action, _)| *action == value).map_or("None", |(_, label)| *label);
            let expanded = s.settings.pointer == Some(name);
            panel = panel.child(
                control(k, &format!("toast-click-{name}"), &format!("{title}, {label}"), move |s, _| {
                    s.settings.pointer = if expanded { None } else { Some(name) };
                })
                .w_full()
                .px(9.)
                .justify_between()
                .child(k.label(title, k.ink, 13., 500.))
                .child(k.label(label, k.soft, 13., 400.)),
            );
            if expanded {
                for (action, label) in actions {
                    panel = panel.child(
                        control(k, &format!("toast-click-{name}-{action}"), label, move |s, tx| {
                            s.settings.pointer = None;
                            let item = &mut s.settings.fields[i];
                            let mut values = item.value.clone();
                            values[name] = json!(action);
                            item.edit = TextEdit::new(values.to_string());
                            s.save_setting(i, tx)
                        })
                        .w_full()
                        .pl(20.)
                        .justify_start()
                        .child(k.label(label, if value == action { k.focus } else { k.ink }, 13., 500.)),
                    )
                }
            }
        }
        list = list.child(panel);
    }
    list
}

fn sound_options(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let tones = [("default", "Default"), ("shutter", "Shutter"), ("confirm", "Confirm"), ("refuse", "Refuse"), ("custom", "Custom file")];
    let current = item.value.as_str().unwrap_or("default");
    let label = tones.iter().find(|(tone, _)| *tone == current).map_or("Default", |(_, label)| *label);
    let key = &item.key;
    let action = key.trim_start_matches("sound_").to_owned();
    let open = s.settings.choices == Some(i);
    let mut list = col().w(w).gap(4.).child(disclosure(k, &format!("setting-{key}"), label, open, i, w));
    if open {
        let mut panel = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (tone, label) in tones {
            panel = panel.child(
                control(k, &format!("choose-{key}-{tone}"), label, move |s, tx| {
                    s.settings.choices = None;
                    s.settings.fields[i].edit = TextEdit::new(tone);
                    s.save_setting(i, tx)
                })
                .w_full()
                .px(9.)
                .justify_start()
                .child(k.label(label, if tone == current { k.focus } else { k.ink }, 13., 500.)),
            )
        }
        panel = panel.child(
            button(k, &format!("import-{key}"), "Choose sound file…", false, move |_, tx| {
                let action = action.clone();
                tx.open_file(
                    rune::FileDialogOptions::new().filter("Sound", &["wav", "aif", "aiff", "mp3", "m4a"]),
                    move |s: &mut Window, choice, _| {
                        if let Ok(Some(path)) = choice {
                            let key = format!("sound_{action}");
                            s.run(
                                move || line::file_command(&["sound", "import", &action, &path.to_string_lossy()]),
                                move |s, _| {
                                    if let Some(item) = s.settings.fields.get_mut(i).filter(|item| item.key == key) {
                                        item.value = json!("custom");
                                        item.edit = TextEdit::new("custom");
                                        s.settings.choices = None;
                                    }
                                },
                            );
                        }
                    },
                );
            })
            .w_full(),
        );
        list = list.child(panel)
    }
    list
}

fn setting_row(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let key = format!("setting-{}", item.key);
    let mut tail = row().center_y().gap(6.);
    if item.kind == "boolean" {
        let on = item.value == true;
        tail = tail.child(
            control(k, &key, &item.title, move |s, tx| s.save_setting(i, tx)).role("switch").checked(on).help(item.meaning.clone()).w(38.).child(
                row()
                    .size(34., 20.)
                    .radius(10.)
                    .center_y()
                    .pl(if on { 16. } else { 2. })
                    .fill(if on { k.focus } else { k.soft.alpha(0.5) })
                    .child(el().size(16., 16.).radius(8.).fill(if on { k.page } else { rune::Color::WHITE })),
            ),
        )
    } else if item.key == "sound_actions" {
        tail = tail.flex_wrap().justify_end();
        for (action, title) in [("capture", "Capture"), ("copy", "Copy"), ("share", "Share"), ("error", "Errors")] {
            let enabled = item.value.as_array().is_some_and(|v| v.iter().any(|value| value == action));
            tail = tail.child(
                button(k, &format!("sound-action-{action}"), title, enabled, move |s, tx| {
                    let item = &mut s.settings.fields[i];
                    let mut actions = item.value.as_array().cloned().unwrap_or_default();
                    if actions.iter().any(|value| value == action) {
                        actions.retain(|value| value != action);
                    } else {
                        actions.push(json!(action));
                    }
                    item.edit = TextEdit::new(json!(actions).to_string());
                    s.save_setting(i, tx)
                })
                .role("switch")
                .checked(enabled),
            )
        }
    } else if item.key == "tray_hidden" || item.key == "toast_buttons" {
        tail = tail.child(select_many(s, k, i, item, w))
    } else if item.key == "toast_clicks" {
        tail = tail.child(pointer_actions(s, k, i, item, w))
    } else if sound_choice(&item.key) {
        tail = tail.child(sound_options(s, k, i, item, w))
    } else if item.key.starts_with("hotkey_") {
        let armed = s.settings.recording == Some(i);
        let text = if armed { "Press keys…".into() } else { symbols(&display(&item.value)) };
        if let Some((_, why)) = s.settings.clash.as_ref().filter(|(j, _)| *j == i) {
            tail = tail.child(k.label(why, k.danger, 12., 500.).key(format!("clash-{}", item.key)).max_w(240.).truncate().help(why.clone()))
        }
        tail = tail.child(
            control(k, &key, &format!("{}, {text}", item.title), move |s, tx| {
                tx.blur();
                s.settings.clash = None;
                s.settings.recording = if armed { None } else { Some(i) }
            })
            .w(116. * k.scale.min(1.4))
            .fill(if armed { k.focus.alpha(0.13) } else { k.mat })
            .child(k.label(&text, if armed { k.focus } else { k.ink }, 14., 500.)),
        );
        if item.value.as_str().is_some_and(|v| !v.is_empty()) {
            tail = tail.child(glyph(k, &format!("clear-{}", item.key), "Clear shortcut", &icons::X, move |s, tx| {
                s.settings.recording = None;
                s.settings.fields[i].edit = TextEdit::new("");
                s.save_setting(i, tx)
            }))
        } else if let Some(previous) = &item.cleared {
            let previous = previous.clone();
            tail = tail.child(
                glyph(k, &format!("undo-clear-{}", item.key), "Undo clearing shortcut", &icons::UNDO2, move |s, tx| {
                    s.settings.recording = None;
                    s.settings.fields[i].edit = TextEdit::new(&previous);
                    s.save_setting(i, tx)
                })
                .panel(k, 0.5, 0.5),
            )
        } else {
            tail = tail.child(el().w(30.))
        }
    } else if matches!(item.key.as_str(), "keep_days" | "keep_bytes") {
        tail = tail.child(retention(s, k, i, item, w))
    } else if !choices(s, &item.key).is_empty() {
        tail = tail.child(menu(s, k, i, &display(&item.value), w))
    } else if item.key.contains("folder") && s.settings.folder != Some(i) {
        let path = display(&item.value);
        let short = path.trim_end_matches('/').rsplit('/').next().unwrap_or(&path);
        tail = tail
            .child(
                control(k, &key, &format!("{short} Choose…"), move |_, tx| {
                    tx.open_folder(rune::FileDialogOptions::new(), move |s: &mut Window, choice, tx| {
                        if let Ok(Some(folder)) = choice
                            && let Some(item) = s.settings.fields.get_mut(i)
                        {
                            item.edit = TextEdit::new(folder.to_string_lossy());
                            s.save_setting(i, tx)
                        }
                    })
                })
                .w(w - 36.)
                .justify_between()
                .px(10.)
                .fill(k.mat)
                .help(path.clone())
                .child(k.label(short, k.ink, 13., 500.).truncate().min_w(0.))
                .child(k.label("Choose…", k.soft, 12., 400.)),
            )
            .child(glyph(k, "edit-folder", "Enter path", &icons::PENLINE, move |s, tx| {
                s.settings.folder = Some(i);
                tx.focus_when_shown("folder-path", true)
            }))
    } else {
        let field = k
            .input(&item.edit, 13.)
            .key(if item.key.contains("folder") { "folder-path".into() } else { key })
            .label(item.title.clone())
            .help(item.meaning.clone())
            .w_full()
            .spellcheck(false)
            .on_edit_opt(move |s: &mut Window| s.settings.fields.get_mut(i).map(|f| &mut f.edit))
            .on_submit(move |s: &mut Window, tx| s.save_setting(i, tx))
            .on_focus_change(move |s: &mut Window, focus, tx| {
                if !focus && s.page == "Settings" && s.settings.fields.get(i).is_some_and(|v| v.edit.text != display(&v.value)) {
                    s.save_setting(i, tx)
                }
            });
        let field = if item.key == "accent" {
            row().w_full().center_y().gap(8.).child(el().size(12., 12.).radius(3.).fill(k.focus)).child(field)
        } else {
            field
        };
        tail = tail.child(field_box(k, if item.kind == "integer" { 100. } else { w }, field))
    }
    row()
        .w_full()
        .min_h(33. + k.space())
        .center_y()
        .justify_between()
        .gap(8.)
        .child(setting_label(k, &item.title).help(item.meaning.clone()))
        .child(tail)
}
pub fn view(s: &Window, k: Look, width: f32, _height: f32) -> El {
    let mut list = col().w_full().gap(12. + k.space());
    let sound = s.settings.fields.iter().any(|field| field.key == "sound" && field.value == true);
    let toast = s.settings.fields.iter().any(|field| field.key == "toast" && field.value == true);
    let w = (width * (0.35 + (k.scale - 1.) * 0.08)).min(330.);
    let query = s.settings.search.text.trim().to_lowercase();
    let search = field_box(
        k,
        w,
        k.input(&s.settings.search, 13.)
            .w_full()
            .key("settings-search")
            .label("Search settings")
            .placeholder("Search settings", k.soft)
            .on_edit(|s: &mut Window| &mut s.settings.search),
    );
    for title in ["Appearance", "After capture", "Preview", "Sounds", "Menu", "Shortcuts", "Selection", "Library", "Files", "Sharing", "Recording"] {
        let group_matches = title.to_lowercase().contains(&query);
        let fields = s.settings.fields.iter().enumerate().filter(|(_, item)| {
            group(&item.key) == title
                && ((!query.is_empty() || title != "Sounds" || sound || item.key == "sound")
                    && (!query.is_empty() || title != "Preview" || toast || item.key == "toast"))
                && (group_matches
                    || item.title.to_lowercase().contains(&query)
                    || item.meaning.to_lowercase().contains(&query)
                    || item.key.contains(&query))
        });
        let extras = group_matches && matches!(title, "Files" | "Sharing");
        let mut fields = fields.peekable();
        if !extras && fields.peek().is_none() {
            continue;
        }
        let mut body = col().w_full().gap(3. + k.space() / 2.).child(k.label(title, k.soft, 13., 600.).role("heading").mb(3.));
        for (i, item) in fields {
            body = body.child(setting_row(s, k, i, item, w));
        }
        if title == "Files" && extras && !s.settings.formats.is_empty() {
            body = body.child(
                row()
                    .w_full()
                    .center_y()
                    .justify_between()
                    .gap(12.)
                    .child(k.label("Export formats", k.ink, 14., 400.))
                    .child(k.label(&s.settings.formats.join(", "), k.soft, 13., 400.).min_w(0.).wrap()),
            );
        }
        if title == "Sharing" && extras {
            body = body.child(row().w_full().center_y().justify_between().child(setting_label(k, "Default uploader")).child(menu(
                s,
                k,
                s.settings.fields.len(),
                &s.settings.active,
                w,
            )))
        }
        list = list.child(body)
    }
    page(width, k, "Settings", search, list)
}
