use super::*;
use rune::{Drag, Phase, Pixels};
use std::{net::Shutdown, os::unix::net::UnixStream, time::Duration};

#[derive(Default)]
pub(super) struct Viewer {
    path: TextEdit,
    picture: Option<FilePicture>,
    loading: bool,
    entering_path: bool,
    zoom: f32,
    size: [f32; 2],
    pan: [f32; 2],
    origin: [f32; 2],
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
    animated: bool,
    previous: bool,
    next: bool,
}

fn picture(path: &str, direction: &str) -> Reply<FilePicture> {
    let out = line::temporary("png");
    let output = out.to_str().ok_or("Could not prepare the preview path.")?;
    let mut args = vec!["view", path, "--out", output];
    if !direction.is_empty() {
        args.push(direction)
    }
    let result = line::file_command(&args).and_then(|reply| {
        let bytes = std::fs::read(&out).map_err(|_| "Could not read the preview.")?;
        let (width, height, pixels) = rune::image::png_rgba_bytes_srgb(&bytes).ok_or("Could not decode the preview.")?;
        Ok(FilePicture {
            path: field(&reply, "path").into(),
            name: field(&reply, "name").into(),
            animated: reply["frames"].as_u64().unwrap_or(1) > 1,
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
    let ticket = s.library.viewer_ticket;
    s.run(
        move || Ok(picture(&path, if step.is_some() { "" } else { direction })),
        move |s, result| {
            if s.library.viewer_ticket != ticket {
                return;
            }
            let Some(viewer) = &mut s.library.viewer else { return };
            viewer.loading = false;
            match result {
                Ok(picture) => {
                    if s.library.prefs["viewer_keep_zoom"] != true || direction.is_empty() {
                        viewer.zoom = 1.;
                    }
                    viewer.pan = [0.; 2];
                    if let (Some(plan), Some(index)) = (&mut viewer.importing, step) {
                        plan.index = index;
                    }
                    viewer.path = TextEdit::new(&picture.path);
                    viewer.entering_path = false;
                    viewer.picture = Some(picture);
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
    let mut viewer = Viewer::default();
    viewer.zoom = 1.;
    s.library.viewer = Some(viewer);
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
    match event.key {
        Key::Escape if viewer.importing.is_some() => cancel_import(s, tx),
        Key::Escape if viewer.entering_path && viewer.picture.is_some() => {
            viewer.entering_path = false;
            tx.focus_when_shown("folder-edit-path", true);
        }
        Key::Escape => close(s, tx),
        Key::Left | Key::Right | Key::Up | Key::Down if event.mods.shift && !viewer.entering_path && viewer.zoom > 1. => {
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

fn zoom(s: &mut Window, factor: f32, tx: &mut Tx) {
    if let Some(v) = &mut s.library.viewer {
        tx.instant();
        v.zoom = (v.zoom * factor).clamp(1., 8.);
        v.clamp_pan();
    }
}

impl Viewer {
    fn clamp_pan(&mut self) {
        for i in 0..2 {
            let bound = self.size[i] * (self.zoom - 1.) / 2.;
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
                    let pic = picture(&plan.path(index), "")?;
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
                        v.zoom = 1.;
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

pub(super) fn view(s: &Window, viewer: &Viewer, k: Look) -> El {
    let input = k.prompted(&viewer.path, "folder-picture-path", "Picture path")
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
                rune::FileDialogOptions::new().filter("Picture", &["png", "jpg", "jpeg", "gif", "webp", "heic", "tiff"]),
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
    let mut canvas = el().grow(1.).min_h(0.).w_full().fill(k.mat).radius(6.).border(1., k.line);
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
            controls = controls
                .child(glyph(k, "zoom-out", "Zoom out", &icons::MINUS, |s, tx| zoom(s, 0.8, tx)).disabled(viewer.zoom <= 1.))
                .child(button(k, "zoom-fit", &format!("{:.0}%", viewer.zoom * 100.), false, |s, tx| zoom(s, 0., tx)).help("Fit picture").w(64.))
                .child(glyph(k, "zoom-in", "Zoom in", &icons::PLUS, |s, tx| zoom(s, 1.25, tx)).disabled(viewer.zoom >= 8.))
                .child(glyph(k, "folder-full-screen", "Toggle full screen", &icons::FOCUS, |_, tx| tx.toggle_full_screen()));
        }
        if !viewer.entering_path {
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
        let [w, h] = viewer.size;
        let z = viewer.zoom;
        let mut face = el().absolute((1. - z) * w / 2. + viewer.pan[0], (1. - z) * h / 2. + viewer.pan[1]).size(w * z, h * z).inert();
        if picture.animated
            && !k.reduced
            && s.library.prefs["library_animation"] == true
            && let Some(cache) = &s.cache
        {
            let image = cache.file(&picture.path, 1280., 2.);
            face = face.pixels_fit(if image.error().is_some() { &picture.pixels } else { image.pixels() }, SurfaceFit::Fit);
        } else {
            face = face.pixels_fit(&picture.pixels, SurfaceFit::Fit);
        }
        canvas = canvas
            .key("folder-picture")
            .role("image")
            .label(library_text(&picture.name))
            .clip_rounded(6.)
            .child(face)
            .on_layout(|s: &mut Window, [_, _, w, h]| {
                if let Some(v) = &mut s.library.viewer {
                    v.size = [w, h];
                    v.clamp_pan();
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
                zoom(s, 1. + m.delta, tx);
                true
            })
            .on_wheel(|s: &mut Window, e, tx| {
                if e.cancelled || e.momentum {
                    return false;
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
    col().key("folder-viewer").w_full().grow(1.).min_h(0.).px(24.).pt(8.).pb(20.).gap(8.).child(controls).child(canvas)
}
