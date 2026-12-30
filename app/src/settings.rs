use super::*;
use line::{ask, field, items, rows};
use rune::{Drag, Phase, el};
use std::collections::BTreeSet;
use ui::{control, field_box, glyph};

#[derive(Default)]
pub struct Settings {
    fields: Vec<Setting>,
    recording: Option<usize>,
    errors: BTreeMap<usize, String>,
    options: Directory,
    undo: Option<(usize, Value)>,
    writing: BTreeSet<usize>,
    choices: Option<usize>,
    workflows: Vec<Value>,
    profiles: Vec<Value>,
    active: String,
    folder: Option<usize>,
    pub(super) search: TextEdit,
    menu_items: Vec<Value>,
    pointer: Option<&'static str>,
    accent_open: bool,
    lit: bool,
    sound_actions: Vec<Value>,
    selection_key: Option<(usize, &'static str)>,
    selection_error: Option<(&'static str, String)>,
    route: Option<String>,
    extension: TextEdit,
    update: Value,
    update_at: f64,
}
struct Setting {
    key: String,
    kind: String,
    title: String,
    meaning: String,
    search: String,
    group: &'static str,
    order: usize,
    choices: Vec<(String, String)>,
    value: Value,
    builtins: Value,
    cleared: Option<String>,
    edit: TextEdit,
}

pub fn display(value: &Value) -> String {
    value.as_str().map(str::to_owned).unwrap_or_else(|| value.to_string())
}

const SETTINGS: &[(&str, &str, &str)] = &[
    ("update_automatic", "Check for updates automatically", "Updates"),
    ("default_workflow", "Default workflow", "After capture"),
    ("ask_after_capture", "Ask what to do with new captures", "After capture"),
    ("save_after_capture", "Save new captures", "After capture"),
    ("copy_after_capture", "Copy new captures", "After capture"),
    ("hotkey_copy-last", "Copy last capture shortcut", "After capture"),
    ("save_folder", "Save folder", "After capture"),
    ("update_saved_copy", "Update saved copies after editing", "After capture"),
    ("optimize_png", "Optimize PNG size", "After capture"),
    ("toast", "Show a corner preview", "After capture"),
    ("toast_corner", "Preview corner", "After capture"),
    ("toast_display", "Preview display", "After capture"),
    ("toast_size", "Preview size", "After capture"),
    ("toast_seconds", "Preview duration (seconds)", "After capture"),
    ("toast_fade_ms", "Preview fade (milliseconds)", "Advanced"),
    ("toast_buttons", "Preview buttons", "After capture"),
    ("toast_clicks", "Preview click actions", "After capture"),
    ("after_select", "When I let go", "Selection"),
    ("hotkey_region", "Capture area shortcut", "Selection"),
    ("hotkey_window", "Capture window shortcut", "Selection"),
    ("hotkey_screen", "Capture screen shortcut", "Selection"),
    ("hotkey_last", "Capture last area shortcut", "Selection"),
    ("overlay_buttons", "Selection mouse buttons", "Selection"),
    ("overlay_order", "Selection toolbar order", "Selection"),
    ("overlay_shortcuts", "Selection tool shortcuts", "Selection"),
    ("scroll_top_first", "Scroll to the top before capturing", "Selection"),
    ("overlay_allow_hide", "Allow hiding selection tools", "Selection"),
    ("overlay_follow_pointer", "Show tools on the pointer display", "Selection"),
    ("overlay_restrict_pointer", "Keep pointer on the selection display", "Selection"),
    ("overlay_animation", "Animate selection", "Selection"),
    ("overlay_format_template", "Color picker copy format", "Advanced"),
    ("overlay_info_template", "Color picker readout", "Advanced"),
    ("overlay_sliders", "Color picker sliders", "Selection"),
    ("hotkey_record", "Record area shortcut", "Recording"),
    ("record_area", "Default recording area", "Recording"),
    ("record_system_audio", "Include system audio", "Recording"),
    ("record_microphone", "Include microphone", "Recording"),
    ("record_fps", "Frame rate (fps)", "Recording"),
    ("record_format", "Recording format", "Recording"),
    ("record_countdown", "Countdown (seconds)", "Recording"),
    ("record_timer", "Show elapsed time", "Recording"),
    ("record_labels", "Show recording button names", "Recording"),
    ("record_highlight", "Highlight the pointer in recordings", "Recording"),
    ("hide_desktop_icons", "Hide desktop icons in captures", "Recording"),
    ("auto_grow_canvas", "Grow canvas to fit marks", "Editor"),
    ("editor_shortcuts", "Editor shortcuts", "Editor"),
    ("editor_edge", "Toolbar edge", "Editor"),
    ("editor_groups", "Toolbar groups", "Editor"),
    ("editor_compact", "Use smaller tools", "Editor"),
    ("editor_locked", "Lock the toolbar", "Editor"),
    ("editor_right_delete", "Right-click to remove a mark", "Editor"),
    ("editor_auto_fit", "Fit pictures when opened", "Editor"),
    ("hotkey_text", "Read text shortcut", "Words"),
    ("text_language", "Recognition language", "Words"),
    ("text_scale", "Reading scale (%)", "Words"),
    ("text_auto_copy", "Copy words when opened", "Words"),
    ("text_search_url", "Word search address", "Advanced"),
    ("text_translate_url", "Word translation address", "Advanced"),
    ("text_close_after_search", "Close Words after searching", "Words"),
    ("index_text", "Read words and codes for search", "Words"),
    ("library_view", "Library view", "Library"),
    ("library_columns", "List columns", "Library"),
    ("library_click", "Click a capture to", "Library"),
    ("library_title", "Capture title position", "Library"),
    ("library_preview", "Show a preview pane", "Library"),
    ("library_scrollbar", "Scroll bar width (points)", "Advanced"),
    ("library_animation", "Play animated previews", "Library"),
    ("viewer_keep_zoom", "Keep zoom between pictures", "Library"),
    ("library_on_top", "Keep the library window on top", "Library"),
    ("keep_days", "Keep captures for", "Library"),
    ("keep_bytes", "Keep up to", "Library"),
    ("after_upload", "After uploading", "Uploads"),
    ("upload_routes", "Uploaders by file type", "Uploads"),
    ("tray_hidden", "Visible menu items", "Menu"),
    ("sound", "Play sound effects", "Sounds"),
    ("sound_volume", "Sound volume (%)", "Sounds"),
    ("sound_capture", "Capture sound", "Sounds"),
    ("sound_copy", "Copy sound", "Sounds"),
    ("sound_share", "Share sound", "Sounds"),
    ("sound_error", "Error sound", "Sounds"),
    ("sound_actions", "Actions that play a sound", "Sounds"),
    ("appearance", "Theme", "Appearance"),
    ("accent", "Accent", "Appearance"),
    ("ui_spacing", "Spacing", "Appearance"),
    ("window_grain", "Window grain", "Appearance"),
    ("window_highlight", "Corner highlight", "Appearance"),
    ("ffmpeg_path", "FFmpeg program", "Advanced"),
    ("highlight_on_login", "Highlight pointer at login", "Advanced"),
    ("overlay_fps", "Selection redraw limit (fps)", "Advanced"),
    ("history_limit", "Default history result count", "Advanced"),
];

impl Window {
    pub fn settings(&mut self) {
        let generation = self.editor_generation();
        self.dispatch(
            || {
                Ok((
                    ask(json!({"ask":"settings.list"}))?,
                    ask(json!({"ask":"workflow.list"}))?,
                    ask(json!({"ask":"uploader.list"}))?,
                    ask(json!({"ask":"tray.state"})).unwrap_or_default(),
                    ask(json!({"ask":"displays"})).unwrap_or_default(),
                    ask(json!({"ask":"text.languages"})).unwrap_or_default(),
                    ask(json!({"ask":"update.status"})).unwrap_or_default(),
                ))
            },
            move |s, result: Reply<_>| {
                if s.page != "Settings" || s.editor_generation() != generation {
                    return;
                }
                let (v, workflows, profiles, tray, displays, languages, update) = match result {
                    Ok(data) => data,
                    Err(why) => return s.fail(why),
                };
                ui::appearance_settings(&v);
                s.settings = Settings {
                    workflows: rows(&workflows, "items"),
                    profiles: rows(&profiles, "items"),
                    active: field(&profiles, "active").into(),
                    menu_items: rows(&tray, "choices"),
                    search: std::mem::take(&mut s.settings.search),
                    update,
                    ..Default::default()
                };
                let fields = items(&v, "settings");
                if let Some(actions) = fields.iter().find(|item| item["key"] == "sound_actions") {
                    s.settings.sound_actions = rows(&actions["value"], "value");
                }
                s.settings.fields = fields
                    .iter()
                    .filter(|item| item["key"] != "sound_actions" && item["key"] != "library_columns")
                    .filter_map(|item| {
                        let key = field(item, "key").to_owned();
                        let value = item["value"].clone();
                        let meaning = field(item, "meaning").to_owned();
                        let (order, &(_, title, group)) = SETTINGS.iter().enumerate().find(|(_, (name, _, _))| *name == key)?;
                        let mut choices: Vec<_> = items(item, "choices")
                            .iter()
                            .map(|choice| (field(choice, "value").to_owned(), field(choice, "title").to_owned()))
                            .collect();
                        if key == "toast_display" {
                            choices.extend(items(&displays, "displays").iter().map(|d| (d["id"].to_string(), field(d, "name").to_owned())));
                        }
                        if key == "text_language" {
                            choices.extend(items(&languages, "languages").iter().filter_map(|v| {
                                let code = v.as_str()?;
                                let name = languages["names"][code].as_str()?;
                                Some((code.to_owned(), name.to_owned()))
                            }));
                        }
                        if key == "default_workflow" {
                            choices = vec![(String::new(), "Use settings below".into())];
                            choices.extend(s.settings.workflows.iter().map(|workflow| {
                                let name = field(workflow, "name").to_owned();
                                (name.clone(), name)
                            }));
                        }
                        let edit = TextEdit::new(setting_text(&key, &value));
                        Some(Setting {
                            search: format!("{group}\n{title}\n{meaning}\n{key}").to_lowercase(),
                            title: title.to_owned(),
                            key,
                            meaning,
                            group,
                            order,
                            choices,
                            kind: field(item, "kind").to_owned(),
                            cleared: None,
                            edit,
                            value,
                            builtins: item["builtins"].clone(),
                        })
                    })
                    .collect();
                s.settings.fields.sort_by_key(|field| field.order);
            },
        )
    }
    fn invalid_setting(&mut self, index: usize, why: String, tool: Option<&'static str>) {
        self.failed_at(self.settings.fields.get(index).map_or_else(|| "clash-uploader".into(), |item| format!("clash-{}", item.key)));
        if let Some(tool) = tool {
            self.settings.selection_error = Some((tool, why));
        } else {
            self.settings.errors.insert(index, why);
        }
    }

    fn save_setting(&mut self, index: usize, tx: &mut Tx) {
        let Some(item) = self.settings.fields.get(index) else { return };
        let key = item.key.clone();
        let value = match item.kind.as_str() {
            "boolean" => json!(item.value != true),
            "string" => json!(item.edit.text),
            "integer" | "number" => match numeric_value(&key, &item.kind, &item.edit.text) {
                Some(value) => value,
                None => {
                    self.invalid_setting(index, "Enter a number.".into(), None);
                    return;
                }
            },
            _ => match serde_json::from_str(&item.edit.text) {
                Ok(value) => value,
                Err(_) => {
                    self.invalid_setting(index, "Enter a valid value.".into(), None);
                    return;
                }
            },
        };
        self.write_setting(index, value, false, tx)
    }

    pub(super) fn undo_setting(&mut self, tx: &mut Tx) {
        if let Some((index, previous)) = self.settings.undo.clone() {
            if index == self.settings.fields.len() {
                if let Some(id) = previous.as_str() {
                    self.choose_uploader(id.to_owned(), true);
                }
            } else {
                self.write_setting(index, previous, true, tx);
            }
        }
    }

    fn choose_uploader(&mut self, id: String, undo: bool) {
        let index = self.settings.fields.len();
        if !self.settings.writing.insert(index) {
            return;
        }
        self.request(json!({"ask":"uploader.set","id":id}), move |s, result| {
            s.settings.writing.remove(&index);
            match result {
                Ok(reply) => {
                    s.settings.errors.remove(&index);
                    s.settings.active = field(&reply, "id").into();
                    if undo {
                        s.settings.undo = None;
                    } else if reply["changed"] == true {
                        s.settings.undo = Some((index, reply["previous"].clone()));
                    }
                }
                Err(why) => {
                    s.invalid_setting(index, why, None);
                }
            }
        })
    }

    fn write_setting(&mut self, index: usize, value: Value, undo: bool, tx: &mut Tx) {
        let Some(item) = self.settings.fields.get(index) else { return };
        if !self.settings.writing.insert(index) {
            return;
        }
        let key = item.key.clone();
        let requested = key.clone();
        let expected = item.value.clone();
        let edit = item.edit.text.clone();
        let selection = self.settings.selection_key.filter(|&(i, _)| i == index && !undo).map(|(_, tool)| (tool, field(&value, tool).to_owned()));
        if self.settings.folder == Some(index) || tx.focused().is_some_and(|id| id.starts_with("choose-") || id.starts_with("clear-hotkey_")) {
            tx.focus_when_shown(format!("setting-{key}"), true);
        }
        self.settings.folder = None;
        self.run(
            move || {
                let result = (|| {
                    let previous = if undo { ask(json!({"ask":"settings.get","key":key}))?["value"].clone() } else { expected };
                    ask(json!({"ask":"settings.set","key":key,"value":value,"if_value":previous}))
                })();
                let current = result.is_err().then(|| ask(json!({"ask":"settings.get","key":key})).ok()).flatten();
                Ok((result, current))
            },
            move |s, (result, current)| {
                s.settings.writing.remove(&index);
                let Some(item) = s.settings.fields.get_mut(index).filter(|item| item.key == requested) else { return };
                let reply = match result {
                    Ok(v) => v,
                    Err(mut why) => {
                        if let Some(current) = current {
                            item.value = current["value"].clone();
                            ui::appearance_setting(&requested, &item.value);
                            if why == "This setting changed. Reload Settings and try again." {
                                why = "This setting changed elsewhere. Revert to the current value or try again.".into();
                            }
                        }
                        if requested.starts_with("hotkey_") && why.starts_with("macOS could not register ") {
                            why = format!("macOS couldn’t register {}.", symbols(&edit));
                        }
                        if let Some((tool, chord)) = selection {
                            item.edit = TextEdit::new(setting_text(&item.key, &item.value));
                            if let Some(&used) = SELECTION_SHORTCUTS.iter().find(|&&id| selection_keys(item, id).any(|key| key == chord)) {
                                why = format!("{} is in use by {}.", symbols(&chord), selection_tool_name(used));
                            }
                            s.invalid_setting(index, why, Some(tool));
                            return;
                        }
                        s.invalid_setting(index, why, None);
                        return;
                    }
                };
                s.settings.errors.remove(&index);
                if requested == "overlay_shortcuts" {
                    s.settings.selection_error = None;
                }
                if let Some(actions) = reply["sound_actions"].as_array() {
                    s.settings.sound_actions = actions.clone();
                }
                let previous = &reply["previous"];
                let next = &reply["value"];
                if undo {
                    s.settings.undo = None;
                } else if previous != next {
                    s.settings.undo = Some((index, previous.clone()));
                }
                if requested.starts_with("hotkey_") && previous != next {
                    item.cleared = (next == "").then(|| display(previous));
                }
                if requested.starts_with("hotkey_") {
                    s.library.prefs[&requested] = next.clone();
                }
                item.value = next.clone();
                ui::appearance_setting(&requested, &item.value);
                if item.edit.text == edit {
                    item.edit = TextEdit::new(setting_text(&item.key, &item.value));
                }
            },
        )
    }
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
pub(super) fn escape(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if record(s, e, tx) { return true; }
    let settings = &mut s.settings;
    let target = if let Some(i) = settings.folder.take() {
        let item = &mut settings.fields[i];
        item.edit = TextEdit::new(setting_text(&item.key, &item.value));
        settings.errors.remove(&i);
        "edit-folder".to_owned()
    } else if std::mem::take(&mut settings.accent_open) {
        "accent-swatches".to_owned()
    } else if let Some(i) = settings.choices {
        let key = settings.fields.get(i).map_or("default_uploader", |item| item.key.as_str());
        if let Some(name) = settings.pointer.take() {
            let prefix = if key == "overlay_buttons" { "selection-click" } else { "toast-click" };
            format!("{prefix}-{name}")
        } else if let Some(ext) = settings.route.take() {
            if ext.is_empty() { "add-upload-type".into() } else { format!("upload-type-{ext}") }
        } else {
            settings.choices = None;
            format!("setting-{key}")
        }
    } else {
        return false;
    };
    tx.focus_when_shown(target, true);
    true
}

pub fn record(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if editor::settings_key(s, e, tx) {
        return true;
    }
    if let Some((index, tool)) = s.settings.selection_key {
        s.settings.selection_error = None;
        if e.key == Key::Escape {
            s.settings.selection_key = None;
            tx.focus_when_shown(format!("selection-key-{tool}"), true);
            return true;
        }
        if let Some(key) = editor::shortcut(e, tx) {
            let mut values = s.settings.fields[index].value.as_object().cloned().unwrap_or_default();
            values.remove(selection_binding(&s.settings.fields[index].value, tool));
            if key != "delete" {
                let letter = key.strip_prefix("shift+").unwrap_or(&key);
                if letter.len() != 1 || !letter.as_bytes()[0].is_ascii_lowercase() {
                    s.invalid_setting(index, "Press a letter, with or without Shift.".into(), Some(tool));
                    return true;
                }
                values.insert(tool.into(), json!(key));
            }
            change_value(s, index, json!(values), tx);
            s.settings.selection_key = None;
            tx.focus_when_shown(format!("selection-key-{tool}"), true);
        }
        return true;
    }
    let Some(i) = s.settings.recording else { return false };
    s.settings.recording = None;
    let shortcut = match e.key {
        Key::Escape => return true,
        Key::Delete | Key::Backspace => String::new(),
        _ => match chord(e) {
            Some(v) => v,
            None => {
                s.invalid_setting(i, "Include ⌘, ⌃ or ⌥".into(), None);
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
            s.invalid_setting(i, format!("{} is in use by {name}.", symbols(&shortcut)), None);
            return true;
        }
    }
    s.settings.fields[i].edit = TextEdit::new(shortcut);
    s.save_setting(i, tx);
    true
}
const FRIENDLY_NUMBERS: &[(&str, i64, &str)] = &[
    ("record_countdown", -1, "Automatic"),
    ("library_scrollbar", 0, "System"),
    ("overlay_fps", 0, "Display rate"),
    ("toast_seconds", 0, "Keep open"),
    ("toast_fade_ms", 0, "Instant"),
];

fn setting_text(key: &str, value: &Value) -> String {
    FRIENDLY_NUMBERS
        .iter()
        .find(|(name, number, _)| *name == key && value.as_i64() == Some(*number))
        .map_or_else(|| display(value), |(_, _, title)| (*title).into())
}

fn numeric_value(key: &str, kind: &str, text: &str) -> Option<Value> {
    let text = text.trim();
    if let Some((_, number, _)) = FRIENDLY_NUMBERS.iter().find(|(name, _, title)| *name == key && title.eq_ignore_ascii_case(text)) {
        return Some(json!(number));
    }
    let normalized = text.replace(',', ".");
    if kind == "integer" {
        let whole = match normalized.split_once('.') {
            Some((whole, fraction)) if !fraction.is_empty() && fraction.bytes().all(|byte| byte == b'0') => whole,
            _ => &normalized,
        };
        return whole.parse::<i64>().ok().map(|value| json!(value));
    }
    normalized.parse::<f64>().ok().filter(|value| value.is_finite()).map(|value| json!(value))
}

pub(super) fn refresh_values(s: &mut Window, reply: &Value) {
    for row in items(reply, "settings") {
        if let Some(item) = s.settings.fields.iter_mut().find(|item| item.key == field(row, "key")) {
            item.value = row["value"].clone();
            item.edit = TextEdit::new(setting_text(&item.key, &item.value));
        }
    }
}

pub(super) fn follow_values(s: &mut Window, reply: &Value) {
    for row in items(reply, "settings") {
        if let Some(item) = s.settings.fields.iter_mut().find(|item| item.key == field(row, "key"))
            && item.value != row["value"]
            && item.edit.text == setting_text(&item.key, &item.value)
        {
            item.value = row["value"].clone();
            item.edit = TextEdit::new(setting_text(&item.key, &item.value));
        }
    }
}

fn sound_choice(key: &str) -> bool {
    matches!(key, "sound_capture" | "sound_copy" | "sound_share" | "sound_error")
}

fn selector(k: Look, key: &str, title: &str, shown: &str, open: bool, i: usize) -> El {
    let text = library_text(shown);
    control(k, &format!("setting-{key}"), &format!("{title}, {shown}"), move |s, _| {
        s.settings.choices = (!open).then_some(i);
        s.settings.options = Directory::default();
    })
    .expanded(open)
    .w_full()
    .px(9.)
    .gap(6.)
    .fill(k.mat)
    .justify_between()
    .child(k.label(&text, k.ink, 13., 500.).truncate_middle().min_w(0.).help_when_truncated(text))
    .child(rune::icon(&icons::CHEVRONDOWN, 13.).color(k.soft))
}

fn menu(s: &Window, k: Look, i: usize, active: &str, w: f32) -> El {
    let profile = i == s.settings.fields.len();
    let key = if profile { "default_uploader" } else { s.settings.fields[i].key.as_str() };
    let shown = if profile {
        if active.is_empty() {
            "None"
        } else if s.settings.profiles.iter().any(|v| v == active) {
            active
        } else {
            "Choose…"
        }
    } else {
        s.settings.fields[i].choices.iter().find(|(value, _)| value == active).map_or(
            if matches!(key, "overlay_format_template" | "overlay_info_template") {
                "Custom format"
            } else if key == "text_language" || key == "toast_display" {
                "Unavailable"
            } else {
                "Choose…"
            },
            |(_, title)| title.as_str(),
        )
    };
    let title = if profile { "Default uploader" } else { &s.settings.fields[i].title };
    let open = s.settings.choices == Some(i);
    let mut choices = col().gap(4.).w(w).child(selector(k, key, title, shown, open, i));
    if !open {
        return choices;
    }
    let names: Vec<_> = if profile {
        s.settings.profiles.iter().filter_map(Value::as_str).map(|name| (name, name)).collect()
    } else {
        s.settings.fields[i].choices.iter().map(|(name, title)| (name.as_str(), title.as_str())).collect()
    };
    if names.is_empty() {
        return choices.child(button(k, "manage-uploaders", "Add uploader…", false, |s, _| s.go("Uploaders")));
    }
    let options = &s.settings.options;
    let indices = options.matches(names.iter().map(|(_, title)| *title));
    if names.len() > PAGE_SIZE {
        choices = choices.child(options.toolbar(k, "options", indices.len(), |s| &mut s.settings.options, |_| {}));
    }
    let mut menu = col().w_full().gap(4.).key(format!("options-{key}")).panel(k, 0.5, 0.);
    if indices.len() > 6 {
        menu = menu.h(204.).scroll(rune::ScrollSpec::default()).scroll_edge_fade(8.);
    }
    for index in indices.into_iter().skip(options.start).take(PAGE_SIZE) {
        let (name, title) = names[index];
        let value = name.to_owned();
        menu = menu.child(
            control(k, &format!("choose-{key}-{name}"), title, move |s, tx| {
                s.settings.choices = None;
                if profile {
                    tx.focus_when_shown("setting-default_uploader", true);
                    s.choose_uploader(value.clone(), false)
                } else {
                    s.settings.fields[i].edit = TextEdit::new(value.clone());
                    s.save_setting(i, tx)
                }
            })
            .a11y_selected(name == active)
            .w_full()
            .justify_start()
            .px(9.)
            .child(k.label(if name == active { "✓" } else { "" }, k.focus, 13., 600.).w(18.).a11y_hidden())
            .child(
                k.label(&library_text(title), if name == active { k.focus } else { k.ink }, 13., 500.)
                    .min_w(0.)
                    .truncate_middle()
                    .help_when_truncated(library_text(title)),
            ),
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
    let mut menu = col().gap(4.).w(w).child(selector(k, &item.key, &item.title, &shown, open, i).help(item.meaning.clone()));
    if open {
        for &(value, title) in choices {
            let key = format!("choose-{}-{value}", item.key);
            menu = menu.child(
                button(k, &key, title, active == Some(value), move |s, tx| {
                    s.settings.choices = None;
                    s.settings.fields[i].edit = TextEdit::new(value.to_string());
                    s.save_setting(i, tx)
                })
                .a11y_selected(active == Some(value))
                .w_full()
                .justify_start(),
            )
        }
    }
    menu
}

pub fn poll(s: &mut Window, now: f64, tx: &mut Tx) -> bool {
    if s.page != "Settings" || !s.settings.update.is_object() {
        return false;
    }
    let active = matches!(field(&s.settings.update, "phase"), "checking" | "downloading" | "ready" | "waiting" | "installing");
    let every = if active { 0.4 } else { 4. };
    if now >= s.settings.update_at && s.pending == 0 {
        s.settings.update_at = now + every;
        s.dispatch(
            || ask(json!({"ask":"update.status"})),
            |s, reply: Reply<Value>| {
                if let Ok(reply) = reply {
                    s.settings.update = reply;
                }
            },
        );
    }
    tx.wake_after(std::time::Duration::from_secs_f64(every));
    false
}

fn update_ask(s: &mut Window, request: Value) {
    s.request(request, |s, reply| match reply {
        Ok(reply) if reply["phase"].is_string() => {
            s.settings.update = reply;
            s.settings.update_at = 0.;
        }
        Ok(_) => {}
        Err(why) => s.fail(why),
    });
}

fn update_row(update: &Value, k: Look) -> El {
    let phase = field(update, "phase").to_owned();
    let version = field(update, "current").to_owned();
    let mut tail = row().center_y().gap(6.).min_w(0.);
    let note = match phase.as_str() {
        "idle" | "error" => String::new(),
        "current" => "Up to date".into(),
        "notify" => format!("{} available", field(update, "version")),
        _ => field(update, "note").to_owned(),
    };
    if !note.is_empty() {
        let bright = matches!(phase.as_str(), "available" | "notify" | "ready");
        tail = tail.child(k.label(&note, if bright { k.focus } else { k.soft }, 13., 500.).key("update-note").role("status").live_region(rune::LiveRegion::Polite).mr(6.));
    }
    if matches!(phase.as_str(), "checking" | "downloading" | "ready" | "waiting") {
        tail = tail.child(button(k, "update-cancel", "Cancel", false, |s, _| update_ask(s, json!({"ask":"update.cancel"}))));
    }
    let action = field(update, "action").to_owned();
    let request = match action.as_str() {
        "Update" => json!({"ask":"update.install","version":field(update, "version")}),
        "Restart" => json!({"ask":"update.restart"}),
        "View release" => json!({"ask":"update.open","page":"notes","front":true}),
        _ => json!({"ask":"update.check"}),
    };
    if !action.is_empty() && field(update, "method") != "development" {
        let primary = matches!(action.as_str(), "Update" | "Restart");
        tail = tail.child(button(k, "update-action", &action, primary, move |s, _| update_ask(s, request.clone())));
    }
    row()
        .w_full()
        .center_y()
        .justify_between()
        .child(
            row()
                .center_y()
                .gap(4.)
                .child(
                    control(k, "update-version", &format!("Shatter {version}, check for updates"), |s, _| update_ask(s, json!({"ask":"update.check"})))
                        .help("Check for updates")
                        .ml(-6.)
                        .px(6.)
                        .child(k.label(&format!("Shatter {version}"), k.ink, 14., 400.)),
                )
                .child(
                    control(k, "update-site", "WLKR.SI", |s, _| update_ask(s, json!({"ask":"update.open","page":"site","front":true})))
                        .role("link")
                        .px(6.)
                        .child(k.label("WLKR.SI ↗", k.soft, 13., 400.)),
                ),
        )
        .child(tail)
}

fn update_detail(update: &Value, k: Look) -> Option<El> {
    let (words, bad) = match field(update, "phase") {
        "error" => (field(update, "problem"), true),
        "waiting" => (field(update, "waiting_for"), false),
        "notify" => (field(update, "command"), false),
        _ => return None,
    };
    (!words.is_empty()).then(|| {
        let line = if bad { k.failure(words) } else { k.status(words, 13.) };
        line.key("update-detail").wrap_anywhere()
    })
}

fn setting_label(k: Look, title: &str) -> El {
    k.label(title, k.ink, 14., 400.).wrap().min_w(0.).self_start().min_h(k.field_height()).align_y(rune::Align::Center)
}

fn disclosure(k: Look, item: &Setting, label: &str, open: bool, i: usize, w: f32) -> El {
    control(k, &format!("setting-{}", item.key), &format!("{}, {label}", item.title), move |s, _| {
        s.settings.choices = if open { None } else { Some(i) };
        s.settings.pointer = None;
        s.settings.selection_key = None;
        s.settings.route = None;
    })
    .expanded(open)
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
    let items: Vec<(&str, &str, bool)> = if hidden {
        s.settings.menu_items.iter().map(|row| (field(row, "name"), field(row, "title"), row["child"] == true)).collect()
    } else {
        vec![("edit", "Edit", false), ("copy", "Copy", false), ("pin", "Pin", false), ("close", "Close", false)]
    };
    let current = item.value.as_array().map(Vec::as_slice).unwrap_or_default();
    let count = items.iter().filter(|(key, _, _)| hidden != current.iter().any(|v| v == *key)).count();
    let label = format!("{count} of {} shown", items.len());
    let mut list = col().w(w).gap(4.).child(disclosure(k, item, &label, open, i, w));
    if open {
        let mut panel = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (key, label, child) in items {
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
                .pl(if child { 24. } else { 9. })
                .pr(9.)
                .child(k.label(label, k.ink, 13., 500.).min_w(0.).truncate())
                .child(k.label(if selected { "✓" } else { "" }, k.focus, 13., 600.).a11y_hidden()),
            )
        }
        list = list.child(panel);
    }
    list
}

fn change_value(s: &mut Window, i: usize, value: Value, tx: &mut Tx) {
    s.settings.fields[i].edit = TextEdit::new(value.to_string());
    s.save_setting(i, tx)
}

fn pointer_actions(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let selection = item.key == "overlay_buttons";
    let open = s.settings.choices == Some(i);
    let mut list = col().w(w).gap(4.).child(disclosure(k, item, "Configure…", open, i, w));
    let actions: &[(&str, &str)] = if selection {
        &[
            ("primary", "Select area"),
            ("secondary", "Remove mark"),
            ("toggle", "Switch tool"),
            ("undo", "Undo"),
            ("hide", "Hide tools"),
            ("more", "More tools"),
            ("cancel", "Cancel selection"),
            ("none", "None"),
        ]
    } else {
        &[("open", "Open"), ("edit", "Edit"), ("copy", "Copy"), ("pin", "Pin"), ("close", "Close"), ("none", "None")]
    };
    let defaults = if selection { ["primary", "secondary", "toggle", "none", "none"] } else { ["open", "none", "none", "none", "none"] };
    let buttons = [("left", "Left"), ("right", "Right"), ("middle", "Middle"), ("back", "Back"), ("forward", "Forward")];
    let prefix = if selection { "selection-click" } else { "toast-click" };
    if open {
        let mut panel = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (slot, (name, title)) in buttons.into_iter().enumerate() {
            let default = defaults[slot];
            let value = item.value[name].as_str().unwrap_or(default);
            let label = actions.iter().find(|(action, _)| *action == value).map_or("None", |(_, label)| *label);
            let expanded = s.settings.pointer == Some(name);
            panel = panel.child(
                control(k, &format!("{prefix}-{name}"), &format!("{title}, {label}"), move |s, _| {
                    s.settings.pointer = if expanded { None } else { Some(name) };
                })
                .w_full()
                .px(9.)
                .justify_between()
                .expanded(expanded)
                .child(k.label(title, k.ink, 13., 500.))
                .child(k.label(label, k.soft, 13., 400.)),
            );
            if expanded {
                for &(action, label) in actions {
                    panel = panel.child(
                        control(k, &format!("{prefix}-{name}-{action}"), label, move |s, tx| {
                            s.settings.pointer = None;
                            let mut values = s.settings.fields[i].value.clone();
                            if selection {
                                let previous = values[name].as_str().unwrap_or(default).to_owned();
                                if action == "primary" {
                                    for (slot, (other, _)) in buttons.into_iter().enumerate() {
                                        if other != name && values[other].as_str().unwrap_or(defaults[slot]) == "primary" {
                                            values[other] = json!(previous);
                                        }
                                    }
                                } else if previous == "primary" {
                                    values[if name == "left" { "right" } else { "left" }] = json!("primary");
                                }
                            }
                            tx.focus_when_shown(format!("{prefix}-{name}"), true);
                            values[name] = json!(action);
                            change_value(s, i, values, tx)
                        })
                        .w_full()
                        .a11y_selected(value == action)
                        .pl(20.)
                        .child(k.label(if value == action { "✓" } else { "" }, k.focus, 13., 600.).w(18.).a11y_hidden())
                        .justify_start()
                        .child(k.label(label, if value == action { k.focus } else { k.ink }, 13., 500.)),
                    );
                }
            }
        }
        list = list.child(panel);
    }
    list
}

const SELECTION_SHORTCUTS: &[&str] = &[
    "rectangle",
    "ellipse",
    "freehand",
    "ruler",
    "picker",
    "select",
    "arrow",
    "rect",
    "text",
    "marker",
    "pixelate",
    "redact",
    "line",
    "oval",
    "pen",
    "step",
    "cursor",
    "blur",
    "magnify",
    "clone",
    "erase",
    "spotlight",
    "callout",
    "emoji",
];

const SELECTION_ORDER: &[(&str, &str)] = &[
    ("select", "Select"),
    ("arrow", "Arrow"),
    ("box", "Rectangle mark"),
    ("text", "Text"),
    ("pen", "Pen"),
    ("highlight", "Highlighter"),
    ("pixelate", "Pixelate"),
    ("cover", "Redact"),
    ("undo", "Undo"),
    ("copy", "Copy"),
    ("save", "Save"),
    ("pin", "Pin"),
    ("share", "Share"),
    ("edit", "Edit"),
    ("more", "More"),
    ("return", "Take picture"),
    ("capture", "Capture"),
    ("ruler", "Ruler"),
    ("picker", "Color picker"),
    ("rectangle", "Select rectangle"),
    ("ellipse", "Select ellipse"),
    ("freehand", "Select freehand"),
    ("saved", "Saved areas"),
    ("add", "Add area"),
    ("remove-area", "Remove area"),
    ("joined", "Join areas"),
    ("separate", "Separate areas"),
    ("crosshair", "Crosshair"),
    ("loupe", "Loupe"),
    ("geometry", "Copy dimensions"),
    ("fit-content", "Fit to content"),
    ("toolbar", "Toolbar size"),
    ("aspect", "Aspect ratio"),
    ("lock", "Lock selection"),
    ("off", "Turn off"),
    ("save-size", "Save size"),
    ("hex", "Hex"),
    ("rgb", "RGB"),
    ("hsl", "HSL"),
    ("oklch", "OKLCH"),
    ("hsv", "HSV"),
    ("cmyk", "CMYK"),
    ("alpha", "Alpha"),
    ("decimal", "Decimal"),
    ("template", "Custom format"),
    ("sliders", "Sliders"),
    ("palette", "Color palette"),
];

fn selection_tool_name(id: &str) -> &'static str {
    match id {
        "oval" => "Draw ellipse",
        "rect" => "Draw rectangle",
        "clone" => "Clone",
        _ => SELECTION_ORDER
            .iter()
            .find(|(name, _)| *name == id)
            .map(|(_, title)| *title)
            .or_else(|| editor::tool_name(id))
            .unwrap_or("Selection tool"),
    }
}

fn selection_binding<'a>(value: &Value, tool: &'a str) -> &'a str {
    match tool {
        "rect" if value["box"].is_string() => "box",
        "marker" if value["highlight"].is_string() => "highlight",
        "redact" if value["cover"].is_string() => "cover",
        _ => tool,
    }
}

fn selection_keys<'a>(item: &'a Setting, tool: &'static str) -> impl Iterator<Item = &'a str> {
    line::strings(&item.builtins, tool).chain(item.value[selection_binding(&item.value, tool)].as_str())
}

fn matches_selection_tool(item: &Setting, tool: &str, terms: &[&str]) -> bool {
    let name = selection_tool_name(tool).to_lowercase();
    terms.iter().all(|term| item.search.contains(*term) || name.contains(*term) || tool.contains(*term))
}

fn selection_shortcuts(s: &Window, k: Look, i: usize, item: &Setting, w: f32, terms: &[&str]) -> El {
    let open = s.settings.choices == Some(i);
    let filtered = terms.iter().any(|term| !item.search.contains(*term));
    let mut body = col().w(w).gap(4.);
    if !filtered {
        let label = match item.value.as_object().map_or(0, |map| map.len()) {
            0 => "Default shortcuts".to_owned(),
            1 => "1 additional shortcut".to_owned(),
            count => format!("{count} additional shortcuts"),
        };
        body = body.child(disclosure(k, item, &label, open, i, w));
    }
    if open || filtered {
        let mut list = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for &tool in SELECTION_SHORTCUTS.iter().filter(|&&tool| !filtered || matches_selection_tool(item, tool, terms)) {
            let title = selection_tool_name(tool);
            let current = s.settings.selection_key == Some((i, tool));
            let label = if current { "Press a key…".into() } else { selection_keys(item, tool).map(symbols).collect::<Vec<_>>().join(" / ") };
            let error = s.settings.selection_error.as_ref().filter(|(id, _)| *id == tool);
            list = list.child(
                control(k, &format!("selection-key-{tool}"), &format!("{title}, {label}"), move |s, tx| {
                    if s.settings.writing.contains(&i) {
                        return;
                    }
                    tx.blur();
                    s.settings.recording = None;
                    s.settings.errors.remove(&i);
                    s.settings.selection_error = None;
                    s.settings.selection_key = (!current).then_some((i, tool));
                })
                .invalid(error.is_some())
                .help(if item.value[selection_binding(&item.value, tool)].is_string() {
                    "Change the extra shortcut or press Delete to remove it"
                } else {
                    "Add a shortcut"
                })
                .w_full()
                .px(9.)
                .justify_between()
                .child(k.label(title, k.ink, 13., 500.).min_w(0.).truncate())
                .child(k.label(&label, if current { k.focus } else { k.soft }, 13., 500.)),
            );
            if let Some((_, why)) = error {
                list = list.child(k.failure(&library_text(why)).key("clash-overlay_shortcuts").px(9.).wrap_anywhere());
            }
        }
        body = body.child(list)
    }
    body
}

fn selection_order(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let open = s.settings.choices == Some(i);
    let entries = item.value.as_array().map(Vec::as_slice).unwrap_or_default();
    let label = if entries.is_empty() { "Default order".into() } else { format!("{} shown first", entries.len()) };
    let mut body = col().w(w).gap(4.).child(disclosure(k, item, &label, open, i, w));
    if open {
        let mut list = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (index, entry) in entries.iter().enumerate() {
            let tool = entry.as_str().unwrap_or_default();
            let title = SELECTION_ORDER.iter().find(|(key, _)| *key == tool).map_or("Selection tool", |(_, title)| *title);
            let mut line = row().w_full().px(9.).center_y().gap(4.).child(k.label(title, k.ink, 13., 500.).grow(1.).min_w(0.).truncate());
            for (direction, icon, target) in [
                ("earlier", &icons::CHEVRONUP, index.checked_sub(1)),
                ("later", &icons::CHEVRONDOWN, (index + 1 < entries.len()).then_some(index + 1)),
                ("remove", &icons::X, Some(index)),
            ] {
                if let Some(target) = target {
                    line = line.child(
                        glyph(k, &format!("selection-order-{direction}-{tool}"), &format!("{title}, {direction}"), icon, move |s, tx| {
                            let mut values = s.settings.fields[i].value.as_array().cloned().unwrap_or_default();
                            if index >= values.len() || target >= values.len() {
                                return;
                            }
                            if index == target {
                                values.remove(index);
                            } else {
                                values.swap(index, target);
                            }
                            change_value(s, i, json!(values), tx);
                        })
                        .size(24., 26.),
                    );
                }
            }
            list = list.child(line)
        }
        for &(tool, title) in SELECTION_ORDER.iter().filter(|(tool, _)| !entries.iter().any(|v| v == *tool)) {
            list = list.child(
                control(k, &format!("selection-order-add-{tool}"), &format!("Show {title} first"), move |s, tx| {
                    let mut values = s.settings.fields[i].value.as_array().cloned().unwrap_or_default();
                    values.push(json!(tool));
                    change_value(s, i, json!(values), tx);
                })
                .w_full()
                .px(9.)
                .justify_between()
                .child(k.label(title, k.ink, 13., 500.))
                .child(k.label("+", k.soft, 13., 600.)),
            );
        }
        body = body.child(list)
    }
    body
}

fn upload_types(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let count = item.value.as_object().map_or(0, |map| map.len());
    let label = if count == 0 { "Default uploader".to_owned() } else { format!("{count} file types") };
    let open = s.settings.choices == Some(i);
    let mut list = col().w(w).gap(4.).child(disclosure(k, item, &label, open, i, w));
    if !open {
        return list;
    }
    let mut panel = col().w_full().gap(4.).panel(k, 0.5, 0.);
    for (ext, uploader) in item.value.as_object().into_iter().flatten() {
        let name = uploader.as_str().filter(|id| s.settings.profiles.iter().any(|v| v == *id)).unwrap_or("Unavailable");
        let ext = ext.to_owned();
        let change = ext.clone();
        let remove = ext.clone();
        panel = panel.child(
            row()
                .w_full()
                .center_y()
                .gap(5.)
                .child(k.label(&ui::format_name(&ext), k.ink, 13., 600.).w(64.).truncate())
                .child(
                    control(k, &format!("upload-type-{ext}"), &format!("{ext}, {name}"), move |s, _| s.settings.route = Some(change.clone()))
                        .grow(1.)
                        .px(6.)
                        .fill(k.mat)
                        .child(k.label(name, k.ink, 13., 500.).min_w(0.).truncate()),
                )
                .child(glyph(k, &format!("remove-upload-type-{ext}"), "Use default uploader", &icons::X, move |s, tx| {
                    let mut values = s.settings.fields[i].value.as_object().cloned().unwrap_or_default();
                    values.remove(&remove);
                    s.settings.route = None;
                    change_value(s, i, json!(values), tx)
                })),
        );
    }
    if let Some(ext) = &s.settings.route {
        if ext.is_empty() {
            panel = panel.child(field_box(
                k,
                w - 12.,
                k.prompted(&s.settings.extension, "upload-extension", "File extension")
                    .spellcheck(false)
                    .on_edit(|s: &mut Window| &mut s.settings.extension),
            ))
        }
        for profile in s.settings.profiles.iter().filter_map(Value::as_str) {
            let id = profile.to_owned();
            panel = panel.child(
                control(k, &format!("choose-upload-type-{profile}"), profile, move |s, tx| {
                    let Some(routing) = s.settings.route.as_deref() else { return };
                    let ext = if routing.is_empty() {
                        s.settings.extension.text.trim().trim_start_matches('.').to_ascii_lowercase()
                    } else {
                        routing.into()
                    };
                    if ext.is_empty() || ext.len() > 16 || !ext.bytes().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit()) {
                        s.fail("Enter a file extension such as png.".into());
                        return;
                    }
                    let mut values = s.settings.fields[i].value.as_object().cloned().unwrap_or_default();
                    values.insert(ext, json!(id));
                    s.settings.route = None;
                    change_value(s, i, json!(values), tx)
                })
                .w_full()
                .px(9.)
                .justify_start()
                .child(k.label(profile, k.ink, 13., 500.).truncate()),
            );
        }
    } else if s.settings.profiles.is_empty() {
        panel = panel.child(button(k, "manage-upload-type", "Add uploader…", false, |s, _| s.go("Uploaders")));
    } else {
        panel = panel.child(button(k, "add-upload-type", "Add file type…", false, |s, tx| {
            s.settings.extension = TextEdit::new("");
            s.settings.route = Some(String::new());
            tx.focus_when_shown("upload-extension", true);
        }));
    }
    list = list.child(panel);
    list
}

fn sound_options(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let tones = &item.choices;
    let action = item.key.trim_start_matches("sound_").to_owned();
    let current = if s.settings.sound_actions.iter().any(|v| v == &action) { item.value.as_str().unwrap_or("default") } else { "none" };
    let label = tones.iter().find(|(tone, _)| tone == current).map_or("Default", |(_, label)| label.as_str());
    let key = &item.key;
    let open = s.settings.choices == Some(i);
    let mut list = col().w(w).gap(4.).child(disclosure(k, item, label, open, i, w));
    if open {
        let mut panel = col().w_full().gap(3.).panel(k, 0.5, 0.);
        for (tone, label) in tones {
            let chosen = tone.to_owned();
            panel = panel.child(
                control(k, &format!("choose-{key}-{tone}"), label, move |s, tx| {
                    s.settings.choices = None;
                    s.settings.fields[i].edit = TextEdit::new(&chosen);
                    s.save_setting(i, tx)
                })
                .w_full()
                .px(9.)
                .justify_start()
                .a11y_selected(tone == current)
                .child(k.label(if tone == current { "✓" } else { "" }, k.focus, 13., 600.).w(18.).a11y_hidden())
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
                                move || {
                                    line::file_command(&["sound", "import", &action, &path.to_string_lossy()])?;
                                    ask(json!({"ask":"settings.get","key":format!("sound_{action}")}))
                                },
                                move |s, reply| {
                                    if let Some(actions) = reply["sound_actions"].as_array() {
                                        s.settings.sound_actions = actions.clone();
                                    }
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

fn accent_options(s: &Window, k: Look, i: usize, item: &Setting, w: f32) -> El {
    let open = s.settings.accent_open;
    let input = k
        .entry(&item.edit, "setting-accent", "Accent")
        .placeholder("Default", k.soft)
        .spellcheck(false)
        .on_edit_opt(move |s: &mut Window| s.settings.fields.get_mut(i).map(|setting| &mut setting.edit))
        .on_submit(move |s: &mut Window, tx| s.save_setting(i, tx))
        .on_input_change(move |s: &mut Window, _| {
            s.settings.errors.remove(&i);
        })
        .on_focus_change(move |s: &mut Window, focus, tx| {
            if !focus && s.page == "Settings" && !s.settings.errors.contains_key(&i) && s.settings.fields.get(i).is_some_and(|v| v.edit.text != setting_text(&v.key, &v.value)) {
                s.save_setting(i, tx)
            }
        });
    let swatch = control(k, "accent-swatches", "Choose accent", move |s, _| s.settings.accent_open = !open)
        .size(24., 24.)
        .expanded(open)
        .help("Choose accent")
        .child(el().size(12., 12.).radius(3.).fill(k.focus));
    let mut list = col().w(w).gap(4.).child(field_box(k, w, row().w_full().center_y().gap(4.).child(swatch).child(input)));
    if open {
        let mut palette = row().w_full().gap(8.).panel(k, 0.5, 0.);
        for (name, value, color) in [
            ("Default", "", "#087D3D"),
            ("Blue", "#2467BC", "#2467BC"),
            ("Violet", "#6F54C8", "#6F54C8"),
            ("Rose", "#BF4773", "#BF4773"),
            ("Amber", "#AA6B13", "#AA6B13"),
        ] {
            palette = palette.child(
                control(k, &format!("accent-{}", name.to_lowercase()), name, move |s, tx| {
                    s.settings.accent_open = false;
                    tx.focus_when_shown("accent-swatches", true);
                    s.settings.fields[i].edit = TextEdit::new(value);
                    s.save_setting(i, tx)
                })
                .size(30., 28.)
                .help(name)
                .a11y_selected(item.value == value)
                .border(2., if item.value == value { k.ink } else { rune::Color::TRANSPARENT })
                .child(el().size(16., 16.).radius(3.).fill(rune::hex(color).unwrap())),
            );
        }
        list = list.child(palette);
    }
    list
}

impl Settings {
    pub(super) fn lit(&self) -> bool {
        self.lit
    }

    fn strength(&mut self, i: usize, value: f32) {
        let Some(item) = self.fields.get_mut(i) else { return };
        let value = json!(value.round().clamp(0., 100.) as i64);
        ui::appearance_setting(&item.key, &value);
        item.edit = TextEdit::new(value.to_string());
        self.lit = item.key == "window_highlight";
    }
}

fn strength(k: Look, i: usize, item: &Setting, w: f32) -> El {
    let value = item.edit.text.parse::<f32>().unwrap_or_default().clamp(0., 100.);
    let number = 44. * k.scale;
    let span = w - number - 24.;
    let at = value / 100. * span;
    let slider = el()
        .key(format!("setting-{}", item.key))
        .label(format!("{} {value:.0}%", item.title))
        .role("slider")
        .focusable(true)
        .range_value(value as f64, 0., 100.)
        .range_step(1.)
        .size(span + 12., 30.)
        .radius(4.)
        .focus_ring(2., 1., k.focus)
        .child(el().absolute(6., 13.).size(span, 4.).radius(2.).fill(k.line))
        .child(el().absolute(6., 13.).size(at, 4.).radius(2.).fill(k.ink))
        .child(el().absolute(at - 1., 8.).size(14., 14.).radius(7.).fill(k.ink))
        .on_step(move |s: &mut Window, n, tx| {
            s.settings.strength(i, value + n as f32);
            s.save_setting(i, tx)
        })
        .on_step_limit(move |s: &mut Window, end, tx| {
            s.settings.strength(i, if end { 100. } else { 0. });
            s.save_setting(i, tx)
        })
        .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
            tx.instant();
            if d.phase == Phase::Down {
                d.data = value;
            }
            s.settings.strength(i, if d.cancelled() { d.data } else { (d.x - 6.) / span * 100. });
            if d.phase == Phase::Up && !d.cancelled() {
                s.save_setting(i, tx)
            }
        });
    row().w(w).center_y().justify_between().child(slider).child(k.label(&format!("{value:.0}%"), k.ink, 13., 500.).a11y_hidden())
}

fn setting_row(s: &Window, k: Look, i: usize, item: &Setting, w: f32, terms: &[&str]) -> El {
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
    } else if item.key == "accent" {
        tail = tail.child(accent_options(s, k, i, item, w))
    } else if matches!(item.key.as_str(), "window_grain" | "window_highlight") {
        tail = tail.child(strength(k, i, item, w))
    } else if item.key == "tray_hidden" || item.key == "toast_buttons" {
        tail = tail.child(select_many(s, k, i, item, w))
    } else if matches!(item.key.as_str(), "toast_clicks" | "overlay_buttons") {
        tail = tail.child(pointer_actions(s, k, i, item, w))
    } else if item.key == "overlay_shortcuts" {
        tail = tail.child(selection_shortcuts(s, k, i, item, w, terms))
    } else if item.key == "overlay_order" {
        tail = tail.child(selection_order(s, k, i, item, w))
    } else if item.key == "upload_routes" {
        tail = tail.child(upload_types(s, k, i, item, w))
    } else if matches!(item.key.as_str(), "editor_shortcuts" | "editor_groups") {
        let shortcuts = item.key == "editor_shortcuts";
        let label = if shortcuts { "Edit shortcuts…" } else { "Arrange tools…" };
        tail = tail.child(
            button(k, &key, label, false, move |s, tx| {
                s.settings.selection_key = None;
                editor::open_settings_panel(s, shortcuts, tx);
            })
            .w(w),
        )
    } else if item.key == "record_area" {
        if let (Some(width), Some(height)) = (item.value[2].as_i64(), item.value[3].as_i64()) {
            tail = tail.child(k.label(&format!("{width} × {height} points"), k.ink, 13., 500.)).child(glyph(
                k,
                "clear-record-area",
                "Clear recording area",
                &icons::X,
                move |s, tx| change_value(s, i, json!([]), tx),
            ));
        } else {
            tail = tail.child(k.label("Ask each time", k.soft, 13., 400.));
        }
    } else if sound_choice(&item.key) {
        tail = tail.child(sound_options(s, k, i, item, w))
    } else if item.key.starts_with("hotkey_") {
        let armed = s.settings.recording == Some(i);
        let text = if armed { "Press keys…".into() } else { symbols(&display(&item.value)) };
        tail = tail.child(
            control(k, &key, &format!("{}, {text}", item.title), move |s, tx| {
                tx.blur();
                s.settings.errors.remove(&i);
                s.settings.recording = if armed { None } else { Some(i) }
            })
            .w(w - 36.)
            .fill(if armed { k.focus.alpha(0.13) } else { k.mat })
            .child(k.label(&text, k.ink, 14., 500.)),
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
    } else if !item.choices.is_empty() {
        tail = tail.child(menu(s, k, i, &display(&item.value), w))
    } else if item.key.contains("folder") && s.settings.folder != Some(i) {
        let path = display(&item.value);
        let short = path.trim_end_matches('/').rsplit('/').next().unwrap_or(&path);
        tail = tail
            .child(
                control(k, &key, &format!("{}, {short} Choose…", item.title), move |_, tx| {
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
                .gap(8.)
                .child(k.label(&library_text(short), k.ink, 13., 500.).truncate_middle().min_w(0.))
                .child(k.label("Choose…", k.soft, 12., 400.)),
            )
            .child(glyph(k, "edit-folder", "Enter path", &icons::PENLINE, move |s, tx| {
                s.settings.folder = Some(i);
                tx.focus_when_shown("folder-path", true)
            }))
    } else {
        let field = k
            .entry(&item.edit, if item.key.contains("folder") { "folder-path".into() } else { key }, &item.title)
            .invalid(s.settings.errors.contains_key(&i))
            .help(if item.edit.text.is_empty() { item.meaning.clone() } else { library_text(&item.edit.text) })
            .spellcheck(false)
            .on_edit_opt(move |s: &mut Window| s.settings.fields.get_mut(i).map(|f| &mut f.edit))
            .on_submit(move |s: &mut Window, tx| s.save_setting(i, tx))
            .on_input_change(move |s: &mut Window, _| {
                s.settings.errors.remove(&i);
            })
            .on_focus_change(move |s: &mut Window, focus, tx| {
                if !focus && s.page == "Settings" && !s.settings.errors.contains_key(&i) && s.settings.fields.get(i).is_some_and(|v| v.edit.text != setting_text(&v.key, &v.value)) {
                    s.save_setting(i, tx)
                }
            });
        tail = tail.child(field_box(k, w, field))
    }
    let line = row()
        .w_full()
        .min_h(33. + k.space())
        .center_y()
        .justify_between()
        .gap(8.)
        .child(setting_label(k, &item.title).help(item.meaning.clone()))
        .child(tail.shrink_by(0.));
    let mut body = col().key(format!("row-{}", item.key)).w_full().child(line);
    if let Some(why) = s.settings.errors.get(&i) {
        let message = library_text(why);
        let shortcut = item.key.starts_with("hotkey_");
        let action = if shortcut { "Change shortcut" } else { "Revert" };
        body = body.child(
            row()
                .w_full()
                .py(4.)
                .gap(8.)
                .center_y()
                .child(k.failure(&message).key(format!("clash-{}", item.key)).min_w(0.).grow(1.).wrap_anywhere())
                .child(button(k, &format!("revert-{}", item.key), action, false, move |s, tx| {
                    if let Some(item) = s.settings.fields.get_mut(i) {
                        if shortcut {
                            s.settings.recording = Some(i);
                            tx.focus_when_shown(format!("setting-{}", item.key), true);
                        }
                        item.edit = TextEdit::new(setting_text(&item.key, &item.value));
                    }
                    s.settings.errors.remove(&i);
                })),
        );
    }
    body
}
pub fn view(s: &Window, k: Look, width: f32) -> El {
    if let Some(panel) = editor::settings_panel(s, k, width.min(460.)) {
        return row().w_full().grow(1.).min_h(0.).child(panel);
    }
    let mut list = col().w_full().gap(18. + k.space());
    let sound = s.settings.fields.iter().any(|field| field.key == "sound" && field.value == true);
    let w = column(width);
    let query = s.settings.search.text.to_lowercase();
    let terms: Vec<_> = query
        .split_whitespace()
        .map(|word| match word {
            "screenshot" | "screenshots" => "capture",
            "ocr" => "words",
            _ => word,
        })
        .collect();
    let mut header = row().gap(10.).center_y();
    if let Some((index, _)) = s.settings.undo.as_ref() {
        let title = s.settings.fields.get(*index).map_or("Default uploader", |item| &item.title);
        header = header.child(button(k, "undo-setting", "Undo", false, Window::undo_setting).help(format!("Undo change to {title}  ⌘Z")));
    }
    let mut matches = false;
    let search = field_box(
        k,
        w,
        k.prompted(&s.settings.search, "settings-search", "Search settings")
            .spellcheck(false)
            .on_edit(|s: &mut Window| &mut s.settings.search)
            .on_input_change(|s: &mut Window, tx| {
                s.settings.choices = None;
                s.settings.recording = None;
                s.settings.selection_key = None;
                s.settings.selection_error = None;
                tx.scroll_to_instant("scroll-settings", 0., 0.);
            }),
    );
    for title in ["Updates", "After capture", "Selection", "Recording", "Editor", "Words", "Library", "Uploads", "Menu", "Sounds", "Appearance", "Advanced"] {
        let fields = s.settings.fields.iter().enumerate().filter(|(_, item)| {
            item.group == title
                && (!terms.is_empty() || title != "Sounds" || sound || item.key == "sound")
                && (terms.iter().all(|term| item.search.contains(*term))
                    || item.key == "overlay_shortcuts" && SELECTION_SHORTCUTS.iter().any(|tool| matches_selection_tool(item, tool, &terms)))
        });
        let show_uploader = title == "Uploads" && terms.iter().all(|term| "uploads default uploader".contains(*term));
        let show_version = title == "Updates" && s.settings.update.is_object() && terms.iter().all(|term| "updates version check restart".contains(*term));
        let mut fields = fields.peekable();
        if !show_uploader && !show_version && fields.peek().is_none() {
            continue;
        }
        matches = true;
        let mut body =
            col().key(format!("group-{title}")).w_full().gap(3. + k.space() / 2.).child(k.label(title, k.soft, 13., 600.).role("heading").mb(3.));
        if show_version {
            body = body.child(update_row(&s.settings.update, k)).children(update_detail(&s.settings.update, k));
        }
        for (i, item) in fields {
            body = body.child(setting_row(s, k, i, item, w, &terms));
        }
        if show_uploader {
            body = body.child(row().w_full().center_y().justify_between().child(setting_label(k, "Default uploader")).child(menu(
                s,
                k,
                s.settings.fields.len(),
                &s.settings.active,
                w,
            )));
            if let Some(why) = s.settings.errors.get(&s.settings.fields.len()) {
                body = body.child(k.failure(&library_text(why)).key("clash-uploader").wrap_anywhere());
            }
        }
        list = list.child(body)
    }
    if !matches {
        list = list.child(k.status("No matching settings", 14.));
    }
    page(k, "Settings", header.child(search), list)
}
