mod export;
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
    cursor: Option<ui::KeyCursor>,
    viewport: [f32; 2],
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
    message: Option<(String, bool)>,
    length: f64,
    step: f64,
    from: f64,
    to: f64,
    at: f64,
    drag_origin: Option<f64>,
    selections: timeline::SelectionHistory,
    export: Option<export::Form>,
    drafts: BTreeMap<&'static str, export::Draft>,
    gif: Gif,
}
impl Drop for Movie {
    fn drop(&mut self) {
        self.player.pause();
    }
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
    if let Some(f) = &mut v.export
        && let Some(start) = f.saving
    {
        tx.wake_after(Duration::from_millis(500));
        let elapsed = start.elapsed().as_secs();
        if elapsed != f.elapsed {
            f.elapsed = elapsed;
            return true;
        }
    }
    let playing = v.player.is_playing();
    if playing || v.player.is_seeking() {
        tx.wake_after(Duration::from_millis(33))
    }
    let count = v.strip.completed();
    let update = count != v.frames;
    v.frames = count;
    if !playing && matches!(v.player.state(), rune::PlayerState::Ended) && v.at < v.to - v.step {
        v.seek(v.to - v.step);
        return true;
    }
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
    fn movie_warning(&mut self, text: String) {
        if let Some(v) = &mut self.movie {
            v.message = Some((text, true));
            self.failed_at("video-error");
        }
    }
    pub fn load_movie(&mut self, meta: Value) {
        self.library.selected = Some(meta);
        self.movie_error = None;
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
        let operation = field(&action, "action").to_owned();
        let cut_stills = action["idle"] == "cut";
        action["ask"] = json!("video.edit");
        action["id"] = json!(id);
        let generation = self.editor_generation();
        self.run(
            move || {
                let previous = action["if_revision"].clone();
                let result = (|| -> Reply<_> {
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
                })();
                let stale = result.is_err()
                    && (previous.is_null() || ask(json!({"ask":"video.edit","action":"show","id":id,"if_revision":previous})).is_err());
                Ok((result, stale))
            },
            move |s, (result, stale)| {
                if s.page != "Editor" || s.editor_generation() != generation {
                    return;
                }
                if let Some(v) = &mut s.movie {
                    v.updating = false;
                }
                let (meta, state, info) = match result {
                    Ok(Some(value)) => value,
                    Ok(None) => {
                        if let Some(v) = &mut s.movie {
                            v.message = Some(("No still sections to cut".into(), false))
                        }
                        return;
                    }
                    Err(why) => {
                        if !stale && s.movie.is_some() {
                            return s.movie_warning(why);
                        }
                        s.movie = None;
                        s.movie_error = Some(why);
                        return;
                    }
                };
                let length = state["plan"]["duration"].as_f64().unwrap_or_default();
                let path = field(&info, "path").to_owned();
                if length <= 0. || !std::path::Path::new(&path).is_file() {
                    s.movie = None;
                    s.movie_error = Some("The video file is missing.".into());
                    return;
                }
                let step = (1. / state["fps"].as_f64().filter(|n| *n > 0.).unwrap_or(30.)).min(length);
                let output = [info["w"].as_f64().unwrap_or(1.), info["h"].as_f64().unwrap_or(1.)];
                s.library.selected = Some(meta);
                s.movie_error = None;
                let source = MediaSource::File(path.clone().into());
                let player = Player::new(source.clone());
                let mut previous = s.movie.take().filter(|v| v.state["id"] == state["id"]);
                let prior = previous.as_ref();
                let selected = prior.map_or(String::new(), |v| v.selected.clone());
                let volume = prior.map_or(0., |v| v.volume);
                let unmuted = prior.map_or(0.5, |v| v.unmuted);
                let full = prior.is_some_and(|v| v.full);
                player.set_volume(volume);
                player.set_muted(volume == 0. || rune::is_headless());
                if let Some(w) = &s.waker {
                    player.set_waker(w.clone())
                }
                let zoomed = prior.filter(|v| v.span < v.length && v.state["plan"]["spans"] == state["plan"]["spans"]);
                let span = zoomed.map_or(length, |v| v.span.min(length));
                let left = zoomed.map_or(0., |v| v.left.min(length - span));
                let mut movie = Movie {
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
                    message: None,
                    frames: 0,
                    length,
                    step,
                    from: 0.,
                    to: length,
                    at: 0.,
                    drag_origin: None,
                    selections: timeline::SelectionHistory::default(),
                    state,
                    selected,
                    output,
                    tool: "",
                    cursor: None,
                    viewport: [0.; 2],
                    drawing: None,
                    label: None,
                    removed: operation == "remove",
                    updating: false,
                    export: None,
                    drafts: BTreeMap::new(),
                    gif: prior.map_or_else(Gif::default, |v| v.gif),
                };
                if let Some(v) = previous.as_mut() {
                    movie.restore_timeline(v, &operation);
                    movie.export = v.export.take().filter(|f| f.saving.is_none());
                    movie.drafts = std::mem::take(&mut v.drafts);
                }
                if rune::is_headless() {
                    let deadline = std::time::Instant::now() + Duration::from_millis(500);
                    while movie.strip.completed() < 12 && std::time::Instant::now() < deadline {
                        std::thread::sleep(Duration::from_millis(5))
                    }
                }
                s.movie = Some(movie);
                s.refresh_video_export();
                s.watch_editor();
            },
        )
    }
}
pub fn key(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(v) = &s.movie else { return false };
    if v.updating || v.export.as_ref().is_some_and(|f| f.saving.is_some()) {
        return true;
    }
    if timing::key(s, e, tx) {
        return true;
    }
    let Some(v) = &mut s.movie else { return false };
    match &e.key {
        Key::Escape if v.message.is_some() => v.message = None,
        Key::Command('z') => s.movie_request(json!({"action":if e.mods.shift {"redo"} else {"undo"}})),
        Key::Text(t) if t == " " => v.toggle(),
        Key::Left => v.seek(v.at - v.step),
        Key::Right => v.seek(v.at + v.step),
        Key::Escape if v.export.is_some() => v.close_export(Some(tx)),
        Key::Escape if v.full => {
            v.full = false;
            tx.focus_when_shown("movie-full-size", true);
        }
        Key::Escape if v.tool.is_empty() && v.label.is_none() && v.drawing.is_none() && v.selected.is_empty() && v.export.is_none() => {
            tx.unclipped_flights();
            s.library.restore_scroll(tx);
            s.go("Library")
        }
        Key::Escape => {
            let target = match v.tool {
                "" => "play".to_owned(),
                "move" => "move-zoom".to_owned(),
                tool => format!("movie-{tool}"),
            };
            v.tool = "";
            v.cursor = None;
            v.label = None;
            v.drawing = None;
            v.selected.clear();
            tx.focus_when_shown(target, true)
        }
        _ => return false,
    }
    true
}
pub fn view(s: &Window, k: Look, width: f32, height: f32) -> El {
    let v = s.movie.as_ref().unwrap();
    let page = timeline::page(s, v, k, width, height);
    if let Some(form) = &v.export {
        let page = page.child(export::view(v, form, k));
        if form.saving.is_some() || v.updating { page.inert() } else { page }
    } else {
        page
    }
}

pub fn unavailable(s: &Window, k: Look, width: f32) -> El {
    let name = s.library.selected.as_ref().map_or("", |meta| field(meta, "name"));
    let name = editor::caption(if name.is_empty() { "Video" } else { name });
    let reason = editor::caption(s.movie_error.as_deref().unwrap_or_default());
    col().grow(1.).min_h(0.).w_full().center().child(
        col()
            .key("video-unavailable")
            .w((width - 48.).min(420. * k.scale))
            .center()
            .gap(10.)
            .child(k.label(&name, k.ink, 16., 600.).w_full().align(rune::Align::Center).truncate_middle().help_when_truncated(name))
            .child(k.failure(&reason).key("error").align(rune::Align::Center).wrap_anywhere().help(reason))
            .child(button(k, "back", "Library", false, |s, tx| {
                tx.unclipped_flights();
                s.library.restore_scroll(tx);
                s.go("Library");
            })),
    )
}
