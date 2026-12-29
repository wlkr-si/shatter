use super::*;
use line::{ask, field, rows};
use settings::{chord_text, display, symbols};
use std::collections::{BTreeMap, BTreeSet};
use ui::field_box;
use ui::{control, glyph};

#[derive(Default)]
pub struct Workflows {
    list: Vec<Value>,
    directory: Directory,
    failure: Option<(String, String)>,
    catalog: Vec<Action>,
    draft: Option<Draft>,
    confirm: Option<String>,
    allow: Option<Value>,
    runs: Vec<Value>,
    tracking: Option<String>,
    reading: Option<String>,
    refresh_at: f64,
    last_control: Option<(String, std::time::Instant)>,
    thumbnail: Option<(String, u64, rune::Image)>,
}

impl Workflows {
    fn matches(&self) -> Vec<usize> {
        self.directory.matches(self.list.iter().map(|v| field(v, "name")))
    }

    pub fn ready(&self) -> bool {
        self.thumbnail.as_ref().is_none_or(|(_, _, image)| image.is_ready() || image.error().is_some())
    }

    fn show_runs(&mut self, runs: Vec<Value>, cache: Option<&ImageCache>) {
        self.runs = runs;
        let preview = waiting(self).and_then(|run| Some((run["thumb"].as_str()?.to_owned(), run["inode"].as_u64()?)));
        if let Some(cache) = cache
            && self.thumbnail.as_ref().map(|(path, inode, _)| (path, inode)) != preview.as_ref().map(|(path, inode)| (path, inode))
        {
            if let Some((_, _, old)) = self.thumbnail.take() {
                cache.evict(old.id());
            }
            self.thumbnail = preview.map(|(path, inode)| {
                let image = cache.file_scaled(&path, 108., 2.);
                image.warm();
                (path, inode, image)
            });
        }
        if !self.runs.iter().any(|run| run["run"].as_str() == self.tracking.as_deref()) {
            self.tracking = waiting(self).map(|run| field(run, "run").to_owned());
        }
    }
}
struct Draft {
    trigger: String,
    name: TextEdit,
    shortcut: TextEdit,
    settings: Value,
    steps: Vec<Step>,
    removed: Option<(usize, Step)>,
    search: TextEdit,
    choosing: bool,
}
struct Step {
    spec: Value,
    fields: BTreeMap<String, TextEdit>,
    conditions: BTreeMap<String, TextEdit>,
    expanded: bool,
    conditional: bool,
}
struct Action {
    op: String,
    title: String,
    purpose: String,
    search: String,
    fields: Vec<String>,
}
fn name(ask: &str) -> String {
    match ask {
        "save" => "Save file".into(),
        "clipboard.write" => "Copy to clipboard".into(),
        "copy.path" => "Copy path".into(),
        "text.read" => "Read text".into(),
        "program" => "Run program".into(),
        "pin.open" => "Pin".into(),
        "history.tag" => "Tag".into(),
        "effect.add" => "Apply effects".into(),
        "edit.add" => "Add mark".into(),
        _ => {
            let mut label = ask.replace("toast.", "preview.").replace("tray.", "menu.").replace(['.', '-'], " ");
            if let Some(c) = label.get_mut(..1) {
                c.make_ascii_uppercase()
            }
            label
        }
    }
}
fn catalog() -> Reply<Vec<Action>> {
    let reply = ask(json!({"ask":"describe","topic":"workflow steps"}))?;
    let mut commands: Vec<_> = line::items(&reply, "commands")
        .iter()
        .map(|cmd| {
            let op = field(cmd, "ask").to_owned();
            let title = name(&op);
            let purpose = field(cmd, "purpose").to_owned();
            let search = format!("{title} {op} {purpose} {}", field(cmd, "command")).to_lowercase();
            let fields = line::strings(cmd, "fields").map(str::to_owned).collect();
            Action { op, title, purpose, search, fields }
        })
        .collect();
    commands.sort_by_key(|v| match v.op.as_str() {
        "save" => 0,
        "clipboard.write" => 1,
        "text.read" => 2,
        "effect.add" => 3,
        "share" => 4,
        "history.tag" => 5,
        "pin.open" => 6,
        "copy.path" => 7,
        "edit.add" => 8,
        _ => 9,
    });
    Ok(commands)
}
fn fields(spec: &Value, catalog: &[Action]) -> BTreeMap<String, TextEdit> {
    let op = field(spec, "ask");
    let mut keys: BTreeSet<String> = catalog.iter().find(|entry| entry.op == op).into_iter().flat_map(|entry| entry.fields.iter().cloned()).collect();
    if let Some(map) = spec.as_object() {
        keys.extend(map.keys().filter(|k| !matches!(k.as_str(), "ask" | "when")).cloned())
    }
    keys.into_iter()
        .map(|key| {
            let value = spec.get(&key).map(display).unwrap_or_default();
            (key, TextEdit::new(value))
        })
        .collect()
}
impl Step {
    fn new(spec: Value, catalog: &[Action], expanded: bool) -> Self {
        let conditions = ["app", "bundle", "kind", "source", "tag", "uploaded"]
            .into_iter()
            .map(|key| (key.to_owned(), TextEdit::new(spec["when"].get(key).map(display).unwrap_or_default())))
            .collect();
        let conditional = spec["when"].is_object();
        Self { fields: fields(&spec, catalog), spec, conditions, expanded, conditional }
    }
    fn encode(&self) -> Reply<Value> {
        let mut step = self.spec.clone();
        for (key, input) in &self.fields {
            let text = input.text.trim();
            if self.spec.get(key).is_some_and(|v| display(v) == input.text) {
                continue;
            }
            if text.is_empty() {
                step.as_object_mut().unwrap().remove(key);
                continue;
            }
            let array = matches!(key.as_str(), "args" | "effects" | "paths" | "files" | "sources" | "ids");
            let structured = array || matches!(key.as_str(), "mark" | "edit" | "crop" | "keys" | "values" | "value" | "rect" | "area" | "skip");
            let literal = matches!(
                key.as_str(),
                "text"
                    | "check"
                    | "algorithm"
                    | "job"
                    | "right"
                    | "link_pattern"
                    | "link_replacement"
                    | "pattern"
                    | "tag"
                    | "program"
                    | "output_extension"
                    | "name"
                    | "app"
                    | "title"
                    | "notes"
                    | "source"
                    | "side"
                    | "mark_id"
                    | "path"
                    | "out"
                    | "folder"
                    | "pasteboard"
                    | "preset"
                    | "uploader"
                    | "format"
                    | "kind"
                    | "id"
                    | "key"
                    | "query"
            );
            let plain_value = key == "value" && (self.spec["ask"] != "settings.set" || matches!(text, "%id" | "%saved" | "%path" | "%url"));
            step[key] = if literal || plain_value {
                json!(input.text)
            } else if structured {
                serde_json::from_str(text).map_err(|_| format!("Check the JSON in {}.", key.replace('_', " ")))?
            } else {
                serde_json::from_str(text).unwrap_or_else(|_| json!(input.text))
            };
        }
        let mut when = json!({});
        if self.conditional {
            for (key, val) in &self.conditions {
                let text = val.text.trim();
                if !text.is_empty() {
                    when[key] =
                        if key == "uploaded" { json!(text.parse::<bool>().map_err(|_| "Use true or false for uploaded.")?) } else { json!(text) }
                }
            }
        }
        if when == json!({}) {
            step.as_object_mut().unwrap().remove("when");
        } else {
            step["when"] = when
        }
        Ok(step)
    }
}
impl Draft {
    fn new(reply: Value, catalog: &[Action]) -> Self {
        let settings = reply["workflow"].clone();
        Self {
            trigger: reply["name"].as_str().map_or_else(|| "new-workflow".into(), |name| format!("edit-{name}")),
            name: TextEdit::new(field(&reply, "name")),
            shortcut: TextEdit::new(settings["hotkey"].as_str().filter(|v| !v.is_empty()).map(symbols).unwrap_or_default()),
            steps: rows(&settings, "steps").into_iter().map(|spec| Step::new(spec, catalog, false)).collect(),
            settings,
            search: TextEdit::new(""),
            choosing: false,
            removed: None,
        }
    }
    fn choices(&self, commands: &[Action]) -> Vec<usize> {
        let q = self.search.text.trim().to_lowercase();
        if q.is_empty() {
            return (0..commands.len()).collect();
        }
        let mut rows: Vec<_> = commands.iter().enumerate().filter_map(|(i, cmd)| cmd.search.contains(&q).then_some(i)).collect();
        if let Some(exact) = rows.iter().position(|&i| commands[i].op == q || commands[i].title.eq_ignore_ascii_case(&q)) {
            rows[..=exact].rotate_right(1);
        }
        rows
    }
    fn encode(&self) -> Reply<Value> {
        let mut doc = self.settings.clone();
        doc["steps"] = json!(self.steps.iter().map(Step::encode).collect::<Reply<Vec<_>>>()?);
        if self.shortcut.text.trim().is_empty() {
            doc.as_object_mut().unwrap().remove("hotkey");
        } else {
            doc["hotkey"] = json!(chord_text(&self.shortcut.text))
        }
        Ok(doc)
    }
}
impl Window {
    fn workflow_page(&mut self) {
        self.workflows.confirm = None;
        self.workflows.allow = None;
        let w = &self.workflows;
        let pending: Vec<_> = w
            .matches()
            .into_iter()
            .skip(w.directory.start)
            .take(PAGE_SIZE)
            .filter(|&i| w.list[i]["workflow"].is_null() && w.list[i]["failure"].is_null())
            .map(|i| (i, field(&w.list[i], "name").to_owned()))
            .collect();
        if pending.is_empty() {
            return;
        }
        self.run_quietly(
            move || {
                Ok(pending
                    .into_iter()
                    .map(|(i, name)| {
                        let doc = ask(json!({"ask":"workflow.show","name":name}));
                        (i, name, doc)
                    })
                    .collect::<Vec<_>>())
            },
            |s, docs| {
                for (i, name, doc) in docs {
                    if let Some(entry) = s.workflows.list.get_mut(i).filter(|entry| entry["name"] == name) {
                        match doc {
                            Ok(data) => *entry = data,
                            Err(error) => {
                                entry["valid"] = json!(false);
                                entry["failure"] = json!(error);
                            }
                        }
                    }
                }
            },
        );
    }

    pub fn workflows(&mut self) {
        self.workflows.confirm = None;
        self.workflows.allow = None;
        self.workflows.refresh_at = 0.;
        self.run(
            || {
                let list = rows(&ask(json!({"ask":"workflow.list"}))?, "items");
                Ok((list, catalog()?, recent()?))
            },
            |s, (list, commands, runs)| {
                s.workflows.list = list;
                s.workflows.catalog = commands;
                s.workflows.show_runs(runs, s.cache.as_ref());
                if s.workflows.directory.start >= s.workflows.matches().len() {
                    s.workflows.directory.start = 0;
                }
                s.workflow_page()
            },
        )
    }
    fn allow_workflow(&mut self, entry: Value) {
        let name = field(&entry, "name").to_owned();
        self.run(
            move || {
                let reviewed = entry["version"].as_str().ok_or("Refresh and review this workflow.")?;
                ask(json!({"ask":"workflow.allow","name":name,"yes":true,"reviewed":reviewed}))
            },
            |s, _| s.workflows(),
        )
    }
    fn save_workflow(&mut self, tx: &mut Tx, check: bool) {
        let Some(d) = self.workflows.draft.as_ref() else { return };
        let name = d.name.text.trim().to_owned();
        if name.is_empty() {
            tx.focus("workflow-name", true);
            return self.fail("Give the workflow a name.".into());
        }
        let doc = match d.encode() {
            Ok(v) => v,
            Err(why) => return self.fail(why),
        };
        if !check {
            tx.focus_when_shown(format!("edit-{name}"), true);
        }
        self.run(
            move || ask(json!({"ask":if check{"workflow.check"}else{"workflow.set"},"name":name,"workflow":doc})),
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
    fn workflow_failed(&mut self, name: String, reason: String) {
        self.failed_at("run-error");
        self.workflows.failure = Some((name, reason));
    }
    fn run_workflow(&mut self, name: String) {
        self.workflows.confirm = None;
        let id = self.library.selected.as_ref().map_or("latest", |v| field(v, "id")).to_owned();
        self.workflows.failure = None;
        let title = name.clone();
        self.request(json!({"ask":"workflow.run","name":name,"id":id}), move |s, result| {
            let v = match result {
                Ok(v) => v,
                Err(why) => {
                    s.workflow_failed(title, why);
                    return;
                }
            };
            if let Some(run) = v["run"].as_str() {
                s.workflows.tracking = Some(run.to_owned());
                s.refresh_workflow_runs();
                return;
            }
            let saved = field(&v, "saved");
            s.notice = if saved.is_empty() { "Workflow complete".into() } else { format!("Saved {saved}") };
        })
    }
    fn refresh_workflow_runs(&mut self) {
        let tracked = self.workflows.tracking.clone();
        self.run_quietly(
            move || {
                let runs = recent()?;
                let detail = match tracked.as_deref() {
                    Some(id) if runs.iter().any(|r| r["run"] == id && !active(r)) => {
                        let run = ask(json!({"ask":"workflow.runs","run":id}))?;
                        let result = &run["result"];
                        if result["goal"] == "markup" && run["state"] == "finished" {
                            let capture = ask(json!({"ask":"history.show","id":result["id"]}))?;
                            Some((run, Some(capture)))
                        } else {
                            Some((run, None))
                        }
                    }
                    _ => None,
                };
                Ok((runs, detail, tracked))
            },
            |s, (runs, detail, tracked)| {
                if let Some(id) = tracked.as_deref()
                    && s.workflows.tracking.as_deref() == Some(id)
                    && !runs.iter().any(|run| run["run"] == id)
                {
                    s.workflows.tracking = None;
                    if s.page == "Workflows" {
                        s.fail("This workflow run is no longer available.".into());
                    }
                }
                s.workflows.show_runs(runs, s.cache.as_ref());
                let Some((run, capture)) = detail else { return };
                if s.workflows.tracking.as_deref() != run["run"].as_str() {
                    return;
                }
                s.workflows.tracking = None;
                if s.page != "Workflows" {
                    return;
                }
                if let Some(capture) = capture {
                    s.library.selected = Some(capture);
                    s.go("Editor");
                    return;
                }
                let result = &run["result"];
                match field(&run, "state") {
                    "stopped" => s.notice = "Workflow stopped".into(),
                    "finished" if result["goal"] == "send" && matches!(field(&result["after"], "action"), "ask" | "qr") => {
                        s.go("Uploaders");
                        s.show_share_result(result);
                    }
                    "finished" if result["goal"] == "read" => {
                        let text = field(result, "text");
                        s.workflows.reading = Some(if text.is_empty() { "No text found".into() } else { text.to_owned() });
                    }
                    "finished" => {
                        let saved = field(result, if result["goal"] == "keep" { "path" } else { "saved" });
                        s.notice = if saved.is_empty() { "Workflow complete".into() } else { format!("Saved {saved}") };
                    }
                    _ => {
                        let message = field(result, "error");
                        let name = field(&run, "name");
                        if name.is_empty() { s.fail(message.into()) } else { s.workflow_failed(name.to_owned(), message.to_owned()) }
                    }
                }
            },
        )
    }

    fn control_workflow(&mut self, request: Value) {
        let verb = field(&request, "ask");
        if self.workflows.last_control.as_ref().is_some_and(|(last, time)| last == verb && time.elapsed().as_millis() < 500) {
            return;
        }
        self.workflows.last_control = Some((verb.to_owned(), std::time::Instant::now()));
        let id = field(&request, "run").to_owned();
        self.run(
            move || ask(request),
            move |s, _| {
                s.workflows.tracking = Some(id);
                s.refresh_workflow_runs();
            },
        )
    }
}
fn recent() -> Reply<Vec<Value>> {
    use std::os::unix::fs::MetadataExt;
    let mut runs = rows(&ask(json!({"ask":"workflow.runs"}))?, "items");
    if let Some(run) = runs.iter_mut().find(|run| run["state"] == "waiting")
        && run["goals"].is_array()
        && let Ok(meta) = ask(json!({"ask":"history.show","id":run["capture"]}))
    {
        run["title"] = json!(library_text(library::name(&meta)));
        let path = field(&meta, "thumb");
        if meta["edited"] == true && !std::path::Path::new(path).is_file() {
            let _ = ask(json!({"ask":"render","id":run["capture"]}));
        }
        if let Ok(file) = std::fs::symlink_metadata(path)
            && file.is_file()
        {
            run["thumb"] = json!(path);
            run["inode"] = json!(file.ino());
        }
    }
    Ok(runs)
}

fn active(run: &Value) -> bool {
    matches!(field(run, "state"), "queued" | "running" | "waiting" | "stopping")
}

fn waiting(w: &Workflows) -> Option<&Value> {
    w.runs.iter().find(|run| run["state"] == "waiting" && run["remaining"].as_u64().unwrap_or_default() > 0)
}

fn step_action(run: &Value, verb: &str) -> Value {
    json!({"ask":format!("workflow.{verb}"),"run":run["run"],"step":run["step"],"state":run["state"]})
}

pub(super) fn poll(s: &mut Window, now: f64, tx: &mut Tx) -> bool {
    if s.page == "Workflows" && (s.workflows.tracking.is_some() || s.workflows.runs.iter().any(active)) {
        if now >= s.workflows.refresh_at && s.pending == 0 {
            s.workflows.refresh_at = now + 0.4;
            s.refresh_workflow_runs();
        }
        tx.wake_after(std::time::Duration::from_millis(400));
    }
    false
}

pub(super) fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if s.page != "Workflows" {
        return false;
    }
    if s.capture_menu {
        return false;
    }
    if picker_key(&mut s.workflows, e, tx) {
        return true;
    }
    if e.key == Key::Escape {
        let w = &mut s.workflows;
        if let Some(name) = w.confirm.take() {
            tx.focus_when_shown(format!("run-{name}"), true);
            return true;
        }
        if let Some(entry) = w.allow.take() {
            tx.focus_when_shown(format!("allow-{}", field(&entry, "name")), true);
            return true;
        }
        if waiting(w).is_none() {
            if let Some(d) = &mut w.draft {
                if !d.choosing {
                    return false;
                }
                d.choosing = false;
                tx.focus_when_shown("add-step", true);
            } else if w.reading.take().is_some() {
                tx.focus_when_shown("new-workflow", true);
            } else {
                return false;
            }
            return true;
        }
    }
    let Some(run) = waiting(&s.workflows) else { return false };
    let page_focus = matches!(tx.focused(), None | Some("tab-workflows"));
    if e.mods != Default::default() || !(page_focus || e.key == Key::Escape && tx.focus_within("workflow-prompt")) {
        return false;
    }
    let goal = run["goals"].is_array();
    let action = match &e.key {
        Key::Escape => "stop",
        Key::Enter if !goal => "next",
        Key::Text(text) if !goal && text == " " => "skip",
        _ => return false,
    };
    if !tx.key_repeat() {
        let request = step_action(run, action);
        s.control_workflow(request);
    }
    true
}

fn run_prompt(k: Look, run: &Value, thumbnail: Option<&rune::Image>) -> El {
    let cancel = step_action(run, "stop");
    let goal = run["goals"].is_array();
    let stop = button(k, "workflow-stop", if goal { "Cancel" } else { "Stop" }, false, move |s, _| s.control_workflow(cancel.clone()));
    let actions = row().w_full().center_y().gap(6.).flex_wrap();
    if goal {
        let mut choices = actions;
        for (goal, title) in [("send", "Send"), ("markup", "Mark up"), ("keep", "Keep"), ("read", "Read"), ("pin", "Pin")] {
            let mut request = json!({"ask":"workflow.choose","run":run["run"],"goal":goal,"step":run["step"],"state":run["state"]});
            if let Some(board) = tools::offscreen_board() {
                request["pasteboard"] = json!(board);
            }
            choices = choices.child(button(k, &format!("goal-{goal}"), title, false, move |s, _| s.control_workflow(request.clone())));
        }
        let panel = ui::choice_panel(k, "workflow-prompt", "What is this capture for?", choices, stop);
        let Some(image) = thumbnail else { return panel };
        let preview = rune::el()
            .key("workflow-thumbnail")
            .role("image")
            .label(format!("Capture preview, {}", field(run, "title")))
            .size(108., 76.)
            .min_w(108.)
            .clip_rounded(4.)
            .pixels_fit(image.pixels(), rune::SurfaceFit::Fit);
        return row().w_full().center_y().gap(12.).child(preview).child(col().grow(1.).min_w(0.).child(panel));
    }
    let next = step_action(run, "next");
    let skip = step_action(run, "skip");
    let secondary = skip.clone();
    let title = format!("Step {} · {}", run["step"], name(field(run, "action")));
    let actions = actions.child(button(k, "workflow-next", "Continue ↵", true, move |s, _| s.control_workflow(next.clone()))).child(button(
        k,
        "workflow-skip",
        "Skip ␣",
        false,
        move |s, _| s.control_workflow(skip.clone()),
    ));
    ui::choice_panel(k, "workflow-prompt", &title, actions, stop)
        .on_secondary_press(move |s: &mut Window, _, _| s.control_workflow(secondary.clone()))
}

fn input(edit: &TextEdit, k: Look, key: &str, title: &str) -> El {
    k.prompted(edit, key, title).spellcheck(false).on_input_change(|s: &mut Window, _| s.notice.clear())
}
fn add_step(s: &mut Window, tx: &mut Tx, op: &str) {
    s.notice.clear();
    let Some(d) = &mut s.workflows.draft else { return };
    let spec = match op {
        "save" => json!({"ask":op,"pattern":"Shatter-%id"}),
        "edit.add" => json!({"ask":op,"mark":{"kind":"redact","on":{"pattern":"email"}}}),
        "edit.insert" => json!({"ask":op,"side":"below"}),
        "text.view" | "text.copy" | "text.correct" => json!({"ask":op,"id":"%id"}),
        "program" => json!({"ask":op,"args":[]}),
        _ => json!({"ask":op}),
    };
    for step in &mut d.steps {
        step.expanded = false
    }
    d.steps.push(Step::new(spec, &s.workflows.catalog, true));
    d.choosing = false;
    d.search = TextEdit::new("");
    tx.focus_when_shown(format!("step-{}", d.steps.len() - 1), true)
}
const PICKER_ROWS: usize = 6;

fn picker_key(w: &mut Workflows, e: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(d) = w.draft.as_mut().filter(|d| d.choosing) else { return false };
    if e.key == Key::Command('f') {
        find_again(&mut d.search, "step-search", tx);
        return true;
    }
    let search = tx.focused() == Some("step-search");
    if e.mods != Default::default()
        || !matches!(e.key, Key::Up | Key::Down | Key::PageUp | Key::PageDown | Key::Home | Key::End)
        || (search && matches!(e.key, Key::Home | Key::End))
        || (!search && !tx.focus_within("step-options"))
    {
        return false;
    }
    let choices = d.choices(&w.catalog);
    let Some(last) = choices.len().checked_sub(1) else { return false };
    let focused = tx.focused().and_then(|key| key.strip_prefix("add-"));
    let at = choices.iter().position(|&i| Some(w.catalog[i].op.as_str()) == focused);
    let next = match e.key {
        Key::Up if at == Some(0) => {
            tx.focus("step-search", true);
            return true;
        }
        Key::Up => at.map_or(last, |i| i.saturating_sub(1)),
        Key::Down => at.map_or(0, |i| (i + 1).min(last)),
        Key::PageUp => at.unwrap_or(0).saturating_sub(PICKER_ROWS),
        Key::PageDown => at.map_or(PICKER_ROWS - 1, |i| i + PICKER_ROWS).min(last),
        Key::Home => 0,
        Key::End => last,
        _ => return false,
    };
    let op = &w.catalog[choices[next]].op;
    tx.focus_when_shown(format!("add-{op}"), true);
    tx.scroll_into_view(format!("step-rows/{op}"));
    true
}

fn choice(cmd: &Action, k: Look) -> El {
    let op = cmd.op.clone();
    control(k, &format!("add-{op}"), &cmd.title, move |s, tx| add_step(s, tx, &op))
        .focus_ring(2., -2., k.focus)
        .px(8.)
        .gap(12.)
        .w_full()
        .justify_start()
        .child(k.label(&cmd.title, k.ink, 13., 500.).w(175.).min_w(175.).truncate().help_when_truncated(cmd.title.clone()))
        .description(cmd.purpose.as_str())
        .child(k.label(&cmd.purpose, k.soft, 13., 400.).min_w(0.).truncate().help_when_truncated(cmd.purpose.clone()).a11y_hidden())
}

fn picker(d: &Draft, commands: &[Action], k: Look) -> El {
    let choices: Arc<[usize]> = d.choices(commands).into();
    let count = choices.len();
    let submit = choices.first().filter(|_| !d.search.text.trim().is_empty()).map(|&i| commands[i].op.clone());
    let search = k
        .prompted(&d.search, "step-search", "Search steps")
        .spellcheck(false)
        .on_edit_opt(|s: &mut Window| s.workflows.draft.as_mut().map(|d| &mut d.search))
        .on_input_change(|s: &mut Window, tx| {
            s.notice.clear();
            tx.scroll_to_instant("step-options", 0., 0.);
        })
        .on_submit(move |s, tx| {
            if let Some(op) = submit.as_deref() {
                add_step(s, tx, op)
            }
        });
    let mut header = row().w_full().center_y().gap(10.).child(field_box(k, 0., search).grow(1.));
    if count > PICKER_ROWS {
        header = header.child(k.label(&format!("{count} actions"), k.soft, 13., 400.));
    }
    let panel = col().w_full().gap(6.).child(header);
    if count == 0 {
        return panel.child(k.label("No matches", k.soft, 13., 400.));
    }
    let height = k.field_height();
    let keys = choices.clone();
    let rows = col()
        .w_full()
        .key("step-rows")
        .growth(rune::GrowthSpec::default())
        .virtual_rows(
            count,
            height,
            move |s: &Window, i| s.workflows.catalog[keys[i]].op.as_str().into(),
            move |s: &Window, i| col().w_full().h(height).child(choice(&s.workflows.catalog[choices[i]], k)),
        )
        .virtual_rows_version((&d.search.text, count, height.to_bits()))
        .virtual_overscan(0.25, 0.1);
    let visible = (count.min(PICKER_ROWS) as f32 * height).min(202.);
    panel.child(ui::scroll("step-options").grow(0.).w_full().h(visible).min_h(visible).child(rows))
}
fn step_form(step: &Step, k: Look, i: usize, w: f32) -> El {
    let mut body = col().gap(6.).w_full().pl(28.);
    for is_condition in [false, true] {
        if is_condition {
            body = body.child(button(
                k,
                &format!("when-{i}"),
                if step.conditional {
                    "Remove conditions"
                } else if step.conditions.values().any(|v| !v.text.is_empty()) {
                    "Restore conditions"
                } else {
                    "Add conditions"
                },
                false,
                move |s, _| {
                    s.notice.clear();
                    if let Some(item) = s.workflows.draft.as_mut().and_then(|d| d.steps.get_mut(i)) {
                        item.conditional = !item.conditional
                    }
                },
            ));
            if !step.conditional {
                continue;
            }
        }
        let edits = if is_condition { &step.conditions } else { &step.fields };
        for (key, value) in edits {
            let control_key = match (is_condition, key.as_str()) {
                (true, _) => format!("when-{key}-{i}"),
                (_, "remove") => format!("remove-tag-{i}"),
                (_, "step") => format!("step-value-{i}"),
                (_, "index") if step.spec["ask"] == "edit.order" && !edits.contains_key("order") => format!("order-{i}"),
                (_, "files") if step.spec["ask"] == "stitch" && !edits.contains_key("paths") => format!("paths-{i}"),
                (_, "folder") if matches!(step.spec["ask"].as_str(), Some("index" | "share.folder")) && !edits.contains_key("path") => {
                    format!("path-{i}")
                }
                _ => format!("{key}-{i}"),
            };
            let field = key.clone();
            let mut title = key.replace('_', " ");
            if let Some(first) = title.get_mut(0..1) {
                first.make_ascii_uppercase()
            }
            if matches!(
                key.as_str(),
                "uploaded"
                    | "remove"
                    | "restore"
                    | "favorite"
                    | "favorites"
                    | "hidden"
                    | "click_through"
                    | "front"
                    | "yes"
                    | "pointer"
                    | "shadow"
                    | "save"
                    | "copy"
                    | "clipboard"
                    | "no_pointer"
                    | "gif"
                    | "clicks"
                    | "all"
                    | "hover"
                    | "wait"
                    | "no_controls"
                    | "microphone"
                    | "system_audio"
            ) {
                let state = match value.text.as_str() {
                    "true" => "Yes",
                    "false" => "No",
                    _ => {
                        if is_condition {
                            "Any"
                        } else {
                            "Default"
                        }
                    }
                };
                body = body.child(row().w_full().gap(12.).center_y().child(k.label(&title, k.soft, 13., 400.).w(w - column(w) - 40.)).child(button(
                    k,
                    &control_key,
                    state,
                    false,
                    move |s, _| {
                        s.notice.clear();
                        let Some(item) = s.workflows.draft.as_mut().and_then(|d| d.steps.get_mut(i)) else { return };
                        let values = if is_condition { &mut item.conditions } else { &mut item.fields };
                        if let Some(edit) = values.get_mut(&field) {
                            *edit = TextEdit::new(match edit.text.as_str() {
                                "true" => "false",
                                "false" => "",
                                _ => "true",
                            })
                        }
                    },
                )));
                continue;
            }
            let hint = match key.as_str() {
                "uploaded" => "true or false",
                "args" | "effects" | "paths" | "files" | "sources" | "ids" => "JSON array",
                "side" => "below or right",
                "mark" | "crop" | "edit" | "values" => "JSON object",
                "pattern" => "Filename pattern",
                "output_extension" => "For example, png",
                _ => "",
            };
            let text = input(value, k, &control_key, hint).help(library_text(&value.text)).label(title.clone()).on_edit_opt(move |s: &mut Window| {
                let item = s.workflows.draft.as_mut()?.steps.get_mut(i)?;
                if is_condition { item.conditions.get_mut(&field) } else { item.fields.get_mut(&field) }
            });
            body =
                body.child(row().center_y().gap(12.).child(k.label(&title, k.soft, 13., 400.).w(w - column(w) - 40.).truncate()).child(field_box(
                    k,
                    column(w),
                    text,
                )));
        }
    }
    body
}
fn edit(d: &Draft, commands: &[Action], k: Look, width: f32) -> El {
    let w = width;
    let title = input(&d.name, k, "workflow-name", "Name").on_edit_opt(|s: &mut Window| s.workflows.draft.as_mut().map(|d| &mut d.name));
    let shortcut =
        input(&d.shortcut, k, "workflow-hotkey", "Shortcut").on_edit_opt(|s: &mut Window| s.workflows.draft.as_mut().map(|d| &mut d.shortcut));
    let mut body =
        col().w_full().gap(12.).child(row().gap(12.).child(field_box(k, w - column(w) - 12., title)).child(field_box(k, column(w), shortcut)));
    body = body.child(row().w_full().center_y().justify_between().child(k.label("Steps", k.ink, 16., 600.)).child(button(
        k,
        "add-step",
        if d.choosing { "Done" } else { "Add step" },
        false,
        |s, tx| {
            if let Some(d) = &mut s.workflows.draft {
                d.choosing = !d.choosing;
                if d.choosing {
                    find_again(&mut d.search, "step-search", tx)
                }
            }
        },
    )));
    if d.choosing {
        body = body.child(picker(d, commands, k).key("step-picker").panel(k, 1., 0.))
    }
    if d.removed.is_some() {
        body = body.child(ui::undo(k, "undo-remove-step", |s, tx| {
            s.notice.clear();
            if let Some(d) = &mut s.workflows.draft
                && let Some((i, step)) = d.removed.take()
            {
                d.steps.insert(i.min(d.steps.len()), step);
                tx.focus_when_shown(format!("step-{i}"), true)
            }
        }));
    }
    for (i, step) in d.steps.iter().enumerate() {
        let title = name(field(&step.spec, "ask"));
        let mut header = row().w_full().gap(4.).center_y().child(
            control(k, &format!("step-{i}"), &format!("{} {title}", i + 1), move |s, _| {
                if let Some(d) = &mut s.workflows.draft {
                    d.steps[i].expanded = !d.steps[i].expanded
                }
            })
            .expanded(step.expanded)
            .grow(1.)
            .min_w(0.)
            .gap(12.)
            .justify_start()
            .child(k.label(&(i + 1).to_string(), k.soft, 13., 500.))
            .child(k.label(&title, k.ink, 14., 500.))
            .child(rune::icon(if step.expanded { &icons::CHEVRONUP } else { &icons::CHEVRONDOWN }, 12.).color(k.soft)),
        );
        if step.conditional {
            header = header.child(k.label("Conditional", k.soft, 12., 500.))
        }
        for (key, label, art, target) in [
            ("up", "Move up", &icons::CHEVRONUP, i.checked_sub(1)),
            ("down", "Move down", &icons::CHEVRONDOWN, (i + 1 < d.steps.len()).then_some(i + 1)),
            ("remove", "Remove step", &icons::X, Some(i)),
        ] {
            if let Some(target) = target {
                header = header.child(
                    glyph(k, &format!("{key}-{i}"), label, art, move |s, tx| {
                        s.notice.clear();
                        if let Some(d) = &mut s.workflows.draft {
                            if target == i {
                                d.removed = Some((i, d.steps.remove(i)));
                                tx.focus_when_shown("undo-remove-step", true);
                            } else {
                                d.steps.swap(i, target);
                                tx.focus_when_shown(format!("step-{target}"), true)
                            }
                        }
                    })
                    .label(format!("{label}, {} {title}", i + 1)),
                )
            }
        }
        body = body.child(header);
        if step.expanded {
            body = body.child(step_form(step, k, i, w))
        }
    }
    let actions = row()
        .gap(8.)
        .child(button(k, "workflow-cancel", "Cancel", false, |s, tx| {
            if let Some(d) = s.workflows.draft.take() {
                tx.focus_when_shown(d.trigger, true);
            }
            s.notice.clear()
        }))
        .child(button(k, "workflow-check", "Check", false, |s, tx| s.save_workflow(tx, true)))
        .child(button(k, "workflow-save", "Save", true, |s, tx| s.save_workflow(tx, false)));
    page(k, "Workflow", actions, body)
}
pub fn view(s: &Window, k: Look, width: f32) -> El {
    let w = &s.workflows;
    if let Some(d) = &w.draft
        && waiting(w).is_none()
    {
        return edit(d, &w.catalog, k, width);
    }
    let header = button(k, "new-workflow", "New workflow", true, |s, tx| {
        s.workflows.confirm = None;
        s.workflows.allow = None;
        s.workflows.draft = Some(Draft::new(json!({"workflow":{"steps":[]}}), &s.workflows.catalog));
        tx.focus_when_shown("workflow-name", true)
    });
    let mut list = col().gap(10.).w_full();
    if let Some(prompt) = waiting(w) {
        list = list.child(run_prompt(k, prompt, w.thumbnail.as_ref().map(|(_, _, image)| image)).padding(12.).radius(6.).fill(k.mat));
    }
    if let Some(text) = &w.reading {
        let done = button(k, "workflow-read-done", "Done", false, |s, tx| {
            tx.focus_when_shown("new-workflow", true);
            s.workflows.reading = None;
        });
        let words = k.label(text, k.ink, 14., 400.).wrap_anywhere();
        list = list.child(ui::choice_panel(k, "workflow-read", "Text in capture", words, done));
    }
    for run in w.runs.iter().filter(|run| matches!(field(run, "state"), "running" | "queued")) {
        let stop = step_action(run, "stop");
        let title = field(run, "name");
        let label = if title.is_empty() { "Running choice".to_owned() } else { format!("Running {title}") };
        list = list.child(
            row()
                .w_full()
                .center_y()
                .justify_between()
                .child(k.label(&library_text(&label), k.ink, 14., 500.).min_w(0.).truncate_middle().help_when_truncated(library_text(&label)))
                .child(button(k, &format!("stop-{}", field(run, "run")), "Stop", false, move |s, _| s.control_workflow(stop.clone()))),
        );
    }
    let matches = w.matches();
    if w.list.is_empty() {
        list = list.child(k.status(if s.pending > 0 { "Loading workflows…" } else { "No workflows" }, 14.))
    }
    if w.list.len() > PAGE_SIZE || !w.directory.query.text.is_empty() {
        list = list.child(w.directory.toolbar(k, "workflows", matches.len(), |s| &mut s.workflows.directory, Window::workflow_page));
    }
    for index in matches.into_iter().skip(w.directory.start).take(PAGE_SIZE) {
        let entry = &w.list[index];
        let title = field(entry, "name");
        let run = title.to_owned();
        let doc = &entry["workflow"];
        let steps = doc["steps"].as_array().map(Vec::as_slice).unwrap_or_default();
        let summary = if entry["failure"].is_string() {
            library_text(field(entry, "failure"))
        } else if doc.is_object() {
            steps.iter().map(|v| name(field(v, "ask"))).collect::<Vec<_>>().join("  →  ")
        } else {
            "Loading steps…".to_owned()
        };
        let program = steps.iter().any(|v| v["ask"] == "program");
        let allowed = entry["allowed"] == true;
        let mut item = row().key(format!("workflow-row-{title}")).w_full().center_y().min_h(52.).gap(12.).child(
            col()
                .min_w(0.)
                .grow(1.)
                .gap(4.)
                .child(k.label(&library_text(title), k.ink, 14., 600.).truncate_middle().min_w(0.).help_when_truncated(library_text(title)))
                .child(k.label(&summary, k.soft, 13., 400.).truncate().min_w(0.).help(summary.clone())),
        );
        if !field(doc, "hotkey").is_empty() {
            item = item.child(k.label(&symbols(field(doc, "hotkey")), k.soft, 13., 500.))
        }
        if program && entry["valid"] != false {
            item = item.child(k.label(if allowed { "Program allowed" } else { "Needs your OK" }, k.soft, 12., 500.))
        }
        if !doc.is_object() {
            if entry["valid"] == false {
                item = item.child(k.label("Unreadable", k.danger, 13., 500.))
            }
        } else if w.confirm.as_deref() == Some(title) {
            let target = s.library.selected.as_ref().map_or("latest", library::name);
            item = item
                .child(button(k, "cancel-run", "Cancel", false, |s, tx| {
                    if let Some(name) = s.workflows.confirm.take() {
                        tx.focus_when_shown(format!("run-{name}"), true);
                    }
                }))
                .child(
                    control(k, "confirm-run", &format!("Run on {}, {title}", library_text(target)), move |s, tx| {
                        tx.focus_when_shown(format!("run-{run}"), true);
                        s.run_workflow(run.clone())
                    })
                    .max_w(200.)
                    .px(12.)
                    .fill(k.ink)
                    .child(
                        k.label(&format!("Run on {}", library_text(target)), k.page, 13., 500.)
                            .min_w(0.)
                            .truncate_middle()
                            .help_when_truncated(library_text(target)),
                    ),
                );
        } else {
            let edit = title.to_owned();
            item = item.child(
                button(k, &format!("edit-{title}"), "Edit", false, move |s, tx| {
                    if let Some(entry) = s.workflows.list.iter().find(|v| v["name"] == edit && v["workflow"].is_object()) {
                        s.workflows.draft = Some(Draft::new(entry.clone(), &s.workflows.catalog));
                        tx.focus_when_shown("workflow-name", true);
                    }
                })
                .label(format!("Edit {title}")),
            );
            if entry["valid"] == false {
                item = item.child(k.label("Needs changes", k.danger, 13., 500.))
            } else if allowed {
                item = item.child(
                    button(k, &format!("run-{title}"), "Run…", false, move |s, tx| {
                        s.workflows.confirm = Some(run.clone());
                        tx.focus_when_shown("cancel-run", true);
                    })
                    .label(format!("Run… {title}")),
                )
            } else {
                let grant = entry.clone();
                item = item.child(
                    button(k, &format!("allow-{title}"), "Allow…", false, move |s, tx| {
                        s.workflows.allow = Some(grant.clone());
                        tx.focus_when_shown("cancel-allow", true);
                    })
                    .label(format!("Allow… {title}")),
                )
            }
        }
        list = list.child(item);
        if let Some((_, error)) = w.failure.as_ref().filter(|(name, _)| name == title) {
            list = list.child(
                row().w_full().center_y().gap(8.).child(k.failure(&library_text(error)).key("run-error").grow(1.).min_w(0.).wrap_anywhere()).child(button(
                    k,
                    "dismiss-run-error",
                    "Dismiss",
                    false,
                    |s, _| s.workflows.failure = None,
                )),
            );
        } else if let Some(run) = w.runs.iter().rev().find(|r| r["name"] == title)
            && matches!(field(run, "state"), "failed" | "timeout")
        {
            let failure = if run["state"] == "timeout" { "timed out" } else { "failed" };
            list = list.child(k.failure(&format!("Last run {failure} at step {}", run["step"])));
        }
        if let Some(grant) = w.allow.as_ref().filter(|grant| grant["name"] == title) {
            let grant = grant.clone();
            let reviewed = grant["workflow"]["steps"].as_array().map(Vec::as_slice).unwrap_or_default();
            let mut review = col().w_full().gap(8.).padding(12.).fill(k.mat).radius(6.);
            if reviewed.iter().any(|step| step["ask"] == "program") {
                review = review.child(k.label("Programs can use Shatter’s screen recording permission.", k.danger, 13., 500.))
            }
            for step in reviewed {
                review = review.child(k.label(&step.to_string(), k.ink, 13., 400.).wrap_anywhere())
            }
            list = list.child(
                review.child(
                    row()
                        .gap(6.)
                        .child(button(k, "cancel-allow", "Cancel", false, |s, tx| {
                            if let Some(entry) = s.workflows.allow.take() {
                                tx.focus_when_shown(format!("allow-{}", field(&entry, "name")), true);
                            }
                        }))
                        .child(button(k, "confirm-allow", "Allow this version", true, move |s, _| s.allow_workflow(grant.clone()))),
                ),
            )
        }
    }
    page(k, "Workflows", header, list)
}
