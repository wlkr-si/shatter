use super::*;
use rune::{PointerPress, PopupItem, PopupMenu};

impl Window {
    fn library_action(&mut self, action: &str, tx: &mut Tx) {
        if action == "preview" {
            return self.toggle_preview(tx);
        }
        if action == "join" {
            return join::open(self, tx);
        }
        if action == "resize" {
            return resize::open(self, tx);
        }
        let l = &mut self.library;
        let ids = if action == "restore" {
            l.undo.clone()
        } else if matches!(action, "copy" | "compare") {
            l.pick_order.clone()
        } else {
            l.visible.iter().map(|&i| l.items[i].id()).filter(|id| l.picks.contains(*id)).map(str::to_owned).collect()
        };
        if ids.is_empty() {
            return;
        }
        let versions = if matches!(action, "copy" | "save") {
            l.confirmation = None;
            let versions = ids.iter().map(|id| l.image_version(id).map(str::to_owned)).collect::<Option<Vec<_>>>();
            let Some(versions) = versions.filter(|v| v.len() == l.picks.len()) else {
                return self.fail(SELECTION_CHANGED.into());
            };
            versions
        } else {
            Vec::new()
        };
        match action {
            "open" => {
                if let Some(i) = l.index(&ids[0]) {
                    tx.focus_when_shown("tab-editor", true);
                    self.open_capture(i)
                }
            }
            "words" if ids.len() == 1 => {
                if let Some(i) = l.index(&ids[0]) {
                    let title = name(&l.items[i].meta).to_owned();
                    words::open(self, tx, title, words::Source::Capture(ids[0].clone()));
                }
            }
            "copy" => {
                let count = ids.len();
                let pending = Arc::new(());
                if let Some((handle, _)) = &self.worker {
                    let handle = handle.clone();
                    let weak = Arc::downgrade(&pending);
                    std::thread::spawn(move || {
                        std::thread::sleep(Duration::from_millis(500));
                        if weak.strong_count() > 0 {
                            handle.update(move |s, _| {
                                if weak.upgrade().is_some() && s.page == "Library" && s.notice.is_empty() {
                                    let message = if count == 1 { "Copying…".into() } else { format!("Copying {count} captures…") };
                                    s.library.confirm(&mut s.notice, message);
                                }
                            });
                        }
                    });
                }
                self.request(json!({"ask":"clipboard.write","paths":ids,"if_unchanged":versions}), move |s, result| {
                    drop(pending);
                    match result {
                        Ok(_) => {
                            let message = if count == 1 { "Copied".into() } else { format!("Copied {count} captures") };
                            s.library.confirm(&mut s.notice, message);
                        }
                        Err(message) => s.fail(message),
                    }
                })
            }
            "tag" => {
                l.tag = Some(TextEdit::new(""));
                tx.focus_when_shown("tag-name", true)
            }
            "compare" if ids.len() == 2 => {
                tx.focus_when_shown("compare-divider", true);
                l.compare = Some(compare::Compare::pair([ids[0].clone(), ids[1].clone()]));
            }
            "links" => {
                if rune::is_headless() {
                    return self.fail("Use history links with a named pasteboard.".into());
                }
                self.run(
                    move || ask(json!({"ask":"history.links","ids":ids})),
                    |s, v| {
                        s.notice = format!("Copied {} links", v["count"]);
                        if v["skipped"] != 0 {
                            s.notice.push_str(&format!(" · {} skipped", v["skipped"]));
                        }
                    },
                )
            }
            "save" => {
                let picked = l.pick_order.clone();
                self.run(
                    move || {
                        let mut saved = 0;
                        let mut current = 0;
                        let mut failures = vec![];
                        for (id, version) in ids.into_iter().zip(versions) {
                            match save_capture(&id, &version) {
                                Ok(reply) if reply["already_saved"] == true => current += 1,
                                Ok(_) => saved += 1,
                                Err(why) => failures.push((id, why)),
                            }
                        }
                        Ok((saved, current, failures))
                    },
                    move |s, (saved, current, failures)| {
                        if s.page != "Library" {
                            return;
                        }
                        if saved > 0 {
                            s.search();
                        }
                        let Some((first, why)) = failures.first() else {
                            let message = match (saved, current) {
                                (0, 1) => "Already saved".into(),
                                (0, _) => format!("{current} already saved"),
                                (_, 0) => format!("Saved {saved}"),
                                _ => format!("Saved {saved} · {current} already saved"),
                            };
                            s.library.confirm(&mut s.notice, message);
                            return;
                        };
                        let mut names = failures.iter().take(2).map(|(id, _)| s.library.save_label(id)).collect::<Vec<_>>().join(", ");
                        if failures.len() > 2 {
                            names.push_str(&format!(" and {} more", failures.len() - 2));
                        }
                        let complete = saved + current;
                        if complete > 0 && selection_available(s) && s.library.pick_order == picked {
                            let remaining: BTreeSet<_> = failures.iter().map(|(id, _)| id.as_str()).collect();
                            s.library.pick_id(first, false, false);
                            s.library.select_in_order(picked.into_iter().filter(|id| remaining.contains(id.as_str())).collect());
                        }
                        let count = if complete > 0 { format!("{complete}/{} saved. ", complete + failures.len()) } else { String::new() };
                        s.fail(format!("{count}{names} · {why}"));
                    },
                )
            }
            "history.remove" | "restore" | "history.tag" => {
                let tag = l.tag.as_ref().map(|t| t.text.trim().to_owned()).unwrap_or_default();
                if action == "history.tag" && tag.is_empty() {
                    return;
                }
                let op = action.to_string();
                let verb = op.clone();
                l.tag = None;
                match action {
                    "history.remove" => tx.focus_when_shown("undo-trash", true),
                    "restore" => tx.focus("search", true),
                    "history.tag" => tx.focus_when_shown("tag", true),
                    _ => {}
                }
                self.run(
                    move || {
                        let mut done = vec![];
                        let mut error = None;
                        for id in ids {
                            match ask(json!({"ask":op,"id":id,"tag":tag})) {
                                Ok(v) => {
                                    if v["changed"] != false {
                                        done.push(id)
                                    }
                                }
                                Err(why) => {
                                    error = Some(why);
                                    break;
                                }
                            }
                        }
                        Ok((done, error))
                    },
                    move |s, (done, err)| {
                        let n = done.len();
                        let what = match verb.as_str() {
                            "history.remove" => {
                                if n > 0 {
                                    s.library.undo = done;
                                }
                                "Moved to trash"
                            }
                            "restore" => {
                                s.library.undo.retain(|id| !done.contains(id));
                                s.library.refresh_restored |= n > 0;
                                "Restored"
                            }
                            _ => "Tagged",
                        };
                        if s.page != "Library" {
                            return;
                        }
                        s.search();
                        if let Some(why) = err {
                            s.fail(if n == 0 { why } else { format!("{what} {n}. {why}") })
                        } else if verb != "history.remove" {
                            s.notice = format!("{what} {n}")
                        }
                    },
                )
            }
            _ => {}
        }
    }
}
const ACTIONS: [(&str, &str); 11] = [
    ("open", "Open"),
    ("preview", "Preview"),
    ("copy", "Copy"),
    ("words", "Words"),
    ("tag", "Tag"),
    ("save", "Save"),
    ("resize", "Resize…"),
    ("join", "Join"),
    ("compare", "Compare"),
    ("links", "Copy links"),
    ("history.remove", "Trash"),
];
fn applicable(l: &Library, id: &str) -> bool {
    match id {
        "links" => l.picks.iter().any(|id| l.shared.contains(id)),
        "resize" => (1..=128).contains(&l.picks.len()) && l.picks.iter().all(|id| l.index(id).is_some_and(|i| {
            let item = &l.items[i];
            item.meta["kind"] != "video" && !item.animated()
        })),
        "compare" => l.picks.len() == 2 && l.picks.iter().all(|id| l.index(id).is_some_and(|i| l.items[i].meta["kind"] != "video")),
        "join" => l.picks.len() > 1 && !l.items.iter().any(|it| l.picks.contains(it.id()) && it.meta["kind"] == "video"),
        "open" => l.picks.len() == 1,
        "preview" => !l.picks.is_empty(),
        "words" => l.picks.len() == 1 && l.picks.iter().any(|id| l.index(id).is_some_and(|i| l.items[i].meta["kind"] != "video")),
        _ => true,
    }
}
pub(super) fn menu(s: &mut Window, i: usize, p: PointerPress, tx: &mut Tx) {
    if !s.library.picks.contains(s.library.items[i].id()) {
        s.library.pick(i, false, false)
    }
    let mut menu = PopupMenu::new();
    for (id, title) in ACTIONS {
        if applicable(&s.library, id) {
            menu = menu.item(PopupItem::new(id, title))
        }
    }
    tx.popup_menu(menu, p, |s: &mut Window, picked, tx| {
        if s.page == "Library"
            && let Some(id) = picked
        {
            s.library_action(id, tx)
        }
    })
}
pub(super) fn action_button(k: Look, key: &str, id: &'static str, title: &str) -> El {
    let action = button(k, key, title, false, move |s, tx| s.library_action(id, tx)).px(8.);
    match id {
        "preview" => action.help("Preview selection").help_keys(["Space"]),
        "copy" => action.help("Copy selection").help_keys(["⌘", "C"]),
        "save" => action.help("Save selection").help_keys(["⌘", "S"]),
        _ => action,
    }
}
pub(super) fn bar(l: &Library, k: Look) -> El {
    let bar = row().w_full().px(24.).py(7.).center_y().gap(6.);
    if let Some(tag) = &l.tag {
        return bar
            .child(
                k.input(tag, 14.)
                    .w(240.)
                    .px(8.)
                    .h(k.field_height())
                    .fill(k.mat)
                    .key("tag-name")
                    .label("Tag name")
                    .placeholder("Tag name", k.soft)
                    .on_edit(|s: &mut Window| s.library.tag.as_mut().unwrap())
                    .on_submit(|s: &mut Window, tx| s.library_action("history.tag", tx)),
            )
            .child(button(k, "apply-tag", "Apply", true, |s, tx| s.library_action("history.tag", tx)).disabled(tag.text.trim().is_empty()))
            .child(button(k, "cancel-tag", "Cancel", false, |s, tx| {
                s.library.tag = None;
                tx.focus_when_shown("tag", true);
            }));
    }
    let mut actions = row().min_w(0.).grow(1.).center_y().gap(6.).flex_wrap();
    if !l.picks.is_empty() {
        actions = actions.child(k.label(&format!("{} selected", l.picks.len()), k.soft, 13., 500.).key("selection-count"));
        for (id, title) in ACTIONS {
            if !matches!(id, "open" | "history.remove") && applicable(l, id) {
                actions = actions.child(action_button(k, id, id, title))
            }
        }
    }
    if !l.undo.is_empty() {
        let count = l.undo.len();
        let label = if count == 1 { "1 capture moved to Trash".to_owned() } else { format!("{count} captures moved to Trash") };
        if l.picks.is_empty() {
            actions = actions.child(k.status(&label, 13.));
        }
        actions = actions.child(button(k, "undo-trash", "Undo", false, |s, tx| s.library_action("restore", tx)).help(label).help_keys(["⌘", "Z"]))
    }
    let bar = bar.child(actions);
    if l.picks.is_empty() {
        return bar;
    }
    bar.child(action_button(k, "history.remove", "history.remove", "Trash").shrink_by(0.))
        .child(glyph(k, "deselect", "Deselect", &icons::X, |s, tx| {
            s.library.restore_scroll(tx);
            s.library.clear_picks();
            s.library.details = false;
            s.library.selected = None
        }).shrink_by(0.))
}
pub(super) fn complete(s: &mut Window, index: usize, tx: &mut Tx) {
    let l = &mut s.library;
    let Some(value) = l.suggestions.get(index) else { return };
    l.query = TextEdit::new(value);
    l.active_suggestion = None;
    l.completing = false;
    l.submit_query = None;
    tx.scroll_to_instant("captures", 0., 0.);
    tx.blur();
    s.search();
}

pub(super) fn search_key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let l = &mut s.library;
    let count = l.suggestions.len();
    if !l.completing || count == 0 || e.mods.shift || e.mods.cmd || e.mods.alt || e.mods.ctrl {
        return false;
    }
    l.active_suggestion = Some(match e.key {
        Key::Down => l.active_suggestion.map_or(0, |i| (i + 1) % count),
        Key::Up => l.active_suggestion.map_or(count - 1, |i| (i + count - 1) % count),
        _ => return false,
    });
    tx.instant();
    true
}

pub fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if s.library.join.is_some() {
        return join::key(s, e, tx);
    }
    if s.library.resize.is_some() {
        return resize::key(s, e, tx);
    }
    if s.library.compare.is_some() {
        return compare::key(s, e, tx);
    }
    if s.library.frame_key(e, tx) {
        return true;
    }
    if s.library.viewer.is_some() {
        return viewer::key(s, e, tx);
    }
    if e.key == Key::Command('s')
        && !e.mods.shift
        && !e.mods.alt
        && !e.mods.ctrl
        && !tx.text_focused()
        && !s.library.picks.is_empty()
        && selection_available(s)
    {
        if !tx.key_repeat() {
            s.library_action("save", tx);
        }
        return true;
    }
    let l = &mut s.library;
    if e.key == Key::Escape {
        if l.completing {
            l.active_suggestion = None;
            l.completing = false
        } else if l.choose_columns {
            l.choose_columns = false;
            tx.focus("columns", true)
        } else if l.large {
            l.close_preview(tx)
        } else if l.tag.is_some() {
            l.tag = None;
            tx.focus_when_shown("tag", true)
        } else if l.menu.is_some() {
            l.menu = None
        } else if l.draft.is_some() {
            l.draft = None;
            tx.focus_when_shown("close-details", true)
        } else if l.details {
            l.close_details(tx)
        } else {
            if tx.text_focused() {
                tx.blur();
                return true;
            }
            l.clear_picks();
            l.selected = None;
            l.details = false
        }
        return true;
    }
    if e.key == Key::Command('z') && !l.undo.is_empty() {
        s.library_action("restore", tx);
        return true;
    }
    if l.visible.is_empty() {
        return false;
    }
    let pos = l.position();

    match &e.key {
        Key::Left | Key::Right | Key::Up | Key::Down if l.large => {
            s.preview_step(matches!(e.key, Key::Right | Key::Down));
        }
        Key::Left | Key::Right | Key::Up | Key::Down => {
            let layout = l.layout(l.columns.get());
            let row = |pos| layout.partition_point(|&(_, end, _)| end <= pos);
            let to = pos.map_or(0, |pos| {
                let line = row(pos);
                match e.key {
                    Key::Left => pos.saturating_sub(1),
                    Key::Right => (pos + 1).min(l.visible.len() - 1),
                    _ => {
                        let next = if e.key == Key::Up { line.saturating_sub(1) } else { (line + 1).min(layout.len() - 1) };
                        let (start, end, _) = layout[next];
                        (start + pos - layout[line].0).min(end - 1)
                    }
                }
            });
            if pos == Some(to) && tx.key_repeat() {
                tx.live_only();
                return true;
            }
            let i = l.visible[to];
            l.pick(i, e.mods.shift, false);
            tx.focus_when_shown(format!("capture-{}", l.items[i].id()), true);
            tx.scroll_into_view(format!("capture-rows-{}/{}", l.columns.get(), l.items[l.visible[layout[row(to)].0]].id()));
        }
        Key::Enter => {
            let index = l.visible[pos.unwrap_or_default()];
            s.show_match(index);
            if s.page == "Editor" {
                tx.focus_when_shown("tab-editor", true)
            } else if s.library.large {
                tx.focus_when_shown("large-preview", false)
            }
        }
        Key::Text(t) if t == " " => s.toggle_preview(tx),
        Key::Command('a') => {
            if pos.is_none() {
                l.pick(l.visible[0], false, false);
            }
            l.select_in_order(l.visible.iter().map(|&i| l.items[i].id().into()).collect());
            if !l.large {
                l.restore_scroll(tx);
            }
        }
        Key::Command('c') if !l.picks.is_empty() => s.library_action("copy", tx),
        Key::Delete | Key::Backspace if !l.picks.is_empty() => s.library_action("history.remove", tx),
        _ => return false,
    }
    true
}
