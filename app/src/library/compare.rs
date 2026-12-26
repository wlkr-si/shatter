use super::*;
use rune::Drag;

pub(super) struct Compare {
    pub ids: [String; 2],
    pub split: f32,
    pub size: [f32; 2],
}

fn set_split(s: &mut Window, split: f32, tx: &mut Tx) {
    if let Some(compare) = &mut s.library.compare {
        compare.split = split.clamp(0., 1.);
        tx.instant()
    }
}

pub(super) fn view(s: &Window, k: Look, c: &Compare) -> El {
    let l = &s.library;
    let mut header = row().w_full().h(36.).gap(12.).center_y().child(glyph(k, "close-compare", "Close comparison", &icons::X, |s, tx| {
        s.library.compare = None;
        s.library.restore_scroll(tx)
    }));
    let mut stage = el().key("comparison").w_full().min_h(0.).grow(1.).fill(k.mat).clip_rounded(6.).on_layout(|s: &mut Window, [_, _, w, h]| {
        if let Some(c) = &mut s.library.compare {
            c.size = [w, h]
        }
    });
    let [w, h] = c.size;
    let cut = w * c.split;
    for (i, id) in c.ids.iter().enumerate() {
        let Some(it) = l.index(id).map(|i| &l.items[i]).filter(|it| it.current()) else {
            return col().w_full().grow(1.).px(24.).child(header).child(k.label("Picture no longer available", k.soft, 14., 500.));
        };
        let side = row().min_w(0.).grow(1.).w(0.);
        let side = if i == 1 { side.justify_end() } else { side };
        header = header.child(side.child(k.label(name(&it.meta), k.ink, 14., 500.).truncate().min_w(0.)));
        if let Some(cache) = &s.cache {
            let (left, width) = if i == 0 { (0., cut) } else { (cut, w - cut) };
            let path = if it.edited { it.path.as_path() } else { Path::new(field(&it.meta, "original")) };
            let image = it.image(cache, path, 1280.);
            let face = l.paint(el().absolute(-left, 0.).size(w, h), &image, k);
            stage = stage.child(el().absolute(left, 0.).size(width, h).clip_rounded(0.).child(face).inert());
        }
    }
    let split = c.split;
    stage = stage
        .child(el().absolute(cut - 1., 0.).size(2., h).fill(k.focus).inert())
        .child(
            row()
                .absolute(cut - 16., (h - 34.) / 2.)
                .size(32., 34.)
                .radius(6.)
                .fill(k.page)
                .border(1., k.line)
                .center()
                .child(icon(&icons::CHEVRONLEFT, 13.).color(k.ink))
                .child(icon(&icons::CHEVRONRIGHT, 13.).color(k.ink))
                .inert(),
        )
        .child(
            el().key("compare-divider")
                .label("Comparison divider")
                .role("slider")
                .focusable(true)
                .range_value((split * 100.) as f64, 0., 100.)
                .range_step(1.)
                .on_double_press(|s: &mut Window, tx: &mut Tx| set_split(s, 0.5, tx))
                .on_step(move |s: &mut Window, n, tx| set_split(s, split + n as f32 / 100., tx))
                .absolute(0., 0.)
                .size(w, h)
                .on_drag(move |s: &mut Window, d: &mut Drag, tx| {
                    if w > 0. && !d.cancelled() {
                        set_split(s, d.x / w, tx)
                    }
                }),
        );
    col().key("compare-view").w_full().grow(1.).min_h(0.).px(24.).pb(20.).gap(8.).child(header).child(stage)
}
