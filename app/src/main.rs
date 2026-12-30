#![forbid(unsafe_code)]

mod capture;
mod editor;
mod icons;
mod library;
mod light;
mod line;
mod motion;
mod settings;
mod tools;
mod ui;
mod uploaders;
mod video;
mod words;
mod workflows;

use library::library_text;
use motion::Motion;
use rune::{App, AppHandle, AppSpec, Cx, El, ImageCache, Key, KeyEvent, TextEdit, Titlebar, Tx, col, row};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::sync::{
    Arc,
    atomic::{AtomicU64, Ordering},
    mpsc,
};
use ui::{Directory, Look, PAGE_SIZE, button, column, page, page_body, page_header};

const PAGES: [&str; 5] = ["Library", "Editor", "Settings", "Workflows", "Uploaders"];
type Job = Box<dyn FnOnce() + Send>;
type Reply<T> = Result<T, String>;

#[derive(Default)]
struct Window {
    page: &'static str,
    notice: String,
    error: bool,
    failure_id: u64,
    failure_key: String,
    library: library::Library,
    editor: editor::Editor,
    initial_editor: Option<String>,
    editor_generation: Arc<AtomicU64>,
    movie: Option<video::Movie>,
    movie_error: Option<String>,
    waker: Option<rune::Waker>,
    settings: settings::Settings,
    tools: tools::Tools,
    uploaders: uploaders::Uploaders,
    workflows: workflows::Workflows,
    words: Option<words::Words>,
    cache: Option<ImageCache>,
    worker: Option<(AppHandle<Window>, mpsc::Sender<Job>)>,
    editor_watch: Option<mpsc::Sender<Option<editor::Watch>>>,
    pending: usize,
    capture_menu: bool,
    focused: bool,
    refresh_on_focus: bool,
    opening: bool,
    startup_deadline: Option<std::time::Instant>,
}

impl Window {
    fn new(handle: AppHandle<Self>, page: &'static str, interactive: bool) -> Self {
        let worker = interactive.then(|| {
            library::watch(handle.clone());
            let (send, receive) = mpsc::channel::<Job>();
            std::thread::spawn(move || {
                for job in receive {
                    job()
                }
            });
            (handle.clone(), send)
        });
        Self {
            page,
            opening: interactive,
            library: library::Library::new(),
            editor: editor::Editor::new(),
            editor_watch: interactive.then(|| editor::watch(handle)),
            worker,
            ..Self::default()
        }
    }

    fn show_when_loaded(&mut self) {
        if self.opening && self.pending == 0
            && (self.ready() || self.startup_deadline.is_some_and(|until| std::time::Instant::now() >= until))
        {
            self.opening = false;
            self.startup_deadline = None;
            if let Some((handle, _)) = &self.worker {
                handle.show();
            }
        }
    }

    fn ready(&self) -> bool {
        self.pending == 0 && match self.page {
            "Library" => self.library.ready(),
            "Workflows" => self.workflows.ready(),
            "Editor" => self.editor.picture_current(),
            _ => true,
        }
    }

    fn failed_at(&mut self, key: impl Into<String>) {
        self.failure_id += 1;
        self.failure_key = key.into();
    }

    fn fail(&mut self, why: String) {
        self.failed_at("error");
        self.error = true;
        self.notice = why;
    }

    fn run<T: Send + 'static>(&mut self, work: impl FnOnce() -> Reply<T> + Send + 'static, then: impl FnOnce(&mut Self, T) + Send + 'static) {
        self.notice.clear();
        self.error = false;
        self.run_quietly(work, then)
    }

    fn run_quietly<T: Send + 'static>(&mut self, work: impl FnOnce() -> Reply<T> + Send + 'static, then: impl FnOnce(&mut Self, T) + Send + 'static) {
        self.dispatch(work, move |s, result| match result {
            Ok(data) => then(s, data),
            Err(message) => s.fail(message),
        })
    }

    fn request(&mut self, request: Value, then: impl FnOnce(&mut Self, Reply<Value>) + Send + 'static) {
        self.notice.clear();
        self.error = false;
        self.dispatch(move || line::ask(request), then)
    }

    fn dispatch<T: Send + 'static>(&mut self, work: impl FnOnce() -> T + Send + 'static, then: impl FnOnce(&mut Self, T) + Send + 'static) {
        self.pending += 1;
        let done = move |s: &mut Self, result| {
            s.pending -= 1;
            then(s, result);
        };
        if let Some((handle, send)) = &self.worker {
            let handle = handle.clone();
            let deadline = self.startup_deadline;
            if send
                .send(Box::new(move || {
                    let result = line::with_deadline(deadline, work);
                    handle.update(move |s, tx| {
                        let page = s.page;
                        let version = s.library.version();
                        let reveal = s.library.awaiting_selection();
                        let generation = s.editor_generation();
                        let loading = s.movie.is_none() && s.editor.loading();
                        done(s, result);
                        s.show_when_loaded();
                        if page != s.page || generation != s.editor_generation() || version != s.library.version() || loading {
                            if rune::is_headless() {
                                tx.instant();
                            } else {
                                tx.animated();
                            }
                            tx.unclipped_flights();
                            if s.page == "Editor" && page == "Library" {
                                tx.focus_when_shown("tab-editor", false);
                            }
                            if s.page == "Library" {
                                if version != s.library.version() && s.library.take_editor_scroll() {
                                    s.library.restore_scroll(tx);
                                } else if reveal && !s.library.awaiting_selection() {
                                    tx.scroll_to_instant("captures", 0., 0.);
                                    if let Some(item) = s.library.selected.as_ref() {
                                        tx.focus_when_shown(format!("capture-{}", line::field(item, "id")), false);
                                    }
                                } else if page != s.page {
                                    s.library.restore_scroll(tx);
                                }
                            }
                        }
                    });
                }))
                .is_err()
            {
                self.pending -= 1;
                self.fail("The window worker stopped. Reopen Shatter.".into());
            }
        } else {
            done(self, work());
        }
    }

    fn editor_generation(&self) -> u64 {
        self.editor_generation.load(Ordering::Relaxed)
    }

    fn finishing(&mut self, quit: bool) -> bool {
        self.movie = None;
        let Some((handle, _)) = &self.worker else { return false };
        let handle = handle.clone();
        self.flush_editor(move |_| if quit { handle.quit() } else { handle.close() })
    }

    fn go(&mut self, page: &'static str) {
        if self.defer_text_navigation(page) {
            return;
        }
        self.flush_on_leave();
        self.show_page(page)
    }

    fn show_page(&mut self, page: &'static str) {
        if self.page == "Editor" && page == "Library" {
            self.library.return_from_editor();
        }
        if let Some(watch) = &self.editor_watch {
            let _ = watch.send(None);
        }
        self.capture_menu = false;
        self.tools = tools::Tools::default();
        self.library.leave_grid();
        self.movie = None;
        self.movie_error = None;
        self.words = None;
        self.editor.leave_page();
        self.editor_generation.fetch_add(1, Ordering::Relaxed);
        if self.page == "Uploaders" && page != self.page {
            self.uploaders.leave();
        }
        self.page = page;
        self.notice.clear();
        self.error = false;
        match page {
            "Editor" => self.open_editor(),
            "Library" => self.library(),
            "Settings" => self.settings(),
            "Tools" => self.open_tools(),
            "Uploaders" => self.uploaders(),
            "Workflows" => self.workflows(),
            _ => {}
        }
    }
}

fn find_again(edit: &mut TextEdit, key: &'static str, tx: &mut Tx) {
    edit.set_selection(0, edit.text.len());
    tx.focus_when_shown(key, true);
}

fn keys(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if s.page == "Settings" && settings::record(s, e, tx) {
        return true;
    }
    if s.words.is_some() && words::key(s, e, tx) {
        return true;
    }
    match e.key {
        Key::Command(n @ '1'..='5') => {
            if rune::is_headless() {
                tx.instant();
            }
            let page = PAGES[n as usize - '1' as usize];
            s.go(page);
            tx.focus_when_shown(format!("tab-{}", page.to_lowercase()), true);
        }
        Key::Command('w') => tx.request_user_close(),
        Key::Command('f') if s.page == "Settings" => find_again(&mut s.settings.search, "settings-search", tx),
        Key::Command('z') if s.page == "Settings" && !tx.text_focused() => s.undo_setting(tx),
        Key::Command('f') if s.page == "Library" => find_again(&mut s.library.query, "search", tx),
        Key::Command('r') => {
            if !matches!(s.page, "Library" | "Settings") {
                s.library_preferences();
            }
            s.go(s.page);
        }
        Key::Escape if s.capture_menu => {
            s.capture_menu = false;
            tx.focus("capture", true);
        }
        Key::Escape if tools::close_menu(s, tx) => {}
        Key::Escape if s.page == "Editor" && editor::cancel_number(s, tx) => {}
        Key::Escape if s.page == "Library" && s.library.suggesting() => return library::key(s, e, tx),
        Key::Escape if !s.notice.is_empty() && !(s.page == "Editor" && s.editor.loading()) => {
            s.notice.clear();
            if s.page == "Library" && s.library.large && !s.error && s.words.is_none() {
                return library::key(s, e, tx);
            }
        }
        _ if tx.text_focused() && e.key != Key::Escape => return false,
        _ if s.words.is_some() => return false,
        _ if s.page == "Library" => return library::key(s, e, tx),
        _ if s.page == "Tools" => return tools::key(s, e, tx),
        _ if s.movie.is_some() => return video::key(s, e, tx),
        _ if s.page == "Editor" => return editor::key(s, e, tx),
        _ => return false,
    }
    true
}

fn view(s: &Window, cx: &mut Cx<Window>) -> El {
    let mut k = Look::new(cx.system_dark(), cx.system_text_scale(), cx.is_reduced_motion());
    if cx.system_increased_contrast() {
        k.grain = 0.;
        k.highlight = 0.;
        k.line = k.soft;
        k.soft = k.ink;
    }
    cx.focus_ring(2., 2., k.focus);
    let width = cx.window_width();
    let stacked = width < 474. * k.scale + 214.;
    let mut tabs = row().gap(if width < 850. || stacked { 12. } else { 20. }).center_y().role("tablist").label("Shatter");
    for (page, span) in PAGES.into_iter().zip([47., 40., 58., 74., 73.]) {
        let on = s.page == page;
        tabs = tabs.child(
            row()
                .key(format!("tab-{}", page.to_lowercase()))
                .label(page)
                .role("tab")
                .focusable(true)
                .press_on_return()
                .a11y_selected(on)
                .feedback(k)
                .w(span * k.scale)
                .justify_start()
                .h(30_f32.max(18. * k.scale + 4.))
                .center_y()
                .radius(4.)
                .on_press(move |s: &mut Window, tx: &mut Tx| {
                    if rune::is_headless() {
                        tx.instant();
                    }
                    s.go(page)
                })
                .child(k.label(page, if on { k.ink } else { k.soft }, 14., if on { 600. } else { 400. }).a11y_hidden()),
        );
    }
    let capture = if s.page == "Library" {
        row().gap(6.).center_y().child(tools::library_button(s, k)).child(capture::button_bar(s, k))
    } else {
        capture::button_bar(s, k)
    };
    let leading = cx.chrome_insets().leading.max(12.) + 12.;
    let base = row().key("bar").h(52.).w_full().center_y().window_drag().pl(leading).pr(24.);
    let bar = if stacked {
        col().w_full().child(base.justify_end().child(capture)).child(tabs.w_full().h(k.field_height()).px(24.))
    } else {
        base.justify_between().child(tabs).child(capture)
    };
    let editor_height = cx.window_height() - if stacked { k.field_height() } else { 0. };
    let mut root = col().key("window").label(s.page).w_full().h_full().fill(k.page).child(light::grain(k)).child(bar).on_window_focus(|s: &mut Window, on, _| {
        s.focused = on;
        tools::focus_changed(s);
        if !on {
            s.uploaders.hide_credentials();
            s.capture_menu = false;
            s.editor.cancel_drag();
        }
        if on && s.page == "Library" && s.refresh_on_focus {
            s.library()
        }
        s.refresh_on_focus = true;
    });
    let leading = if stacked { 24. } else { leading };
    let page = match s.page {
        _ if s.words.is_some() => words::view(s, s.words.as_ref().unwrap(), k, width, editor_height),
        "Library" => library::view(s, k, width, leading),
        "Editor" if s.movie.is_some() => video::view(s, k, cx.window_width(), editor_height),
        "Editor" if s.movie_error.is_some() => video::unavailable(s, k, width),
        "Editor" => editor::view(s, k, width, editor_height),
        _ => {
            let span = (width - leading - 24.).min(860.);
            let content = match s.page {
                "Tools" => tools::panel(s, k, span),
                "Settings" => settings::view(s, k, span),
                "Uploaders" => uploaders::view(s, k, span),
                _ => workflows::view(s, k, span),
            };
            col().key("page-frame").w_full().min_h(0.).grow(1.).pl(leading).child(col().w(span).grow(1.).min_h(0.).child(content))
        }
    };
    root = root.child(page.transition_motion(motion::EXIT, motion::EXIT));
    if s.page == "Settings" && s.settings.lit() {
        root = root.child(light::page(k));
    }
    if s.failure_id != 0 && (s.failure_key != "error" || s.error && !s.notice.is_empty()) {
        root = root.child(rune::el().key(format!("window-failure-{}", s.failure_id)).label(s.failure_key.as_str()).absolute(0., 0.).size(0., 0.).a11y_hidden());
    }
    if !s.notice.is_empty() {
        let span = (width - 48.).min(480. * k.scale);
        let bottom = match s.page {
            "Library" if s.library.has_bar() => 72.,
            "Editor" if s.movie.as_ref().is_some_and(|movie| movie.has_form()) => 32. + k.field_height() + 7.,
            _ => 32.,
        };
        root = root.child(
            row()
                .key("message")
                .absolute((width - span) / 2., cx.window_height() - k.field_height() - bottom)
                .panel(k, 0.5, 1.)
                .w(span)
                .padding(6.)
                .pl(14.)
                .radius(8.)
                .fill(k.page)
                .border(1., k.line)
                .gap(12.)
                .center_y()
                .justify_between()
                .child(
                    k.label(&s.notice, if s.error { k.danger } else { k.ink }, 13., 500.)
                        .truncate()
                        .min_w(0.)
                        .role(if s.error { "alert" } else { "status" })
                        .live_region(if s.error { rune::LiveRegion::Assertive } else { rune::LiveRegion::Polite })
                        .help(s.notice.clone())
                        .key(if s.error { "error" } else { "notice" }),
                )
                .child(button(k, "dismiss", "Dismiss", false, |s, _| s.notice.clear())),
        );
    }
    if let Some(menu) = tools::library_menu(s, k) {
        root = root.child(menu);
    }
    if s.capture_menu {
        root = root.child(capture::choices(k, &s.library.prefs));
    }
    if rune::is_headless() {
        root = root.child(rune::el().key("window-offscreen").absolute(0., 0.).size(0., 0.).a11y_hidden());
    }
    if s.ready() {
        if s.page == "Editor"
            && s.movie.is_some()
            && let Some(item) = &s.library.selected
        {
            root = root.child(rune::el().key(format!("editor-movie-{}", line::field(item, "id"))).absolute(0., 0.).size(0., 0.).a11y_hidden());
        }
        root = root.child(rune::el().key("window-ready").absolute(0., 0.).size(0., 0.).a11y_hidden());
    } else if s.pending == 0 && rune::is_headless() {
        cx.wake_at_unix(cx.unix_ms() + 16);
    }
    root
}

fn main() {
    let mut args: Vec<_> = std::env::args().skip(1).collect();
    if line::init_home(&mut args).is_none() {
        println!("{}", json!({"code":"refused","error":"Use tools/dev or set SHATTER_HOME to a separate absolute directory for this build."}));
        std::process::exit(7);
    }
    let desktop = args.iter().any(|arg| arg == "--shatter-desktop");
    let snapshot = args.iter().any(|arg| arg == "--shatter-snapshot");
    args.retain(|arg| arg != "--shatter-desktop" && arg != "--shatter-snapshot");
    if !rune::is_headless() && (args.iter().any(|arg| arg == "--realtime") || (line::development() && !desktop)) {
        println!("{}", json!({"code":"refused","error":"This session requires offscreen rendering."}));
        std::process::exit(7);
    }
    rune::set_app_id("si.wlkr.shatter.window");
    tools::take_shot_args(&mut args);
    let mut page = None;
    let mut capture = None;
    args.retain(|arg| {
        if snapshot && let Some(id) = arg.strip_prefix("--shatter-capture=") {
            capture = Some(id.to_owned());
            return false;
        }
        let Some(name) = arg.strip_prefix("--shatter-page=") else { return true };
        page = PAGES.into_iter().chain(["Tools"]).find(|p| p.eq_ignore_ascii_case(name));
        false
    });
    let interactive = !rune::is_headless() || args.iter().any(|arg| arg == "--realtime");
    if !rune::is_headless() {
        let path = line::home().join("run/window.sock");
        match line::connect("window.sock") {
            Ok(_) => return,
            Err(error) if error.kind() == std::io::ErrorKind::PermissionDenied => return,
            Err(_) => {}
        }
        args.extend(["--inspect-socket".to_owned(), path.display().to_string()]);
    }
    let app = App::new(AppSpec::<Window> {
        min_size: Some((720., 500.)),
        fonts: &[
            include_bytes!("../assets/fonts/geist-400.ttf"),
            include_bytes!("../assets/fonts/geist-500.ttf"),
            include_bytes!("../assets/fonts/geist-600.ttf"),
            include_bytes!("../assets/fonts/geist-mono-400.ttf"),
        ],
        families: ("Geist", "Geist Mono"),
        on_key: Some(keys),
        poll: Some(|s, now, tx| {
            if s.opening && s.pending == 0 {
                s.show_when_loaded();
                if s.opening {
                    tx.wake_after(std::time::Duration::from_millis(16));
                }
            }
            let preview = s.page == "Library" && s.library.poll(tx);
            let coast = editor::coast(s, now, tx);
            let movie = video::poll(s, now, tx);
            let workflow = workflows::poll(s, now, tx);
            let tools = tools::poll(s, now, tx);
            let settings = settings::poll(s, now, tx);
            preview || coast || movie || workflow || tools || settings
        }),
        setup: Some(|s, waker| {
            s.waker = Some(waker.clone());
            s.cache = Some(ImageCache::new(waker).with_default_limits(
                rune::ImageLimits::new().with_max_source_side(65536).with_max_source_pixels(134217728).with_max_source_alloc(768 * 1024 * 1024),
            ));
            s.startup_deadline = s.opening.then(|| std::time::Instant::now() + std::time::Duration::from_secs(2));
            s.start_page();
        }),
        ..AppSpec::without_init("Shatter", (1120., 760.), view)
    })
    .args(args)
    .window_options(rune::WindowOptions::default().visible(!interactive))
    .on_key_capture(|s, event, tx| {
        if event.key == Key::Escape {
            if tx.key_repeat() {
                return true;
            }
            if s.capture_menu || s.tools.menu {
                return keys(s, event, tx);
            }
            match s.page {
                "Settings" => return settings::escape(s, event, tx),
                "Uploaders" => return uploaders::escape(s, tx),
                "Tools" => return tools::key(s, event, tx),
                "Editor" | "Library" if tx.text_focused() => return keys(s, event, tx),
                _ => {}
            }
        }
        workflows::key(s, event, tx)
    })
    .titlebar(Titlebar::new(52.))
    .settle_ready(std::time::Duration::from_secs(2), Window::ready)
    .on_window(library::attach)
    .open_inactive()
    .on_close_request(|s, _| {
        if s.finishing(false) {
            return rune::CloseResponse::Defer;
        }
        s.editor_generation.fetch_add(1, Ordering::Relaxed);
        rune::CloseResponse::Close
    });
    let app = if snapshot {
        app
    } else {
        app.on_quit_request(|s, _| if s.finishing(true) { rune::QuitResponse::Defer } else { rune::QuitResponse::Quit })
    };
    let handle = app.handle();
    if let Some(page) = page {
        handle.update(move |_, tx| {
            if page == "Tools" {
                tx.focus_when_shown("tool-network", true);
            } else {
                tx.focus_when_shown(format!("tab-{}", page.to_lowercase()), false);
            }
        });
    }
    app.init(move || {
        let mut window = Window::new(handle, page.unwrap_or("Library"), interactive);
        if page == Some("Editor") {
            window.initial_editor = capture;
        }
        window
    })
    .run();
}
