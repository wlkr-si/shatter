use super::*;
use rune::{Spring, Transition, Vec2};

const fn response(seconds: f32) -> Spring {
    Spring::from_omega_zeta(9.25 / seconds, 1.)
}

pub const FLIGHT: Spring = response(0.170);
pub const PRESS: Spring = response(0.125);
pub const ENTER: Spring = response(0.160);
pub const EXIT: Spring = response(0.100);

pub trait Motion {
    fn picture(self, id: &str) -> Self;
    fn feedback(self, k: Look) -> Self;
    fn panel(self, k: Look, x: f32, y: f32) -> Self;
}

impl Motion for El {
    fn picture(self, id: &str) -> Self {
        self.key(format!("picture-{id}"))
            .matched(id.to_owned())
            .matched_motion(FLIGHT)
            .transition(Transition::opacity())
            .transition_motion(EXIT, EXIT)
    }
    fn feedback(self, k: Look) -> Self {
        self.focusable(true)
            .press_on_return()
            .hover(k.ink.alpha(0.07))
            .hover_motion(EXIT, EXIT)
            .press(k.ink.alpha(0.12))
            .press_scale(if k.reduced { 1. } else { 0.97 })
            .press_motion(PRESS, PRESS)
    }

    fn panel(self, k: Look, x: f32, y: f32) -> Self {
        let anchor = Vec2::new(x, y);
        let transition = if k.reduced {
            Transition::opacity()
        } else {
            Transition::asymmetric(Transition::scale_anchor(0.95, anchor), Transition::scale_anchor(0.96, anchor))
        };
        self.transition(transition).transition_motion(if k.reduced { EXIT } else { ENTER }, EXIT).enter_in_instant()
    }
}
