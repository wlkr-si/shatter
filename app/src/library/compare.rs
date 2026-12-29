use super::*;
use rune::Drag;

pub(super) struct Compare {
    ids: [String; 2],
    cutout: Option<Cutout>,
    split: f32,
    size: [f32; 2],
    review: Option<Review>,
}

struct Cutout {
    pixels: rune::Pixels,
    version: String,
    keeping: bool,
}

const CHANGED: &str = "Picture changed. Open the comparison again.";

#[derive(Default)]
struct Review {
    versions: [String; 2],
    reply: Value,
    step: usize,
    path: Option<TextEdit>,
    exporting: bool,
}

impl Compare {
    pub(super) fn pair(ids: [String; 2]) -> Self {
        Self { ids, cutout: None, split: 0.5, size: [0.; 2], review: None }
    }
}

fn review(s: &mut Window, tx: &mut Tx) {
    let l = &mut s.library;
    let Some(c) = &l.compare else { return };
    let ids = [c.ids[1].clone(), c.ids[0].clone()];
    let [Some(left), Some(right)] = ids.each_ref().map(|id| l.image_version(id).map(str::to_owned)) else {
        return s.fail(SELECTION_CHANGED.into());
    };
    let versions = [left, right];
    let Some(c) = &mut l.compare else { return };
    c.ids.swap(0, 1);
    c.review = Some(Review { versions: versions.clone(), ..Review::default() });
    tx.focus_when_shown("compare-divider-view", true);
    let request = json!({"ask":"image.compare","explain":true,"left":ids[0],"right":ids[1],"if_unchanged":versions});
    s.request(request, move |s, result| {
        let Some(c) = &mut s.library.compare else { return };
        if c.ids != ids {
            return;
        }
        let Some(review) = c.review.as_mut().filter(|r| r.versions == versions) else { return };
        match result {
            Ok(reply) => review.reply = reply,
            Err(why) => {
                c.ids.swap(0, 1);
                c.review = None;
                s.fail(why)
            }
        }
    });
}

fn step(s: &mut Window, next: bool, tx: &mut Tx) {
    let Some(review) = s.library.compare.as_mut().and_then(|c| c.review.as_mut()) else { return };
    let n = line::items(&review.reply, "changes").len();
    if n > 0 {
        review.step = if next { (review.step + 1) % n } else { (review.step + n - 1) % n };
        tx.instant()
    }
}

fn export_path(s: &mut Window, tx: &mut Tx) {
    if let Some(review) = s.library.compare.as_mut().and_then(|c| c.review.as_mut()) {
        review.path = Some(TextEdit::new(""));
        tx.focus_when_shown("compare-path", true);
    }
}

fn cancel_export(s: &mut Window, tx: &mut Tx) {
    if let Some(review) = s.library.compare.as_mut().and_then(|c| c.review.as_mut()) {
        review.path = None;
        tx.focus_when_shown("compare-export", true);
    }
}

fn export(s: &mut Window, tx: &mut Tx) {
    let Some(c) = &s.library.compare else { return };
    let Some(review) = &c.review else { return };
    let Some(path) = &review.path else { return };
    let path = path.text.trim().to_owned();
    if path.is_empty() || review.exporting {
        return;
    }
    if c.ids.iter().zip(&review.versions).any(|(id, version)| s.library.image_version(id) != Some(version.as_str())) {
        return s.fail(CHANGED.into());
    }
    let ids = c.ids.clone();
    let target = ids.clone();
    let versions = review.versions.clone();
    let guard = versions.join(",");
    let Some(review) = s.library.compare.as_mut().and_then(|c| c.review.as_mut()) else { return };
    review.exporting = true;
    tx.blur();
    s.dispatch(
        move || line::file_command(&["compare", &ids[0], &ids[1], "--explain", "--out", &path, "--if-unchanged", &guard]),
        move |s, result| {
            let Some(review) = s.library.compare.as_mut().filter(|c| c.ids == target).and_then(|c| c.review.as_mut()) else { return };
            if review.versions != versions {
                return;
            }
            review.exporting = false;
            match result {
                Ok(answer) => {
                    review.path = None;
                    s.notice = format!("Exported {}", field(&answer, "out"));
                    s.error = false;
                }
                Err(why) => s.fail(why),
            }
        },
    )
}

pub(super) fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let review = s.library.compare.as_ref().and_then(|c| c.review.as_ref());
    let editing = review.is_some_and(|r| r.path.is_some());
    match e.key {
        Key::Escape if editing => cancel_export(s, tx),
        Key::Escape => close(s, tx),
        Key::Left | Key::Right if review.is_some() && !editing => step(s, e.key == Key::Right, tx),
        Key::Command('e') if review.is_some_and(|r| !r.reply.is_null()) && !editing => export_path(s, tx),
        _ => return false,
    }
    true
}

fn navigation(k: Look, r: &Review) -> El {
    let changes = line::items(&r.reply, "changes");
    let mut bar = row().key("change-controls").w_full().h(k.field_height()).center_y().gap(8.);
    if let Some(edit) = &r.path {
        let input = k
            .prompted(edit, "compare-path", "PNG file path")
            .spellcheck(false)
            .on_edit_opt(|s: &mut Window| s.library.compare.as_mut().and_then(|c| c.review.as_mut()?.path.as_mut()))
            .on_submit(export);
        return bar
            .child(k.field(input).grow(1.).min_w(0.))
            .child(button(k, "compare-save", "Export PNG", true, export).disabled(edit.text.trim().is_empty() || r.exporting))
            .child(button(k, "compare-cancel", "Cancel", false, cancel_export).disabled(r.exporting));
    }
    if let Some(item) = changes.get(r.step) {
        let n = changes.len();
        let count = format!("{} of {n}{}", r.step + 1, if r.reply["truncated"] == true { "+" } else { "" });
        let summary = field(item, "summary");
        bar = bar
            .child(glyph(k, "compare-previous", "Previous change", &icons::CHEVRONLEFT, |s, tx| step(s, false, tx)).help_keys(["←"]).disabled(n < 2))
            .child(k.label(&count, k.soft, 13., 500.))
            .child(glyph(k, "compare-next", "Next change", &icons::CHEVRONRIGHT, |s, tx| step(s, true, tx)).help_keys(["→"]).disabled(n < 2))
            .child(
                k.label(summary, k.ink, 14., 500.)
                    .key("compare-summary")
                    .role("status")
                    .label(format!("{count} · {summary}"))
                    .live_region(rune::LiveRegion::Polite)
                    .truncate_middle()
                    .help_when_truncated(summary.to_owned()),
            );
    } else {
        bar = bar.child(k.status(field(&r.reply, "note"), 14.));
    }
    bar.child(el().grow(1.)).child(button(k, "compare-export", "Export…", false, export_path).help("Export comparison").help_keys(["⌘", "E"]))
}

fn picture(k: Look, l: &Library, image: &Image, r: &Review, side: usize, size: [f32; 2]) -> El {
    let [w, h] = size;
    let half = ((w - 12.) / 2.).max(1.);
    let panel = el().absolute(side as f32 * (half + 12.), 0.).size(half, h).fill(k.mat).clip_rounded(6.);
    let dims = &r.reply[if side == 0 { "left_size" } else { "right_size" }];
    let iw = dims[0].as_f64().unwrap_or(1.) as f32;
    let ih = dims[1].as_f64().unwrap_or(1.) as f32;
    let target = &r.reply["changes"][r.step][if side == 0 { "left" } else { "right" }];
    let value = |key: &str| target[key].as_f64().unwrap_or_default() as f32;
    let (x, y, bw, bh) = (value("x"), value("y"), value("w"), value("h"));
    let present = &r.reply["changes"][r.step][if side == 0 { "right" } else { "left" }];
    let detail_size =
        if bh == 0. { [present["w"].as_f64().unwrap_or_default() as f32, present["h"].as_f64().unwrap_or_default() as f32] } else { [bw, bh] };
    let [detail_width, detail_height] = detail_size;
    let detail = bw > 0. && detail_width < iw * 0.45 && detail_height < ih * 0.35 && h > 260.;
    let strip = if detail { (h * 0.27).min(152.) } else { 0. };
    let area = h - strip;
    let scale = ((half - 20.) / iw).min((area - 20.) / ih).max(0.001);
    let px = (half - iw * scale) / 2.;
    let py = (area - ih * scale) / 2.;
    let frame = el().absolute(px, py).size(iw * scale, ih * scale).role("image").label(if side == 0 { "Before" } else { "After" });
    let mut panel = panel.child(l.paint(frame, image, k));
    if bw > 0. && bh == 0. {
        let gap = el()
            .absolute(px + x * scale - 5., py + y * scale - 2.)
            .size(bw * scale + 10., 4.)
            .fill(k.page)
            .child(el().absolute(0., 1.).size(bw * scale + 10., 2.).fill(k.focus))
            .inert();
        panel = panel.child(gap);
    } else if bw > 0. {
        let border = el()
            .absolute(px + x * scale - 5., py + y * scale - 5.)
            .size(bw * scale + 10., bh * scale + 10.)
            .radius(5.)
            .border(1., k.page)
            .child(el().size(bw * scale + 8., bh * scale + 8.).radius(4.).border(2., k.focus))
            .inert();
        panel = panel.child(border);
    }
    if detail {
        let zoom = ((half - 36.) / detail_width).min((strip - 32.) / detail_height).min(2.25).max(scale);
        let left = (half / 2. - (x + bw / 2.) * zoom).clamp((half - iw * zoom).min(0.), 0.);
        let top = (strip / 2. - (y + bh / 2.) * zoom).clamp((strip - ih * zoom).min(0.), 0.);
        let enlarged = el().absolute(left, top).size(iw * zoom, ih * zoom);
        let band = el().absolute(0., area).size(half, strip).clip_rounded(6.).child(l.paint(enlarged, image, k)).border(1., k.line).inert();
        panel = panel.child(band)
    }
    panel
}

pub(super) fn close(s: &mut Window, tx: &mut Tx) {
    let l = &mut s.library;
    if l.compare.as_ref().and_then(|c| c.cutout.as_ref()).is_some_and(|cutout| cutout.keeping) {
        return;
    }
    let cutout = l.compare.take().is_some_and(|compare| compare.cutout.is_some());
    l.restore_scroll(tx);
    if cutout && l.details {
        tx.focus_when_shown("compare-cutout", tx.by_keys());
    } else if l.picks.len() == 2 {
        tx.focus_when_shown("compare", tx.by_keys());
    }
}

pub(super) fn cutout(s: &mut Window, tx: &mut Tx) {
    let Some(item) = s.library.position().map(|i| &s.library.items[s.library.visible[i]]) else { return };
    let Some(version) = item.image_version().map(str::to_owned) else { return s.fail(SELECTION_CHANGED.into()) };
    let id = item.id().to_owned();
    let capture = id.clone();
    tx.blur();
    s.run(
        move || {
            let source = ask(json!({"ask":"render","id":capture}))?;
            let out = line::temporary("png");
            ask(json!({"ask":"image.cutout","path":source["path"],"out":out}))?;
            let bytes = std::fs::read(&out);
            let _ = std::fs::remove_file(&out);
            let current = ask(json!({"ask":"history.show","id":capture}))?;
            if field(&current, "image_version") != version {
                return Err(CHANGED.into());
            }
            let (w, h, pixels) =
                rune::image::png_rgba_bytes_srgb(&bytes.map_err(|_| "Could not read the cutout.")?).ok_or("Could not decode the cutout.")?;
            Ok(Cutout { pixels: rune::Pixels::from_rgba(w, h, pixels), version, keeping: false })
        },
        move |s, cutout| {
            let l = &mut s.library;
            if s.page != "Library" || !l.details || l.compare.is_some() || l.selected.as_ref().is_none_or(|v| v["id"] != id) {
                return;
            }
            if l.image_version(&id) != Some(cutout.version.as_str()) {
                return s.fail(CHANGED.into());
            }
            l.compare = Some(Compare { cutout: Some(cutout), ..Compare::pair([id.clone(), id]) });
        },
    )
}

fn keep_cutout(s: &mut Window, tx: &mut Tx) {
    let l = &mut s.library;
    let Some(c) = &l.compare else { return };
    let Some(cutout) = c.cutout.as_ref().filter(|cutout| !cutout.keeping) else { return };
    let id = c.ids[0].clone();
    if l.image_version(&id) != Some(cutout.version.as_str()) {
        return s.fail(CHANGED.into());
    }
    let version = cutout.version.clone();
    let Some(cutout) = l.compare.as_mut().and_then(|c| c.cutout.as_mut()) else { return };
    cutout.keeping = true;
    tx.blur();
    s.request(json!({"ask":"history.cutout","id":id,"if_unchanged":version}), move |s, result| {
        let l = &mut s.library;
        let Some(cutout) = l.compare.as_mut().filter(|c| c.ids[0] == id).and_then(|c| c.cutout.as_mut()) else { return };
        if !cutout.keeping || cutout.version != version {
            return;
        }
        cutout.keeping = false;
        match result {
            Err(why) => s.fail(why),
            Ok(reply) => {
                let warning = field(&reply, "warning");
                s.notice = if warning.is_empty() { "Cutout kept".into() } else { format!("Cutout kept. {warning}") };
                l.compare = None;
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

fn set_split(s: &mut Window, split: f32, tx: &mut Tx) {
    if let Some(compare) = &mut s.library.compare {
        compare.split = split.clamp(0., 1.);
        tx.instant()
    }
}

pub(super) fn view(s: &Window, k: Look, c: &Compare) -> El {
    let l = &s.library;
    let keeping = c.cutout.as_ref().is_some_and(|cutout| cutout.keeping);
    let mut header =
        row().w_full().h(36.).gap(12.).center_y().child(glyph(k, "close-compare", "Close comparison", &icons::X, close).disabled(keeping));
    let mut stage = el().key("comparison").w_full().min_h(0.).grow(1.).fill(k.mat).clip_rounded(6.).on_layout(|s: &mut Window, [_, _, w, h]| {
        if let Some(c) = &mut s.library.compare {
            c.size = [w, h]
        }
    });
    let [w, h] = c.size;
    if c.review.is_some() {
        stage = stage.fill(k.page);
    }
    let cut = w * c.split;
    for (i, id) in c.ids.iter().enumerate() {
        let Some(it) = l.index(id).map(|i| &l.items[i]).filter(|it| it.current()) else {
            return col().w_full().grow(1.).px(24.).child(header).child(k.label("Picture no longer available", k.soft, 14., 500.));
        };
        if c.cutout.as_ref().is_some_and(|cutout| cutout.version != field(&it.meta, "image_version"))
            || c.review.as_ref().is_some_and(|r| r.versions[i] != field(&it.meta, "image_version"))
        {
            return col().w_full().grow(1.).px(24.).child(header).child(k.label(CHANGED, k.soft, 14., 500.));
        }
        let foreground = c.cutout.as_ref().filter(|_| i == 1);
        let title = if foreground.is_some() { "Cutout".into() } else { library_text(name(&it.meta)) };
        let title = if c.review.is_none() {
            title
        } else if i == 0 {
            format!("Before · {title}")
        } else {
            format!("After · {title}")
        };
        let side = row().min_w(0.).grow(1.).w(0.);
        let side = if i == 1 { side.justify_end() } else { side };
        header = header.child(side.child(k.label(&title, k.ink, 14., 500.).truncate_middle().help_when_truncated(title.clone())));
        if let Some(cache) = &s.cache {
            let (left, width) = if i == 0 { (0., cut) } else { (cut, w - cut) };
            let path = if it.edited { it.path.as_path() } else { Path::new(field(&it.meta, "original")) };
            if let Some(r) = &c.review {
                if !r.reply.is_null() {
                    let image = l.image(cache, it, path, 1280);
                    image.warm();
                    stage = stage.child(picture(k, l, &image, r, i, c.size));
                }
                continue;
            }
            let panel = el().absolute(-left, 0.).size(w, h).role("image").label(title);
            let face = if let Some(cutout) = foreground {
                panel.pixels_fit(&cutout.pixels, SurfaceFit::Fit)
            } else {
                let image = l.image(cache, it, path, 1280);
                image.warm();
                l.paint(panel, &image, k)
            };
            stage = stage.child(el().absolute(left, 0.).size(width, h).clip_rounded(0.).child(face).inert());
        }
    }
    let body = col().key("compare-view").w_full().grow(1.).min_h(0.).px(24.).pb(20.).gap(8.);
    if let Some(r) = &c.review {
        header = header.child(button(k, "compare-divider-view", "Divider", false, |s, tx| {
            if let Some(c) = &mut s.library.compare {
                c.ids.swap(0, 1);
                c.review = None;
            }
            tx.focus_when_shown("compare-divider", true);
        }));
        if r.reply.is_null() {
            return body.child(header).child(stage.center().child(k.status("Finding changes…", 14.).busy(true)));
        }
        return body.child(header).child(stage).child(navigation(k, r));
    }
    if c.cutout.is_some() {
        let label = if keeping { "Keeping…" } else { "Keep cutout" };
        header = header.child(button(k, "compare-keep-cutout", label, true, keep_cutout).tab_always(true).disabled(keeping));
    } else {
        header = header.child(button(k, "compare-changes", "Changes", false, review));
    }
    let split = c.split;
    stage = stage
        .child(el().absolute(cut - 1., 0.).size(2., h).fill(k.focus).inert())
        .child(
            row()
                .absolute((cut - 16.).clamp(0., (w - 32.).max(0.)), (h - 34.) / 2.)
                .size(32., 34.)
                .radius(6.)
                .fill(k.page)
                .border(1., k.line)
                .center()
                .child(icon(&icons::CHEVRONLEFT, 13.).color(k.ink))
                .child(icon(&icons::CHEVRONRIGHT, 13.).color(k.ink))
                .inert(),
        )
        .child(
            el().key("compare-divider")
                .label("Comparison divider")
                .role("slider")
                .focusable(true)
                .range_value((split * 100.) as f64, 0., 100.)
                .range_step(1.)
                .on_double_press(|s: &mut Window, tx: &mut Tx| set_split(s, 0.5, tx))
                .on_step(move |s: &mut Window, n, tx| set_split(s, split + n as f32 / 100., tx))
                .absolute(0., 0.)
                .size(w, h)
                .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
                    if w > 0. && !d.cancelled() {
                        set_split(s, d.x / w, tx)
                    }
                }),
        );
    body.child(header).child(stage)
}
