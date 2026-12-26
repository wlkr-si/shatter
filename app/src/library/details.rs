use super::*;

pub(super) struct Draft {
    id: String,
    fields: [TextEdit; 4],
}

impl Draft {
    fn new(v: &Value) -> Self {
        let saved = Path::new(field(v, "saved")).file_name().and_then(|name| name.to_str()).unwrap_or_default();
        Self { id: field(v, "id").to_owned(), fields: [field(v, "title"), field(v, "source"), field(v, "notes"), saved].map(TextEdit::new) }
    }
    pub(super) fn matches(&self, v: &Value) -> bool {
        self.id == field(v, "id")
    }
}

fn save(s: &mut Window, rename: bool, tx: &mut Tx) {
    let Some(draft) = &s.library.draft else { return };
    let id = draft.id.clone();
    let [title, source, notes, name] = &draft.fields;
    let mut request = if rename {
        json!({"ask":"history.rename","id":id,"name":name.text})
    } else {
        json!({"ask":"history.edit","id":id,"source":source.text,"notes":notes.text})
    };
    if !rename && s.library.selected.as_ref().is_some_and(|v| v["edited"] != true) {
        request["title"] = json!(title.text);
    }
    tx.blur();
    s.run(
        move || ask(request),
        move |s, _| {
            if s.library.draft.as_ref().is_some_and(|d| d.id == id) {
                s.library.draft = None;
            }
            s.search();
        },
    )
}

pub(super) fn edit_button(k: Look) -> El {
    button(k, "edit-details", "Edit details", false, |s, tx| {
        s.library.draft = s.library.selected.as_ref().map(Draft::new);
        tx.focus_when_shown(
            if s.library.selected.as_ref().is_some_and(|v| v["edited"] == true) { "detail-source" } else { "detail-title" },
            true,
        );
    })
}

pub(super) fn form(d: &Draft, v: &Value, k: Look, mut pane: El) -> El {
    let can_rename = v["can_rename_saved"] == true || (!field(v, "saved").is_empty() && v["saved_file"]["stamp"].is_object());
    for (i, (key, title)) in [("title", "Title"), ("source", "Source"), ("notes", "Notes"), ("saved", "Saved copy")].into_iter().enumerate() {
        if i == 0 && v["edited"] == true {
            continue;
        }
        if i == 3 {
            pane = pane.child(row().gap(6.).child(button(k, "apply-details", "Apply", true, |s, tx| save(s, false, tx))).child(button(
                k,
                "cancel-details",
                "Cancel",
                false,
                |s, tx| {
                    tx.blur();
                    s.library.draft = None
                },
            )));
            if !can_rename {
                break;
            }
        }
        pane = pane.child(
            col().gap(4.).w_full().child(k.label(title, k.soft, 12., 500.)).child(
                k.input(&d.fields[i], 13.)
                    .key(format!("detail-{key}"))
                    .label(title)
                    .w_full()
                    .px(6.)
                    .h(k.field_height())
                    .fill(k.mat)
                    .on_edit_opt(move |s: &mut Window| s.library.draft.as_mut().map(|d| &mut d.fields[i]))
                    .on_submit(move |s, tx| save(s, i == 3, tx)),
            ),
        );
    }
    if can_rename {
        pane = pane.child(button(k, "rename-saved", "Rename copy", false, |s, tx| save(s, true, tx)));
    }
    pane
}
