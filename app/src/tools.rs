use super::*;
use rune::{Align, Side};

#[derive(Default)]
pub struct Tools {
    menu: bool,
    network: Value,
}

impl Window {
    pub fn open_tools(&mut self) {
        self.tools.menu = false;
        self.run_quietly(|| line::ask(json!({"ask":"network.status"})), |s, reply| s.tools.network = reply);
    }
}

pub fn panel(s: &Window, k: Look) -> El {
    let active = s.tools.network["active"] == true;
    col()
        .key("tools")
        .w_full()
        .grow(1.)
        .px(24.)
        .pt(12.)
        .gap(16.)
        .child(k.label("Tools", k.ink, 21., 600.).role("heading"))
        .child(
            row()
                .w_full()
                .h(40.)
                .center_y()
                .justify_between()
                .child(k.label("Network watch", k.ink, 14., 500.))
                .child(k.label(if active { "Running" } else { "Idle" }, k.soft, 13., 400.)),
        )
}

pub fn library_button(s: &Window, k: Look) -> El {
    ui::control(k, "library-more", "Library menu", |s, tx| {
        s.capture_menu = false;
        s.tools.menu = !s.tools.menu;
        if s.tools.menu {
            tx.focus_when_shown("open-tools", true);
        }
    })
    .expanded(s.tools.menu)
    .w(30.)
    .child(k.label("···", k.ink, 20., 600.).a11y_hidden())
}

pub fn library_menu(s: &Window, k: Look) -> Option<El> {
    (s.page == "Library" && s.tools.menu && !s.capture_menu).then(|| {
        col()
            .key("library-menu")
            .role("menu")
            .label("Library menu")
            .focus_return("library-more")
            .w(156. * k.scale.min(2.))
            .padding(5.)
            .fill(k.page)
            .panel(k, 1., 0.)
            .border(1., k.line)
            .clip_rounded(8.)
            .anchored("library-more", Side::Bottom, Align::End, 6.)
            .on_any_press(|s: &mut Window, _, p, _| {
                if (p.x < 0. || p.y < 0. || p.x > p.w || p.y > p.h) && p.window_y >= 52. {
                    s.tools.menu = false;
                }
            })
            .child(
                ui::control(k, "open-tools", "Tools", |s, _| s.go("Tools"))
                    .role("menuitem")
                    .w_full()
                    .px(9.)
                    .justify_start()
                    .child(k.label("Tools", k.ink, 13., 500.).a11y_hidden()),
            )
    })
}

pub fn close_menu(s: &mut Window, tx: &mut Tx) -> bool {
    if !s.tools.menu {
        return false;
    }
    s.tools.menu = false;
    tx.focus("library-more", true);
    true
}
