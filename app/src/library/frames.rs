use super::*;
use rune::{AnimationControl, Drag, Phase};

pub(super) fn animation_frames(meta: &Value) -> Option<u64> {
    meta["frames"].as_u64().filter(|&n| n > 1 && meta["kind"] != "video")
}

impl Window {
    pub(super) fn keep_still(&mut self, index: usize) {
        if self.pending != 0 {
            return;
        }
        if let Some(viewer) = &self.library.viewer {
            let Some(path) = viewer.frame_path() else { return self.fail("Reopen the animation to keep its current frame.".into()) };
            let source = path.to_owned();
            let path = source.clone();
            self.dispatch(
                move || line::file_command(&["video", "frame", &path, "--index", &index.to_string(), "--keep"]),
                move |s, reply| {
                    if s.library.viewer.as_ref().and_then(viewer::Viewer::frame_path) == Some(source.as_str()) {
                        s.show_still(reply);
                    }
                },
            );
            return;
        }
        let l = &self.library;
        let Some(item) = l.position().map(|p| &l.items[l.visible[p]]).filter(|_| l.large) else { return };
        let Some(version) = item.image_version() else { return self.fail("Reopen the animation to keep its current frame.".into()) };
        let id = item.id().to_owned();
        let input = json!({"ask":"video.frame","id":id,"index":index,"keep":true,"if_unchanged":version});
        self.request(input, move |s, reply| {
            let l = &s.library;
            if s.page == "Library" && l.large && l.position().is_some_and(|p| l.items[l.visible[p]].id() == id) {
                s.show_still(reply);
            }
        });
    }
    fn show_still(&mut self, reply: Reply<Value>) {
        match reply {
            Ok(item) => {
                self.library.selected = Some(item);
                self.go("Editor");
            }
            Err(reason) => self.fail(reason),
        }
    }

    pub(super) fn open_frame_source(&mut self) {
        let Some(item) = self.library.selected.as_ref() else { return };
        let source = field(item, "frame_source").to_owned();
        let id = field(item, "id").to_owned();
        let index = item["frame_index"].as_u64().map(|n| n as usize);
        self.request(json!({"ask":"history.show","id":source}), move |s, reply| {
            let l = &mut s.library;
            if s.page != "Library" || !l.details || !l.selected.as_ref().is_some_and(|v| field(v, "id") == id) {
                return;
            }
            let Ok(source) = reply else { return s.fail("The source is no longer available in the Library.".into()) };
            let motion = animation_frames(&source).is_some();
            l.selected = Some(source);
            if motion {
                l.return_from_editor();
                l.details = false;
                l.resume_frame.set(index);
                l.large = true;
                s.search();
            } else {
                s.go("Editor");
            }
        });
    }
}

impl Library {
    fn animation(&self) -> Option<AnimationControl> {
        if let Some(viewer) = &self.viewer {
            return viewer.playback().cloned();
        }
        if !self.large {
            return None;
        }
        self.preview.borrow().as_ref()?.playback.get().cloned()
    }

    pub(super) fn poll_frames(&mut self, tx: &mut Tx) -> bool {
        let next = self.animation().filter(|p| p.is_playing()).map(|p| p.current_frame());
        if next.is_some() {
            tx.wake_after(Duration::from_millis(40));
        }
        if self.playing_frame == next {
            return false;
        }
        self.playing_frame = next;
        tx.instant();
        true
    }

    pub(super) fn frame_key(&self, e: &KeyEvent, tx: &mut Tx) -> bool {
        if tx.text_focused() || e.mods.alt || e.mods.ctrl || e.mods.cmd || e.mods.shift {
            return false;
        }
        let focused = tx.focused() == Some("preview-scrub");
        let delta = match &e.key {
            Key::Text(t) if t == "," => -1,
            Key::Text(t) if t == "." => 1,
            Key::Left if focused => -1,
            Key::Right if focused => 1,
            _ => return false,
        };
        let Some(control) = self.animation() else { return false };
        control.step(delta);
        tx.instant();
        true
    }
}

fn seek(control: &AnimationControl, index: usize, tx: &mut Tx) {
    tx.instant();
    control.pause();
    control.seek_frame(index);
}

fn track(k: Look, control: &AnimationControl, frames: usize, w: f32) -> El {
    let last = frames - 1;
    let index = control.current_frame().min(last);
    let span = w - 14.;
    let pos = index as f32 / last as f32 * span;
    let step = control.clone();
    let jump = control.clone();
    let drag = control.clone();
    el().key("preview-scrub")
        .label("Animation frame")
        .role("slider")
        .focusable(true)
        .range_value((index + 1) as f64, 1., frames as f64)
        .range_step(1.)
        .a11y_value(format!("Frame {} of {frames}", index + 1))
        .size(w, 30.)
        .radius(4.)
        .focus_ring(2., 1., k.focus)
        .instant_changes()
        .child(el().absolute(7., 13.).size(span, 4.).radius(2.).fill(k.line))
        .child(el().absolute(7., 13.).size(pos, 4.).radius(2.).fill(k.focus))
        .child(el().absolute(pos, 8.).size(14., 14.).radius(7.).fill(k.ink))
        .on_step(move |_: &mut Window, n, tx| seek(&step, index.saturating_add_signed(n as isize).min(last), tx))
        .on_step_limit(move |_: &mut Window, end, tx| seek(&jump, if end { last } else { 0 }, tx))
        .on_drag(move |_: &mut Window, d: &mut Drag, tx| {
            if d.phase == Phase::Down {
                d.data = drag.current_frame() as f32;
            }
            let value = if d.cancelled() { d.data } else { ((d.x - 7.) / span).clamp(0., 1.) * last as f32 };
            seek(&drag, value.round() as usize, tx);
        })
}

pub(super) fn frame_controls(k: Look, control: &AnimationControl, frames: usize, ready: bool, width: f32) -> El {
    let previous = control.clone();
    let play = control.clone();
    let next = control.clone();
    let keep = control.clone();
    let playing = control.is_playing();
    let progress = format!("Frame {} of {frames}", control.current_frame() + 1);
    let compact = width < 446. * k.scale;
    let label = if compact { format!("{} / {frames}", control.current_frame() + 1) } else { progress };
    let span = (width - 440. * k.scale).min(450.);
    let mut bar = row()
        .key("preview-frames")
        .w_full()
        .center_y()
        .justify_center()
        .gap(8.)
        .child(glyph(k, "preview-frame-previous", "Previous frame", &icons::CHEVRONLEFT, move |_, _| previous.step(-1)).help_keys([","]))
        .child(
            button(
                k,
                "preview-play",
                if playing { "Pause" } else { "Play" },
                true,
                move |_, _| {
                    if play.is_playing() { play.pause() } else { play.play() }
                },
            )
            .w(72. * k.scale)
            .px(4.),
        )
        .child(glyph(k, "preview-frame-next", "Next frame", &icons::CHEVRONRIGHT, move |_, _| next.step(1)).help_keys(["."]));
    if frames > 3 && span >= 100. {
        bar = bar.child(track(k, control, frames, span));
    }
    bar.child(k.label(&label, k.soft, 13., 500.).key("preview-frame").w(if compact { 92. } else { 156. } * k.scale).font(k.text(13., 500.).mono()))
        .child(
            button(k, "keep-frame", "Keep frame", false, move |s, tx| {
                keep.pause();
                tx.instant();
                s.keep_still(keep.current_frame());
            })
            .disabled(!ready),
        )
}
