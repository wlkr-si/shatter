use super::*;
use rune::{Drag, Phase, Pixels};
use std::{net::Shutdown, os::unix::net::UnixStream, time::Duration};

#[derive(Default)]
pub(super) struct Viewer {
    path: TextEdit,
    picture: Option<FilePicture>,
    loading: bool,
    entering_path: bool,
    zoom: Option<f32>,
    size: [f32; 2],
    backing: f32,
    pan: [f32; 2],
    origin: [f32; 2],
    pointer: Option<[f32; 2]>,
    wheel: f32,
    moved: bool,
    importing: Option<ImportPreview>,
    dropped: bool,
    import_socket: Option<UnixStream>,
    pub(super) progress: String,
}

impl Drop for Viewer {
    fn drop(&mut self) {
        if let Some(socket) = &self.import_socket {
            let _ = socket.shutdown(Shutdown::Both);
        }
    }
}

struct ImportPreview {
    folder: String,
    names: Vec<String>,
    index: usize,
}

impl ImportPreview {
    fn neighbor(&self, next: bool) -> Option<usize> {
        if next { (self.index + 1 < self.names.len()).then_some(self.index + 1) } else { self.index.checked_sub(1) }
    }

    fn path(&self, index: usize) -> String {
        Path::new(&self.folder).join(&self.names[index]).to_string_lossy().into_owned()
    }
}

struct FilePicture {
    path: String,
    name: String,
    pixels: Pixels,
    size: [f32; 2],
    requested: u32,
    frames: usize,
    modified: Option<(u64, i64, i64)>,
    playback: OnceCell<rune::AnimationControl>,
    previous: bool,
    next: bool,
}

fn picture(path: &str, direction: &str, requested: u32) -> Reply<FilePicture> {
    let out = line::temporary("png");
    let output = out.to_str().ok_or("Could not prepare the preview path.")?;
    let limit = requested.to_string();
    let mut args = vec!["view", path, "--out", output, "--max", &limit];
    if !direction.is_empty() {
        args.push(direction)
    }
    let result = line::file_command(&args).and_then(|reply| {
        let bytes = std::fs::read(&out).map_err(|_| "Could not read the preview.")?;
        let (width, height, pixels) = rune::image::png_rgba_bytes_srgb(&bytes).ok_or("Could not decode the preview.")?;
        Ok(FilePicture {
            path: field(&reply, "path").into(),
            name: field(&reply, "name").into(),
            frames: reply["frames"].as_u64().unwrap_or(1) as usize,
            modified: preview_stamp(Path::new(field(&reply, "path"))),
            playback: OnceCell::new(),
            size: [reply["w"].as_u64().unwrap_or(width as u64) as f32, reply["h"].as_u64().unwrap_or(height as u64) as f32],
            requested,
            pixels: Pixels::from_rgba(width, height, pixels),
            previous: reply["previous"] == true,
            next: reply["next"] == true,
        })
    });
    let _ = std::fs::remove_file(&out);
    result
}

fn open(s: &mut Window, direction: &'static str, tx: &mut Tx) {
    let Some(viewer) = &mut s.library.viewer else { return };
    if viewer.loading {
        return;
    }
    let (path, step) = if direction.is_empty() {
        (viewer.path.text.trim().to_owned(), None)
    } else if let Some(plan) = &viewer.importing {
        let Some(index) = plan.neighbor(direction == "--next") else { return };
        (plan.path(index), Some(index))
    } else if let Some(current) = &viewer.picture {
        if direction == "--previous" && !current.previous || direction == "--next" && !current.next {
            return;
        }
        (current.path.clone(), None)
    } else {
        return;
    };
    if path.is_empty() {
        return;
    }
    if direction.is_empty() && (viewer.picture.is_none() || viewer.entering_path) {
        tx.focus("folder-picture-path", true);
    } else {
        tx.blur();
    }
    viewer.loading = true;
    let edge = viewer.preview_edge();
    let ticket = s.library.viewer_ticket;
    s.run(
        move || Ok(picture(&path, if step.is_some() { "" } else { direction }, edge)),
        move |s, result| {
            if s.library.viewer_ticket != ticket {
                return;
            }
            let Some(viewer) = &mut s.library.viewer else { return };
            viewer.loading = false;
            match result {
                Ok(picture) => {
                    if s.library.prefs["viewer_keep_zoom"] != true || direction.is_empty() {
                        viewer.zoom = None;
                    }
                    viewer.pan = [0.; 2];
                    if let (Some(plan), Some(index)) = (&mut viewer.importing, step) {
                        plan.index = index;
                    }
                    viewer.path = TextEdit::new(&picture.path);
                    viewer.entering_path = false;
                    viewer.picture = Some(picture);
                    refine(s);
                }
                Err(message) => {
                    if direction.is_empty() {
                        viewer.path.set_selection(0, viewer.path.text.len());
                    }
                    s.fail(message)
                }
            }
        },
    )
}

fn start(s: &mut Window, tx: &mut Tx) {
    s.library.viewer_ticket = s.library.viewer_ticket.wrapping_add(1);
    s.library.viewer = Some(Viewer::default());
    tx.instant();
    tx.focus_when_shown("folder-picture-path", true);
}

pub(super) fn button_open(k: Look, compact: bool) -> El {
    if compact {
        glyph(k, "browse-folder", "Browse folder", &icons::FOLDER, start)
    } else {
        button(k, "browse-folder", "Browse folder", false, start)
    }
}

pub(super) fn drop_folder(s: &mut Window, path: &Path, tx: &mut Tx) {
    let Some(path) = path.to_str() else { return s.fail("Choose a folder with a readable name.".into()) };
    start(s, tx);
    if let Some(v) = &mut s.library.viewer {
        v.path = TextEdit::new(path);
        v.dropped = true;
        import(s, tx);
    }
}

fn close(s: &mut Window, tx: &mut Tx) {
    tx.focus_when_shown("browse-folder", true);
    s.library.viewer = None;
}

fn cancel_import(s: &mut Window, tx: &mut Tx) {
    if let Some(v) = &mut s.library.viewer {
        if v.dropped {
            return close(s, tx);
        }
        v.importing = None;
        tx.focus_when_shown("import-folder", true);
    }
}

pub(super) fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(viewer) = &mut s.library.viewer else { return false };
    let viewing =
        viewer.picture.is_some() && !viewer.entering_path && !tx.text_focused() && (tx.focused().is_none() || tx.focus_within("folder-viewer"));
    match event.key {
        Key::Escape if viewer.importing.is_some() => cancel_import(s, tx),
        Key::Escape if viewer.entering_path => {
            if let Some(pic) = &viewer.picture {
                viewer.path = TextEdit::new(&pic.path);
            }
            viewer.entering_path = false;
            tx.focus_when_shown("folder-edit-path", true);
        }
        Key::Escape => close(s, tx),
        Key::Command('0') if viewing => set_zoom(s, None, None, tx),
        Key::Text(ref text) if viewing && text == "1" && !event.mods.cmd && !event.mods.ctrl && !event.mods.alt && !event.mods.shift => {
            let at = viewer.pointer;
            set_zoom(s, Some(1.), at, tx);
        }
        Key::Command('+' | '=' | '-') if viewing => {
            let at = viewer.pointer;
            zoom(s, if event.key == Key::Command('-') { 0.8 } else { 1.25 }, at, tx);
        }
        Key::Left | Key::Right | Key::Up | Key::Down if event.mods.shift && viewing => {
            match event.key {
                Key::Left => viewer.pan[0] += 32.,
                Key::Right => viewer.pan[0] -= 32.,
                Key::Up => viewer.pan[1] += 32.,
                _ => viewer.pan[1] -= 32.,
            }
            viewer.clamp_pan();
            tx.instant();
        }
        Key::Left if !viewer.entering_path => open(s, "--previous", tx),
        Key::Right if !viewer.entering_path => open(s, "--next", tx),
        _ => return false,
    }
    true
}

fn set_zoom(s: &mut Window, zoom: Option<f32>, at: Option<[f32; 2]>, tx: &mut Tx) {
    let Some(v) = &mut s.library.viewer else { return };
    let before = v.scale();
    let [min, max] = v.range();
    v.zoom = zoom.map(|z| z.clamp(min, max));
    let factor = v.scale() / before;
    v.pan = std::array::from_fn(|i| {
        let point = at.map_or(0., |p| p[i] - v.size[i] / 2.);
        point + (v.pan[i] - point) * factor
    });
    v.clamp_pan();
    tx.instant();
    refine(s);
}

fn zoom(s: &mut Window, factor: f32, at: Option<[f32; 2]>, tx: &mut Tx) {
    let Some(v) = &s.library.viewer else { return };
    if factor.is_finite() && factor > 0. {
        let next = v.scale() * factor;
        set_zoom(s, Some(next), at, tx);
    }
}

fn refine(s: &mut Window) {
    let Some(v) = &mut s.library.viewer else { return };
    let scale = v.scale().min(1.);
    let Some(pic) = &mut v.picture else { return };
    let [w, h] = pic.size;
    let edge = w.max(h);
    let limit = (edge * (12_582_912. / (w * h)).sqrt().min(1.)).min(8192.) as u32;
    if pic.requested >= limit || edge * scale <= pic.requested as f32 + 1. {
        return;
    }
    pic.requested = limit;
    let path = pic.path.clone();
    let ticket = s.library.viewer_ticket;
    s.dispatch(
        move || {
            let result = picture(&path, "", limit);
            (path, result)
        },
        move |s, (path, result)| {
            if s.library.viewer_ticket != ticket {
                return;
            }
            let Some(v) = &mut s.library.viewer else { return };
            let Some(pic) = v.picture.as_mut().filter(|p| p.path == path && p.requested == limit) else { return };
            match result {
                Ok(sharp) if sharp.size == pic.size => pic.pixels = sharp.pixels,
                Ok(_) => s.fail("The picture changed. Open it again.".into()),
                Err(why) => s.fail(why),
            }
        },
    );
}

impl Viewer {
    pub(super) fn playback(&self) -> Option<&rune::AnimationControl> {
        self.picture.as_ref()?.playback.get()
    }

    pub(super) fn frame_path(&self) -> Option<&str> {
        let pic = self.picture.as_ref()?;
        let stamp = pic.modified?;
        (!self.loading && !self.entering_path && preview_stamp(Path::new(&pic.path)) == Some(stamp)).then_some(&pic.path)
    }

    fn preview_edge(&self) -> u32 {
        (self.size[0].max(self.size[1]) * self.backing).ceil().clamp(1280., 3072.) as u32
    }
    fn fit(&self) -> f32 {
        let Some(pic) = &self.picture else { return 1. };
        let [w, h] = pic.size;
        ((self.size[0] / w).min(self.size[1] / h) * self.backing).max(0.00001)
    }
    fn scale(&self) -> f32 {
        self.zoom.unwrap_or_else(|| self.fit())
    }
    fn range(&self) -> [f32; 2] {
        let fit = self.fit();
        [(fit / 10.).min(0.1), (fit * 8.).max(8.)]
    }
    fn displayed(&self) -> [f32; 2] {
        let Some(pic) = &self.picture else { return [0.; 2] };
        let scale = self.scale() / self.backing.max(1.);
        pic.size.map(|n| n * scale)
    }
    fn clamp_pan(&mut self) {
        for (i, length) in self.displayed().into_iter().enumerate() {
            let bound = ((length - self.size[i]) / 2.).max(0.);
            self.pan[i] = self.pan[i].clamp(-bound, bound);
        }
    }
}

fn import(s: &mut Window, tx: &mut Tx) {
    let Some(v) = &mut s.library.viewer else { return };
    if v.loading {
        return;
    }
    tx.blur();
    let confirm = v.importing.take();
    let dry = confirm.is_none();
    let path = if let Some(plan) = confirm {
        plan.folder
    } else if let Some(pic) = v.picture.as_ref().filter(|_| !v.entering_path) {
        Path::new(&pic.path).parent().unwrap_or(Path::new("")).to_string_lossy().into_owned()
    } else if v.dropped {
        v.path.text.clone()
    } else {
        v.path.text.trim().to_owned()
    };
    if path.is_empty() {
        return;
    }
    let socket = line::connect("shatter.sock").and_then(|socket| {
        v.import_socket = Some(socket.try_clone()?);
        Ok(socket)
    });
    let Ok(socket) = socket else {
        return s.fail("Shatter is not running. Open it and try again.".into());
    };
    v.loading = true;
    let edge = v.preview_edge();
    let preferred = v.picture.as_ref().filter(|_| !v.entering_path).map(|pic| pic.name.clone());
    let ticket = s.library.viewer_ticket;
    s.run(
        move || {
            let request = json!({"ask":"history.folder","folder":path,"dry":dry});
            let result = line::ask_on(socket, request, Duration::from_secs(1800)).and_then(|data| {
                let names: Vec<_> = line::strings(&data, "eligible").map(str::to_owned).collect();
                let preview = if dry && !names.is_empty() {
                    let index = names.iter().position(|name| Some(name) == preferred.as_ref()).unwrap_or_default();
                    let plan = ImportPreview { folder: path, names, index };
                    let pic = picture(&plan.path(index), "", edge)?;
                    Some((plan, pic))
                } else {
                    None
                };
                Ok((data, preview))
            });
            Ok(result)
        },
        move |s, result| {
            if s.library.viewer_ticket != ticket || s.library.viewer.is_none() {
                if !dry {
                    s.search();
                }
                return;
            }
            let Some(v) = &mut s.library.viewer else { return };
            v.loading = false;
            v.import_socket = None;
            v.progress.clear();
            match result {
                Ok((data, preview)) => {
                    let n = data["count"].as_u64().unwrap_or_default();
                    let seen = data["skipped"].as_u64().unwrap_or_default();
                    let failed = line::items(&data, "failed").len();
                    let dropped = v.dropped;
                    if let Some((plan, pic)) = preview {
                        v.zoom = None;
                        v.pan = [0.; 2];
                        v.path = TextEdit::new(&pic.path);
                        v.picture = Some(pic);
                        v.entering_path = false;
                        v.importing = Some(plan);
                    } else if !dry || dropped {
                        s.library.viewer = None;
                    }
                    let mut notice = Vec::new();
                    if !dry {
                        if dropped && n > 0 {
                            s.library.reveal_import();
                        }
                        notice.push(format!("Imported {n} {}", if n == 1 { "picture" } else { "pictures" }));
                    }
                    if seen > 0 {
                        notice.push(format!("{seen} already imported"));
                    }
                    if failed > 0 {
                        notice.push(format!("{failed} unreadable"));
                    }
                    s.notice = notice.join(" · ");
                }
                Err(why) => {
                    if v.dropped {
                        s.library.viewer = None;
                    }
                    s.fail(why)
                }
            }
            if !dry {
                s.search();
            }
        },
    );
}

fn zoom_controls(viewer: &Viewer, picture: &FilePicture, k: Look) -> El {
    let [min, max] = viewer.range();
    let scale = viewer.scale();
    let percent = scale * 100.;
    let mut label = if percent < 0.05 {
        "<0.1%".into()
    } else if (percent.round() - percent).abs() < 0.05 {
        format!("{percent:.0}%")
    } else {
        format!("{percent:.1}%")
    };
    let (w, h) = picture.pixels.size();
    if picture.size[0].max(picture.size[1]) * scale.min(1.) > w.max(h) as f32 + 1. {
        label.push_str(" preview");
    }
    row()
        .center_y()
        .gap(4.)
        .child(
            button(k, "zoom-fit", "Fit", false, |s, tx| set_zoom(s, None, None, tx))
                .px(8.)
                .help("Fit picture")
                .help_keys(["⌘", "0"])
                .a11y_selected(viewer.zoom.is_none()),
        )
        .child(
            button(k, "zoom-actual", "Actual size", false, |s, tx| set_zoom(s, Some(1.), None, tx))
                .px(8.)
                .help("Actual size")
                .help_keys(["1"])
                .a11y_selected(viewer.zoom == Some(1.)),
        )
        .child(glyph(k, "zoom-out", "Zoom out", &icons::MINUS, |s, tx| zoom(s, 0.8, None, tx)).help_keys(["⌘", "−"]).disabled(scale <= min))
        .child(row().min_w(54. * k.scale).center().child(k.status(&label, 13.).key("zoom-scale")))
        .child(glyph(k, "zoom-in", "Zoom in", &icons::PLUS, |s, tx| zoom(s, 1.25, None, tx)).help_keys(["⌘", "+"]).disabled(scale >= max))
}

pub(super) fn view(s: &Window, viewer: &Viewer, k: Look) -> El {
    let mut transport = None;
    let input = k
        .prompted(&viewer.path, "folder-picture-path", "Picture path")
        .spellcheck(false)
        .w_full()
        .on_edit_opt(|s: &mut Window| s.library.viewer.as_mut().map(|v| &mut v.path))
        .on_submit(|s, tx| open(s, "", tx));
    let mut controls = row().w_full().gap(8.).center_y().child(glyph(k, "folder-back", "Close folder viewer", &icons::X, close));
    if let Some(picture) = &viewer.picture
        && !viewer.entering_path
    {
        controls = controls.child(
            ui::control(k, "folder-edit-path", &library_text(&picture.name), |s, tx| {
                if let Some(viewer) = &mut s.library.viewer {
                    viewer.entering_path = true;
                    tx.focus_when_shown("folder-picture-path", true);
                }
            })
            .grow(1.)
            .min_w(0.)
            .justify_start()
            .help(library_text(&picture.path))
            .child(k.label(&library_text(&picture.name), k.ink, 14., 500.).truncate_middle()),
        );
    } else {
        controls = controls
            .child(row().grow(1.).min_w(0.).h(k.field_height()).center_y().px(8.).fill(k.mat).radius(6.).child(input))
            .child(button(k, "folder-open", "Open", false, |s, tx| open(s, "", tx)).disabled(viewer.loading || viewer.path.text.trim().is_empty()));
    }
    controls = controls.child(
        button(k, "folder-choose", "Choose…", false, |_, tx| {
            tx.open_file(
                rune::FileDialogOptions::new().filter("Picture", &["png", "apng", "jpg", "jpeg", "gif", "webp", "heic", "tiff"]),
                |s: &mut Window, choice, tx| {
                    if let Ok(Some(path)) = choice
                        && let Some(viewer) = &mut s.library.viewer
                    {
                        viewer.path = TextEdit::new(path.to_string_lossy());
                        open(s, "", tx)
                    }
                },
            )
        })
        .disabled(viewer.loading),
    );
    if let Some(plan) = &viewer.importing {
        let count = plan.names.len();
        let shown = viewer.picture.as_ref().map_or(&plan.folder, |pic| &pic.path);
        controls = row()
            .w_full()
            .gap(8.)
            .center_y()
            .child(k.label(&library_text(&place(shown)), k.soft, 13., 500.).truncate_middle().grow(1.).help_when_truncated(library_text(shown)))
            .child(button(k, "cancel-import", "Cancel", false, cancel_import))
            .child(
                button(k, "confirm-import", &format!("Import {count} {}", if count == 1 { "picture" } else { "pictures" }), true, import)
                    .disabled(viewer.loading),
            );
    } else if viewer.import_socket.is_some() {
        let progress = if viewer.progress.is_empty() { "Reading…" } else { &viewer.progress };
        controls = controls.child(k.status(progress, 13.).w(104.).truncate());
    } else {
        controls =
            controls.child(button(k, "import-folder", "Import folder", false, import).disabled(viewer.loading || viewer.path.text.trim().is_empty()));
    }
    let mut extra = None;
    let mut canvas = el().grow(1.).min_h(0.).w_full().fill(k.mat).radius(6.).border(1., k.line).on_layout_tx(|s: &mut Window, [_, _, w, h], tx| {
        let Some(v) = &mut s.library.viewer else { return };
        let backing = tx.scale().max(1.);
        if v.size != [w, h] || v.backing != backing {
            v.size = [w, h];
            v.backing = backing;
            v.pointer = None;
            v.clamp_pan();
            tx.instant();
            refine(s);
        } else {
            tx.live_only();
        }
    });
    if let Some(picture) = &viewer.picture {
        if viewer.importing.is_none() && !viewer.entering_path {
            controls = controls.child(
                button(k, "folder-words", "Words", false, |s, tx| {
                    if let Some(picture) = s.library.viewer.as_ref().and_then(|v| v.picture.as_ref()) {
                        let source = words::Source::File(picture.path.clone(), picture.pixels.clone());
                        words::open(s, tx, picture.name.clone(), source);
                    }
                })
                .disabled(viewer.loading),
            );
        }
        if !viewer.entering_path {
            let zoom = zoom_controls(viewer, picture, k);
            if viewer.size[0] < 810. * k.scale {
                extra = Some(row().w_full().center().child(zoom));
            } else {
                controls = controls.child(zoom);
            }
            if viewer.importing.is_none() {
                controls = controls.child(glyph(k, "folder-full-screen", "Toggle full screen", &icons::FOCUS, |_, tx| tx.toggle_full_screen()));
            }
            let previous = viewer.importing.as_ref().map_or(picture.previous, |plan| plan.neighbor(false).is_some());
            let next = viewer.importing.as_ref().map_or(picture.next, |plan| plan.neighbor(true).is_some());
            controls = controls
                .child(
                    glyph(k, "folder-previous", "Previous picture", &icons::CHEVRONLEFT, |s, tx| open(s, "--previous", tx))
                        .disabled(!previous || viewer.loading)
                        .opacity(if previous { 1. } else { 0.32 }),
                )
                .child(
                    glyph(k, "folder-next", "Next picture", &icons::CHEVRONRIGHT, |s, tx| open(s, "--next", tx))
                        .disabled(!next || viewer.loading)
                        .opacity(if next { 1. } else { 0.32 }),
                );
        }
        let [w, h] = viewer.displayed();
        let snap = |p: f32| (p * viewer.backing).round() / viewer.backing.max(1.);
        let left = snap((viewer.size[0] - w) / 2. + viewer.pan[0]);
        let top = snap((viewer.size[1] - h) / 2. + viewer.pan[1]);
        let mut face = el()
            .key("folder-image")
            .absolute(left, top)
            .size(w, h)
            .instant_changes()
            .inert()
            .pixels_tile(ui::transparency(), [16.; 2])
            .pixels_tint(k.ink.alpha(0.08));
        let pixels = if picture.frames > 1
            && let Some(cache) = &s.cache
        {
            let limits = cache.default_limits().with_stream_animations_over(48 * 1024 * 1024);
            let image = cache.file_with_limits(&picture.path, 1280., 2., limits);
            if image.error().is_some() || image.frame_count() == 1 {
                picture.pixels.clone()
            } else {
                let control = picture.playback.get_or_init(|| playback(k, &s.library.prefs));
                let ready = !viewer.loading && s.pending == 0 && image.frame_count() == picture.frames;
                transport = Some(frame_controls(k, control, picture.frames, ready, viewer.size[0]));
                image.controlled(control)
            }
        } else {
            picture.pixels.clone()
        };
        face = face.child(el().absolute(0., 0.).size(w, h).pixels(&pixels).inert());
        canvas = canvas
            .key("folder-picture")
            .role("image")
            .label(library_text(&picture.name))
            .clip_rounded(6.)
            .child(face)
            .on_pointer_move_local(|s: &mut Window, p, tx| {
                if let Some(v) = &mut s.library.viewer {
                    v.pointer = Some([p.x, p.y]);
                    tx.live_only();
                }
            })
            .on_hover_change(|s: &mut Window, over, tx| {
                if !over && let Some(v) = &mut s.library.viewer {
                    v.pointer = None;
                    tx.live_only();
                }
            })
            .on_drag(|s: &mut Window, d: &mut Drag, tx| {
                if let Some(v) = &mut s.library.viewer {
                    if d.phase == Phase::Down {
                        v.origin = v.pan
                    }
                    v.pan = [v.origin[0] + d.dx, v.origin[1] + d.dy];
                    v.clamp_pan();
                    tx.instant();
                }
            })
            .on_magnify(|s: &mut Window, m, tx| {
                if m.cancelled {
                    return false;
                }
                zoom(s, 1. + m.delta, Some([m.x, m.y]), tx);
                true
            })
            .on_wheel(|s: &mut Window, e, tx| {
                if e.cancelled || e.momentum {
                    return false;
                }
                if e.mods.cmd || e.mods.ctrl {
                    zoom(s, (e.dy / 200.).exp().clamp(0.2, 5.), Some([e.x, e.y]), tx);
                    return true;
                }
                let Some(v) = &mut s.library.viewer else { return false };
                if e.phase == rune::GesturePhase::Began || !e.precise {
                    v.wheel = 0.;
                    v.moved = false;
                }
                v.wheel += if e.dy.abs() >= e.dx.abs() { e.dy } else { e.dx };
                if !v.moved && v.wheel.abs() >= if e.precise { 20. } else { 0.1 } {
                    v.moved = true;
                    let next = v.wheel < 0.;
                    open(s, if next { "--next" } else { "--previous" }, tx);
                }
                if e.phase == rune::GesturePhase::Ended
                    && let Some(v) = &mut s.library.viewer
                {
                    v.moved = false;
                    v.wheel = 0.;
                }
                true
            });
    }
    let mut page = col().key("folder-viewer").w_full().grow(1.).min_h(0.).px(24.).pt(8.).pb(20.).gap(8.).child(controls.instant_changes());
    if let Some(extra) = extra {
        page = page.child(extra);
    }
    page = page.child(canvas);
    if let Some(transport) = transport {
        page = page.child(transport);
    }
    page
}
