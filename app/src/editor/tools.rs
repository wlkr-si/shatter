use super::*;
use rune::{Align, Phase, Side, el};

const ACTIONS: &[(&str, &str)] = &[
    ("select-all", "Select all marks"),
    ("change-text", "Edit text"),
    ("duplicate", "Duplicate"),
    ("front", "Bring to front"),
    ("raise", "Move up"),
    ("lower", "Move down"),
    ("back", "Send to back"),
    ("lock", "Lock"),
    ("remove", "Remove"),
    ("clear", "Clear marks"),
    ("undo", "Undo"),
    ("redo", "Redo"),
    ("copy", "Copy"),
    ("read-words", "Read and correct words"),
    ("export", "Export"),
    ("zoom-in", "Zoom in"),
    ("zoom-out", "Zoom out"),
    ("actual-size", "Actual size"),
    ("fit", "Fit picture"),
    ("rotate-view", "Rotate view"),
    ("fit-window", "Fit window"),
    ("hide-tools", "Hide tools"),
    ("customize", "Arrange tools"),
    ("shortcuts", "Shortcuts"),
];

#[derive(Clone, Copy, PartialEq)]
pub(super) enum Panel {
    Group(usize),
    Actions,
    Context(Point),
    Layout,
    Keys,
}

#[derive(Default)]
pub(super) struct Palette {
    values: Value,
    defaults: Value,
    groups: Vec<Vec<&'static str>>,
    pub panel: Option<Panel>,
    recording: Option<(&'static str, usize)>,
    pub hidden: bool,
    pub fit: bool,
    chrome: Point,
    edge_target: Option<&'static str>,
}

impl Palette {
    pub fn load(&mut self, reply: &Value) {
        for item in line::items(reply, "settings") {
            let key = field(item, "key");
            if key.starts_with("editor_") || key == "auto_grow_canvas" {
                self.defaults[key] = item["initial"].clone();
                self.values[key] = item["value"].clone();
            }
        }
        self.groups.clear();
        let mut remaining = TOOLS.to_vec();
        for group in line::items(&self.values, "editor_groups") {
            let mut items = vec![];
            for tool in group.as_array().into_iter().flatten() {
                if let Some(i) = remaining.iter().position(|t| tool == t.0) {
                    items.push(remaining.remove(i).0);
                }
            }
            if !items.is_empty() {
                self.groups.push(items)
            }
        }
        self.groups.extend(remaining.into_iter().map(|t| vec![t.0]));
    }
    pub fn on(&self, key: &str) -> bool {
        self.values[key] == true
    }
    pub fn dismiss(&mut self) {
        self.panel = None;
        self.recording = None;
    }
    pub(super) fn recording_key(&self) -> bool {
        self.recording.is_some()
    }

    fn keys(&self, id: &str) -> &[Value] {
        self.values["editor_shortcuts"][id].as_array().or_else(|| self.defaults["editor_shortcuts"][id].as_array()).map_or(&[], Vec::as_slice)
    }
    fn hint(&self, id: &str) -> String {
        self.keys(id).first().and_then(Value::as_str).map(symbols).unwrap_or_default()
    }
    pub fn help(&self, id: &str, title: &str) -> String {
        let hint = self.hint(id);
        if hint.is_empty() { title.into() } else { format!("{title}  {hint}") }
    }
    fn edge(&self) -> &str {
        field(&self.values, "editor_edge")
    }
}

fn symbols(chord: &str) -> String {
    settings::symbols(chord).replace("DELETE", "⌫").replace("PAGEUP", "⇞").replace("PAGEDOWN", "⇟").replace("HOME", "↖").replace("END", "↘")
}

pub(super) fn chord(event: &KeyEvent, tx: &Tx) -> Option<String> {
    let key = match &event.key {
        Key::Delete | Key::Backspace => "delete".into(),
        Key::Home => "home".into(),
        Key::End => "end".into(),
        Key::PageUp => "pageup".into(),
        Key::PageDown => "pagedown".into(),
        Key::Command(c) => tx.key_base().unwrap_or(if *c == '+' { '=' } else { *c }).to_ascii_lowercase().to_string(),
        Key::Text(text) if text.chars().count() == 1 => {
            tx.key_base().map(|c| c.to_ascii_lowercase().to_string()).unwrap_or_else(|| text.to_ascii_lowercase())
        }
        _ => return None,
    };
    let mut result = String::new();
    for (on, part) in
        [(event.mods.cmd || matches!(event.key, Key::Command(_)), "cmd+"), (event.mods.ctrl, "ctrl+"), (event.mods.alt, "alt+"), (event.mods.shift || event.key == Key::Command('+'), "shift+")]
    {
        if on {
            result.push_str(part)
        }
    }
    result.push_str(&key);
    Some(result)
}

pub(super) fn label_shortcut(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    if !s.editor.writing() || !(event.mods.cmd || matches!(event.key, Key::Command(_))) {
        return false;
    }
    let Some(key) = chord(event, tx) else { return false };
    if key == "cmd+c" && s.editor.input.as_ref().is_some_and(|input| !input.edit.selected().is_empty()) {
        return false;
    }
    let Some(action) = ["copy", "export"].into_iter().find(|id| s.editor.palette.keys(id).iter().any(|v| v == &key)) else { return false };
    if !tx.key_repeat() {
        s.editor_action(action, tx);
    }
    true
}

fn dismiss(s: &mut Window, tx: &mut Tx) {
    let p = &mut s.editor.palette;
    let target = match p.panel {
        Some(Panel::Group(i)) => format!("group-{i}"),
        Some(Panel::Layout) if s.page == "Settings" => "setting-editor_groups".into(),
        Some(Panel::Keys) if s.page == "Settings" => "setting-editor_shortcuts".into(),
        Some(Panel::Layout) => "arrange-tools".into(),
        _ => "editor-menu".into(),
    };
    p.dismiss();
    tx.focus_when_shown(target, true);
}

pub(super) fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    let p = &mut s.editor.palette;
    if event.key == Key::Escape && p.panel.is_some() {
        if let Some((id, slot)) = p.recording.take() {
            tx.focus_when_shown(format!("key-{id}-{slot}"), true);
        } else {
            dismiss(s, tx);
        }
        return true;
    }
    let Some(key) = chord(event, tx) else { return false };
    if let Some((id, slot)) = p.recording.take() {
        let mut keys = p.keys(id).to_vec();
        if key == "delete" && !matches!(id, "remove" | "clear") {
            if slot < keys.len() {
                keys.remove(slot);
            }
        } else if slot < keys.len() {
            keys[slot] = json!(key)
        } else {
            keys.push(json!(key))
        }
        let mut values = p.values["editor_shortcuts"].clone();
        values[id] = json!(keys);
        s.configure(json!({"editor_shortcuts":values}));
        return true;
    }
    let actions = || TOOLS.iter().map(|t| t.0).chain(ACTIONS.iter().map(|a| a.0));
    let action = actions()
        .find(|id| p.keys(id).iter().any(|v| v == &key))
        .or_else(|| (key == "cmd+shift+=" && p.keys("zoom-in").iter().any(|v| v == "cmd+=")).then_some("zoom-in"));
    if let Some(id) = action {
        s.editor_action(id, tx);
        true
    } else {
        false
    }
}

impl Window {
    fn configure(&mut self, values: Value) {
        let generation = self.editor_generation();
        self.run(
            move || ask(json!({"ask":"settings.apply","values":values})),
            move |s, reply| {
                if s.editor_generation() == generation {
                    s.editor.palette.load(&reply);
                    if s.page == "Settings" {
                        settings::refresh_values(s, &reply);
                    }
                }
            },
        )
    }
    pub(super) fn show_menu(&mut self, panel: Panel, tx: &mut Tx) {
        tx.blur();
        let e = &mut self.editor;
        e.cancel_drag();
        e.palette.recording = None;
        e.palette.panel = (e.palette.panel != Some(panel)).then_some(panel);
        if e.palette.panel.is_some() && !matches!(panel, Panel::Layout | Panel::Keys) {
            let first = if let Panel::Group(i) = panel {
                e.palette.groups.get(i).and_then(|g| g.first()).map(|id| format!("tool-{id}"))
            } else {
                menu_items(e, panel).first().map(|a| format!("menu-{}", a.0))
            };
            if let Some(key) = first {
                tx.focus_when_shown(key, true);
            }
        }
        if matches!(panel, Panel::Layout | Panel::Keys) {
            e.palette.hidden = false;
            if e.palette.panel.is_some() {
                tx.focus_when_shown("tools-done", true);
            }
        }
    }
    pub(super) fn editor_action(&mut self, id: &'static str, tx: &mut Tx) {
        if !applicable(&self.editor, id) {
            return;
        }
        if !self.finish_text() {
            return;
        }
        let e = &mut self.editor;
        e.palette.dismiss();
        if TOOLS.iter().any(|t| t.0 == id) {
            return self.choose(id, tx);
        }
        if matches!(id, "remove" | "clear") {
            tx.focus_when_shown("undo-remove", true);
        }
        let locked = e.current().is_some_and(|m| m["locked"] == true);
        if e.drag.is_some() {
            e.cancel_drag();
            return;
        }
        match id {
            "undo" if e.undo => self.edit(json!({"ask":"edit.undo"})),
            "redo" if e.redo => self.edit(json!({"ask":"edit.redo"})),
            "export" => self.export_field(tx),
            "copy" => self.copy_editor(),
            "read-words" => {
                let (name, id) = (e.name.clone(), e.id.clone());
                words::open(self, tx, name, words::Source::Capture(id));
            }
            "zoom-in" => e.zoom_at_pointer(1.25, tx),
            "zoom-out" => e.zoom_at_pointer(0.8, tx),
            "actual-size" => e.set_zoom(Some(1.)),
            "fit" => e.zoom(0.),
            "rotate-view" => {
                e.turns = (e.turns + 1) % 4;
                e.coast = None;
                e.pan = [-e.pan[1], e.pan[0]];
                e.pointer = None;
                tx.instant();
            }
            "fit-window" => e.fit_window(tx),
            "hide-tools" => {
                e.palette.hidden = !e.palette.hidden;
                tx.focus_when_shown(if e.palette.hidden { "show-tools" } else { "editor-menu" }, true);
            }
            "customize" => self.show_menu(Panel::Layout, tx),
            "shortcuts" => self.show_menu(Panel::Keys, tx),
            "clear" if !e.marks().is_empty() => self.edit(json!({"ask":"edit.clear"})),
            "select-all" => {
                let ids = e.marks().iter().filter(|m| e.on_canvas(m)).map(|m| field(m, "id").to_owned()).collect();
                e.select_marks(ids);
                tx.blur();
                tx.scroll_to_instant("inspector", 0., 0.);
                tx.focus_when_shown("canvas", true);
            }
            _ if e.selected.is_empty() => {}
            "lock" => self.patch_mark(json!({"locked":!locked})),
            "duplicate" | "remove" => self.edit(self.editor.for_selection(json!({"ask":format!("edit.{id}")}))),
            "change-text" => {
                if let Some(m) = e.current().filter(|m| m["text"].is_string()) {
                    let text = field(m, "text").to_owned();
                    e.edit_field("text", None, &text, tx);
                }
            }
            "front" | "back" | "raise" | "lower" => {
                let index = match id {
                    "raise" => "up",
                    "lower" => "down",
                    _ => id,
                };
                self.edit(self.editor.for_selection(json!({"ask":"edit.order","index":index})))
            }
            _ => {}
        }
    }
}

fn applicable(e: &Editor, id: &str) -> bool {
    let m = e.current();
    let unlocked = m.is_some_and(|m| m["locked"] != true);
    match id {
        "select-all" => e.marks().iter().any(Editor::editable),
        "change-text" => unlocked && !e.multiple() && m.is_some_and(|m| m["text"].is_string()),
        "lock" => m.is_some(),
        "duplicate" | "remove" => unlocked,
        "raise" | "front" => unlocked && e.can_order(true),
        "lower" | "back" => unlocked && e.can_order(false),
        "clear" => !e.marks().is_empty() && e.marks().iter().all(|m| m["locked"] != true),
        "copy" => e.can_copy(),
        "read-words" => !e.id.is_empty(),
        "undo" => e.undo,
        "redo" => e.redo,
        _ => true,
    }
}

fn menu_items(e: &Editor, panel: Panel) -> Vec<(&'static str, &'static str, bool)> {
    let sections: &[&[&str]] = match panel {
        Panel::Context(_) if e.current().is_some() => &[&["duplicate", "lock", "raise", "lower", "remove"], &["undo"], &["copy", "export"]],
        Panel::Context(_) => {
            &[&["select-all", "undo", "clear"], &["zoom-in", "zoom-out", "actual-size", "fit", "rotate-view", "hide-tools"], &["copy", "export"]]
        }
        _ => &[
            &["select-all", "change-text", "duplicate", "front", "raise", "lower", "back", "lock", "remove"],
            &["undo", "redo", "clear", "read-words", "copy", "export"],
            &["zoom-in", "zoom-out", "actual-size", "fit", "rotate-view", "hide-tools"],
            &["fit-window", "customize", "shortcuts"],
        ],
    };
    let mut items = vec![];
    for section in sections {
        let mut divider = !items.is_empty();
        for &id in *section {
            if !applicable(e, id) {
                continue;
            }
            let title = match id {
                "copy" => e.copy_title(),
                "lock" if e.current().is_some_and(|m| m["locked"] == true) => "Unlock",
                "hide-tools" if e.palette.hidden => "Show tools",
                "raise" => "Bring forward",
                "lower" => "Send backward",
                _ => ACTIONS.iter().find(|a| a.0 == id).unwrap().1,
            };
            items.push((id, title, divider));
            divider = false;
        }
    }
    items
}

pub(super) fn menu(e: &Editor, k: Look, w: f32, h: f32) -> Option<El> {
    let p = &e.palette;
    let panel = p.panel?;
    let mut items = vec![];
    let width = (246. * k.scale).min(w - 20.);
    let mut menu = ui::popup(k, ui::scroll("editor-choices"), 0.5, |s, _| s.editor.palette.dismiss())
        .on_key(|s: &mut Window, key, tx| {
            match key.key {
                Key::Tab | Key::Escape => dismiss(s, tx),
                Key::Up => tx.focus_previous_in("editor-choices", true),
                Key::Down => tx.focus_next_in("editor-choices", true),
                _ => return false,
            }
            true
        })
        .role("menu")
        .label(if matches!(panel, Panel::Group(_)) { "Tools" } else { "Editor actions" })
        .focus_return(if let Panel::Group(i) = panel { format!("group-{i}") } else { "editor-menu".into() })
        .w(width)
        .gap(0.)
        .clip_rounded(8.)
        .border(1., k.ink.alpha(0.20));
    match panel {
        Panel::Group(i) => {
            for &id in p.groups.get(i)? {
                if let Some(&(_, title, art)) = TOOLS.iter().find(|t| t.0 == id) {
                    items.push((id, title, Some(art), false));
                }
            }
            let side = match p.edge() {
                "bottom" => Side::Top,
                "right" => Side::Left,
                "top" => Side::Bottom,
                _ => Side::Right,
            };
            menu = menu.anchored(format!("group-{i}"), side, Align::Start, 5.);
        }
        Panel::Context(_) | Panel::Actions => {
            for (id, title, divider) in menu_items(e, panel) {
                items.push((id, title, None, divider));
            }
            if panel == Panel::Actions {
                menu = menu.anchored("editor-menu", Side::Bottom, Align::End, 5.)
            }
        }
        _ => return None,
    }
    let line = (23. * k.scale).max(28.) + k.space();
    let separators = items.iter().filter(|item| item.3).count();
    let height = (items.len() as f32 * line + 12. + separators as f32 * 9.).min(h - 112.);
    menu = menu.h(height);
    if let Panel::Context([x, y]) = panel {
        menu = menu.absolute(x.clamp(6., (w - width - 6.).max(6.)), (y - 52.).clamp(6., (h - height - 62.).max(6.)));
    }
    for (id, title, art, divider) in items {
        if divider {
            menu = menu.child(row().w_full().px(6.).h(9.).min_h(9.).center_y().child(el().h(1.).w_full().fill(k.line).a11y_hidden()));
        }
        let key = if art.is_some() { format!("tool-{id}") } else { format!("menu-{id}") };
        let mut name = row().center_y().gap(8.).min_w(0.);
        if let Some(icon) = art {
            name = name.child(ui::art(k, icon, 16., id == e.tool));
        }
        let name = name.child(k.label(title, k.ink, 13., 500.).truncate().min_w(0.));
        menu = menu.child(
            ui::menu_item(k, &key, title, move |s, tx| s.editor_action(id, tx))
                .help(p.help(id, title))
                .a11y_selected(id == e.tool)
                .h(line)
                .min_h(line)
                .justify_between()
                .child(name)
                .child(k.label(&p.hint(id), k.soft, 12., 400.).a11y_hidden()),
        );
    }
    Some(menu)
}

fn group_title(group: &[&str]) -> String {
    if group == ["rect", "ellipse", "triangle", "polygon", "star", "freeform"] {
        return "Shapes".to_owned();
    }
    group.iter().filter_map(|id| TOOLS.iter().find(|t| t.0 == *id).map(|t| t.1)).collect::<Vec<_>>().join(", ")
}

fn rail(e: &Editor, k: Look, w: f32, h: f32, columns: usize, side: f32, area: Point) -> El {
    let p = &e.palette;
    let vertical = matches!(p.edge(), "left" | "right");
    let mut rail =
        ui::scroll("tools").grow(0.).size(w, h).min_w(w).min_h(h).pt(if vertical { 4. } else { 6. }).gap(2.).pl(if vertical { 10. } else { 24. });
    let mut buttons = vec![];
    let locked = p.on("editor_locked");
    let mut grip = glyph(k, "arrange-tools", "Arrange tools", if locked { &LOCK } else { &GRIP }, |s, tx| s.show_menu(Panel::Layout, tx))
        .size(if vertical { w - 20. } else { side }, if vertical { 26. } else { side })
        .fill(k.mat)
        .help(if locked { "Arrange tools" } else { "Arrange tools or drag to an edge" });
    if !locked {
        grip = grip.on_drag(move |s: &mut Window, d, tx| {
            tx.instant();
            let [x, y] = d.window;
            let [width, height] = area;
            let target = [("left", x), ("right", width - x), ("top", y - 98.), ("bottom", height - y - 16.)]
                .into_iter()
                .min_by(|a, b| a.1.total_cmp(&b.1))
                .unwrap()
                .0;
            let p = &mut s.editor.palette;
            p.edge_target = None;
            if d.cancelled() || d.dx.hypot(d.dy) < 5. {
                return;
            }
            if d.phase == Phase::Up {
                s.configure(json!({"editor_edge":target}))
            } else {
                p.edge_target = Some(target);
            }
        })
    }
    if vertical {
        rail = rail.child(grip)
    } else {
        buttons.push(grip)
    }
    for (i, group) in p.groups.iter().enumerate() {
        let on = group.contains(&e.tool);
        let id = if on { e.tool } else { group[0] };
        let Some(&(_, _, icon)) = TOOLS.iter().find(|t| t.0 == id) else { continue };
        let menu = group.len() > 1;
        let key = if menu { format!("group-{i}") } else { format!("tool-{id}") };
        let title = group_title(group);
        let mut item = control(k, &key, &title, move |s, tx| if menu { s.show_menu(Panel::Group(i), tx) } else { s.choose(id, tx) })
            .size(side, side)
            .a11y_selected(on)
            .border(if on { 1.5 } else { 0. }, k.focus)
            .help(p.help(id, &title))
            .fill(if on { k.focus.alpha(0.12) } else { rune::Color::TRANSPARENT })
            .child(ui::art(k, icon, if side < 28. { 16. } else { 18. }, on));
        if menu {
            item = item
                .expanded(p.panel == Some(Panel::Group(i)))
                .child(rune::icon(&CHEVRONDOWN, 9.).color(k.soft).absolute(side - 9., side - 9.).a11y_hidden())
        }
        buttons.push(item);
    }
    let mut line = row().gap(2.);
    let count = buttons.len();
    for (i, button) in buttons.into_iter().enumerate() {
        line = line.child(button);
        if (i + 1) % columns == 0 || i + 1 == count {
            rail = rail.child(line.min_h(side));
            line = row().gap(2.);
        }
    }
    rail
}

impl Editor {
    fn fit_window(&mut self, tx: &mut Tx) {
        self.palette.fit = false;
        if tx.window_maximized() {
            return;
        }
        self.zoom(0.);
        let [w, h] = self.oriented();
        let [extra_w, extra_h] = self.palette.chrome;
        let scale = tx.scale().max(1.);
        if rune::is_headless() {
            tx.instant();
        }
        tx.resize_window(((w / scale + extra_w + 32.).round().max(720.), (h / scale + extra_h + 32.).round().max(500.)));
    }
}

pub(super) fn workspace(s: &Window, k: Look, width: f32, h: f32, pane: f32, height: f32) -> El {
    let e = &s.editor;
    let p = &e.palette;
    let side = if p.on("editor_compact") { 24. } else { 30. };
    let vertical = matches!(p.edge(), "left" | "right");
    let cols = if vertical {
        if 34. + (side + 2.) * p.groups.len() as f32 <= h { 1 } else { 2 }
    } else {
        let cap = ((width - 48.) / (side + 2.)).floor().max(1.) as usize;
        let count = p.groups.len() + 1;
        count.div_ceil(count.div_ceil(cap))
    };
    let depth = if p.hidden {
        0.
    } else if vertical {
        cols as f32 * (side + 2.) + 18.
    } else {
        12. + (side + 2.) * (p.groups.len() + 1).div_ceil(cols) as f32
    };
    let (w, ch) = if vertical { (width - depth - pane, h) } else { (width - pane, h - depth) };
    let inset = if p.hidden || p.edge() == "left" { 0. } else { 24. };
    let w = w - inset;
    let chrome = [width - w, height - ch];
    let canvas = canvas::view(e, k, w, ch)
        .on_layout_tx(move |s: &mut Window, [x, y, w, h], tx| {
            let e = &mut s.editor;
            e.palette.chrome = chrome;
            let viewport = [w, h];
            let scale = tx.scale();
            if e.viewport != viewport || e.backing_scale != scale || e.canvas_origin != [x, y] {
                e.canvas_origin = [x, y];
                e.viewport = viewport;
                e.backing_scale = scale;
                e.cancel_drag();
                e.pointer = None;
                e.pan = Frame::new(e, w, h).clamp_pan(e.pan);
                if e.tool == "redact" {
                    e.show_place();
                }
                tx.instant();
            } else {
                tx.live_only();
            }
        })
        .on_secondary_press_local(move |s: &mut Window, at, tx| {
            if !s.finish_text() {
                return;
            }
            let e = &mut s.editor;
            if e.drag.is_some() {
                e.cancel_drag();
                return;
            }
            let frame = Frame::new(e, w, ch);
            let pos = frame.unmap([at.x, at.y]);
            let inside = Bounds(frame.offset, [frame.offset[0] + frame.size[0], frame.offset[1] + frame.size[1]]).contains([at.x, at.y], 0.);
            let found = if !inside || (e.before_effects.is_some() && !e.editing_marks()) {
                None
            } else {
                canvas::mark_at(e, pos, frame).map(|m| field(m, "id").to_owned())
            };
            if let Some(id) = found {
                let remove = e.palette.on("editor_right_delete");
                if remove || !e.multiple() || !e.includes(&id) {
                    e.select(&id);
                }
                if remove {
                    return s.editor_action("remove", tx);
                }
            } else if e.picked.is_empty() {
                e.select("");
            }
            s.show_menu(Panel::Context([at.window_x, at.window_y]), tx);
        });
    let mut work = col().key("editor-workspace").w_full().h(h);
    if p.fit && e.image.is_some() {
        work = work.child(el().key("fit-on-open").absolute(0., 0.).size(1., 1.).a11y_hidden().on_layout_tx(move |s: &mut Window, _, tx| {
            if s.editor.palette.fit {
                s.editor.palette.chrome = chrome;
                s.editor.fit_window(tx);
            }
        }));
    }
    if p.hidden {
        return work
            .child(canvas)
            .child(glyph(k, "show-tools", "Show tools", &GRIP, |s, tx| {
                s.editor.palette.hidden = false;
                tx.focus_when_shown("editor-menu", true);
            }).fill(k.page).absolute(10., 10.));
    }
    let rail = rail(e, k, if vertical { depth } else { width }, if vertical { h } else { depth }, cols, side, [width, height]);
    let inspector = inspector::view(e, s.cache.as_ref(), k, pane, ch);
    let band = row().w_full().pl(inset).h(ch);
    work = match p.edge() {
        "top" => work.child(rail).child(band.child(canvas).child(inspector)),
        "bottom" => work.child(band.child(canvas).child(inspector)).child(rail),
        "right" => work.child(band.child(canvas).child(rail).child(inspector)),
        _ => work.child(band.child(rail).child(canvas).child(inspector)),
    };
    if let Some(edge) = p.edge_target {
        let [x, y, w, h] = match edge {
            "left" => [0., 0., 3., h],
            "right" => [width - 3., 0., 3., h],
            "top" => [0., 0., width, 3.],
            _ => [0., h - 3., width, 3.],
        };
        work = work.child(el().absolute(x, y).size(w, h).fill(k.focus).a11y_hidden());
    }
    work
}

fn change_group(s: &mut Window, index: usize, action: &str) {
    let mut groups = s.editor.palette.groups.clone();
    match action {
        "up" if index > 0 => groups.swap(index, index - 1),
        "down" if index + 1 < groups.len() => groups.swap(index, index + 1),
        "join" if index > 0 => {
            let next = groups.remove(index);
            groups[index - 1].extend(next);
        }
        "split" if groups[index].len() > 1 => {
            let group = groups.remove(index);
            groups.splice(index..index, group.into_iter().map(|t| vec![t]));
        }
        _ => return,
    }
    s.configure(json!({"editor_groups":groups}));
}

pub(super) fn inspector(e: &Editor, k: Look, pane: f32) -> Option<El> {
    let p = &e.palette;
    let keys = match p.panel? {
        Panel::Layout => false,
        Panel::Keys => true,
        _ => return None,
    };
    let mut body =
        ui::scroll(if keys { "editor-keys" } else { "editor-layout" }).w(pane).min_w(pane).max_w(pane).pl(16.).pr(24.).pt(10.).pb(16.).gap(6.);
    body =
        body.child(
            row().w_full().justify_between().center_y().child(k.label(if keys { "Shortcuts" } else { "Arrange tools" }, k.ink, 15., 600.)).child(
                glyph(k, "tools-done", "Done", &X, dismiss),
            ),
        );
    if keys {
        body = body.child(button(k, "reset-keys", "Reset shortcuts", false, |s, _| s.configure(json!({"editor_shortcuts":{}}))));
        for (id, title) in TOOLS.iter().map(|t| (t.0, t.1)).chain(ACTIONS.iter().copied()) {
            let mut line = row().center_y().w_full().gap(4.).child(k.label(title, k.ink, 13., 400.).help(title).min_w(0.).grow(1.).truncate());
            for slot in 0..2 {
                let recording = p.recording == Some((id, slot));
                let key = p.keys(id).get(slot).and_then(Value::as_str).map(symbols);
                let label = if recording { "…" } else { key.as_deref().unwrap_or("+") };
                line = line.child(
                    control(k, &format!("key-{id}-{slot}"), &format!("{title} shortcut {} {label}", slot + 1), move |s, tx| {
                        tx.blur();
                        s.editor.palette.recording = (!recording).then_some((id, slot))
                    })
                    .w(58. * k.scale.min(1.3))
                    .help(format!("{title} · {label}"))
                    .fill(if recording { k.focus.alpha(0.14) } else { k.mat })
                    .child(k.label(label, k.ink, 12., 500.).min_w(0.).truncate()),
                );
            }
            body = body.child(line);
        }
        return Some(body);
    }
    let locked = p.on("editor_locked");
    for (id, title) in [
        ("editor_locked", "Lock toolbar"),
        ("editor_compact", "Compact tools"),
        ("editor_auto_fit", "Fit window on open"),
        ("editor_right_delete", "Right-click removes marks"),
    ] {
        let on = p.on(id);
        let mut check = el().size(16., 16.).radius(4.).border(1., if on { k.focus } else { k.soft });
        if on {
            check = check.child(rune::icon(&CHECK, 14.).color(k.focus))
        }
        let toggle = control(k, id, title, move |s, _| s.configure(json!({(id):!on})))
            .role("checkbox")
            .checked(on)
            .w_full()
            .justify_between()
            .child(k.label(title, k.ink, 13., 400.).min_w(0.).truncate())
            .child(check);
        body = body.child(toggle);
    }
    body = body.child(button(k, "shortcuts", "Shortcuts", false, |s, tx| s.show_menu(Panel::Keys, tx)));
    if !locked {
        let mut edges = row().w_full().gap(2.);
        for (id, title) in [("left", "Left"), ("top", "Top"), ("right", "Right"), ("bottom", "Bottom")] {
            edges = edges.child(
                control(k, &format!("dock-{id}"), title, move |s, _| s.configure(json!({"editor_edge":id})))
                    .px(4.)
                    .grow(1.)
                    .a11y_selected(p.edge() == id)
                    .fill(if p.edge() == id { k.focus.alpha(0.12) } else { k.mat })
                    .child(k.label(title, k.ink, 13., 500.)),
            );
        }
        body = body.child(edges).child(button(k, "reset-tools", "Reset toolbar", false, |s, _| {
            let d = &s.editor.palette.defaults;
            s.configure(json!({"editor_edge":d["editor_edge"],"editor_compact":d["editor_compact"],"editor_groups":d["editor_groups"]}))
        }));
        for (i, group) in p.groups.iter().enumerate() {
            let name = group_title(group);
            let mut line = row().w_full().center_y().child(k.label(&name, k.ink, 13., 400.).help(name).min_w(0.).grow(1.).truncate());
            for (id, title, icon, show) in [
                ("up", "Move earlier", &CHEVRONUP, i > 0),
                ("down", "Move later", &CHEVRONDOWN, i + 1 < p.groups.len()),
                ("join", "Group with the tool above", &GROUP, i > 0),
                ("split", "Separate tools", &SPLIT, group.len() > 1),
            ] {
                if show {
                    line = line.child(glyph(k, &format!("{id}-{i}"), title, icon, move |s, _| change_group(s, i, id)).size(25., 26.))
                }
            }
            body = body.child(line);
        }
    }
    Some(body)
}
