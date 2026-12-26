#![forbid(unsafe_code)]

mod capture;
mod editor;
mod icons;
mod library;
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
use ui::{Look, button};

const PAGES: [&str; 5] = ["Library", "Editor", "Settings", "Workflows", "Uploaders"];
type Job = Box<dyn FnOnce() + Send>;
type Reply<T> = Result<T, String>;

#[derive(Default)]
struct Window {
    page: &'static str,
    notice: String,
    error: bool,
    library: library::Library,
    editor: editor::Editor,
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
}

impl Window {
    fn new(handle: AppHandle<Self>) -> Self {
        let interactive = !rune::is_headless() || std::env::args().any(|arg| arg == "--realtime");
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
            page: "Library",
            library: library::Library::new(),
            editor: editor::Editor::new(),
            editor_watch: interactive.then(|| editor::watch(handle)),
            worker,
            ..Self::default()
        }
    }

    fn ready(&self) -> bool {
        self.pending == 0 && match self.page {
            "Library" => self.library.ready(),
            "Workflows" => self.workflows.ready(),
            _ => true,
        }
    }

    fn fail(&mut self, why: String) {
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
            if send
                .send(Box::new(move || {
                    let result = work();
                    handle.update(move |s, tx| {
                        let page = s.page;
                        let version = s.library.version();
                        let reveal = s.library.awaiting_selection();
                        let generation = s.editor_generation();
                        let loading = s.movie.is_none() && s.editor.loading();
                        done(s, result);
                        if page != s.page || generation != s.editor_generation() || version != s.library.version() || loading {
                            if rune::is_headless() {
                                tx.instant();
                            } else {
                                tx.animated();
                            }
                            tx.unclipped_flights();
                            if s.page == "Library" {
                                if reveal && !s.library.awaiting_selection() {
                                    tx.scroll_to_instant("captures", 0., 0.);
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

    fn go(&mut self, page: &'static str) {
        self.flush_on_leave();
        self.show_page(page)
    }

    fn show_page(&mut self, page: &'static str) {
        if let Some(watch) = &self.editor_watch {
            let _ = watch.send(None);
        }
        self.capture_menu = false;
        self.tools = tools::Tools::default();
        self.library.leave_grid();
        self.movie = None;
        self.movie_error = None;
        self.words = None;
        self.editor = editor::Editor::new();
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

fn keys(s: &mut Window, e: &KeyEvent, tx: &mut Tx) -> bool {
    if s.page == "Settings" && settings::record(s, e, tx) {
        return true;
    }
    if s.words.is_some() && words::key(s, e, tx) {
        return true;
    }
    match e.key {
        Key::Command(n @ '1'..='5') => s.go(PAGES[n as usize - '1' as usize]),
        Key::Command('w') => tx.request_user_close(),
        Key::Command('f') if s.page == "Settings" => tx.focus("settings-search", true),
        Key::Command('z') if s.page == "Settings" && !tx.text_focused() => s.undo_setting(tx),
        Key::Command('f') if s.page == "Library" => tx.focus("search", true),
        Key::Command('r') => s.go(s.page),
        Key::Escape if s.capture_menu => {
            s.capture_menu = false;
            tx.focus("capture", true);
        }
        Key::Escape if tools::close_menu(s, tx) => {}
        Key::Escape if s.page == "Editor" && editor::cancel_number(s, tx) => {}
        Key::Escape if !s.notice.is_empty() && !(s.page == "Editor" && s.editor.loading()) => s.notice.clear(),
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

const PAGE_SIZE: usize = 25;

#[derive(Default)]
struct Directory {
    query: TextEdit,
    start: usize,
}

impl Directory {
    fn matches<'a>(&self, names: impl Iterator<Item = &'a str>) -> Vec<usize> {
        let needle = self.query.text.trim().to_lowercase();
        names.enumerate().filter_map(|(i, name)| (needle.is_empty() || name.to_lowercase().contains(&needle)).then_some(i)).collect()
    }

    fn toolbar(&self, k: Look, key: &'static str, count: usize, edit: fn(&mut Window) -> &mut Directory, change: fn(&mut Window)) -> El {
        let input = k
            .input(&self.query, 13.)
            .key(format!("search-{key}"))
            .label(format!("Search {key}"))
            .spellcheck(false)
            .placeholder(format!("Search {key}"), k.soft)
            .on_edit(move |s: &mut Window| &mut edit(s).query)
            .on_input_change(move |s: &mut Window, _| {
                edit(s).start = 0;
                change(s);
            });
        let start = self.start;
        let count_label = if count == 0 {
            "No matches".into()
        } else if count == 1 {
            "1 match".into()
        } else {
            format!("{}–{} of {count}", start + 1, (start + PAGE_SIZE).min(count))
        };
        let mut bar = row()
            .w_full()
            .gap(8.)
            .center_y()
            .child(settings::field_box(k, 0., input).grow(1.))
            .child(k.label(&count_label, k.soft, 13., 500.).role("status"));
        for (dir, title, icon, target, disabled) in [
            ("previous", "Previous", &icons::CHEVRONLEFT, start.saturating_sub(PAGE_SIZE), start == 0),
            ("next", "Next", &icons::CHEVRONRIGHT, start + PAGE_SIZE, start + PAGE_SIZE >= count),
        ] {
            bar = bar.child(
                ui::glyph(k, &format!("{key}-{dir}"), title, icon, move |s, _| {
                    edit(s).start = target;
                    change(s);
                })
                .disabled(disabled)
                .opacity(if disabled { 0.4 } else { 1. }),
            );
        }
        bar
    }
}

fn page_header(k: Look, title: &str, extra: El) -> El {
    let title = library_text(title);
    row()
        .w_full()
        .min_h(52.)
        .gap(12.)
        .center_y()
        .justify_between()
        .child(k.label(&title, k.ink, 21., 600.).role("heading").min_w(0.).truncate_middle().help_when_truncated(title))
        .child(extra.shrink_by(0.))
}

fn page_body(key: &str, header: El, body: El) -> El {
    col().key(format!("page-{key}")).w_full().grow(1.).min_h(0.).child(header).child(ui::scroll(key).mx(-6.).px(6.).pt(10.).pb(32.).child(body))
}

fn page(k: Look, title: &str, extra: El, body: El) -> El {
    page_body(&format!("scroll-{}", title.to_lowercase()), page_header(k, title, extra), body)
}

fn column(width: f32) -> f32 {
    (width * 0.45).min(360.)
}

fn view(s: &Window, cx: &mut Cx<Window>) -> El {
    let k = Look::new(cx.system_dark(), cx.system_text_scale(), cx.is_reduced_motion());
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
    let mut root = col().key("window").label(s.page).w_full().h_full().fill(k.page).child(bar).on_window_focus(|s: &mut Window, on, _| {
        s.focused = on;
        tools::focus_changed(s);
        if !on {
            s.uploaders.hide_credentials();
            s.capture_menu = false;
            s.editor.cancel_drag();
        }
        if on && s.page == "Library" {
            s.library()
        }
    });
    let leading = if stacked { 24. } else { leading };
    let page = match s.page {
        _ if s.words.is_some() => words::view(s, s.words.as_ref().unwrap(), k, width, editor_height),
        "Library" => library::view(s, k, width, leading, cx.system_increased_contrast()),
        "Editor" if s.movie.is_some() => video::view(s, k, cx.window_width(), editor_height),
        "Editor" if s.movie_error.is_some() => video::unavailable(s, k, width),
        "Editor" => editor::view(s, k, width, editor_height),
        _ => {
            let span = (width - leading - 24.).min(860.);
            let mut k = k;
            if cx.system_increased_contrast() {
                k.line = k.soft;
                k.soft = k.ink;
            }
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
                        .role("status")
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
    if s.ready() {
        root = root.child(rune::el().key("window-ready").absolute(0., 0.).size(0., 0.).a11y_hidden());
    }
    root
}

fn main() {
    let mut args: Vec<_> = std::env::args().skip(1).collect();
    if line::init_home(&mut args).is_none() {
        println!("{}", json!({"code":"refused","error":"Use tools/dev or set SHATTER_HOME to a separate absolute directory for this build."}));
        std::process::exit(7);
    }
    rune::set_app_id("si.wlkr.shatter.window");
    tools::take_shot_args(&mut args);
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
            let preview = s.page == "Library" && s.library.poll();
            let coast = editor::coast(s, now, tx);
            let movie = video::poll(s, now, tx);
            let workflow = workflows::poll(s, now, tx);
            let tools = tools::poll(s, now, tx);
            preview || coast || movie || workflow || tools
        }),
        setup: Some(|s, waker| {
            s.waker = Some(waker.clone());
            s.cache = Some(ImageCache::new(waker).with_default_limits(
                rune::ImageLimits::new().with_max_source_side(65536).with_max_source_pixels(134217728).with_max_source_alloc(768 * 1024 * 1024),
            ));
            s.start_library()
        }),
        ..AppSpec::without_init("Shatter", (1120., 760.), view)
    })
    .args(args)
    .on_key_capture(|s, event, tx| {
        workflows::key(s, event, tx)
            || (event.key == Key::Escape && tx.text_focused() && matches!(s.page, "Editor" | "Library") && keys(s, event, tx))
    })
    .titlebar(Titlebar::new(52.))
    .settle_ready(std::time::Duration::from_secs(2), Window::ready)
    .on_window(library::attach)
    .open_inactive()
    .on_close_request(|s, _| {
        s.movie = None;
        s.editor_generation.fetch_add(1, Ordering::Relaxed);
        if let Some((handle, _)) = &s.worker {
            let handle = handle.clone();
            if s.flush_editor(move |_| handle.close()) {
                return rune::CloseResponse::Defer;
            }
        }
        rune::CloseResponse::Close
    });
    let handle = app.handle();
    app.init(move || Window::new(handle)).run();
}
