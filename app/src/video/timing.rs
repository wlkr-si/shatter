use super::*;
use crate::icons::{MINUS, PLUS};
use crate::ui::{control, glyph};

#[derive(Clone, Copy, PartialEq)]
pub(super) enum Time {
    Head,
    Start,
    End,
    OriginalStart,
    OriginalEnd,
    Edit,
}

impl Time {
    fn key(self) -> &'static str {
        match self {
            Self::Head => "playhead-value",
            Self::Start => "start-value",
            Self::End => "end-value",
            Self::OriginalStart => "original-start",
            Self::OriginalEnd => "original-end",
            Self::Edit => "go-to-edit",
        }
    }
    fn label(self) -> &'static str {
        match self {
            Self::Head => "Playhead",
            Self::Start => "Selection start",
            Self::End => "Selection end",
            Self::OriginalStart => "Original start",
            Self::OriginalEnd => "Original end",
            Self::Edit => "Go to edit",
        }
    }
}

fn seconds(raw: &str) -> Option<f64> {
    let raw = raw.trim();
    let parts = raw.strip_suffix('s').unwrap_or(raw).trim().split(':');
    let mut total: f64 = 0.;
    for (count, part) in parts.enumerate() {
        let value = part.trim().replace(',', ".").parse::<f64>().ok()?;
        if !value.is_finite() || value < 0. || count >= 3 || (count > 0 && value >= 60.) || total.fract() != 0. {
            return None;
        }
        total = total * 60. + value;
    }
    Some(total)
}

fn submit(s: &mut Window, tx: &mut Tx) {
    let Some(v) = s.movie.as_mut() else { return };
    let Some((key, edit)) = &v.input else { return };
    let key = *key;
    let raw = edit.text.trim();
    if key == Time::Edit {
        let id = format!("m{}", raw.trim_start_matches('m'));
        if !v.marks().iter().any(|m| m["id"] == id) {
            return s.movie_warning("Enter an edit number from the list.".into());
        }
        v.input = None;
        v.selected.clear();
        tx.focus_when_shown(format!("movie-edit-{id}"), true);
        v.message = None;
        return timeline::select(s, &id, tx);
    }
    let Some(t) = seconds(raw) else { return s.movie_warning("Enter seconds or hours:minutes:seconds.".into()) };
    let original = matches!(key, Time::OriginalStart | Time::OriginalEnd);
    let limit = if original { v.state["duration"].as_f64().unwrap_or_default() } else { v.length };
    let t = if t > 0. && t == (limit * 100.).round() / 100. { limit } else { t };
    if t > limit || (key == Time::Start && t > v.to - v.step + 1e-8) || (key == Time::End && t < v.from + v.step - 1e-8) {
        return s.movie_warning(format!("Choose a time within {limit:.2} s and keep at least one frame."));
    }
    v.input = None;
    v.message = None;
    tx.focus_when_shown(key.key(), true);
    match key {
        Time::Head => v.seek(t),
        Time::Start | Time::End => s.change_range(false, |v| v.set_end(key == Time::Start, t)),
        Time::OriginalStart | Time::OriginalEnd => {
            let name = if key == Time::OriginalStart { "from" } else { "to" };
            let id = v.selected.clone();
            s.movie_request(json!({"action":"set","mark_id":id,"mark":{(name):t}}))
        }
        Time::Edit => {}
    }
}

pub(super) fn clock(v: &Movie, k: Look, key: Time, t: f64) -> El {
    let jump = key == Time::Edit;
    let text = if jump { format!("{}", v.marks().len()) } else { format!("{t:.2}") };
    let width = if jump {
        52.
    } else if v.length.max(v.state["duration"].as_f64().unwrap_or(0.)) >= 1000. {
        78.
    } else {
        60.
    } * k.scale;
    let title = format!("{} {text}{}", key.label(), if jump { "" } else { " s" });
    if let Some((active, edit)) = &v.input
        && *active == key
    {
        return k
            .input(edit, 12.)
            .key("video-number")
            .label(key.label())
            .spellcheck(false)
            .align(rune::Align::Center)
            .w(width)
            .h(k.field_height() - 4.)
            .fill(k.mat)
            .on_edit_opt(move |s: &mut Window| s.movie.as_mut()?.input.as_mut().filter(|(a, _)| *a == key).map(|(_, i)| i))
            .on_focus_change(move |s: &mut Window, on, _| {
                if !on
                    && let Some(v) = &mut s.movie
                    && v.input.as_ref().is_some_and(|(a, _)| *a == key)
                {
                    v.input = None
                }
            })
            .on_submit(submit);
    }
    control(k, key.key(), &title, move |s, tx| {
        if let Some(v) = &mut s.movie {
            v.message = None;
            v.player.pause();
            let mut edit = TextEdit::new(&if jump { String::new() } else { format!("{t:.2}") });
            edit.set_selection(0, edit.text.len());
            v.input = Some((key, edit));
            tx.focus_when_shown("video-number", true)
        }
    })
    .help(title)
    .w(width)
    .h(k.field_height() - 4.)
    .fill(k.mat)
    .border(1., k.line)
    .child(k.label(&text, k.ink, 12., 500.).font(k.text(12., 500.).mono()).a11y_hidden())
}

pub(super) fn samples(source: MediaSource, left: f64, span: f64, wake: &Option<rune::Waker>) -> Thumbnails {
    let mut request = Thumbnails::request(source).times((0..12).map(move |i| left + span * (i as f64 + 0.5) / 12.)).max_size(180);
    if let Some(w) = wake {
        request = request.waker(w.clone())
    }
    request.start()
}

impl Movie {
    fn min_span(&self) -> f64 {
        (self.step * 4.).min(self.length)
    }
    fn viewport(&mut self, left: f64, span: f64) {
        let left = left.clamp(0., self.length - span);
        if left == self.left && self.span == span {
            return;
        }
        self.left = left;
        self.span = span;
        self.frames = 0;
        self.strip = samples(MediaSource::File(self.path.clone().into()), left, span, &self.wake);
    }
    fn zoom(&mut self, factor: f64) {
        let span = (self.span * factor).clamp(self.min_span(), self.length);
        self.viewport(self.at - span / 2., span)
    }
    pub(super) fn reveal(&mut self, time: f64) {
        if time < self.left || time > self.left + self.span {
            self.viewport(time - self.span / 2., self.span)
        }
    }
    pub(super) fn position(&self, time: f64, w: f32) -> f32 {
        ((time - self.left) / self.span) as f32 * w
    }
}

pub(super) fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(v) = &mut s.movie else { return false };
    match &e.key {
        Key::Escape if v.input.is_some() => {
            if let Some((key, _)) = v.input.take() {
                tx.focus_when_shown(key.key(), true);
            }
            v.message = None
        }
        Key::Text(t) if t == "[" || t == "]" => {
            let start = t == "[";
            v.seek(if start { v.from } else { v.to - v.step });
            tx.focus(if start { "trim-start" } else { "trim-end" }, true)
        }
        Key::Text(t) if t == "+" || t == "=" => v.zoom(0.5),
        Key::Text(t) if t == "-" => v.zoom(2.),
        Key::Text(t) if t == "0" => v.zoom(f64::INFINITY),
        Key::PageUp => v.seek(v.at - v.span * 0.8),
        Key::PageDown => v.seek(v.at + v.span * 0.8),
        Key::Left | Key::Right => {
            let delta = if e.key == Key::Left { -1. } else { 1. };
            match tx.focused() {
                Some("trim-start") => s.change_range(false, |v| v.set_end(true, v.from + v.step * delta)),
                Some("trim-end") => s.change_range(false, |v| v.set_end(false, v.to + v.step * delta)),
                Some("player-volume") => v.set_volume(v.volume + delta as f32 * 0.05),
                _ => return false,
            }
        }
        _ => return false,
    }
    true
}

pub(super) fn zoom_controls(v: &Movie, k: Look) -> El {
    let less = v.span >= v.length;
    let more = v.span <= v.min_span();
    let factor = v.length / v.span;
    let label = if factor.fract() == 0. || factor >= 100. { format!("{factor:.0}×") } else { format!("{factor:.1}×") };
    let reset = control(k, "timeline-fit", &format!("Fit timeline, {label}"), |s, _| {
        if let Some(v) = &mut s.movie {
            v.zoom(f64::INFINITY)
        }
    })
    .help("Fit timeline · 0")
    .a11y_value(label.clone())
    .w(58. * k.scale)
    .child(k.label(&label, k.ink, 12., 500.).font(k.text(12., 500.).mono()));
    row()
        .center_y()
        .child(
            glyph(k, "timeline-out", "Zoom out of timeline · −", &MINUS, |s, _| {
                if let Some(v) = &mut s.movie {
                    v.zoom(2.)
                }
            })
            .disabled(less)
            .opacity(if less { 0.4 } else { 1. }),
        )
        .child(reset)
        .child(
            glyph(k, "timeline-in", "Zoom into timeline · +", &PLUS, |s, _| {
                if let Some(v) = &mut s.movie {
                    v.zoom(0.5)
                }
            })
            .disabled(more)
            .opacity(if more { 0.4 } else { 1. }),
        )
}

pub(super) const GRIP: f32 = 24.;

pub(super) fn track(v: &Movie, k: Look, width: f32) -> El {
    let w = (width - 2. * GRIP).max(1.);
    let left = v.left;
    let span = v.span;
    let time = move |x: f32| left + span * (x as f64 / w as f64).clamp(0., 1.);
    let x = |t: f64| v.position(t, w).clamp(0., w);
    let a = x(v.from);
    let b = x(v.to);
    let mut strip = row().key("filmstrip").a11y_hidden().size(w, 48.).clip_rounded(4.).fill(k.mat);
    if !v.updating {
        for thumb in v.strip.frames() {
            let tile = el().size(w / 12., 48.);
            strip = strip.child(if thumb.is_ready() { tile.pixels_fit(thumb.pixels(), SurfaceFit::Fill) } else { tile })
        }
    }
    let slider = |key: &str, name: &str, value: f64, min: f64, max: f64| {
        el().key(key.to_owned())
            .label(name.to_owned())
            .role("slider")
            .focusable(true)
            .focus_ring(2., 1., k.focus)
            .hover(k.ink.alpha(0.1))
            .press(k.ink.alpha(0.2))
            .range_value(value, min, max)
            .range_step(v.step)
            .a11y_value(format!("{value:.2} s"))
    };
    let mut bar = el()
        .key("timeline")
        .size(width, 56.)
        .child(strip.absolute(GRIP, 4.))
        .child(el().size(a, 48.).absolute(GRIP, 4.).fill(k.page.alpha(0.75)))
        .child(el().size(w - b, 48.).absolute(GRIP + b, 4.).fill(k.page.alpha(0.75)))
        .child(el().size((b - a).max(1.), 52.).absolute(GRIP + a, 2.).border(2., k.focus).radius(2.))
        .child(
            slider("scrub", "Playhead", v.at, 0., v.length - v.step)
                .size(w, 56.)
                .absolute(GRIP, 0.)
                .on_step(|s: &mut Window, n, _| {
                    if let Some(v) = &mut s.movie {
                        v.seek(v.at + v.step * n as f64)
                    }
                })
                .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
                    tx.instant();
                    if let Some(v) = &mut s.movie {
                        if d.phase == Phase::Down {
                            v.drag_origin = Some(v.at)
                        }
                        v.seek(if d.cancelled() { v.drag_origin.unwrap_or(v.at) } else { time(d.x) });
                        if d.phase == Phase::Up {
                            v.drag_origin = None;
                        }
                    }
                }),
        );
    for (start, key, name, value, pos) in [(true, "trim-start", "Start", v.from, a), (false, "trim-end", "End", v.to, b)] {
        let visible = value >= left && value <= left + span;
        let min = if start { 0. } else { (v.from + v.step).min(v.length) };
        let max = if start { (v.to - v.step).max(0.) } else { v.length };
        let handle = slider(key, name, value, min, max)
            .help(if start { "Selection start · [" } else { "Selection end · ]" })
            .on_step(move |s: &mut Window, n, _| s.change_range(false, |v| v.set_end(start, value + v.step * n as f64)))
            .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
                tx.instant();
                s.change_range(d.phase != Phase::Up, |v| {
                    if d.phase == Phase::Down {
                        v.drag_origin = visible.then_some(value)
                    }
                    let Some(origin) = v.drag_origin else {
                        if d.phase == Phase::Up && !d.cancelled() {
                            v.seek(if start { v.from } else { v.to - v.step })
                        }
                        return;
                    };
                    if d.phase == Phase::Up {
                        v.drag_origin = None;
                    }
                    let t = if d.cancelled() { origin } else { (origin + span * (d.dx as f64 / w as f64)).clamp(left, left + span) };
                    v.set_end(start, t);
                })
            })
            .size(GRIP, 56.)
            .absolute(if start { pos } else { pos + GRIP }, 0.)
            .radius(5.)
            .fill(if visible { k.focus } else { k.mat })
            .center()
            .child(if visible {
                el().size(2., 19.).radius(1.).fill(k.page)
            } else {
                rune::icon(if value < left { &icons::CHEVRONLEFT } else { &icons::CHEVRONRIGHT }, 16.).color(k.ink)
            });
        bar = bar.child(handle);
    }
    let head = GRIP + x(v.at);
    bar.child(el().size(3., 56.).absolute(head - 1.5, 0.).fill(rune::Color::WHITE).border(1., rune::Color::BLACK).inert())
        .child(el().size(9., 6.).radius(2.).absolute(head - 4.5, 0.).fill(rune::Color::WHITE).border(1., rune::Color::BLACK).inert())
}
