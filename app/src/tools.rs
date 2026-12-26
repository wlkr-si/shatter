use super::*;
use line::{ask, field};
use rune::{Align, Pixels, Shape, Side, SurfaceFit};
use std::time::Duration;
use ui::{control, glyph, scroll};

const SECTIONS: [(&str, &str); 5] = [
    ("network", "Network watch"),
    ("clipboard", "Clipboard"),
    ("patterns", "Test patterns"),
    ("report", "Folder report"),
    ("metadata", "Metadata links"),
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
    range: u64,
    reply: Value,
}

impl Default for Net {
    fn default() -> Self {
        Self {
            host: TextEdit::new(""),
            port: TextEdit::new(""),
            interval: TextEdit::new("1000"),
            seconds: TextEdit::new("60"),
            router: false,
            range: 300,
            reply: Value::Null,
        }
    }
}

#[derive(Default)]
struct Clipboard {
    name: TextEdit,
    board: String,
    reply: Value,
    format: Value,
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
    menu: bool,
    section: usize,
    revision: u64,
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
        let page = self.editor_generation();
        let revision = self.tools.revision;
        self.run_quietly(
            move || Ok(work()),
            move |s, result| {
                if s.page != "Tools" || page != s.editor_generation() || revision != s.tools.revision {
                    return;
                }
                match result {
                    Ok(value) => receive(s, value),
                    Err(error) => s.fail(error),
                }
            },
        );
    }
}

fn select(s: &mut Window, section: usize, tx: &mut Tx) {
    if section == s.tools.section {
        return;
    }
    s.tools.section = section;
    s.tools.revision += 1;
    s.tools.refresh_at = 0.;
    s.tools.clipboard.reply = Value::Null;
    s.tools.clipboard.format = Value::Null;
    s.tools.address.clear();
    s.notice.clear();
    s.error = false;
    tx.scroll_to_instant("tool-content", 0., 0.);
    match section {
        0 => network_read(s),
        1 => clipboard_read(s),
        2 if s.tools.pattern.pixels.is_none() => pattern_preview(s),
        _ => {}
    }
}

pub fn poll(s: &mut Window, now: f64, tx: &mut Tx) -> bool {
    if s.page != "Tools" {
        return false;
    }
    let network = s.tools.section == 0 && s.tools.network.reply["active"] == true;
    let clipboard = s.tools.section == 1;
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

fn network_change(s: &mut Window, start: bool) {
    let n = &s.tools.network;
    let mut req = if start {
        let interval = n.interval.text.trim().parse::<u64>();
        let seconds = n.seconds.text.trim().parse::<u64>();
        let (Ok(interval_ms), Ok(seconds)) = (interval, seconds) else {
            return s.fail("Enter an interval in milliseconds and a limit in seconds.".to_owned());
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
    let req = clipboard_request(&s.tools.clipboard, "clipboard.view");
    s.tool_job(
        move || ask(req),
        |s, reply| {
            if reply["unchanged"] != true {
                s.tools.clipboard.reply = reply;
                s.tools.clipboard.format = Value::Null;
            }
        },
    );
}

fn clipboard_board(s: &mut Window) {
    let c = &mut s.tools.clipboard;
    c.board = c.name.text.trim().to_owned();
    c.reply = Value::Null;
    c.format = Value::Null;
    s.tools.revision += 1;
    clipboard_read(s);
}

fn clipboard_format(s: &mut Window, item: u64, typ: &str) {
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
    if s.tools.section == 2 {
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
    if e.key == Key::Escape && !s.tools.address.is_empty() {
        s.tools.address.clear();
        return true;
    }
    false
}

fn report_save(s: &mut Window) {
    let directory = s.tools.folder.text.trim().to_owned();
    let destination = s.tools.report_out.text.trim().to_owned();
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
    if rune::is_headless() {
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
        .child(k.label(label, if on { k.focus } else { k.ink }, 13., if on { 600. } else { 400. }).a11y_hidden())
}

fn field_box(k: Look, id: &str, label: &str, value: &TextEdit, placeholder: &str, edit: fn(&mut Window) -> &mut TextEdit) -> El {
    col().min_w(0.).gap(4.).child(k.label(label, k.soft, 12., 500.).a11y_hidden()).child(
        k.input(value, 13.)
            .key(id.to_owned())
            .label(label.to_owned())
            .grow(0.)
            .w_full()
            .h(k.field_height())
            .px(8.)
            .fill(k.mat)
            .border(1., k.line)
            .spellcheck(false)
            .placeholder(placeholder.to_owned(), k.soft)
            .on_edit(edit),
    )
}

fn graph(k: Look, width: f32, s: &Value, start: f64, end: f64) -> El {
    let h = 96.;
    let samples = line::rows(s, "samples");
    let peak = samples.iter().filter_map(|x| x["latency_ms"].as_f64()).fold(0.1_f64, f64::max);
    let top = if peak > 1. { peak.ceil() } else { (peak * 10.).ceil() / 10. };
    let mut plot = Shape::new();
    for y in [0., h * 0.5, h] {
        plot = plot.stroke([[0., y], [width, y]], 1., k.line);
    }
    let span = (end - start).max(1.);
    let mut prev = None;
    for sample in &samples {
        let ms = sample["at_ms"].as_f64().unwrap_or(start);
        let x = (((ms - start) / span) as f32 * width).clamp(2., width - 2.);
        if let Some(latency) = sample["latency_ms"].as_f64() {
            let y = ((1. - latency / top) as f32 * h).clamp(2., h - 2.);
            if let Some(point) = prev {
                plot = plot.stroke([point, [x, y]], 1.5, k.focus);
            }
            plot = plot.rect([x - 2., y - 2., 4., 4.], k.focus);
            prev = Some([x, y]);
        } else {
            plot = plot.stroke([[x, h - 10.], [x, h]], 2., k.danger);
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
        form = form
            .child(
                row()
                    .gap(8.)
                    .child(field_box(k, "network-host", "Host", &n.host, "Default router", |s| &mut s.tools.network.host).grow(1.))
                    .child(field_box(k, "network-port", "TCP port", &n.port, "ICMP", |s| &mut s.tools.network.port).w(88.)),
            )
            .child(
                row()
                    .gap(8.)
                    .center_y()
                    .child(field_box(k, "network-interval", "Interval (ms)", &n.interval, "1000", |s| &mut s.tools.network.interval).w(92.))
                    .child(field_box(k, "network-seconds", "Limit (s)", &n.seconds, "60", |s| &mut s.tools.network.seconds).w(78.))
                    .child(router_toggle(k, n))
                    .child(rune::el().grow(1.))
                    .child(button(k, "network-start", "Start", true, |s, _| network_change(s, true)).self_end().disabled(s.pending > 0)),
            );
    } else {
        form = form.child(
            row()
                .w_full()
                .center_y()
                .justify_between()
                .child(k.label(&format!("Running   ·   {} ms interval", n.reply["interval_ms"]), k.focus, 13., 500.).role("status"))
                .child(button(k, "network-stop", "Stop", false, |s, _| network_change(s, false)).disabled(s.pending > 0)),
        );
    }
    let mut body = col().w_full().gap(16.).child(form);
    let targets = line::rows(&n.reply, "targets");
    if targets.is_empty() {
        return body;
    }
    let mut ranges = row().gap(4.).center_y();
    for (value, label) in [(10, "10 s"), (30, "30 s"), (60, "60 s"), (300, "All")] {
        ranges = ranges.child(selected(k, &format!("network-range-{value}"), label, n.range == value, move |s, _| {
            s.tools.network.range = value;
            network_read(s);
        }));
    }
    let begin = n.reply["from_ms"].as_f64().unwrap_or_default();
    let end = n.reply["through_ms"].as_f64().unwrap_or_default();
    body = body.child(row().center_y().justify_between().child(k.label("Latency", k.ink, 15., 600.).role("heading")).child(ranges));
    for target in targets {
        let host = field(&target, "host");
        let port = target["port"].as_u64().unwrap_or(0);
        let address = if port == 0 { host.to_owned() } else { format!("{host}:{port}") };
        let target_name = format!("{}  ·  {address}", field(&target, "name"));
        let availability = target["availability"].as_f64().map_or("—".to_owned(), |pct| format!("{pct:.1}% available"));
        let latency = target["latest"].as_f64().map_or("—".to_owned(), |ms| format!("{ms:.2} ms"));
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
                    .child(k.label(&target_name, k.ink, 13., 500.).min_w(0.).grow(1.).truncate())
                    .child(k.label(&latency, k.soft, 12., 400.))
                    .child(k.label(&availability, k.ink, 12., 500.)),
            )
            .child(graph(k, (width - 62.).max(40.), &target, begin, end));
        for event in line::rows(&target, "events").into_iter().rev() {
            let outage = field(&event, "kind") == "outage";
            let time = event["at_ms"].as_f64().unwrap_or_default() / 1000.;
            card = card.child(
                row()
                    .center_y()
                    .justify_between()
                    .child(k.label(if outage { "Outage" } else { "Reconnected" }, if outage { k.danger } else { k.focus }, 12., 500.))
                    .child(k.label(&format!("{time:.1} s"), k.soft, 12., 400.)),
            );
        }
        body = body.child(card);
    }
    body
}

fn clipboard_panel(s: &Window, k: Look) -> El {
    let c = &s.tools.clipboard;
    let items = line::rows(&c.reply, "items");
    let mut pane = col().w_full().gap(10.).child(
        row()
            .gap(8.)
            .center_y()
            .child(field_box(k, "clipboard-board", "Pasteboard", &c.name, "General", |s| &mut s.tools.clipboard.name).grow(1.))
            .child(button(k, "clipboard-use-board", "View", false, |s, _| clipboard_board(s)).self_end())
            .child(button(k, "clipboard-clear", "Clear", false, |s, _| clipboard_clear(s)).self_end().disabled(items.is_empty() || s.pending > 0)),
    );
    if items.is_empty() && !c.reply.is_null() {
        pane = pane.child(k.label("Clipboard is empty", k.soft, 14., 400.).role("status"));
    }
    for v in items {
        let i = v["item"].as_u64().unwrap_or_default();
        let types = line::rows(&v, "types");
        for (j, typ) in types.iter().filter_map(Value::as_str).enumerate() {
            let on = c.format["item"] == i && c.format["type"] == typ;
            let typ = typ.to_owned();
            let title = format!("{}  ·  {}", i + 1, typ);
            pane = pane.child(
                selected(k, &format!("clipboard-format-{i}-{j}"), &title, on, move |s, _| clipboard_format(s, i, &typ))
                    .w_full()
                    .justify_start()
                    .border(1., k.line),
            );
        }
    }
    if c.reply["truncated"] == true {
        pane = pane.child(k.label("Some formats are omitted", k.soft, 12., 400.).role("status"));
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
                .child(k.label(&text, k.ink, 13., 400.).wrap().w_full().key("clipboard-preview")),
        );
    }
    pane
}

fn pattern_panel(s: &Window, k: Look, width: f32) -> El {
    let p = &s.tools.pattern;
    let motion = PATTERNS[p.at].0 == "motion";
    let mut controls = row().gap(5.).center_y();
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
        .size(width, (width * 0.5625).min(420.))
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
    let mut pane = col().w_full().gap(10.).child(row().w_full().center_y().justify_between().child(controls).child(hide)).child(picture);
    if p.controls {
        pane = pane.child(row().justify_end().child(button(k, "pattern-show", "Show on display", false, |s, _| pattern_show(s))));
    }
    pane
}

fn folder_panel(s: &Window, k: Look) -> El {
    let t = &s.tools;
    let can = !t.folder.text.trim().is_empty() && !t.report_out.text.trim().is_empty() && s.pending == 0;
    let mut body = col()
        .w_full()
        .gap(10.)
        .child(field_box(k, "report-folder", "Folder", &t.folder, "/path/to/folder", |s| &mut s.tools.folder))
        .child(field_box(k, "report-style", "Stylesheet", &t.css, "Optional CSS file", |s| &mut s.tools.css))
        .child(field_box(k, "report-output", "Save as", &t.report_out, "/path/to/report.html", |s| &mut s.tools.report_out))
        .child(row().justify_end().child(button(k, "report-save", "Save report", true, |s, _| report_save(s)).disabled(!can)));
    if !t.report.is_null() {
        let count = t.report["count"].as_u64().unwrap_or_default();
        body = body.child(
            col()
                .w_full()
                .gap(4.)
                .role("status")
                .child(k.label(&format!("Saved  ·  {count} {}", if count == 1 { "entry" } else { "entries" }), k.focus, 13., 500.))
                .child(k.label(field(&t.report, "out"), k.soft, 12., 400.).wrap()),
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
            .child(field_box(k, "metadata-file", "Picture", &t.metadata_path, "/path/to/picture", |s| &mut s.tools.metadata_path).grow(1.))
            .child(
                button(k, "metadata-read", "Read links", true, |s, _| metadata_read(s))
                    .self_end()
                    .disabled(t.metadata_path.text.is_empty() || s.pending > 0),
            ),
    );
    let links = line::rows(&t.metadata, "links");
    if !t.metadata.is_null() && links.is_empty() {
        body = body.child(k.label("No links in this picture", k.soft, 13., 400.).role("status"));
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
    let panel_width = (width - rail - 78.).min(920.);
    let mut nav = col().w(rail).gap(3.).shrink_by(0.);
    for (i, (id, label)) in SECTIONS.into_iter().enumerate() {
        nav = nav.child(selected(k, &format!("tool-{id}"), label, s.tools.section == i, move |s, tx| select(s, i, tx)).w_full().justify_start());
    }
    let (_, title) = SECTIONS[s.tools.section];
    let content = match s.tools.section {
        0 => network_panel(s, k, panel_width),
        1 => clipboard_panel(s, k),
        2 => pattern_panel(s, k, panel_width),
        3 => folder_panel(s, k),
        _ => metadata_panel(s, k),
    };
    col().key("tools").w_full().grow(1.).min_h(0.).pt(12.).px(24.).gap(14.).child(k.label("Tools", k.ink, 21., 600.).role("heading")).child(
        row().w_full().grow(1.).min_h(0.).gap(18.).child(nav).child(
            scroll("tool-content")
                .pr(12.)
                .pb(20.)
                .child(col().w(panel_width).gap(14.).child(k.label(title, k.ink, 18., 600.).role("heading")).child(content)),
        ),
    )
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
        col()
            .key("library-menu")
            .role("menu")
            .label("Library menu")
            .focus_return("library-more")
            .w(156. * k.scale.min(2.))
            .padding(5.)
            .fill(k.page)
            .panel(k, 1., 0.)
            .border(1., k.line)
            .clip_rounded(8.)
            .anchored("library-more", Side::Bottom, Align::End, 6.)
            .on_any_press(|s: &mut Window, _, p, _| {
                if (p.x < 0. || p.y < 0. || p.x > p.w || p.y > p.h) && p.window_y >= 52. {
                    s.tools.menu = false;
                }
            })
            .child(
                ui::control(k, "open-tools", "Tools", |s, tx| {
                    s.go("Tools");
                    tx.focus_when_shown("tool-network", true);
                })
                .role("menuitem")
                .w_full()
                .px(9.)
                .justify_start()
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
