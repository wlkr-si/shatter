use super::*;
use line::{ask, field, rows};
use rune::{TextStyle, text_input};
use settings::{field_box, page};
use ui::glyph;

pub struct Uploaders {
    path: TextEdit,
    profiles: Vec<String>,
    active: String,
    recent: Vec<Value>,
    confirm: bool,
}

impl Uploaders {
    pub fn new() -> Self {
        Self { path: TextEdit::new(""), profiles: Vec::new(), active: String::new(), recent: Vec::new(), confirm: false }
    }
}

impl Window {
    pub fn uploaders(&mut self) {
        self.uploaders.confirm = false;
        self.run(
            || {
                let profiles = ask(json!({"ask":"uploader.list"}))?;
                let recent = ask(json!({"ask":"share.history","limit":20}))?;
                Ok((profiles, recent))
            },
            |s, (profiles, recent)| {
                s.uploaders.profiles = rows(&profiles, "items").into_iter().filter_map(|p| p.as_str().map(str::to_owned)).collect();
                s.uploaders.active = field(&profiles, "active").into();
                s.uploaders.recent = rows(&recent, "items");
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
    let input = text_input(&u.path, TextStyle::new(13., 400.))
        .key("uploader-path")
        .label("Uploader path")
        .color(k.ink)
        .w_full()
        .single_line()
        .spellcheck(false)
        .placeholder("Uploader file (.sxcu)", k.soft)
        .on_edit(|s: &mut Window| &mut s.uploaders.path)
        .on_submit(|s: &mut Window, tx| s.import_profile(tx));
    let import = row()
        .w_full()
        .gap(12.)
        .center_y()
        .child(field_box(k, (width - 72.).min(740.) - 98., input).grow(1.).on_drop_files(|s: &mut Window, paths, tx| {
            if let Some(file) = paths.first() {
                s.uploaders.path = TextEdit::new(file.display().to_string());
                tx.focus("uploader-path", false);
            }
        }))
        .child(button(k, "import-uploader", "Import", true, |s, tx| s.import_profile(tx)));
    let mut list = col().w_full().gap(10.).child(import);
    for id in &u.profiles {
        let name = id.clone();
        let active = u.active == *id;
        let action = if active {
            label("Default", k.focus, 13., 500.).mr(12.).key(format!("active-{id}")).role("status")
        } else {
            button(k, &format!("use-{id}"), "Set as default", false, move |s, _| s.use_profile(name.clone()))
        };
        list = list.child(row().h(42.).w_full().center_y().justify_between().child(label(id, k.ink, 14., 500.).min_w(0.).truncate()).child(action));
    }
    if u.profiles.is_empty() {
        list = list.child(label("No uploaders", k.soft, 14., 400.).mt(16.))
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
            row().mt(12.).gap(12.).w_full().center_y().justify_between().child(label(&title, k.ink, 14., 400.).min_w(0.).truncate()).child(actions),
        );
    }
    if !u.recent.is_empty() {
        list = list.child(label("Recent uploads", k.ink, 16., 600.).mt(20.).role("heading"));
        for item in &u.recent {
            let url = field(item, "url").to_owned();
            let copy = url.clone();
            list = list.child(
                row()
                    .w_full()
                    .gap(10.)
                    .center_y()
                    .child(label(field(item, "uploader"), k.ink, 13., 500.).w(146.).truncate())
                    .child(label(&url, k.soft, 13., 400.).min_w(0.).grow(1.).truncate())
                    .child(glyph(k, &format!("copy-{}", field(item, "id")), "Copy link", &icons::COPY, move |_, tx| tx.copy(copy.clone()))),
            );
        }
    }
    page(width, k, "Uploaders", glyph(k, "refresh", "Refresh", &icons::ROTATECW, |s, _| s.uploaders()), list)
}
