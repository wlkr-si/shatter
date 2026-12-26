use super::*;
use rune::{Drag, Phase};

static CHOOSE: rune::Icon = rune::Icon {
    name: "shatter-columns",
    view: 24.,
    body: r#"<rect x="3" y="4" width="18" height="16" rx="2" stroke="currentColor" stroke-width="1.8" fill="none"/><path d="M9 4v16M15 4v16" stroke="currentColor" stroke-width="1.8"/>"#,
};

const COLUMNS: [&str; 8] = ["name", "title", "size", "app", "tags", "time", "source", "notes"];

impl Window {
    pub(super) fn library_setting(&mut self, key: &'static str, value: Value) {
        self.library.prefs_generation = self.library.prefs_generation.wrapping_add(1);
        self.library.prefs[key] = value.clone();
        self.run(move || ask(json!({"ask":"settings.set","key":key,"value":value})), |_, _| {});
    }
}

impl Library {
    pub(super) fn list(&self) -> bool {
        self.prefs["library_view"] == "list"
    }
    fn fields(&self) -> Vec<(&str, f32)> {
        field(&self.prefs, "library_columns")
            .split(',')
            .filter_map(|col| {
                let (key, value) = col.split_once(':')?;
                Some((key, value.parse().ok()?))
            })
            .collect()
    }
    fn sizes(&self, w: f32) -> Vec<(&str, f32)> {
        let mut cols = self.fields();
        let scale = ((w - 158.) / cols.iter().map(|c| c.1).sum::<f32>()).min(1.);
        for c in &mut cols {
            c.1 = (c.1 * scale).floor();
        }
        let spare = w - 158. - cols.iter().map(|c| c.1).sum::<f32>();
        if let Some(name) = cols.iter_mut().find(|c| c.0 == "name") {
            name.1 += spare;
        }
        cols
    }
}

pub(super) fn switch(l: &Library, k: Look) -> El {
    let list = l.list();
    let (key, title, art) = if list { ("show-grid", "Grid view", &icons::GRID2X2) } else { ("show-list", "List view", &icons::LISTORDERED) };
    glyph(k, key, title, art, move |s, tx| {
        tx.scroll_to_instant("captures", 0., 0.);
        s.library_setting("library_view", json!(if list { "grid" } else { "list" }));
    })
}

fn cell(item: &Item, key: &str) -> String {
    let v = &item.meta;
    match key {
        "name" => name(v).into(),
        "time" => item.time.clone(),
        "tags" => rows(v, "tags").iter().filter_map(Value::as_str).filter(|tag| *tag != "favorite").collect::<Vec<_>>().join(", "),
        "size" => format!("{} × {}", v["w"], v["h"]),
        _ => field(v, key).to_owned(),
    }
}

fn column_value(fields: &[(&str, f32)]) -> Value {
    json!(fields.iter().map(|(key, width)| format!("{key}:{width}")).collect::<Vec<_>>().join(","))
}

fn label(key: &str) -> String {
    let mut text = key.to_owned();
    text[..1].make_ascii_uppercase();
    text
}

pub(super) fn header(l: &Library, k: Look, w: f32) -> El {
    let mut line = row().w_full().pl(118.).pr(40.).h(34.).center_y();
    let columns = l.sizes(w);
    let flexible = columns.iter().position(|c| c.0 == "name");
    let count = columns.len();
    for (index, (key, width)) in columns.into_iter().enumerate() {
        let after = flexible.is_some_and(|i| i <= index);
        let target = index + usize::from(after);
        let title = label(key);
        let slider = target < count;
        let stored = l.fields();
        let (resize_name, resize_width) = stored.get(target).copied().unwrap_or((key, width));
        line = line.child(
            row().w(width).center_y().pl(8.).child(k.label(&title, k.soft, 12., 500.).grow(1.).min_w(0.).truncate()).child(
                el().key(format!("width-{key}"))
                    .label(format!("Resize {}", label(resize_name)))
                    .role("slider")
                    .focusable(slider)
                    .range_value(f64::from(resize_width), 64., 480.)
                    .range_step(1.)
                    .size(if slider { 12. } else { 0. }, 24.)
                    .center()
                    .hover_group()
                    .child(el().w(1.).h(14.).fill(k.soft).group_opacity(0., 1.))
                    .on_step(move |s: &mut Window, n, tx| {
                        let mut fields = s.library.fields();
                        let Some((_, width)) = fields.get_mut(target) else { return };
                        *width = (*width + n as f32).round().clamp(64., 480.);
                        let value = column_value(&fields);
                        tx.instant();
                        s.library_setting("library_columns", value);
                    })
                    .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
                        let mut fields = s.library.fields();
                        let Some((_, w)) = fields.get_mut(target) else { return };
                        if d.phase == Phase::Down {
                            d.data = *w;
                        }
                        *w = (d.data
                            + if d.cancelled() {
                                0.
                            } else if after {
                                -d.dx
                            } else {
                                d.dx
                            })
                        .round()
                        .clamp(64., 480.);
                        let value = column_value(&fields);
                        tx.instant();
                        if d.phase == Phase::Up && !d.cancelled() {
                            s.library_setting("library_columns", value);
                        } else {
                            s.library.prefs["library_columns"] = value;
                        }
                    }),
            ),
        );
    }
    line.child(el().grow(1.)).child(glyph(k, "columns", "Columns", &CHOOSE, |s, _| s.library.choose_columns ^= true))
}
pub(super) fn menu(l: &Library, k: Look) -> El {
    let mut menu = col()
        .w(164.)
        .padding(6.)
        .gap(2.)
        .fill(k.page)
        .radius(8.)
        .border(1., k.line)
        .anchored("columns", rune::Side::Bottom, rune::Align::End, 4.)
        .panel(k, 0., 0.)
        .key("column-menu")
        .role("listbox")
        .on_any_press(|s: &mut Window, _, p, _| {
            if p.x < 0. || p.y < 0. || p.x > p.w || p.y > p.h {
                s.library.choose_columns = false;
            }
        });
    for key in COLUMNS {
        let checked = l.fields().iter().any(|f| f.0 == key);
        let title = label(key);
        menu = menu.child(
            ui::control(k, &format!("column-{key}"), &title, move |s, _| {
                let mut cols = s.library.fields();
                if checked {
                    cols.retain(|v| v.0 != key)
                } else {
                    cols.push((key, 120.))
                }
                if !cols.is_empty() {
                    s.library_setting("library_columns", column_value(&cols));
                }
            })
            .w_full()
            .justify_start()
            .px(8.)
            .gap(8.)
            .a11y_selected(checked)
            .child(icon(&icons::CHECK, 14.).color(k.focus).opacity(if checked { 1. } else { 0. }))
            .child(k.label(&title, k.ink, 13., 500.)),
        );
    }
    menu
}

pub(super) fn row_item(s: &Window, k: Look, item: &Item, w: f32, [tile, face, select, details, star]: [El; 5]) -> El {
    let selected = s.library.picks.contains(item.id());
    let mut line = row().w(w).h(50.).center_y().hover_group().radius(6.).fill(if selected { k.focus.alpha(0.09) } else { k.page }).hover(k.mat);
    let mut cells = row().w(w).h(50.).pl(94.).center_y().inert();
    if item.current() {
        for (key, width) in s.library.sizes(w) {
            cells = cells.child(
                row().w(width).px(8.).child(k.label(&display_text(&cell(item, key)), if key == "name" { k.ink } else { k.soft }, 13., 500.).min_w(0.).truncate()),
            );
        }
    }
    line = line.child(tile.size(w, 50.).child(face.absolute(32., 5.).size(60., 40.)).child(cells));
    line.child(select.absolute(2., 12.).group_opacity(1., 1.))
        .child(star.absolute(w - 62., 12.))
        .child(details.absolute(w - 30., 12.).group_opacity(1., 1.))
}

pub(super) fn scrollbar(l: &Library, k: Look, free: f32) -> El {
    let [offset, max, height] = l.bar;
    let width = l.prefs["library_scrollbar"].as_f64().unwrap_or_default() as f32;
    if width <= 0. || max <= 0. || height <= 28. {
        return el().size(0., 0.);
    }
    let h = (height * height / (height + max)).max(28.);
    let top = offset.clamp(0., max) / max * (height - h);
    el().key("library-scrollbar")
        .role("slider")
        .label("Scroll captures")
        .focusable(true)
        .range_value(f64::from(offset.clamp(0., max)), 0., f64::from(max))
        .range_step(50.)
        .on_step(move |_: &mut Window, n, tx| tx.scroll_to_instant("captures", 0., (offset + n as f32 * 50.).clamp(0., max)))
        .absolute(free + 48. - width - 5., 0.)
        .size(width, height)
        .child(el().absolute(0., top).size(width, h).radius(width / 2.).fill(k.soft.alpha(0.55)).inert())
        .on_drag(move |_: &mut Window, d: &mut Drag, tx| {
            if d.phase == Phase::Down {
                d.data = if d.y >= top && d.y <= top + h { d.y - top } else { h / 2. };
            }
            tx.scroll_to_instant("captures", 0., ((d.y - d.data) / (height - h)).clamp(0., 1.) * max)
        })
}
