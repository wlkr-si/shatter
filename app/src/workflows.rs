use super::*;
use line::{ask, field, rows};
use rune::{TextStyle, text_input};
use settings::{field_box, page};
use ui::glyph;

#[derive(Default)]
pub struct Workflows {
    list: Vec<Value>,
    draft: Option<Draft>,
    confirm: Option<String>,
}

struct Draft {
    name: TextEdit,
    shortcut: TextEdit,
    settings: Value,
    steps: Vec<Step>,
}

struct Step {
    spec: Value,
    pattern: TextEdit,
}

const CHOICES: [(&str, &str); 5] =
    [("save", "Save file"), ("copy.path", "Copy path"), ("text.read", "Read text"), ("redact", "Redact email"), ("pin.open", "Pin")];

impl Step {
    fn from(spec: Value) -> Self {
        let pattern = TextEdit::new(field(&spec, "pattern"));
        Self { spec, pattern }
    }
    fn encode(&self) -> Value {
        let mut step = self.spec.clone();
        if step["ask"] == "save" {
            if self.pattern.text.is_empty() {
                if let Some(fields) = step.as_object_mut() {
                    fields.remove("pattern");
                }
            } else {
                step["pattern"] = json!(self.pattern.text);
            }
        }
        step
    }
    fn title(&self) -> &str {
        if self.spec["ask"] == "edit.add" && self.spec["mark"]["on"]["pattern"] == "email" {
            return "Redact email";
        }
        let name = field(&self.spec, "ask");
        CHOICES.iter().find(|(id, _)| *id == name).map_or(name, |(_, title)| *title)
    }
}

impl Draft {
    fn from(reply: Value) -> Self {
        let settings = reply["workflow"].clone();
        Self {
            name: TextEdit::new(field(&reply, "name")),
            shortcut: TextEdit::new(field(&settings, "hotkey")),
            steps: rows(&settings, "steps").into_iter().map(Step::from).collect(),
            settings,
        }
    }
    fn encode(&self) -> Value {
        let mut doc = self.settings.clone();
        doc["steps"] = json!(self.steps.iter().map(Step::encode).collect::<Vec<_>>());
        if self.shortcut.text.is_empty() {
            if let Some(fields) = doc.as_object_mut() {
                fields.remove("hotkey");
            }
        } else {
            doc["hotkey"] = json!(self.shortcut.text.trim())
        }
        doc
    }
}

impl Window {
    pub fn workflows(&mut self) {
        self.workflows.confirm = None;
        self.run(|| ask(json!({"ask":"workflow.list"})), |s, v| s.workflows.list = rows(&v, "items"));
    }
    fn load_workflow(&mut self, name: String) {
        self.run(move || ask(json!({"ask":"workflow.show","name":name})), |s, v| s.workflows.draft = Some(Draft::from(v)))
    }
    fn save_workflow(&mut self, tx: &mut Tx, check: bool) {
        let Some(draft) = &self.workflows.draft else { return };
        let name = draft.name.text.trim().to_owned();
        if name.is_empty() {
            tx.focus("workflow-name", true);
            return;
        }
        tx.blur();
        let doc = draft.encode();
        let action = if check { "workflow.check" } else { "workflow.set" };
        self.run(
            move || ask(json!({"ask":action,"name":name,"workflow":doc})),
            move |s, _| {
                if check {
                    s.notice = "Valid workflow".into()
                } else {
                    s.workflows.draft = None;
                    s.workflows()
                }
            },
        )
    }
    fn run_workflow(&mut self, name: String) {
        self.workflows.confirm = None;
        let id = self.library.selected.as_ref().map_or("latest", |v| field(v, "id")).to_owned();
        self.run(
            move || ask(json!({"ask":"workflow.run","name":name,"id":id})),
            |s, v| {
                let saved = field(&v, "saved");
                s.notice = if saved.is_empty() { "Workflow complete".into() } else { format!("Saved {saved}") };
            },
        )
    }
    fn change_steps(&mut self, tx: &mut Tx, f: impl FnOnce(&mut Vec<Step>)) {
        tx.blur();
        if let Some(d) = self.workflows.draft.as_mut() {
            f(&mut d.steps)
        }
    }
}

fn input(edit: &TextEdit, k: Look, key: &str, title: &str) -> El {
    text_input(edit, TextStyle::new(13., 400.))
        .key(key.to_owned())
        .label(title.to_owned())
        .single_line()
        .w_full()
        .color(k.ink)
        .placeholder(title.to_owned(), k.soft)
        .spellcheck(false)
}

fn edit(d: &Draft, k: Look, width: f32) -> El {
    let w = (width - 72.).min(740.);
    let name = input(&d.name, k, "workflow-name", "Name").on_edit_opt(|s: &mut Window| s.workflows.draft.as_mut().map(|d| &mut d.name));
    let shortcut =
        input(&d.shortcut, k, "workflow-hotkey", "Shortcut").on_edit_opt(|s: &mut Window| s.workflows.draft.as_mut().map(|d| &mut d.shortcut));
    let mut body = col().w_full().gap(12.).child(row().gap(12.).child(field_box(k, w - 232., name)).child(field_box(k, 220., shortcut)));
    let mut choices = row().gap(8.).center_y();
    for (id, title) in CHOICES {
        choices = choices.child(button(k, &format!("add-{id}"), title, false, move |s, tx| {
            let spec = match id {
                "redact" => json!({"ask":"edit.add","mark":{"kind":"redact","on":{"pattern":"email"}}}),
                "save" => json!({"ask":"save","pattern":"Shatter-%id"}),
                _ => json!({"ask":id}),
            };
            s.change_steps(tx, |steps| steps.push(Step::from(spec)));
        }));
    }
    body = body.child(row().w_full().mt(12.).center_y().justify_between().child(label("Steps", k.ink, 16., 600.)).child(choices));
    for (i, step) in d.steps.iter().enumerate() {
        let mut actions = row().center_y().gap(4.);
        if i > 0 {
            actions = actions.child(glyph(k, &format!("up-{i}"), "Move up", &icons::CHEVRONUP, move |s, tx| s.change_steps(tx, |v| v.swap(i, i - 1))))
        }
        if i + 1 < d.steps.len() {
            actions =
                actions.child(glyph(k, &format!("down-{i}"), "Move down", &icons::CHEVRONDOWN, move |s, tx| s.change_steps(tx, |v| v.swap(i, i + 1))))
        }
        actions = actions.child(glyph(k, &format!("remove-{i}"), "Remove step", &icons::X, move |s, tx| {
            s.change_steps(tx, |v| {
                v.remove(i);
            })
        }));
        let mut item = row()
            .gap(10.)
            .center_y()
            .grow(1.)
            .min_w(0.)
            .child(label(&(i + 1).to_string(), k.soft, 13., 500.).w(20.))
            .child(label(step.title(), k.ink, 14., 500.).w(130.).truncate());
        if step.spec["ask"] == "save" {
            let edit = input(&step.pattern, k, &format!("pattern-{i}"), "Filename pattern")
                .on_edit_opt(move |s: &mut Window| s.workflows.draft.as_mut()?.steps.get_mut(i).map(|x| &mut x.pattern));
            item = item.child(field_box(k, w - 310., edit));
        }
        body = body.child(row().w_full().h(36.).center_y().child(item).child(actions));
    }
    let actions = row()
        .gap(8.)
        .child(button(k, "workflow-cancel", "Cancel", false, |s, tx| {
            tx.blur();
            s.workflows.draft = None;
            s.notice.clear()
        }))
        .child(button(k, "workflow-check", "Check", false, |s, tx| s.save_workflow(tx, true)))
        .child(button(k, "workflow-save", "Save", true, |s, tx| s.save_workflow(tx, false)));
    page(width, k, "Workflow", actions, body)
}

pub fn view(s: &Window, k: Look, width: f32) -> El {
    let w = &s.workflows;
    if let Some(d) = &w.draft {
        return edit(d, k, width);
    }
    let header = row().gap(8.).child(glyph(k, "refresh", "Refresh", &icons::ROTATECW, |s, _| s.workflows())).child(button(
        k,
        "new-workflow",
        "New workflow",
        true,
        |s, tx| {
            s.workflows.confirm = None;
            s.workflows.draft = Some(Draft::from(json!({"workflow":{"steps":[]}})));
            tx.focus("workflow-name", true)
        },
    ));
    let mut list = col().gap(8.).w_full();
    if w.list.is_empty() {
        list = list.child(label("No workflows", k.soft, 14., 400.))
    }
    for entry in &w.list {
        let name = field(entry, "name");
        let edit = name.to_owned();
        let run = name.to_owned();
        let count = entry["steps"].as_u64().unwrap_or(0);
        let detail = format!("{count} {}", if count == 1 { "step" } else { "steps" });
        let mut item = row()
            .w_full()
            .center_y()
            .h(44.)
            .gap(12.)
            .child(label(name, k.ink, 14., 500.).min_w(0.).grow(1.).truncate())
            .child(label(field(entry, "hotkey"), k.soft, 13., 400.))
            .child(label(&detail, k.soft, 13., 400.).w(66.));
        if w.confirm.as_deref() == Some(name) {
            let target = s.library.selected.as_ref().map_or("latest", |v| field(v, "name"));
            item = item.child(button(k, "cancel-run", "Cancel", false, |s, _| s.workflows.confirm = None)).child(
                button(k, "confirm-run", &format!("Run on {target}"), true, move |s, _| s.run_workflow(run.clone())).max_w(240.).clip_rounded(6.),
            );
        } else {
            item = item.child(button(k, &format!("edit-{name}"), "Edit", false, move |s, _| s.load_workflow(edit.clone()))).child(button(
                k,
                &format!("run-{name}"),
                "Run…",
                false,
                move |s, _| s.workflows.confirm = Some(run.clone()),
            ));
        }
        list = list.child(item);
    }
    page(width, k, "Workflows", header, list)
}
