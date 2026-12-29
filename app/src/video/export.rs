use super::*;
use std::time::Instant;

const PURPOSES: [(&str, &str); 4] = [("Default", ""), ("Sharing", "sharing"), ("Editing", "editing"), ("Archiving", "archiving")];

#[derive(Default)]
pub(super) struct Draft {
    input: TextEdit,
    purpose: usize,
    lossless: bool,
}

#[derive(Default)]
pub(super) struct Form {
    op: &'static str,
    input: TextEdit,
    purpose: usize,
    lossless: bool,
    adjusting: bool,
    cut: Option<Reply<Cut>>,
    detail: Option<Reply<String>>,
    error: String,
    pub(super) saving: Option<Instant>,
    pub(super) elapsed: u64,
}

impl Movie {
    pub(super) fn close_export(&mut self, focus: Option<&mut Tx>) {
        let Some(Form { op, input, purpose, lossless, .. }) = self.export.take() else { return };
        self.drafts.insert(op, Draft { input, purpose, lossless });
        if let Some(tx) = focus {
            tx.focus_when_shown(op, true);
        }
    }
}

impl Form {
    fn ready(&self) -> bool {
        self.saving.is_none() && matches!(self.detail, Some(Ok(_))) && (!self.lossless || matches!(self.cut, Some(Ok(_))))
    }
    fn invalidate(&mut self) {
        self.cut = None;
        self.detail = None;
        self.error.clear();
    }
    fn extension(&self) -> &'static str {
        match self.op {
            "gif" => "gif",
            "frame" => "png",
            _ if self.purpose == 2 => "mov",
            _ => "mp4",
        }
    }
}

struct Cut {
    label: String,
    bounds: Option<[f64; 2]>,
}

struct Clip {
    path: String,
    id: String,
    revision: String,
    from: String,
    to: String,
    whole: bool,
    starts: Option<Vec<f64>>,
    gif: Gif,
}

impl Clip {
    fn new(v: &Movie) -> Self {
        Self {
            path: v.path.clone(),
            id: field(&v.state, "id").to_owned(),
            revision: v.revision().to_string(),
            from: v.from.to_string(),
            to: v.to.to_string(),
            whole: v.from == 0. && v.to == v.length,
            starts: (v.state["edited"] == true).then(|| v.section_starts()),
            gif: v.gif,
        }
    }
    fn render(&self, purpose: usize, out: &str, lossless: bool, dry: bool, bounds: Option<[f64; 2]>) -> Reply<Value> {
        let mut args = vec!["video", "render", &self.id, "--if-revision", &self.revision, "--out", out];
        let rounded = bounds.map(|range| range.map(|t| t.to_string()));
        if let Some([from, to]) = rounded.as_ref() {
            args.extend(["--from", from, "--to", to]);
        } else if !self.whole {
            args.extend(["--from", &self.from, "--to", &self.to]);
        }
        if lossless {
            args.push("--lossless")
        } else if purpose != 0 {
            args.extend(["--for", PURPOSES[purpose].1])
        }
        if dry {
            args.push("--dry-run")
        }
        file_command(&args)
    }
    fn keyframe(&self) -> Reply<Cut> {
        let output = line::temporary("mp4");
        let out = output.to_string_lossy();
        if let Some(starts) = &self.starts {
            self.render(0, &out, true, true, None).map_err(|why| why.split_once(". ").map_or(why.as_str(), |(first, _)| first).to_owned())?;
            let times = starts.iter().map(|t| format!("{t:.2} s")).collect::<Vec<_>>().join(", ");
            let label = if starts.len() == 1 { "Source keyframe" } else { "Source keyframes" };
            return Ok(Cut { label: format!("{label} {times}"), bounds: None });
        }
        let data = file_command(&["video", "trim", &self.path, "--from", &self.from, "--to", &self.to, "--out", &out, "--lossless", "--dry-run"])?;
        let (Some(a), Some(b)) = (data["from"].as_f64(), data["to"].as_f64()) else { return Err("Keyframe unavailable".into()) };
        let bounds = (!self.whole).then_some([a, b]);
        self.render(0, &out, true, true, bounds)?;
        Ok(Cut { label: format!("Keyframe {a:.2} s to {b:.2} s"), bounds })
    }
}

impl Window {
    pub(super) fn keep_frame(&mut self, tx: &mut Tx) {
        let generation = self.editor_generation();
        let Some(v) = self.movie.as_mut() else { return };
        if v.updating || v.export.as_ref().is_some_and(|f| f.saving.is_some()) {
            return;
        }
        v.player.pause();
        v.message = None;
        v.updating = true;
        tx.instant();
        let request = json!({"ask":"video.frame","id":v.state["id"],"at":v.at,"if_revision":v.revision(),"keep":true});
        self.request(request, move |s, result| {
            if s.page != "Editor" || s.editor_generation() != generation {
                return;
            }
            let Some(v) = s.movie.as_mut() else { return };
            v.updating = false;
            match result {
                Ok(reply) => {
                    s.library.select_import(reply);
                    s.go("Editor");
                }
                Err(reason) => s.movie_warning(reason),
            }
        });
    }
    pub(super) fn video_output(&mut self, op: &'static str, tx: &mut Tx) {
        let Some(v) = &mut self.movie else { return };
        v.player.pause();
        v.label = None;
        v.tool = "";
        v.message = None;
        self.notice.clear();
        tx.focus_when_shown("video-out", true);
        if v.export.as_ref().is_some_and(|form| form.op == op) {
            return;
        }
        v.close_export(None);
        let Draft { input, purpose, lossless } = v.drafts.remove(op).unwrap_or_default();
        v.export = Some(Form { op, input, purpose, lossless, ..Form::default() });
        tx.instant();
        self.prepare_export()
    }
    pub(super) fn change_range(&mut self, dragging: bool, change: impl FnOnce(&mut Movie)) {
        let Some(v) = &mut self.movie else { return };
        let previous = (v.from, v.to);
        change(v);
        let Some(form) = v.export.as_mut().filter(|f| f.op != "frame") else { return };
        if !form.adjusting && previous == (v.from, v.to) {
            return;
        }
        form.invalidate();
        form.adjusting = dragging;
        if !dragging {
            self.prepare_export();
        }
    }
    pub(super) fn refresh_video_export(&mut self) {
        let Some(form) = self.movie.as_mut().and_then(|v| v.export.as_mut()) else { return };
        form.invalidate();
        form.adjusting = false;
        self.prepare_export()
    }
    fn prepare_export(&mut self) {
        let generation = self.editor_generation();
        let Some(v) = &mut self.movie else { return };
        let clip = Clip::new(v);
        let (from, to) = (v.from, v.to);
        let Some(form) = &mut v.export else { return };
        form.error.clear();
        form.detail = None;
        let (op, purpose, ext) = (form.op, form.purpose, form.extension());
        if op == "frame" {
            form.detail = Some(Ok(String::new()));
            return;
        }
        let check = op == "trim" && purpose == 0 && form.cut.is_none();
        let guard = (v.path.clone(), v.revision().clone(), from, to, v.gif, op, purpose);
        self.run(
            move || {
                let output = line::temporary(ext);
                let out = output.to_string_lossy();
                let cut = check.then(|| clip.keyframe());
                let detail = if op == "gif" {
                    let result = encode(&clip.path, from, to, &out, clip.gif).and_then(|_| {
                        output.metadata().map(|m| format!("GIF  {:.1} KB", m.len() as f64 / 1000.)).map_err(|_| "Cannot measure GIF.".to_owned())
                    });
                    let _ = std::fs::remove_file(output);
                    result
                } else if purpose == 0 {
                    Ok(String::new())
                } else {
                    clip.render(purpose, &out, false, true, None).map(|reply| field(&reply, "explanation").to_owned())
                };
                Ok((cut, detail))
            },
            move |s, (cut, detail)| {
                if s.editor_generation() != generation {
                    return;
                }
                if let Some(v) = &mut s.movie
                    && let Some(form) = &mut v.export
                    && !form.adjusting
                    && (v.path.clone(), v.state["revision"].clone(), v.from, v.to, v.gif, form.op, form.purpose) == guard
                {
                    if cut.is_some() {
                        if matches!(cut, Some(Err(_))) {
                            form.lossless = false;
                        }
                        form.cut = cut
                    }
                    let failed = detail.is_err();
                    form.detail = Some(detail);
                    if failed {
                        s.failed_at("video-error");
                    }
                }
            },
        )
    }
    fn save_movie(&mut self, tx: &mut Tx) {
        let generation = self.editor_generation();
        let Some(v) = &mut self.movie else { return };
        let clip = Clip::new(v);
        let revision = v.revision().clone();
        let Some(form) = &mut v.export else { return };
        if !form.ready() {
            return;
        }
        v.message = None;
        let out = form.input.text.trim().to_owned();
        if !std::path::Path::new(&out).is_absolute() {
            form.error = "Choose an absolute output path.".into();
            self.failed_at("video-error");
            return;
        }
        let (op, purpose, lossless) = (form.op, form.purpose, form.lossless);
        let bounds = form.cut.as_ref().and_then(|result| result.as_ref().ok()).and_then(|cut| cut.bounds);
        let (from, to, at) = (v.from, v.to, v.at);
        v.player.pause();
        tx.instant();
        tx.blur();
        form.saving = Some(Instant::now());
        form.elapsed = 0;
        form.error.clear();
        self.run(
            move || {
                let result = (|| -> Reply<Value> {
                    match op {
                        "gif" | "frame" => {
                            ask(json!({"ask":"video.edit","id":clip.id,"action":"show","if_revision":revision}))?;
                            if op == "gif" {
                                encode(&clip.path, from, to, &out, clip.gif)
                            } else {
                                file_command(&["video", "frame", &clip.path, "--at", &at.to_string(), "--out", &out])
                            }
                        }
                        _ => clip.render(purpose, &out, lossless, false, if lossless { bounds } else { None }),
                    }
                })();
                Ok(result.map(|_| out))
            },
            move |s, result| {
                if s.editor_generation() != generation {
                    return;
                }
                let Some(v) = &mut s.movie else { return };
                let Some(form) = &mut v.export else { return };
                if form.saving.is_none() {
                    return;
                }
                form.saving = None;
                match result {
                    Ok(path) => {
                        v.export = None;
                        v.message = Some((format!("Exported {}", editor::caption(&path)), false))
                    }
                    Err(reason) => {
                        form.error = reason;
                        s.failed_at("video-error");
                    }
                }
            },
        )
    }
}

fn status(k: Look, text: &str, error: bool) -> El {
    k.label(text, if error { k.danger } else { k.soft }, 13., 500.)
        .key(if error { "video-error" } else { "video-plan" })
        .role(if error { "alert" } else { "status" })
        .live_region(if error { rune::LiveRegion::Assertive } else { rune::LiveRegion::Polite })
        .help(text.to_owned())
        .truncate()
        .min_w(0.)
        .grow(1.)
}

pub(super) fn view(v: &Movie, f: &Form, k: Look) -> El {
    let mut form = col().key("movie-export-form").gap(5.).w_full();
    if !k.reduced {
        form = form.panel(k, 1., 0.)
    }
    let mut settings = row().w_full().h(k.field_height()).gap(8.).center_y();
    if f.op == "gif" {
        settings = settings
            .child(
                button(k, "gif-colors", PALETTES[v.gif.palette].0, false, |s, tx| {
                    if let Some(v) = &mut s.movie {
                        v.gif.palette = (v.gif.palette + 1) % PALETTES.len();
                        tx.instant();
                        s.prepare_export()
                    }
                })
                .w(135. * k.scale)
                .px(4.),
            )
            .child(
                button(k, "gif-dither", if v.gif.no_dither { "Dither off" } else { "Dither on" }, false, |s, tx| {
                    if let Some(v) = &mut s.movie {
                        v.gif.no_dither = !v.gif.no_dither;
                        tx.instant();
                        s.prepare_export()
                    }
                })
                .w(94. * k.scale)
                .px(4.),
            );
    } else if f.op == "trim" {
        let mut choices = row().key("video-purpose").label("Export preset").role("group").gap(2.).radius(6.).fill(k.mat);
        for (purpose, (label, key)) in PURPOSES.into_iter().enumerate() {
            let selected = f.purpose == purpose;
            let key = if key.is_empty() { "default" } else { key };
            choices = choices.child(
                button(k, &format!("video-purpose-{key}"), label, false, move |s, tx| {
                    if let Some(form) = s.movie.as_mut().and_then(|v| v.export.as_mut()).filter(|form| form.purpose != purpose) {
                        let old = form.extension();
                        form.purpose = purpose;
                        form.lossless = false;
                        let path = std::path::Path::new(&form.input.text);
                        if old != form.extension() && path.extension().is_some_and(|ext| ext.eq_ignore_ascii_case(old)) {
                            form.input = TextEdit::new(path.with_extension(form.extension()).to_string_lossy().into_owned())
                        }
                        tx.instant();
                        s.prepare_export()
                    }
                })
                .px(8.)
                .fill(if selected { k.focus.alpha(0.14) } else { rune::Color::TRANSPARENT })
                .border(1., if selected { k.focus } else { rune::Color::TRANSPARENT })
                .a11y_selected(selected),
            );
        }
        settings = settings.child(choices.shrink_by(0.));
        if f.purpose == 0 {
            let available = matches!(f.cut, Some(Ok(_)));
            settings = settings.child(
                button(k, "video-lossless", "Lossless", f.lossless, |s, tx| {
                    if let Some(form) = s.movie.as_mut().and_then(|v| v.export.as_mut()) {
                        tx.instant();
                        form.lossless = !form.lossless;
                        form.error.clear()
                    }
                })
                .disabled(!available)
                .opacity(if available { 1. } else { 0.5 })
                .a11y_selected(f.lossless)
                .help(if available {
                    "Use the keyframe range without encoding again"
                } else {
                    "Lossless is unavailable for this range"
                }),
            )
        }
    }
    let detail = if f.saving.is_some() {
        status(k, &format!("Exporting…  {} s", f.elapsed), false)
    } else if !f.error.is_empty() {
        status(k, &f.error, true)
    } else {
        match &f.detail {
            None => status(k, if f.op == "gif" { "Measuring…" } else { "Checking video…" }, false),
            Some(Err(why)) => status(k, why, true),
            Some(Ok(text)) if f.op == "gif" => status(k, text, false).key("gif-size"),
            Some(Ok(text)) if f.purpose != 0 => status(k, text, false),
            _ if f.op == "frame" => status(k, &format!("Frame at {:.2} s", v.at), false),
            _ => match &f.cut {
                Some(Ok(cut)) => status(k, &format!("{} · {}", if f.lossless { "No re-encoding" } else { "Lossless available" }, cut.label), false),
                Some(Err(why)) => status(k, &format!("Encoding required · {why}"), false),
                None => status(k, "Checking keyframes…", false),
            },
        }
    };
    settings = settings.child(detail);
    if !f.error.is_empty() {
        settings = settings.child(button(k, "dismiss", "Dismiss", false, |s, _| {
            if let Some(form) = s.movie.as_mut().and_then(|v| v.export.as_mut()) {
                form.error.clear();
            }
        }));
    }
    form = form.child(settings);
    let hint = format!("{} path", f.extension().to_uppercase());
    let path = row().grow(1.).min_w(0.).h(k.field_height()).center_y().px(10.).fill(k.mat).radius(6.).child(
        k.prompted(&f.input, "video-out", &hint)
            .help(editor::caption(&f.input.text))
            .spellcheck(false)
            .on_edit_opt(|s: &mut Window| {
                let f = s.movie.as_mut()?.export.as_mut()?;
                f.error.clear();
                Some(&mut f.input)
            })
            .on_submit(Window::save_movie),
    );
    form.child(
        row()
            .gap(8.)
            .center_y()
            .w_full()
            .child(path)
            .child(button(k, "video-save", "Export", true, Window::save_movie).disabled(!f.ready()).opacity(if f.ready() { 1. } else { 0.5 }))
            .child(button(k, "cancel-video", "Cancel", false, |s, tx| {
                if let Some(v) = &mut s.movie {
                    v.close_export(Some(tx));
                    tx.instant()
                }
            })),
    )
}
