use super::*;

#[derive(Clone, PartialEq)]
struct Plan {
    pictures: Vec<Picture>,
    mode: &'static str,
    delay_ms: u64,
}

pub(super) struct Join {
    plan: Plan,
    active: Option<Arc<Plan>>,
    preview: Option<Reply<Value>>,
    applying: bool,
    viewport: [f32; 2],
    images: RefCell<Vec<Image>>,
    frame: usize,
    next_frame: Option<Instant>,
}

impl Join {
    pub(super) fn ready(&self) -> bool {
        self.images.borrow().iter().all(|image| image.is_ready() || image.error().is_some())
    }

    fn timing(&self) -> Option<Duration> {
        if self.plan.mode != "gif" || self.applying {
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
        active: None,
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
    if j.applying || !dry && !matches!(j.preview, Some(Ok(_))) {
        return;
    }
    if dry {
        j.preview = None;
    } else {
        j.next_frame = None;
    }
    if j.active.is_some() {
        return;
    }
    let plan = Arc::new(j.plan.clone());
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
    s.request(payload, move |s, result| {
        let l = &mut s.library;
        let Some(j) = l.join.as_mut().filter(|j| j.active.as_ref().is_some_and(|active| Arc::ptr_eq(active, &plan))) else { return };
        j.active = None;
        j.applying = false;
        if j.plan != *plan {
            return request(s, true);
        }
        match result {
            Err(why) => {
                j.next_frame = None;
                j.preview = Some(Err(why));
                s.failed_at("join-error");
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
                l.reveal_import();
                s.search();
            }
        }
    })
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
    if event.key == Key::Escape {
        cancel(s, tx);
        return true;
    }
    if !s.library.join.as_ref().is_some_and(|j| j.timing().is_some()) || event.mods.cmd || event.mods.alt || event.mods.ctrl || tx.text_focused() {
        return false;
    }
    match &event.key {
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
    matches!(&event.key, Key::Text(t) if t == " ")
        && tx.focused().is_some_and(|id| matches!(id, "join-gif" | "join-play") || id.starts_with("join-delay-") || id.starts_with("join-frame-"))
        && key(s, event, tx)
}

fn reorder(s: &mut Window, tx: &mut Tx, id: &str, up: bool) {
    let Some(j) = s.library.join.as_mut().filter(|j| !j.applying) else { return };
    let pictures = &mut j.plan.pictures;
    let Some(from) = pictures.iter().position(|p| p.id == id) else { return };
    let to = if up { from.saturating_sub(1) } else { (from + 1).min(pictures.len() - 1) };
    if from == to {
        return;
    }
    pictures.swap(from, to);
    j.next_frame = None;
    j.frame = to;
    let direction = if to > 0 && (up || to + 1 == pictures.len()) { "up" } else { "down" };
    tx.focus_when_shown(format!("join-{direction}-{id}"), tx.by_keys());
    tx.scroll_into_view(format!("join-rows/{id}"));
    request(s, true);
}

fn picture(s: &Window, k: Look, i: usize, height: f32, compact: bool) -> El {
    let l = &s.library;
    let Some(j) = &l.join else { return el() };
    let Some(source) = j.plan.pictures.get(i) else { return el() };
    let id = source.id.as_str();
    let item = l.unchanged_picture(source);
    let title = item.map(|item| display_text(name(&item.meta))).unwrap_or_else(|| "Picture changed".into());
    let gif = j.plan.mode == "gif";
    let current = gif && i == j.frame;
    let mut thumb =
        el().size(if compact { 48. } else { 64. }, height - 16.).shrink_by(0.).clip_rounded(4.).fill(k.mat).role("image").label(title.clone());
    if let (Some(cache), Some(item)) = (&s.cache, item) {
        let image = l.image(cache, item, &item.path, 260);
        thumb = thumb.pixels_fit(image.pixels(), SurfaceFit::Fit);
    }
    let mut source = row().min_w(0.).grow(1.).h_full().center_y().gap(if compact { 5. } else { 8. }).pl(6.).radius(6.);
    if gif {
        let target = id.to_owned();
        source = source
            .key(format!("join-frame-{id}"))
            .role("button")
            .label(format!("Frame {} · {title}", i + 1))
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
        .label(&(i + 1).to_string(), if current { k.focus } else { k.soft }, 13., 500.)
        .font(k.text(13., 500.).mono())
        .w(if j.plan.pictures.len() > 99 { 26. } else { 18. } * k.scale)
        .shrink_by(0.);
    source = source
        .child(number)
        .child(thumb)
        .child(k.label(&title, k.ink, 13., 500.).min_w(0.).grow(1.).truncate_middle().help_when_truncated(title.clone()));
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
        .fill(k.focus.alpha(if current { 0.12 } else { 0. }))
        .child(source);
    for (direction, label, art, up) in [("up", "Move up", &icons::CHEVRONUP, true), ("down", "Move down", &icons::CHEVRONDOWN, false)] {
        let target = id.to_owned();
        let disabled = j.applying || if up { i == 0 } else { i + 1 == j.plan.pictures.len() };
        let action = glyph(k, &format!("join-{direction}-{id}"), label, art, move |s, tx| reorder(s, tx, &target, up))
            .label(format!("{label} · {} · {title}", i + 1))
            .tab_always(true)
            .shrink_by(0.)
            .opacity(if disabled { 0.32 } else { 1. })
            .disabled(disabled);
        line = line.child(action);
    }
    line
}

fn picture_file<'a>(l: &'a Library, source: &Picture) -> Option<&'a Path> {
    let item = l.unchanged_picture(source)?;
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
        Some(Err(message)) => area.center().padding(16.).child(k.failure(message).key("join-error").wrap()),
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
        .child(k.label("Time per frame", k.soft, 13., 500.).shrink_by(0.))
        .child(choices.min_w(0.).grow(1.))
}

pub(super) fn view(s: &Window, k: Look, j: &Join, width: f32) -> El {
    let n = j.plan.pictures.len();
    let gif = j.plan.mode == "gif";
    let compact = width < 880.;
    let height = if compact { 56. } else { 62. } + k.space();
    let list_width = ((width - 48.) / 3.).clamp(248., 340.);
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
            j.frame = 0;
            j.next_frame = None;
            request(s, true)
        },
    );
    let rows = col()
        .key("join-rows")
        .growth(rune::GrowthSpec { spring: motion::ENTER, ..Default::default() })
        .w_full()
        .virtual_rows(
            n,
            height,
            |s: &Window, i| std::borrow::Cow::Borrowed(s.library.join.as_ref().and_then(|j| j.plan.pictures.get(i)).map_or("", |p| p.id.as_str())),
            move |s: &Window, i| picture(s, k, i, height, compact),
        )
        .virtual_rows_version((&j.plan.pictures, s.library.version(), height.to_bits(), j.applying, gif, j.frame))
        .virtual_overscan(0.25, 0.10);
    let mut body = col()
        .key("join-view")
        .on_key_preview(preview_key)
        .w_full()
        .grow(1.)
        .min_h(0.)
        .px(24.)
        .pb(18.)
        .gap(12.)
        .child(k.label(&format!("Join {n} pictures"), k.ink, 18., 600.).role("heading"))
        .child(controls);
    if gif {
        body = body.child(frame_time(k, j));
    }
    let mut preview = col().min_w(0.).grow(1.).h_full().gap(8.).child(stage(s, k, j));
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
