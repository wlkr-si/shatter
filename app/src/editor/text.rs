use super::*;

#[derive(Default)]
pub(super) struct Preview {
    text: String,
    due: Option<Instant>,
    picture: Option<Picture>,
    request: Option<Arc<()>>,
}

pub(super) struct Submission {
    input: Field,
    selected: String,
    tool: &'static str,
}

impl Submission {
    pub(super) fn restore(self, editor: &mut Editor) {
        editor.select(&self.selected);
        editor.tool = self.tool;
        editor.input = Some(self.input);
        editor.palette.hidden = false;
    }
}

impl Editor {
    pub(super) fn writing(&self) -> bool {
        self.input.as_ref().is_some_and(|input| input.key == "text")
    }

    pub(super) fn text_save(&self) -> Option<Arc<OnceLock<SavedEdit>>> {
        if self.edits.iter().any(|edit| edit.writing) { self.edits.back().map(|edit| edit.saved.clone()) } else { None }
    }

    pub(super) fn text_picture(&self) -> Option<&Picture> {
        let input = self.input.as_ref()?;
        if input.revision != self.revision || input.directory != self.directory {
            return None;
        }
        input.preview.picture.as_ref()
    }

    fn text_change(&self) -> Option<Value> {
        let input = self.input.as_ref()?;
        let value = input.edit.text.trim();
        if let Some(mut mark) = input.draft.clone() {
            mark["text"] = json!(value);
            Some(json!({"ask":"edit.add","mark":mark,"fit":true}))
        } else if self.current().is_some_and(|m| m["text"] == value) {
            None
        } else {
            Some(json!({"ask":"edit.set","mark_id":self.selected,"mark":{"text":value},"fit":true}))
        }
    }

    pub(super) fn label_text<'a>(&'a self, mark: &'a Value) -> Option<&'a str> {
        if let Some(input) = &self.input
            && input.key == "text"
            && input.draft.is_none()
            && mark["id"] == self.selected
            && !input.edit.text.trim().is_empty()
        {
            return Some(input.edit.text.trim());
        }
        mark["text"].as_str()
    }
}

impl Window {
    pub(super) fn poll_text(&mut self, tx: &mut Tx) -> bool {
        let e = &mut self.editor;
        if self.pending > 0 || !e.writing() {
            return false;
        }
        let Some(input) = &mut e.input else { return false };
        let preview = &mut input.preview;
        let value = input.edit.text.trim();
        if input.revision != e.revision || input.directory != e.directory || value.is_empty() {
            preview.text.clear();
            preview.due = None;
            return preview.picture.take().is_some();
        }
        if preview.text != value {
            preview.text = value.into();
            let pause = Duration::from_millis(120);
            preview.due = Some(Instant::now() + pause);
            tx.wake_after(pause);
            return false;
        }
        let Some(due) = preview.due else { return false };
        if let Some(delay) = due.checked_duration_since(Instant::now()) {
            tx.wake_after(delay);
            return false;
        }
        preview.due = None;
        let request = Arc::new(());
        preview.request = Some(request.clone());
        let Some(mut action) = e.text_change() else {
            return e.input.as_mut().and_then(|field| field.preview.picture.take()).is_some();
        };
        let editing = e.editing_marks();
        let id = e.id.clone();
        let size = e.size();
        let revision = e.revision;
        let directory = e.directory;
        self.dispatch(
            move || {
                if directory != capture_directory(&id) {
                    return None;
                }
                action["id"] = json!(id);
                action["if_revision"] = json!(revision);
                action["dry"] = json!(true);
                let mut doc = ask(action).ok()?["edit"].take();
                if editing {
                    doc = annotation_view(doc);
                }
                preview_picture(&id, revision, doc).ok().filter(|picture| picture.size == size)
            },
            move |s, result| {
                let Some(input) = &mut s.editor.input else { return };
                let preview = &mut input.preview;
                if preview.request.as_ref().is_some_and(|token| Arc::ptr_eq(token, &request)) && preview.text == input.edit.text.trim() {
                    preview.picture = result;
                }
            },
        );
        false
    }

    pub(super) fn finish_text(&mut self) -> bool {
        let e = &mut self.editor;
        if !e.writing() {
            return true;
        }
        let Some(input) = &e.input else { return true };
        let value = input.edit.text.trim();
        if value.is_empty() {
            if input.draft.is_some() {
                e.select("");
                return true;
            }
            self.fail("Enter text or choose Cancel.".into());
            return false;
        }
        if input.revision != e.revision || input.directory != e.directory || input.revision.is_none() || input.directory.is_none() {
            self.fail("This picture changed. Copy your text before reopening it.".into());
            return false;
        }
        let Some(action) = e.text_change() else {
            e.input = None;
            return true;
        };
        let Some(input) = e.input.take() else { return false };
        let text = Submission { input, selected: e.selected.clone(), tool: e.tool };
        e.tool = "select";
        self.save_edit(action, Some(text));
        true
    }

    pub(super) fn after_text(&mut self, save: Arc<OnceLock<SavedEdit>>, then: impl FnOnce(&mut Window) + Send + 'static) {
        let generation = self.editor_generation();
        self.dispatch(
            move || save.get().is_some(),
            move |s, saved| {
                if saved && s.editor_generation() == generation {
                    then(s);
                }
            },
        )
    }

    pub(crate) fn defer_text_navigation(&mut self, page: &'static str) -> bool {
        if self.page != "Editor" {
            return false;
        }
        if !self.finish_text() {
            return true;
        }
        let Some(save) = self.editor.text_save() else { return false };
        self.after_text(save, move |s| s.go(page));
        true
    }
}
