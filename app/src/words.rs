use super::*;
use line::{ask, field, items};
use rune::{Drag, Phase, Pixels, SurfaceFit, el};
use std::{os::unix::fs::MetadataExt, path::Path};
use ui::{control, glyph, scroll};

static NEXT: AtomicU64 = AtomicU64::new(1);
const OFFSCREEN_BOARD: &str = "shatter-words-offscreen";

#[derive(Clone)]
pub enum Source {
    Capture(String),
    File(String, Pixels),
}

struct Correction {
    line: usize,
    input: TextEdit,
}

fn source_index(piece: &Value) -> usize {
    piece["line"].as_u64().unwrap_or_default().saturating_sub(1) as usize
}

struct Address {
    action: &'static str,
    value: String,
    url: String,
}

#[derive(Default)]
struct Qr {
    edit: TextEdit,
    value: String,
    side: u32,
    pixels: Option<Pixels>,
    copied: bool,
    serial: u64,
}

impl Qr {
    fn preview(&self) -> Option<&Pixels> {
        self.pixels.as_ref().filter(|_| self.value == self.edit.text)
    }
}

pub struct Words {
    ticket: u64,
    name: String,
    source: Source,
    page: Option<Value>,
    cache: Option<ImageCache>,
    expired: bool,
    picked: Vec<usize>,
    correction: Option<Correction>,
    address: Option<Address>,
    qr: Option<Qr>,
    pending: bool,
}

impl Words {
    fn read(&self) -> Option<&Value> {
        self.page.as_ref()
    }

    fn current(&self) -> bool {
        let Some(page) = self.read() else { return false };
        let directory = field(page, "directory");
        if directory.is_empty() {
            return true;
        }
        let Some(dir) = Path::new(field(page, "path")).parent() else { return false };
        let Ok(folder) = dir.metadata() else { return false };
        let Ok(info) = dir.join("text.json").symlink_metadata() else { return false };
        let modified = info.mtime() as i128 * 1_000_000_000 + info.mtime_nsec() as i128;
        let changed = info.ctime() as i128 * 1_000_000_000 + info.ctime_nsec() as i128;
        info.is_file()
            && directory == format!("{}-{}", folder.dev(), folder.ino())
            && field(page, "reading") == format!("{}-{}:{}:{modified}:{changed}", info.dev(), info.ino(), info.len())
    }

    fn codes_only(&self, page: &Value) -> bool {
        self.picked.is_empty() && field(&page["copy"], "text").trim().is_empty() && !items(page, "codes").is_empty()
    }

    fn selection(&self) -> String {
        let Some(page) = self.read() else { return String::new() };
        let copy = &page["copy"];
        if self.codes_only(page) {
            return items(page, "codes").iter().map(|code| field(code, "text")).collect::<Vec<_>>().join("\n");
        }
        if self.picked.is_empty() {
            return field(copy, "text").into();
        }
        let mut text = String::new();
        let mut previous = None;
        for &i in &self.picked {
            let Some(line) = copy["lines"].get(i) else { continue };
            let prefix = field(line, "prefix");
            if previous == Some(i) {
                if line["join_hyphen"] == true {
                    text.pop();
                }
                text.push_str(prefix);
            } else {
                if !text.is_empty() {
                    text.push('\n');
                }
                if copy["shape"] == "code" {
                    text.push_str(prefix.trim_start_matches('\n'));
                }
            }
            text.push_str(field(line, "text"));
            previous = Some(i + 1);
        }
        text
    }
}

pub fn open(s: &mut Window, tx: &mut Tx, name: String, source: Source) {
    tx.focus_when_shown("words-close", true);
    s.words = Some(Words {
        ticket: 0,
        name,
        source,
        page: None,
        cache: None,
        expired: false,
        picked: Vec::new(),
        correction: None,
        address: None,
        qr: None,
        pending: false,
    });
    read(s, "auto");
}

pub(super) fn driven() -> bool {
    match std::fs::File::open(line::home().join("run/window-input.lock")) {
        Ok(file) => file.try_lock().is_err(),
        Err(e) => e.kind() != std::io::ErrorKind::NotFound,
    }
}

pub fn invalidate(s: &mut Window) {
    if let Some(w) = &mut s.words
        && !w.pending
        && w.page.is_some()
        && !w.current()
    {
        w.page = None;
        w.cache = None;
        w.address = None;
        w.qr = None;
        w.correction = None;
        w.picked.clear();
        w.expired = true;
        w.ticket = NEXT.fetch_add(1, Ordering::Relaxed);
        s.notice.clear();
    }
}

fn read(s: &mut Window, shape: &'static str) {
    let Some(w) = &mut s.words else { return };
    let query = match &w.source {
        Source::Capture(id) => Ok(id.clone()),
        Source::File(path, _) => Err(path.clone()),
    };
    w.ticket = NEXT.fetch_add(1, Ordering::Relaxed);
    let ticket = w.ticket;
    let auto_allowed = shape == "auto" && (rune::is_headless() || (s.focused && !driven()));
    let selected = w.read().map(|page| w.picked.iter().map(|&i| source_index(&page["copy"]["lines"][i])).collect::<std::collections::BTreeSet<_>>());
    let previous = w.page.take();
    w.pending = true;
    w.expired = false;
    w.cache = s.waker.clone().zip(s.cache.as_ref()).map(|(waker, cache)| ImageCache::new(waker).with_default_limits(cache.default_limits()));
    w.correction = None;
    w.address = None;
    w.qr = None;
    w.picked.clear();
    s.run(
        move || {
            Ok(match query {
                Ok(id) => ask(json!({"ask":"text.view","id":id,"shape":shape})),
                Err(path) => line::file_command(&["text", "view", &path, "--shape", shape]),
            })
        },
        move |s, answer| {
            let Some(w) = &mut s.words else { return };
            if ticket != w.ticket {
                return;
            }
            w.pending = false;
            match answer {
                Ok(page) => {
                    if let Some(selected) = &selected
                        && !selected.is_empty()
                        && let Some(prior) = &previous
                        && prior["reading"] == page["reading"]
                        && prior["lines"] == page["lines"]
                    {
                        w.picked = items(&page["copy"], "lines")
                            .iter()
                            .enumerate()
                            .filter_map(|(i, piece)| selected.contains(&source_index(piece)).then_some(i))
                            .collect();
                    }
                    let auto = auto_allowed && page["auto_copy"] == true && !field(&page, "text").is_empty();
                    w.page = Some(page);
                    if auto {
                        copy(s);
                    }
                }
                Err(why) => s.fail(why),
            }
        },
    );
}

fn close(s: &mut Window, tx: &mut Tx) {
    let target = if s.page == "Editor" {
        "editor-menu"
    } else if s.words.as_ref().is_some_and(|w| matches!(w.source, Source::File(..))) {
        "folder-words"
    } else if s.library.large {
        "preview-words"
    } else {
        "tab-library"
    };
    tx.focus_when_shown(target, true);
    s.words = None;
    s.notice.clear();
}

pub fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(w) = &mut s.words else { return false };
    match event.key {
        Key::Escape | Key::Enter if tx.key_repeat() => {}
        Key::Escape if w.qr.take().is_some() => tx.focus_when_shown("words-qr", true),
        Key::Escape if w.address.take().is_some() => tx.focus_when_shown("words-close", true),
        Key::Escape => {
            if let Some(c) = w.correction.take() {
                tx.focus_when_shown(format!("words-edit-{}", c.line + 1), true);
            } else {
                close(s, tx);
            }
        }
        Key::Command('c') if !tx.text_focused() && w.qr.is_some() => qr_copy(s),
        Key::Command('c') if !tx.text_focused() => copy(s),
        _ => return false,
    }
    true
}

pub(super) fn private_board(request: &mut Value) {
    if rune::is_headless() {
        request["pasteboard"] = json!(tools::shot_board().as_deref().unwrap_or(OFFSCREEN_BOARD));
    } else if line::development() {
        request["pasteboard"] = json!("shatter-words-dev");
    }
}

fn copy(s: &mut Window) {
    copy_part(s, None)
}

fn copy_part(s: &mut Window, code: Option<usize>) {
    let Some(w) = &s.words else { return };
    let Some(page) = w.read().filter(|_| w.current() && !w.pending) else { return };
    let selection = if let Some(i) = code {
        let Some(value) = items(page, "codes").get(i) else { return };
        field(value, "text").to_owned()
    } else {
        w.selection()
    };
    if selection.trim().is_empty() {
        return;
    }
    let id = field(page, "id");
    let mut ask_copy = if id.is_empty() {
        json!({"ask":"clipboard.write","text":selection})
    } else if code.is_some() || w.codes_only(page) {
        let codes = code.map_or_else(|| (1..=items(page, "codes").len()).collect::<Vec<_>>(), |i| vec![i + 1]);
        json!({"ask":"text.copy","id":id,"reading":page["reading"],"codes":codes})
    } else {
        let mut req = json!({"ask":"text.copy","id":id,"reading":page["reading"],"shape":page["copy"]["shape"]});
        if !w.picked.is_empty() {
            let mut lines = w.picked.iter().map(|&i| source_index(&page["copy"]["lines"][i]) + 1).collect::<Vec<_>>();
            lines.sort_unstable();
            req["lines"] = json!(lines);
        }
        req
    };
    private_board(&mut ask_copy);
    let ticket = w.ticket;
    s.run(
        move || ask(ask_copy),
        move |s, _| {
            if s.words.as_ref().is_some_and(|w| w.ticket == ticket && w.current()) {
                s.notice = "Copied".into();
            }
        },
    );
}

fn pick(s: &mut Window, index: usize) {
    if let Some(w) = &mut s.words {
        w.picked = vec![index];
        w.address = None;
    }
    copy(s);
}

fn geometry(p: &Value, width: f32, height: f32) -> (f32, f32, f32) {
    let w = p["w"].as_f64().unwrap_or(1.).max(1.) as f32;
    let h = p["h"].as_f64().unwrap_or(1.).max(1.) as f32;
    let scale = (width / w).min(height / h);
    ((width - w * scale) / 2., (height - h * scale) / 2., scale)
}

fn bounds(line: &Value, (left, top, scale): (f32, f32, f32)) -> [f32; 4] {
    let [x, y, w, h] = ["x", "y", "w", "h"].map(|key| line[key].as_f64().unwrap_or_default() as f32 * scale);
    [left + x, top + y, w, h]
}

fn drag(s: &mut Window, d: &Drag, tx: &mut Tx) {
    let Some(w) = &mut s.words else { return };
    let Some(page) = w.read().filter(|_| w.current() && !w.pending) else { return };
    if d.cancelled {
        w.picked.clear();
        return;
    }
    let span = geometry(page, d.w, d.h);
    let [left, right] = [d.start_x.min(d.x), d.start_x.max(d.x)];
    let [top, bottom] = [d.start_y.min(d.y), d.start_y.max(d.y)];
    let Some(lines) = page["copy"]["lines"].as_array() else { return };
    w.picked = lines
        .iter()
        .enumerate()
        .filter_map(|(i, piece)| {
            let line = page["lines"].get(source_index(piece))?;
            let [x, y, w, h] = bounds(line, span);
            (left <= x + w + 3. && right >= x - 3. && top <= y + h + 3. && bottom >= y - 3.).then_some(i)
        })
        .collect();
    w.address = None;
    tx.instant();
    if d.phase == Phase::Up && !w.picked.is_empty() {
        copy(s);
    }
}

fn edit(s: &mut Window, tx: &mut Tx, index: usize, position: usize) {
    let Some(w) = &mut s.words else { return };
    let Some(page) = w.read().filter(|page| w.current() && !w.pending && !field(page, "id").is_empty()) else { return };
    let Some(line) = page["lines"].get(index) else { return };
    let mut input = TextEdit::new(field(line, "text"));
    input.set_selection(0, input.text.len());
    w.correction = Some(Correction { line: index, input });
    w.picked = vec![position];
    w.address = None;
    tx.focus_when_shown("words-correction", true);
}

fn correct(s: &mut Window, tx: &mut Tx) {
    let Some(change) = s.words.as_ref().and_then(|w| w.correction.as_ref()) else { return };
    let (line, text) = (change.line, change.input.text.clone());
    change_line(s, tx, line, Some(text));
}

fn change_line(s: &mut Window, tx: &mut Tx, line: usize, text: Option<String>) {
    let Some(w) = &mut s.words else { return };
    let Some(page) = w.read().filter(|_| w.current() && !w.pending) else { return };
    let restoring = text.is_none();
    let request = json!({
        "ask":"text.correct","id":page["id"],"reading":page["reading"],"line":line + 1,"text":text,"restore":restoring,"shape":page["copy"]["shape"]
    });
    w.ticket = NEXT.fetch_add(1, Ordering::Relaxed);
    let ticket = w.ticket;
    w.address = None;
    w.pending = true;
    tx.focus_when_shown(format!("words-edit-{}", line + 1), true);
    s.request(request, move |s, result| {
        let Some(w) = s.words.as_mut().filter(|w| w.ticket == ticket) else { return };
        w.pending = false;
        match result {
            Ok(reply) => {
                if reply["changed"] == true
                    && let Some(page) = &mut w.page
                {
                    for key in ["reading", "lines", "text", "copy"] {
                        page[key] = reply[key].clone();
                    }
                    s.editor.read_words(page);
                    w.picked = items(&page["copy"], "lines").iter().position(|p| source_index(p) == line).into_iter().collect();
                }
                w.correction = None;
                if reply["changed"] == true {
                    s.notice = if restoring { "Reading restored".into() } else { "Correction saved".into() };
                }
            }
            Err(why) => s.fail(why),
        }
    });
}

fn address(s: &mut Window, action: &'static str, code: Option<&str>) {
    let Some(w) = &s.words else { return };
    if !w.current() || w.pending {
        return;
    }
    let value = code.map(str::to_owned).unwrap_or_else(|| w.selection());
    if value.trim().is_empty() {
        return;
    }
    let ticket = w.ticket;
    s.run(
        move || {
            let reply = ask(json!({"ask":"text.link","action":action,"text":value}))?;
            Ok(Address { action, value, url: field(&reply, "url").into() })
        },
        move |s, data| {
            if let Some(w) = s.words.as_mut().filter(|w| w.ticket == ticket && w.current() && w.qr.is_none()) {
                w.address = Some(data);
            }
        },
    );
}

fn open_address(s: &mut Window, _: &mut Tx) {
    let Some(w) = s.words.as_ref().filter(|w| w.current()) else { return };
    let (Some(address), Some(page)) = (&w.address, w.read()) else { return };
    if rune::is_headless() || !s.focused || driven() {
        return s.fail("Open the address from the Shatter window.".into());
    }
    let request = json!({
        "ask":"text.link","action":address.action,"text":address.value,"url":address.url,"front":true,
        "id":page["id"],"reading":page["reading"]
    });
    let ticket = w.ticket;
    s.run(
        move || ask(request),
        move |s, result| {
            if let Some(w) = s.words.as_mut().filter(|w| w.ticket == ticket) {
                if result["close"] == true {
                    s.words = None;
                } else {
                    w.address = None;
                }
            }
        },
    );
}

fn make_qr(value: &str, side: u32, copy: bool) -> Reply<Option<Pixels>> {
    let path = line::temporary("png");
    let result = (|| {
        ask(json!({"ask":"codes.make","text":value,"out":path,"size":side}))?;
        if copy {
            let mut request = json!({"ask":"clipboard.write","path":path});
            private_board(&mut request);
            ask(request)?;
            Ok(None)
        } else {
            let bytes = std::fs::read(&path).map_err(|_| "Could not read the QR code.")?;
            let (w, h, rgba) = rune::image::png_rgba_bytes_srgb(&bytes).ok_or("Could not read the QR code.")?;
            Ok(Some(Pixels::from_rgba(w, h, rgba)))
        }
    })();
    let _ = std::fs::remove_file(path);
    result
}

fn qr_preview(s: &mut Window, side: u32) {
    let Some(w) = &mut s.words else { return };
    if !w.current() {
        return;
    }
    let Some(q) = &mut w.qr else { return };
    if side > 0 {
        if side == q.side {
            return;
        }
        q.side = side;
        q.pixels = None;
    } else {
        q.value = q.edit.text.clone();
        q.pixels = None;
    }
    q.copied = false;
    q.serial = NEXT.fetch_add(1, Ordering::Relaxed);
    if q.value.trim().is_empty() || q.side == 0 {
        return;
    }
    let (value, side, ticket) = (q.value.clone(), q.side, w.ticket);
    let serial = q.serial;
    s.run(
        move || Ok(make_qr(&value, side, false)),
        move |s, result| {
            if let Some(q) = s.words.as_mut().filter(|w| w.ticket == ticket).and_then(|w| w.qr.as_mut()).filter(|q| q.serial == serial) {
                match result {
                    Ok(pixels) => q.pixels = pixels,
                    Err(why) => {
                        q.pixels = None;
                        s.fail(why);
                    }
                }
            }
        },
    );
}

fn qr_copy(s: &mut Window) {
    let Some(w) = s.words.as_ref().filter(|w| w.current()) else { return };
    let Some(q) = w.qr.as_ref().filter(|q| q.preview().is_some()) else { return };
    let (value, side, serial) = (q.value.clone(), q.side, q.serial);
    s.run(
        move || make_qr(&value, side, true),
        move |s, _| {
            if let Some(q) = s.words.as_mut().and_then(|w| w.qr.as_mut())
                && q.serial == serial
                && q.preview().is_some()
            {
                q.copied = true;
            }
        },
    );
}

fn qr_view(q: &Qr, k: Look) -> El {
    let current = q.preview();
    let input = rune::text_input(&q.edit, k.text(14., 400.))
        .color(k.ink)
        .min_h(50.)
        .wrap_anywhere()
        .no_focus_ring()
        .key("words-qr-text")
        .label("QR code text")
        .placeholder("QR code text", k.soft)
        .w_full()
        .spellcheck(false)
        .on_edit_opt(|s: &mut Window| {
            let q = s.words.as_mut()?.qr.as_mut()?;
            q.copied = false;
            Some(&mut q.edit)
        })
        .on_key_preview(|s: &mut Window, event, tx| {
            if event.key != Key::Enter || event.mods.shift {
                return false;
            }
            tx.blur();
            qr_preview(s, 0);
            true
        })
        .on_submit(|s, tx| {
            tx.blur();
            qr_preview(s, 0);
        });
    let mut preview = el()
        .key("words-qr-preview")
        .label(if current.is_some() { format!("QR code, {} × {}", q.side, q.side) } else { "QR preview".into() })
        .w_full()
        .grow(1.)
        .min_h(0.)
        .center()
        .fill(k.mat)
        .border(1., k.line)
        .radius(6.)
        .on_layout(|s: &mut Window, [_, _, w, h]| qr_preview(s, (w.min(h) - 24.).floor().clamp(64., 2048.) as u32));
    if let Some(pixels) = current {
        let side = q.side as f32;
        preview = preview.child(el().size(side, side).pixels_fit(pixels, SurfaceFit::Fit).a11y_hidden());
    }
    col()
        .w_full()
        .grow(1.)
        .min_h(0.)
        .gap(10.)
        .child(
            row()
                .gap(8.)
                .w_full()
                .center_y()
                .child(
                    scroll("words-qr-scroll")
                        .h(78. * k.scale)
                        .px(8.)
                        .py(6.)
                        .fill(k.mat)
                        .clip_rounded(6.)
                        .border(1., k.line)
                        .focus_within_ring(2., -2., k.focus)
                        .child(input),
                )
                .child(button(k, "words-qr-make", "Make code", true, |s, _| qr_preview(s, 0)).disabled(q.edit.text.trim().is_empty()))
                .child(
                    button(k, "words-qr-copy", if q.copied { "Copied" } else { "Copy QR" }, false, |s, _| qr_copy(s))
                        .help("Copy QR")
                        .disabled(current.is_none())
                        .opacity(if current.is_none() { 0.45 } else { 1. }),
                ),
        )
        .child(preview)
}

fn picture(w: &Words, page: &Value, k: Look, width: f32, height: f32) -> El {
    let fit = geometry(page, width, height);
    let mut canvas = el()
        .key("words-picture")
        .role(if w.address.is_some() { "group" } else { "image" })
        .label(format!("{} with recognized lines", w.name))
        .size(width, height)
        .fill(k.mat)
        .radius(6.)
        .border(1., k.line)
        .clip_rounded(6.)
        .on_drag(|s: &mut Window, d, tx| {
            if tx.button() == rune::PointerButton::Primary {
                drag(s, d, tx);
            }
        });
    let face = el().absolute(0., 0.).size(width, height).inert().a11y_hidden();
    if let Source::File(_, pixels) = &w.source
        && field(page, "id").is_empty()
    {
        canvas = canvas.child(face.pixels_fit(pixels, SurfaceFit::Fit));
    } else if let Some(cache) = &w.cache {
        let image = cache.file_scaled(field(page, "path"), width.max(height), 2.);
        canvas = canvas.child(face.pixels_fit(image.pixels(), SurfaceFit::Fit));
    }
    let readings = items(&page["copy"], "lines");
    let mut boxes = rune::Shape::new();
    let mut warnings = rune::Shape::new();
    for (i, piece) in readings.iter().enumerate() {
        let index = source_index(piece);
        let line = &page["lines"][index];
        for number in items(piece, "doubtful") {
            let word = &line["words"][number.as_u64().unwrap_or(1).saturating_sub(1) as usize];
            let [x, y, w, h] = bounds(word, fit);
            warnings = warnings.stroke([[x, y + h], [x + w, y + h]], 2., k.danger);
        }
        let [x, y, width, height] = bounds(line, fit);
        let picked = w.picked.binary_search(&i).is_ok();
        if readings.len() > 128 {
            if height < 4. && !picked {
                continue;
            }
            let (x, y, r, b) = (x - 1., y - 1., x + width + 1., y + height + 1.);
            boxes = boxes.rounded_rect([x, y, r - x, b - y], 3., k.focus.alpha(if picked { 0.26 } else { 0.07 })).stroke(
                [[x, y], [r, y], [r, b], [x, b], [x, y]],
                if picked { 2. } else { 1. },
                k.focus.alpha(if picked { 1. } else { 0.52 }),
            );
            continue;
        }
        canvas = canvas.child(
            el().key(format!("words-box-{}", index + 1))
                .absolute(x - 1., y - 1.)
                .size(width + 2., height + 2.)
                .radius(3.)
                .fill(k.focus.alpha(if picked { 0.26 } else { 0.07 }))
                .border(if picked { 2. } else { 1. }, k.focus.alpha(if picked { 1. } else { 0.52 }))
                .inert()
                .a11y_hidden(),
        );
    }
    if readings.len() > 128 {
        canvas = canvas.child(rune::canvas(boxes).absolute(0., 0.).size(width, height).inert().a11y_hidden());
    }
    canvas = canvas.child(rune::canvas(warnings).absolute(0., 0.).size(width, height).inert().a11y_hidden());
    if let Some(address) = &w.address {
        let panel_height = height.min(if address.url.len() as f32 * (8. * k.scale) < width - 40. { k.field_height() + 48. * k.scale } else { 119. });
        canvas = canvas.child(
            el().key("words-link-panel")
                .absolute(8., (height - panel_height - 8.).max(0.))
                .size(width - 16., panel_height)
                .child(address_view(address, k)),
        );
    }
    canvas
}

fn lines(w: &Words, page: &Value, k: Look) -> El {
    let mut list = scroll("words-lines").w_full().gap(1.).px(8.).pb(6.);
    let readings = items(page, "lines");
    let codes = items(page, "codes");
    if readings.is_empty() && codes.is_empty() {
        list = list.child(k.status("No words or codes found", 13.).py(10.));
    }
    let count = readings.len() + codes.len() + usize::from(!codes.is_empty());
    if count > 128 {
        let ticket = w.ticket;
        let height = k.field_height() + 1.;
        return list.child(
            col()
                .w_full()
                .key("words-rows")
                .growth(rune::GrowthSpec::default())
                .virtual_rows(
                    count,
                    height,
                    |_: &Window, i| format!("row-{i}").into(),
                    move |s: &Window, i| {
                        let Some(w) = s.words.as_ref().filter(|w| w.ticket == ticket) else { return el() };
                        let Some(page) = w.read() else { return el() };
                        col().h(height).w_full().child(transcript_row(w, page, k, i))
                    },
                )
                .virtual_overscan(0.25, 0.1),
        );
    }
    for i in 0..count {
        list = list.child(transcript_row(w, page, k, i));
    }
    list
}

fn transcript_row(w: &Words, page: &Value, k: Look, i: usize) -> El {
    let readings = items(page, "lines");
    if let Some(piece) = page["copy"]["lines"].get(i) {
        let index = source_index(piece);
        let line = &readings[index];
        if let Some(change) = w.correction.as_ref().filter(|change| change.line == index) {
            return correction_view(change, w.pending, k);
        }
        let text = field(piece, "text").trim_end_matches('\t');
        let code = page["copy"]["shape"] == "code";
        let indent = if code { field(piece, "prefix").trim_start_matches('\n') } else { "" };
        let display = if text.is_empty() { "Empty line".to_owned() } else { format!("{indent}{}", editor::caption(text)) };
        let check = !items(piece, "doubtful").is_empty();
        let label = if check { format!("Check reading, {display}") } else { display.clone() };
        let selected = w.picked.binary_search(&i).is_ok();
        let title = k.label(&display, if text.is_empty() { k.soft } else { k.ink }, 13., 400.).truncate().min_w(0.);
        let button = control(k, &format!("words-line-{}", index + 1), &label, move |s, _| pick(s, i))
            .help(format!("{display} · Shift and Up or Down extend selection"))
            .on_key(move |s: &mut Window, event, tx| {
                let Some(w) = &mut s.words else { return false };
                if !matches!(event.key, Key::Up | Key::Down) {
                    return false;
                }
                let count = w.read().map_or(0, |page| items(page, "lines").len());
                let to = if event.key == Key::Up { i.saturating_sub(1) } else { (i + 1).min(count.saturating_sub(1)) };
                if event.mods.shift {
                    let first = w.picked.first().copied().unwrap_or(i);
                    let last = w.picked.last().copied().unwrap_or(i);
                    let anchor = if first == i {
                        last
                    } else if last == i {
                        first
                    } else {
                        i
                    };
                    w.picked = (anchor.min(to)..=anchor.max(to)).collect();
                    w.address = None;
                }
                if let Some(page) = w.read() {
                    tx.focus_when_shown(format!("words-line-{}", source_index(&page["copy"]["lines"][to]) + 1), true);
                }
                true
            })
            .grow(1.)
            .min_w(0.)
            .justify_start()
            .px(8.)
            .fill(k.focus.alpha(if selected { 0.12 } else { 0. }))
            .a11y_selected(selected)
            .border(if selected { 1.5 } else { 0. }, k.focus)
            .child(if code { title.font(k.text(13., 400.).mono()) } else { title });
        let mut entry = row().gap(2.).w_full().center_y().child(button);
        if check {
            entry = entry.child(k.label("Check", k.danger, 11., 500.).key(format!("words-check-{}", index + 1)).px(4.));
        }
        if line["corrected"] == true {
            entry = entry.child(k.label("Corrected", k.soft, 11., 500.)).child(
                glyph(k, &format!("words-restore-{}", index + 1), &format!("Restore recognized line {}", index + 1), &icons::UNDO2, move |s, tx| {
                    change_line(s, tx, index, None)
                })
                .disabled(w.pending),
            );
        }
        if !field(page, "id").is_empty() {
            entry =
                entry.child(glyph(k, &format!("words-edit-{}", index + 1), &format!("Correct line {}", index + 1), &icons::PENLINE, move |s, tx| {
                    edit(s, tx, index, i)
                }));
        }
        return entry;
    }
    if i == readings.len() {
        return k.label("Codes", k.soft, 12., 600.).role("heading").px(8.).pt(6.);
    }
    let i = i - readings.len() - 1;
    if let Some(code) = items(page, "codes").get(i) {
        let url = field(code, "url").to_owned();
        let text = if url.is_empty() { field(code, "text") } else { &url };
        let content = if url.is_empty() {
            let display = if text.len() > 8192 { text.get(..text.floor_char_boundary(8192)).unwrap_or_default() } else { text };
            let label = k.label(display, k.ink, 13., 400.).px(8.).py(4.);
            if text.len() > 8192 || readings.len() + items(page, "codes").len() >= 128 { label.truncate() } else { label.wrap() }
        } else {
            control(k, &format!("words-code-{}", i + 1), text, {
                let url = url.clone();
                move |s, _| address(s, "code", Some(&url))
            })
            .min_h(k.field_height())
            .justify_start()
            .px(8.)
            .help(text.to_owned())
            .child(k.label(text, k.focus, 13., 500.).truncate().min_w(0.))
        };
        let ticket = w.ticket;
        let action = glyph(k, &format!("words-copy-code-{}", i + 1), &format!("Copy code {}", i + 1), &icons::COPY, move |s, _| {
            if s.words.as_ref().is_some_and(|w| w.ticket == ticket) {
                copy_part(s, Some(i));
            }
        });
        if !field(code, "text").trim().is_empty() {
            return row().gap(2.).w_full().center_y().child(content.grow(1.).min_w(0.)).child(action);
        }
        return content;
    }
    el()
}

fn correction_view(change: &Correction, pending: bool, k: Look) -> El {
    let input = k
        .input(&change.input, 14.)
        .key("words-correction")
        .label("Correct line")
        .on_key_preview(|s: &mut Window, event, tx| event.key == Key::Escape && key(s, event, tx))
        .spellcheck(false)
        .w_full()
        .on_edit_opt(|s: &mut Window| s.words.as_mut()?.correction.as_mut().map(|c| &mut c.input))
        .on_submit(correct);
    row()
        .w_full()
        .center_y()
        .gap(8.)
        .child(row().grow(1.).min_w(0.).h(k.field_height()).px(8.).center_y().fill(k.mat).radius(6.).border(1., k.line).child(input))
        .child(button(k, "words-save", "Save", true, correct).disabled(pending))
        .child(button(k, "words-cancel", "Cancel", false, |s, tx| {
            if let Some(c) = s.words.as_mut().and_then(|w| w.correction.take()) {
                tx.focus_when_shown(format!("words-edit-{}", c.line + 1), true);
            }
        }))
}

fn address_view(address: &Address, k: Look) -> El {
    let action = match address.action {
        "search" => "Open search",
        "translate" => "Open translation",
        _ => "Open link",
    };
    let url = k.label(&address.url, k.ink, 13., 400.).wrap().min_w(0.).key("words-address").label(address.url.clone());
    col()
        .w_full()
        .h_full()
        .gap(8.)
        .px(10.)
        .py(8.)
        .fill(k.page)
        .radius(6.)
        .border(1., k.line)
        .child(scroll("words-address-scroll").min_h(24.).child(url))
        .child(row().gap(8.).child(button(k, "words-open-link", action, true, open_address)).child(button(
            k,
            "words-cancel-link",
            "Cancel",
            false,
            |s, _| {
                if let Some(w) = &mut s.words {
                    w.address = None;
                }
            },
        )))
}

pub fn view(_s: &Window, w: &Words, k: Look, width: f32, height: f32) -> El {
    let mut actions = row().center_y().gap(6.);
    let current = w.current();
    if current && w.qr.is_none() {
        if let Some(page) = w.read() {
            let empty = w.selection().trim().is_empty();
            actions = actions.child(
                button(k, "words-copy", if !w.picked.is_empty() { "Copy selection" } else { "Copy all" }, false, |s, _| copy(s))
                    .min_w(114. * k.scale)
                    .disabled(empty)
                    .opacity(if empty { 0.45 } else { 1. }),
            );
            for (key, action, label) in [("can_search", "search", "Search"), ("can_translate", "translate", "Translate")] {
                if page[key] == true {
                    actions =
                        actions.child(button(k, &format!("words-{action}"), label, false, move |s, _| address(s, action, None)).disabled(empty));
                }
            }
        }
        actions = actions.child(button(k, "words-qr", "Make QR code", false, |s, tx| {
            if let Some(w) = s.words.as_mut().filter(|w| w.current() && !w.pending) {
                w.address = None;
                w.correction = None;
                let value = w.selection();
                let generate = w.read().is_some_and(|page| w.codes_only(page));
                w.qr = Some(Qr { edit: TextEdit::new(value.clone()), value: if generate { value } else { String::new() }, ..Qr::default() });
                tx.focus_when_shown("words-qr-text", true);
            }
        }));
    } else if current {
        actions = actions.child(button(k, "words-back", "Back to words", false, |s, tx| {
            tx.focus_when_shown("words-qr", true);
            if let Some(w) = &mut s.words {
                w.qr = None;
            }
        }));
    }
    let heading = if current && w.qr.is_some() { "QR code" } else { "Words" };
    let title = row()
        .grow(1.)
        .min_w(0.)
        .center_y()
        .gap(10.)
        .child(glyph(k, "words-close", "Close Words", &icons::X, close))
        .child(k.label(heading, k.ink, 17., 600.).role("heading"))
        .child(k.label(&w.name, k.soft, 13., 400.).truncate().min_w(0.).help(w.name.clone()));
    let panel = col().key("words").w_full().min_h(0.).grow(1.).px(24.).pb(20.).gap(10.).child(
        (if k.scale > 1.2 && width < 650. * k.scale { col() } else { row().center_y() })
            .key("words-toolbar")
            .w_full()
            .gap(8.)
            .child(title)
            .child(actions),
    );
    if current && let Some(q) = &w.qr {
        return panel.child(qr_view(q, k));
    }
    let Some(page) = w.read().filter(|_| current) else {
        let status = if w.pending {
            "Reading picture…"
        } else if w.expired || w.page.is_some() {
            "The picture or reading changed"
        } else {
            "Could not read the picture"
        };
        let mut waiting = col().grow(1.).w_full().center().gap(12.).child(k.status(status, 14.));
        if !w.pending {
            waiting = waiting.child(button(k, "words-reload", "Read again", false, |s, _| read(s, "auto")));
        }
        return panel.child(waiting);
    };
    let stacked = width < 900. || k.scale > 1.35;
    let usable_width = (width - 48.).max(200.);
    let side = (usable_width * 0.37).clamp(300., 440.);
    let height = (height - 87. - k.field_height()).max(150.);
    let mut list = col().key("words-transcript").fill(k.page).border(1., k.line).radius(6.).min_h(0.);
    if !items(page, "lines").is_empty() {
        let mut choices =
            row().w_full().center_y().px(10.).py(8.).gap(4.).child(k.label("Copy as", k.soft, 12., 500.).role("heading").grow(1.).pl(6.));
        for (shape, name) in [("text", "Text"), ("code", "Code"), ("table", "Table")] {
            let active = page["copy"]["shape"] == shape;
            let suggested = page["copy"]["suggested"] == shape;
            let label = if suggested { format!("{name}, suggested") } else { name.to_owned() };
            let key = format!("words-shape-{shape}");
            choices = choices.child(
                control(k, &key, &label, move |s, tx| {
                    if !active && s.words.as_ref().is_some_and(|w| w.current() && !w.pending && w.correction.is_none()) {
                        tx.focus_when_shown(format!("words-shape-{shape}"), true);
                        read(s, shape);
                    }
                })
                .help(label)
                .a11y_selected(active)
                .disabled(w.pending || w.correction.is_some())
                .px(9.)
                .fill(if active { k.ink } else { k.mat })
                .child(k.label(name, if active { k.page } else { k.ink }, 12., 500.).a11y_hidden()),
            );
        }
        list = list.child(choices);
    }
    list = list.child(lines(w, page, k));
    if stacked {
        let picture_height = (height * 0.55).max(100.);
        panel.child(col().w_full().grow(1.).min_h(0.).gap(10.).child(picture(w, page, k, usable_width, picture_height)).child(list.w_full().grow(1.)))
    } else {
        list = list.w(side).h(height);
        panel.child(row().w_full().min_h(0.).gap(12.).child(picture(w, page, k, usable_width - side - 12., height)).child(list))
    }
}
