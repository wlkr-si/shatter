use super::*;

#[derive(Clone, PartialEq)]
struct Plan {
    pictures: Vec<Picture>,
    mode: &'static str,
}

pub(super) struct Join {
    plan: Plan,
    active: Option<Arc<Plan>>,
    preview: Option<Reply<Value>>,
    applying: bool,
}

pub(super) fn open(s: &mut Window, tx: &mut Tx) {
    let l = &mut s.library;
    if !(2..=128).contains(&l.pick_order.len()) {
        return s.fail("Choose 2 to 128 pictures.".into());
    }
    let Some(pictures) = l.picked_pictures() else { return s.fail(SELECTION_CHANGED.into()) };
    l.join = Some(Join { plan: Plan { pictures, mode: "vertical" }, active: None, preview: None, applying: false });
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
    }
    if j.active.is_some() {
        return;
    }
    let plan = Arc::new(j.plan.clone());
    j.active = Some(plan.clone());
    j.applying = !dry;
    let ids: Vec<_> = plan.pictures.iter().map(|p| &p.id).collect();
    let versions: Vec<_> = plan.pictures.iter().map(|p| &p.version).collect();
    let payload = json!({"ask":"history.join","mode":plan.mode,"ids":ids,"if_unchanged":versions,"dry":dry});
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
                j.preview = Some(Err(why));
                s.failed_at("join-error");
            }
            Ok(reply) if dry => j.preview = Some(Ok(reply)),
            Ok(reply) => {
                let warning = field(&reply, "warning");
                s.notice = if warning.is_empty() { "Joined".into() } else { format!("Joined. {warning}") };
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

pub(super) fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    if event.key == Key::Escape {
        cancel(s, tx);
        return true;
    }
    false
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
    let direction = if to > 0 && (up || to + 1 == pictures.len()) { "up" } else { "down" };
    tx.focus_when_shown(format!("join-{direction}-{id}"), tx.by_keys());
    tx.scroll_into_view(format!("join-rows/{id}"));
    request(s, true);
}

fn picture(s: &Window, k: Look, i: usize, height: f32) -> El {
    let l = &s.library;
    let Some(j) = &l.join else { return el() };
    let Some(source) = j.plan.pictures.get(i) else { return el() };
    let id = source.id.as_str();
    let item = l.unchanged_picture(source);
    let title = item.map(|item| display_text(name(&item.meta))).unwrap_or_else(|| "Picture changed".into());
    let mut thumb = el().size(186., height - 12.).clip_rounded(5.).fill(k.mat).role("image").label(title.clone());
    if let (Some(cache), Some(item)) = (&s.cache, item) {
        thumb = l.paint(thumb, &l.thumbnail(cache, item), k);
    }
    let mut line = row()
        .key(format!("join-row-{id}"))
        .animate_layout()
        .motion(motion::ENTER)
        .center_y()
        .gap(14.)
        .w_full()
        .h(height)
        .child(k.label(&(i + 1).to_string(), k.soft, 13., 500.).font(k.text(13., 500.).mono()).w(28. * k.scale))
        .child(thumb)
        .child(k.label(&title, k.ink, 14., 500.).truncate_middle().help_when_truncated(title.clone()).min_w(0.).grow(1.));
    for (direction, label, art, up) in [("up", "Move up", &icons::CHEVRONUP, true), ("down", "Move down", &icons::CHEVRONDOWN, false)] {
        let target = id.to_owned();
        let disabled = j.applying || if up { i == 0 } else { i + 1 == j.plan.pictures.len() };
        let action = ui::control(k, &format!("join-{direction}-{id}"), label, move |s, tx| reorder(s, tx, &target, up))
            .label(format!("{label} · {} · {title}", i + 1))
            .tab_always(true)
            .px(6.)
            .gap(4.)
            .child(icon(art, 16.).color(k.ink).a11y_hidden())
            .child(k.label(label, k.ink, 13., 500.).a11y_hidden())
            .opacity(if disabled { 0.35 } else { 1. })
            .disabled(disabled);
        line = line.child(action);
    }
    line
}

pub(super) fn view(s: &Window, k: Look, j: &Join) -> El {
    let n = j.plan.pictures.len();
    let height = 88. + k.space();
    let controls = picture_choices(
        k,
        "join",
        "Layout",
        [("vertical", "Top to bottom"), ("horizontal", "Side by side"), ("stitch", "Stitch overlaps")],
        j.plan.mode,
        j.applying,
        |s, mode| {
            let Some(j) = s.library.join.as_mut().filter(|j| !j.applying && j.plan.mode != mode) else { return };
            j.plan.mode = mode;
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
            move |s: &Window, i| picture(s, k, i, height),
        )
        .virtual_rows_version((&j.plan.pictures, s.library.version(), height.to_bits(), j.applying))
        .virtual_overscan(0.25, 0.10);
    let mut body = col()
        .key("join-view")
        .w_full()
        .grow(1.)
        .min_h(0.)
        .px(24.)
        .pb(18.)
        .gap(12.)
        .child(k.label(&format!("Join {n} pictures"), k.ink, 18., 600.).role("heading"))
        .child(controls)
        .child(scroll("join-order").w_full().child(rows));
    let ready = matches!(j.preview, Some(Ok(_))) && !j.applying;
    let mut footer = row().w_full().center_y().gap(8.);
    if j.applying {
        footer = footer.child(k.status("Joining…", 13.).busy(true));
    } else {
        match &j.preview {
            Some(Ok(reply)) => {
                let dimensions = format!("{} × {} px", reply["w"], reply["h"]);
                footer = footer.child(k.status(&dimensions, 13.).key("join-size").font(k.text(13., 500.).mono()));
                let warning = field(reply, "warning");
                if !warning.is_empty() {
                    body = body.child(k.status(warning, 13.).key("join-warning").wrap());
                }
            }
            Some(Err(message)) => body = body.child(k.failure(message).key("join-error").wrap()),
            None => footer = footer.child(k.status("Checking…", 13.).busy(true)),
        }
    }
    body.child(
        footer
            .child(el().grow(1.))
            .child(button(k, "join-cancel", "Cancel", false, cancel).tab_always(true).disabled(j.applying).help_keys(["Esc"]))
            .child(button(k, "join-apply", "Join", true, |s, _| request(s, false)).tab_always(true).disabled(!ready).opacity(if ready {
                1.
            } else {
                0.35
            })),
    )
}
