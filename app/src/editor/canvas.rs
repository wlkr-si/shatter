use super::*;
use rune::{Color, Drag, Phase, Shape, canvas, el};

pub enum Operation {
    Draw,
    Move { mark: Value, keep_tip: bool },
    Group { bounds: Bounds, ids: Vec<String>, integral: bool },
    Marquee { items: Vec<(String, Bounds)>, extend: bool },
    Resize(Value, usize, Point),
    Pan(Point),
    Words,
}
pub struct Gesture {
    op: Operation,
    guides: [Option<f32>; 2],
    start: Point,
    end: Point,
    mark: Value,
    path: Vec<Point>,
}

pub struct Coast {
    from: Point,
    velocity: Point,
    start: f64,
    viewport: Point,
}

pub fn coast(s: &mut Window, now: f64, tx: &mut Tx) -> bool {
    let preview = s.poll_text(tx);
    let e = &mut s.editor;
    let changed = e.poll_copy(tx);
    let Some(glide) = &e.coast else { return changed || preview };
    let duration = (now - glide.start).max(0.) as f32;
    let left = rune::deceleration::FAST.powf(duration * 1000.);
    let frame = Frame::new(e, glide.viewport[0], glide.viewport[1]);
    let next = frame.clamp_pan(std::array::from_fn(|i| rune::project(glide.from[i], glide.velocity[i] * (1. - left), rune::deceleration::FAST)));
    let done = left < 0.005 || (duration > 0. && next == e.pan);
    e.pan = next;
    if done {
        e.coast = None
    } else {
        tx.wake_after(Duration::from_millis(8))
    }
    tx.instant();
    true
}

pub(super) fn magnify(e: &mut Editor, viewport: Point, at: Point, factor: f32, tx: &mut Tx) -> bool {
    if e.drag.is_some() || !factor.is_finite() || factor <= 0. {
        return false;
    }
    tx.instant();
    let [w, h] = viewport;
    let before = Frame::new(e, w, h);
    let pixel = before.unmap(at);
    e.zoom(factor);
    let after = Frame::new(e, w, h);
    let pos = after.map(pixel);
    let pan = after.clamp_pan(e.pan);
    e.pan = after.clamp_pan(std::array::from_fn(|i| pan[i] + at[i] - pos[i]));
    true
}

fn snap(e: &Editor, f: Frame, source: Bounds, skip: &str) -> (Point, [Option<f32>; 2]) {
    let mut guide = [None; 2];
    let mut shift = [0.; 2];
    let mut distance = [4. / f.scale; 2];
    let anchors = |b: Bounds, i: usize| [b.0[i], (b.0[i] + b.1[i]) / 2., b.1[i]];
    let others = e
        .marks()
        .iter()
        .filter(|m| {
            let id = field(m, "id");
            m["hidden"] != true && id != skip && (skip.is_empty() || !e.multiple() || !e.includes(id))
        })
        .map(|m| f.snap_bounds(e, m));
    for target in std::iter::once(f.crop).chain(others) {
        for i in 0..2 {
            for to in anchors(target, i) {
                if to < f.crop.0[i] || to > f.crop.1[i] {
                    continue;
                }
                for from in anchors(source, i) {
                    let offset = to - from;
                    if offset.abs() < distance[i] || (offset.abs() == distance[i] && guide[i].is_none()) {
                        distance[i] = offset.abs();
                        shift[i] = offset;
                        guide[i] = Some(to);
                    }
                }
            }
        }
    }
    (shift, guide)
}

fn mark(e: &Editor, g: &Gesture, frame: Frame) -> Value {
    let [x, y] = g.start;
    let [x2, y2] = g.end;
    let mut m = match e.tool {
        "line" | "arrow" => json!({"x":x,"y":y,"x2":x2,"y2":y2}),
        "pen" | "marker" | "freeform" => json!({"points":g.path}),
        "cut" => {
            let mut v = strip(e.cut_columns, g.start, g.end);
            v["edge"] = json!(e.cut_edge);
            v
        }
        "emoji" => {
            let side = (x - x2).abs().max((y - y2).abs());
            let mut v = json!({"x":x.min(x2),"y":y.min(y2)});
            v["size"] = json!(if side > 8. { side } else { 14. * e.width });
            v
        }
        "step" if (x - x2).hypot(y - y2) * frame.scale > 3. => json!({"x":x,"y":y,"tip":{"x":x2,"y":y2}}),
        "cursor" | "step" => json!({"x":x,"y":y}),
        "callout" => json!({"x":x,"y":y,"tip":{"x":x2,"y":y2}}),
        "text" => {
            let mut v = json!({"x":x.min(x2),"y":y.min(y2)});
            if (x - x2).abs() > 12. {
                v["w"] = json!((x - x2).abs())
            }
            v
        }
        "magnify" => {
            let source = Bounds(g.start, g.end).ordered();
            let Bounds([left, top], [right, bottom]) = frame.crop;
            let [a, b] = source.0;
            let [u, v] = source.1;
            let w = u.ceil() - a.floor();
            let h = v.ceil() - b.floor();
            let x = if right - u >= 2. * w + 16. || right - u >= a - left { u + w + 16. } else { a - w - 16. };
            let fit = |p: f32, lo: f32, hi: f32, half: f32| {
                if hi - lo <= 2. * half { (lo + hi) / 2. } else { p.clamp(lo + half, hi - half) }
            };
            let mut v = source.patch();
            v["to"] = json!({"x":fit(x, left, right, w),"y":fit(source.center()[1], top, bottom, h)});
            v
        }
        _ => Bounds(g.start, g.end).patch(),
    };
    m["kind"] = json!(e.tool);
    m["color"] = json!(e.color);
    if matches!(e.tool, "line" | "arrow" | "pen" | "marker" | "freeform" | "rect" | "ellipse" | "triangle" | "star" | "polygon") {
        m["width"] = json!(e.width)
    }
    if e.repeating()
        && let Some(previous) = e.style().filter(|m| kind(m) == e.tool)
    {
        for key in ["color", "width", "size", "shadow", "dash", "heads", "head", "style"] {
            if !previous[key].is_null() {
                m[key] = previous[key].clone();
            }
        }
    }
    m
}

fn targets(m: &Value, frame: Frame, b: Bounds) -> Vec<Point> {
    let mut targets = handles(m, b).into_iter().map(|p| frame.map(p)).collect::<Vec<_>>();
    if let [a, b, rest @ ..] = targets.as_mut_slice()
        && rest.len() <= 1
    {
        let [dx, dy] = [b[0] - a[0], b[1] - a[1]];
        let length = dx.hypot(dy);
        let span = if rest.is_empty() { 20. } else { 32. };
        if length < span {
            let [x, y] = Bounds(*a, *b).center();
            let [ux, uy] = if length > 0. { [dx / length, dy / length] } else { [1., 0.] };
            *a = [x - ux * span / 2., y - uy * span / 2.];
            *b = [x + ux * span / 2., y + uy * span / 2.];
            if let Some(mid) = rest.first_mut()
                && (mid[0] - x).hypot(mid[1] - y) < 10.
            {
                *mid = [x + uy * 12., y - ux * 12.];
            }
        }
    } else {
        let [_, _, w, h] = b.rect();
        if w.min(h) * frame.scale < 20. {
            let [cx, cy] = b.center();
            let x = w.max(20. / frame.scale) * 0.5;
            let y = h.max(20. / frame.scale) * 0.5;
            let rotation = Rotation::new(m, b);
            let expanded = Bounds([cx - x, cy - y], [cx + x, cy + y]);
            if targets.len() == 1 {
                targets[0] = frame.map(rotation.apply(expanded.1));
            } else {
                for (target, corner) in targets.iter_mut().zip(expanded.corners()) {
                    *target = frame.map(rotation.apply(corner));
                }
            }
        }
    }
    targets
}

pub(super) fn mark_at(e: &Editor, p: Point, frame: Frame) -> Option<&Value> {
    let candidates = || e.marks().iter().rev().filter(|m| e.on_canvas(m));
    let find = |margin| candidates().find(|m| hit(m, p, margin, frame.bounds(e, m)));
    find(0.).or_else(|| find(5. / frame.scale)).or_else(|| candidates().find(|m| fallback_hit(m, p, 0., frame.bounds(e, m))))
}

fn moving(mark: Value, b: Bounds, p: Point) -> Operation {
    let keep_tip = anchored(&mark) && b.contains(Rotation::new(&mark, b).inverse(p), 0.);
    Operation::Move { mark, keep_tip }
}

fn start(e: &mut Editor, p: Point, d: &Drag, frame: Frame, tx: &mut Tx) -> Option<Operation> {
    if tx.button() == rune::PointerButton::Middle {
        return Some(Operation::Pan(frame.clamp_pan(e.pan)));
    }
    let picture = Bounds(frame.offset, [frame.offset[0] + frame.size[0], frame.offset[1] + frame.size[1]]);
    let extend = d.press_mods().cmd || d.press_mods().shift;
    let handle = if e.tool == "select" && !e.multiple() && !extend || e.repeating() {
        e.current().filter(|m| m["locked"] != true && m["hidden"] != true).and_then(|m| {
            let b = frame.bounds(e, m);
            targets(m, frame, b)
                .iter()
                .enumerate()
                .map(|(i, q)| (i, (d.x - q[0]).hypot(d.y - q[1])))
                .filter(|(_, distance)| *distance <= 8.)
                .min_by(|a, b| a.1.total_cmp(&b.1))
                .map(|(i, _)| Operation::Resize(m.clone(), i, frame.map(handles(m, b)[i])))
        })
    } else {
        None
    };
    if handle.is_none() && !picture.contains([d.x, d.y], 0.001) && !matches!(e.tool, "select" | "hand") {
        return None;
    }
    e.cursor = None;
    e.copied_until = None;
    tx.blur();
    e.palette.dismiss();
    e.font = None;
    e.input = None;
    if handle.is_some() {
        return handle;
    }
    if e.repeating()
        && let Some(m) = e.current().filter(|m| hit(m, p, 5. / frame.scale, frame.bounds(e, m)))
    {
        return Some(moving(m.clone(), frame.bounds(e, m), p));
    }
    match e.tool {
        "select" => {
            let inside = picture.contains([d.x, d.y], 5.);
            let found = inside.then(|| mark_at(e, p, frame)).flatten().cloned();
            tx.scroll_to_instant("inspector", 0., 0.);
            if let Some(m) = found {
                let id = field(&m, "id");
                if extend {
                    e.pick_layer(id, false, true);
                    if !e.selected.is_empty() {
                        inspector::reveal(e, tx);
                    }
                    return None;
                }
                if d.clicks >= 2 && matches!(kind(&m), "emoji" | "text" | "callout") {
                    e.select(id);
                    e.edit_field("text", None, field(&m, "text"), tx);
                    return None;
                }
                if e.multiple() && e.includes(id) {
                    let bounds = Bounds::enclosing(e.members().flat_map(|m| selection_bounds(m, frame.bounds(e, m)).corners()));
                    let ids = e.members().map(|m| field(m, "id").to_owned()).collect();
                    let integral = e.members().any(|m| kind(m) == "cut");
                    return Some(Operation::Group { bounds, ids, integral });
                }
                e.select(id);
                inspector::reveal(e, tx);
                let b = frame.bounds(e, &m);
                if anchored(&m) {
                    let points = handles(&m, b);
                    let index = points.len() - 1;
                    let at = frame.map(points[index]);
                    if (d.x - at[0]).hypot(d.y - at[1]) <= 8. {
                        return Some(Operation::Resize(m, index, at));
                    }
                }
                return Some(moving(m, b, p));
            }
            if e.view_zoom() > e.fit_zoom(frame.viewport) && !extend {
                e.select("");
                return Some(Operation::Pan(frame.clamp_pan(e.pan)));
            }
            let items = e
                .marks()
                .iter()
                .filter(|m| e.on_canvas(m) || extend && e.includes(field(m, "id")))
                .map(|m| (field(m, "id").to_owned(), selection_bounds(m, frame.bounds(e, m))))
                .collect();
            Some(Operation::Marquee { items, extend })
        }
        "words" => Some(Operation::Words),
        "hand" => Some(Operation::Pan(frame.clamp_pan(e.pan))),
        _ => Some(Operation::Draw),
    }
}

impl Editor {
    fn lasso(&self) -> bool {
        self.tool == "crop" && self.crop_shape == "freehand"
    }

    fn tracing(&self) -> bool {
        self.lasso() || matches!(self.tool, "pen" | "marker" | "freeform")
    }

    fn snap_drawing(&self) -> bool {
        !self.lasso() && matches!(self.tool, "arrow" | "line" | "rect" | "ellipse" | "triangle" | "star" | "polygon" | "crop")
    }
}

fn gesture(s: &mut Window, d: &mut Drag, tx: &mut Tx, frame: Frame, reduced: bool) {
    tx.instant();
    if d.phase == Phase::Down && tx.button() != rune::PointerButton::Middle && !s.finish_text() {
        return;
    }
    let e = &mut s.editor;
    if tx.button() != rune::PointerButton::Middle && e.before_effects.is_some() && !e.editing_marks() && e.tool == "select" {
        return;
    }
    let mut p = frame.unmap([d.x, d.y]);
    let snapping = !d.press_mods().alt && !tx.mods().cmd;
    if d.phase == Phase::Down {
        e.coast = None;
        let Some(op) = start(e, p, d, frame, tx) else { return };
        if matches!(op, Operation::Draw) && e.snap_drawing() && snapping {
            let (offset, _) = snap(e, frame, Bounds(p, p), "");
            p = std::array::from_fn(|i| p[i] + offset[i])
        }
        if matches!(op, Operation::Draw) && e.tool == "crop" {
            p = frame.crop_point(p, e.source_size);
        }
        e.drag = Some(Gesture { op, guides: [None; 2], start: p, end: p, mark: Value::Null, path: vec![p] });
    }
    if d.cancelled() {
        e.drag = None;
        return;
    }
    let release = (d.phase == Phase::Up).then(|| if reduced { [0.; 2] } else { d.velocity() });
    advance(s, frame, p, [d.dx, d.dy], release, snapping, tx);
}

fn advance(s: &mut Window, frame: Frame, mut p: Point, [dx, dy]: Point, release: Option<Point>, snapping: bool, tx: &mut Tx) {
    let e = &mut s.editor;
    let Some(mut g) = e.drag.take() else { return };
    if let Operation::Resize(mark, index, origin) = &g.op {
        let at = [origin[0] + dx, origin[1] + dy];
        p = if kind(mark) == "step" && *index == 0 { frame.unmap_handle(at) } else { frame.unmap(at) };
    }
    let mut delta = [p[0] - g.start[0], p[1] - g.start[1]];
    let moved = dx.hypot(dy) > 2.;
    g.guides = [None; 2];
    if moved && snapping {
        let target = match &g.op {
            Operation::Move { mark: m, .. } if kind(m) != "cut" => {
                let Bounds(a, b) = frame.snap_bounds(e, m);
                let translate = |q: Point| std::array::from_fn(|i| q[i] + delta[i]);
                Some((Bounds(translate(a), translate(b)), field(m, "id")))
            }
            Operation::Group { bounds, .. } => {
                let translate = |q: Point| std::array::from_fn(|i| q[i] + delta[i]);
                Some((Bounds(translate(bounds.0), translate(bounds.1)), e.selected.as_str()))
            }
            Operation::Resize(m, index, _) if kind(m) != "cut" && !tip_handle(m, *index) => Some((Bounds(p, p), field(m, "id"))),
            Operation::Draw if e.snap_drawing() => Some((Bounds(p, p), "")),
            _ => None,
        };
        if let Some((source, skip)) = target {
            let (offset, guides) = snap(e, frame, source, skip);
            g.guides = guides;
            for i in 0..2 {
                p[i] += offset[i];
                delta[i] += offset[i];
            }
        }
    }
    let fit = snapping
        && matches!(&g.op, Operation::Move { mark: m, .. } if matches!(kind(m), "text" | "callout" | "step" | "emoji"))
        && (e.doc["crop"].is_object() || !e.palette.on("auto_grow_canvas"));
    if moved
        && fit
        && let Operation::Move { mark, keep_tip } = &g.op
    {
        let b = if *keep_tip { frame.snap_bounds(e, mark) } else { selection_bounds(mark, frame.bounds(e, mark)) }.grow(1.);
        for i in 0..2 {
            let low = frame.crop.0[i] - b.0[i];
            let high = frame.crop.1[i] - b.1[i];
            if low <= high && !(low..=high).contains(&delta[i]) {
                delta[i] = delta[i].clamp(low, high);
                p[i] = g.start[i] + delta[i];
                g.guides[i] = None;
            }
        }
    }
    if matches!(g.op, Operation::Draw) && e.tool == "crop" {
        p = frame.crop_point(p, e.source_size);
    }
    if matches!(&g.op, Operation::Move { mark, .. } if kind(mark) == "cut") || matches!(g.op, Operation::Group { integral: true, .. }) {
        delta = delta.map(f32::round);
        p = std::array::from_fn(|i| g.start[i] + delta[i]);
    }
    g.end = p;
    g.mark = match &g.op {
        Operation::Move { mark, keep_tip } => shift(mark, delta, *keep_tip),
        Operation::Group { .. } => Value::Null,
        Operation::Marquee { items, extend } => {
            if release.is_some() {
                let area = Bounds(g.start, p);
                let ids = items
                    .iter()
                    .filter(|(id, b)| *extend && e.includes(id) || moved && enclosed(area, *b, frame.scale))
                    .map(|(id, _)| id.clone())
                    .collect();
                e.select_marks(ids);
                if !e.selected.is_empty() {
                    inspector::reveal(e, tx);
                }
                return;
            }
            Value::Null
        }
        Operation::Resize(m, i, _) => preview(m, resize(m, frame.bounds(e, m), *i, p)),
        Operation::Draw => {
            if e.tracing() {
                if g.path.last() != Some(&p) {
                    if g.path.len() == 4096 {
                        let mut keep = false;
                        g.path.retain(|_| {
                            keep = !keep;
                            keep
                        });
                    }
                    g.path.push(p);
                }
                if release.is_none() {
                    e.drag = Some(g);
                    return;
                }
                if g.path.len() == 1 && matches!(e.tool, "pen" | "marker") {
                    g.path.push(p);
                }
            }
            mark(e, &g, frame)
        }
        Operation::Pan(pan) => {
            e.pan = frame.clamp_pan([pan[0] + dx, pan[1] + dy]);
            if let Some(velocity) = release.filter(|v| moved && v[0].hypot(v[1]) > 30.) {
                e.coast = Some(Coast { from: e.pan, velocity, start: tx.clock(), viewport: frame.viewport });
                tx.wake_after(Duration::from_millis(8))
            }
            Value::Null
        }
        Operation::Words => {
            let area = Bounds(g.start, p);
            e.picked = e
                .words
                .iter()
                .enumerate()
                .filter_map(|(i, word)| {
                    let [x, y, w, h] = word.area.rect();
                    (if moved { area.contains([x + w / 2., y + h / 2.], 0.) } else { word.area.contains(p, 2.) }).then_some(i)
                })
                .collect();
            Value::Null
        }
    };
    if release.is_none() {
        e.drag = Some(g);
        return;
    }
    if moved && let Operation::Group { ids, .. } = &g.op {
        if ids.len() != e.others.len() + 1
            || ids.iter().any(|id| !e.includes(id))
            || e.edits.iter().any(|edit| match edit.command.as_str() {
                "edit.undo" | "edit.redo" => true,
                "edit.remove" => edit.targets.iter().any(|id| e.includes(id)),
                _ => false,
            })
        {
            s.fail("The selection changed. Drag it again.".into());
            return;
        }
        s.edit(json!({"ask":"edit.move","mark_ids":ids,"dx":delta[0],"dy":delta[1]}));
        return;
    }
    if moved && let Operation::Move { mark: m, .. } | Operation::Resize(m, ..) = &g.op {
        let id = field(m, "id");
        let absolute = matches!(g.op, Operation::Resize(..));
        if e.current().is_none_or(|current| field(current, "id") != id || absolute && current != m)
            || e.edits.iter().any(|edit| match edit.command.as_str() {
                "edit.undo" | "edit.redo" => true,
                "edit.remove" => edit.targets.iter().any(|target| target == id),
                "edit.move" | "edit.align" | "edit.set" => absolute && edit.targets.iter().any(|target| target == id),
                _ => false,
            })
        {
            s.fail("This mark changed. Drag it again.".into());
            return;
        }
    }
    let action = match g.op {
        Operation::Move { mark, keep_tip } if moved => {
            json!({"ask":"edit.move","mark_id":mark["id"],"dx":delta[0],"dy":delta[1],"fit":fit,"keep_tip":keep_tip})
        }
        Operation::Resize(m, i, _) if moved => json!({"ask":"edit.set","mark_id":m["id"],"mark":resize(&m,frame.bounds(e, &m),i,p)}),
        Operation::Draw => {
            let traced = g.path.iter().any(|[x, y]| (x - g.start[0]).hypot(y - g.start[1]) * frame.scale > 2.);
            if !moved && !traced && !matches!(e.tool, "pen" | "marker" | "emoji" | "step" | "cursor" | "text" | "callout") {
                if e.tool == "redact" {
                    e.pick_place(g.start, frame, tx);
                }
                return;
            }
            if (e.tool == "freeform" || e.lasso()) && g.path.len() < 3 {
                return;
            }
            match e.tool {
                "crop" => {
                    if !e.lasso() && (p[0] == g.start[0] || p[1] == g.start[1]) {
                        return;
                    }
                    let mut crop = Bounds(g.start, p).patch();
                    if e.lasso() {
                        crop = json!({"shape":"freehand","points":g.path});
                    } else if e.crop_shape == "ellipse" {
                        crop["shape"] = json!("ellipse");
                    }
                    json!({"ask":"edit.crop","crop":crop})
                }
                "emoji" | "image" | "text" | "callout" => {
                    if e.tool == "callout" && !moved {
                        g.mark.as_object_mut().unwrap().remove("tip");
                    }
                    let picture = e.tool == "image";
                    e.edit_field(if picture { "path" } else { "text" }, Some(g.mark), "", tx);
                    if picture {
                        s.reload_stickers();
                    }
                    return;
                }
                "step" => json!({"ask":"edit.add","mark":g.mark,"fit":true}),
                _ => json!({"ask":"edit.add","mark":g.mark}),
            }
        }
        _ => return,
    };
    let queued = e.repeating() && action["ask"] == "edit.add";
    if !queued && !matches!(e.tool, "crop" | "cut" | "pen" | "marker") {
        e.pending_mark = Some(g.mark)
    }
    s.edit(action)
}

fn key(s: &mut Window, frame: Frame, event: &KeyEvent, tx: &mut Tx) -> bool {
    let e = &mut s.editor;
    let Some(cursor) = &mut e.cursor else { return false };
    let low = frame.offset.map(|x| x.max(0.));
    let high = std::array::from_fn(|i| (frame.offset[i] + frame.size[i]).min(frame.viewport[i]));
    let finish = event.key == Key::Enter && cursor.start.is_some();
    if event.key == Key::Escape && cursor.start.take().is_some() {
        e.cancel_drag();
        return true;
    }
    if event.key == Key::Enter {
        if tx.key_repeat() {
            return true;
        }
        if !finish {
            let p = frame.unmap(cursor.at);
            let p = if e.tool == "crop" { frame.crop_point(p, e.source_size) } else { p };
            let op = match e.tool {
                "hand" => Operation::Pan(frame.clamp_pan(e.pan)),
                "words" => Operation::Words,
                _ => Operation::Draw,
            };
            cursor.start = Some(cursor.at);
            e.drag = Some(Gesture { op, guides: [None; 2], start: p, end: p, mark: Value::Null, path: vec![p] });
        }
    } else if !cursor.move_by_key(event, low, high) {
        return false;
    }
    tx.instant();
    if let Some(start) = cursor.start {
        let at = cursor.at;
        if finish {
            cursor.start = None;
        }
        let delta = std::array::from_fn(|i| at[i] - start[i]);
        advance(s, frame, frame.unmap(at), delta, finish.then_some([0.; 2]), false, tx);
    }
    true
}

fn oval([x, y, w, h]: [f32; 4], map: impl Fn(Point) -> Point) -> Vec<Point> {
    (0..=96)
        .map(|i| {
            let t = std::f32::consts::TAU * i as f32 / 96.;
            map([x + w * (1. + t.cos()) / 2., y + h * (1. + t.sin()) / 2.])
        })
        .collect()
}

fn stroke(mut shape: Shape, m: &Value, b: Bounds, f: Frame, k: Look) -> Shape {
    let rotation = Rotation::new(m, b);
    let map = |p| f.map(rotation.apply(p));
    let color = rune::hex(field(m, "color")).unwrap_or_else(|| {
        rune::hex(match kind(m) {
            "marker" => "#FFE600",
            "redact" | "cursor" => "#000000",
            _ => "#FF3B30",
        })
        .unwrap()
    });
    let width = (n(m, "width") * f.scale).max(1.5);
    let w = b.rect()[2];
    if m["points"].is_array() {
        let path = outline(kind(m), points(m).into_iter().map(map).collect());
        if path.len() > 1 {
            let opacity = if m["drawing"] == 2 {
                0.32
            } else if m["drawing"] == 3 || m["drawing"].is_null() {
                0.46
            } else {
                0.58
            };
            shape = shape.stroke(path, width, if kind(m) == "marker" { color.alpha(m["opacity"].as_f64().unwrap_or(opacity) as f32) } else { color })
        }
        return shape;
    }
    match kind(m) {
        "line" | "arrow" => {
            let path = shaft(m, b).into_iter().map(map).collect::<Vec<_>>();
            let [a, z] = [path[path.len() - 2], map(b.1)];
            shape = shape.stroke(path, width, color);
            if kind(m) == "arrow" {
                let angle = (z[1] - a[1]).atan2(z[0] - a[0]);
                let tip = |offset: f32| [z[0] - width * 5. * (angle + offset).cos(), z[1] - width * 5. * (angle + offset).sin()];
                shape = shape.fill([z, tip(0.43), tip(-0.43)], color);
            }
            shape
        }
        "triangle" | "polygon" | "star" => shape.stroke(polygon_outline(m, b).into_iter().map(map).collect::<Vec<_>>(), width, color),
        "ellipse" => shape.stroke(oval(b.rect(), map), width, color),
        "step" => {
            let [cx, cy] = map(b.center());
            let r = (w * f.scale * 0.5).max(4.);
            if anchored(m) {
                let end = map([n(&m["tip"], "x"), n(&m["tip"], "y")]);
                let half = 0.4 * r;
                let angle = (end[1] - cy).atan2(end[0] - cx);
                let (dx, dy) = (half * angle.sin(), half * angle.cos());
                shape = shape.fill([[cx - dx, cy + dy], end, [cx + dx, cy - dy]], color);
            }
            shape.rounded_rect([cx - r, cy - r, 2. * r, 2. * r], r, color)
        }
        "callout" if anchored(m) => {
            let end = map([n(&m["tip"], "x"), n(&m["tip"], "y")]);
            if w > 0. {
                let [a, b, c, d] = b.corners().map(map);
                shape = shape.fill([a, b, c, d], color.alpha(0.15)).stroke([a, b, c, d, a], 1.5, color);
            }
            shape.stroke([map(b.center()), end], 2., color).rounded_rect([end[0] - 3., end[1] - 3., 6., 6.], 3., color)
        }
        "redact" => shape.fill(b.corners().map(map), color),
        "rect" => {
            let [a, b, c, d] = b.corners().map(map);
            shape.stroke([a, b, c, d, a], width, color)
        }
        _ => {
            let [a, b, c, d] = b.corners().map(map);
            shape.fill([a, b, c, d], k.focus.alpha(0.08)).stroke([a, b, c, d, a], 1.5, k.focus)
        }
    }
}

fn enclosed(area: Bounds, b: Bounds, scale: f32) -> bool {
    let gap = 1.5 / scale;
    area.contains(b.0, gap) && area.contains(b.1, gap)
}

fn selection_box(shape: Shape, b: Bounds, f: Frame, k: Look) -> Shape {
    let [a, b, c, d] = b.corners().map(|p| f.map(p));
    let outline = [a, b, c, d, a];
    shape.stroke(outline, 2.5, Color::WHITE.alpha(0.85)).stroke(outline, 1., k.focus)
}

fn overlay(e: &Editor, f: Frame, k: Look) -> Shape {
    let mut shape = inspector::outlines(e, f, k);
    if e.text_picture().is_some() {
        return shape;
    }
    for item in &e.edits {
        if !item.mark.is_null() {
            shape = stroke(shape, &item.mark, f.bounds(e, &item.mark), f, k);
        }
    }
    if e.tool == "words" {
        for (index, item) in e.words.iter().enumerate() {
            let b = item.area;
            let r = Bounds(f.map(b.0), f.map(b.1));
            shape = shape.rect(r.rect(), k.focus.alpha(if e.picked.binary_search(&index).is_ok() { 0.42 } else { 0.09 }));
        }
    }
    if e.editing_marks() {
        for m in e.marks().iter().filter(|m| kind(m) == "cut" && m["hidden"] != true) {
            if field(m, "id") == e.selected && e.drag.is_some() {
                continue;
            }
            let b = f.bounds(e, m);
            shape = shape.rect(Bounds(f.map(b.0), f.map(b.1)).rect(), k.danger.alpha(0.24));
        }
    }
    if let Some(g) = &e.drag && matches!(g.op, Operation::Draw) && e.tool == "crop" {
        let outline = if e.lasso() {
            outline("polygon", g.path.iter().map(|p| f.map(*p)).collect())
        } else if e.crop_shape == "ellipse" {
            oval(Bounds(g.start, g.end).rect(), |p| f.map(p))
        } else {
            let [a, b, c, d] = Bounds(g.start, g.end).corners().map(|p| f.map(p));
            vec![a, b, c, d, a]
        };
        if outline.len() > 1 {
            shape = shape.stroke(outline.clone(), 3.5, Color::BLACK.alpha(0.65)).stroke(outline, 1.5, k.focus);
        }
        return shape;
    }
    if let Some(g) = &e.drag && matches!(g.op, Operation::Draw) && e.tracing() {
        let path = outline(e.tool, g.path.iter().map(|p| f.map(*p)).collect());
        let color = rune::hex(&e.color).unwrap_or(k.focus);
        return if path.len() < 2 {
            shape
        } else {
            shape.stroke(path, (e.width * f.scale).max(1.5), if e.tool == "marker" { color.alpha(0.46) } else { color })
        };
    }
    let live = e.drag.as_ref().map(|g| &g.mark).filter(|m| !m.is_null()).or(e.pending_mark.as_ref()).or_else(|| e.input.as_ref()?.draft.as_ref());
    let live = live.map(|m| {
        let mut b = f.bounds(e, m);
        if let Some(Operation::Resize(start, 0..=3, _)) = e.drag.as_ref().map(|g| &g.op) {
            if kind(m) == "text" {
                b.1 = [b.0[0] + n(m, "w"), b.0[1] + b.rect()[3] * n(m, "size") / n(start, "size").max(1.)];
            } else if kind(m) == "callout" {
                b = bounds(m);
            }
        }
        (m, b)
    });
    if let Some((m, b)) = live {
        shape = stroke(shape, m, b, f, k)
    }
    if let Some(g) = &e.drag {
        for (axis, pos) in g.guides.iter().enumerate() {
            if let Some(p) = pos {
                let mut a = f.crop.0;
                let mut b = f.crop.1;
                a[axis] = *p;
                b[axis] = *p;
                shape = shape.stroke([f.map(a), f.map(b)], 1., k.focus);
            }
        }
    }
    if e.drag.as_ref().is_some_and(|g| matches!(g.op, Operation::Draw)) {
        return shape;
    }
    if let Some(g) = &e.drag
        && let Operation::Marquee { items, extend } = &g.op
    {
        let area = Bounds(g.start, g.end);
        for (id, b) in items {
            if *extend && e.includes(id) || enclosed(area, *b, f.scale) {
                shape = selection_box(shape, *b, f, k);
            }
        }
        let r = Bounds(f.map(g.start), f.map(g.end));
        return selection_box(shape.rect(r.rect(), k.focus.alpha(0.10)), area, f, k);
    }
    if e.multiple() {
        let drag = e.drag.as_ref().filter(|g| matches!(g.op, Operation::Group { .. }));
        let delta: Point = drag.map_or([0., 0.], |g| std::array::from_fn(|i| g.end[i] - g.start[i]));
        let translate = |q: Point| std::array::from_fn(|i| q[i] + delta[i]);
        for m in e.members() {
            let b = f.bounds(e, m);
            if drag.is_some() && e.others.len() < 32 {
                shape = stroke(shape, &shift(m, delta, false), Bounds(translate(b.0), translate(b.1)), f, k);
            }
            let b = selection_bounds(m, b);
            shape = selection_box(shape, Bounds(translate(b.0), translate(b.1)), f, k);
        }
        return shape;
    }
    let selected = live.or_else(|| e.current().map(|m| (m, f.bounds(e, m))));
    if let Some((m, b)) = selected.filter(|(m, _)| m["hidden"] != true && m["locked"] != true) {
        let handles = targets(m, f, b);
        let [_, _, w, h] = b.rect();
        if let [a, b, c, d, ..] = handles.as_slice()
            && w.min(h) * f.scale < 20.
        {
            let outline = [*a, *b, *c, *d, *a];
            shape = shape.stroke(outline, 2.5, Color::WHITE).stroke(outline, 1., k.focus);
        } else if !matches!(kind(m), "line" | "arrow" | "rect") {
            let rotation = Rotation::new(m, b);
            let [a, b, c, d] = b.corners().map(|p| f.map(rotation.apply(p)));
            shape = shape.stroke([a, b, c, d, a], 2.5, Color::WHITE).stroke([a, b, c, d, a], 1., k.focus);
        }
        for [x, y] in handles {
            shape = shape.rounded_rect([x - 4., y - 4., 8., 8.], 2., k.focus).rounded_rect([x - 2.5, y - 2.5, 5., 5.], 1., Color::WHITE);
        }
    }
    shape
}

pub fn view(e: &Editor, k: Look, w: f32, h: f32) -> El {
    let frame = Frame::new(e, w, h);
    let mut mat = el().key("canvas").role("image").label(format!("{} canvas", e.name)).size(w, h).fill(k.mat).clip_rounded(6.);
    let [iw, ih] = e.oriented();
    let [left, top] = frame.offset;
    let [width, height] = frame.size;
    let mut picture = el()
        .picture(&e.id)
        .label(format!("[{iw},{ih},{left},{top},{width},{height}]"))
        .instant_changes()
        .absolute(frame.offset[0], frame.offset[1])
        .size(frame.size[0], frame.size[1])
        .a11y_hidden();
    if let Some(image) = e.displayed() {
        picture = picture.pixels_tile(ui::transparency(), [16.; 2]).pixels_tint(k.ink.alpha(0.08));
        for (i, &(offset, ref tile)) in image.tiles.iter().enumerate() {
            let (tw, th) = tile.size();
            let (tw, th) = (tw as f32 * frame.scale, th as f32 * frame.scale);
            let half = [tw / 2., th / 2.];
            let center = frame.map(std::array::from_fn(|i| frame.origin[i] + offset[i] + half[i] / frame.scale));
            let [rx, ry] = if e.turns.is_multiple_of(2) { half } else { [half[1], half[0]] };
            if center[0] - rx < w && center[1] - ry < h && center[0] + rx > 0. && center[1] + ry > 0. {
                picture = picture.child(
                    el().key(format!("render-{i}"))
                        .absolute(center[0] - frame.offset[0] - tw / 2., center[1] - frame.offset[1] - th / 2.)
                        .rotate(e.turns as f32 * std::f32::consts::FRAC_PI_2)
                        .size(tw, th)
                        .pixels(tile)
                        .a11y_hidden(),
                );
            }
        }
        mat = mat
            .child(
                el().absolute(frame.offset[0] - 1., frame.offset[1] - 1.)
                    .size(frame.size[0] + 2., frame.size[1] + 2.)
                    .border(1., k.ink.alpha(0.28))
                    .a11y_hidden()
                    .inert(),
            )
            .child(picture)
            .child(canvas(overlay(e, frame, k)).absolute(0., 0.).size(w, h).a11y_hidden())
            .pointer_buttons([rune::PointerButton::Middle])
            .on_drag(move |s: &mut Window, d, tx| gesture(s, d, tx, frame, k.reduced))
            .on_pointer_move_local(|s: &mut Window, p, tx| {
                s.editor.pointer = Some(([p.w, p.h], [p.x, p.y]));
                tx.live_only()
            })
            .on_hover_change(|s: &mut Window, over, tx| {
                if !over {
                    s.editor.pointer = None
                }
                tx.live_only()
            })
            .on_magnify(move |s: &mut Window, m, tx| !m.cancelled && magnify(&mut s.editor, [w, h], [m.x, m.y], 1. + m.delta, tx))
            .on_wheel(move |s: &mut Window, wheel, tx| {
                if wheel.cancelled || s.editor.drag.is_some() || (k.reduced && wheel.momentum) {
                    return false;
                }
                if wheel.mods.cmd || wheel.mods.ctrl || !wheel.precise {
                    return magnify(&mut s.editor, [w, h], [wheel.x, wheel.y], (wheel.dy / 200.).exp(), tx);
                }
                tx.instant();
                let e = &mut s.editor;
                e.coast = None;
                let [x, y] = frame.clamp_pan(e.pan);
                e.pan = frame.clamp_pan([x + wheel.dx, y + wheel.dy]);
                true
            });
        if e.tool != "select" {
            mat = ui::KeyCursor::view(mat, k, e.cursor, |at| frame.unmap(at), move |s, event, tx| key(s, frame, event, tx)).on_focus_change(
                move |s: &mut Window, on, _| {
                    let e = &mut s.editor;
                    if on {
                        e.cursor = Some(ui::KeyCursor::center(frame.viewport));
                    } else if e.cursor.take().is_some() {
                        e.cancel_drag();
                    }
                },
            );
        }
    } else if let Some(poster) = &e.poster {
        mat = mat.child(picture.pixels_fit(poster.pixels(), rune::SurfaceFit::Fit));
    }
    mat
}
