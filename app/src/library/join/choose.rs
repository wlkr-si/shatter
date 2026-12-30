use super::*;

pub(super) struct Catalogue {
    items: Vec<Item>,
    positions: HashMap<Arc<str>, usize>,
}

pub(super) struct Picker {
    all: bool,
    loading: Option<Arc<()>>,
    reveal_on_load: bool,
    after: bool,
    choices: Vec<Picture>,
    current: usize,
    page: usize,
}

impl Picker {
    pub(super) fn state(&self) -> Value {
        json!({
            "action": if self.after { "add" } else { "replace" },
            "scope": if self.all { "all" } else { "results" },
            "loading": self.loading.is_some(),
            "id": self.choices.get(self.current).map_or("", |p|p.id.as_str()),
            "index": if self.choices.is_empty() {0} else {self.current+1},
            "count": self.choices.len(),
        })
    }

    fn reveal(&self, tx: &mut Tx) {
        tx.scroll_into_view(format!("join-picks/{}", self.choices[self.current].id));
        tx.focus_when_shown("join-confirm", tx.by_keys());
        tx.instant();
    }
}

fn filtered(l: &Library) -> bool {
    !l.displayed_query.trim().is_empty() || l.filters.iter().any(|f| !f.is_empty())
}

fn catalogue(l: &Library) -> Option<&Catalogue> {
    l.join.as_ref()?.catalogue.as_ref()
}

pub(super) fn position(l: &Library, id: &str, all: bool) -> Option<usize> {
    if all && let Some(catalogue) = catalogue(l) {
        return catalogue.positions.get(id).copied();
    }
    l.index(id)
}

pub(super) fn item<'a>(l: &'a Library, id: &str) -> Option<&'a Item> {
    if let Some(i) = l.index(id) {
        return Some(&l.items[i]);
    }
    let catalogue = catalogue(l)?;
    catalogue.items.get(*catalogue.positions.get(id)?)
}

pub(super) fn unchanged<'a>(l: &'a Library, value: &Picture) -> Option<&'a Item> {
    let item = item(l, &value.id)?;
    (item.image_version() == Some(value.version.as_str())).then_some(item)
}

pub(super) fn source(item: &Item) -> Picture {
    Picture { id: item.id().to_owned(), version: field(&item.meta, "image_version").to_owned() }
}

pub(super) fn options<'a>(l: &'a Library, plan: &'a Plan, all: bool) -> impl Iterator<Item = (usize, &'a Item)> {
    let present: BTreeSet<_> = plan.pictures.iter().map(|p| p.id.as_str()).collect();
    let catalogue = catalogue(l).filter(|_| all);
    let subset = if catalogue.is_some() { &[][..] } else { l.visible.as_slice() };
    let more = catalogue.map_or(&[][..], |c| c.items.as_slice());
    subset.iter().map(|&i| (i, &l.items[i])).chain(more.iter().enumerate()).filter(move |(_, item)| {
        item.modified.is_some() && item.meta["kind"] != "video" && !field(&item.meta, "image_version").is_empty() && !present.contains(item.id())
    })
}

pub(super) fn available(l: &Library, j: &Join) -> bool {
    filtered(l) || l.visible.len() > j.plan.pictures.len() && options(l, &j.plan, false).next().is_some()
}

fn make(l: &Library, j: &Join, after: bool, all: bool) -> Picker {
    let from = position(l, &j.plan.pictures[j.frame].id, all).unwrap_or_default();
    let mut best = usize::MAX;
    let mut current = 0;
    let mut choices = Vec::new();
    for (i, item) in options(l, &j.plan, all) {
        let distance = from.abs_diff(i);
        if distance < best {
            current = choices.len();
            best = distance;
        }
        choices.push(source(item));
    }
    Picker { after, all, choices, current, page: 1, loading: None, reveal_on_load: true }
}

fn scope(s: &mut Window, tx: &mut Tx, after: bool, all: bool) {
    let l = &s.library;
    let Some(j) = &l.join else { return };
    let load = all && filtered(l) && j.catalogue.is_none();
    let mut picker = if load {
        Picker { after, all, choices: Vec::new(), current: 0, page: 1, loading: Some(Arc::new(())), reveal_on_load: false }
    } else {
        make(l, j, after, all)
    };
    if !all && picker.choices.is_empty() {
        return scope(s, tx, after, true);
    }
    if !picker.choices.is_empty() {
        if let Some(old) = &j.choosing {
            picker.page = old.page;
        }
        picker.reveal_on_load = false;
        picker.reveal(tx);
    }
    let ticket = picker.loading.as_ref().map(Arc::downgrade);
    if let Some(j) = &mut s.library.join {
        j.next_frame = None;
        j.choosing = Some(picker);
    }
    tx.instant();
    let Some(ticket) = ticket else { return };
    let check = ticket.clone();
    s.dispatch(
        move || {
            let items = load_items("", "", true, || check.strong_count() > 0)?;
            let positions = items.iter().enumerate().map(|(i, item)| (item.id.clone(), i)).collect();
            Ok(Catalogue { items, positions })
        },
        move |s, result: Reply<Catalogue>| {
            let Some(_active) = ticket.upgrade() else { return };
            let Some(j) = &mut s.library.join else { return };
            match result {
                Ok(items) => j.catalogue = Some(items),
                Err(why) => {
                    j.choosing = None;
                    return s.fail(why);
                }
            }
            let l = &s.library;
            if let Some(j) = &l.join {
                let picker = make(l, j, after, true);
                if let Some(j) = &mut s.library.join {
                    j.choosing = Some(picker)
                }
            }
        },
    );
}

pub(super) fn open(s: &mut Window, tx: &mut Tx, after: bool) {
    let l = &s.library;
    let Some(j) = l.join.as_ref().filter(|j| !j.applying && j.choosing.is_none() && (!after || j.plan.pictures.len() < 128)) else { return };
    if available(l, j) {
        scope(s, tx, after, !filtered(l) || l.index(&j.plan.pictures[j.frame].id).is_none())
    }
}

fn pick(s: &mut Window, tx: &mut Tx, index: usize) {
    let Some(picker) = s.library.join.as_mut().and_then(|j| j.choosing.as_mut()) else { return };
    picker.current = index.min(picker.choices.len() - 1);
    picker.reveal(tx);
}

fn close(s: &mut Window, tx: &mut Tx, accept: bool) {
    let Some(j) = &s.library.join else { return };
    let Some(picker) = &j.choosing else { return };
    if accept {
        let Some(choice) = picker.choices.get(picker.current) else { return };
        if unchanged(&s.library, choice).is_none() {
            return s.fail(SELECTION_CHANGED.into());
        }
    }
    let Some(j) = &mut s.library.join else { return };
    let Some(mut picker) = j.choosing.take() else { return };
    if accept {
        j.remember();
        let choice = picker.choices.swap_remove(picker.current);
        if picker.after {
            j.frame += 1;
            j.plan.pictures.insert(j.frame, choice);
        } else {
            j.plan.pictures[j.frame] = choice;
        }
    }
    let id = &j.plan.pictures[j.frame].id;
    tx.scroll_into_view(format!("join-rows/{id}"));
    tx.focus_when_shown(format!("join-frame-{id}"), tx.by_keys());
    tx.instant();
    if accept {
        request(s, true);
    }
}

pub(super) fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(picker) = s.library.join.as_ref().and_then(|j| j.choosing.as_ref()) else { return false };
    if e.mods.cmd || e.mods.alt || e.mods.ctrl {
        return false;
    }
    if picker.choices.is_empty() && e.key != Key::Escape {
        return false;
    }
    match e.key {
        Key::Escape => close(s, tx, false),
        Key::Home => pick(s, tx, 0),
        Key::End => pick(s, tx, picker.choices.len() - 1),
        Key::PageUp => pick(s, tx, picker.current.saturating_sub(picker.page)),
        Key::PageDown => pick(s, tx, picker.current + picker.page),
        Key::Up | Key::Left => pick(s, tx, picker.current.saturating_sub(1)),
        Key::Down | Key::Right => pick(s, tx, picker.current + 1),
        Key::Enter if !tx.key_repeat() => close(s, tx, tx.focused() != Some("join-back")),
        _ => return false,
    }
    true
}

fn option(s: &Window, k: Look, i: usize, height: f32) -> El {
    let l = &s.library;
    let Some(j) = &l.join else { return el() };
    let Some(picker) = &j.choosing else { return el() };
    let Some(source) = picker.choices.get(i) else { return el() };
    let Some(item) = unchanged(l, source) else { return k.status(SELECTION_CHANGED, 13.) };
    let title = display_text(name(&item.meta));
    let mut thumb = el().size(66., height - 16.).shrink_by(0.).clip_rounded(4.).fill(k.mat).a11y_hidden();
    if let Some(cache) = &s.cache {
        let image = l.image(cache, item, &item.path, 260);
        thumb = thumb.pixels_fit(image.pixels(), SurfaceFit::Fit);
    }
    let selected = i == picker.current;
    row()
        .key(format!("join-pick-{}", source.id))
        .role("button")
        .label(title.clone())
        .a11y_selected(selected)
        .w_full()
        .h(height)
        .px(8.)
        .gap(10.)
        .center_y()
        .radius(6.)
        .fill(k.focus.alpha(if selected { 0.12 } else { 0. }))
        .feedback(k)
        .on_press(move |s: &mut Window, tx: &mut Tx| pick(s, tx, i))
        .child(thumb)
        .child(caption(k, l, j, Some(item), &title))
}

pub(super) fn view(s: &Window, k: Look, j: &Join, picker: &Picker, width: f32, height: f32) -> El {
    let verb = if picker.after { "Add after" } else { "Replace" };
    let noun = if j.plan.mode == "gif" { "frame" } else { "picture" };
    let title = format!("{verb} {noun} {}", j.frame + 1);
    let mut heading = row().w_full().center_y().gap(6.).child(k.label(&title, k.ink, 18., 600.).role("heading").grow(1.));
    let after = picker.after;
    if filtered(&s.library) {
        let has_matches = options(&s.library, &j.plan, false).next().is_some();
        for (all, key, title) in [(false, "join-results", "Current results"), (true, "join-all", "All pictures")] {
            let selected = all == picker.all;
            let disabled = !all && !has_matches;
            heading = heading.child(
                ui::control(k, key, title, move |s, tx| {
                    if !selected {
                        scope(s, tx, after, all)
                    }
                })
                .tab_always(true)
                .px(12.)
                .role("radio")
                .checked(selected)
                .fill(if selected { k.focus.alpha(0.15) } else { k.mat })
                .opacity(if disabled { 0.4 } else { 1. })
                .disabled(disabled)
                .child(k.label(title, if selected { k.focus } else { k.ink }, 13., 500.).a11y_hidden()),
            );
        }
    }
    let body = col()
        .key("join-picker")
        .w_full()
        .grow(1.)
        .min_h(0.)
        .px(24.)
        .pb(18.)
        .gap(12.)
        .child(el().key("join-state").label(j.state()).absolute(0., 0.).size(0., 0.).a11y_hidden())
        .child(heading);
    let cancel = button(k, "join-back", "Cancel", false, |s, tx| close(s, tx, false)).tab_always(true).help_keys(["Esc"]);
    if picker.choices.is_empty() {
        let message = if picker.loading.is_some() { k.working() } else { k.status("No other pictures", 14.).key("join-empty") };
        return body.child(el().w_full().grow(1.).center().child(message)).child(row().w_full().child(el().grow(1.)).child(cancel));
    }
    let choices = col()
        .key("join-picks")
        .growth(rune::GrowthSpec { spring: motion::ENTER, ..Default::default() })
        .w_full()
        .virtual_rows(
            picker.choices.len(),
            height,
            |s: &Window, i| {
                std::borrow::Cow::Borrowed(
                    s.library.join.as_ref().and_then(|j| j.choosing.as_ref()).and_then(|p| p.choices.get(i)).map_or("", |p| p.id.as_str()),
                )
            },
            move |s: &Window, i| el().w_full().h(height).child(option(s, k, i, height)),
        )
        .virtual_rows_version((s.library.version(), picker.all, picker.current, height.to_bits(), picker.choices.len(), &j.plan.pictures));
    let source = &picker.choices[picker.current];
    let path = picture_file(&s.library, source);
    let mut images = j.images.borrow_mut();
    images.clear();
    let mut preview = el().key("join-choice-preview").min_w(0.).grow(1.).h_full().fill(k.mat).clip_rounded(6.);
    if let (Some(cache), Some(path)) = (&s.cache, path) {
        let image = surface(cache, path, j.viewport[0], j.viewport[1]);
        preview = preview.pixels_fit(image.pixels(), SurfaceFit::Fit);
        images.push(image);
    } else {
        preview = preview.center().child(k.status(SELECTION_CHANGED, 13.));
    }
    let count = format!("{} of {}", picker.current + 1, picker.choices.len());
    let footer = row().w_full().center_y().gap(8.).child(k.label(&count, k.soft, 13., 500.).key("join-choice-count").grow(1.)).child(cancel).child(
        button(k, "join-confirm", if picker.after { "Add" } else { "Replace" }, true, |s, tx| close(s, tx, true))
            .tab_always(true)
            .disabled(path.is_none())
            .help_keys(["↩"]),
    );
    body.child(
        row()
            .w_full()
            .min_h(0.)
            .grow(1.)
            .gap(12.)
            .child(
                col().w(width).h_full().shrink_by(0.).child(
                    scroll("join-pick-list")
                        .w_full()
                        .on_layout_tx(move |s: &mut Window, [_, _, _, h], tx| {
                            if let Some(picker) = s.library.join.as_mut().and_then(|j| j.choosing.as_mut()) {
                                picker.page = ((h / height) as usize).saturating_sub(1).max(1);
                                if !picker.choices.is_empty() && std::mem::take(&mut picker.reveal_on_load) {
                                    picker.reveal(tx);
                                }
                            }
                        })
                        .child(choices),
                ),
            )
            .child(preview),
    )
    .child(footer)
}
