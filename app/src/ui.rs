use super::*;
use rune::{Align, Color, ScrollSpec, TextStyle, text, text_input};

#[derive(Clone, Copy, Default)]
struct Appearance {
    dark: Option<bool>,
    accent: Option<Color>,
    roomy: bool,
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
        self.label(name, self.soft, size, 400.).role("status")
    }

    pub fn working(self) -> El {
        self.status("Working…", 12.).key("working")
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

pub fn format_name(format: &str) -> String {
    if format == "webp" { "WebP".into() } else { format.to_uppercase() }
}

pub fn undo(k: Look, key: &str, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    button(k, key, "Undo removal", false, act).panel(k, 0.5, 0.)
}
