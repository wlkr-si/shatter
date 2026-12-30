mod choose;
use super::*;

#[derive(Clone, PartialEq)]
struct Plan {
    pictures: Vec<Picture>,
    mode: &'static str,
    delay_ms: u64,
}

struct Order {
    pictures: Vec<Picture>,
    frame: usize,
}

struct Gap {
    at: usize,
    choices: Vec<Picture>,
    checking: Option<Arc<line::Pending>>,
    matched: bool,
}

impl Gap {
    fn from_reply(l: &Library, plan: &Plan, reply: &Value) -> Option<Self> {
        let pair = reply["failed_pairs"].get(0)?;
        let at = pair[0].as_u64()? as usize;
        if at == 0 || at >= plan.pictures.len() || pair[1].as_u64()? != (at + 1) as u64 {
            return None;
        }
        let everywhere = l.index(&plan.pictures[at - 1].id).is_none() || l.index(&plan.pictures[at].id).is_none();
        let before = choose::position(l, &plan.pictures[at - 1].id, everywhere)?;
        let after = choose::position(l, &plan.pictures[at].id, everywhere)?;
        let frame = choose::item(l, &plan.pictures[at - 1].id)?;
        let mut choices = Vec::new();
        if plan.pictures.len() < 128 {
            for (i, item) in choose::options(l, plan, everywhere) {
                if !item.edited && !frame.edited && (item.meta["w"] != frame.meta["w"] || item.meta["h"] != frame.meta["h"]) {
                    continue;
                }
                choices.push((i.abs_diff(before) + i.abs_diff(after), choose::source(item)));
            }
            choices.sort_by_key(|(distance, _)| *distance);
        }
        Some(Self { at, choices: choices.into_iter().map(|(_, picture)| picture).collect(), checking: None, matched: false })
    }
}

pub(super) struct Join {
    plan: Plan,
    undo: Vec<Order>,
    redo: Vec<Order>,
    gap: Option<Gap>,
    choosing: Option<choose::Picker>,
    catalogue: Option<choose::Catalogue>,
    active: Option<Arc<Plan>>,
    pending: Option<Arc<line::Pending>>,
    preview: Option<Reply<Value>>,
    applying: bool,
    viewport: [f32; 2],
    images: RefCell<Vec<Image>>,
    frame: usize,
    next_frame: Option<Instant>,
}

impl Join {
    fn remember(&mut self) {
        if self.undo.len() == 64 {
            self.undo.remove(0);
        }
        self.undo.push(Order { pictures: self.plan.pictures.clone(), frame: self.frame });
        self.redo.clear();
        self.next_frame = None;
    }

    fn state(&self) -> String {
        let mut value = json!({
            "mode": self.plan.mode,
            "ids": self.plan.pictures.iter().map(|p| &p.id).collect::<Vec<_>>(),
            "ready": !self.applying && matches!(self.preview, Some(Ok(_))),
            "undo": !self.undo.is_empty(),
            "redo": !self.redo.is_empty(),
        });
        value["frame"] = json!(self.frame + 1);
        if let Some(picker) = &self.choosing {
            value["ready"] = json!(false);
            value["picker"] = picker.state();
        }
        if self.plan.mode == "gif" {
            value["delay_ms"] = json!(self.plan.delay_ms);
            value["playing"] = json!(self.next_frame.is_some());
        }
        if let Some(Err(why)) = &self.preview {
            value["problem"] = json!(why);
        }
        value.to_string()
    }

    pub(super) fn ready(&self) -> bool {
        self.images.borrow().iter().all(|image| image.is_ready() || image.error().is_some())
    }

    fn timing(&self) -> Option<Duration> {
        if self.plan.mode != "gif" || self.applying || self.choosing.is_some() {
            return None;
        }
        let delay = self.preview.as_ref()?.as_ref().ok()?["delay_ms"].as_u64()?;
        (delay > 0).then_some(Duration::from_millis(delay))
    }

    fn show_frame(&mut self, at: usize, tx: &mut Tx) {
        self.frame = at;
        tx.scroll_into_view(format!("join-rows/{}", self.plan.pictures[at].id));
        tx.instant();
    }

    pub(super) fn poll(&mut self, tx: &mut Tx) -> bool {
        let Some(next) = self.next_frame else { return false };
        let Some(delay) = self.timing() else { return false };
        let now = Instant::now();
        if now < next {
            tx.wake_after(next - now);
            return false;
        }
        let elapsed = now - next;
        let step = elapsed.as_millis() / delay.as_millis() + 1;
        let due = next + delay * step as u32;
        self.next_frame = Some(due);
        tx.wake_after(due.saturating_duration_since(now));
        self.show_frame((self.frame + step as usize) % self.plan.pictures.len(), tx);
        true
    }
}

pub(super) fn open(s: &mut Window, tx: &mut Tx) {
    let l = &mut s.library;
    if !(2..=128).contains(&l.pick_order.len()) {
        return s.fail("Choose 2 to 128 pictures.".into());
    }
    let Some(pictures) = l.picked_pictures() else { return s.fail(SELECTION_CHANGED.into()) };
    l.join = Some(Join {
        plan: Plan { pictures, mode: "vertical", delay_ms: 800 },
        undo: Vec::new(),
        redo: Vec::new(),
        gap: None,
        choosing: None,
        catalogue: None,
        active: None,
        pending: None,
        preview: None,
        applying: false,
        viewport: [0.; 2],
        images: RefCell::default(),
        frame: 0,
        next_frame: None,
    });
    tx.focus_when_shown("join-vertical", true);
    request(s, true);
}

fn request(s: &mut Window, dry: bool) {
    let Some(j) = &mut s.library.join else { return };
    if j.applying || !dry && (j.choosing.is_some() || !matches!(j.preview, Some(Ok(_)))) {
        return;
    }
    if dry {
        j.preview = None;
        j.gap = None;
        j.pending = None;
    } else {
        j.next_frame = None;
    }
    if j.active.is_some() {
        return;
    }
    let plan = Arc::new(j.plan.clone());
    let pending = dry.then(|| Arc::downgrade(j.pending.insert(Arc::default())));
    j.active = Some(plan.clone());
    j.applying = !dry;
    let ids: Vec<_> = plan.pictures.iter().map(|p| &p.id).collect();
    let versions: Vec<_> = plan.pictures.iter().map(|p| &p.version).collect();
    let mut payload = json!({"ask":"history.join","mode":plan.mode,"ids":ids,"if_unchanged":versions,"dry":dry});
    if plan.mode == "gif" {
        payload["delay_ms"] = json!(plan.delay_ms);
    } else if dry && plan.mode == "stitch" {
        payload["dry"] = json!(false);
        payload["preview"] = json!(true);
    }
    s.notice.clear();
    s.error = false;
    s.dispatch(
        move || line::response_while(payload, pending.as_ref()),
        move |s, result| {
            let l = &mut s.library;
            let gap = result
                .as_ref()
                .ok()
                .filter(|reply| plan.mode == "stitch" && reply["error"].is_string())
                .and_then(|reply| Gap::from_reply(l, &plan, reply));
            let Some(j) = l.join.as_mut().filter(|j| j.active.as_ref().is_some_and(|active| Arc::ptr_eq(active, &plan))) else { return };
            j.active = None;
            j.applying = false;
            if dry && j.pending.take().is_none() || j.plan != *plan {
                return request(s, true);
            }
            match result.and_then(line::checked) {
                Err(why) => {
                    j.next_frame = None;
                    j.gap = gap;
                    j.preview = Some(Err(why));
                    if !dry {
                        s.failed_at("join-error");
                    }
                    find_match(s);
                }
                Ok(reply) if dry => {
                    j.preview = Some(Ok(reply));
                    if j.next_frame.is_some() {
                        j.next_frame = j.timing().map(|delay| Instant::now() + delay);
                    }
                }
                Ok(reply) => {
                    let warning = field(&reply, "warning");
                    let done = if plan.mode == "gif" { "GIF created" } else { "Joined" };
                    if warning.is_empty() {
                        l.confirm(&mut s.notice, done.into());
                    } else {
                        s.notice = format!("{done}. {warning}");
                    }
                    l.join = None;
                    l.anchor = field(&reply, "id").to_owned();
                    l.select_in_order(vec![l.anchor.clone()]);
                    l.selected = Some(reply);
                    l.details = false;
                    l.keep_visible();
                    s.search();
                }
            }
        },
    )
}

fn find_match(s: &mut Window) {
    let Some(j) = s.library.join.as_mut() else { return };
    let Some(gap) = j.gap.as_mut().filter(|gap| !gap.choices.is_empty()) else { return };
    let before = j.plan.pictures[gap.at - 1].clone();
    let after = j.plan.pictures[gap.at].clone();
    let candidates: Vec<_> = gap.choices.iter().take(24).cloned().collect();
    let pending = gap.checking.insert(Arc::default());
    let ticket = Arc::downgrade(pending);
    let check = ticket.clone();
    s.dispatch(
        move || {
            let limit = Instant::now() + Duration::from_millis(900);
            let end = line::deadline().map_or(limit, |deadline| limit.min(deadline));
            line::with_deadline(Some(end), || {
                for (i, candidate) in candidates.iter().enumerate() {
                    if check.strong_count() == 0 || Instant::now() >= end {
                        break;
                    }
                    let reply = line::response_while(
                        json!({
                            "ask":"history.join", "mode":"stitch", "dry":true,
                            "ids":[before.id, candidate.id, after.id],
                            "if_unchanged":[before.version, candidate.version, after.version]
                        }),
                        Some(&check),
                    )
                    .ok()?;
                    if reply["stitch"]["middle_matches"] == true {
                        return Some(i);
                    }
                }
                None
            })
        },
        move |s, index| {
            let Some(token) = ticket.upgrade() else { return };
            let Some(gap) = s.library.join.as_mut().and_then(|j| j.gap.as_mut()) else { return };
            if !gap.checking.as_ref().is_some_and(|check| Arc::ptr_eq(&token, check)) {
                return;
            }
            gap.checking = None;
            if let Some(i) = index {
                gap.choices[..=i].rotate_right(1);
                gap.matched = true;
            }
        },
    )
}

fn cancel(s: &mut Window, tx: &mut Tx) {
    if s.library.join.as_ref().is_some_and(|j| !j.applying) {
        s.library.join = None;
        s.library.restore_scroll(tx);
        tx.focus_when_shown("join", true);
    }
}

fn play(s: &mut Window, tx: &mut Tx) {
    let Some(j) = &mut s.library.join else { return };
    if j.next_frame.take().is_none()
        && let Some(delay) = j.timing()
    {
        j.next_frame = Some(Instant::now() + delay);
        tx.wake_after(delay);
    }
    tx.instant();
}

fn step(s: &mut Window, tx: &mut Tx, next: bool) {
    let Some(j) = s.library.join.as_mut().filter(|j| j.timing().is_some()) else { return };
    j.next_frame = None;
    let n = j.plan.pictures.len();
    j.show_frame((j.frame + if next { 1 } else { n - 1 }) % n, tx);
}

pub(super) fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    if s.library.join.as_ref().is_some_and(|j| j.choosing.is_some()) {
        return choose::key(s, event, tx);
    }
    if event.key == Key::Escape {
        cancel(s, tx);
        return true;
    }
    if event.mods.alt || event.mods.ctrl || tx.text_focused() {
        return false;
    }
    if event.key == Key::Command('z') {
        if !tx.key_repeat() {
            restore_order(s, tx, event.mods.shift);
        }
        return true;
    }
    if event.mods.cmd {
        return false;
    }
    if matches!(&event.key, Key::Text(t) if t == "r") {
        if !tx.key_repeat() {
            choose::open(s, tx, false);
        }
        return true;
    }
    if matches!(event.key, Key::Up | Key::Down | Key::Home | Key::End) {
        let Some(j) = s.library.join.as_mut().filter(|j| !j.applying) else { return false };
        let last = j.plan.pictures.len() - 1;
        let at = match event.key {
            Key::Up => j.frame.saturating_sub(1),
            Key::Down => (j.frame + 1).min(last),
            Key::Home => 0,
            _ => last,
        };
        j.next_frame = None;
        j.show_frame(at, tx);
        tx.focus_when_shown(format!("join-frame-{}", j.plan.pictures[at].id), true);
        return true;
    }
    let Some(j) = s.library.join.as_ref().filter(|j| j.timing().is_some()) else { return false };
    match &event.key {
        Key::Backspace | Key::Delete => {
            if !tx.key_repeat() && j.plan.pictures.len() > 2 {
                let id = j.plan.pictures[j.frame].id.clone();
                remove(s, tx, &id);
            }
            return true;
        }
        Key::Left | Key::Right => step(s, tx, event.key == Key::Right),
        Key::Text(t) if t == " " => {
            if !tx.key_repeat() {
                play(s, tx);
            }
        }
        _ => return false,
    }
    tx.focus_when_shown("join-play", true);
    true
}

fn preview_key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    if !matches!(&event.key, Key::Text(t) if t == " ") || event.mods.cmd || event.mods.alt || event.mods.ctrl {
        return false;
    }
    if !s.library.join.as_ref().is_some_and(|j| j.plan.mode == "gif") || tx.text_focused() {
        return false;
    }
    if tx.focused().is_some_and(|id| matches!(id, "join-apply" | "join-cancel")) {
        return false;
    }
    key(s, event, tx);
    true
}

fn restore_order(s: &mut Window, tx: &mut Tx, redo: bool) {
    let Some(j) = s.library.join.as_mut().filter(|j| !j.applying) else { return };
    let (from, to) = if redo { (&mut j.redo, &mut j.undo) } else { (&mut j.undo, &mut j.redo) };
    let Some(mut old) = from.pop() else { return };
    std::mem::swap(&mut j.plan.pictures, &mut old.pictures);
    std::mem::swap(&mut j.frame, &mut old.frame);
    to.push(old);
    j.next_frame = None;
    let id = &j.plan.pictures[j.frame].id;
    tx.scroll_into_view(format!("join-rows/{id}"));
    tx.focus_when_shown(format!("join-frame-{id}"), tx.by_keys());
    request(s, true);
}

fn reorder(s: &mut Window, tx: &mut Tx, id: &str, up: bool) {
    let Some(j) = s.library.join.as_mut().filter(|j| !j.applying) else { return };
    let pictures = &mut j.plan.pictures;
    let Some(from) = pictures.iter().position(|p| p.id == id) else { return };
    let to = if up { from.saturating_sub(1) } else { (from + 1).min(pictures.len() - 1) };
    if from == to {
        return;
    }
    j.remember();
    j.plan.pictures.swap(from, to);
    j.frame = to;
    let direction = if to > 0 && (up || to + 1 == j.plan.pictures.len()) { "up" } else { "down" };
    tx.focus_when_shown(format!("join-{direction}-{id}"), tx.by_keys());
    tx.scroll_into_view(format!("join-rows/{id}"));
    request(s, true);
}

fn insert(s: &mut Window, tx: &mut Tx, choice: &Picture) {
    if choose::unchanged(&s.library, choice).is_none() {
        return s.fail(SELECTION_CHANGED.into());
    }
    let Some(j) = s.library.join.as_mut().filter(|j| !j.applying && j.active.is_none()) else { return };
    let Some(gap) = j.gap.as_ref().filter(|gap| gap.choices.contains(choice)) else { return };
    let at = gap.at;
    j.remember();
    j.plan.pictures.insert(at, choice.clone());
    j.frame = at;
    tx.focus_when_shown(format!("join-remove-{}", choice.id), tx.by_keys());
    tx.scroll_into_view(format!("join-rows/{}", choice.id));
    request(s, true);
}

fn remove(s: &mut Window, tx: &mut Tx, id: &str) {
    let Some(j) = s.library.join.as_mut().filter(|j| !j.applying && j.plan.pictures.len() > 2) else { return };
    let Some(at) = j.plan.pictures.iter().position(|p| p.id == id) else { return };
    j.remember();
    j.plan.pictures.remove(at);
    j.frame = (j.frame - usize::from(at < j.frame)).min(j.plan.pictures.len() - 1);
    let next = &j.plan.pictures[at.min(j.plan.pictures.len() - 1)].id;
    tx.focus_when_shown(if j.plan.pictures.len() > 2 { format!("join-remove-{next}") } else { format!("join-{}", j.plan.mode) }, tx.by_keys());
    tx.scroll_into_view(format!("join-rows/{next}"));
    request(s, true);
}

fn caption(k: Look, l: &Library, j: &Join, item: Option<&Item>, title: &str) -> El {
    let line = |text: &str| k.label(text, k.ink, 13., 500.).min_w(0.).truncate_middle();
    let stamp = || {
        let item = item?;
        let repeated =
            j.plan.pictures.iter().any(|p| p.id != item.id() && choose::item(l, &p.id).is_some_and(|other| name(&other.meta) == name(&item.meta)));
        if repeated || field(&item.meta, "name") != name(&item.meta) {
            let at = DateTime::parse_from_rfc3339(field(&item.meta, "at")).ok()?.with_timezone(&Local);
            let pattern = if j.choosing.is_some() { "%b %-d  %H:%M:%S%.3f" } else { "%H:%M:%S%.3f" };
            return Some((title, at.format(pattern).to_string()));
        }
        let (base, time) = title.rsplit_once(" at ")?;
        let clock = time.rsplit_once('.').map_or(time, |(value, ext)| if ext.chars().all(char::is_alphabetic) { value } else { time });
        (clock.starts_with(|c: char| c.is_ascii_digit()) && clock.contains(['.', ':'])).then(|| (base, clock.to_owned()))
    };
    if let Some((base, clock)) = stamp() {
        col()
            .min_w(0.)
            .grow(1.)
            .gap(2.)
            .help(title.to_owned())
            .child(line(base).w_full())
            .child(k.label(&clock, k.soft, 12., 400.).w_full().truncate_middle())
    } else {
        line(title).grow(1.).help_when_truncated(title.to_owned())
    }
}

fn picture(s: &Window, k: Look, i: usize, height: f32, compact: bool) -> El {
    let l = &s.library;
    let Some(j) = &l.join else { return el() };
    let Some(source) = j.plan.pictures.get(i) else { return el() };
    let id = source.id.as_str();
    let item = choose::unchanged(l, source);
    let title = item.map(|item| display_text(name(&item.meta))).unwrap_or_else(|| "Picture changed".into());
    let gif = j.plan.mode == "gif";
    let current = i == j.frame;
    let broken = j.gap.as_ref().is_some_and(|g| g.at == i || g.at == i + 1);
    let mut thumb =
        el().size(if compact { 48. } else { 64. }, height - 16.).shrink_by(0.).clip_rounded(4.).fill(k.mat).role("image").label(title.clone());
    if let (Some(cache), Some(item)) = (&s.cache, item) {
        let image = l.image(cache, item, &item.path, 260);
        thumb = thumb.pixels_fit(image.pixels(), SurfaceFit::Fit);
    }
    let mut source = row().min_w(0.).grow(1.).h_full().center_y().gap(if compact { 5. } else { 8. }).pl(6.).radius(6.);
    {
        let target = id.to_owned();
        let kind = if gif { "Frame" } else { "Picture" };
        source = source
            .key(format!("join-frame-{id}"))
            .role("button")
            .label(format!("{kind} {} · {title}", i + 1))
            .a11y_selected(current)
            .focusable(true)
            .press_on_return()
            .feedback(k)
            .disabled(j.applying)
            .on_press(move |s: &mut Window, tx: &mut Tx| {
                if let Some(j) = s.library.join.as_mut().filter(|j| !j.applying)
                    && let Some(at) = j.plan.pictures.iter().position(|p| p.id == target)
                {
                    j.next_frame = None;
                    j.show_frame(at, tx);
                }
            });
    }
    let number = k
        .label(
            &(i + 1).to_string(),
            if broken {
                k.danger
            } else if current {
                k.focus
            } else {
                k.soft
            },
            13.,
            500.,
        )
        .font(k.text(13., 500.).mono())
        .w(if j.plan.pictures.len() > 99 { 26. } else { 18. } * k.scale)
        .shrink_by(0.);
    source = source.child(number).child(thumb).child(caption(k, l, j, item, &title));
    let mut line = row()
        .key(format!("join-row-{id}"))
        .animate_layout()
        .motion(motion::ENTER)
        .center_y()
        .gap(2.)
        .w_full()
        .h(height)
        .py(2.)
        .pr(4.)
        .radius(6.)
        .fill(if current {
            k.focus.alpha(0.12)
        } else if broken {
            k.danger.alpha(0.10)
        } else {
            k.focus.alpha(0.)
        })
        .child(source);
    for (direction, label, art, up) in [("up", "Move up", &icons::CHEVRONUP, true), ("down", "Move down", &icons::CHEVRONDOWN, false)] {
        let target = id.to_owned();
        let disabled = j.applying || if up { i == 0 } else { i + 1 == j.plan.pictures.len() };
        let action = glyph(k, &format!("join-{direction}-{id}"), label, art, move |s, tx| reorder(s, tx, &target, up))
            .label(format!("{label} · {} · {title}", i + 1))
            .tab_always(true)
            .press_on_return()
            .shrink_by(0.)
            .opacity(if disabled { 0.32 } else { 1. })
            .disabled(disabled);
        line = line.child(action);
    }
    if j.plan.pictures.len() > 2 || j.undo.iter().chain(&j.redo).any(|order| order.pictures.len() > 2) {
        let target = id.to_owned();
        let disabled = j.applying || j.plan.pictures.len() <= 2;
        line = line.child(
            glyph(k, &format!("join-remove-{id}"), "Remove from join", &icons::X, move |s, tx| remove(s, tx, &target))
                .label(format!("Remove from join · {} · {title}", i + 1))
                .tab_always(true)
                .press_on_return()
                .shrink_by(0.)
                .opacity(if disabled { 0.32 } else { 1. })
                .disabled(disabled),
        );
    }
    line
}

fn picture_file<'a>(l: &'a Library, source: &Picture) -> Option<&'a Path> {
    let item = choose::unchanged(l, source)?;
    Some(if item.edited { item.path.as_path() } else { Path::new(field(&item.meta, "original")) })
}

fn surface(cache: &ImageCache, path: &Path, w: f32, h: f32) -> Image {
    let size = (w.max(h).ceil() as usize).clamp(64, 1024).next_power_of_two();
    let image = cache.file_scaled(path, size as f32, 2.);
    image.warm();
    image
}

fn canvas(s: &Window, k: Look, j: &Join, plan: &Value) -> Result<El, &'static str> {
    let unavailable = "Preview unavailable";
    let cache = s.cache.as_ref().ok_or(unavailable)?;
    let [w, h] = ["w", "h"].map(|key| plan[key].as_u64().unwrap_or(0) as f32);
    if w <= 0. || h <= 0. {
        return Err(unavailable);
    }
    let [width, height] = j.viewport;
    let scale = ((width - 16.) / w).min((height - 16.) / h);
    if scale <= 0. {
        return Ok(el());
    }
    let [cw, ch] = [w, h].map(|v| (v * scale).round().max(1.));
    let mut canvas = el()
        .key("join-canvas")
        .absolute(((width - cw) / 2.).round(), ((height - ch) / 2.).round())
        .size(cw, ch)
        .instant_changes()
        .inert()
        .pixels_tile(ui::transparency(), [16.; 2])
        .pixels_tint(k.ink.alpha(0.08));
    let mut images = Vec::new();
    let pictures = &j.plan.pictures;
    if j.plan.mode == "gif" || j.plan.mode == "stitch" {
        let gif = j.plan.mode == "gif";
        let path = if gif {
            picture_file(&s.library, &pictures[j.frame]).ok_or(SELECTION_CHANGED)?
        } else {
            let path = Path::new(field(plan, "preview"));
            if !path.is_absolute() {
                return Err(unavailable);
            }
            path
        };
        let image = surface(cache, path, cw, ch);
        canvas = canvas.child(el().absolute(0., 0.).size(cw, ch).instant_changes().pixels_fit(image.pixels(), SurfaceFit::Fit));
        images.push(image);
        if gif && let Some(next) = picture_file(&s.library, &pictures[(j.frame + 1) % pictures.len()]) {
            images.push(surface(cache, next, cw, ch));
        }
    } else {
        let tiles = plan["tiles"].as_array().filter(|tiles| tiles.len() == pictures.len()).ok_or(unavailable)?;
        for (source, tile) in pictures.iter().zip(tiles) {
            let [x, y, tw, th] = ["x", "y", "w", "h"].map(|key| tile[key].as_u64().unwrap_or(0) as f32);
            let left = (cw * x / w).round();
            let top = (ch * y / h).round();
            let dw = (cw * (x + tw) / w).round() - left;
            let dh = (ch * (y + th) / h).round() - top;
            if dw <= 0. || dh <= 0. {
                continue;
            }
            let path = picture_file(&s.library, source).ok_or(SELECTION_CHANGED)?;
            let image = surface(cache, path, dw, dh);
            canvas = canvas.child(el().absolute(left, top).size(dw, dh).instant_changes().pixels(image.pixels()));
            images.push(image);
        }
    }
    if images.iter().any(|i| i.error().is_some()) {
        return Err(unavailable);
    }
    *j.images.borrow_mut() = images;
    Ok(canvas)
}

fn candidate(s: &Window, k: Look, i: usize) -> El {
    let l = &s.library;
    let Some(gap) = l.join.as_ref().and_then(|j| j.gap.as_ref()) else { return el() };
    let Some(choice) = gap.choices.get(i) else { return el() };
    let Some(item) = choose::unchanged(l, choice) else { return k.status(SELECTION_CHANGED, 13.) };
    let title = display_text(name(&item.meta));
    let mut tile = el().w(72.).h(48.).clip_rounded(4.).shrink_by(0.).role("image").label(&title);
    if let Some(cache) = &s.cache {
        let image = l.image(cache, item, &item.path, 260);
        tile = tile.pixels_fit(image.pixels(), SurfaceFit::Fit);
    }
    let target = choice.clone();
    let matched = gap.matched && i == 0;
    let mut name =
        col().min_w(0.).grow(1.).gap(3.).child(k.label(&title, k.ink, 13., 500.).w_full().truncate_middle().help_when_truncated(title.clone()));
    if matched {
        name = name.child(k.label("Fits both pictures", k.focus, 12., 500.).key("join-match"));
    }
    row().w_full().h(60.).gap(12.).center_y().pr(8.).child(tile).child(name).child(
        button(k, &format!("join-insert-{}", choice.id), "Insert", matched, move |s, tx| insert(s, tx, &target))
            .label(format!("Insert {title} between {} and {}", gap.at, gap.at + 1))
            .tab_always(true)
            .shrink_by(0.),
    )
}

fn repair(s: &Window, k: Look, j: &Join, gap: &Gap, message: &str) -> El {
    let images = &mut *j.images.borrow_mut();
    images.clear();
    let height = if gap.choices.is_empty() { j.viewport[1] - 92. } else { (j.viewport[1] * 0.39).clamp(72., 244.) };
    let mut pair = row().w_full().h(height.max(48.)).gap(12.);
    for at in [gap.at - 1, gap.at] {
        let p = &j.plan.pictures[at];
        let title = choose::unchanged(&s.library, p).map_or_else(|| p.id.clone(), |item| display_text(name(&item.meta)));
        let mut thumb = el().w_full().grow(1.).min_h(0.).role("image").label(title.clone());
        if let (Some(cache), Some(path)) = (&s.cache, picture_file(&s.library, p)) {
            let image = surface(cache, path, j.viewport[0] / 2., height);
            thumb = thumb.pixels_fit(image.pixels(), SurfaceFit::Fit);
            images.push(image);
        }
        let caption = format!("{}   {title}", at + 1);
        pair = pair.child(
            col()
                .h_full()
                .min_w(0.)
                .grow(1.)
                .gap(6.)
                .child(thumb)
                .child(k.label(&caption, k.ink, 13., 500.).w_full().truncate_middle().help_when_truncated(title)),
        );
    }
    let mut body = col().key("join-repair").w_full().h_full().padding(16.).gap(12.).child(k.failure(message).key("join-error").wrap()).child(pair);
    if gap.checking.is_some() {
        return body.child(row().center_y().gap(8.).child(k.working()).child(k.status("Checking overlaps…", 13.).key("join-checking")));
    }
    if !gap.choices.is_empty() {
        let choices = col()
            .key("join-choices")
            .growth(rune::GrowthSpec { spring: motion::ENTER, ..Default::default() })
            .w_full()
            .virtual_rows(
                gap.choices.len(),
                60.,
                |s: &Window, i| {
                    std::borrow::Cow::Borrowed(
                        s.library.join.as_ref().and_then(|j| j.gap.as_ref()).and_then(|g| g.choices.get(i)).map_or("", |p| p.id.as_str()),
                    )
                },
                move |s: &Window, i| candidate(s, k, i),
            )
            .virtual_rows_version((s.library.version(), &j.plan.pictures, gap.at, gap.choices.len(), gap.matched));
        body = body
            .child(k.label(&format!("Add between {} and {}", gap.at, gap.at + 1), k.ink, 14., 600.).role("heading"))
            .child(scroll("join-choices-scroll").w_full().min_h(0.).grow(1.).child(choices));
    }
    body
}

fn stage(s: &Window, k: Look, j: &Join) -> El {
    let area = el().key("join-preview").w_full().min_h(0.).grow(1.).fill(k.mat).clip_rounded(6.).on_layout(|s: &mut Window, [_, _, w, h]| {
        if let Some(j) = &mut s.library.join {
            j.viewport = [w, h];
        }
    });
    match &j.preview {
        Some(Ok(plan)) => match canvas(s, k, j, plan) {
            Ok(face) => area.role("image").label("Join preview").child(face),
            Err(message) => area.center().padding(16.).child(k.status(message, 13.).key("join-preview-error").wrap()),
        },
        Some(Err(message)) => match &j.gap {
            Some(gap) => area.child(repair(s, k, j, gap, message)),
            None => area.center().padding(16.).child(k.failure(message).key("join-error").wrap()),
        },
        None => area.center().child(k.working()),
    }
}

fn transport(k: Look, j: &Join) -> El {
    let count = j.plan.pictures.len();
    let playing = j.next_frame.is_some();
    let disabled = j.timing().is_none();
    row()
        .w_full()
        .center_y()
        .justify_center()
        .gap(8.)
        .child(
            glyph(k, "join-frame-previous", "Previous frame", &icons::CHEVRONLEFT, |s, tx| step(s, tx, false))
                .help_keys(["←"])
                .press_on_return()
                .disabled(disabled),
        )
        .child(
            button(k, "join-play", if playing { "Pause" } else { "Play" }, true, play)
                .w(72. * k.scale)
                .px(4.)
                .tab_always(true)
                .help(if playing { "Pause" } else { "Play" })
                .help_keys(["Space"])
                .disabled(disabled),
        )
        .child(
            glyph(k, "join-frame-next", "Next frame", &icons::CHEVRONRIGHT, |s, tx| step(s, tx, true))
                .help_keys(["→"])
                .press_on_return()
                .disabled(disabled),
        )
        .child(
            k.label(&format!("Frame {} of {count}", j.frame + 1), k.soft, 13., 500.)
                .key("join-frame")
                .font(k.text(13., 500.).mono())
                .w(132. * k.scale),
        )
}

fn frame_time(k: Look, j: &Join) -> El {
    let choices = picture_choices(
        k,
        "join-delay",
        "Time per frame",
        [("200", "0.2 s"), ("400", "0.4 s"), ("800", "0.8 s"), ("1200", "1.2 s"), ("2000", "2 s")],
        &j.plan.delay_ms.to_string(),
        j.applying,
        |s, value| {
            let Some(j) = s.library.join.as_mut().filter(|j| !j.applying) else { return };
            let Ok(delay_ms) = value.parse() else { return };
            j.plan.delay_ms = delay_ms;
            request(s, true);
        },
    );
    row()
        .key("join-timing")
        .w_full()
        .center_y()
        .gap(12.)
        .child(k.label("Frame time", k.soft, 13., 500.).shrink_by(0.))
        .child(choices.min_w(0.).grow(1.))
}

pub(super) fn view(s: &Window, k: Look, j: &Join, width: f32) -> El {
    let n = j.plan.pictures.len();
    let gif = j.plan.mode == "gif";
    let compact = width < 880.;
    let height = if compact { 56. } else { 62. } + k.space();
    let list_width = ((width - 48.) / 3.).clamp(280., 340.);
    if let Some(picker) = &j.choosing {
        return choose::view(s, k, j, picker, list_width, height);
    }
    let controls = picture_choices(
        k,
        "join",
        "Layout",
        [("vertical", "Top to bottom"), ("horizontal", "Side by side"), ("stitch", "Stitch overlaps"), ("gif", "Animated GIF")],
        j.plan.mode,
        j.applying,
        |s, mode| {
            let Some(j) = s.library.join.as_mut().filter(|j| !j.applying && j.plan.mode != mode) else { return };
            j.plan.mode = mode;
            j.next_frame = None;
            request(s, true)
        },
    );
    let rows = if j.gap.as_ref().is_some_and(|gap| !gap.choices.is_empty()) {
        let mut rows = col().key("join-reorder").w_full();
        for i in 0..n {
            rows = rows.child(picture(s, k, i, height, compact));
        }
        rows
    } else {
        col()
            .key("join-rows")
            .growth(rune::GrowthSpec { spring: motion::ENTER, ..Default::default() })
            .w_full()
            .virtual_rows(
                n,
                height,
                |s: &Window, i| {
                    std::borrow::Cow::Borrowed(s.library.join.as_ref().and_then(|j| j.plan.pictures.get(i)).map_or("", |p| p.id.as_str()))
                },
                move |s: &Window, i| picture(s, k, i, height, compact),
            )
            .virtual_rows_version((
                &j.plan.pictures,
                s.library.version(),
                height.to_bits(),
                j.applying,
                j.plan.mode,
                j.frame,
                j.gap.as_ref().map(|gap| gap.at),
            ))
            .virtual_overscan(0.25, 0.10)
    };
    let mut title = row().w_full().center_y().gap(4.).child(k.label(&format!("Join {n} pictures"), k.ink, 18., 600.).role("heading").grow(1.));
    if choose::available(&s.library, j) {
        title = title.child(
            button(k, "join-replace", "Replace…", false, |s, tx| choose::open(s, tx, false)).help_keys(["R"]).tab_always(true).disabled(j.applying),
        );
        if n < 128 {
            title = title.child(button(k, "join-add", "Add after…", false, |s, tx| choose::open(s, tx, true)).tab_always(true).disabled(j.applying));
        }
        title = title.child(el().w(6.));
    }
    for (redo, key, name, icon, shortcut) in [(false, "join-undo", "Undo", &icons::UNDO2, "⌘Z"), (true, "join-redo", "Redo", &icons::REDO2, "⇧⌘Z")]
    {
        let enabled = !j.applying && !(if redo { &j.redo } else { &j.undo }).is_empty();
        title = title.child(
            glyph(k, key, name, icon, move |s, tx| restore_order(s, tx, redo))
                .help_keys([shortcut])
                .press_on_return()
                .opacity(if enabled { 1. } else { 0.3 })
                .disabled(!enabled),
        );
    }
    let mut body = col()
        .key("join-view")
        .on_key_preview(preview_key)
        .w_full()
        .grow(1.)
        .min_h(0.)
        .px(24.)
        .pb(18.)
        .gap(12.)
        .child(el().key("join-state").label(j.state()).absolute(0., 0.).size(0., 0.).a11y_hidden())
        .child(title)
        .child(controls);
    let mut preview = col().min_w(0.).grow(1.).h_full().gap(8.);
    if gif {
        preview = preview.child(frame_time(k, j));
    }
    preview = preview.child(stage(s, k, j));
    if gif {
        preview = preview.child(transport(k, j));
    }
    body = body.child(
        row()
            .key("join-content")
            .w_full()
            .grow(1.)
            .min_h(0.)
            .gap(if compact { 12. } else { 16. })
            .child(col().w(list_width).shrink_by(0.).h_full().child(scroll("join-order").w_full().child(rows)))
            .child(preview),
    );
    let ready = matches!(j.preview, Some(Ok(_))) && !j.applying;
    let mut footer = row().key("join-footer").w_full().center_y().gap(8.);
    if j.applying {
        footer = footer.child(k.status(if gif { "Creating GIF…" } else { "Joining…" }, 13.).busy(true));
    } else {
        match &j.preview {
            Some(Ok(reply)) => {
                let mut summary = format!("{} × {} px", reply["w"], reply["h"]);
                if gif {
                    let frames = reply["frames"].as_u64().unwrap_or(n as u64);
                    let delay = reply["delay_ms"].as_u64().unwrap_or(j.plan.delay_ms);
                    let seconds = frames as f64 * delay as f64 / 1000.;
                    summary.push_str(&format!(" · {frames} frames · {seconds:.1} s"));
                }
                footer = footer.child(k.status(&summary, 13.).key("join-size").font(k.text(13., 500.).mono()));
                let warning = field(reply, "warning");
                if !warning.is_empty() {
                    body = body.child(k.status(warning, 13.).key("join-warning").wrap());
                }
            }
            Some(Err(_)) => {}
            None => footer = footer.child(k.status("Checking…", 13.).busy(true)),
        }
    }
    body.child(
        footer
            .child(el().grow(1.))
            .child(button(k, "join-cancel", "Cancel", false, cancel).tab_always(true).disabled(j.applying).help_keys(["Esc"]))
            .child(
                button(k, "join-apply", if gif { "Create GIF" } else { "Join" }, true, |s, _| request(s, false))
                    .tab_always(true)
                    .disabled(!ready)
                    .opacity(if ready { 1. } else { 0.35 }),
            ),
    )
}
