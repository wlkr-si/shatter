mod timeline;
mod timing;
use super::*;
use line::{ask, field, file_command};
use rune::{Drag, MediaSource, Phase, Player, SurfaceFit, Thumbnails, el};
use std::time::Duration;
use timing::{Time, clock, track};

#[derive(Clone, Copy, Default, PartialEq)]
struct Gif {
    palette: usize,
    no_dither: bool,
}
const PALETTES: [(&str, &str, &str); 6] = [
    ("Auto color", "adaptive", "256"),
    ("128 colors", "adaptive", "128"),
    ("64 colors", "adaptive", "64"),
    ("16 colors", "adaptive", "16"),
    ("16 grays", "gray", "16"),
    ("Black and white", "gray", "2"),
];

pub struct Movie {
    path: String,
    state: Value,
    output: [f64; 2],
    selected: String,
    tool: &'static str,
    drawing: Option<[f32; 4]>,
    label: Option<(Value, TextEdit)>,
    removed: bool,
    updating: bool,
    player: Player,
    volume: f32,
    unmuted: f32,
    full: bool,
    strip: Thumbnails,
    frames: usize,
    left: f64,
    span: f64,
    wake: Option<rune::Waker>,
    input: Option<(Time, TextEdit)>,
    length: f64,
    step: f64,
    from: f64,
    to: f64,
    at: f64,
    export: Option<(&'static str, TextEdit)>,
    bytes: Option<u64>,
    gif: Gif,
}
impl Movie {
    pub fn path(&self) -> &str {
        &self.path
    }
    pub fn has_form(&self) -> bool {
        self.export.is_some() || self.label.is_some()
    }
    fn set_volume(&mut self, volume: f32) {
        self.volume = volume.clamp(0., 1.);
        if self.volume > 0. {
            self.unmuted = self.volume
        }
        self.player.set_volume(self.volume);
        self.player.set_muted(self.volume == 0. || rune::is_headless())
    }
    fn toggle(&mut self) {
        if self.player.is_playing() {
            self.player.pause()
        } else {
            if self.at < self.from || self.at >= self.to - self.step * 1.01 {
                self.seek(self.from)
            }
            self.player.play()
        }
    }
    fn seek(&mut self, at: f64) {
        self.player.pause();
        self.at = at.clamp(0., (self.length - self.step).max(0.));
        self.player.seek(self.at);
        self.reveal(self.at)
    }
    fn set_end(&mut self, start: bool, at: f64) {
        self.bytes = None;
        self.export = None;
        if start {
            self.from = at.clamp(0., (self.to - self.step).max(0.));
            self.seek(self.from)
        } else {
            self.to = at.clamp((self.from + self.step).min(self.length), self.length);
            self.seek(self.to - self.step)
        }
    }
}
pub fn poll(s: &mut Window, _: f64, tx: &mut Tx) -> bool {
    let Some(v) = s.movie.as_mut() else { return false };
    let playing = v.player.is_playing();
    if playing || v.player.is_seeking() {
        tx.wake_after(Duration::from_millis(33))
    }
    let count = v.strip.completed();
    let update = count != v.frames;
    v.frames = count;
    if playing {
        v.at = v.player.time();
        v.reveal(v.at);
        if v.at >= v.to {
            v.seek(v.to - v.step)
        }
    }
    playing || update
}
fn encode(path: &str, from: f64, to: f64, out: &str, gif: Gif) -> Reply<Value> {
    let (from, to) = (from.to_string(), to.to_string());
    let mut args = vec!["video", "gif", path, "--from", &from, "--to", &to, "--width", "640", "--fps", "12", "--out", out];
    if gif.palette != 0 {
        let (_, palette, colors) = PALETTES[gif.palette];
        args.extend(["--palette", palette, "--colors", colors])
    }
    if gif.no_dither {
        args.extend(["--dither", "none"])
    }
    file_command(&args)
}
impl Window {
    pub fn load_movie(&mut self, meta: Value) {
        self.library.selected = Some(meta);
        self.reload_movie()
    }
    pub(crate) fn reload_movie(&mut self) {
        self.movie_request(json!({"action":"show"}))
    }
    fn movie_request(&mut self, mut action: Value) {
        let Some(meta) = self.library.selected.as_ref() else { return };
        let id = field(meta, "id").to_owned();
        if let Some(v) = self.movie.as_mut() {
            if v.updating {
                return;
            }
            v.updating = true;
            v.player.pause();
            if action["action"] != "show" {
                action["if_revision"] = v.revision().clone()
            }
        }
        let removed = action["action"] == "remove";
        let cut_stills = action["idle"] == "cut";
        action["ask"] = json!("video.edit");
        action["id"] = json!(id);
        let generation = self.editor_generation();
        self.run(
            move || {
                Ok((|| -> Reply<_> {
                    let state = ask(action)?;
                    if cut_stills && state["changed"] == false {
                        return Ok(None);
                    }
                    let meta = ask(json!({"ask":"history.show","id":id}))?;
                    let info = if meta["edited"] == true {
                        ask(json!({"ask":"render","id":id,"if_revision":state["revision"]}))?
                    } else {
                        let path = field(&meta, "original");
                        json!({"path":path,"w":state["w"],"h":state["h"],"duration":state["duration"]})
                    };
                    Ok(Some((meta, state, info)))
                })())
            },
            move |s, result| {
                if s.page != "Editor" || s.editor_generation() != generation {
                    return;
                }
                if let Some(v) = &mut s.movie {
                    v.updating = false;
                }
                let (meta, state, info) = match result {
                    Ok(Some(value)) => value,
                    Ok(None) => {
                        s.notice = "No still sections to cut".into();
                        return;
                    }
                    Err(why) => {
                        s.watch_editor();
                        return s.fail(why);
                    }
                };
                let length = info["duration"].as_f64().unwrap_or_default();
                let path = field(&info, "path").to_owned();
                if length <= 0. || !std::path::Path::new(&path).is_file() {
                    return s.fail("The video file is missing.".into());
                }
                let step = (1. / state["fps"].as_f64().filter(|n| *n > 0.).unwrap_or(30.)).min(length);
                let at = s.movie.as_ref().map_or(0., |v| v.at.min((length - step).max(0.)));
                let output = [info["w"].as_f64().unwrap_or(1.), info["h"].as_f64().unwrap_or(1.)];
                let selected = s.movie.as_ref().map_or(String::new(), |v| v.selected.clone());
                s.library.selected = Some(meta.clone());
                let source = MediaSource::File(path.clone().into());
                let player = Player::new(source.clone());
                let prior = s.movie.as_ref().filter(|v| v.state["id"] == state["id"]);
                let volume = prior.map_or(0., |v| v.volume);
                let unmuted = prior.map_or(0.5, |v| v.unmuted);
                let full = prior.is_some_and(|v| v.full);
                player.set_volume(volume);
                player.set_muted(volume == 0. || rune::is_headless());
                if at > 0. {
                    player.seek(at)
                }
                if let Some(w) = &s.waker {
                    player.set_waker(w.clone())
                }
                let span = prior.filter(|v| v.span < v.length).map_or(length, |v| v.span.min(length));
                let left = prior.map_or(0., |v| v.left.min(length - span));
                s.movie = Some(Movie {
                    path,
                    player,
                    volume,
                    unmuted,
                    full,
                    strip: timing::samples(source, left, span, &s.waker),
                    wake: s.waker.clone(),
                    left,
                    span,
                    input: None,
                    frames: 0,
                    length,
                    step,
                    from: 0.,
                    to: length,
                    at,
                    state,
                    selected,
                    output,
                    tool: "",
                    drawing: None,
                    label: None,
                    removed,
                    updating: false,
                    export: None,
                    bytes: None,
                    gif: Gif::default(),
                });
                if let Some(v) = s.movie.as_mut()
                    && rune::is_headless()
                {
                    let deadline = std::time::Instant::now() + Duration::from_millis(500);
                    while v.strip.completed() < 12 && std::time::Instant::now() < deadline {
                        std::thread::sleep(Duration::from_millis(5))
                    }
                }
                s.watch_editor();
            },
        )
    }
    fn video_output(&mut self, op: &'static str, tx: &mut Tx) {
        let Some(v) = self.movie.as_mut() else { return };
        if op == "frame" {
            v.player.pause();
        }
        self.notice.clear();
        v.export = Some((op, TextEdit::new("")));
        tx.focus_when_shown("video-out", true);
        if op != "gif" || v.bytes.is_some() {
            return;
        }
        self.measure_gif()
    }
    fn measure_gif(&mut self) {
        let Some(v) = self.movie.as_mut() else { return };
        v.bytes = None;
        let (path, from, to, gif) = (v.path.clone(), v.from, v.to, v.gif);
        let original = path.clone();
        self.run(
            move || {
                let output = line::temporary("gif");
                let result = encode(&path, from, to, &output.to_string_lossy(), gif)
                    .and_then(|_| output.metadata().map(|m| m.len()).map_err(|_| "Cannot measure GIF.".to_string()));
                let _ = std::fs::remove_file(output);
                result
            },
            move |s, bytes| {
                if let Some(v) = &mut s.movie
                    && v.path == original
                    && v.from == from
                    && v.to == to
                    && v.gif == gif
                {
                    v.bytes = Some(bytes)
                }
            },
        )
    }
    fn save_movie(&mut self, tx: &mut Tx) {
        let Some(v) = &self.movie else { return };
        let Some(&(op, ref input)) = v.export.as_ref() else { return };
        let out = input.text.trim().to_owned();
        if op == "gif" && v.bytes.is_none() {
            return;
        }
        if !std::path::Path::new(&out).is_absolute() {
            return self.fail("Choose an absolute output path.".into());
        }
        let (path, from, to, at) = (v.path.clone(), v.from, v.to, v.at);
        let gif = v.gif;
        let whole = from == 0. && to == v.length;
        let id = field(&v.state, "id").to_owned();
        let revision = v.revision().to_string();
        tx.blur();
        self.run(
            move || {
                match op {
                    "gif" => encode(&path, from, to, &out, gif),
                    "frame" => file_command(&["video", "frame", &path, "--at", &at.to_string(), "--out", &out]),
                    _ if whole => file_command(&["video", "render", &id, "--if-revision", &revision, "--out", &out]),
                    _ => file_command(&["video", "trim", &path, "--from", &from.to_string(), "--to", &to.to_string(), "--out", &out]),
                }
                .map(|_| out)
            },
            |s, out| {
                s.notice = format!("Exported {out}");
                if let Some(v) = &mut s.movie {
                    v.export = None
                }
            },
        )
    }
}
pub fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(v) = &mut s.movie else { return false };
    if v.updating {
        return true;
    }
    if timing::key(v, e, tx) {
        return true;
    }
    match &e.key {
        Key::Command('z') => s.movie_request(json!({"action":if e.mods.shift {"redo"} else {"undo"}})),
        Key::Text(t) if t == " " => v.toggle(),
        Key::Left => v.seek(v.at - v.step),
        Key::Right => v.seek(v.at + v.step),
        Key::Escape if v.full => v.full = false,
        Key::Escape if v.tool.is_empty() && v.label.is_none() && v.drawing.is_none() && v.selected.is_empty() && v.export.is_none() => {
            tx.unclipped_flights();
            s.library.restore_scroll(tx);
            s.go("Library")
        }
        Key::Escape => {
            v.tool = "";
            v.label = None;
            v.drawing = None;
            v.selected.clear();
            v.export = None;
            tx.blur()
        }
        _ => return false,
    }
    true
}
pub fn view(s: &Window, k: Look, width: f32) -> El {
    let v = s.movie.as_ref().unwrap();
    let mut page = timeline::page(s, v, k, width);
    if let Some((op, input)) = &v.export {
        let hint = match *op {
            "gif" => "GIF path",
            "frame" => "PNG path",
            _ => "MP4 path",
        };
        let mut form = row().key("movie-export-form").panel(k, 1., 0.).gap(8.).center_y().w_full();
        if *op == "gif" {
            let size = v.bytes.map_or_else(|| "Measuring…".into(), |n| format!("GIF  {:.1} KB", n as f64 / 1000.));
            form = form
                .child(k.label(&size, k.soft, 13., 500.).key("gif-size"))
                .child(button(k, "gif-colors", PALETTES[v.gif.palette].0, false, |s, _| {
                    if let Some(v) = &mut s.movie {
                        v.gif.palette = (v.gif.palette + 1) % PALETTES.len();
                        s.measure_gif()
                    }
                }))
                .child(button(k, "gif-dither", if v.gif.no_dither { "Dither off" } else { "Dither on" }, false, |s, _| {
                    if let Some(v) = &mut s.movie {
                        v.gif.no_dither = !v.gif.no_dither;
                        s.measure_gif()
                    }
                }))
        }
        form = form.child(
            row().grow(1.).min_w(0.).h(32.).center_y().px(10.).fill(k.mat).radius(6.).child(
                k.input(input, 13.)
                    .key("video-out")
                    .label(hint)
                    .placeholder(hint, k.soft)
                    .w_full()
                    .on_edit_opt(|s: &mut Window| s.movie.as_mut()?.export.as_mut().map(|(_, e)| e))
                    .on_submit(Window::save_movie),
            ),
        );
        if *op != "gif" || v.bytes.is_some() {
            form = form.child(button(k, "video-save", "Export", true, Window::save_movie))
        }
        page = page.child(form.child(button(k, "cancel-video", "Cancel", false, |s, _| {
            if let Some(v) = &mut s.movie {
                v.export = None
            }
        })))
    }
    page
}
