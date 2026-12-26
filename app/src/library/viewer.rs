use super::*;
use rune::Pixels;

#[derive(Default)]
pub(super) struct Viewer {
    path: TextEdit,
    picture: Option<FilePicture>,
    loading: bool,
    entering_path: bool,
}
struct FilePicture {
    path: String,
    name: String,
    pixels: Pixels,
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
    let path = if direction.is_empty() {
        viewer.path.text.trim().to_owned()
    } else if let Some(current) = &viewer.picture {
        if direction == "--previous" && !current.previous || direction == "--next" && !current.next {
            return;
        }
        current.path.clone()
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
        move || Ok(picture(&path, direction)),
        move |s, result| {
            if s.library.viewer_ticket != ticket {
                return;
            }
            let Some(viewer) = &mut s.library.viewer else { return };
            viewer.loading = false;
            match result {
                Ok(picture) => {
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
    s.library.viewer = Some(Viewer::default());
    tx.focus_when_shown("folder-picture-path", true);
}

pub(super) fn button_open(k: Look, compact: bool) -> El {
    if compact {
        glyph(k, "browse-folder", "Browse folder", &icons::FOLDER, start)
    } else {
        button(k, "browse-folder", "Browse folder", false, start)
    }
}

fn close(s: &mut Window, tx: &mut Tx) {
    tx.blur();
    s.library.viewer = None;
}

pub(super) fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    let Some(viewer) = &mut s.library.viewer else { return false };
    match event.key {
        Key::Escape if viewer.entering_path && viewer.picture.is_some() => {
            viewer.entering_path = false;
            tx.blur();
        }
        Key::Escape => close(s, tx),
        Key::Left if !viewer.entering_path => open(s, "--previous", tx),
        Key::Right if !viewer.entering_path => open(s, "--next", tx),
        _ => return false,
    }
    true
}

pub(super) fn view(viewer: &Viewer, k: Look) -> El {
    let input = k
        .input(&viewer.path, 13.)
        .key("folder-picture-path")
        .label("Picture path")
        .placeholder("Picture path", k.soft)
        .spellcheck(false)
        .w_full()
        .on_edit_opt(|s: &mut Window| s.library.viewer.as_mut().map(|v| &mut v.path))
        .on_submit(|s, tx| open(s, "", tx));
    let mut controls = row().w_full().gap(8.).center_y().child(glyph(k, "folder-back", "Close folder viewer", &icons::X, close));
    if let Some(picture) = &viewer.picture
        && !viewer.entering_path
    {
        controls = controls.child(
            ui::control(k, "folder-edit-path", &picture.name, |s, tx| {
                if let Some(viewer) = &mut s.library.viewer {
                    viewer.entering_path = true;
                    tx.focus_when_shown("folder-picture-path", true);
                }
            })
            .grow(1.)
            .min_w(0.)
            .justify_start()
            .help(picture.path.clone())
            .child(k.label(&picture.name, k.ink, 14., 500.).truncate().min_w(0.)),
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
    let mut canvas = el().grow(1.).min_h(0.).w_full().fill(k.mat).radius(6.).border(1., k.line);
    if let Some(picture) = &viewer.picture {
        controls = controls
            .child(
                glyph(k, "folder-previous", "Previous picture", &icons::CHEVRONLEFT, |s, tx| open(s, "--previous", tx))
                    .disabled(!picture.previous || viewer.loading)
                    .opacity(if picture.previous { 1. } else { 0.32 }),
            )
            .child(
                glyph(k, "folder-next", "Next picture", &icons::CHEVRONRIGHT, |s, tx| open(s, "--next", tx))
                    .disabled(!picture.next || viewer.loading)
                    .opacity(if picture.next { 1. } else { 0.32 }),
            );
        canvas = canvas.key("folder-picture").role("image").label(picture.name.clone()).pixels_fit(&picture.pixels, SurfaceFit::Fit);
    }
    col().key("folder-viewer").w_full().grow(1.).min_h(0.).px(24.).pt(8.).pb(20.).gap(8.).child(controls).child(canvas)
}
