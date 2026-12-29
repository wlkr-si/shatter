use super::*;

#[derive(PartialEq)]
struct Options {
    max: String,
    format: &'static str,
    folder: Option<String>,
}

pub(super) struct Resize {
    pictures: Arc<[Picture]>,
    max: TextEdit,
    format: &'static str,
    folder: TextEdit,
    suggest: bool,
    checking: bool,
    applying: bool,
    preview: Option<Reply<Value>>,
}

impl Resize {
    fn options(&self) -> Options {
        Options { max: self.max.text.trim().to_owned(), format: self.format, folder: (!self.suggest).then(|| self.folder.text.clone()) }
    }
}

pub(super) fn open(s: &mut Window, tx: &mut Tx) {
    let l = &mut s.library;
    if !(1..=128).contains(&l.pick_order.len()) {
        return s.fail("Choose 1 to 128 pictures.".into());
    }
    let Some(pictures) = l.picked_pictures() else { return s.fail(SELECTION_CHANGED.into()) };
    let mut max = TextEdit::new("400");
    max.set_selection(0, max.text.len());
    l.resize = Some(Resize {
        pictures: pictures.into(),
        max,
        format: "png",
        folder: TextEdit::new(""),
        suggest: true,
        checking: false,
        applying: false,
        preview: None,
    });
    s.notice.clear();
    s.error = false;
    tx.focus_when_shown("resize-max", true);
    request(s, true);
}

fn run(pictures: &[Picture], options: &Options, dry: bool) -> Reply<Value> {
    let versions = pictures.iter().map(|p| p.version.as_str()).collect::<Vec<_>>().join(",");
    let mut args = vec!["resize"];
    args.extend(pictures.iter().map(|p| p.id.as_str()));
    if let Some(folder) = options.folder.as_deref() {
        if !Path::new(folder).is_absolute() {
            return Err("Use the full path to a new folder.".into());
        }
        args.extend(["--folder", folder]);
    }
    args.extend(["--max", options.max.as_str(), "--format", options.format, "--if-unchanged", versions.as_str()]);
    if dry {
        args.push("--dry-run");
    }
    let reply = line::file_command(&args)?;
    if dry
        && (line::items(&reply, "paths").len() != pictures.len()
            || line::items(&reply, "sizes").len() != pictures.len()
            || options.folder.is_none() && field(&reply, "folder").is_empty())
    {
        return Err("Could not preview these pictures.".into());
    }
    Ok(reply)
}

fn request(s: &mut Window, dry: bool) {
    let Some(r) = &mut s.library.resize else { return };
    if r.applying || !dry && (r.suggest || !matches!(r.preview, Some(Ok(_)))) {
        return;
    }
    if dry {
        r.preview = None;
    }
    let options = r.options();
    if r.checking || options.max.is_empty() || options.folder.as_ref().is_some_and(String::is_empty) {
        return;
    }
    r.checking = dry;
    r.applying = !dry;
    let pictures = r.pictures.clone();
    s.dispatch(
        move || {
            let result = run(&pictures, &options, dry);
            (pictures, options, result)
        },
        move |s, (pictures, options, result)| {
            let Some(r) = s.library.resize.as_mut().filter(|r| Arc::ptr_eq(&pictures, &r.pictures)) else { return };
            r.checking = false;
            r.applying = false;
            if dry && options != r.options() {
                return request(s, true);
            }
            match result {
                Err(message) => {
                    r.preview = Some(Err(message));
                    s.failed_at("resize-error");
                }
                Ok(reply) if dry => {
                    if r.suggest {
                        r.folder = TextEdit::new(field(&reply, "folder"));
                        r.suggest = false;
                    }
                    r.preview = Some(Ok(reply));
                }
                Ok(reply) => {
                    let count = pictures.len();
                    let saved = if count == 1 { "Saved a copy".into() } else { format!("Saved {count} copies") };
                    let folder = Path::new(&r.folder.text).file_name().and_then(|name| name.to_str()).unwrap_or(&r.folder.text);
                    s.notice = format!("{saved} in {}", display_text(folder));
                    let warning = field(&reply, "warning");
                    if !warning.is_empty() {
                        s.notice.push_str(&format!(". {warning}"));
                    }
                    s.library.resize = None;
                    if let Some((handle, _)) = &s.worker {
                        let y = s.library.scroll_y.get();
                        handle.update(move |s, tx| {
                            if s.page == "Library" && s.library.resize.is_none() && s.library.pick_order.iter().eq(pictures.iter().map(|p| &p.id)) {
                                tx.scroll_to_instant("captures", 0., y);
                                tx.focus_when_shown("resize", true);
                            }
                        });
                    }
                }
            }
        },
    );
}

fn choose(s: &mut Window, tx: &mut Tx) {
    if rune::is_headless() || !s.focused {
        return;
    }
    let Some(r) = s.library.resize.as_ref().filter(|r| !r.applying) else { return };
    let pictures = r.pictures.clone();
    tx.open_folder(rune::FileDialogOptions::new(), move |s: &mut Window, choice, tx| {
        let Ok(Some(parent)) = choice else { return };
        let Some(r) = s.library.resize.as_mut().filter(|r| !r.applying && Arc::ptr_eq(&pictures, &r.pictures)) else { return };
        let leaf = Path::new(&r.folder.text).file_name().unwrap_or_else(|| std::ffi::OsStr::new("Resized"));
        let path = parent.join(leaf);
        r.folder = TextEdit::new(path.to_string_lossy());
        r.suggest = false;
        tx.focus_when_shown("resize-folder", true);
        request(s, true);
    });
}

fn cancel(s: &mut Window, tx: &mut Tx) {
    if s.library.resize.as_ref().is_some_and(|r| !r.applying) {
        s.library.resize = None;
        s.library.restore_scroll(tx);
        tx.focus_when_shown("resize", true);
    }
}

pub(super) fn key(s: &mut Window, event: &KeyEvent, tx: &mut Tx) -> bool {
    if event.key == Key::Escape {
        cancel(s, tx);
        return true;
    }
    false
}

fn picture(s: &Window, k: Look, item: &Item) -> El {
    let panel = el().key("resize-picture").role("image").label(library_text(name(&item.meta))).clip_rounded(6.).fill(k.mat);
    let Some(cache) = &s.cache else { return panel };
    let path = if item.edited { item.path.as_path() } else { Path::new(field(&item.meta, "original")) };
    let image = s.library.image(cache, item, path, 768);
    image.warm();
    let Some([w, h]) = image.size() else {
        if image.error().is_some() {
            return panel.center().child(k.status("Preview unavailable", 13.));
        }
        s.library.loading_images.set(true);
        return panel;
    };
    let surface = el().key("resize-source").w_full().h_full().max_w(w as f32).max_h(h as f32);
    panel.center().child(s.library.paint(surface, &image, k))
}

fn settings(k: Look, r: &Resize) -> El {
    let max = k
        .field(k.entry(&r.max, "resize-max", "Maximum side in pixels"))
        .w(96. * k.scale)
        .spellcheck(false)
        .disabled(r.applying)
        .on_edit_opt(|s: &mut Window| s.library.resize.as_mut().map(|r| &mut r.max))
        .on_input_change(|s: &mut Window, _| request(s, true))
        .on_submit(|_: &mut Window, tx| tx.focus_when_shown("resize-folder", true));
    let formats = picture_choices(k, "resize", "Format", [("png", "PNG"), ("jpeg", "JPEG"), ("webp", "WebP")], r.format, r.applying, |s, format| {
        let Some(r) = s.library.resize.as_mut().filter(|r| !r.applying) else { return };
        r.format = format;
        request(s, true);
    });
    col()
        .w(228. * k.scale.min(1.4))
        .gap(6.)
        .child(k.label("Maximum side", k.ink, 13., 500.))
        .child(row().gap(8.).center_y().child(max).child(k.label("px", k.soft, 13., 400.)))
        .child(k.label("Format", k.ink, 13., 500.).pt(8.))
        .child(formats)
}

fn destination(k: Look, r: &Resize) -> El {
    let disabled = r.applying || rune::is_headless();
    let folder = k
        .field(k.input(&r.folder, 13.).key("resize-folder").label("New folder"))
        .min_w(0.)
        .grow(1.)
        .spellcheck(false)
        .placeholder("New folder path", k.soft)
        .disabled(r.applying)
        .on_edit_opt(|s: &mut Window| s.library.resize.as_mut().map(|r| &mut r.folder))
        .on_input_change(|s: &mut Window, _| {
            if let Some(r) = &mut s.library.resize {
                r.suggest = false;
                request(s, true);
            }
        })
        .on_submit(|_: &mut Window, tx| tx.focus_when_shown("resize-apply", true));
    row()
        .w_full()
        .gap(8.)
        .center_y()
        .child(k.label("New folder", k.ink, 13., 500.))
        .child(folder)
        .child(button(k, "resize-choose", "Choose…", false, choose).tab_always(true).disabled(disabled).opacity(if disabled { 0.35 } else { 1. }))
}

pub(super) fn view(s: &Window, k: Look, r: &Resize) -> El {
    let n = r.pictures.len();
    let heading = if n == 1 { "Resize picture".into() } else { format!("Resize {n} pictures") };
    let first = s.library.unchanged_picture(&r.pictures[0]);
    let preview = first.map_or_else(|| el().fill(k.mat), |item| picture(s, k, item));
    let mut body = col()
        .key("resize-view")
        .w_full()
        .grow(1.)
        .min_h(0.)
        .px(24.)
        .pb(18.)
        .gap(12.)
        .child(k.label(&heading, k.ink, 18., 600.).role("heading"))
        .child(row().w_full().grow(1.).min_h(0.).gap(24.).center_y().child(preview.min_w(0.).grow(1.).h_full()).child(settings(k, r)))
        .child(destination(k, r));
    let ready = !r.applying && first.is_some() && matches!(r.preview, Some(Ok(_)));
    let mut footer = row().w_full().center_y().gap(8.);
    if r.applying {
        footer = footer.child(k.status("Resizing…", 13.).busy(true));
    } else if first.is_none() {
        body = body.child(k.failure(SELECTION_CHANGED).key("resize-error").wrap());
    } else {
        match &r.preview {
            Some(Ok(reply)) => {
                let size = &reply["sizes"][0];
                let dimensions = format!("{} × {} px", size["w"], size["h"]);
                let path = reply["paths"][0].as_str().unwrap_or_default();
                let file = Path::new(path).file_name().and_then(|s| s.to_str()).unwrap_or(path);
                footer = footer.child(k.status(&dimensions, 13.).key("resize-size").font(k.text(13., 500.).mono())).child(
                    k.label(&library_text(file), k.soft, 13., 400.).key("resize-name").min_w(0.).shrink().truncate_middle().help(library_text(path)),
                );
                let warning = field(reply, "warning");
                if !warning.is_empty() {
                    body = body.child(k.status(warning, 13.).key("resize-warning").wrap());
                }
            }
            Some(Err(message)) => body = body.child(k.failure(message).key("resize-error").wrap()),
            None if r.checking => footer = footer.child(k.status("Checking…", 13.).busy(true)),
            None => {}
        }
    }
    let save = if n == 1 { "Save copy".into() } else { format!("Save {n} copies") };
    body.child(
        footer
            .child(el().grow(1.))
            .child(button(k, "resize-cancel", "Cancel", false, cancel).tab_always(true).disabled(r.applying).help_keys(["Esc"]))
            .child(button(k, "resize-apply", &save, true, |s, _| request(s, false)).tab_always(true).disabled(!ready).opacity(if ready {
                1.
            } else {
                0.35
            })),
    )
}
