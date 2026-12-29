use super::*;
use rune::{Align, Color, ScrollSpec, TextStyle, text, text_input};

pub fn transparency() -> &'static rune::Pixels {
    static TILE: std::sync::OnceLock<rune::Pixels> = std::sync::OnceLock::new();
    TILE.get_or_init(|| {
        let mut alpha = vec![0; 16 * 16 * 4];
        for (index, pixel) in alpha.as_chunks_mut::<4>().0.iter_mut().enumerate() {
            if (index % 16 < 8) == (index / 16 < 8) {
                pixel.fill(255);
            }
        }
        rune::Pixels::from_rgba(16, 16, alpha)
    })
}

#[derive(Clone, Copy)]
pub struct KeyCursor {
    pub at: [f32; 2],
    pub start: Option<[f32; 2]>,
}

impl KeyCursor {
    pub fn center(size: [f32; 2]) -> Self {
        Self { at: size.map(|x| x / 2.), start: None }
    }

    pub fn move_by_key(&mut self, event: &KeyEvent, low: [f32; 2], high: [f32; 2]) -> bool {
        let step = if event.mods.shift { 10. } else { 1. };
        let delta = match event.key {
            Key::Left => [-step, 0.],
            Key::Right => [step, 0.],
            Key::Up => [0., -step],
            Key::Down => [0., step],
            _ => return false,
        };
        self.at = std::array::from_fn(|i| (self.at[i] + delta[i]).clamp(low[i], high[i].max(low[i])));
        true
    }

    pub fn view(
        stage: El,
        k: Look,
        cursor: Option<Self>,
        position: impl FnOnce([f32; 2]) -> [f32; 2],
        key: impl Fn(&mut Window, &KeyEvent, &mut Tx) -> bool + Copy + 'static,
    ) -> El {
        let stage = stage
            .role("button")
            .focusable(true)
            .focus_ring(2., -2., k.focus)
            .help("Arrows move, Shift moves ten, Return starts or finishes, Escape cancels")
            .on_key(key)
            .on_press(move |s: &mut Window, tx: &mut Tx| {
                if cursor.is_some() {
                    key(s, &KeyEvent { key: Key::Enter, mods: Default::default() }, tx);
                }
            });
        let Some(cursor) = cursor else { return stage };
        let [x, y] = position(cursor.at);
        let action = if cursor.start.is_some() { "finish" } else { "start" };
        let mut shape = rune::Shape::new();
        for (width, color) in [(3., Color::BLACK), (1., Color::WHITE)] {
            shape = shape.stroke([[0., 10.], [20., 10.]], width, color).stroke([[10., 0.], [10., 20.]], width, color);
        }
        stage
            .a11y_value(format!("X {x:.0}, Y {y:.0}, Return to {action}"))
            .child(rune::canvas(shape).absolute(cursor.at[0] - 10., cursor.at[1] - 10.).size(20., 20.).inert().a11y_hidden())
    }
}

#[derive(Clone, Copy, Default)]
struct Appearance {
    dark: Option<bool>,
    accent: Option<Color>,
    roomy: bool,
    grain: f32,
    highlight: f32,
}

impl Appearance {
    fn update(&mut self, key: &str, value: &Value) {
        match key {
            "appearance" => {
                self.dark = match value.as_str() {
                    Some("light") => Some(false),
                    Some("dark") => Some(true),
                    _ => None,
                }
            }
            "accent" => self.accent = value.as_str().and_then(rune::hex),
            "ui_spacing" => self.roomy = value == "roomy",
            "window_grain" => self.grain = value.as_f64().unwrap_or_default() as f32 / 100.,
            "window_highlight" => self.highlight = value.as_f64().unwrap_or_default() as f32 / 100.,
            _ => {}
        }
    }

    fn from_settings(reply: &Value) -> Self {
        let mut appearance = Self::default();
        if let Some(rows) = reply["settings"].as_array() {
            for row in rows {
                appearance.update(line::field(row, "key"), &row["value"]);
            }
        }
        appearance
    }
}

std::thread_local! {
    static APPEARANCE: std::cell::Cell<Appearance> = std::cell::Cell::default();
}

pub fn appearance_settings(reply: &Value) {
    APPEARANCE.set(Appearance::from_settings(reply));
}

pub fn appearance_setting(key: &str, value: &Value) {
    APPEARANCE.with(|stored| {
        let mut appearance = stored.get();
        appearance.update(key, value);
        stored.set(appearance);
    });
}

fn readable_accent(color: Color, dark: bool) -> Color {
    let luminance = |c: Color| 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    let surface = rune::hex(if dark { "#262626" } else { "#ebebeb" }).unwrap();
    let limit = if dark { (luminance(surface) + 0.05) * 5.5 - 0.05 } else { (luminance(surface) + 0.05) / 5.5 - 0.05 };
    let actual = luminance(color);
    if dark && actual < limit {
        let light = (limit - actual) / (1. - actual);
        Color { r: color.r + (1. - color.r) * light, g: color.g + (1. - color.g) * light, b: color.b + (1. - color.b) * light, a: 1. }
    } else if !dark && actual > limit {
        let shade = limit / actual;
        Color { r: color.r * shade, g: color.g * shade, b: color.b * shade, a: 1. }
    } else {
        color
    }
}

#[derive(Clone, Copy)]
pub struct Look {
    pub dark: bool,
    pub grain: f32,
    pub highlight: f32,
    pub page: Color,
    pub mat: Color,
    pub ink: Color,
    pub soft: Color,
    pub line: Color,
    pub focus: Color,
    pub danger: Color,
    pub scale: f32,
    pub reduced: bool,
    pub roomy: bool,
}
impl Look {
    pub fn new(dark: bool, scale: f32, reduced: bool) -> Self {
        let appearance = APPEARANCE.get();
        let explicit = rune::is_headless() && std::env::args().any(|arg| arg == "--theme");
        let dark = if explicit { dark } else { appearance.dark.unwrap_or(dark) };
        let shade = |day: &str, night: &str| rune::hex(if dark { night } else { day }).unwrap();
        Self {
            dark,
            grain: appearance.grain,
            highlight: appearance.highlight,
            scale: scale.max(1.),
            reduced,
            roomy: appearance.roomy,
            page: shade("#ffffff", "#010101"),
            mat: shade("#f7f7f7", "#0a0a0a"),
            ink: shade("#010101", "#f7f7f7"),
            soft: shade("#696969", "#a0a0a0"),
            line: shade("#ebebeb", "#262626"),
            danger: shade("#b42318", "#ff938a"),
            focus: appearance.accent.map_or_else(|| shade("#087d3d", "#33f282"), |accent| readable_accent(accent, dark)),
        }
    }
    pub fn text(self, size: f32, weight: f32) -> TextStyle {
        TextStyle::new(size * self.scale, weight)
    }

    pub fn label(self, name: &str, c: Color, size: f32, weight: f32) -> El {
        text(name.to_owned()).font(self.text(size, weight)).color(c)
    }

    pub fn input(self, edit: &TextEdit, size: f32) -> El {
        text_input(edit, self.text(size, 400.))
            .single_line()
            .hover(self.ink.alpha(0.035))
            .hover_motion(motion::EXIT, motion::EXIT)
            .press(self.ink.alpha(0.07))
            .press_motion(motion::PRESS, motion::PRESS)
            .focus_ring(2., 2., self.focus)
            .radius(4.)
            .min_h(24.)
            .align_y(Align::Center)
            .color(self.ink)
    }

    pub fn entry(self, edit: &TextEdit, key: impl Into<String>, name: &str) -> El {
        self.input(edit, 13.).key(key.into()).label(name.to_owned()).w_full()
    }

    pub fn prompted(self, edit: &TextEdit, key: impl Into<String>, name: &str) -> El {
        self.entry(edit, key, name).placeholder(name.to_owned(), self.soft)
    }

    pub fn field(self, input: El) -> El {
        input.h(self.field_height()).px(8.).radius(6.).fill(self.mat).border(1., self.line)
    }

    pub fn status(self, name: &str, size: f32) -> El {
        self.label(name, self.soft, size, 400.).role("status").live_region(rune::LiveRegion::Polite)
    }

    pub fn failure(self, message: &str) -> El {
        self.label(message, self.danger, 13., 500.).role("alert").live_region(rune::LiveRegion::Assertive)
    }

    pub fn working(self) -> El {
        self.status("Working…", 12.).key("working").busy(true)
    }

    pub fn space(self) -> f32 {
        if self.roomy { 6. } else { 0. }
    }

    pub fn field_height(self) -> f32 {
        32_f32.max(17. * self.scale + 8.) + self.space()
    }
}
pub fn control(k: Look, key: &str, name: &str, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    row()
        .key(key.to_owned())
        .label(name.to_owned())
        .role("button")
        .feedback(k)
        .h(30_f32.max(17. * k.scale + 6.) + k.space())
        .center()
        .radius(6.)
        .on_press(act)
}
pub fn button(k: Look, key: &str, name: &str, primary: bool, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    let button = control(k, key, name, act);
    let button = if primary { button.hover(k.page.alpha(0.10)).press(k.page.alpha(0.16)) } else { button };
    button
        .px(12.)
        .fill(if primary { k.ink } else { k.ink.alpha(0.055) })
        .child(k.label(name, if primary { k.page } else { k.ink }, 13., 500.).a11y_hidden())
}
pub fn popup(k: Look, body: El, x: f32, outside: fn(&mut Window, f32)) -> El {
    body.panel(k, x, 0.)
        .padding(5.)
        .gap(2.)
        .fill(k.page)
        .radius(8.)
        .border(1., k.line)
        .on_any_press(move |s: &mut Window, _, p, _| {
            if p.x < 0. || p.y < 0. || p.x > p.w || p.y > p.h {
                outside(s, p.window_y)
            }
        })
}

pub fn menu_item(k: Look, key: &str, title: &str, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    control(k, key, title, act).role("menuitem").w_full().px(8.).justify_start()
}

pub fn scroll(key: &str) -> El {
    col().key(key.to_owned()).grow(1.).min_h(0.).min_w(0.).scroll(ScrollSpec::default()).scroll_edge_fade(12.)
}

pub fn glyph(k: Look, key: &str, name: &str, art: &'static rune::Icon, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    control(k, key, name, act).size(30., 30.).help(name.to_owned()).child(rune::icon(art, 16.).color(k.ink).a11y_hidden())
}

pub fn art(k: Look, art: &'static icons::Art, size: f32, on: bool) -> El {
    if on { rune::icon(&art.solid, size).color(k.focus) } else { rune::icon(&art.color, size) }.a11y_hidden()
}

pub fn format_name(format: &str) -> String {
    if format == "webp" { "WebP".into() } else { format.to_uppercase() }
}

pub fn undo(k: Look, key: &str, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    button(k, key, "Undo removal", false, act).panel(k, 0.5, 0.)
}

pub fn field_box(k: Look, w: f32, field: El) -> El {
    k.field(field).w(w).min_w(w).px(10.)
}

pub(super) fn choice_panel(k: Look, key: &str, title: &str, actions: El, close: El) -> El {
    col()
        .w_full()
        .gap(10.)
        .key(key.to_owned())
        .child(row().w_full().center_y().justify_between().child(k.label(title, k.ink, 16., 600.).role("heading")).child(close))
        .child(actions)
}

pub const PAGE_SIZE: usize = 25;

#[derive(Default)]
pub struct Directory {
    pub query: TextEdit,
    pub start: usize,
}

impl Directory {
    pub fn matches<'a>(&self, names: impl Iterator<Item = &'a str>) -> Vec<usize> {
        let needle = self.query.text.trim().to_lowercase();
        names.enumerate().filter_map(|(i, name)| (needle.is_empty() || name.to_lowercase().contains(&needle)).then_some(i)).collect()
    }

    pub fn toolbar(&self, k: Look, key: &'static str, count: usize, edit: fn(&mut Window) -> &mut Directory, change: fn(&mut Window)) -> El {
        let input = k
            .prompted(&self.query, format!("search-{key}"), &format!("Search {key}"))
            .spellcheck(false)
            .on_edit(move |s: &mut Window| &mut edit(s).query)
            .on_input_change(move |s: &mut Window, _| {
                edit(s).start = 0;
                change(s);
            });
        let start = self.start;
        let count_label = if count == 0 {
            "No matches".into()
        } else if count == 1 {
            "1 match".into()
        } else {
            format!("{}–{} of {count}", start + 1, (start + PAGE_SIZE).min(count))
        };
        let mut bar =
            row().w_full().gap(8.).center_y().child(field_box(k, 0., input).grow(1.)).child(k.status(&count_label, 13.));
        for (dir, title, icon, target, disabled) in [
            ("previous", "Previous", &icons::CHEVRONLEFT, start.saturating_sub(PAGE_SIZE), start == 0),
            ("next", "Next", &icons::CHEVRONRIGHT, start + PAGE_SIZE, start + PAGE_SIZE >= count),
        ] {
            bar = bar.child(
                glyph(k, &format!("{key}-{dir}"), title, icon, move |s, _| {
                    edit(s).start = target;
                    change(s);
                })
                .disabled(disabled)
                .opacity(if disabled { 0.4 } else { 1. }),
            );
        }
        bar
    }
}

pub fn page_header(k: Look, title: &str, extra: El) -> El {
    let title = library_text(title);
    row()
        .w_full()
        .min_h(52.)
        .gap(12.)
        .center_y()
        .justify_between()
        .child(k.label(&title, k.ink, 21., 600.).role("heading").min_w(0.).truncate_middle().help_when_truncated(title))
        .child(extra.shrink_by(0.))
}

pub fn page_body(key: &str, header: El, body: El) -> El {
    col().key(format!("page-{key}")).w_full().grow(1.).min_h(0.).child(header).child(scroll(key).mx(-6.).px(6.).pt(10.).pb(32.).child(body))
}

pub fn page(k: Look, title: &str, extra: El, body: El) -> El {
    page_body(&format!("scroll-{}", title.to_lowercase()), page_header(k, title, extra), body)
}

pub fn column(width: f32) -> f32 {
    (width * 0.45).min(360.)
}
