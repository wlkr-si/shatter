use super::*;
use rune::{Color, ScrollSpec, TextStyle, text};

#[derive(Clone, Copy)]
pub struct Look {
    pub page: Color,
    pub mat: Color,
    pub ink: Color,
    pub soft: Color,
    pub line: Color,
    pub focus: Color,
    pub danger: Color,
}
impl Look {
    pub fn new(dark: bool) -> Self {
        let shade = |day: &str, night: &str| rune::hex(if dark { night } else { day }).unwrap();
        Self {
            page: shade("#ffffff", "#010101"),
            mat: shade("#f7f7f7", "#0a0a0a"),
            ink: shade("#010101", "#f7f7f7"),
            soft: shade("#696969", "#a0a0a0"),
            line: shade("#ebebeb", "#262626"),
            danger: shade("#b42318", "#ff938a"),
            focus: shade("#087d3d", "#33f282"),
        }
    }
}
pub fn label(name: &str, c: Color, size: f32, weight: f32) -> El {
    text(name.to_owned()).font(TextStyle::new(size, weight)).color(c)
}
pub fn control(k: Look, key: &str, name: &str, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    row()
        .key(key.to_owned())
        .label(name.to_owned())
        .role("button")
        .focusable(true)
        .press_on_return()
        .h(30.)
        .center()
        .radius(6.)
        .hover(k.ink.alpha(0.07))
        .press_scale(0.97)
        .on_press(act)
}
pub fn button(k: Look, key: &str, name: &str, primary: bool, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    control(k, key, name, act)
        .px(12.)
        .fill(if primary { k.ink } else { k.ink.alpha(0.055) })
        .child(label(name, if primary { k.page } else { k.ink }, 13., 500.).a11y_hidden())
}
pub fn scroll(key: &str) -> El {
    col().key(key.to_owned()).grow(1.).min_h(0.).min_w(0.).scroll(ScrollSpec::default()).scroll_edge_fade(12.)
}

pub fn glyph(k: Look, key: &str, name: &str, art: &'static rune::Icon, act: impl Fn(&mut Window, &mut Tx) + 'static) -> El {
    control(k, key, name, act).w(30.).help(name.to_owned()).child(rune::icon(art, 16.).color(k.ink).a11y_hidden())
}
