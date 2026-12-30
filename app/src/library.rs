mod actions;
mod compare;
mod details;
mod frames;
mod join;
mod list;
mod resize;
mod viewer;
use super::*;
use frames::{animation_frames, frame_controls};
use chrono::{DateTime, Local};
use line::{ask, field};
use rune::{DragItem, Image, Mods, SurfaceFit, Transition, el, icon};
use std::{
    cell::{Cell, OnceCell, RefCell},
    collections::{BTreeSet, HashMap, VecDeque},
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    rc::Rc,
    sync::{
        Arc,
        atomic::{AtomicU64, Ordering},
    },
    time::{Duration, Instant, SystemTime},
};
use ui::{glyph, scroll};

thread_local! {
    static LEVEL: RefCell<(Option<rune::WindowHandle>, bool)> = const { RefCell::new((None, false)) };
}

pub fn attach(window: &rune::WindowHandle) {
    LEVEL.with_borrow_mut(|(handle, top)| {
        *handle = Some(window.clone());
        if *top {
            window.set_always_on_top(true)
        }
    });
}

struct Item {
    id: Arc<str>,
    meta: Value,
    path: PathBuf,
    modified: Option<(u64, i64, i64)>,
    directory: Option<u64>,
    edited: bool,
    outside_query: bool,
    animated: OnceCell<bool>,
    day: String,
    time: String,
    duration: String,
}
fn moving(path: &Path) -> bool {
    use std::io::Read;
    match path.extension().and_then(|s| s.to_str()) {
        Some("gif") => true,
        Some("webp" | "png") if path.symlink_metadata().is_ok_and(|info| info.is_file()) => {
            let mut header = [0; 4096];
            let Ok(n) = std::fs::File::open(path).and_then(|mut f| f.read(&mut header)) else { return false };
            header[..n].windows(4).any(|chunk| chunk == b"acTL" || chunk == b"ANIM")
        }
        _ => false,
    }
}

fn has_edit(dir: &Path) -> bool {
    ["edit.json", "edit-history.json"].iter().any(|file| {
        !matches!(std::fs::symlink_metadata(dir.join(file)), Err(error) if error.kind() == std::io::ErrorKind::NotFound)
    })
}

fn directory_inode(dir: &Path) -> Option<u64> {
    Some(dir.symlink_metadata().ok().filter(std::fs::Metadata::is_dir)?.ino())
}

fn preview_stamp(path: &Path) -> Option<(u64, i64, i64)> {
    let info = path.symlink_metadata().ok()?;
    info.is_file().then_some((info.ino(), info.ctime(), info.ctime_nsec()))
}

fn current_render(dir: &Path) -> bool {
    let Ok(edit) = std::fs::symlink_metadata(dir.join("edit.json")) else { return false };
    let Ok(render) = std::fs::symlink_metadata(dir.join("render.png")) else { return false };
    edit.is_file() && render.is_file() && (render.ctime(), render.ctime_nsec()) >= (edit.ctime(), edit.ctime_nsec())
}

impl Item {
    fn load(root: &Path, meta: Value) -> Option<Self> {
        let id: Arc<str> = field(&meta, "id").into();
        let dir = root.join(id.as_ref());
        let directory = Some(directory_inode(&dir)?);
        let render = dir.join("render.png");
        let edited = meta["edited"] == true;
        if edited != has_edit(&dir) {
            return None;
        }
        if edited && !current_render(&dir) && meta["kind"] != "video" {
            let _ = ask(json!({"ask":"render","id":meta["id"]}));
        }
        let path = if edited { render } else { dir.join("thumb.jpg") };
        let duration = if let Some(count) = animation_frames(&meta) {
            format!("{count} frames")
        } else if meta["kind"] != "video" {
            String::new()
        } else if !edited && !Path::new(field(&meta, "original")).is_file() {
            "Missing video".into()
        } else {
            let seconds = if edited {
                ask(json!({"ask":"video.edit","id":meta["id"],"action":"show"})).ok().and_then(|v| v["plan"]["duration"].as_f64())
            } else {
                ask(json!({"ask":"video.info","path":field(&meta, "original")})).ok().and_then(|v| v["duration"].as_f64())
            };
            match seconds.map(|n| n.round() as u64) {
                Some(n) => format!("▶ {}:{:02}", n / 60, n % 60),
                None if edited => "Unavailable".into(),
                None => "Video".into(),
            }
        };
        let modified = preview_stamp(&path);
        let animated = OnceCell::new();
        Some(Item { id, meta, edited, outside_query: false, animated, modified, directory, path, day: String::new(), time: String::new(), duration })
    }
    fn animated(&self) -> bool {
        !self.edited && self.meta["kind"] != "video" && *self.animated.get_or_init(|| moving(Path::new(field(&self.meta, "original"))))
    }
    fn image(&self, cache: &ImageCache, path: &Path, size: f32) -> Image {
        if path != self.path && (self.animated() || self.edited_animation()) {
            cache.file_with_limits(path, size, 2., cache.default_limits().with_stream_animations_over(48 * 1024 * 1024))
        } else {
            cache.file_scaled(path, size, 2.)
        }
    }
    fn edited_animation(&self) -> bool {
        self.edited && animation_frames(&self.meta).is_some()
    }
    fn id(&self) -> &str {
        &self.id
    }
    fn current(&self) -> bool {
        self.current_in(None)
    }
    fn image_version(&self) -> Option<&str> {
        let version = field(&self.meta, "image_version");
        let (directory, _) = version.split_once(':')?;
        (self.modified.is_some() && self.current_in(Some(directory))).then_some(version)
    }
    fn current_in(&self, directory: Option<&str>) -> bool {
        let identity = field(&self.meta, "match_directory");
        let Some(dir) = self.path.parent() else { return false };
        dir.symlink_metadata().ok().is_some_and(|info| {
            info.is_dir()
                && self.directory == Some(info.ino())
                && directory.is_none_or(|expected| expected == format!("{}-{}", info.dev(), info.ino()))
                && (identity.is_empty() || identity == format!("{}-{}", info.dev(), info.ino()))
                && self.edited == has_edit(dir)
                && (!self.edited || current_render(dir))
                && self.modified == preview_stamp(&self.path)
        })
    }
    fn values(&self, i: usize) -> Vec<&str> {
        match i {
            0 => vec![field(&self.meta, "app")],
            1 => vec![if self.meta["kind"] == "video" { "Video" } else { "Picture" }],
            2 => self.meta["tags"].as_array().into_iter().flatten().filter_map(Value::as_str).collect(),
            _ => vec![&self.day],
        }
    }
    fn date(&mut self, now: DateTime<Local>) {
        let Ok(at) = DateTime::parse_from_rfc3339(field(&self.meta, "at")) else { return };
        let at = at.with_timezone(&Local);
        let mins = (now - at).num_minutes();
        let days = (now.date_naive() - at.date_naive()).num_days();
        self.day = match days {
            0 => "Today".into(),
            1 => "Yesterday".into(),
            _ => at.format("%a, %b %-d, %Y").to_string(),
        };
        self.time = match days {
            0 if mins < 1 => "Now".into(),
            0 if mins < 60 => format!("{mins} min"),
            1 => at.format("Yesterday %H:%M").to_string(),
            _ => at.format("%H:%M").to_string(),
        };
    }
}
struct Preview {
    path: PathBuf,
    full: Image,
    shown: Image,
    thumb: Image,
    playback: OnceCell<rune::AnimationControl>,
}
struct MotionPreview {
    source: Arc<Picture>,
    path: Option<PathBuf>,
    pending: Option<std::os::unix::net::UnixStream>,
}
impl Drop for MotionPreview {
    fn drop(&mut self) {
        if let Some(socket) = self.pending.take() {
            let _ = socket.shutdown(std::net::Shutdown::Both);
        }
    }
}
impl Preview {
    fn full_ready(&self) -> bool {
        self.full.is_resident() || self.full.is_animated() || rune::is_headless() && self.full.is_ready() && self.full.error().is_none()
    }
    fn advance(&mut self) -> bool {
        if self.shown.id() != self.full.id() && self.full_ready() {
            self.shown = self.full.clone();
            return true;
        }
        if self.shown.id() != self.full.id() && self.shown.id() != self.thumb.id() && (self.thumb.is_resident() || self.thumb.error().is_some()) {
            self.shown = self.thumb.clone();
            return true;
        }
        false
    }
}
type Grid = Rc<Vec<(usize, usize, bool)>>;

#[derive(Clone, PartialEq, Hash)]
struct Picture {
    id: String,
    version: String,
}

struct Confirmation {
    text: String,
    until: Instant,
}

#[derive(Default)]
pub struct Library {
    pub(super) prefs: Value,
    prefs_generation: u64,
    drop_files: RefCell<Option<DropFiles>>,
    outgoing_folder: RefCell<Option<PathBuf>>,
    drag_press: Cell<bool>,
    press_start: Option<(f32, f32)>,
    compare: Option<compare::Compare>,
    join: Option<join::Join>,
    resize: Option<resize::Resize>,
    choose_columns: bool,
    bar: [f32; 3],
    suggestions: Vec<String>,
    active_suggestion: Option<usize>,
    completing: bool,
    paused: rune::AnimationControl,
    viewer: Option<viewer::Viewer>,
    viewer_ticket: u64,
    pub denied: bool,
    files_only: bool,
    shortcuts_active: bool,
    pub(super) query: TextEdit,
    displayed_query: String,
    returning: String,
    restore_editor: bool,
    submit_query: Option<String>,
    preview_size: [f32; 2],
    items: Vec<Item>,
    pub selected: Option<Value>,
    pub undo: Vec<String>,
    shared: BTreeSet<String>,
    picks: BTreeSet<String>,
    pick_order: Vec<String>,
    anchor: String,
    details: bool,
    draft: Option<details::Draft>,
    pub(super) large: bool,
    confirmation: Option<Confirmation>,
    tag: Option<TextEdit>,
    filters: [String; 4],
    choices: [Vec<String>; 4],
    menu: Option<usize>,
    visible: Vec<usize>,
    positions: HashMap<Arc<str>, usize>,
    columns: Cell<usize>,
    layout: RefCell<Grid>,
    layout_version: u64,
    images: RefCell<VecDeque<(PathBuf, u16, Image)>>,
    loading_images: Cell<bool>,
    in_grid: bool,
    deferred: bool,
    refresh_restored: bool,
    scroll_y: Rc<Cell<f32>>,
    preview: RefCell<Option<Preview>>,
    motion: Option<MotionPreview>,
    resume_frame: Cell<Option<usize>>,
    playing_frame: Option<usize>,
    generation: Arc<AtomicU64>,
}
fn screen_access(reply: Value) -> Option<(bool, bool)> {
    Some((!reply["granted"].as_bool()?, reply["restriction"].is_string()))
}

impl Window {
    fn begin_preview(&mut self) {
        if let Some(done) = self.library.confirmation.take()
            && !self.error
            && self.notice == done.text
        {
            self.notice.clear();
        }
        self.library.completing = false;
        self.library.active_suggestion = None;
        self.library.large = true;
        self.load_playback();
    }
    fn preview_step(&mut self, next: bool) {
        self.library.resume_frame.set(None);
        self.library.preview_step(next);
        self.load_playback();
    }
    fn load_playback(&mut self) {
        let l = &mut self.library;
        let Some(item) = l.position().map(|p| &l.items[l.visible[p]]).filter(|it| it.edited_animation()) else {
            l.motion = None;
            return;
        };
        let Some(version) = item.image_version() else {
            l.motion = None;
            return;
        };
        if l.motion.as_ref().is_some_and(|m| m.source.id == item.id() && m.source.version == version) {
            return;
        }
        let source = Arc::new(Picture { id: item.id().into(), version: version.into() });
        let input = json!({"ask":"history.playback","id":source.id,"if_unchanged":source.version});
        l.motion = None;
        let Some((handle, _)) = &self.worker else { return };
        let handle = handle.clone();
        let Ok((socket, cancel)) = line::connect("shatter.sock").and_then(|socket| Ok((socket.try_clone()?, socket))) else {
            return self.fail("Shatter is not running. Open it and try again.".into());
        };
        l.motion = Some(MotionPreview { source: source.clone(), path: None, pending: Some(cancel) });
        std::thread::spawn(move || {
            let result = line::ask_on(socket, input, Duration::from_secs(150));
            handle.update(move |s, tx| {
                let l = &mut s.library;
                if !l.large || !l.motion.as_ref().is_some_and(|m| Arc::ptr_eq(&m.source, &source)) {
                    return;
                }
                if l.unchanged_picture(&source).is_none() {
                    l.motion = None;
                    return;
                }
                match result {
                    Ok(reply) => {
                        if let Some(motion) = &mut l.motion {
                            motion.pending = None;
                            motion.path = Some(field(&reply, "path").into());
                        }
                    }
                    Err(why) => {
                        l.motion = None;
                        s.fail(why);
                    }
                }
                tx.instant();
            });
        });
    }
    fn toggle_preview(&mut self, tx: &mut Tx) {
        let l = &mut self.library;
        if l.large {
            return l.close_preview(tx);
        }
        if let Some(i) = l.pick_order.first().and_then(|id| l.index(id)) {
            l.selected = Some(l.items[i].meta.clone());
        } else if let Some(&i) = l.visible.first() {
            l.pick(i, false, false);
        } else {
            return;
        }
        self.begin_preview();
        tx.focus_when_shown("large-preview", false);
    }
    fn set_screen_access(&mut self, (denied, files_only): (bool, bool)) {
        self.library.denied = denied;
        self.library.files_only = files_only;
        if denied {
            self.capture_menu = false;
        }
    }
}

impl Library {
    pub(super) fn suggesting(&self) -> bool {
        self.completing && !self.suggestions.is_empty()
    }

    pub(super) fn select_import(&mut self, item: Value) {
        self.anchor = field(&item, "id").to_owned();
        self.select_in_order(vec![self.anchor.clone()]);
        self.selected = Some(item);
        self.details = false;
        self.reveal_import();
    }

    pub(super) fn return_from_editor(&mut self) {
        let Some(item) = &self.selected else { return };
        let id = field(item, "id").to_owned();
        if !self.picks.contains(&id) {
            self.anchor = id.clone();
            self.select_in_order(vec![id.clone()]);
            self.details = false;
        }
        self.restore_editor = true;
        self.keep_visible();
    }

    fn keep_visible(&mut self) {
        self.completing = false;
        self.submit_query = None;
        self.returning.clear();
        if (!self.query.text.is_empty() || self.filters.iter().any(|f| !f.is_empty()))
            && let Some(item) = &self.selected
        {
            self.returning = field(item, "id").to_owned();
        }
    }

    pub(super) fn take_editor_scroll(&mut self) -> bool {
        std::mem::take(&mut self.restore_editor)
    }

    fn reveal_import(&mut self) {
        self.returning.clear();
        self.query = TextEdit::new("");
        self.filters = Default::default();
        self.completing = false;
        self.submit_query = None;
    }

    pub fn picture(&self) -> Option<&Value> {
        self.selected.as_ref().or_else(|| self.visible.first().map(|&i| &self.items[i].meta))
    }
    pub fn new() -> Self {
        let paused = rune::AnimationControl::new();
        paused.pause();
        Self { paused, columns: Cell::new(1), prefs: json!({}), ..Self::default() }
    }
    fn layout(&self, cols: usize) -> Grid {
        if self.columns.get() == cols && !self.layout.borrow().is_empty() {
            return self.layout.borrow().clone();
        }
        self.columns.set(cols);
        let mut plan = vec![];
        let mut pos = 0;
        while pos < self.visible.len() {
            let day = &self.items[self.visible[pos]].day;
            let count = self.visible[pos..].iter().take_while(|&&i| self.items[i].day == *day).count();
            for start in (0..count).step_by(cols) {
                plan.push((pos + start, pos + (start + cols).min(count), start == 0));
            }
            pos += count;
        }

        let grid = Rc::new(plan);
        *self.layout.borrow_mut() = grid.clone();
        grid
    }
    fn filter(&mut self) {
        self.layout_version += 1;
        self.layout.take();
        self.visible.clear();
        for (i, item) in self.items.iter_mut().enumerate() {
            let matches = self.filters.iter().enumerate().all(|(i, f)| f.is_empty() || item.values(i).contains(&f.as_str()));
            if item.outside_query || !matches && item.id() == self.returning {
                item.day = if item.edited {
                    "Just edited"
                } else if item.meta["source"] == "join" {
                    "Just joined"
                } else if item.meta["source"] == "frame" {
                    "Kept frame"
                } else {
                    "From editor"
                }
                .into();
                self.visible.insert(0, i);
            } else if matches {
                self.visible.push(i);
            }
        }
        self.positions.clear();
        self.positions.extend(self.visible.iter().enumerate().map(|(pos, &i)| (self.items[i].id.clone(), pos)));
        self.picks.retain(|id| self.positions.contains_key(id.as_str()));
        self.pick_order.retain(|id| self.picks.contains(id));
        if let Some(pos) = self.position() {
            self.selected = Some(self.items[self.visible[pos]].meta.clone());
        } else {
            self.selected = None;
            self.details = false;
            self.draft = None;
            self.end_preview();
        }
        if self.picks.is_empty() {
            self.tag = None;
        }
    }
    pub fn version(&self) -> u64 {
        self.layout_version
    }
    pub fn end_preview(&mut self) {
        if self.large {
            self.confirmation = None;
        }
        self.large = false;
        self.motion = None;
        self.resume_frame.set(None);
        self.preview.take();
    }
    fn close_details(&mut self, tx: &mut Tx) {
        self.details = false;
        if let Some(pos) = self.position() {
            tx.focus_when_shown(format!("details-{}", self.items[self.visible[pos]].id()), tx.by_keys());
        }
    }
    fn confirm(&mut self, notice: &mut String, text: String) {
        if !self.large {
            notice.clone_from(&text);
        }
        self.confirmation = Some(Confirmation { text, until: Instant::now() + Duration::from_millis(1400) });
    }
    fn preview_position(&self) -> Option<(usize, usize)> {
        if self.pick_order.len() > 1 {
            let id = field(self.selected.as_ref()?, "id");
            Some((self.pick_order.iter().position(|v| v == id)?, self.pick_order.len()))
        } else {
            Some((self.position()?, self.visible.len()))
        }
    }
    fn preview_step(&mut self, next: bool) {
        if self.pick_order.len() <= 1 {
            self.adjacent(next, false);
            return;
        }
        let Some((pos, _)) = self.preview_position() else { return };
        let to = if next { pos.checked_add(1) } else { pos.checked_sub(1) };
        if let Some(i) = to.and_then(|p| self.pick_order.get(p)).and_then(|id| self.index(id)) {
            self.selected = Some(self.items[i].meta.clone());
        }
    }
    fn close_preview(&mut self, tx: &mut Tx) {
        self.end_preview();
        self.restore_scroll(tx);
        tx.unclipped_flights();
    }
    pub fn leave_grid(&mut self) {
        self.confirmation = None;
        self.compare = None;
        self.join = None;
        self.resize = None;
        self.choose_columns = false;
        self.completing = false;
        self.viewer = None;
        self.in_grid = false;
        self.submit_query = None;
        self.deferred = false;
        self.menu = None;
    }
    pub fn restore_scroll(&self, tx: &mut Tx) {
        tx.scroll_to_instant("captures", 0., self.scroll_y.get());
        if let Some(pos) = self.position() {
            tx.focus_when_shown(format!("capture-{}", self.items[self.visible[pos]].id()), tx.by_keys());
            let rows = self.layout(self.columns.get());
            let i = rows.partition_point(|&(_, end, _)| end <= pos);
            tx.scroll_center_unless_visible_in_instant(
                "captures",
                format!("capture-rows-{}/{}", self.columns.get(), self.items[self.visible[rows[i].0]].id()),
            );
        }
    }
    pub fn awaiting_selection(&self) -> bool {
        self.selected.is_some() && self.position().is_none()
    }
    fn position(&self) -> Option<usize> {
        let id = field(self.selected.as_ref()?, "id");
        self.positions.get(id).copied()
    }
    pub fn adjacent(&mut self, next: bool, only_images: bool) -> bool {
        let Some(pos) = self.position() else { return false };
        let pick = |&i: &usize| !only_images || self.items[i].meta["kind"] != "video";
        let index = if next { self.visible[pos + 1..].iter().copied().find(pick) } else { self.visible[..pos].iter().copied().rev().find(pick) };
        let Some(i) = index else { return false };
        self.pick(i, false, false);
        true
    }
    pub fn has_bar(&self) -> bool {
        !self.picks.is_empty() || !self.undo.is_empty()
    }
    pub fn ready(&self) -> bool {
        let loaded = |img: &Image| img.is_ready() || img.error().is_some();
        let ready = self.images.borrow().iter().all(|(_, _, image)| loaded(image))
            && self.preview.borrow().as_ref().is_none_or(|p| loaded(&p.full))
            && self.join.as_ref().is_none_or(join::Join::ready);
        self.loading_images.set(!ready);
        ready
    }
    fn evict(&self, cache: &ImageCache, stale: impl Fn(&Path) -> bool, stale_preview: impl Fn(&Path) -> bool) {
        self.images.borrow_mut().retain(|(path, _, image)| {
            let keep = !stale(path);
            if !keep {
                cache.evict(image.id());
            }
            keep
        });
        if let Some(p) = self.preview.borrow_mut().take_if(|p| stale_preview(&p.path)) {
            cache.evict(p.full.id());
        }
    }
    pub fn refresh_render(&mut self, cache: &ImageCache, meta: Value) {
        if self.selected.as_ref().is_some_and(|v| v["id"] == meta["id"]) {
            self.selected = Some(meta.clone());
        }
        let Some(i) = self.items.iter().position(|it| it.meta["id"] == meta["id"]) else { return };
        let item = &self.items[i];
        let path = PathBuf::from(field(&meta, "thumb"));
        let Some(modified) = preview_stamp(&path) else { return };
        if item.edited && item.modified == Some(modified) && item.path == path && item.meta["image_version"] == meta["image_version"] {
            return;
        }
        self.evict(cache, |p| p == item.path || p == path, |p| p.parent() == path.parent());
        let item = &mut self.items[i];
        item.directory = path.parent().and_then(|dir| dir.metadata().ok()).map(|m| m.ino());
        item.path = path;
        item.edited = true;
        item.modified = Some(modified);
        item.meta = meta;
    }
    pub fn poll(&mut self, tx: &mut Tx) -> bool {
        let frame = self.join.as_mut().is_some_and(|j| j.poll(tx)) || self.poll_frames(tx);
        let mut expired = false;
        if self.large
            && let Some(done) = &self.confirmation
        {
            if let Some(delay) = done.until.checked_duration_since(Instant::now()) {
                tx.wake_after(delay);
            } else {
                self.confirmation = None;
                tx.instant();
                expired = true;
            }
        }
        let loaded = self.loading_images.get() && self.ready();
        (self.large || self.prefs["library_preview"] == true) && self.preview.get_mut().as_mut().is_some_and(Preview::advance) || loaded || expired || frame
    }
    fn update(&mut self, entries: Vec<Item>, cache: Option<&ImageCache>) {
        if !std::mem::take(&mut self.refresh_restored)
            && self.in_grid
            && !self.awaiting_selection()
            && !self.large
            && !self.items.is_empty()
            && self.query.text.is_empty()
            && let Some(offset) = entries.iter().position(|it| it.id() == self.items[0].id())
            && offset > 0
            && entries.len() - offset == self.items.len()
            && entries[offset..].iter().zip(&self.items).all(|(a, b)| a.meta == b.meta && a.modified == b.modified && a.directory == b.directory)
        {
            self.deferred = true;
            return;
        }
        self.deferred = false;
        if let Some(cache) = cache {
            let stale = |path: &Path| {
                let Some(id) = path.parent().and_then(Path::file_name).and_then(|v| v.to_str()) else { return true };
                let old = self.items.iter().find(|it| it.id() == id);
                let new = entries.iter().find(|it| it.id() == id);
                !matches!((old, new), (Some(a),Some(b)) if a.path == b.path && a.modified == b.modified && a.directory == b.directory
                    && a.meta["image_version"] == b.meta["image_version"])
            };
            self.evict(cache, stale, stale);
        }
        self.items = entries;
        self.dates();
    }
    fn dates(&mut self) {
        let now = Local::now();
        for item in &mut self.items {
            item.date(now)
        }
        for (i, choices) in self.choices.iter_mut().enumerate() {
            let mut seen = BTreeSet::new();
            *choices = self.items.iter().flat_map(|it| it.values(i)).filter(|s| !s.is_empty() && seen.insert(*s)).map(str::to_owned).collect();
            if i != 3 {
                choices.sort()
            }
        }
        self.filter()
    }
    fn index(&self, id: &str) -> Option<usize> {
        self.positions.get(id).map(|&pos| self.visible[pos])
    }
    fn image_version(&self, id: &str) -> Option<&str> {
        self.items[self.index(id)?].image_version()
    }
    fn save_label(&self, id: &str) -> String {
        let Some(i) = self.index(id) else { return id.to_owned() };
        let item = &self.items[i];
        if item.current() { safe_text(name(&item.meta), 32) } else { id.to_owned() }
    }
    fn picked_pictures(&self) -> Option<Vec<Picture>> {
        self.pick_order.iter().map(|id| Some(Picture { id: id.clone(), version: self.image_version(id)?.to_owned() })).collect()
    }
    fn unchanged_picture(&self, source: &Picture) -> Option<&Item> {
        let item = &self.items[self.index(&source.id)?];
        (item.image_version() == Some(source.version.as_str())).then_some(item)
    }
    fn pick_id(&mut self, id: &str, extend: bool, toggle: bool) {
        if let Some(i) = self.index(id) {
            self.pick(i, extend, toggle);
        }
    }
    fn clear_picks(&mut self) {
        self.picks.clear();
        self.pick_order.clear();
    }
    fn select_in_order(&mut self, ids: Vec<String>) {
        self.picks = ids.iter().cloned().collect();
        self.pick_order = ids;
    }
    fn pick(&mut self, i: usize, extend: bool, toggle: bool) {
        let Some(item) = self.items.get(i) else { return };
        let id = item.id().to_owned();
        self.draft = None;
        self.selected = Some(item.meta.clone());
        let extend = extend && self.picks.contains(&self.anchor);
        if !toggle {
            self.clear_picks()
        }
        if extend && let (Some(&start), Some(&end)) = (self.positions.get(self.anchor.as_str()), self.positions.get(id.as_str())) {
            for &j in &self.visible[start.min(end)..=start.max(end)] {
                self.picks.insert(self.items[j].id().into());
            }
            self.pick_order = self.visible.iter().map(|&i| self.items[i].id()).filter(|id| self.picks.contains(*id)).map(str::to_owned).collect();
        } else {
            self.anchor = id.clone();
            if !self.picks.insert(id.clone()) {
                self.picks.remove(&id);
                self.pick_order.retain(|v| v != &id);
                self.anchor = self.pick_order.last().cloned().unwrap_or_default();
                self.selected = self.index(&self.anchor).map(|i| self.items[i].meta.clone());
            } else {
                self.pick_order.push(id);
            }
        }
        if self.picks.is_empty() {
            self.tag = None;
            self.selected = None;
            self.details = false
        }
    }
}

pub fn stamp(path: &Path) -> Option<(u64, std::time::SystemTime)> {
    let meta = path.metadata().ok()?;
    Some((meta.ino(), meta.modified().ok()?))
}

pub fn watch(handle: AppHandle<Window>) {
    use notify::{Event, RecursiveMode, Watcher};
    std::thread::spawn(move || {
        let root = line::home();
        let dir = root.join("captures");
        let edits = root.join("run/library-edits");
        let uploads = root.join("uploaders");
        let socket = root.join("run/shatter.sock");
        let (send, events) = mpsc::channel::<bool>();
        let captures = dir.clone();
        let mut watcher = notify::recommended_watcher(move |event: notify::Result<Event>| {
            if let Ok(event) = event {
                if event.kind.is_access() {
                    return;
                }
                if !event.need_rescan() {
                    for path in &event.paths {
                        let Ok(path) = path.strip_prefix(&captures) else { continue };
                        if path.components().count() <= 1
                            || path.file_name().is_some_and(|name| matches!(name.to_str(), Some("meta.json" | "edit.json" | "edit-history.json" | "render.png" | "thumb.jpg" | "original.mp4" | "original.png")))
                        {
                            let _ = send.send(true);
                        } else if path.ends_with("text.json") {
                            let _ = send.send(false);
                        }
                    }
                    return;
                }
            }
            let _ = send.send(true);
        })
        .ok();
        if let Some(watcher) = &mut watcher {
            let _ = watcher.watch(&dir, RecursiveMode::Recursive);
        }
        let settings = root.join("settings.json");
        let progress = root.join("run/folder-progress.json");
        let modified = || [&dir, &edits, &uploads, &settings, &progress].map(|path| stamp(path));
        let mut last = modified();
        let mut resident = stamp(&socket);
        let clock = || {
            let now = Local::now();
            (now.timestamp() / 60, now.date_naive(), now.offset().local_minus_utc())
        };
        let mut time = clock();
        let mut last_screen = None;
        let mut next_screen_check = None;
        loop {
            let now = Instant::now();
            if next_screen_check.is_none() || (next_screen_check.is_some_and(|next| now >= next) && handle.is_visible()) {
                next_screen_check = Some(now + Duration::from_secs(2));
                let access = line::connect("shatter.sock")
                    .ok()
                    .and_then(|socket| line::ask_on(socket, json!({"ask":"screen.permission"}), Duration::from_millis(750)).ok())
                    .and_then(screen_access);
                if let Some(access) = access && last_screen != Some(access) {
                    last_screen = Some(access);
                    handle.update(move |s, _| s.set_screen_access(access));
                }
            }
            std::thread::sleep(Duration::from_millis(550));
            let (rescanned, text_changed) = events.try_iter().fold((false, false), |(files, text), file| (files || file, text || !file));
            let next = modified();
            let next_resident = stamp(&socket);
            let restarted = next_resident.is_some() && resident != next_resident;
            resident = next_resident;
            let now = clock();
            if rescanned || text_changed || restarted || next != last || time != now {
                let changed = rescanned || next[..2] != last[..2];
                let importing = if next[4].is_some() && next[4] != last[4] { ask(json!({"ask":"history.progress"})).ok() } else { None };
                let preferences = next[3] != last[3];
                let shared = next[2] != last[2];
                last = next;
                let date_changed = (time.1, time.2) != (now.1, now.2);
                time = now;
                handle.update(move |s, _| {
                    words::invalidate(s);
                    if preferences || restarted && s.page != "Library" {
                        s.library_preferences();
                    }
                    if let Some(data) = importing
                        && data["active"] == true
                        && let Some(v) = &mut s.library.viewer
                    {
                        v.progress = format!("{} of {}", data["done"], data["total"]);
                        return;
                    }
                    if preferences && !changed && !restarted && !date_changed && !text_changed && !shared {
                        return;
                    }
                    if s.page == "Library" {
                        if restarted {
                            s.library();
                            return;
                        }
                        if changed || ((text_changed || date_changed) && !s.library.query.text.trim().is_empty()) {
                            s.search();
                        } else {
                            s.library.dates();
                        }
                        if shared {
                            s.shared()
                        }
                    } else if s.page == "Editor" && restarted {
                        s.retry_editor_after_restart();
                    } else if s.page == "Uploaders" && shared {
                        s.uploaders();
                    }
                });
            }
        }
    });
}

impl Window {
    fn apply_preferences(&mut self, reply: Value) {
        ui::appearance_settings(&reply);
        settings::follow_values(self, &reply);
        let mut prefs = json!({});
        for item in line::items(&reply, "settings") {
            let key = field(item, "key");
            if key.starts_with("library_") || key.starts_with("hotkey_") || key == "viewer_keep_zoom" {
                prefs[key] = item["value"].clone();
            }
        }
        LEVEL.with_borrow_mut(|(handle, top)| {
            let on = prefs["library_on_top"] == true;
            if *top != on && let Some(window) = handle {
                window.set_always_on_top(on)
            }
            *top = on;
        });
        prefs["startup_warning"] = reply["warning"].clone();
        self.library.prefs = prefs;
    }
    pub(super) fn library_preferences(&mut self) {
        self.read_preferences(None)
    }
    pub fn start_page(&mut self) {
        self.read_preferences(Some(self.editor_generation()))
    }
    fn read_preferences(&mut self, opening: Option<u64>) {
        if rune::is_headless() {
            self.run_quietly(
                || ask(json!({"ask":"screen.permission"})),
                |s, reply| {
                    if let Some(access) = screen_access(reply) {
                        s.set_screen_access(access);
                    }
                },
            );
        }
        let generation = self.library.prefs_generation;
        self.dispatch(
            || ask(json!({"ask":"settings.list"})),
            move |s, result| {
                let current = opening.is_none_or(|page| s.editor_generation() == page);
                match result {
                    Ok(reply) if s.library.prefs_generation == generation => s.apply_preferences(reply),
                    Ok(_) => (),
                    Err(why) => {
                        if current {
                            s.fail(why);
                        }
                        return;
                    }
                }
                if opening.is_some() && current {
                    match s.page {
                        "Library" => s.load_library(),
                        page => s.show_page(page),
                    }
                }
            },
        )
    }
    pub fn library(&mut self) {
        self.library_preferences();
        self.load_library()
    }
    fn load_library(&mut self) {
        self.search();
        self.shared()
    }
    fn shared(&mut self) {
        self.run_quietly(
            || ask(json!({"ask":"window.shared"})),
            |s, result| s.library.shared = line::strings(&result, "ids").map(str::to_owned).collect(),
        )
    }
    pub fn search(&mut self) {
        let query = self.library.query.text.clone();
        if query != self.library.displayed_query {
            self.library.returning.clear();
        }
        let returning = self.library.returning.clone();
        let current = self.library.generation.clone();
        let generation = current.fetch_add(1, Ordering::Relaxed) + 1;
        let listing = query.trim().is_empty();
        self.library.suggestions.clear();
        self.library.active_suggestion = None;
        if !listing && self.library.completing {
            let input = query.clone();
            let token = current.clone();
            self.run_quietly(
                move || {
                    if generation != token.load(Ordering::Relaxed) {
                        return Ok(vec![]);
                    }
                    let result = ask(json!({"ask":"history.complete","query":input}))?;
                    Ok(line::strings(&result, "items").map(str::to_owned).collect())
                },
                move |s, items| {
                    if generation == s.library.generation.load(Ordering::Relaxed) {
                        s.library.suggestions = items
                    }
                },
            );
        }
        let search = query.clone();
        self.dispatch(
            move || load_items(&search, &returning, false, || generation == current.load(Ordering::Relaxed)),
            move |s, result| {
                if generation == s.library.generation.load(Ordering::Relaxed) && s.page == "Library" {
                    let items = match result {
                        Ok(items) => items,
                        Err(why) => return s.fail(why),
                    };
                    s.library.update(items, s.cache.as_ref());
                    if s.library.large {
                        s.load_playback();
                    }
                    s.library.displayed_query = query;
                    if listing && s.library.items.is_empty() {
                        s.dispatch(
                            || ask(json!({"ask":"keys.list"})).is_ok_and(|reply| reply["registered"].as_u64().unwrap_or(0) > 0),
                            |s, active| s.library.shortcuts_active = active,
                        );
                    }
                    if s.opening && let Some(cache) = &s.cache {
                        for &i in s.library.visible.iter().take(16) {
                            let item = &s.library.items[i];
                            if item.current() {
                                s.library.thumbnail(cache, item).warm();
                            }
                        }
                    }
                    if s.library.submit_query.take().as_ref() == Some(&s.library.displayed_query)
                        && let Some(&i) = s.library.visible.first()
                    {
                        s.show_match(i);
                    }
                }
            },
        );
    }
    fn show_match(&mut self, i: usize) {
        if !self.library.items[i].current() {
            self.search();
            return;
        }
        let item = &self.library.items[i].meta;
        if !self.library.large && (animation_frames(item).is_some() || item["match_boxes"].as_array().is_some_and(|boxes| !boxes.is_empty())) {
            self.library.pick(i, false, false);
            self.begin_preview();
        } else {
            self.open_capture(i);
        }
    }
    fn open_capture(&mut self, i: usize) {
        if self.page != "Library" {
            return;
        }
        self.library.pick(i, false, false);
        self.go("Editor")
    }
}
pub(crate) fn display_text(value: &str) -> String {
    safe_text(value, 256)
}

pub(super) fn library_text(value: &str) -> String {
    safe_text(value, 8192)
}

fn load_items(query: &str, returning: &str, pictures_only: bool, active: impl Fn() -> bool) -> Reply<Vec<Item>> {
    let listing = query.trim().is_empty();
    let mut request = json!({"ask":if listing {"history.list"} else {"history.search"},"query":query.trim(),"limit":1000});
    if !active() {
        return Ok(Vec::new());
    }
    let root = line::home().join("captures");
    let mut entries = Vec::new();
    let mut cursors = BTreeSet::new();
    let mut answer = ask(request.clone())?;
    std::thread::scope(|scope| loop {
        if !active() {
            return Ok(Vec::new());
        }
        let Value::Array(batch) = answer["captures"].take() else { return Err("Cannot read the capture list.".into()) };
        let before = field(&answer, "next_before");
        let next = if !before.is_empty() {
            if batch.last().is_none_or(|item| field(item, "id") != before)
                || !cursors.insert(before.to_owned())
                || listing && request["before"].as_str().is_some_and(|last| last <= before)
            {
                return Err("Cannot continue the capture list.".into());
            }
            request["before"] = json!(before);
            let more = request.clone();
            let deadline = line::deadline();
            Some(scope.spawn(move || line::with_deadline(deadline, || ask(more))))
        } else {
            None
        };
        drop(answer);
        entries.extend(
            batch.into_iter().take_while(|_| active()).filter(|meta| !pictures_only || meta["kind"] != "video").filter_map(|meta| Item::load(&root, meta)),
        );
        let Some(next) = next else {
            if !listing
                && !returning.is_empty()
                && !entries.iter().any(|item| item.id() == returning)
                && let Ok(meta) = ask(json!({"ask":"history.show","id":returning}))
                && let Some(mut item) = Item::load(&root, meta)
            {
                item.outside_query = true;
                entries.push(item);
            }
            return Ok(entries);
        };
        answer = next.join().map_err(|_| "Cannot continue the capture list.")??;
    })
}

fn safe_text(value: &str, limit: usize) -> String {
    use std::fmt::Write;
    let mut shown = String::new();
    for (i, ch) in value.chars().enumerate() {
        if i == limit {
            shown.push('…');
            break;
        }
        if ch.is_control() || matches!(ch, '\u{061c}' | '\u{200e}'..='\u{200f}' | '\u{2028}'..='\u{202e}' | '\u{2066}'..='\u{2069}') {
            let _ = write!(shown, "\\u{:04x}", ch as u32);
        } else {
            shown.push(ch);
        }
    }
    shown
}

pub fn name(v: &Value) -> &str {
    let filename = field(v, "name");
    let id = field(v, "id");
    let source = field(v, "source");
    let generated =
        filename.strip_prefix("Shatter-").and_then(|rest| rest.strip_prefix(id)).is_some_and(|suffix| matches!(suffix, "" | ".png" | ".mp4"))
            || matches!(source, "region" | "file-region" | "window" | "file-window" | "screen" | "display" | "all")
                && filename.strip_suffix(".png") == Some(source)
            || source == "overlay" && filename == "Selection.png"
            || source == "compare" && filename == "Comparison.png"
            || matches!(source, "record" | "sample") && filename.starts_with("record-") && filename.ends_with(".mp4");
    if !filename.trim().is_empty() && !generated {
        return filename;
    }
    ["title", "app"].into_iter().map(|key| field(v, key)).find(|x| !x.trim().is_empty()).unwrap_or_else(|| match source {
        "region" | "file-region" | "overlay" => "Area",
        "screen" | "display" | "all" => "Screen",
        "window" | "file-window" => "Window",
        "compare" => "Comparison",
        _ if v["kind"] == "video" => "Recording",
        _ if animation_frames(v).is_some() => "Animation",
        _ => "Picture",
    })
}

fn place(path: &str) -> String {
    let home = std::env::var("HOME").unwrap_or_default();
    path.strip_prefix(&home)
        .filter(|rest| !home.is_empty() && rest.starts_with('/'))
        .map_or_else(|| path.to_owned(), |rest| format!("~{rest}"))
        .replace('/', "/\u{200b}")
}
fn captured(at: &str) -> String {
    DateTime::parse_from_rfc3339(at).map(|at| at.with_timezone(&Local).format("%a, %b %-d, %Y %H:%M").to_string()).unwrap_or_default()
}
fn source(kind: &str) -> String {
    match kind {
        "region" | "file-region" | "overlay" => "Area".into(),
        "file-window" => "Window".into(),
        "screen" | "display" | "all" => "Screen".into(),
        "record" | "sample" => "Recording".into(),
        "stitch" => "Scroll".into(),
        _ => {
            let mut label = kind.replace('-', " ");
            if let Some(first) = label.get_mut(..1) {
                first.make_ascii_uppercase()
            }
            label
        }
    }
}

const SELECTION_CHANGED: &str = "The selection changed. Check it and try again.";

fn save_capture(id: &str, version: &str) -> Reply<Value> {
    line::file_command(&["save", id, "--if-unchanged", version])
}

fn details(l: &Library, k: Look, v: &Value) -> El {
    let panel = col().grow(0.).gap(12.).px(12.).py(12.).child(light::card(k)).child(
        row().w_full().center_y().justify_between().child(k.label("Details", k.ink, 14., 600.)).child(glyph(
            k,
            "close-details",
            "Close details",
            &icons::X,
            |s, tx| s.library.close_details(tx),
        )),
    );
    let action = if v["kind"] == "video" {
        let id = field(v, "id").to_owned();
        let version = field(v, "image_version").to_owned();
        button(k, "save-video", "Save", true, move |s, _| {
            if s.library.image_version(&id) != Some(version.as_str()) {
                return s.fail(SELECTION_CHANGED.into());
            }
            let capture = id.clone();
            let version = version.clone();
            s.run(move || save_capture(&capture, &version), |s, response| s.notice = format!("Saved {}", field(&response, "path")))
        })
    } else {
        button(k, "edit", "Edit", false, |s, _| s.go("Editor"))
    };
    let title = field(v, "title");
    let heading = if title.trim().is_empty() { name(v) } else { title };
    let name_text = library_text(heading);
    let mut pane = scroll("details")
        .w_full()
        .gap(14.)
        .padding(4.)
        .child(k.label(&name_text, k.ink, 15., 500.).w_full().truncate_middle().help_when_truncated(name_text));
    if let Some(draft) = l.draft.as_ref().filter(|draft| draft.matches(v)) {
        return panel.child(details::form(draft, v, k, pane));
    }
    let facts = [
        ("Size", format!("{} × {}", v["w"], v["h"])),
        ("App", field(v, "app").to_owned()),
        ("Captured", captured(field(v, "at"))),
        ("Source", source(field(v, "source"))),
        ("Frames", animation_frames(v).map(|n| n.to_string()).unwrap_or_default()),
    ];
    let other = [
        ("File name", field(v, "name").to_owned()),
        ("Notes", field(v, "notes").to_owned()),
        ("Saved", place(field(v, "saved"))),
        ("Tags", line::strings(v, "tags").collect::<Vec<_>>().join(", ")),
    ];
    let mut actions = row().w_full().gap(4.).child(action.px(3.)).child(details::edit_button(k).px(3.));
    if v["kind"] != "video" {
        actions = actions.child(button(k, "compare-cutout", "Compare cutout", false, compare::cutout).px(3.));
    }
    if k.scale > 1.35 {
        actions = actions.flex_wrap();
    }
    let add_fact = |pane: El, (title, item): (&str, String)| {
        if item.is_empty() || title == "File name" && item == heading && item.chars().count() < 30 {
            return pane;
        }
        let text = library_text(&item);
        let mut value = k.label(&text, k.ink, 13., 400.).w_full().wrap_anywhere();
        if title == "Size" {
            value = value.font(k.text(13., 400.).mono());
        }
        pane.child(col().gap(2.).w_full().child(k.label(title, k.soft, 12., 400.)).child(value))
    };
    pane = facts.into_iter().fold(pane, add_fact);
    if !field(v, "frame_source").is_empty() {
        pane = pane.child(button(k, "frame-source", "Open source", false, |s, _| s.open_frame_source()));
    }
    pane = pane.child(actions);
    panel.child(other.into_iter().fold(pane, add_fact))
}

impl Library {
    fn paint(&self, panel: El, image: &Image, k: Look) -> El {
        if k.reduced || self.prefs["library_animation"] != true {
            panel.pixels_fit(&image.controlled(&self.paused), SurfaceFit::Fit)
        } else {
            panel.pixels_fit(image.pixels(), SurfaceFit::Fit)
        }
    }
    fn thumbnail(&self, cache: &ImageCache, item: &Item) -> Image {
        let path = if self.prefs["library_animation"] == true && item.animated() {
            Path::new(field(&item.meta, "original"))
        } else {
            &item.path
        };
        self.image(cache, item, path, 260)
    }
    fn image(&self, cache: &ImageCache, item: &Item, path: &Path, size: u16) -> Image {
        let mut images = self.images.borrow_mut();
        if let Some(i) = images.iter().position(|(p, px, _)| *px == size && p.as_os_str() == path.as_os_str()) {
            let found = images.remove(i).unwrap();
            images.push_front(found);
        } else {
            images.push_front((path.to_owned(), size, item.image(cache, path, f32::from(size))));
            images.truncate(64);
        }
        images[0].2.clone()
    }
    pub fn poster(&self, cache: &ImageCache) -> Option<Image> {
        let id = field(self.picture()?, "id");
        let item = self.items.get(self.index(id)?)?;
        if !item.current() {
            return None;
        }
        if let Some(pos) = self.position() {
            for j in [pos.checked_sub(1), Some(pos + 1)].into_iter().flatten() {
                if let Some(&i) = self.visible.get(j) {
                    self.thumbnail(cache, &self.items[i]).warm();
                }
            }
        }
        if self.large
            && let Some(p) = self.preview.borrow().as_ref()
            && p.path.parent() == item.path.parent()
            && p.full_ready()
        {
            return Some(p.full.clone());
        }
        Some(self.thumbnail(cache, item))
    }
}

fn playback(k: Look, prefs: &Value) -> rune::AnimationControl {
    let control = rune::AnimationControl::new();
    if k.reduced || prefs["library_animation"] != true {
        control.pause();
        control.seek_frame(0);
    }
    control
}

fn preview(s: &Window, k: Look, item: &Item) -> El {
    let panel = el().fill(k.mat).radius(6.).border(1., k.line);
    let Some(cache) = &s.cache else { return panel };
    if !item.current() {
        return panel;
    }
    let thumb = s.library.thumbnail(cache, item);
    let panel = if s.library.large { panel.picture(item.id()) } else { panel };
    let panel = panel.role("image").label(library_text(name(&item.meta)));
    let panel = if field(&item.meta, "match_directory").is_empty() { panel } else { panel.transition(Transition::none()) };
    let path = if item.edited || item.meta["kind"] == "video" {
        s.library.motion.as_ref()
            .filter(|m| m.source.id == item.id() && m.source.version == field(&item.meta, "image_version"))
            .and_then(|m| m.path.as_ref())
            .unwrap_or(&item.path)
            .clone()
    } else {
        field(&item.meta, "original").into()
    };
    let mut preview = s.library.preview.borrow_mut();
    if preview.as_ref().is_none_or(|p| p.path != path) {
        let full = item.image(cache, &path, 1280.);
        full.warm();
        thumb.warm();
        *preview = Some(Preview { path, full, shown: thumb.clone(), thumb, playback: OnceCell::new() })
    }
    let p = preview.as_mut().unwrap();
    p.advance();
    let panel = panel.on_layout(|s: &mut Window, [_, _, w, h]| s.library.preview_size = [w, h]);
    let [w, h] = s.library.preview_size;
    let mut panel = if s.library.large && w > 0. && h > 0.
        && let Some([iw, ih]) = p.shown.size()
        && iw > 0 && ih > 0
    {
        let scale = (w / iw as f32).min(h / ih as f32);
        let [pw, ph] = [iw, ih].map(|size| (size as f32 * scale).max(1.));
        let background = el()
            .key("preview-image")
            .absolute((w - pw) * 0.5, (h - ph) * 0.5)
            .size(pw, ph)
            .instant_changes()
            .inert()
            .pixels_tile(ui::transparency(), [16.; 2])
            .pixels_tint(k.ink.alpha(0.08));
        let face = el().absolute(0., 0.).size(pw, ph).instant_changes();
        let face = if p.shown.is_animated() {
            let control = p.playback.get_or_init(|| {
                let control = playback(k, &s.library.prefs);
                if let Some(index) = s.library.resume_frame.take() {
                    control.pause();
                    control.seek_frame(index);
                }
                control
            });
            face.pixels_fit(&p.shown.controlled(control), SurfaceFit::Fit)
        } else {
            s.library.paint(face, &p.shown, k)
        };
        panel.child(background.child(face))
    } else {
        s.library.paint(panel, &p.shown, k)
    };
    let meta = &item.meta;
    let Some(boxes) = meta["match_boxes"].as_array().filter(|v| !v.is_empty()) else { return panel };
    let width = meta["match_w"].as_f64().unwrap_or_default() as f32;
    let height = meta["match_h"].as_f64().unwrap_or_default() as f32;
    if width <= 0. || height <= 0. || (p.shown.id() != p.full.id() && p.shown.id() != p.thumb.id()) {
        return panel;
    }
    let scale = (w / width).min(h / height);
    if scale > 0. {
        for (i, b) in boxes.iter().enumerate() {
            let [x, y, bw, bh] = [0, 1, 2, 3].map(|j: usize| b[j].as_f64().unwrap_or_default() as f32 * scale);
            panel = panel.child(
                el().key(format!("match-box-{i}"))
                    .absolute((w - scale * width) / 2. + x - 3., (h - scale * height) / 2. + y - 3.)
                    .size(bw + 6., bh + 6.)
                    .radius(4.)
                    .border(2., k.focus)
                    .fill(k.focus.alpha(0.1))
                    .a11y_hidden(),
            );
        }
    }
    panel
}
#[derive(PartialEq)]
struct DropSource {
    id: String,
    version: String,
    picture: (u64, i64, i64),
    edit: Option<(u64, i64, i64)>,
}

impl DropSource {
    fn read(item: &Item) -> Option<Self> {
        let version = item.image_version()?.to_owned();
        let picture = if item.edited { item.modified? } else { preview_stamp(Path::new(field(&item.meta, "original")))? };
        let edit = preview_stamp(&item.path.parent()?.join("edit.json"));
        if item.edited != edit.is_some() {
            return None;
        }
        Some(Self { id: item.id().to_owned(), version, picture, edit })
    }

    fn current(&self, library: &Library) -> bool {
        library.index(&self.id).and_then(|i| Self::read(&library.items[i])).as_ref() == Some(self)
    }
}

struct DropFiles {
    sources: Arc<Vec<DropSource>>,
    paths: Vec<String>,
    started: Instant,
}

const DRAG_READY: &str = "Files ready. Drag the same selection again.";

fn drop_paths_exist(paths: &[String], count: usize) -> bool {
    paths.len() == count && !paths.is_empty() && paths.iter().all(|p| Path::new(p).is_file())
}

fn library_drag(s: &Window, id: &str) -> Option<DragItem> {
    let l = &s.library;
    l.drag_press.set(true);
    let picked = l.picks.contains(id);
    let mut sources = Vec::new();
    for item in l.visible.iter().map(|&i| &l.items[i]) {
        if !(if picked { l.picks.contains(item.id()) } else { item.id() == id }) {
            continue;
        }
        let Some(source) = DropSource::read(item) else {
            l.drop_files.take();
            s.worker.as_ref()?.0.update(|s, _| s.fail(SELECTION_CHANGED.into()));
            return None;
        };
        sources.push(source);
    }
    if sources.is_empty() || (picked && sources.len() != l.picks.len()) {
        return None;
    }
    let sources = Arc::new(sources);
    let (handle, _) = s.worker.as_ref()?;
    let handle = handle.clone();
    let mut staged = l.drop_files.borrow_mut();
    let paths = if staged.as_ref().is_some_and(|d| {
        d.sources == sources
            && d.started.elapsed() < Duration::from_secs(3600)
            && (d.paths.is_empty() || drop_paths_exist(&d.paths, sources.len()))
    }) {
        if staged.as_ref()?.paths.is_empty() {
            return None;
        }
        staged.take()?.paths
    } else {
        staged.take();
        let token = sources.clone();
        let started = Instant::now();
        let (send, receive) = std::sync::mpsc::sync_channel(0);
        std::thread::spawn(move || {
            let ids: Vec<_> = token.iter().map(|source| &source.id).collect();
            let versions: Vec<_> = token.iter().map(|source| &source.version).collect();
            let result = ask(json!({"ask":"clipboard.drag","paths":ids,"if_unchanged":versions}))
                .map(|v| line::strings(&v, "files").map(str::to_owned).collect::<Vec<_>>());
            if let Err(err) = send.send(result) {
                handle.update(move |s, _| {
                    if !s.library.drop_files.get_mut().as_ref().is_some_and(|d| Arc::ptr_eq(&d.sources, &token)) {
                        return;
                    }
                    if token.iter().any(|source| !source.current(&s.library)) {
                        s.library.drop_files.take();
                        return s.fail(SELECTION_CHANGED.into());
                    }
                    let Some(waiting) = s.library.drop_files.get_mut().as_mut() else { return };
                    match err.0 {
                        Ok(files) if drop_paths_exist(&files, token.len()) => {
                            waiting.paths = files;
                            s.error = false;
                            s.notice = DRAG_READY.into();
                        }
                        reply => {
                            s.library.drop_files.take();
                            s.fail(reply.err().unwrap_or_else(|| "The files could not be prepared. Drag again.".into()))
                        }
                    }
                });
            }
        });
        match receive.recv_timeout(Duration::from_millis(100)) {
            Ok(Ok(paths)) => paths,
            Ok(Err(message)) => {
                s.worker.as_ref()?.0.update(move |s, _| s.fail(message));
                return None;
            }
            Err(_) => {
                *staged = Some(DropFiles { sources, paths: vec![], started });
                s.worker.as_ref()?.0.update(|s, _| {
                    if s.library.drop_files.borrow().as_ref().is_some_and(|d| d.paths.is_empty()) {
                        s.error = false;
                        s.notice = "Preparing files. Drag again when ready.".into();
                    }
                });
                return None;
            }
        }
    };
    let folder = Path::new(paths.first()?).parent()?;
    if !drop_paths_exist(&paths, sources.len())
        || std::fs::File::open(folder).and_then(|f| f.set_modified(SystemTime::now())).is_err()
    {
        s.worker.as_ref()?.0.update(|s, _| s.fail("The files are unavailable. Drag again.".into()));
        return None;
    }
    if sources.iter().any(|v| !v.current(l)) {
        s.worker.as_ref()?.0.update(|s, _| s.fail("The selection changed. Drag again.".into()));
        return None;
    }
    l.outgoing_folder.replace(Some(folder.to_owned()));
    Some(paths.into_iter().fold(DragItem::new().text(""), |item, path| item.file(path)))
}

fn tile(s: &Window, k: Look, i: usize, w: f32, columns: Option<&[(&str, f32)]>) -> El {
    let item = &s.library.items[i];
    let v = &item.meta;
    let id = item.id();
    let selected = s.library.picks.contains(id);
    let current = item.current();
    let title = library_text(if current { name(v) } else { id });
    let drag_id = item.id.clone();
    let open_id = item.id.clone();
    let (key_id, toggle_id, range_id, menu_id, select_id, details_id) =
        (open_id.clone(), open_id.clone(), open_id.clone(), open_id.clone(), open_id.clone(), open_id.clone());
    let list = columns.is_some();
    let height = (w - 6.) * 0.59 + 6.;
    let tile = el()
        .key(format!("capture-{id}"))
        .label(title.to_owned())
        .help(title.to_owned())
        .role("button")
        .a11y_selected(selected)
        .focusable(true)
        .press_on_return()
        .hover_group()
        .press_group()
        .size(w, height)
        .radius(6.)
        .on_press(move |s: &mut Window, tx: &mut Tx| {
            if let Some(p) = tx.press_point() {
                let moved = s.library.press_start.take().is_some_and(|(x, y)| {
                    (p.window_x - x).hypot(p.window_y - y) > rune::drag_out::DRAG_THRESHOLD
                });
                if s.library.drag_press.take() || moved {
                    return;
                }
            }
            if let Some(i) = s.library.index(&open_id) {
                tx.blur();
                match field(&s.library.prefs, "library_click") {
                    "select" => s.library.pick(i, false, false),
                    action if action == "preview" || animation_frames(&s.library.items[i].meta).is_some() => {
                        s.library.pick(i, false, false);
                        s.begin_preview();
                    }
                    _ => s.open_capture(i),
                }
            }
        })
        .on_key(move |s: &mut Window, event, tx| {
            let preview = matches!(&event.key, Key::Text(t) if t == " ");
            if matches!(event.key, Key::Left | Key::Right | Key::Up | Key::Down | Key::Enter) || preview {
                if !tx.key_repeat()
                    && !(preview && s.library.picks.contains(key_id.as_ref()))
                    && s.library.selected.as_ref().is_none_or(|meta| field(meta, "id") != key_id.as_ref())
                {
                    s.library.pick_id(&key_id, false, false);
                }
                return actions::key(s, event, tx);
            }
            false
        })
        .on_press_with(Mods::CMD, move |s: &mut Window| s.library.pick_id(&toggle_id, false, true))
        .on_press_with(Mods::SHIFT, move |s: &mut Window| s.library.pick_id(&range_id, true, false))
        .on_secondary_press(move |s: &mut Window, p, tx| {
            if let Some(i) = s.library.index(&menu_id) {
                actions::menu(s, i, p, tx)
            }
        })
        .drag_out(move |s: &Window| library_drag(s, &drag_id))
        .on_drag_start(|s: &mut Window, _| {
            if s.notice == DRAG_READY {
                s.notice.clear();
            }
        });
    let mut face = el()
        .key("tile-picture")
        .absolute(0., 0.)
        .size(w, height)
        .clip_rounded(6.)
        .fill(if list { k.mat.mix(k.ink, 0.04) } else { k.mat })
        .group_fill(k.mat.mix(k.ink, 0.07))
        .group_motion(motion::EXIT, motion::EXIT)
        .press(k.ink.alpha(0.12))
        .group_press_scale(if k.reduced { 1. } else { 0.97 })
        .press_motion(motion::PRESS, motion::PRESS)
        .inert()
        .a11y_hidden();
    if s.library.prefs["library_preview"] != true {
        face = face.matched(id).matched_motion(motion::FLIGHT);
        if s.library.details || s.library.completing {
            face = face.matched_in_place();
        }
    }
    if current && let Some(cache) = &s.cache {
        let thumb = s.library.thumbnail(cache, item);
        if thumb.error().is_some() {
            face = face.center().child(icon(&icons::INFO, 16.).color(k.soft));
        } else {
            face = s.library.paint(face, &thumb, k);
        }
    }
    face = face.child(
        el().absolute(0., 0.).w_full().h_full().radius(6.).border(if selected { 2. } else { 1. }, if selected { k.focus } else { k.line }).inert(),
    );
    let edge = if list { 0. } else { 1. };
    let fill = if list { k.page.alpha(0.) } else { k.page };
    let select = ui::control(k, &format!("select-{id}"), &format!("Select {title}"), move |s, tx| {
        let extend = tx.mods().shift;
        s.library.pick_id(&select_id, extend, !extend);
        if !tx.by_keys()
            && let Some(pos) = s.library.position()
        {
            tx.focus_when_shown(format!("capture-{}", s.library.items[s.library.visible[pos]].id()), false);
        }
    })
    .absolute(8., 8.)
    .size(26., 26.)
    .border(edge, k.line)
    .fill(fill)
    .role("checkbox")
    .checked(selected)
    .help(if selected { "Deselect" } else { "Select" })
    .child(if selected {
        el().size(15., 15.).center().radius(4.).fill(k.focus).child(icon(&icons::CHECK, 13.).color(k.page))
    } else {
        el().size(15., 15.).radius(4.).border(1.5, k.soft)
    })
    .group_opacity(if selected { 1. } else { 0. }, 1.);
    let details = glyph(k, &format!("details-{id}"), &format!("Details for {title}"), &icons::INFO, move |s, tx| {
        if let Some(i) = s.library.index(&details_id) {
            s.library.pick(i, false, false);
            s.library.details = true;
            tx.focus_when_shown("close-details", true);
        }
    })
    .absolute(w - 34., 8.)
    .size(26., 26.)
    .border(edge, k.line)
    .fill(fill)
    .help("Details")
    .group_opacity(0., 1.);
    let favorite = v["tags"].as_array().is_some_and(|tags| tags.iter().any(|t| t == "favorite"));
    let fav_id = item.id.clone();
    let star = ui::control(k, &format!("favorite-{id}"), if favorite { "Remove favorite" } else { "Favorite" }, move |s, _| {
        let capture = fav_id.clone();
        s.run(move || ask(json!({"ask":"history.tag","id":capture.as_ref(),"tag":"favorite","remove":favorite})), |s, _| s.search());
    })
    .size(26., 26.)
    .border(edge, k.line)
    .fill(fill)
    .help(if favorite { "Remove favorite" } else { "Favorite" })
    .label(format!("{} {title}", if favorite { "Remove favorite from" } else { "Favorite" }))
    .a11y_selected(favorite)
    .child(k.label(if favorite { "★" } else { "☆" }, if favorite { k.focus } else { k.ink }, 17., 500.))
    .group_opacity(if favorite { 1. } else { 0. }, 1.);
    if let Some(columns) = columns {
        return list::row_item(k, current.then_some(item), selected, columns, w, [tile, face, select, details, star]);
    }
    let location = field(&s.library.prefs, "library_title");
    let above = location == "above";
    let caption_height = 28_f32.max(k.field_height() - 4.);
    let offset = if above { caption_height } else { 0. };
    let mut caption = row()
        .w_full()
        .px(3.)
        .min_h(caption_height)
        .center_y()
        .gap(5.)
        .child(k.label(&title, k.ink, 13., 500.).truncate_middle().help_when_truncated(title.clone()).grow(1.));
    if item.edited {
        caption = caption.child(icon(&icons::PENLINE, 12.).color(k.soft).label("Edited").help("Edited"))
    }
    if s.library.shared.contains(id) || !field(v, "shared").is_empty() {
        caption = caption.child(icon(&icons::ARROWUPRIGHT, 13.).color(k.soft).label("Shared").help("Shared"))
    }
    let split_caption = k.scale > 1.5;
    if !item.duration.is_empty() && !split_caption {
        caption = caption.child(k.label(&item.duration, k.soft, 12., 500.))
    }
    let tile = tile.child(face);
    let time = k.label(&item.time, k.soft, 12., 400.);
    let mut card = col().key(format!("card-{id}")).w(w).hover_group().hover_motion(motion::EXIT, motion::EXIT);
    if field(v, "match_directory").is_empty() {
        card = card.transition(Transition::opacity()).transition_motion(motion::ENTER, motion::EXIT);
    }
    if above {
        card = card.child(caption.child(time)).child(tile);
    } else if location == "hidden" {
        card = card.child(tile);
    } else if split_caption {
        let mut description = row().w_full().px(3.).gap(8.).center_y().child(time);
        if !item.duration.is_empty() {
            description = description.child(k.label(&item.duration, k.soft, 12., 500.));
        }
        card = card.child(tile).child(caption).child(description);
    } else {
        card = card.child(tile).child(caption.child(time));
    }
    let line = field(v, "match");
    if current && !line.is_empty() && line != title {
        let line = library_text(line);
        card = card.child(k.label(&line, k.soft, 12., 400.).key(format!("match-{id}")).px(3.).max_w(w).truncate().help_when_truncated(line));
    }
    card.child(select.absolute(8., 8. + offset)).child(star.absolute(w - 64., 8. + offset)).child(details.absolute(w - 34., 8. + offset))
}
fn grid(s: &Window, k: Look, free: f32) -> El {
    let l = &s.library;
    let cols = if l.list() { 1 } else { ((free + 14.) / (218. * k.scale.min(1.4))).floor().max(1.) as usize };
    let w = ((free + 14.) / cols as f32 - 14.).floor();
    let reason_height = if l.displayed_query.trim().is_empty() { 0. } else { 18. * k.scale };
    let h = if l.list() {
        52.
    } else {
        reason_height
            + (w - 6.) * 0.59
            + if l.prefs["library_title"] == "hidden" {
                20.
            } else if k.scale > 1.5 {
                k.field_height() + 17. * k.scale + 12.
            } else {
                k.field_height() + 16.
            }
    };
    let plan = l.layout(cols);
    let (key, heights) = (plan.clone(), plan.clone());
    let columns = l.list().then(|| l.sizes(w, k.scale));
    let strips = col()
        .key(format!("capture-rows-{cols}"))
        .growth(rune::GrowthSpec { spring: motion::ENTER, ..Default::default() })
        .scroll_anchor_off_top()
        .w_full()
        .px(24.)
        .pb(18.)
        .virtual_rows(
            plan.len(),
            h,
            move |s: &Window, i| std::borrow::Cow::Borrowed(s.library.items[s.library.visible[key[i].0]].id()),
            move |s: &Window, i| {
                let (start, end, first) = plan[i];
                let ids = &s.library.visible[start..end];
                let mut r = row().animate_layout().motion(motion::ENTER).gap(14.).h(h);
                for &j in ids {
                    r = r.child(tile(s, k, j, w, columns.as_deref()))
                }
                let mut strip = col();
                if first {
                    strip = strip.child(row().h(34.).center_y().child(k.label(&s.library.items[ids[0]].day, k.ink, 14., 600.).role("heading")))
                }
                strip.child(r)
            },
        )
        .virtual_rows_version((l.layout_version, cols, w.to_bits(), h.to_bits()))
        .virtual_row_heights(move |_: &Window, i| h + if heights[i].2 { 34. } else { 0. })
        .virtual_row_heights_version((l.layout_version, cols, h.to_bits()))
        .virtual_overscan(0.25, 0.10);
    let y = l.scroll_y.clone();
    let grid = scroll("captures")
        .max_w(free + 48.)
        .min_w(free + 48.)
        .on_scroll_offset(move |p| y.set(p.offset[1]))
        .on_hover_change(|s: &mut Window, on, _| {
            s.library.in_grid = on;
            if !on && std::mem::take(&mut s.library.deferred) {
                s.search()
            }
        })
        .child(strips);
    if l.prefs["library_scrollbar"].as_u64().unwrap_or_default() == 0 {
        return grid;
    }
    el().grow(1.)
        .min_h(0.)
        .w(free + 48.)
        .child(grid.on_scroll_offset_state(|s: &mut Window, p, tx| {
            let bar = [p.offset[1], p.max[1], p.viewport[1]];
            if s.library.bar == bar {
                tx.live_only()
            } else {
                s.library.bar = bar;
                tx.instant()
            }
        }))
        .child(list::scrollbar(l, k, free))
}
fn filters(l: &Library, k: Look, width: f32) -> El {
    let mut bar = row().center_y().gap(6.).min_w(0.);
    for (i, title) in ["App", "Kind", "Tag", "Date"].into_iter().enumerate() {
        let value = &l.filters[i];
        if (l.choices[i].len() < 2 && !(i == 2 && !l.choices[i].is_empty())) && value.is_empty() {
            continue;
        }
        let active = !value.is_empty();
        let text = if active { library_text(value) } else { title.to_owned() };
        bar = bar.child(
            ui::control(k, &format!("filter-{}", title.to_lowercase()), title, move |s, tx| {
                let l = &mut s.library;
                l.menu = if l.menu == Some(i) { None } else { Some(i) };
                if l.menu.is_some() {
                    let at = l.choices[i].iter().position(|value| value == &l.filters[i]).map_or(0, |j| j + 1);
                    tx.focus_when_shown(format!("choice-{at}"), true);
                }
            })
            .expanded(l.menu == Some(i))
            .px(8.)
            .gap(4.)
            .max_w(width.min(160.))
            .help(text.clone())
            .fill(if active { k.focus.alpha(0.1) } else { k.mat })
            .child(k.label(&text, k.ink, 13., 500.).min_w(0.).truncate())
            .child(icon(&icons::CHEVRONDOWN, 12.).color(k.soft)),
        );
    }
    bar
}
fn picture_choices<const N: usize>(
    k: Look,
    key: &str,
    label: &str,
    values: [(&'static str, &'static str); N],
    current: &str,
    busy: bool,
    select: fn(&mut Window, &'static str),
) -> El {
    let mut controls = row().w_full().gap(6.).center_y().flex_wrap().role("radiogroup").label(label.to_owned()).focus_group().focus_follows().tab_always(true);
    for (value, title) in values {
        let selected = value == current;
        let choice = ui::control(k, &format!("{key}-{value}"), title, move |s, _| {
            if !selected {
                select(s, value);
            }
        })
        .px(12.)
        .role("radio")
        .checked(selected)
        .focus_selected(selected)
        .disabled(busy)
        .fill(if selected { k.focus.alpha(0.15) } else { k.mat })
        .child(k.label(title, if selected { k.focus } else { k.ink }, 13., 500.).a11y_hidden());
        controls = controls.child(choice);
    }
    controls
}

fn selection_available(s: &Window) -> bool {
    let l = &s.library;
    s.page == "Library"
        && s.words.is_none()
        && !s.capture_menu
        && !s.tools.menu
        && l.viewer.is_none()
        && l.compare.is_none()
        && l.join.is_none()
        && l.resize.is_none()
        && l.draft.is_none()
        && l.tag.is_none()
        && !l.choose_columns
        && l.menu.is_none()
        && !(l.completing && !l.suggestions.is_empty())
}

fn accepts_files(s: &Window) -> bool {
    !s.library.large && selection_available(s)
}

fn import_files(s: &mut Window, paths: &[PathBuf], tx: &mut Tx) {
    if paths.is_empty() || !accepts_files(s) {
        return;
    }
    tx.blur();
    if let [path] = paths && path.symlink_metadata().is_ok_and(|meta| meta.is_dir()) {
        return viewer::drop_folder(s, path, tx);
    }
    let paths = paths.to_vec();
    let n = paths.len();
    let page = s.editor_generation();
    let picked = s.library.picks.clone();
    let query = s.library.query.text.clone();
    let filters = s.library.filters.clone();
    s.run(
        move || {
            let mut ids = Vec::new();
            let mut last = None;
            let mut failure = None;
            for path in paths {
                let reply = match path.to_str() {
                    Some(path) => line::file_command(&["import", path]),
                    None => Err("Choose a file with a readable name.".into()),
                };
                match reply {
                    Ok(item) => {
                        ids.push(field(&item, "id").to_owned());
                        last = Some(item);
                    }
                    Err(why) => {
                        failure.get_or_insert(why);
                    }
                }
            }
            Ok((ids, last, failure))
        },
        move |s, (ids, last, failure)| {
            if s.page != "Library" || s.editor_generation() != page {
                return;
            }
            let count = ids.len();
            if let Some(item) = last {
                if accepts_files(s) && s.library.picks == picked && s.library.query.text == query && s.library.filters == filters {
                    let l = &mut s.library;
                    l.anchor = field(&item, "id").to_owned();
                    l.select_in_order(ids);
                    l.selected = Some(item);
                    if count > 1 {
                        l.details = false;
                    }
                    l.reveal_import();
                }
                s.search();
            }
            if let Some(why) = failure {
                s.fail(if n == 1 { why } else { format!("Imported {count} of {n}. {why}") });
            }
        },
    );
}

fn screen_settings(k: Look) -> El {
    button(k, "screen-settings", "Open System Settings", true, |s, _| {
        if !s.focused || rune::is_headless() {
            return s.fail("Bring Shatter forward to open System Settings.".into());
        }
        s.run(|| ask(json!({"ask":"window.permission","front":true})), |_, _| {})
    })
}

fn library_alerts(mut page: El, l: &Library, k: Look, leading: f32) -> El {
    if let Some(warning) = l.prefs["startup_warning"].as_str() {
        page = page.child(
            row().pl(leading).pr(24.).pb(8.).w_full().child(
                k.label(warning, k.danger, 14., 500.).wrap().min_w(0.).shrink().role("alert").key("startup-warning"),
            ),
        );
    }
    if l.denied && !l.files_only && (!l.items.is_empty() || !l.query.text.is_empty() || !l.undo.is_empty()) {
        page = page.child(
            row()
                .pl(leading)
                .pr(24.)
                .center_y()
                .gap(14.)
                .min_h(48.)
                .w_full()
                .child(k.status("Screen Recording is off for Shatter", 14.).min_w(0.).shrink().wrap())
                .child(screen_settings(k)),
        );
    }
    page
}

pub fn view(s: &Window, k: Look, width: f32, leading: f32) -> El {
    let l = &s.library;
    if let Some(join) = &l.join {
        return join::view(s, k, join, width);
    }
    if let Some(resize) = &l.resize {
        return resize::view(s, k, resize);
    }
    if let Some(c) = &l.compare {
        return compare::view(s, k, c);
    }
    if let Some(viewer) = &l.viewer {
        return viewer::view(s, viewer, k);
    }
    if l.large
        && let Some(pos) = l.position()
        && let Some((page, total)) = l.preview_position()
    {
        let it = &l.items[l.visible[pos]];
        let current = it.current();
        let title = library_text(if current { name(&it.meta) } else { it.id() });
        let navigation = row()
            .center_y()
            .gap(4.)
            .shrink_by(0.)
            .child(
                glyph(k, "preview-previous", "Previous capture", &icons::CHEVRONLEFT, |s, _| s.preview_step(false))
                    .help_keys(["←"])
                    .disabled(page == 0)
                    .opacity(if page == 0 { 0.32 } else { 1. }),
            )
            .child(k.label(&format!("{} of {total}", page + 1), k.soft, 13., 500.).key("preview-position"))
            .child(
                glyph(k, "preview-next", "Next capture", &icons::CHEVRONRIGHT, |s, _| s.preview_step(true))
                    .help_keys(["→"])
                    .disabled(page + 1 == total)
                    .opacity(if page + 1 == total { 0.32 } else { 1. }),
            );
        let count = l.picks.len();
        let label = |action: &str| if count > 1 { format!("{action} {count}") } else { action.to_owned() };
        let mut heading = row()
            .min_w(0.)
            .grow(1.)
            .center_y()
            .gap(8.)
            .child(k.label(&title, k.ink, 14., 500.).min_w(0.).grow(1.).truncate_middle().help_when_truncated(title.clone()));
        if let Some(done) = l.confirmation.as_ref().filter(|_| !s.error) {
            heading = heading.child(
                k.label(&done.text, k.focus, 13., 500.)
                    .key("preview-confirmation")
                    .role("status")
                    .live_region(rune::LiveRegion::Polite)
                    .max_w(width * 0.3)
                    .truncate()
                    .help_when_truncated(done.text.clone()),
            );
        }
        let mut actions = row()
            .center_y()
            .shrink_by(0.)
            .gap(8.)
            .child(actions::action_button(k, "preview-copy", "copy", &label("Copy")))
            .child(actions::action_button(k, "preview-save", "save", &label("Save")));
        if current && animation_frames(&it.meta).is_some() {
            actions = actions.child(button(k, "edit-animation", "Edit all frames", false, |s, _| s.go("Editor")));
        }
        if current && it.meta["kind"] != "video" {
            let (id, name) = (it.id().to_owned(), title);
            actions = actions.child(button(k, "preview-words", "Words", false, move |s, tx| {
                words::open(s, tx, name.clone(), words::Source::Capture(id.clone()));
            }));
        }
        let close = glyph(k, "close-preview", "Close preview", &icons::X, |s, tx| s.library.close_preview(tx)).tab_always(true).help_keys(["Esc"]);
        let picture = preview(s, k, it).w_full().min_h(0.).grow(1.);
        let mut page = col()
            .key("large-preview")
            .focusable(true)
            .tab_index(-1)
            .min_h(0.)
            .w_full()
            .grow(1.)
            .px(24.)
            .pb(20.)
            .gap(8.)
            .child(
                row()
                    .w_full()
                    .gap(12.)
                    .justify_between()
                    .center_y()
                    .child(navigation)
                    .child(heading)
                    .child(actions.child(close)),
            )
            .child(picture);
        if current && l.motion.as_ref().is_some_and(|m| m.pending.is_some()) {
            page = page.child(row().key("preview-loading").w_full().h(32. * k.scale).center().child(k.status("Loading frames…", 13.).busy(true)));
        } else if current
            && let Some(p) = l.preview.borrow().as_ref()
            && let Some(control) = p.playback.get()
        {
            let frames = p.shown.frame_count();
            let ready = s.pending == 0 && it.meta["frames"].as_u64().is_none_or(|n| n == frames as u64);
            page = page.child(frame_controls(k, control, frames, ready, width - 48.));
        }
        return page;
    }
    let mut page = col().key("library").grow(1.).min_h(0.).w_full();
    if accepts_files(s) {
        page = page
            .on_drop_files(import_files)
            .accepts_drag(|s: &Window, paths| {
                let outgoing = s.library.outgoing_folder.borrow();
                outgoing.as_deref().is_none_or(|folder| paths.iter().all(|path| path.parent() != Some(folder)))
            })
            .drop_feedback(|_: &Window, _| rune::DropFeedback::copy());
    }
    if l.items.is_empty() && l.query.text.is_empty() && l.undo.is_empty() && s.pending == 0 {
        let page = library_alerts(page, l, k, leading);
        let title = if l.files_only {
            "This build works with files only"
        } else if l.denied {
            "Shatter needs Screen Recording access to capture."
        } else {
            "No captures yet"
        };
        let mut body = col().w_full().grow(1.).center().pb(52.).gap(12.).child(k.label(title, k.ink, 16., 500.).role("status"));
        let shortcut = field(&l.prefs, "hotkey_region");
        if !l.denied && l.shortcuts_active && !shortcut.is_empty() {
            body = body.child(k.label(&settings::symbols(shortcut), k.soft, 28., 500.).role("status").key("capture-shortcut"));
        }
        let mut actions = row().center_y().gap(8.);
        if !l.denied {
            actions = actions.child(button(k, "empty-capture", "Capture", true, capture::toggle));
        } else if !l.files_only {
            actions = actions.child(screen_settings(k));
        }
        return page.child(light::page(k)).child(body.child(actions.child(viewer::button_open(k, false))));
    }
    let suggesting = l.suggesting();
    let mut input = k
        .input(&l.query, 13.)
        .key("search")
        .label("Search captures")
        .expanded(suggesting)
        .min_w(0.)
        .grow(1.)
        .spellcheck(false)
        .placeholder("Search", k.soft)
        .on_edit(|s: &mut Window| &mut s.library.query)
        .on_key_preview(actions::search_key)
        .on_input_change(|s: &mut Window, tx| {
            tx.scroll_to_instant("captures", 0., 0.);
            s.library.completing = !s.library.query.text.trim().is_empty();
            s.library.submit_query = None;
            s.search()
        })
        .on_submit(|s: &mut Window, tx| {
            if s.library.completing && let Some(i) = s.library.active_suggestion {
                return actions::complete(s, i, tx);
            }
            tx.blur();
            s.library.completing = false;
            if s.library.displayed_query != s.library.query.text {
                s.library.submit_query = Some(s.library.query.text.clone());
            } else if let Some(&i) = s.library.visible.first() {
                s.show_match(i)
            }
        });
    if suggesting && let Some(i) = l.active_suggestion {
        input = input.active_descendant(format!("complete-{i}"));
    }
    let search_width = if width < 870. { 158. } else { 224. };
    let mut search = row()
        .key("search-field")
        .center_y()
        .gap(8.)
        .pl(10.)
        .pr(6.)
        .h(k.field_height())
        .w(search_width)
        .fill(k.mat)
        .radius(6.)
        .child(icon(&icons::SEARCH, 15.).color(k.soft))
        .child(input);
    if !l.query.text.is_empty() {
        search = search.child(glyph(k, "clear-search", "Clear search", &icons::X, |s, tx| {
            tx.blur();
            tx.scroll_to_instant("captures", 0., 0.);
            s.library.query = TextEdit::new("");
            s.library.completing = false;
            s.library.submit_query = None;
            s.search()
        }))
    }
    let tools = row().center_y().gap(2.).child(list::switch(l, k)).child(viewer::button_open(k, true));
    let mut heading = row().center_y();
    let mut trailing = row().gap(12.).center_y();
    if leading >= 86. {
        heading = heading.child(tools.w(leading - 20.));
    } else {
        trailing = trailing.child(tools);
    }
    heading = heading.child(k.label("Captures", k.ink, 21., 600.).role("heading"));
    if s.pending > 0 && l.denied {
        heading = heading.child(k.working().pl(10.));
    } else if !l.items.is_empty() || s.pending == 0 {
        heading = heading.child(k.label(&l.visible.len().to_string(), k.soft, 14., 400.).key("capture-count").pl(10.));
    }
    page = page.on_any_press(|s: &mut Window, button, p, tx| {
        if button == rune::PointerButton::Primary {
            s.library.drag_press.set(false);
            s.library.press_start = Some((p.window_x, p.window_y));
        }
        tx.live_only();
    });
    let stacked = width < 910. || k.scale > 1.35 && width < 1100.;
    let available = if stacked { width - 48. } else { width - leading - search_width - 220. * k.scale };
    let filter = filters(l, k, ((available - 18.) / 4.).max(72.));
    let mut header = row().w_full().pl(if leading >= 86. { 20. } else { 24. }).pr(24.).h(52.).center_y().justify_between().child(heading);
    if stacked {
        header = header.child(trailing.child(search));
        page = page.child(header);
        if l.choices.iter().any(|choices| choices.len() > 1) || !l.choices[2].is_empty() || l.filters.iter().any(|f| !f.is_empty()) {
            page = page.child(row().pl(leading).pb(8.).child(filter))
        }
    } else {
        page = page.child(header.child(trailing.child(filter).child(search)));
    }
    page = library_alerts(page, l, k, leading);
    let inspected = l.position().map(|pos| &l.items[l.visible[pos]]).filter(|item| l.details && item.current());
    let pane = l.picks.len() == 1 && !l.details && l.prefs["library_preview"] == true;
    let cols = ((width - 34.) / (218. * k.scale.min(1.4))).floor();
    let pane_w = if inspected.is_some() {
        (width * 0.32).clamp((240. + 34. * k.scale).min(340.), 340.)
    } else if !pane {
        0.
    } else if l.list() || cols < 2. {
        (width * 0.34).min(420.)
    } else {
        let pitch = (width - 34.) / cols;
        pitch * (420. / pitch).floor().max(1.)
    };
    let free = width - 48. - pane_w;
    let mut body = row().grow(1.).min_h(0.).w_full();
    if l.visible.is_empty() {
        if s.pending == 0 && (!l.query.text.is_empty() || !l.items.is_empty()) {
            page = page.child(light::page(k));
            body = body.center().child(col().center().gap(12.).child(k.label("No matches", k.ink, 16., 500.)).child(button(
                k,
                "show-all-captures",
                "Show all captures",
                false,
                |s, tx| {
                    tx.blur();
                    tx.scroll_to_instant("captures", 0., 0.);
                    s.library.filters = Default::default();
                    s.library.completing = false;
                    s.library.submit_query = None;
                    s.library.query = TextEdit::new("");
                    s.search()
                },
            )))
        }
    } else {
        let mut area = col().w(free + 48.).min_h(0.).h_full();
        if l.list() {
            area = area.child(list::header(l, k, free));
        }
        body = body.child(area.child(grid(s, k, free)));
        if pane && let Some(pos) = l.position() {
            let item = &l.items[l.visible[pos]];
            body = body.child(
                col()
                    .key("preview-pane")
                    .role("region")
                    .label("Preview pane")
                    .w(pane_w)
                    .pr(24.)
                    .pt(if l.list() { 68. } else { 34. })
                    .pb(12.)
                    .gap(8.)
                    .child(preview(s, k, item).w_full().grow(1.).min_h(0.)),
            );
        }
    }
    if let Some(item) = inspected {
        body = body.child(
            details(l, k, &item.meta).w(pane_w - 24.).shrink_by(0.).h_full().fill(k.page).border(1., k.line).clip_rounded(8.).panel(k, 1., 0.),
        )
    }
    page = page.child(body);
    if l.list() && l.choose_columns && !l.visible.is_empty() {
        page = page.child(list::menu(l, k));
    }
    if suggesting {
        let mut popup = ui::popup(k, col(), 1., |s, _| s.library.completing = false)
            .key("completions")
            .role("listbox")
            .label("Search suggestions")
            .raise()
            .anchored("search-field", rune::Side::Bottom, rune::Align::End, 6.)
            .w(search_width.max(248.));
        for (i, entry) in l.suggestions.iter().enumerate() {
            let active = l.active_suggestion == Some(i);
            let (kind, text) = entry.split_once(':').unwrap_or(("", entry));
            let category = match kind {
                "tag" => "Tag",
                "app" => "App",
                _ => "Name",
            };
            let text = library_text(text.trim_matches('"'));
            popup = popup.child(
                ui::control(k, &format!("complete-{i}"), &format!("{text}, {category}"), move |s, tx| actions::complete(s, i, tx))
                    .role("option")
                    .a11y_selected(active)
                    .press_on_return()
                    .fill(k.focus.alpha(if active { 0.13 } else { 0. }))
                    .w_full()
                    .px(8.)
                    .justify_start()
                    .gap(6.)
                    .help(text.clone())
                    .child(k.label(&text, if active { k.focus } else { k.ink }, 13., 500.).truncate().min_w(0.).grow(1.))
                    .child(k.label(category, k.soft, 12., 400.)),
            );
        }
        page = page.child(popup);
    }
    if let Some(i) = l.menu {
        let target = format!("filter-{}", ["app", "kind", "tag", "date"][i]);
        let mut choices = ui::popup(k, scroll("choices"), 0.5, |s, y| {
            if y > 102. {
                s.library.menu = None
            }
        })
            .w(240.)
            .raise()
            .grow(0.)
            .max_h(220.)
            .anchored_fit(target.clone(), rune::Side::Bottom, rune::Align::Start, 6.)
            .role("listbox")
            .focus_group()
            .focus_return(target.clone())
            .on_focus_within_change(move |s: &mut Window, on, tx| {
                if !on && s.library.menu == Some(i) && tx.focused() != Some(target.as_str()) {
                    s.library.menu = None;
                }
            });
        for (j, option) in std::iter::once(String::new()).chain(l.choices[i].iter().cloned()).enumerate() {
            let text = if j == 0 { "All".into() } else { library_text(&option) };
            let active = l.filters[i] == option;
            choices = choices.child(
                ui::control(k, &format!("choice-{j}"), &text, move |s, tx| {
                    s.library.filters[i] = option.clone();
                    s.library.menu = None;
                    if s.library.returning.is_empty() {
                        s.library.filter();
                    } else {
                        s.library.returning.clear();
                        s.search();
                    }
                    tx.scroll_to_instant("captures", 0., 0.);
                })
                .w_full()
                .justify_start()
                .px(9.)
                .role("option")
                .help(text.clone())
                .focus_fill(k.focus.alpha(0.09))
                .press_on_return()
                .a11y_selected(active)
                .gap(6.)
                .child(icon(&icons::CHECK, 14.).color(k.focus).opacity(if active { 1. } else { 0. }))
                .child(k.label(&text, k.ink, 13., if active { 600. } else { 400. }).min_w(0.).truncate().a11y_hidden()),
            );
        }
        page = page.child(choices)
    }
    if l.has_bar() {
        page = page.child(actions::bar(l, k).key("selection-bar").instant_changes())
    }
    page
}
pub use actions::key;
