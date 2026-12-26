use super::*;

const PAGE: u64 = 12;

#[derive(Default)]
pub(super) struct Browser {
    id: String,
    kind: String,
    folder: String,
    search: TextEdit,
    sort: &'static str,
    desc: bool,
    offset: u64,
    listing: Value,
    preview: Option<(String, Image)>,
    edit: Option<Edit>,
    busy: bool,
    session: Arc<()>,
    failure: String,
}

struct Edit {
    action: &'static str,
    file: String,
    input: TextEdit,
}

impl Browser {
    fn path(&self, name: &str) -> String {
        if self.folder.is_empty() { name.into() } else { format!("{}/{name}", self.folder) }
    }
}

pub(super) fn escape(u: &mut Uploaders, tx: &mut Tx) -> bool {
    let Some(b) = &mut u.browser else { return false };
    if b.busy { return false; }
    if b.edit.take().is_some() || b.preview.take().is_some() {
        b.failure.clear();
        tx.focus_when_shown("remote-search", true);
    } else {
        tx.focus_when_shown(format!("browse-{}", b.id), true);
        u.browser = None;
    }
    true
}

pub(super) fn browse(k: Look, id: &str, stores: &Value) -> El {
    let Some(kind) = stores[id].as_str() else { return rune::el() };
    let id = id.to_owned();
    let kind = kind.to_owned();
    button(k, &format!("browse-{id}"), "Browse", false, move |s, tx| {
        tx.instant();
        s.uploaders.more = None;
        tx.focus_when_shown("remote-back", true);
        s.uploaders.browser = Some(Browser { id: id.clone(), kind: kind.clone(), sort: "kind", ..Browser::default() });
        load(s, 0)
    })
}

fn send(s: &mut Window, request: Value, done: impl FnOnce(&mut Window, Value) + Send + 'static) {
    let Some(b) = &mut s.uploaders.browser else { return };
    if b.busy {
        return;
    }
    b.busy = true;
    b.failure.clear();
    let session = b.session.clone();
    s.run(
        move || Ok(line::file_command(&["ask", &request.to_string()])),
        move |s, result| {
            let Some(b) = &mut s.uploaders.browser else { return };
            if !Arc::ptr_eq(&session, &b.session) {
                return;
            }
            b.busy = false;
            match result {
                Ok(reply) => done(s, reply),
                Err(message) => b.failure = message,
            }
        },
    );
}

fn load(s: &mut Window, offset: u64) {
    let Some(b) = &mut s.uploaders.browser else { return };
    if b.busy {
        return;
    }
    b.preview = None;
    b.edit = None;
    b.listing = Value::Null;
    b.offset = offset;
    let req =
        json!({"ask":"remote.list","uploader":b.id,"key":b.folder,"search":b.search.text,"sort":b.sort,"desc":b.desc,"offset":offset,"limit":PAGE});
    send(s, req, |s, reply| {
        if let Some(b) = &mut s.uploaders.browser {
            b.listing = reply
        }
    })
}

fn enter(s: &mut Window, folder: String) {
    if let Some(b) = &mut s.uploaders.browser {
        b.folder = folder;
        b.search = TextEdit::default();
        load(s, 0)
    }
}

fn preview(s: &mut Window, name: String) {
    let Some(b) = &mut s.uploaders.browser else { return };
    b.edit = None;
    b.preview = None;
    let req = json!({"ask":"remote.preview","uploader":b.id,"key":b.path(&name)});
    send(s, req, move |s, reply| {
        if let Some(b) = &mut s.uploaders.browser
            && let Some(cache) = &s.cache
        {
            b.preview = Some((name, cache.file_scaled(field(&reply, "preview"), 480., 2.)))
        }
    });
}

fn edit(s: &mut Window, tx: &mut Tx, action: &'static str, file: &str) {
    let Some(b) = &mut s.uploaders.browser else { return };
    b.failure.clear();
    b.preview = None;
    let input = TextEdit::new(if action == "rename" { file } else { "" });
    b.edit = Some(Edit { action, file: file.into(), input });
    tx.focus_when_shown("remote-value", true);
}

fn apply(s: &mut Window, tx: &mut Tx) {
    let Some(b) = &s.uploaders.browser else { return };
    let Some(form) = &b.edit else { return };
    let value = form.input.text.trim();
    if value.is_empty() {
        return tx.focus("remote-value", true);
    }
    let action = form.action;
    let key = b.path(if action == "mkdir" { value } else { &form.file });
    let mut req = json!({"ask":format!("remote.{action}"),"uploader":b.id,"key":key});
    if action == "download" {
        if !value.starts_with('/') && !value.starts_with("~/") {
            return s.fail("Give the full path of a new file.".into());
        }
        req["out"] = json!(value);
    } else if action == "rename" {
        req["target"] = json!(value);
    }
    tx.blur();
    send(s, req, move |s, _| {
        if let Some(b) = &mut s.uploaders.browser {
            b.edit = None;
            if action == "download" {
                s.notice = "Downloaded".into()
            } else {
                b.search = TextEdit::default();
                load(s, 0)
            }
        }
    });
}

fn form(k: Look, edit: &Edit) -> El {
    let (label, action) = match edit.action {
        "mkdir" => ("Folder name", "Create"),
        "download" => ("Save to a new file", "Download"),
        _ => ("New file name", "Rename"),
    };
    let input = k
        .prompted(&edit.input, "remote-value", label)
        .spellcheck(false)
        .on_edit_opt(|s: &mut Window| Some(&mut s.uploaders.browser.as_mut()?.edit.as_mut()?.input))
        .on_submit(apply);
    let mut panel = col().w_full().gap(8.);
    if !edit.file.is_empty() {
        panel = panel.child(k.label(&library_text(&edit.file), k.ink, 14., 500.).truncate_middle().help_when_truncated(library_text(&edit.file)))
    }
    panel.child(
        row()
            .w_full()
            .center_y()
            .gap(6.)
            .child(field_box(k, 0., input).min_w(0.).grow(1.))
            .child(button(k, "remote-cancel", "Cancel", false, |s, _| {
                if let Some(b) = &mut s.uploaders.browser {
                    b.edit = None;
                    b.failure.clear()
                }
            }))
            .child(button(k, "remote-apply", action, true, apply)),
    )
}

static DOWNLOAD: rune::Icon = rune::Icon {
    name: "remote-download",
    view: 24.,
    body: r#"<path d="M12 3v12m-5-5 5 5 5-5M4 15v5h16v-5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/>"#,
};
static WARNING: rune::Icon = rune::Icon {
    name: "remote-warning",
    view: 24.,
    body: r#"<path d="M12 3 2 21h20L12 3Zm0 6v5m0 3v.1" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" fill="none"/>"#,
};

pub(super) fn more(k: Look, id: &str, u: &Uploaders) -> El {
    let open = u.more.as_deref() == Some(id);
    let name = id.to_owned();
    ui::control(k, &format!("more-{id}"), &format!("More actions for {id}"), move |s, tx| {
        s.uploaders.more = (!open).then(|| name.clone());
        if !open {
            tx.focus_when_shown(format!("edit-{name}"), true)
        }
    })
    .help("More actions")
    .expanded(open)
    .w(32.)
    .child(k.label("···", k.ink, 20., 600.).a11y_hidden())
}

pub(super) fn menu(k: Look, id: &str) -> El {
    let test = id.to_owned();
    let edit = id.to_owned();
    let target = format!("more-{id}");
    ui::popup(k, col(), 0., |s, _| s.uploaders.more = None)
        .w(150.)
        .key("uploader-actions")
        .role("menu")
        .label(format!("Actions for {id}"))
        .anchored(target.clone(), rune::Side::Bottom, rune::Align::End, 4.)
        .focus_return(target)
        .on_key(|s: &mut Window, e, tx| {
            match e.key {
                Key::Escape | Key::Tab => return super::escape(s, tx),
                Key::Up => tx.focus_previous_in("uploader-actions", true),
                Key::Down => tx.focus_next_in("uploader-actions", true),
                _ => return false,
            }
            true
        })
        .child(
            ui::menu_item(k, &format!("edit-{id}"), "Edit copy", move |s, _| {
                s.uploaders.more = None;
                let id = edit.clone();
                s.run(
                    move || ask(json!({"ask":"uploader.export","id":id})),
                    |s, v| {
                        let source = field(&v, "source");
                        let spec = serde_json::from_str::<Value>(source).unwrap_or_default();
                        if matches!(field(&spec, "Storage"), "ftp" | "ftps") {
                            let mut p = Profile::new(if spec["Storage"] == "ftp" { "ftp" } else { "ftps" }, "FTP");
                            p.no_overwrite = spec["NoOverwrite"] == true;
                            if p.kind == "ftps" {
                                p.tls_mode = Some(if spec["TLSMode"] == "explicit" { "explicit" } else { "implicit" });
                            }
                            for (key, _, edit) in &mut p.fields {
                                if let Some(value) = spec.get(*key) {
                                    *edit = TextEdit::new(value.as_str().map(str::to_owned).unwrap_or_else(|| value.to_string()))
                                }
                            }
                            s.uploaders.profile = Some(p)
                        } else {
                            s.uploaders.draft = Some((TextEdit::new(""), TextEdit::new(source).secure()))
                        }
                    },
                )
            })
            .child(k.label("Edit copy", k.ink, 13., 500.)),
        )
        .child(
            ui::menu_item(k, &format!("test-{id}"), "Test…", move |s, tx| {
                s.uploaders.more = None;
                s.prepare_upload(test.clone(), true);
                tx.focus_when_shown("test-file", true)
            })
            .child(k.label("Test…", k.ink, 13., 500.)),
        )
}

pub(super) fn protocol(k: Look, p: &Profile, leading: f32) -> El {
    let mut choice = row().gap(6.).center_y().child(k.label("Connection", k.ink, 14., 400.).w(leading - 6.));
    for (kind, label) in [("ftps", "FTPS"), ("ftp", "FTP")] {
        choice = choice.child(
            button(k, &format!("protocol-{kind}"), label, kind == p.kind, move |s, _| {
                if let Some(profile) = &mut s.uploaders.profile {
                    profile.kind = kind;
                }
            })
            .a11y_selected(kind == p.kind),
        )
    }
    if p.kind == "ftp" {
        choice = choice.child(rune::icon(&WARNING, 15.).color(k.soft).ml(6.)).child(k.label("FTP is not private", k.soft, 13., 500.).role("status"));
    }
    let option = "Server refuses to overwrite";
    let on = p.no_overwrite;
    let toggle = ui::control(k, "storage-no-overwrite", option, |s, _| {
        if let Some(profile) = &mut s.uploaders.profile {
            profile.no_overwrite ^= true
        }
    })
    .role("switch")
    .checked(on)
    .w(38.)
    .child(
        row()
            .size(34., 20.)
            .radius(10.)
            .center_y()
            .pl(if on { 16. } else { 2. })
            .fill(if on { k.focus } else { k.soft.alpha(0.5) })
            .child(rune::el().size(16., 16.).radius(8.).fill(if on { k.page } else { rune::Color::WHITE })),
    );
    let setting = row().center_y().gap(10.).child(k.label(option, k.ink, 14., 400.).w(leading - 10.).wrap().shrink_by(0.)).child(toggle);
    let mut form = col().gap(10.).child(choice);
    if p.kind == "ftps" {
        let mut modes = row().gap(6.).center_y().child(k.label("TLS", k.ink, 14., 400.).w(leading - 6.));
        for (mode, title) in [("explicit", "Explicit"), ("implicit", "Implicit")] {
            let on = mode == p.tls_mode();
            modes = modes.child(
                button(k, &format!("tls-{mode}"), title, on, move |s, _| {
                    if let Some(profile) = &mut s.uploaders.profile {
                        profile.tls_mode = Some(mode);
                    }
                })
                .a11y_selected(on),
            );
        }
        form = form.child(modes);
    }
    form.child(setting)
}

fn header(b: &Browser, k: Look) -> El {
    let mut head = row().center_y().gap(8.).child(button(k, "remote-back", "Back to uploaders", false, |s, _| s.uploaders.browser = None));
    if b.kind == "ftp" {
        head = head.child(rune::icon(&WARNING, 15.).color(k.soft)).child(k.label("FTP is not private", k.soft, 13., 500.).role("status"))
    }
    if b.edit.is_none() && b.preview.is_none() {
        head = head.child(button(k, "remote-new", "New folder", false, |s, tx| edit(s, tx, "mkdir", "")).disabled(b.busy || b.listing.is_null()))
    }
    page_header(k, &b.id, head)
}

fn crumbs(b: &Browser, k: Look) -> El {
    let mut path = row().w_full().flex_wrap().gap(3.).center_y();
    let mut sub = String::new();
    for (i, name) in std::iter::once(b.id.as_str()).chain(b.folder.split('/')).enumerate() {
        if i > 0 {
            path = path.child(rune::icon(&icons::CHEVRONRIGHT, 12.).color(k.soft));
            if !sub.is_empty() {
                sub.push('/')
            }
            sub.push_str(name);
        }
        let next = sub.clone();
        let color = if next == b.folder { k.ink } else { k.soft };
        path = path.child(
            ui::control(k, &format!("remote-path-{i}"), name, move |s, _| enter(s, next.clone()))
                .px(5.)
                .max_w(260.)
                .child(k.label(&library_text(name), color, 13., 500.).truncate_middle().min_w(0.).help_when_truncated(library_text(name))),
        )
    }
    path
}

fn search(b: &Browser, k: Look) -> El {
    let input = k
        .input(&b.search, 13.)
        .key("remote-search")
        .hover(k.mat)
        .press(k.mat)
        .label("Search folder")
        .spellcheck(false)
        .placeholder("Search folder", k.soft)
        .on_edit_opt(|s: &mut Window| Some(&mut s.uploaders.browser.as_mut()?.search))
        .on_submit(|s, _| load(s, 0));
    let mut bar = row()
        .w_full()
        .h(k.field_height())
        .px(8.)
        .gap(6.)
        .center_y()
        .radius(6.)
        .fill(k.mat)
        .border(1., k.line)
        .child(rune::icon(&icons::SEARCH, 15.).color(k.soft))
        .child(input.min_w(0.).grow(1.));
    if !b.search.text.is_empty() {
        bar = bar.child(glyph(k, "remote-clear", "Clear search", &icons::X, |s, _| {
            if let Some(b) = &mut s.uploaders.browser {
                b.search = TextEdit::default();
                load(s, 0)
            }
        }))
    }
    bar
}

fn table(b: &Browser, k: Look) -> El {
    let mut header = row().w_full().pl(8.).pr(68.).center_y();
    for (key, label, w) in [("name", "Name", 0.), ("kind", "Kind", 110.), ("size", "Size", 92.)] {
        let mut cell = ui::control(k, &format!("remote-sort-{key}"), label, move |s, _| {
            if let Some(b) = &mut s.uploaders.browser {
                b.desc = b.sort == key && !b.desc;
                b.sort = key;
                load(s, 0)
            }
        })
        .justify_start()
        .gap(4.)
        .child(k.label(label, k.soft, 12., 500.));
        if b.sort == key {
            cell = cell.child(rune::icon(if b.desc { &icons::CHEVRONDOWN } else { &icons::CHEVRONUP }, 12.).color(k.soft))
        }
        header = header.child(if w == 0. { cell.grow(1.).min_w(0.) } else { cell.w(w) });
    }
    let mut table = col().w_full().gap(2.).child(header).child(rune::el().w_full().h(1.).fill(k.line));
    for (i, item) in line::items(&b.listing, "items").iter().enumerate() {
        let name = field(item, "name").to_owned();
        let kind = field(item, "kind");
        let mut line = row().w_full().center_y().min_h(38.).radius(6.).hover(k.mat);
        let dir = kind == "Folder";
        let picture = kind == "Picture";
        let main = if dir {
            let sub = b.path(&name);
            ui::control(k, &format!("remote-open-{i}"), &name, move |s, _| enter(s, sub.clone()))
        } else if picture {
            let file = name.clone();
            ui::control(k, &format!("remote-preview-{i}"), &name, move |s, _| preview(s, file.clone()))
        } else {
            row().center_y()
        };
        let mut main = main.justify_start().grow(1.).min_w(0.).pl(8.).h(36.);
        if dir || picture {
            main = main.child(rune::icon(if dir { &icons::FOLDER } else { &icons::IMAGE }, 16.).color(k.soft).mr(8.))
        }
        let bytes = item["bytes"].as_u64().unwrap_or(0);
        let size = if dir {
            String::new()
        } else if bytes < 1024 {
            format!("{bytes} B")
        } else {
            format!("{} KB", bytes.div_ceil(1024))
        };
        main = main
            .child(
                k.label(&library_text(&name), k.ink, 14., if dir { 500. } else { 400. })
                    .truncate_middle()
                    .help_when_truncated(library_text(&name))
                    .min_w(0.)
                    .grow(1.)
                    .mr(8.),
            )
            .child(k.label(kind, k.soft, 13., 400.).w(110.))
            .child(k.label(&size, k.soft, 13., 400.).w(92.));
        line = line.child(main);
        if dir {
            line = line.child(rune::el().w(68.))
        } else {
            let rename = name.clone();
            line = line
                .child(glyph(k, &format!("remote-rename-{i}"), "Rename", &icons::PENLINE, move |s, tx| edit(s, tx, "rename", &rename)))
                .child(glyph(k, &format!("remote-download-{i}"), "Download", &DOWNLOAD, move |s, tx| edit(s, tx, "download", &name)))
                .pr(8.)
        }
        table = table.child(line);
    }
    let count = b.listing["count"].as_u64().unwrap_or(0);
    if count == 0 {
        return table
            .child(k.label(if b.search.text.is_empty() { "This folder is empty" } else { "No matches" }, k.soft, 14., 400.).mt(18.).role("status"));
    }
    let start = b.offset;
    let mut footer = row()
        .w_full()
        .gap(6.)
        .center_y()
        .mt(12.)
        .child(k.label(&format!("{}–{} of {count}", start + 1, (start + PAGE).min(count)), k.soft, 13., 400.).grow(1.));
    if start > 0 {
        footer = footer.child(button(k, "remote-previous", "Previous", false, move |s, _| load(s, start.saturating_sub(PAGE))))
    }
    if let Some(next) = b.listing["next"].as_u64() {
        footer = footer.child(button(k, "remote-next", "Next", false, move |s, _| load(s, next)))
    }
    table.child(footer)
}

pub(super) fn view(b: &Browser, k: Look, width: f32) -> El {
    let mut body = col().w_full().gap(12.);
    if !b.folder.is_empty() {
        body = body.child(crumbs(b, k))
    }
    if !b.failure.is_empty() {
        let offset = b.offset;
        let mut line = row()
            .center_y()
            .w_full()
            .gap(10.)
            .child(k.label(&library_text(&b.failure), k.danger, 13., 500.).wrap_anywhere().min_w(0.).grow(1.).role("status"));
        if b.edit.is_none() {
            line = line.child(button(k, "remote-reload", "Try again", false, move |s, _| load(s, offset)))
        }
        body = body.child(line)
    }
    if let Some(edit) = &b.edit {
        body = body.child(form(k, edit))
    } else if let Some((name, image)) = &b.preview {
        let file = name.clone();
        let bar = row()
            .w_full()
            .gap(8.)
            .center_y()
            .child(k.label(&library_text(name), k.ink, 14., 500.).min_w(0.).grow(1.).truncate_middle().help_when_truncated(library_text(name)))
            .child(button(k, "remote-close", "Close preview", false, |s, _| {
                if let Some(b) = &mut s.uploaders.browser {
                    b.preview = None
                }
            }))
            .child(button(k, "remote-save", "Download", true, move |s, tx| edit(s, tx, "download", &file)));
        let mut preview = rune::el().w_full().h((width * 0.45).min(440.) - 2.).clip_rounded(5.).fill(k.mat);
        if image.error().is_some() {
            preview = preview.center().child(k.label("Preview unavailable", k.danger, 14., 500.).role("status"));
        } else {
            preview = preview.pixels_fit(image.pixels(), SurfaceFit::Fit);
        }
        body = body.child(bar).child(col().w_full().padding(1.).radius(6.).fill(k.soft).child(preview));
    } else {
        body = body.child(search(b, k));
        if !b.listing.is_null() {
            body = body.child(table(b, k))
        }
    }
    if b.busy {
        body = col().w_full().gap(12.).child(body.inert()).child(k.status("Waiting for server…", 14.).key("remote-loading"));
    }
    page_body("remote-scroll", header(b, k), body)
}
