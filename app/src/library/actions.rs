use super::*;
use rune::{PointerPress, PopupItem, PopupMenu};

fn join(ids: &[String]) -> Reply<Value> {
    let paths = ids.iter().map(|id| ask(json!({"ask":"render","id":id})).map(|v| v["path"].clone())).collect::<Reply<Vec<_>>>()?;
    let out = line::temporary("png");
    ask(json!({"ask":"image.combine","paths":paths,"out":out}))?;
    let reply = ask(json!({"ask":"import","path":out,"name":"Joined.png"}));
    let _ = std::fs::remove_file(out);
    reply
}
impl Window {
    fn library_action(&mut self, action: &str, tx: &mut Tx) {
        let l = &mut self.library;
        let ids = if action == "restore" {
            l.undo.clone()
        } else {
            l.visible.iter().map(|&i| l.items[i].id()).filter(|id| l.picks.contains(*id)).map(str::to_owned).collect()
        };
        if ids.is_empty() {
            return;
        }
        match action {
            "open" => {
                if let Some(&i) = l.visible.iter().find(|&&i| l.items[i].id() == ids[0]) {
                    tx.focus_when_shown("tab-editor", true);
                    self.open_capture(i)
                }
            }
            "preview" => {
                if l.large {
                    l.close_preview(tx)
                } else {
                    l.large = true;
                    tx.focus_when_shown("close-preview", true);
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
                                    s.notice = if count == 1 { "Copying…".into() } else { format!("Copying {count} captures…") };
                                }
                            });
                        }
                    });
                }
                self.request(json!({"ask":"clipboard.write","paths":ids}), move |s, result| {
                    drop(pending);
                    match result {
                        Ok(_) => s.notice = if count == 1 { "Copied".into() } else { format!("Copied {count} captures") },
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
                l.compare = Some(compare::Compare { cutout: None, ids: [ids[0].clone(), ids[1].clone()], split: 0.5, size: [0.; 2] });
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
            "join" => {
                tx.blur();
                let picked = l.picks.clone();
                let query = l.query.text.clone();
                let filters = l.filters.clone();
                self.run(
                    move || join(&ids),
                    move |s, joined| {
                        let l = &mut s.library;
                        if s.page != "Library" || l.picks != picked || l.query.text != query || l.filters != filters {
                            return;
                        }
                        l.anchor = field(&joined, "id").to_owned();
                        l.picks = BTreeSet::from([l.anchor.clone()]);
                        l.selected = Some(joined);
                        l.details = false;
                        l.query = TextEdit::new("");
                        l.filters = Default::default();
                        s.search();
                        s.notice = "Joined".into()
                    },
                )
            }
            "history.remove" | "restore" | "save" | "history.tag" => {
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
                            let reply = if op == "save" { line::file_command(&["save", &id]) } else { ask(json!({"ask":op,"id":id,"tag":tag})) };
                            match reply {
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
                            "save" => "Saved",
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
const ACTIONS: [(&str, &str); 9] = [
    ("open", "Open"),
    ("preview", "Preview"),
    ("copy", "Copy"),
    ("tag", "Tag"),
    ("save", "Save"),
    ("join", "Join"),
    ("compare", "Compare"),
    ("links", "Copy links"),
    ("history.remove", "Trash"),
];
fn applicable(l: &Library, id: &str) -> bool {
    match id {
        "links" => l.picks.iter().any(|id| l.shared.contains(id)),
        "compare" => l.picks.len() == 2 && l.picks.iter().all(|id| l.index(id).is_some_and(|i| l.items[i].meta["kind"] != "video")),
        "join" => l.picks.len() > 1 && !l.items.iter().any(|it| l.picks.contains(it.id()) && it.meta["kind"] == "video"),
        "open" | "preview" => l.picks.len() == 1,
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
pub(super) fn bar(l: &Library, k: Look) -> El {
    let mut bar = row().w_full().px(24.).py(7.).center_y().gap(6.).flex_wrap();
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
    if !l.picks.is_empty() {
        bar = bar.child(k.label(&format!("{} selected", l.picks.len()), k.soft, 13., 500.));
        for (id, title) in ACTIONS {
            if applicable(l, id) && id != "open" {
                bar = bar.child(button(k, id, title, false, move |s, tx| s.library_action(id, tx)).px(8.))
            }
        }
        bar = bar.child(glyph(k, "deselect", "Deselect", &icons::X, |s, tx| {
            s.library.restore_scroll(tx);
            s.library.picks.clear();
            s.library.details = false;
            s.library.selected = None
        }))
    }
    if !l.undo.is_empty() {
        let count = l.undo.len();
        let label = if count == 1 { "1 capture moved to Trash".to_owned() } else { format!("{count} captures moved to Trash") };
        if l.picks.is_empty() {
            bar = bar.child(k.status(&label, 13.));
        }
        bar = bar.child(button(k, "undo-trash", "Undo", false, |s, tx| s.library_action("restore", tx)).help(label).help_keys(["⌘", "Z"]))
    }
    bar
}
pub fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if s.library.compare.is_some() {
        if e.key == Key::Escape {
            compare::close(s, tx);
            return true;
        }
        return false;
    }
    if s.library.viewer.is_some() {
        return viewer::key(s, e, tx);
    }
    let l = &mut s.library;
    if e.key == Key::Escape {
        if l.completing {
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
            l.picks.clear();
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
        Key::Left | Key::Right if l.large => {
            l.adjacent(e.key == Key::Right, false);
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
            tx.focus_when_shown(if s.page == "Editor" { "tab-editor" } else { "close-preview" }, true)
        }
        Key::Text(t) if t == " " => {
            if pos.is_none() {
                l.pick(l.visible[0], false, false)
            }
            if l.large {
                l.close_preview(tx)
            } else {
                l.large = true;
                tx.focus_when_shown("close-preview", true);
            }
        }
        Key::Command('a') => l.picks = l.visible.iter().map(|&i| l.items[i].id().into()).collect(),
        Key::Command('c') if !l.picks.is_empty() => s.library_action("copy", tx),
        Key::Delete | Key::Backspace if !l.picks.is_empty() => s.library_action("history.remove", tx),
        _ => return false,
    }
    true
}
