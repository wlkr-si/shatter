use super::*;
use rune::{Align, Color, ScrollSpec, TextStyle, text, text_input};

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
}
impl Look {
    pub fn new(dark: bool, scale: f32, reduced: bool) -> Self {
        let shade = |day: &str, night: &str| rune::hex(if dark { night } else { day }).unwrap();
        Self {
            scale: scale.max(1.),
            reduced,
            page: shade("#ffffff", "#010101"),
            mat: shade("#f7f7f7", "#0a0a0a"),
            ink: shade("#010101", "#f7f7f7"),
            soft: shade("#696969", "#a0a0a0"),
            line: shade("#ebebeb", "#262626"),
            danger: shade("#b42318", "#ff938a"),
            focus: shade("#087d3d", "#33f282"),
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

    pub fn field_height(self) -> f32 {
        32_f32.max(17. * self.scale + 8.)
    }
}
pub fn control(k: Look, key: &str, name: &str, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    row().key(key.to_owned()).label(name.to_owned()).role("button").feedback(k).h(30_f32.max(17. * k.scale + 6.)).center().radius(6.).on_press(act)
}
pub fn button(k: Look, key: &str, name: &str, primary: bool, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    let button = control(k, key, name, act);
    let button = if primary { button.hover(k.page.alpha(0.10)).press(k.page.alpha(0.16)) } else { button };
    button
        .px(12.)
        .fill(if primary { k.ink } else { k.ink.alpha(0.055) })
        .child(k.label(name, if primary { k.page } else { k.ink }, 13., 500.).a11y_hidden())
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
