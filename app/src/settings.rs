use super::*;
use line::{ask, field, rows};
use rune::{TextStyle, el, text_input};
use ui::{control, glyph, scroll};

#[derive(Default)]
pub struct Settings {
    fields: Vec<Setting>,
}
struct Setting {
    key: String,
    kind: String,
    title: String,
    meaning: String,
    value: Value,
    edit: TextEdit,
}

pub fn display(value: &Value) -> String {
    value.as_str().map(str::to_owned).unwrap_or_else(|| value.to_string())
}

fn title(key: &str) -> String {
    match key {
        "hotkey_region" => return "Region shortcut".into(),
        "hotkey_screen" => return "Full screen shortcut".into(),
        "hotkey_last" => return "Last region shortcut".into(),
        "hotkey_record" => return "Recording shortcut".into(),
        "hotkey_text" => return "Read text shortcut".into(),
        "toast" => return "Preview after capture".into(),
        "sound" => return "Shutter sound".into(),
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
            || ask(json!({"ask":"settings.list"})),
            |s, v| {
                s.settings.fields = rows(&v, "settings")
                    .into_iter()
                    .map(|item| {
                        let key = field(&item, "key").to_owned();
                        let value = item["value"].clone();
                        Setting {
                            title: title(&key),
                            key,
                            meaning: field(&item, "meaning").to_owned(),
                            kind: field(&item, "kind").to_owned(),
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
                    self.fail(format!("Invalid {} for {}.", item.kind, item.title));
                    return;
                }
            },
        };
        tx.blur();
        let requested = key.clone();
        self.run(
            move || {
                ask(json!({"ask":"settings.set","key":key,"value":value}))?;
                ask(json!({"ask":"settings.get","key":key}))
            },
            move |s, reply| {
                if let Some(item) = s.settings.fields.get_mut(index)
                    && item.key == requested
                {
                    item.value = reply["value"].clone();
                    item.edit = TextEdit::new(display(&item.value));
                }
            },
        )
    }
}

pub fn page(width: f32, k: Look, title: &str, extra: El, body: El) -> El {
    let w = (width - 72.).min(740.);
    let header = row().w_full().h(56.).center_y().justify_between().child(label(title, k.ink, 22., 600.).role("heading")).child(extra);
    scroll(&format!("scroll-{}", title.to_lowercase())).w_full().items_center().pb(32.).child(col().w(w).gap(12.).child(header).child(body))
}
pub fn field_box(k: Look, w: f32, field: El) -> El {
    row().w(w).h(32.).px(10.).center_y().radius(6.).fill(k.mat).border(1., k.line).child(field)
}

pub fn view(s: &Window, k: Look, width: f32, height: f32) -> El {
    let compact = s.settings.fields.len() as f32 * 40. > height - 132. && s.settings.fields.iter().any(|item| item.key.starts_with("hotkey_"));
    let column = ((width - 72.).min(740.) - 36.) / 2.;
    let mut list = if compact { col().w(column).gap(6.) } else { col().w_full().gap(4.) };
    let mut shortcuts = col().w(column).gap(14.);
    let row_height = ((height - 142.) / s.settings.fields.len().max(1) as f32 - 4.).clamp(36., 46.);
    let input_width = (width * 0.34).min(308.);
    for (i, item) in s.settings.fields.iter().enumerate() {
        let key = format!("setting-{}", item.key);
        let mut tail = row().gap(6.).center_y();
        if item.kind == "boolean" {
            let on = item.value == true;
            let toggle =
                control(k, &key, &item.title, move |s, tx| s.save_setting(i, tx)).role("switch").checked(on).help(item.meaning.clone()).w(38.).child(
                    row()
                        .size(34., 20.)
                        .radius(10.)
                        .center_y()
                        .pl(if on { 16. } else { 2. })
                        .fill(if on { k.focus } else { k.soft.alpha(0.5) })
                        .child(el().size(16., 16.).radius(8.).fill(if on { k.page } else { rune::Color::WHITE })),
                );
            tail = tail.child(toggle)
        } else {
            let dirty = item.edit.text != display(&item.value);
            if dirty {
                tail = tail.child(glyph(k, &format!("save-{}", item.key), "Save", &icons::CHECK, move |s, tx| s.save_setting(i, tx)))
            }
            let field = text_input(&item.edit, TextStyle::new(13., 400.))
                .key(key)
                .label(item.title.clone())
                .help(item.meaning.clone())
                .single_line()
                .w_full()
                .spellcheck(false)
                .color(k.ink)
                .on_edit_opt(move |s: &mut Window| s.settings.fields.get_mut(i).map(|f| &mut f.edit))
                .on_submit(move |s: &mut Window, tx| s.save_setting(i, tx));
            let size = if compact { column - if dirty { 36. } else { 0. } } else { input_width };
            tail = tail.child(field_box(k, size, field));
        }
        let title = label(&item.title, k.ink, if compact { 13. } else { 14. }, 400.).min_w(0.).truncate().help(item.meaning.clone());
        let field = if compact && item.kind != "boolean" {
            col().w_full().gap(4.).child(title).child(tail)
        } else {
            row().w_full().h(row_height).center_y().justify_between().child(title).child(tail)
        };
        if compact && item.key.starts_with("hotkey_") { shortcuts = shortcuts.child(field) } else { list = list.child(field) }
    }
    if compact {
        list = row().w_full().gap(36.).child(list).child(shortcuts)
    }
    page(width, k, "Settings", glyph(k, "refresh", "Refresh", &icons::ROTATECW, |s, _| s.settings()), list)
}
