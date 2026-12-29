use super::*;
use line::{ask, field};
use rune::{Align, Pixels, Shape, Side, SurfaceFit};
use std::path::Path;
use std::time::Duration;
use ui::{control, glyph, scroll};

const SECTIONS: [(&str, &str, &icons::Art); 5] = [
    ("network", "Network watch", &icons::NETWORK),
    ("clipboard", "Clipboard", &icons::CLIPBOARD),
    ("patterns", "Test patterns", &icons::PATTERNS),
    ("report", "Folder report", &icons::REPORT),
    ("metadata", "Metadata links", &icons::METADATA),
];

const PATTERNS: [(&str, &str); 7] = [
    ("bars", "Color bars"),
    ("grid", "Grid"),
    ("checker", "Checkerboard"),
    ("gradient", "Gradient"),
    ("gray", "Gray"),
    ("motion", "Motion"),
    ("black", "Black"),
];

struct Net {
    host: TextEdit,
    port: TextEdit,
    interval: TextEdit,
    seconds: TextEdit,
    router: bool,
    advanced: bool,
    range: u64,
    reply: Value,
}

impl Default for Net {
    fn default() -> Self {
        Self {
            host: TextEdit::new(""),
            port: TextEdit::new(""),
            interval: TextEdit::new("1 s"),
            seconds: TextEdit::new("1 min"),
            router: false,
            advanced: false,
            range: 300,
            reply: Value::Null,
        }
    }
}

struct Clipboard {
    board: String,
    reply: Value,
    format: Value,
    confirming: bool,
}

const SHOT_PASTEBOARD: &str = "--tool-pasteboard";

pub fn take_shot_args(args: &mut Vec<String>) {
    if let Some(i) = args.iter().position(|arg| arg == SHOT_PASTEBOARD) {
        args.drain(i..(i + 2).min(args.len()));
    }
}

pub(super) fn shot_board() -> Option<String> {
    let mut args = std::env::args().skip_while(|arg| arg != SHOT_PASTEBOARD);
    args.next();
    args.next().filter(|name| !name.is_empty() && !matches!(name.as_str(), "NSGeneralPboard" | "NSPasteboardNameGeneral"))
}

pub(super) fn offscreen_board() -> Option<String> {
    rune::is_headless().then(|| shot_board().unwrap_or_else(|| format!("si.wlkr.shatter.offscreen.{}", std::process::id())))
}

impl Default for Clipboard {
    fn default() -> Self {
        let board = offscreen_board().unwrap_or_default();
        Self { board, reply: Value::Null, format: Value::Null, confirming: false }
    }
}

struct Pattern {
    at: usize,
    speed: u64,
    controls: bool,
    pixels: Option<Pixels>,
}

impl Default for Pattern {
    fn default() -> Self {
        Self { at: 0, speed: 240, controls: true, pixels: None }
    }
}

#[derive(Default)]
pub struct Tools {
    pub(super) menu: bool,
    section: usize,
    revision: u64,
    failure: String,
    refresh_at: f64,
    network: Net,
    clipboard: Clipboard,
    pattern: Pattern,
    folder: TextEdit,
    css: TextEdit,
    report_out: TextEdit,
    report: Value,
    metadata_path: TextEdit,
    metadata: Value,
    address: String,
}

impl Window {
    pub fn open_tools(&mut self) {
        self.tools.menu = false;
        network_read(self);
    }

    fn tool_job<T: Send + 'static>(&mut self, work: impl FnOnce() -> Reply<T> + Send + 'static, receive: impl FnOnce(&mut Self, T) + Send + 'static) {
        self.tools.failure.clear();
        let page = self.editor_generation();
        let revision = self.tools.revision;
        self.dispatch(work, move |s, result| {
            if s.page != "Tools" || page != s.editor_generation() || revision != s.tools.revision {
                return;
            }
            match result {
                Ok(value) => receive(s, value),
                Err(error) => {
                    s.failed_at("tool-error");
                    s.tools.failure = error;
                }
            }
        });
    }
}

fn select(s: &mut Window, section: usize, tx: &mut Tx) {
    if section == s.tools.section {
        return;
    }
    tx.instant();
    s.tools.section = section;
    s.tools.failure.clear();
    s.tools.revision += 1;
    s.tools.refresh_at = 0.;
    s.tools.clipboard.reply = Value::Null;
    s.tools.clipboard.format = Value::Null;
    s.tools.clipboard.confirming = false;
    s.tools.address.clear();
    s.notice.clear();
    s.error = false;
    tx.scroll_to_instant("tool-content", 0., 0.);
    match section {
        0 => network_read(s),
        1 if clipboard_visible(s) => clipboard_read(s),
        2 if s.tools.pattern.pixels.is_none() => pattern_preview(s),
        _ => {}
    }
}

pub fn poll(s: &mut Window, now: f64, tx: &mut Tx) -> bool {
    if s.page != "Tools" {
        return false;
    }
    let network = s.tools.section == 0 && s.tools.network.reply["active"] == true && s.tools.failure.is_empty();
    let clipboard = clipboard_visible(s) && s.tools.failure.is_empty();
    if network || clipboard {
        if now >= s.tools.refresh_at && s.pending == 0 {
            s.tools.refresh_at = now + 0.75;
            if network {
                network_read(s);
            } else {
                clipboard_read(s);
            }
        }
        tx.wake_after(Duration::from_millis(750));
    }
    false
}

fn network_read(s: &mut Window) {
    let range = s.tools.network.range;
    s.tool_job(
        move || ask(json!({"ask":"network.status","range":range})),
        move |s, reply| {
            if s.tools.network.range == range {
                s.tools.network.reply = reply;
            }
        },
    );
}

fn duration_seconds(text: &str) -> Option<u64> {
    let text = text.trim();
    if let Some(minutes) = text.strip_suffix("min") {
        return minutes.trim().parse::<u64>().ok()?.checked_mul(60);
    }
    text.strip_suffix('s').unwrap_or(text).trim().parse().ok()
}

fn pace(interval_ms: u64) -> String {
    if interval_ms == 60_000 {
        "1 min".to_owned()
    } else if interval_ms.is_multiple_of(1000) {
        format!("{} s", interval_ms / 1000)
    } else {
        format!("{:.1} s", interval_ms as f64 / 1000.)
    }
}

fn network_change(s: &mut Window, start: bool) {
    let n = &s.tools.network;
    let mut req = if start {
        let interval = duration_seconds(&n.interval.text).and_then(|seconds| seconds.checked_mul(1000));
        let (Some(interval_ms), Some(seconds)) = (interval, duration_seconds(&n.seconds.text)) else {
            return s.fail("Enter a time such as 5 s or 1 min.".to_owned());
        };
        let host = n.host.text.trim();
        let mut req = json!({"ask":"network.watch","router":n.router,"interval_ms":interval_ms,"seconds":seconds});
        if !host.is_empty() {
            req["host"] = json!(host);
        }
        if !n.port.text.trim().is_empty() {
            let Ok(port) = n.port.text.trim().parse::<u64>() else { return s.fail("Enter a TCP port from 1 to 65535.".to_owned()) };
            req["port"] = json!(port);
        }
        req
    } else {
        json!({"ask":"network.stop","session":n.reply["session"]})
    };
    req["range"] = json!(n.range);
    s.notice.clear();
    s.tool_job(
        move || ask(req),
        |s, reply| {
            s.tools.network.reply = reply;
            s.tools.refresh_at = 0.;
        },
    );
}

fn clipboard_visible(s: &Window) -> bool {
    s.page == "Tools" && s.tools.section == 1 && (s.focused || rune::is_headless())
}

pub fn focus_changed(s: &mut Window) {
    if s.page == "Tools" && s.tools.section == 1 && !rune::is_headless() {
        s.tools.revision += 1;
        s.tools.clipboard = Clipboard::default();
        s.tools.refresh_at = 0.;
        if s.focused {
            clipboard_read(s);
        }
    }
}

fn clipboard_request(c: &Clipboard, verb: &str) -> Value {
    let mut req = json!({"ask":verb});
    if !c.board.is_empty() {
        req["pasteboard"] = json!(c.board);
    }
    if let Some(change) = c.reply["change"].as_u64() {
        req["change"] = json!(change);
    }
    req
}

fn clipboard_read(s: &mut Window) {
    if !clipboard_visible(s) {
        return;
    }
    let req = clipboard_request(&s.tools.clipboard, "clipboard.view");
    s.tool_job(
        move || Ok(ask(req)),
        |s, result| {
            let reply = match result {
                Ok(reply) => reply,
                Err(error) => {
                    s.tools.clipboard = Clipboard::default();
                    s.failed_at("tool-error");
                    s.tools.failure = error;
                    return;
                }
            };
            if reply["unchanged"] != true {
                if s.tools.clipboard.confirming {
                    s.fail("The clipboard changed. Review it before clearing.".to_owned());
                }
                let c = &mut s.tools.clipboard;
                let item = c.format["item"].as_u64().unwrap_or(0);
                let typ = c.format["type"].as_str().map(str::to_owned);
                c.reply = reply;
                c.format = Value::Null;
                c.confirming = false;
                if c.reply["automatic"] == true {
                    let formats = &c.reply["items"][item as usize]["types"];
                    if let Some(typ) = typ.filter(|t| formats.as_array().is_some_and(|a| a.iter().any(|v| v == t.as_str()))) {
                        clipboard_format(s, item, &typ);
                    } else if let Some(typ) = c.reply["items"][0]["types"][0].as_str().map(str::to_owned) {
                        clipboard_format(s, 0, &typ);
                    }
                }
            }
        },
    );
}

fn clipboard_format(s: &mut Window, item: u64, typ: &str) {
    if !clipboard_visible(s) {
        return;
    }
    let mut req = clipboard_request(&s.tools.clipboard, "clipboard.view");
    req["item"] = json!(item);
    req["type"] = json!(typ);
    s.tools.clipboard.format = Value::Null;
    s.tool_job(
        move || ask(req),
        |s, format| {
            if format["change"] == s.tools.clipboard.reply["change"] {
                s.tools.clipboard.format = format;
            }
        },
    );
}

fn clipboard_clear(s: &mut Window) {
    if !clipboard_visible(s) || !s.tools.clipboard.confirming {
        return;
    }
    if !rune::is_headless() && words::driven() {
        return s.fail("Confirm the clear in the Shatter window.".to_owned());
    }
    s.tools.clipboard.confirming = false;
    let req = clipboard_request(&s.tools.clipboard, "clipboard.clear");
    s.tool_job(move || ask(req), |s, _| clipboard_read(s));
}

fn pattern_request(p: &Pattern) -> Value {
    let key = PATTERNS[p.at].0;
    let mut req = json!({"ask":"monitor","action":"test","pattern":key});
    match key {
        "checker" => req["cell"] = json!(32),
        "motion" => req["speed"] = json!(p.speed),
        _ => {}
    }
    req
}

fn pattern_preview(s: &mut Window) {
    let mut req = pattern_request(&s.tools.pattern);
    let pattern = s.tools.pattern.at;
    let speed = s.tools.pattern.speed;
    let destination = line::temporary("png");
    req["out"] = json!(destination);
    req["width"] = json!(960);
    req["height"] = json!(540);
    if PATTERNS[pattern].0 == "motion" {
        req["at_ms"] = json!(750);
    }
    s.tool_job(
        move || {
            let result = ask(req).and_then(|_| {
                let bytes = std::fs::read(&destination).map_err(|_| "Could not read the test pattern.")?;
                let (w, h, data) = rune::image::png_rgba_bytes_srgb(&bytes).ok_or("Could not decode the test pattern.")?;
                Ok(Pixels::from_rgba(w, h, data))
            });
            let _ = std::fs::remove_file(&destination);
            result
        },
        move |s, pixels| {
            let p = &mut s.tools.pattern;
            if p.at == pattern && p.speed == speed {
                p.pixels = Some(pixels);
            }
        },
    );
}

fn pattern_step(s: &mut Window, delta: isize) {
    s.tools.pattern.at = (s.tools.pattern.at as isize + delta).rem_euclid(PATTERNS.len() as isize) as usize;
    pattern_preview(s);
}

fn pattern_speed(s: &mut Window, delta: i64) {
    let p = &mut s.tools.pattern;
    let speed = (p.speed as i64 + delta).clamp(0, 2400) as u64;
    if p.speed != speed {
        p.speed = speed;
        pattern_preview(s);
    }
}

fn pattern_show(s: &mut Window) {
    if rune::is_headless() {
        return s.fail("Open the installed window to show a pattern on the display.".to_owned());
    }
    let mut req = pattern_request(&s.tools.pattern);
    req["front"] = json!(true);
    req["controls"] = json!(s.tools.pattern.controls);
    s.tool_job(move || ask(req), |_, _| {});
}

pub fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if s.tools.section == 2 && e.key != Key::Escape {
        match &e.key {
            Key::Left => pattern_step(s, -1),
            Key::Right => pattern_step(s, 1),
            Key::Up if PATTERNS[s.tools.pattern.at].0 == "motion" => pattern_speed(s, 60),
            Key::Down if PATTERNS[s.tools.pattern.at].0 == "motion" => pattern_speed(s, -60),
            Key::Text(text) if text == " " && tx.focused().is_none() => s.tools.pattern.controls = !s.tools.pattern.controls,
            _ => return false,
        }
        return true;
    }
    if e.key == Key::Escape && s.tools.clipboard.confirming {
        s.tools.clipboard.confirming = false;
        tx.focus_when_shown("clipboard-clear", true);
        return true;
    }
    if e.key == Key::Escape && !s.tools.address.is_empty() {
        s.tools.address.clear();
        tx.focus_when_shown("tool-metadata", true);
        return true;
    }
    if e.key == Key::Escape {
        if tx.text_focused() {
            tx.focus_when_shown(format!("tool-{}", SECTIONS[s.tools.section].0), true);
        } else {
            s.go("Library");
            tx.focus_when_shown("library-more", true);
        }
        return true;
    }
    false
}

fn report_suggestion(folder: &str) -> String {
    let folder = Path::new(folder);
    if !folder.is_absolute() {
        return String::new();
    }
    let name = folder.file_name().map_or("folder".into(), |name| name.to_string_lossy());
    folder.parent().unwrap_or(folder).join(format!("{name}-report.html")).to_string_lossy().into_owned()
}

#[derive(Clone, Copy)]
enum ToolPath {
    Folder,
    Css,
    Report,
    Picture,
}

impl ToolPath {
    fn field(self, t: &mut Tools) -> &mut TextEdit {
        match self {
            Self::Folder => &mut t.folder,
            Self::Css => &mut t.css,
            Self::Report => &mut t.report_out,
            Self::Picture => &mut t.metadata_path,
        }
    }

    fn assign(self, s: &mut Window, path: &Path) {
        if s.page != "Tools" || s.tools.section != if matches!(self, Self::Picture) { 4 } else { 3 } {
            return;
        }
        *self.field(&mut s.tools) = TextEdit::new(path.to_string_lossy());
        if matches!(self, Self::Picture) {
            metadata_read(s);
        }
    }

    fn choose(self, s: &mut Window, tx: &mut Tx) {
        if rune::is_headless() {
            return;
        }
        let done = move |s: &mut Window, result: rune::FileDialogResult, _: &mut Tx| {
            if let Ok(Some(path)) = result {
                self.assign(s, &path);
            }
        };
        let options = rune::FileDialogOptions::new();
        match self {
            Self::Folder => tx.open_folder(options, done),
            Self::Css => tx.open_file(options.filter("Stylesheet", &["css"]), done),
            Self::Picture => tx.open_file(options.filter("Picture", &["jpg", "jpeg", "png", "tif", "tiff", "webp", "heic", "gif", "avif"]), done),
            Self::Report => {
                let proposed = report_suggestion(s.tools.folder.text.trim());
                let path = Path::new(if s.tools.report_out.text.trim().is_empty() { &proposed } else { &s.tools.report_out.text });
                tx.save_file(
                    rune::FileDialogOptions {
                        directory: path.parent().filter(|p| p.is_absolute()).map(Path::to_path_buf),
                        file_name: path.file_name().map(|name| name.to_string_lossy().into_owned()),
                        ..options.filter("HTML report", &["html"])
                    },
                    done,
                );
            }
        }
    }

    fn drop(self, s: &mut Window, path: &Path) {
        let accepted = match self {
            Self::Folder => path.is_dir(),
            Self::Css => path.extension().is_some_and(|ext| ext.eq_ignore_ascii_case("css")) && path.is_file(),
            Self::Picture => path.is_file(),
            Self::Report => false,
        };
        if accepted {
            self.assign(s, path);
        } else {
            s.fail(
                match self {
                    Self::Folder => "Drop a folder.",
                    Self::Css => "Drop a CSS file.",
                    Self::Picture => "Drop a picture.",
                    Self::Report => "Choose an HTML path for the report.",
                }
                .to_owned(),
            );
        }
    }
}

fn report_reveal(s: &mut Window) {
    if rune::is_headless() {
        return;
    }
    let path = field(&s.tools.report, "out").to_owned();
    s.tool_job(move || ask(json!({"ask":"reveal","path":path,"front":true})), |_, _| {});
}

fn report_save(s: &mut Window) {
    let directory = s.tools.folder.text.trim().to_owned();
    let destination = s.tools.report_out.text.trim();
    let destination = if destination.is_empty() { report_suggestion(&directory) } else { destination.to_owned() };
    let css = s.tools.css.text.trim().to_owned();
    s.notice.clear();
    s.tools.report = Value::Null;
    s.tool_job(
        move || {
            let mut args = vec!["index", &directory, "--format", "html", "--out", &destination];
            if !css.is_empty() {
                args.extend(["--css", &css]);
            }
            line::file_command(&args)
        },
        |s, reply| s.tools.report = reply,
    );
}

fn metadata_read(s: &mut Window) {
    let path = s.tools.metadata_path.text.trim().to_owned();
    s.tools.address.clear();
    s.tools.metadata = Value::Null;
    s.notice.clear();
    s.tool_job(move || ask(json!({"ask":"file.metadata.links","path":path})), |s, reply| s.tools.metadata = reply);
}

fn metadata_open(s: &mut Window) {
    if rune::is_headless() || !s.focused || words::driven() {
        return s.fail("Open the installed window to visit this address.".to_owned());
    }
    let path = s.tools.metadata_path.text.trim().to_owned();
    let url = s.tools.address.clone();
    s.tool_job(move || ask(json!({"ask":"file.metadata.open","path":path,"url":url,"front":true})), |s, _| s.tools.address.clear());
}

fn selected(k: Look, id: &str, label: &str, on: bool, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    control(k, id, label, act)
        .a11y_selected(on)
        .fill(if on { k.focus.alpha(0.12) } else { k.page })
        .px(8.)
        .child(k.label(label, k.ink, 13., if on { 600. } else { 400. }).a11y_hidden())
}

fn field_box(k: Look, id: &str, label: &str, value: &TextEdit, placeholder: &str, edit: fn(&mut Window) -> &mut TextEdit) -> El {
    col()
        .min_w(0.)
        .gap(4.)
        .child(k.label(label, k.soft, 12., 500.).a11y_hidden())
        .child(k.field(k.entry(value, id, label)).grow(0.).radius(4.).spellcheck(false).placeholder(placeholder.to_owned(), k.soft).on_edit(edit))
}

fn graph(k: Look, width: f32, s: &Value, start: f64, end: f64) -> El {
    let h = 96.;
    let samples = line::items(s, "samples");
    let peak = samples.iter().filter_map(|x| x["latency_ms"].as_f64()).fold(0.1_f64, f64::max);
    let top = if peak > 1. { peak.ceil() } else { (peak * 10.).ceil() / 10. };
    let mut plot = Shape::new();
    for y in [0., h * 0.5, h] {
        plot = plot.stroke([[0., y], [width, y]], 1., k.line);
    }
    let span = (end - start).max(1.);
    let at_x = |ms: f64| ((ms - start) / span * f64::from(width)).clamp(0., f64::from(width)) as f32;
    for outage in line::items(s, "outages") {
        let left = at_x(outage["from_ms"].as_f64().unwrap_or(start));
        let right = at_x(outage["through_ms"].as_f64().unwrap_or(end));
        plot = plot.rect([left, 0., (right - left).max(1.).min(width - left), h], k.danger.alpha(0.16));
    }
    let mut prev = None;
    for sample in samples {
        let ms = sample["at_ms"].as_f64().unwrap_or(start);
        let x = at_x(ms).clamp(2., width - 2.);
        if let Some(latency) = sample["latency_ms"].as_f64() {
            let y = ((1. - latency / top) as f32 * h).clamp(2., h - 2.);
            if let Some(point) = prev {
                plot = plot.stroke([point, [x, y]], 1.5, k.focus);
            }
            plot = plot.rect([x - 2., y - 2., 4., 4.], k.focus);
            prev = Some([x, y]);
        } else {
            prev = None;
        }
    }
    let scale =
        col().h(h + 2.).w(42.).justify_between().child(k.label(&format!("{top} ms"), k.soft, 10., 400.)).child(k.label("0", k.soft, 10., 400.));
    col()
        .key(format!("latency-chart-{}", field(s, "name").to_ascii_lowercase()))
        .label(format!("Latency chart, {} samples", samples.len()))
        .role("image")
        .gap(5.)
        .child(row().child(scale).child(rune::canvas(plot).size(width, h + 2.).a11y_hidden()))
        .child(row().pl(42.).justify_between().child(k.label(&format!("{:.1} s", start / 1000.), k.soft, 10., 400.)).child(k.label(
            &format!("{:.1} s", end / 1000.),
            k.soft,
            10.,
            400.,
        )))
}

fn router_toggle(k: Look, n: &Net) -> El {
    let automatic = n.host.text.trim().is_empty();
    let on = automatic || n.router;
    let mut mark = rune::el().size(14., 14.).radius(3.).border(1., if on { k.focus } else { k.soft }).center();
    if on {
        mark = mark.fill(k.focus).child(rune::icon(&icons::CHECK, 11.).color(k.page));
    }
    control(k, "network-router", "Include router", |s, _| s.tools.network.router = !s.tools.network.router)
        .role("checkbox")
        .checked(on)
        .disabled(automatic)
        .gap(6.)
        .px(4.)
        .self_end()
        .child(mark.a11y_hidden())
        .child(k.label("Include router", k.ink, 13., 400.).a11y_hidden())
}

fn network_panel(s: &Window, k: Look, width: f32) -> El {
    let n = &s.tools.network;
    let active = n.reply["active"] == true;
    let mut form = col().w_full().gap(10.);
    if !active {
        let more = control(k, "network-more", "More", |s, _| s.tools.network.advanced = !s.tools.network.advanced)
            .expanded(n.advanced)
            .gap(5.)
            .px(5.)
            .justify_start()
            .child(rune::icon(if n.advanced { &icons::CHEVRONUP } else { &icons::CHEVRONDOWN }, 12.).color(k.soft))
            .child(k.label("More", k.soft, 13., 500.).a11y_hidden());
        form = form
            .child(
                row()
                    .gap(8.)
                    .child(field_box(k, "network-host", "Host", &n.host, "Default router", |s| &mut s.tools.network.host).grow(1.))
                    .child(button(k, "network-start", "Start", true, |s, _| network_change(s, true)).self_end().disabled(s.pending > 0)),
            )
            .child(more);
        if n.advanced {
            form = form.child(
                row()
                    .w_full()
                    .flex_wrap()
                    .center_y()
                    .gap(8.)
                    .child(field_box(k, "network-port", "TCP port", &n.port, "Ping", |s| &mut s.tools.network.port).w(88.))
                    .child(field_box(k, "network-interval", "Every", &n.interval, "1 s", |s| &mut s.tools.network.interval).w(88.))
                    .child(field_box(k, "network-seconds", "Stop after", &n.seconds, "1 min", |s| &mut s.tools.network.seconds).w(88.))
                    .child(router_toggle(k, n)),
            );
        }
    } else {
        form = form.child(
            row()
                .w_full()
                .center_y()
                .justify_between()
                .child(
                    k.label(&format!("Running  ·  Every {}", pace(n.reply["interval_ms"].as_u64().unwrap_or(1000))), k.focus, 13., 500.)
                        .role("status"),
                )
                .child(button(k, "network-stop", "Stop", false, |s, _| network_change(s, false)).disabled(s.pending > 0)),
        );
    }
    let mut body = col().w_full().gap(16.).child(form);
    let targets = line::items(&n.reply, "targets");
    if targets.is_empty() {
        return body;
    }
    let begin = n.reply["from_ms"].as_f64().unwrap_or_default();
    let end = n.reply["through_ms"].as_f64().unwrap_or_default();
    let mut header = row().center_y().justify_between().child(k.label("Latency", k.ink, 15., 600.).role("heading"));
    if end > 10_000. {
        let mut ranges = row().gap(4.).center_y();
        for (value, label) in [(10, "10 s"), (30, "30 s"), (60, "1 min"), (300, "All")] {
            if value != 300 && end <= value as f64 * 1000. {
                continue;
            }
            ranges = ranges.child(selected(k, &format!("network-range-{value}"), label, n.range == value, move |s, _| {
                s.tools.network.range = value;
                network_read(s);
            }));
        }
        header = header.child(ranges);
    }
    body = body.child(header);
    for target in targets {
        let host = field(target, "host");
        let port = target["port"].as_u64().unwrap_or(0);
        let address = if port == 0 { host.to_owned() } else { format!("{host}:{port}") };
        let target_name = format!("{}  ·  {address}", field(target, "name"));
        let availability = target["availability"].as_f64().map_or("—".to_owned(), |pct| format!("{pct:.1}% available"));
        let latency = target["latest"].as_f64().map_or("—".to_owned(), |ms| if ms < 1. { "<1 ms".to_owned() } else { format!("{ms:.0} ms") });
        let mut card = col()
            .w_full()
            .gap(7.)
            .padding(10.)
            .radius(6.)
            .fill(k.mat)
            .child(
                row()
                    .center_y()
                    .gap(8.)
                    .justify_between()
                    .child(
                        k.label(&library_text(&target_name), k.ink, 13., 500.)
                            .min_w(0.)
                            .grow(1.)
                            .truncate_middle()
                            .help_when_truncated(library_text(&target_name)),
                    )
                    .child(k.label(&latency, k.soft, 12., 400.))
                    .child(k.label(&availability, k.ink, 12., 500.)),
            )
            .child(graph(k, (width - 62.).max(40.), target, begin, end));
        for outage in line::items(target, "outages").iter().rev() {
            let began = outage["from_ms"].as_f64().unwrap_or(begin) / 1000.;
            let ended = outage["through_ms"].as_f64().unwrap_or(end) / 1000.;
            card = card.child(row().center_y().justify_between().child(k.label("Outage", k.danger, 12., 500.)).child(k.label(
                &format!("{began:.1} to {ended:.1} s"),
                k.soft,
                12.,
                400.,
            )));
        }
        body = body.child(card);
    }
    body
}

fn format_title(typ: &str) -> &'static str {
    match typ {
        "public.plain-text"
        | "public.text"
        | "public.utf8-plain-text"
        | "public.utf16-plain-text"
        | "public.utf16-external-plain-text"
        | "NSStringPboardType" => "Text",
        "public.rtf" | "com.apple.flat-rtfd" | "com.apple.rtfd" | "NSRTFPboardType" => "Rich text",
        "public.html" | "Apple HTML pasteboard type" => "HTML",
        "public.png"
        | "public.jpeg"
        | "public.tiff"
        | "public.heic"
        | "public.image"
        | "org.webmproject.webp"
        | "com.compuserve.gif"
        | "com.microsoft.bmp" => "Picture",
        "public.file-url" | "NSFilenamesPboardType" => "File",
        "public.url" => "Link",
        _ => "Data",
    }
}

fn clipboard_panel(s: &Window, k: Look) -> El {
    let c = &s.tools.clipboard;
    let items = line::items(&c.reply, "items");
    let mut pane = col().w_full().gap(10.);
    if !rune::is_headless() {
        pane = pane.key("private-clipboard");
    }
    if c.reply["private"] == true {
        return pane.child(k.status("Clipboard is private", 14.));
    }
    if items.is_empty() && !c.reply.is_null() {
        pane = pane.child(k.status("Clipboard is empty", 14.));
    }
    for v in items {
        let i = v["item"].as_u64().unwrap_or_default();
        if items.len() > 1 {
            pane = pane.child(k.label(&format!("Item {}", i + 1), k.soft, 12., 500.));
        }
        let types = line::items(v, "types");
        for (j, typ) in types.iter().filter_map(Value::as_str).enumerate() {
            let on = c.format["item"] == i && c.format["type"] == typ;
            let title = format_title(typ);
            let typ = typ.to_owned();
            let selected = typ.clone();
            pane = pane.child(
                control(k, &format!("clipboard-format-{i}-{j}"), &format!("{title}, {typ}"), move |s, _| clipboard_format(s, i, &selected))
                    .a11y_selected(on)
                    .w_full()
                    .px(9.)
                    .justify_between()
                    .fill(if on { k.focus.alpha(0.12) } else { k.mat })
                    .child(k.label(title, k.ink, 13., 500.).a11y_hidden())
                    .child(
                        k.label(&library_text(&typ), if on { k.ink } else { k.soft }, 11., 400.)
                            .min_w(0.)
                            .truncate()
                            .help_when_truncated(library_text(&typ))
                            .a11y_hidden(),
                    ),
            );
        }
    }
    if c.confirming {
        pane = pane.child(
            row()
                .w_full()
                .gap(6.)
                .center_y()
                .child(k.label("Clear all formats?", k.ink, 13., 500.).grow(1.))
                .child(button(k, "clipboard-clear-cancel", "Cancel", false, |s, tx| {
                    s.tools.clipboard.confirming = false;
                    tx.focus_when_shown("clipboard-clear", true);
                }))
                .child(button(k, "clipboard-clear-confirm", "Clear", true, |s, _| clipboard_clear(s)).disabled(s.pending > 0)),
        );
    } else if !items.is_empty() {
        pane = pane.child(row().justify_end().child(button(k, "clipboard-clear", "Clear clipboard", false, |s, tx| {
            s.tools.clipboard.confirming = true;
            tx.focus_when_shown("clipboard-clear-cancel", true);
        })));
    }
    if c.reply["truncated"] == true {
        pane = pane.child(k.status("Some formats are omitted", 12.));
    }
    if !c.format.is_null() {
        let size = c.format["bytes"].as_u64().unwrap_or_default();
        let prefix = if c.format["truncated"] == true { "Preview  ·  " } else { "" };
        let text: String = field(&c.format, "preview")
            .chars()
            .map(|c| {
                if c.is_control() && !matches!(c, '\n' | '\r' | '\t') || matches!(c,'\u{202a}'..='\u{202e}'|'\u{2066}'..='\u{2069}') {
                    '�'
                } else {
                    c
                }
            })
            .collect();
        pane = pane.child(
            col()
                .w_full()
                .gap(8.)
                .padding(12.)
                .radius(6.)
                .fill(k.mat)
                .child(k.label(&format!("{prefix}{size} bytes"), k.soft, 12., 500.))
                .child(k.label(&text, k.ink, 13., 400.).secure().revealed(true).wrap_anywhere().w_full().key("clipboard-preview")),
        );
    }
    pane
}

fn pattern_panel(s: &Window, k: Look, width: f32) -> El {
    let p = &s.tools.pattern;
    let motion = PATTERNS[p.at].0 == "motion";
    let mut controls = row().gap(5.).center_y().flex_wrap();
    if p.controls {
        controls = controls
            .child(glyph(k, "pattern-prev", "Previous pattern", &icons::CHEVRONLEFT, |s, _| pattern_step(s, -1)))
            .child(k.label(PATTERNS[p.at].1, k.ink, 13., 500.).key("pattern-name"))
            .child(glyph(k, "pattern-next", "Next pattern", &icons::CHEVRONRIGHT, |s, _| pattern_step(s, 1)));
        if motion {
            controls = controls
                .child(glyph(k, "pattern-slower", "Slower", &icons::MINUS, |s, _| pattern_speed(s, -60)))
                .child(k.label(&format!("{} px/s", p.speed), k.soft, 12., 500.).key("pattern-speed"))
                .child(glyph(k, "pattern-faster", "Faster", &icons::PLUS, |s, _| pattern_speed(s, 60)));
        }
    }
    let hide = glyph(
        k,
        "pattern-controls",
        if p.controls { "Hide controls" } else { "Show controls" },
        if p.controls { &icons::EYEOFF } else { &icons::EYE },
        |s, _| s.tools.pattern.controls = !s.tools.pattern.controls,
    );
    let mut picture = rune::el()
        .key("pattern-picture")
        .role("image")
        .label(PATTERNS[p.at].1)
        .size(width - 2., (width - 2.) * 0.5625)
        .fill(k.mat)
        .clip_rounded(6.)
        .on_wheel(|s: &mut Window, wheel, _| {
            if wheel.cancelled || wheel.momentum || wheel.dy == 0. || s.pending > 0 || PATTERNS[s.tools.pattern.at].0 != "motion" {
                return false;
            }
            pattern_speed(s, if wheel.dy > 0. { 60 } else { -60 });
            true
        });
    if let Some(pixels) = &p.pixels {
        picture = picture.pixels_fit(pixels, SurfaceFit::Fit);
    }
    let mut actions = row().gap(6.).center_y().child(hide);
    if p.controls {
        actions = actions.child(button(k, "pattern-show", "Show on display", false, |s, _| pattern_show(s)));
    }
    col()
        .w_full()
        .gap(10.)
        .child(row().w_full().center_y().justify_between().flex_wrap().gap(6.).child(controls).child(actions))
        .child(col().w(width).padding(1.).fill(k.soft).radius(6.).child(picture))
}

fn path_box(k: Look, id: &str, label: &str, value: &TextEdit, placeholder: &str, edit: fn(&mut Window) -> &mut TextEdit, target: ToolPath) -> El {
    let mut field = row()
        .w_full()
        .gap(8.)
        .key(format!("{id}-drop"))
        .child(field_box(k, id, label, value, placeholder, edit).grow(1.))
        .child(button(k, &format!("{id}-choose"), "Choose…", false, move |s, tx| target.choose(s, tx)).self_end());
    if !matches!(target, ToolPath::Report) {
        field = field.on_drop_files(move |s: &mut Window, paths, _| {
            if paths.len() == 1 {
                target.drop(s, &paths[0]);
            }
        });
    }
    field
}

fn folder_panel(s: &Window, k: Look) -> El {
    let t = &s.tools;
    let suggested = report_suggestion(t.folder.text.trim());
    let placeholder = Path::new(&suggested).file_name().map_or("HTML report".into(), |name| name.to_string_lossy());
    let can = !t.folder.text.trim().is_empty() && (!suggested.is_empty() || !t.report_out.text.trim().is_empty()) && s.pending == 0;
    let mut body = col()
        .w_full()
        .gap(10.)
        .child(path_box(k, "report-folder", "Folder", &t.folder, "Folder path", |s| &mut s.tools.folder, ToolPath::Folder))
        .child(path_box(k, "report-style", "Stylesheet", &t.css, "Optional CSS file", |s| &mut s.tools.css, ToolPath::Css))
        .child(path_box(k, "report-output", "Save as", &t.report_out, &placeholder, |s| &mut s.tools.report_out, ToolPath::Report))
        .child(row().justify_end().child(button(k, "report-save", "Save report", true, |s, _| report_save(s)).disabled(!can)));
    if !t.report.is_null() {
        let count = t.report["count"].as_u64().unwrap_or_default();
        body = body.child(
            row()
                .w_full()
                .center_y()
                .justify_between()
                .child(k.label(&format!("Saved  ·  {count} {}", if count == 1 { "entry" } else { "entries" }), k.focus, 13., 500.).role("status"))
                .child(button(k, "report-reveal", "Reveal", false, |s, _| report_reveal(s))),
        );
    }
    body
}

fn metadata_panel(s: &Window, k: Look) -> El {
    let t = &s.tools;
    let mut body = col().w_full().gap(10.).child(
        row()
            .gap(8.)
            .center_y()
            .child(
                path_box(k, "metadata-file", "Picture", &t.metadata_path, "Picture path", |s| &mut s.tools.metadata_path, ToolPath::Picture).grow(1.),
            )
            .child(
                button(k, "metadata-read", "Read links", true, |s, _| metadata_read(s))
                    .self_end()
                    .disabled(t.metadata_path.text.is_empty() || s.pending > 0),
            ),
    );
    let links = line::items(&t.metadata, "links");
    if !t.metadata.is_null() && links.is_empty() {
        body = body.child(k.status("No links in this picture", 13.));
    }
    for (i, link) in links.iter().filter_map(Value::as_str).enumerate() {
        let picked = t.address == link;
        let address = link.to_owned();
        body = body.child(
            row()
                .key(format!("metadata-link-{i}"))
                .label(link.to_owned())
                .feedback(k)
                .on_press(move |s: &mut Window, _: &mut Tx| s.tools.address = address.clone())
                .role("link")
                .a11y_selected(picked)
                .w_full()
                .min_h(38.)
                .px(10.)
                .py(6.)
                .center_y()
                .radius(6.)
                .fill(if picked { k.focus.alpha(0.12) } else { k.mat })
                .child(k.label(link, k.ink, 13., 400.).min_w(0.).wrap_anywhere()),
        );
        if picked {
            body = body.child(
                row()
                    .w_full()
                    .gap(6.)
                    .justify_end()
                    .child(button(k, "metadata-cancel", "Cancel", false, |s, _| s.tools.address.clear()))
                    .child(button(k, "metadata-open-confirm", "Open in browser", true, |s, _| metadata_open(s)).disabled(s.pending > 0)),
            );
        }
    }
    body
}

pub fn panel(s: &Window, k: Look, width: f32) -> El {
    let rail = 142. * k.scale.min(1.35);
    let panel_width = width - rail - 18.;
    let mut nav = col().w(rail).gap(3.).shrink_by(0.);
    for (i, (id, label, icon)) in SECTIONS.into_iter().enumerate() {
        let on = s.tools.section == i;
        nav = nav.child(
            control(k, &format!("tool-{id}"), label, move |s, tx| select(s, i, tx))
                .a11y_selected(on)
                .fill(if on { k.focus.alpha(0.12) } else { k.page })
                .w_full()
                .justify_start()
                .px(8.)
                .gap(8.)
                .child(ui::art(k, icon, 18., on))
                .child(k.label(label, k.ink, 13., if on { 600. } else { 400. }).a11y_hidden()),
        );
    }
    let title = SECTIONS[s.tools.section].1;
    let content = match s.tools.section {
        0 => network_panel(s, k, panel_width),
        1 => clipboard_panel(s, k),
        2 => pattern_panel(s, k, panel_width),
        3 => folder_panel(s, k),
        _ => metadata_panel(s, k),
    };
    let mut heading = row().w_full().center_y().gap(8.).child(k.label(title, k.ink, 18., 600.).role("heading"));
    let loading = match s.tools.section {
        0 => s.tools.network.reply.is_null(),
        1 => s.tools.clipboard.reply.is_null(),
        2 => s.tools.pattern.pixels.is_none(),
        _ => false,
    };
    if loading && s.pending > 0 {
        heading = heading.child(k.status("Loading…", 13.).key("tool-loading"));
    }
    let mut panel = col().w(panel_width).gap(14.).child(heading);
    if !s.tools.failure.is_empty() {
        let mut error =
            row().w_full().gap(8.).center_y().child(k.failure(&library_text(&s.tools.failure)).key("tool-error").wrap_anywhere().min_w(0.).grow(1.));
        if loading || s.tools.section <= 1 {
            error = error.child(button(k, "tool-retry", "Try again", false, |s, _| match s.tools.section {
                0 => network_read(s),
                1 => clipboard_read(s),
                _ => pattern_preview(s),
            }));
        }
        panel = panel.child(error);
    }
    col()
        .key("tools")
        .w_full()
        .grow(1.)
        .min_h(0.)
        .gap(10.)
        .child(page_header(
            k,
            "Tools",
            button(k, "tools-back", "Back to Library", false, |s, tx| {
                s.go("Library");
                tx.focus_when_shown("library-more", true);
            }),
        ))
        .child(row().w_full().grow(1.).min_h(0.).gap(18.).child(nav).child(scroll("tool-content").mx(-6.).px(6.).pb(20.).child(panel.child(content))))
}

pub fn library_button(s: &Window, k: Look) -> El {
    ui::control(k, "library-more", "Library menu", |s, tx| {
        s.capture_menu = false;
        s.tools.menu = !s.tools.menu;
        if s.tools.menu {
            tx.focus_when_shown("open-tools", true);
        }
    })
    .expanded(s.tools.menu)
    .w(30.)
    .child(k.label("···", k.ink, 20., 600.).a11y_hidden())
}

pub fn library_menu(s: &Window, k: Look) -> Option<El> {
    (s.page == "Library" && s.tools.menu && !s.capture_menu).then(|| {
        ui::popup(k, col(), 1., |s, y| {
            if y >= 52. {
                s.tools.menu = false;
            }
        })
        .key("library-menu")
        .role("menu")
        .label("Library menu")
        .on_key(|s: &mut Window, e, tx| match e.key {
            Key::Tab | Key::Escape => close_menu(s, tx),
            Key::Up | Key::Down => true,
            _ => false,
        })
        .focus_return("library-more")
        .w(156. * k.scale.min(2.))
        .clip_rounded(8.)
        .anchored("library-more", Side::Bottom, Align::End, 6.)
        .child(
            ui::menu_item(k, "open-tools", "Tools", |s, tx| {
                s.go("Tools");
                tx.instant();
                tx.focus_when_shown("tool-network", true);
            })
            .px(9.)
            .child(k.label("Tools", k.ink, 13., 500.).a11y_hidden()),
        )
    })
}

pub fn close_menu(s: &mut Window, tx: &mut Tx) -> bool {
    if !s.tools.menu {
        return false;
    }
    s.tools.menu = false;
    tx.focus("library-more", true);
    true
}
