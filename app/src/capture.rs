use super::*;
use line::ask;
use rune::{Align, Side};
use std::time::Duration;

pub(super) fn toggle(s: &mut Window, tx: &mut Tx) {
    s.capture_menu = !s.capture_menu;
    if s.capture_menu {
        tools::close_menu(s, tx);
        tx.focus_when_shown("capture-region", true);
    }
}

pub fn button_bar(s: &Window, k: Look) -> El {
    if s.library.denied && s.page == "Library" {
        return rune::el();
    }
    let mut actions = row().center_y().gap(12.);
    if s.pending > 0 {
        actions = actions.child(k.label("Working…", k.soft, 12., 400.).role("status").key("working"))
    }
    actions.child(
        ui::control(k, "capture", "Capture", toggle)
            .expanded(s.capture_menu)
            .px(11.)
            .gap(6.)
            .fill(k.ink.alpha(0.06))
            .child(rune::icon(&icons::FOCUS, 15.).color(k.ink))
            .child(k.label("Capture", k.ink, 13., 500.))
            .child(rune::icon(&icons::CHEVRONDOWN, 12.).color(k.ink)),
    )
}

const CHOICES: [(&str, &str); 6] =
    [("region", "Area"), ("window", "Window"), ("screen", "Screen"), ("scroll", "Scroll"), ("record", "Record"), ("text", "Text")];

pub fn choices(k: Look, prefs: &Value) -> El {
    let mut menu = col()
        .key("capture-menu")
        .panel(k, 1., 0.)
        .label("Capture")
        .role("menu")
        .focus_return("capture")
        .on_key(|_: &mut Window, event, tx| key(event, tx))
        .w(172. * k.scale.min(2.))
        .padding(5.)
        .gap(2.)
        .fill(k.page)
        .clip_rounded(8.)
        .border(1., k.line)
        .anchored("capture", Side::Bottom, Align::End, 6.)
        .on_any_press(|s: &mut Window, _, p, _| {
            if (p.x < 0. || p.y < 0. || p.x > p.w || p.y > p.h) && p.window_y >= 52. {
                s.capture_menu = false;
            }
        });
    for (key, name) in CHOICES {
        let chord = prefs[format!("hotkey_{key}")].as_str().filter(|v| !v.is_empty()).map(settings::symbols);
        let title = chord.as_ref().map_or_else(|| name.to_string(), |chord| format!("{name}, {chord}"));
        let mut choice = ui::control(k, &format!("capture-{key}"), &title, move |s, _| s.capture(key))
            .role("menuitem")
            .w_full()
            .px(9.)
            .justify_between()
            .child(k.label(name, k.ink, 13., 500.).a11y_hidden());
        if let Some(chord) = chord {
            choice = choice.child(k.label(&chord, k.soft, 13., 400.).a11y_hidden());
        }
        menu = menu.child(choice);
    }
    menu
}

fn key(e: &KeyEvent, tx: &mut Tx) -> bool {
    let focus = tx.focused();
    let at = CHOICES.iter().position(|(id, _)| focus.is_some_and(|key| key.strip_prefix("capture-") == Some(id)));
    let next = match e.key {
        Key::Down => at.map_or(0, |i| (i + 1) % CHOICES.len()),
        Key::Up => at.map_or(CHOICES.len() - 1, |i| (i + CHOICES.len() - 1) % CHOICES.len()),
        Key::Tab => match (at, e.mods.shift) {
            (Some(i), true) => (i + CHOICES.len() - 1) % CHOICES.len(),
            (Some(i), false) => (i + 1) % CHOICES.len(),
            (None, _) => 0,
        },
        _ => return false,
    };
    tx.focus(format!("capture-{}", CHOICES[next].0), true);
    true
}

fn take(handle: &AppHandle<Window>, kind: &str, front: bool) -> Reply<()> {
    for _ in 0..60 {
        if !handle.is_visible() {
            break;
        }
        std::thread::sleep(Duration::from_millis(16))
    }
    if handle.is_visible() {
        return Err("Could not hide the window.".into());
    }
    std::thread::sleep(Duration::from_millis(80));
    if matches!(kind, "window" | "screen") {
        ask(json!({"ask":"capture","kind":kind}))?;
        return Ok(());
    }
    ask(json!({"ask":"overlay.open","purpose":kind,"front":front,"after_select":"setting"}))?;
    if !front {
        return Ok(());
    }
    for _ in 0..7200 {
        std::thread::sleep(Duration::from_millis(300));
        if ask(json!({"ask":"overlay.state"}))?["open"] == true {
            continue;
        }
        if matches!(kind, "record" | "scroll") {
            std::thread::sleep(Duration::from_millis(300));
            if ask(json!({"ask":format!("{kind}.status")}))?["active"] == true {
                continue;
            }
        }
        return Ok(());
    }
    Err("The capture is still running. Check the menu bar.".into())
}
impl Window {
    fn capture(&mut self, kind: &'static str) {
        self.capture_menu = false;
        if self.library.denied {
            return self.go("Library");
        }
        if rune::is_headless() {
            return self.fail("Use the live window to capture.".into());
        }
        let Some((handle, _)) = &self.worker else { return self.fail("Use the live window to capture.".into()) };
        if self.pending > 0 {
            return self.fail("Wait for the current action to finish.".into());
        }
        let handle = handle.clone();
        let front = self.focused;
        handle.hide();
        self.run(
            move || {
                let result = take(&handle, kind, front);
                if front {
                    handle.show();
                    handle.focus()
                }
                result
            },
            |s, _| {
                if s.page == "Library" {
                    s.search()
                }
            },
        )
    }
}
