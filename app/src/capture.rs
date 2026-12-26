use super::*;
use line::ask;
use std::time::Duration;

pub fn button_bar(s: &Window, k: Look) -> El {
    if s.library.denied && s.page == "Library" {
        return rune::el();
    }
    let mut actions = row().center_y().gap(12.);
    if s.pending > 0 {
        actions = actions.child(label("Working…", k.soft, 12., 400.).role("status").key("working"))
    }
    actions.child(
        ui::control(k, "capture", "Capture", |s, _| s.capture_menu = !s.capture_menu)
            .px(11.)
            .gap(6.)
            .fill(k.ink.alpha(0.06))
            .child(rune::icon(&icons::FOCUS, 15.).color(k.ink))
            .child(label("Capture", k.ink, 13., 500.))
            .child(rune::icon(&icons::CHEVRONDOWN, 12.).color(k.ink)),
    )
}

pub fn choices(k: Look) -> El {
    let mut bar = row().w_full().h(44.).px(24.).gap(6.).center_y();
    for (key, name) in [("region", "Area"), ("window", "Window"), ("screen", "Screen"), ("scroll", "Scroll"), ("record", "Record"), ("text", "Text")]
    {
        bar = bar.child(button(k, &format!("capture-{key}"), name, false, move |s, _| s.capture(key)))
    }
    bar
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
    ask(json!({"ask":"overlay.open","purpose":kind,"front":front}))?;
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
