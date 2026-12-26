use super::*;
use line::{ask, field, rows};
use rune::{Image, SecretInput, SurfaceFit, secret_input};
use settings::{field_box, page};
use ui::glyph;

pub struct Uploaders {
    path: TextEdit,
    profiles: Vec<String>,
    active: String,
    recent: Vec<Receipt>,
    confirm: bool,
    profile: Option<Profile>,
    test: Option<(String, TextEdit)>,
    deleting: Option<String>,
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
    pub fn new() -> Self {
        Self {
            path: TextEdit::new(""),
            profiles: Vec::new(),
            active: String::new(),
            recent: Vec::new(),
            confirm: false,
            profile: None,
            test: None,
            deleting: None,
        }
    }
}

impl Window {
    pub fn uploaders(&mut self) {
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
                s.uploaders.profiles = rows(&profiles, "items").into_iter().filter_map(|p| p.as_str().map(str::to_owned)).collect();
                s.uploaders.active = field(&profiles, "active").into();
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
        let profile = self.uploaders.active.clone();
        self.run(move || line::file_command(&["share", &id, "--uploader", &profile]), |s, _| s.uploaders());
    }
}

pub fn view(s: &Window, k: Look, width: f32) -> El {
    let u = &s.uploaders;
    let w = (width - 72.).min(740.);
    if let Some(profile) = &u.profile {
        return storage(profile, k, width);
    }
    let input = k
        .input(&u.path, 13.)
        .key("uploader-path")
        .label("Uploader path")
        .w_full()
        .spellcheck(false)
        .placeholder("Uploader file (.sxcu)", k.soft)
        .on_edit(|s: &mut Window| &mut s.uploaders.path)
        .on_submit(|s: &mut Window, tx| s.import_profile(tx));
    let import = row()
        .w_full()
        .gap(8.)
        .center_y()
        .child(field_box(k, w - 186., input).grow(1.))
        .child(button(k, "choose-uploader", "Choose…", false, |_, tx| {
            tx.open_file(rune::FileDialogOptions::new().filter("Uploader", &["sxcu", "json"]), |s: &mut Window, result, tx| {
                if let Ok(Some(path)) = result {
                    s.uploaders.path = TextEdit::new(path.to_string_lossy());
                    tx.focus("uploader-path", false)
                }
            })
        }))
        .child(button(k, "import-uploader", "Import", true, Window::import_profile));
    let mut kinds = row().center_y().gap(6.).child(k.label("Storage", k.soft, 13., 500.).mr(8.));
    for (kind, title) in [("folder", "Folder"), ("sftp", "SFTP"), ("s3", "S3"), ("webdav", "WebDAV")] {
        kinds = kinds.child(button(k, &format!("storage-{kind}"), title, false, move |s, tx| {
            s.uploaders.profile = Some(Profile::new(kind, title));
            tx.focus_when_shown("storage-name", true)
        }))
    }
    let mut list = col().w_full().gap(12.).child(import).child(kinds).child(k.label("Your uploaders", k.ink, 16., 600.).role("heading").mt(14.));
    for id in &u.profiles {
        let name = id.clone();
        let test = id.clone();
        let active = u.active == *id;
        let action = if active {
            k.label("Default", k.focus, 13., 500.).mr(12.).key(format!("active-{id}")).role("status")
        } else {
            button(k, &format!("use-{id}"), "Set as default", false, move |s, _| s.use_profile(name.clone()))
        };
        list =
            list.child(
                row().h(36.).w_full().gap(8.).center_y().child(k.label(id, k.ink, 14., 500.).min_w(0.).grow(1.).truncate()).child(action).child(
                    button(k, &format!("test-{id}"), "Test…", false, move |s, tx| {
                        s.uploaders.test = Some((test.clone(), TextEdit::new("")));
                        tx.focus_when_shown("test-file", true)
                    }),
                ),
            );
        if let Some((target, edit)) = &u.test
            && target == id
        {
            let file = k
                .input(edit, 13.)
                .key("test-file")
                .label("Test file path")
                .w_full()
                .placeholder("File to upload", k.soft)
                .on_edit_opt(|s: &mut Window| s.uploaders.test.as_mut().map(|(_, f)| f));
            list = list.child(
                row()
                    .center_y()
                    .gap(8.)
                    .w_full()
                    .child(field_box(k, w - 278., file).grow(1.))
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
                        s.run(
                            move || line::file_command(&["uploader", "test", &id, "--file", &path]),
                            |s, _| {
                                s.uploaders();
                                s.notice = "Test uploaded".into()
                            },
                        )
                    })),
            )
        }
    }
    if u.profiles.is_empty() {
        list = list.child(k.label("No uploaders", k.soft, 14., 400.).mt(16.))
    }
    if !u.active.is_empty()
        && let Some(entry) = &s.library.selected
    {
        let title = format!("{} → {}", field(entry, "name"), u.active);
        let actions = if u.confirm {
            row().gap(8.).child(button(k, "cancel-share", "Cancel", false, |s, _| s.uploaders.confirm = false)).child(button(
                k,
                "send-share",
                "Upload",
                true,
                |s, _| s.share_picture(),
            ))
        } else {
            button(k, "share", "Share…", false, |s, _| s.uploaders.confirm = true)
        };
        list = list.child(
            row().mt(12.).gap(12.).w_full().center_y().justify_between().child(k.label(&title, k.ink, 14., 400.).min_w(0.).truncate()).child(actions),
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
                    .child(k.label(&entry.title, k.ink, 13., 500.).truncate().min_w(0.))
                    .child(k.label(&entry.host, k.soft, 12., 400.).truncate().min_w(0.)),
            );
            if item["deleted"] == true {
                record = record.child(k.label("Deleted", k.soft, 13., 400.))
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
                    let copy = url.to_string();
                    record = record.child(glyph(k, &format!("copy-{id}"), "Copy link", &icons::COPY, move |_, tx| tx.copy(copy.clone())))
                }
                if !field(item, "storage").is_empty() || !field(item, "deletion").is_empty() {
                    record = record.child(glyph(k, &format!("delete-{id}"), "Delete from host", &icons::TRASH2, move |s, _| {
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
    page(width, k, "Uploaders", rune::el(), list)
}

struct Profile {
    kind: &'static str,
    title: &'static str,
    fields: Vec<(&'static str, &'static str, TextEdit)>,
    secrets: Vec<(&'static str, &'static str, SecretInput)>,
}
impl Profile {
    fn new(kind: &'static str, title: &'static str) -> Self {
        let mut keys = vec![("name", "Name")];
        let mut hidden = vec![];
        if kind == "sftp" {
            keys.extend([("Host", "Host"), ("Port", "Port")])
        }
        keys.push((
            "Endpoint",
            match kind {
                "folder" => "Folder",
                "sftp" => "Remote folder",
                _ => "HTTPS endpoint",
            },
        ));
        if kind == "s3" {
            keys.extend([("Region", "Region"), ("Expires", "Link lifetime (s)")]);
            hidden.extend([("AccessKey", "Access key"), ("SecretKey", "Secret key")])
        }
        if kind == "webdav" {
            hidden.push(("Authorization", "Authorization"))
        }
        keys.extend([("Folder", "Subfolder"), ("Link", "Public link pattern")]);
        Self {
            kind,
            title,
            fields: keys.into_iter().map(|(key, label)| (key, label, TextEdit::new(""))).collect(),
            secrets: hidden.into_iter().map(|(key, label)| (key, label, SecretInput::empty().single_line())).collect(),
        }
    }
    fn request(&self) -> Reply<Value> {
        let mut doc = json!({"Storage":self.kind});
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
    let label = |title| k.label(title, k.ink, 14., 400.).w(160. * k.scale.min(1.5)).wrap().shrink_by(0.);
    let field = |input| field_box(k, 0., input).min_w(0.).grow(1.);
    for (i, (key, title, edit)) in p.fields.iter().enumerate() {
        let input = k
            .input(edit, 13.)
            .spellcheck(false)
            .w_full()
            .key(format!("storage-{key}"))
            .label(*title)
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
    let actions = row().gap(8.).child(button(k, "cancel-storage", "Cancel", false, |s, _| s.uploaders.profile = None)).child(button(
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
                |s, _| {
                    s.uploaders.profile = None;
                    s.uploaders()
                },
            )
        },
    ));
    page(width, k, p.title, actions, form)
}
