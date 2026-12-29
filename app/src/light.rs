use super::*;
use rune::{Pixels, el};
use std::cell::LazyCell;
use std::thread::LocalKey;

type Art = Option<(Pixels, [f32; 2])>;
type Pair = [LazyCell<Art>; 2];

fn decode(bytes: &[u8]) -> Art {
    let (w, h, rgba) = rune::image::png_rgba_bytes_srgb(bytes)?;
    Some((Pixels::from_rgba(w, h, rgba), [w as f32 / 2., h as f32 / 2.]))
}

macro_rules! pair {
    ($name:literal) => {
        [
            LazyCell::new(|| decode(include_bytes!(concat!("../assets/astral/", $name, "-day.png")))),
            LazyCell::new(|| decode(include_bytes!(concat!("../assets/astral/", $name, "-night.png")))),
        ]
    };
}

std::thread_local! {
    static GRAIN: Pair = const { pair!("even") };
    static PAGE: Pair = const { pair!("page") };
    static CARD: Pair = const { pair!("card") };
}

fn draw(k: Look, pair: &'static LocalKey<Pair>, strength: f32, place: impl FnOnce(&Pixels, [f32; 2]) -> El) -> El {
    let art = pair.with(|pair| pair[usize::from(k.dark)].as_ref().filter(|_| strength > 0.).map(|(pixels, size)| place(pixels, *size).opacity(strength)));
    art.unwrap_or_else(|| el().absolute(0., 0.)).inert().a11y_hidden()
}

fn corner(k: Look, pair: &'static LocalKey<Pair>) -> El {
    draw(k, pair, k.highlight, |pixels, [w, h]| el().pin(None, None, Some(0.), Some(0.)).size(w, h).pixels(pixels))
}

pub fn grain(k: Look) -> El {
    draw(k, &GRAIN, k.grain, |pixels, size| el().pin(Some(0.), Some(0.), Some(0.), Some(0.)).pixels_tile(pixels, size))
}

pub fn page(k: Look) -> El {
    corner(k, &PAGE)
}

pub fn card(k: Look) -> El {
    corner(k, &CARD)
}
