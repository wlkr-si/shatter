mod remote;
use super::*;
use line::{ask, field, rows};
use rune::{Image, SecretInput, SurfaceFit, secret_input};
use ui::glyph;
use ui::{choice_panel, field_box};

#[derive(Default)]
pub struct Uploaders {
    path: TextEdit,
    profiles: Vec<String>,
    directory: Directory,
    stores: Value,
    browser: Option<remote::Browser>,
    more: Option<String>,
    active: String,
    picture: String,
    movie: String,
    recent: Vec<Receipt>,
    confirm: bool,
    profile: Option<Profile>,
    test: Option<(String, TextEdit)>,
    deleting: Option<String>,
    draft: Option<(TextEdit, TextEdit)>,
    prompts: Vec<Prompt>,
    choose: Option<String>,
    qr: Option<Image>,
}

struct Receipt {
    receipt: Value,
    title: String,
    host: String,
    thumbnail: Option<Image>,
}

impl Receipt {
    fn new(receipt: Value, meta: Option<&Value>, cache: Option<&ImageCache>) -> Self {
        let url = field(&receipt, "url");
        let remote = url.split_once("://");
        let authority = remote.map_or("", |(_, rest)| rest.split(['/', '?', '#']).next().unwrap_or_default());
        let host = authority.rsplit('@').next().unwrap_or_default();
        let host = if host.is_empty() { field(&receipt, "uploader") } else { host };
        let basename = |path: &str| path.rsplit('/').find(|part| !part.is_empty()).unwrap_or_default().to_owned();
        let title = if let Some(meta) = meta {
            library::name(meta).to_owned()
        } else {
            let key = field(&receipt, "key");
            let path = remote.and_then(|(_, rest)| rest.split_once('/')).map_or("", |(_, path)| path);
            let file = basename(if key.is_empty() { path.split(['?', '#']).next().unwrap_or_default() } else { key });
            let id = field(&receipt, "id");
            let file = file.strip_prefix(id).and_then(|rest| rest.strip_prefix('-')).unwrap_or(&file);
            if file.is_empty() { "Upload".into() } else { file.to_owned() }
        };
        let thumbnail = cache.zip(meta).and_then(|(cache, meta)| {
            let path = field(meta, "thumb");
            (!path.is_empty()).then(|| cache.file_scaled(path, 48., 2.))
        });
        Self { host: host.to_owned(), receipt, title, thumbnail }
    }
}

impl Uploaders {
    pub fn hide_credentials(&mut self) {
        if let Some((_, edit)) = &mut self.draft {
            edit.set_revealed(false);
        }
    }

    pub fn leave(&mut self) {
        self.draft = None;
        self.prompts.clear();
    }
}

impl Window {
    pub fn uploaders(&mut self) {
        self.uploaders.browser = None;
        self.uploaders.more = None;
        self.uploaders.prompts.clear();
        self.uploaders.confirm = false;
        self.uploaders.deleting = None;
        self.uploaders.test = None;
        if self.uploaders.profile.as_ref().is_some_and(|p| p.kind != "folder") {
            self.uploaders.profile = None;
        }
        self.run_quietly(
            || {
                let profiles = ask(json!({"ask":"uploader.list"}))?;
                let recent = ask(json!({"ask":"share.history","limit":20}))?;
                let mut records = BTreeMap::new();
                let receipts = rows(&recent, "items");
                for item in &receipts {
                    let id = field(item, "capture");
                    if !id.is_empty() {
                        records.entry(id.to_owned()).or_insert_with(|| ask(json!({"ask":"history.show","id":id})).ok());
                    }
                }
                Ok((profiles, receipts, records))
            },
            |s, (profiles, recent, records)| {
                s.uploaders.profiles = line::strings(&profiles, "items").map(str::to_owned).collect();
                if s.uploaders.directory.start >= s.uploaders.directory.matches(s.uploaders.profiles.iter().map(String::as_str)).len() {
                    s.uploaders.directory.start = 0;
                }
                s.uploaders.stores = profiles["remote"].clone();
                s.uploaders.active = field(&profiles, "active").into();
                s.uploaders.picture = field(&profiles, "picture").into();
                s.uploaders.movie = field(&profiles, "movie").into();
                s.uploaders.recent = recent
                    .into_iter()
                    .map(|receipt| {
                        let meta = records.get(field(&receipt, "capture")).and_then(Option::as_ref);
                        Receipt::new(receipt, meta, s.cache.as_ref())
                    })
                    .collect();
            },
        )
    }
    fn import_profile(&mut self, tx: &mut Tx) {
        let path = self.uploaders.path.text.trim().to_owned();
        if path.is_empty() {
            tx.focus("uploader-path", true);
            return;
        }
        tx.blur();
        self.run(
            move || line::file_command(&["uploader", "import", &path]),
            |s, _| {
                s.uploaders.path = TextEdit::new("");
                s.uploaders()
            },
        )
    }
    fn use_profile(&mut self, id: String) {
        self.run(move || ask(json!({"ask":"uploader.set","id":id})), |s, _| s.uploaders())
    }
    fn share_picture(&mut self) {
        self.uploaders.confirm = false;
        let Some(entry) = &self.library.selected else { return };
        let id = field(entry, "id").to_owned();
        let profile = self.uploaders.destination(entry).to_owned();
        let answers = self.uploaders.answers();
        let board = tools::offscreen_board();
        let sound = board.is_none();
        self.run(
            move || {
                let mut args = vec!["share", &id, "--uploader", &profile];
                if sound {
                    args.push("--sound");
                }
                send(&args, answers, board.as_deref())
            },
            Window::uploaded,
        );
    }
    fn uploaded(&mut self, result: Value) {
        self.uploaders();
        self.show_share_result(&result);
    }
    pub(super) fn show_share_result(&mut self, result: &Value) {
        self.uploaders.qr = None;
        self.uploaders.choose = None;
        let after = &result["after"];
        if matches!(field(after, "action"), "ask" | "qr") {
            self.uploaders.choose = Some(field(result, "id").to_owned());
            self.show_code(after);
        }
        self.notice = field(result, "warning").to_owned();
    }
    fn show_code(&mut self, result: &Value) {
        let path = field(result, "out");
        if !path.is_empty() {
            self.uploaders.qr = self.cache.as_ref().map(|cache| cache.file_scaled(path, 312., 2.));
        }
    }
    fn prepare_upload(&mut self, id: String, test: bool) {
        let profile = id.clone();
        self.run(
            move || ask(json!({"ask":"uploader.inputs","id":profile})),
            move |s, v| {
                s.uploaders.prompts = rows(&v, "items").into_iter().map(Prompt::new).collect();
                s.uploaders.test = test.then(|| (id, TextEdit::new("")));
                s.uploaders.confirm = !test;
            },
        );
    }
}

pub(super) fn escape(s: &mut Window, tx: &mut Tx) -> bool {
    let u = &mut s.uploaders;
    let target = if u.browser.is_some() {
        return remote::escape(u, tx);
    } else if u.draft.take().is_some() {
        "new-sxcu".into()
    } else if let Some(p) = u.profile.take() {
        format!("storage-{}", if p.kind == "ftp" { "ftps" } else { p.kind })
    } else if let Some(id) = u.more.take() {
        format!("more-{id}")
    } else if let Some(id) = u.deleting.take() {
        format!("delete-{id}")
    } else if let Some((id, _)) = u.test.take() {
        format!("more-{id}")
    } else if std::mem::take(&mut u.confirm) {
        "share".into()
    } else if let Some(id) = u.choose.take() {
        u.qr = None;
        format!("actions-{id}")
    } else {
        return false;
    };
    tx.focus_when_shown(target, true);
    true
}

pub fn view(s: &Window, k: Look, width: f32) -> El {
    let u = &s.uploaders;
    if let Some(browser) = &u.browser {
        return remote::view(browser, k, width);
    }
    if let Some((name, source)) = &u.draft {
        return draft_view(k, width, name, source);
    }
    if let Some(profile) = &u.profile {
        return storage(profile, k, width);
    }
    let first = u.profiles.is_empty();
    let input = k
        .entry(&u.path, "uploader-path", "Uploader path")
        .spellcheck(false)
        .placeholder("Uploader file (.sxcu)", k.soft)
        .on_edit(|s: &mut Window| &mut s.uploaders.path)
        .on_submit(|s: &mut Window, tx| s.import_profile(tx));
    let import = row()
        .w_full()
        .gap(8.)
        .center_y()
        .child(field_box(k, 0., input).grow(1.))
        .child(button(k, "choose-uploader", "Choose…", false, |_, tx| {
            tx.open_file(rune::FileDialogOptions::new().filter("Uploader", &["sxcu", "json"]), |s: &mut Window, result, tx| {
                if let Ok(Some(path)) = result {
                    s.uploaders.path = TextEdit::new(path.to_string_lossy());
                    tx.focus("uploader-path", false)
                }
            })
        }))
        .child(button(k, "import-uploader", "Import", !u.path.text.trim().is_empty(), Window::import_profile));
    let mut kinds = row().center_y().gap(6.).child(k.label("Storage", k.soft, 13., 500.).mr(8.));
    for (kind, title) in [("folder", "Folder"), ("sftp", "SFTP"), ("ftps", "FTP"), ("s3", "S3"), ("webdav", "WebDAV")] {
        let start = first && kind == "folder" && u.path.text.trim().is_empty();
        let label = if first && kind == "folder" { "Add folder…" } else { title };
        kinds = kinds.child(button(k, &format!("storage-{kind}"), label, start, move |s, tx| {
            s.uploaders.profile = Some(Profile::new(kind, title));
            tx.focus_when_shown("storage-name", true)
        }))
    }
    let create = button(k, "new-sxcu", "New SXCU", false, |s, tx| {
        tx.focus_when_shown("sxcu-name", true);
        s.uploaders.draft = Some((
            TextEdit::new(""),
            TextEdit::new("{\n  \"RequestURL\": \"https://\",\n  \"Body\": \"Binary\",\n  \"URL\": \"{response}\"\n}").secure(),
        ));
    });
    let mut list = col().w_full().gap(12.);
    if first {
        let status = if s.pending > 0 { "Loading uploaders…" } else { "No uploaders yet" };
        list = list.child(row().w_full().center_y().justify_between().child(k.status(status, 14.)).child(create)).child(kinds).child(import);
    } else {
        list = list.child(import).child(kinds);
        list = list.child(row().w_full().center_y().justify_between().mt(14.).child(k.label("Your uploaders", k.ink, 16., 600.).role("heading")).child(create));
    }
    if let Some(id) = &u.choose {
        list = list.child(chooser(k, id, u));
    }
    let matches = u.directory.matches(u.profiles.iter().map(String::as_str));
    if u.profiles.len() > PAGE_SIZE || !u.directory.query.text.is_empty() {
        list = list.child(u.directory.toolbar(
            k,
            "uploaders",
            matches.len(),
            |s| &mut s.uploaders.directory,
            |s| {
                s.uploaders.more = None;
                s.uploaders.test = None;
            },
        ));
    }
    for index in matches.into_iter().skip(u.directory.start).take(PAGE_SIZE) {
        let id = &u.profiles[index];
        let name = id.clone();

        let active = u.active == *id;
        let action = if active {
            k.label("Default", k.focus, 13., 500.).mr(12.).key(format!("active-{id}")).role("status")
        } else {
            button(k, &format!("use-{id}"), "Set as default", false, move |s, _| s.use_profile(name.clone()))
        };
        list = list.child(
            row()
                .key(format!("uploader-row-{id}"))
                .min_h(36.)
                .w_full()
                .gap(8.)
                .center_y()
                .child(k.label(&library_text(id), k.ink, 14., 500.).min_w(0.).grow(1.).truncate_middle().help_when_truncated(library_text(id)))
                .child(action)
                .child(remote::browse(k, id, &u.stores))
                .child(remote::more(k, id, u)),
        );
        if let Some((target, edit)) = &u.test
            && target == id
        {
            let file = k
                .entry(edit, "test-file", "Test file path")
                .placeholder("File to upload", k.soft)
                .on_edit_opt(|s: &mut Window| s.uploaders.test.as_mut().map(|(_, f)| f));
            list = list.child(prompt_view(k, u)).child(
                row()
                    .center_y()
                    .gap(8.)
                    .w_full()
                    .child(field_box(k, 0., file).grow(1.))
                    .child(button(k, "pick-test", "Choose…", false, |_, tx| {
                        tx.open_file(rune::FileDialogOptions::new(), |s: &mut Window, result, _| {
                            if let Ok(Some(path)) = result
                                && let Some((_, edit)) = &mut s.uploaders.test
                            {
                                *edit = TextEdit::new(path.to_string_lossy())
                            }
                        })
                    }))
                    .child(button(k, "cancel-test", "Cancel", false, |s, _| s.uploaders.test = None))
                    .child(button(k, "send-test", "Upload test", true, |s, tx| {
                        let Some((id, edit)) = &s.uploaders.test else { return };
                        let id = id.clone();
                        let path = edit.text.trim().to_owned();
                        if path.is_empty() {
                            return tx.focus("test-file", false);
                        }
                        tx.blur();
                        let answers = s.uploaders.answers();
                        let board = tools::offscreen_board();
                        s.run(move || send(&["uploader", "test", &id, "--file", &path], answers, board.as_deref()), Window::uploaded)
                    })),
            )
        }
    }
    if let Some(entry) = &s.library.selected
        && !u.destination(entry).is_empty()
    {
        let target = u.destination(entry).to_owned();
        let title = format!("{} → {}", field(entry, "name"), target);
        if u.confirm {
            list = list.child(prompt_view(k, u));
        }
        let actions = if u.confirm {
            row().gap(8.).child(button(k, "cancel-share", "Cancel", false, |s, _| s.uploaders.confirm = false)).child(button(
                k,
                "send-share",
                "Upload",
                true,
                |s, _| s.share_picture(),
            ))
        } else {
            button(k, "share", "Share…", false, move |s, _| s.prepare_upload(target.clone(), false))
        };
        list = list.child(
            row()
                .mt(12.)
                .gap(12.)
                .w_full()
                .center_y()
                .justify_between()
                .child(k.label(&library_text(&title), k.ink, 14., 400.).min_w(0.).truncate_middle().help_when_truncated(library_text(&title)))
                .child(actions),
        );
    }
    if !u.recent.is_empty() {
        list = list.child(k.label("Recent uploads", k.ink, 16., 600.).mt(20.).role("heading"));
        for entry in &u.recent {
            let item = &entry.receipt;
            let id = field(item, "id").to_owned();
            let url = field(item, "url");
            let mut preview = rune::el().size(46., 34.).radius(4.).fill(k.mat).a11y_hidden();
            if let Some(thumb) = &entry.thumbnail {
                preview = preview.pixels_fit(thumb.pixels(), SurfaceFit::Fit);
            }
            let mut record = row().w_full().min_h(42.).gap(10.).center_y().child(preview).child(
                col()
                    .min_w(0.)
                    .grow(1.)
                    .gap(2.)
                    .child(
                        k.label(&library_text(&entry.title), k.ink, 13., 500.)
                            .truncate_middle()
                            .min_w(0.)
                            .help_when_truncated(library_text(&entry.title)),
                    )
                    .child(
                        k.label(&library_text(&entry.host), k.soft, 12., 400.)
                            .truncate_middle()
                            .min_w(0.)
                            .help_when_truncated(library_text(&entry.host)),
                    ),
            );
            if item["source_changed"] == true && item["deleted"] != true {
                record = record.child(k.failure("Capture changed"));
            }
            if item["deleted"] == true {
                record = record.child(k.label("Deleted", k.soft, 13., 400.))
            } else if item["unconfirmed"] == true && item["source_changed"] != true {
                record = record.child(k.failure("Unconfirmed"));
            } else if u.deleting.as_ref() == Some(&id) {
                record = record.child(button(k, "cancel-delete", "Cancel", false, |s, _| s.uploaders.deleting = None)).child(button(
                    k,
                    "confirm-delete",
                    "Delete from host",
                    true,
                    move |s, _| {
                        let id = id.clone();
                        s.run(move || ask(json!({"ask":"share.delete","id":id,"yes":true})), |s, _| s.uploaders())
                    },
                ))
            } else {
                if !url.is_empty() {
                    let show = id.clone();
                    if url.starts_with("https://") || url.starts_with("http://") {
                        record = record.child(button(k, &format!("actions-{id}"), "Actions…", false, move |s, _| {
                            s.uploaders.qr = None;
                            s.uploaders.choose = Some(show.clone());
                        }));
                    }
                    let copy = url.to_string();
                    record = record.child(glyph(k, &format!("copy-{id}"), "Copy link", &icons::COPY, move |_, tx| tx.copy(copy.clone())))
                }
                if !field(item, "storage").is_empty() || !field(item, "deletion").is_empty() {
                    record = record.child(glyph(k, &format!("delete-{id}"), "Delete from host", &icons::TRASH2, move |s, tx| {
                        tx.focus_when_shown("cancel-delete", true);
                        s.uploaders.deleting = Some(id.clone())
                    }))
                }
            }
            list = list.child(record)
        }
    }
    let list = list.on_drop_files(|s: &mut Window, paths, tx| {
        if let Some(file) = paths.first()
            && file.extension().is_some_and(|ext| ext.eq_ignore_ascii_case("sxcu"))
        {
            s.uploaders.path = TextEdit::new(file.to_string_lossy());
            s.import_profile(tx)
        }
    });
    let page = page(k, "Uploaders", rune::el(), list);
    if let Some(id) = &u.more { page.child(remote::menu(k, id)) } else { page }
}

struct Profile {
    tls_mode: Option<&'static str>,
    no_overwrite: bool,
    kind: &'static str,
    title: &'static str,
    fields: Vec<(&'static str, &'static str, TextEdit)>,
    secrets: Vec<(&'static str, &'static str, SecretInput)>,
}
impl Profile {
    fn new(kind: &'static str, title: &'static str) -> Self {
        let mut keys = vec![("name", "Name")];
        let mut hidden = vec![];
        if matches!(kind, "sftp" | "ftps" | "ftp") {
            keys.extend([("Host", "Host"), ("Port", "Port")])
        }
        keys.push((
            "Endpoint",
            match kind {
                "folder" => "Folder",
                "sftp" | "ftps" | "ftp" => "Remote folder",
                _ => "HTTPS endpoint",
            },
        ));
        if kind == "s3" {
            keys.extend([("Region", "Region"), ("Expires", "Link lifetime (s)")]);
            hidden.extend([("AccessKey", "Access key"), ("SecretKey", "Secret key")])
        }
        if matches!(kind, "ftps" | "ftp") {
            hidden.extend([("Username", "Username"), ("Password", "Password")])
        }
        if kind == "webdav" {
            hidden.push(("Authorization", "Authorization"))
        }
        keys.extend([("Folder", "Subfolder"), ("Link", "Public link pattern")]);
        Self {
            kind,
            title,
            tls_mode: None,
            no_overwrite: false,
            fields: keys.into_iter().map(|(key, label)| (key, label, TextEdit::new(""))).collect(),
            secrets: hidden.into_iter().map(|(key, label)| (key, label, SecretInput::empty().single_line())).collect(),
        }
    }
    fn tls_mode(&self) -> &'static str {
        self.tls_mode.unwrap_or_else(|| {
            if self.fields.iter().any(|(key, _, edit)| *key == "Port" && edit.text.trim().parse::<u16>() == Ok(21)) { "explicit" } else { "implicit" }
        })
    }
    fn request(&self) -> Reply<Value> {
        let mut doc = json!({"Storage":self.kind});
        if self.kind == "ftps" {
            doc["TLSMode"] = json!(self.tls_mode());
        }
        if matches!(self.kind, "ftp" | "ftps") {
            doc["AllowInsecure"] = json!(self.kind == "ftp");
            doc["NoOverwrite"] = json!(self.no_overwrite);
        }
        let id = self.fields[0].2.text.trim();
        if id.is_empty() {
            return Err("Name the uploader.".into());
        }
        for (key, title, edit) in self.fields.iter().skip(1) {
            let value = edit.text.trim();
            if value.is_empty() {
                continue;
            }
            doc[key] = if matches!(*key, "Port" | "Expires") {
                json!(value.parse::<u64>().map_err(|_| format!("Enter a number for {title}."))?)
            } else {
                json!(value)
            }
        }
        for (key, _, input) in &self.secrets {
            if !input.is_empty() {
                input.expose_secret(|value| doc[key] = json!(value))
            }
        }
        Ok(json!({"ask":"uploader.import","id":id,"source":doc.to_string()}))
    }
}
fn storage(p: &Profile, k: Look, width: f32) -> El {
    let mut form = col().gap(10.).w_full();
    let label = |title| k.label(title, k.ink, 14., 400.).w(width - column(width) - 10.).wrap().shrink_by(0.);
    let field = |input| field_box(k, 0., input).min_w(0.).grow(1.);
    if matches!(p.kind, "ftp" | "ftps") {
        form = form.child(remote::protocol(k, p, width - column(width)));
    }
    for (i, (key, title, edit)) in p.fields.iter().enumerate() {
        let input = k
            .entry(edit, format!("storage-{key}"), title)
            .spellcheck(false)
            .on_edit_opt(move |s: &mut Window| s.uploaders.profile.as_mut()?.fields.get_mut(i).map(|f| &mut f.2));
        let picker = *key == "Endpoint" && p.kind == "folder";
        let mut item = row().gap(10.).w_full().center_y().child(label(title)).child(field(input));
        if picker {
            item = item.child(
                button(k, "storage-choose", "Choose…", false, move |_, tx| {
                    tx.open_folder(rune::FileDialogOptions::new(), move |s: &mut Window, result, _| {
                        if let Ok(Some(path)) = result
                            && let Some(p) = &mut s.uploaders.profile
                        {
                            p.fields[i].2 = TextEdit::new(path.to_string_lossy())
                        }
                    })
                })
                .shrink_by(0.),
            )
        }
        form = form.child(item)
    }
    for (i, (key, title, secret)) in p.secrets.iter().enumerate() {
        let input = secret_input(secret, k.text(13., 400.))
            .color(k.ink)
            .align_y(rune::Align::Center)
            .w_full()
            .key(format!("storage-{key}"))
            .label(*title)
            .on_secret_edit_opt(move |s: &mut Window| s.uploaders.profile.as_mut()?.secrets.get_mut(i).map(|f| &mut f.2));
        form = form.child(row().gap(10.).center_y().w_full().child(label(title)).child(field(input)))
    }
    let actions = row().gap(8.).child(button(k, "cancel-storage", "Cancel", false, |s, tx| { escape(s, tx); })).child(button(
        k,
        "save-storage",
        "Add",
        true,
        |s, tx| {
            let Some(p) = &s.uploaders.profile else { return };
            let request = match p.request() {
                Ok(request) => request,
                Err(why) => return s.fail(why),
            };
            tx.blur();
            s.run(
                move || ask(request),
                |s, v| {
                    s.uploaders.profile = None;
                    s.uploaders();
                    s.notice = v["warning"].as_str().unwrap_or("").to_owned()
                },
            )
        },
    ));
    page(k, p.title, actions, form)
}

struct Prompt {
    item: Value,
    edit: TextEdit,
    choice: usize,
}

impl Prompt {
    fn new(item: Value) -> Self {
        let edit = TextEdit::new(field(&item, "initial"));
        let edit = if item["private"] == true { edit.secure() } else { edit };
        Self { item, edit, choice: 0 }
    }
}

impl Uploaders {
    fn destination(&self, entry: &Value) -> &str {
        if field(entry, "kind") == "video" { &self.movie } else { &self.picture }
    }
    fn answers(&self) -> Value {
        let mut answers = json!({});
        for prompt in &self.prompts {
            if prompt.item["optional"] == true && prompt.edit.text.is_empty() && field(&prompt.item, "initial").is_empty() {
                continue;
            }
            answers[field(&prompt.item, "name")] =
                if line::items(&prompt.item, "choices").is_empty() { json!(prompt.edit.text) } else { json!(prompt.choice) };
        }
        answers
    }
}

fn send(args: &[&str], answers: Value, board: Option<&str>) -> Reply<Value> {
    use std::{
        io::Write,
        process::{Command, Stdio},
    };
    let mut args = args.to_vec();
    if let Some(board) = board { args.extend(["--pasteboard", board]); }
    if answers == json!({}) {
        return line::file_command(&args);
    }
    let exe = std::env::current_exe().map_err(|_| "Cannot locate Shatter.")?;
    let app = exe.ancestors().nth(5).ok_or("Cannot locate Shatter.")?;
    let mut child = Command::new(app.join("MacOS/Shatter"))
        .args(args)
        .args(["--answers-stdin", "--json"])
        .env("SHATTER_HOME", line::home())
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .map_err(|_| "Cannot run Shatter.")?;
    let sent = child.stdin.take().unwrap().write_all(answers.to_string().as_bytes());
    let result = child.wait_with_output().map_err(|_| "Check share history before trying again.")?;
    sent.map_err(|_| "Could not send answers.")?;
    let reply: Value = serde_json::from_slice(&result.stdout).map_err(|_| "Check share history before trying again.")?;
    if let Some(message) = reply["error"].as_str() {
        return Err(message.to_owned());
    }
    Ok(reply)
}

fn prompt_view(k: Look, u: &Uploaders) -> El {
    let mut form = col().w_full().gap(8.).key("upload-prompts");
    for (i, prompt) in u.prompts.iter().enumerate() {
        let label = field(&prompt.item, "label");
        let choices = line::items(&prompt.item, "choices");
        let mut line = row().w_full().center_y().gap(8.).child(k.label(label, k.ink, 13., 500.).w(136.).truncate());
        if choices.is_empty() {
            let input = k
                .entry(&prompt.edit, format!("answer-{i}"), label)
                .on_edit_opt(move |s: &mut Window| s.uploaders.prompts.get_mut(i).map(|p| &mut p.edit));
            line = line.child(field_box(k, 0., input).min_w(0.).grow(1.));
        } else {
            let mut options = col().gap(4.).min_w(0.).grow(1.);
            for (j, choice) in choices.iter().enumerate() {
                let name = choice.as_str().unwrap_or_default();
                options = options.child(
                    ui::control(k, &format!("answer-{i}-{j}"), name, move |s, _| {
                        if let Some(p) = s.uploaders.prompts.get_mut(i) {
                            p.choice = j;
                        }
                    })
                    .w_full()
                    .px(10.)
                    .role("radio")
                    .checked(prompt.choice == j)
                    .border(1., if prompt.choice == j { k.focus } else { rune::Color::TRANSPARENT })
                    .fill(if prompt.choice == j { k.focus.alpha(0.12) } else { k.mat })
                    .child(k.label(&library_text(name), k.ink, 13., 500.).truncate().min_w(0.).help_when_truncated(library_text(name))),
                );
            }
            line = line.child(options);
        }
        form = form.child(line);
    }
    form
}

fn chooser(k: Look, id: &str, u: &Uploaders) -> El {
    let mut actions = row().w_full().center_y().gap(5.);
    for (action, title) in [("copy", "Copy link"), ("markdown", "Markdown"), ("html", "HTML"), ("qr", "QR code"), ("open", "Open")] {
        let target = id.to_owned();
        actions = actions.child(button(k, &format!("after-{action}"), title, false, move |s, _| {
            let board = tools::offscreen_board();
            let mut request = json!({"ask":"share.finish","id":target,"after":action,"front":action=="open" && board.is_none()});
            if let Some(board) = board { request["pasteboard"] = json!(board); }
            s.run(
                move || ask(request),
                move |s, v| {
                    if action == "qr" {
                        s.show_code(&v);
                    } else {
                        s.uploaders.choose = None;
                        s.uploaders.qr = None;
                    }
                },
            );
        }));
    }
    let done = button(k, "after-done", "Done", false, |s, _| {
        s.uploaders.choose = None;
        s.uploaders.qr = None;
    });
    let mut pane = choice_panel(k, "after-upload", "After sending", actions, done);
    if let Some(image) = &u.qr {
        pane = pane.child(rune::el().size(230., 230.).pixels_fit(image.pixels(), SurfaceFit::Fit).label("Upload QR code"));
    }
    pane
}

fn syntax(text: &str, k: Look) -> Vec<rune::Span> {
    let mut spans = Vec::new();
    let mut chars = text.char_indices().peekable();
    let xml = text.trim_start().starts_with('<');
    while let Some((start, ch)) = chars.next() {
        if spans.len() >= 12000 {
            break;
        }
        if ch == '"' || (xml && ch == '<') {
            let end_char = if xml { '>' } else { '"' };
            let mut end = text.len();
            while let Some((i, c)) = chars.next() {
                if c == '\\' && !xml {
                    chars.next();
                    continue;
                }
                if c == end_char {
                    end = i + 1;
                    break;
                }
            }
            let key = xml || text[end..].trim_start().starts_with(':');
            spans.push(rune::Span::new(start, end).color(if key { k.focus } else { k.ink }).mono());
        } else if !xml && !ch.is_whitespace() {
            spans.push(rune::Span::new(start, start + ch.len_utf8()).color(k.soft).mono());
        }
    }
    spans
}

fn mask_source(text: &str) -> String {
    let mut masked = text.as_bytes().to_vec();
    if !serde_json::from_str::<Value>(text).is_ok_and(|v| v.is_object()) {
        for byte in &mut masked {
            if !byte.is_ascii_whitespace() && !b"{}[]\":,".contains(byte) {
                *byte = b'*';
            }
        }
        return String::from_utf8(masked).unwrap_or_default();
    }
    let mut chars = text.char_indices();
    let mut key = String::new();
    let mut depth = 0;
    while let Some((start, ch)) = chars.next() {
        if ch != '"' {
            match ch {
                '{' | '[' => depth += 1,
                '}' | ']' => depth -= 1,
                c if c.is_ascii_digit() || c == '-' => masked[start] = b'*',
                _ => {}
            }
            continue;
        }
        while let Some((end, c)) = chars.next() {
            if c == '\\' {
                chars.next();
            } else if c == '"' {
                let token = serde_json::from_str::<String>(&text[start..=end]).unwrap_or_default();
                if text[end + 1..].trim_start().starts_with(':') {
                    key = token;
                } else if token != "REPLACE_CREDENTIAL" && !(depth == 1 && public_value(&key, &token)) {
                    masked[start + 1..end].fill(b'*');
                }
                break;
            }
        }
    }
    String::from_utf8(masked).unwrap_or_default()
}

fn public_value(key: &str, value: &str) -> bool {
    match key {
        "RequestURL" | "ThumbnailURL" | "DeletionURL" | "URL" | "Endpoint" | "Link" => {
            matches!(value, "{response}" | "{filename}")
                || value.starts_with("{json:") && value.ends_with('}')
                || value.split_once("://").is_some_and(|(scheme, rest)| {
                    matches!(scheme, "http" | "https") && !rest.contains(['@', '?', '#', '%', '{']) && !rest.trim_end_matches('/').contains('/')
                })
        }
        "Body" => matches!(value, "None" | "Binary" | "MultipartFormData" | "FormURLEncoded" | "JSON" | "XML"),
        "RequestMethod" => matches!(value, "GET" | "POST" | "PUT" | "PATCH" | "DELETE" | "HEAD"),
        "Storage" => matches!(value, "folder" | "sftp" | "ftp" | "ftps" | "s3" | "webdav"),
        _ => false,
    }
}

fn draft_view(k: Look, width: f32, name: &TextEdit, source: &TextEdit) -> El {
    let mut view = source.clone().secure().revealed(true);
    let reveal = source.is_revealed() && !rune::is_headless();
    if !reveal {
        view.replace_text(mask_source(&source.text));
        view.set_selection(source.anchor, source.focus);
    }
    let (key, label) = if reveal { ("hide-sxcu", "Hide credentials") } else { ("reveal-sxcu", "Show credentials") };
    let actions = row()
        .center_y()
        .gap(8.)
        .child(button(k, "cancel-sxcu", "Cancel", false, |s, tx| { escape(s, tx); }))
        .child(button(k, key, label, false, |s, _| {
            if let Some((_, source)) = &mut s.uploaders.draft {
                source.set_secure(true);
                source.set_revealed(!source.is_revealed());
            }
        }).disabled(rune::is_headless()))
        .child(button(k, "format-sxcu", "Format", false, |s, _| {
            s.uploaders.hide_credentials();
            let Some((_, source)) = &s.uploaders.draft else { return };
            let text = source.clone().secure();
            let req = json!({"ask":"uploader.format","source":text.text});
            s.run(
                move || ask(req),
                move |s, v| {
                    if let Some((_, edit)) = &mut s.uploaders.draft
                        && edit.text == text.text
                    {
                        *edit = TextEdit::new(field(&v, "source")).secure();
                    }
                },
            );
        }))
        .child(button(k, "save-sxcu", "Save copy", true, |s, tx| {
            s.uploaders.hide_credentials();
            let Some((name, source)) = &s.uploaders.draft else { return };
            if name.text.trim().is_empty() {
                return tx.focus("sxcu-name", true);
            }
            let req = json!({"ask":"uploader.import","id":name.text.trim(),"source":source.text});
            tx.blur();
            s.run(
                move || ask(req),
                |s, _| {
                    s.uploaders.draft = None;
                    s.uploaders()
                },
            );
        }));
    let name = k
        .entry(name, "sxcu-name", "Uploader ID")
        .placeholder("New uploader ID", k.soft)
        .on_edit_opt(|s: &mut Window| s.uploaders.draft.as_mut().map(|d| &mut d.0));
    let code = rune::text_input(&view, k.text(13., 400.))
        .key("sxcu-source")
        .label("Uploader source")
        .w_full()
        .min_h(380.)
        .spellcheck(false)
        .color(k.ink)
        .spans(syntax(&view.text, k))
        .focus_ring(2., 2., k.focus)
        .on_edit_opt(|s: &mut Window| {
            let (_, source) = s.uploaders.draft.as_mut()?;
            if !source.is_secure() {
                source.set_secure(true);
            }
            Some(source)
        });
    page(
        k,
        "SXCU editor",
        actions,
        col().w_full().gap(12.).child(field_box(k, column(width), name)).child(col().w_full().radius(6.).fill(k.mat).px(12.).py(12.).child(code)),
    )
}
