use super::*;
use rune::{Color, Drag, Phase, Shape, canvas, el};

pub enum Operation {
    Draw,
    Move(Value),
    Resize(Value, usize),
    Pan(Point),
    Words,
}
pub struct Gesture {
    op: Operation,
    start: Point,
    end: Point,
    mark: Value,
    path: Vec<Point>,
}

fn mark(e: &Editor, g: &Gesture) -> Value {
    let [x, y] = g.start;
    let [x2, y2] = g.end;
    let mut m = match e.tool {
        "line" | "arrow" => json!({"x":x,"y":y,"x2":x2,"y2":y2}),
        "pen" | "marker" => json!({"points":g.path}),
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
        "cursor" | "step" => json!({"x":x,"y":y}),
        "text" => {
            let mut v = json!({"x":x.min(x2),"y":y.min(y2)});
            if (x - x2).abs() > 12. {
                v["w"] = json!((x - x2).abs())
            }
            v
        }
        "callout" => {
            let mut v = Bounds(g.start, g.end).patch();
            v["tip"] = json!({"x":x2,"y":y.max(y2)+32.});
            v
        }
        "magnify" => {
            let mut v = Bounds(g.start, g.end).patch();
            v["to"] = json!({"x":x2+48.,"y":y2});
            v
        }
        _ => Bounds(g.start, g.end).patch(),
    };
    m["kind"] = json!(e.tool);
    m["color"] = json!(e.color);
    if matches!(e.tool, "line" | "arrow" | "pen" | "marker" | "rect" | "ellipse") {
        m["width"] = json!(e.width)
    }
    m
}

fn start(e: &mut Editor, p: Point, d: &Drag, frame: Frame, tx: &mut Tx) -> Option<Operation> {
    tx.blur();
    e.input = None;
    match e.tool {
        "select" => {
            if let Some(m) = e.current().filter(|m| m["locked"] != true && m["hidden"] != true)
                && let Some(i) = handles(m, frame).iter().position(|q| (p[0] - q[0]).hypot(p[1] - q[1]) * frame.scale < 8.)
            {
                return Some(Operation::Resize(m.clone(), i));
            }
            let found = e.marks().iter().rev().find(|m| hit(m, p, 5. / frame.scale, frame)).cloned();
            e.selected = found.as_ref().map(|m| field(m, "id").to_owned()).unwrap_or_default();
            if let Some(m) = found {
                if d.clicks >= 2 && matches!(kind(&m), "emoji" | "text" | "callout") {
                    e.edit_field("text", None, field(&m, "text"), tx);
                    return None;
                }
                Some(Operation::Move(m))
            } else if e.zoom > 1. {
                Some(Operation::Pan(e.pan))
            } else {
                None
            }
        }
        "words" => Some(Operation::Words),
        "hand" => Some(Operation::Pan(e.pan)),
        _ => Some(Operation::Draw),
    }
}

fn gesture(s: &mut Window, d: &mut Drag, tx: &mut Tx, frame: Frame) {
    tx.instant();
    let e = &mut s.editor;
    if e.before_effects.is_some() && !e.editing_marks() && e.tool == "select" {
        return;
    }
    let p = frame.unmap([d.x, d.y]);
    if d.phase == Phase::Down {
        if e.tool != "hand"
            && e.zoom <= 1.
            && !Bounds(frame.offset, [frame.offset[0] + frame.size[0], frame.offset[1] + frame.size[1]]).contains([d.x, d.y], 6.)
        {
            return;
        }
        let Some(op) = start(e, p, d, frame, tx) else { return };
        e.drag = Some(Gesture { op, start: p, end: p, mark: Value::Null, path: vec![p] });
    }
    let Some(mut g) = e.drag.take() else { return };
    if d.cancelled() {
        return;
    }
    g.end = p;
    let mut delta = [p[0] - g.start[0], p[1] - g.start[1]];
    if matches!(&g.op,Operation::Move(m) if kind(m)=="cut") {
        delta = delta.map(f32::round)
    }
    let moved = d.dx.hypot(d.dy) > 2.;
    g.mark = match &g.op {
        Operation::Move(m) => shift(m, delta),
        Operation::Resize(m, i) => preview(m, resize(m, *i, p)),
        Operation::Draw => {
            if matches!(e.tool, "pen" | "marker") && g.path.last() != Some(&p) {
                g.path.push(p)
            }
            mark(e, &g)
        }
        Operation::Pan(pan) => {
            e.pan = std::array::from_fn(|i| {
                let bound = ((frame.size[i] - frame.viewport[i]) / 2. + 16.).max(0.);
                (pan[i] + [d.dx, d.dy][i]).clamp(-bound, bound)
            });
            Value::Null
        }
        Operation::Words => {
            let area = Bounds(g.start, p);
            e.picked = e
                .words
                .iter()
                .enumerate()
                .filter_map(|(i, word)| {
                    let [x, y, w, h] = bounds(word).rect();
                    (if moved { area.contains([x + w / 2., y + h / 2.], 0.) } else { bounds(word).contains(p, 2.) }).then_some(i)
                })
                .collect();
            Value::Null
        }
    };
    if d.phase != Phase::Up {
        e.drag = Some(g);
        return;
    }
    let action = match g.op {
        Operation::Move(_) if moved => json!({"ask":"edit.move","mark_id":e.selected,"dx":delta[0],"dy":delta[1]}),
        Operation::Resize(m, i) if moved => json!({"ask":"edit.set","mark_id":e.selected,"mark":resize(&m,i,p)}),
        Operation::Draw => {
            if !moved && !matches!(e.tool, "emoji" | "step" | "cursor" | "text" | "callout") {
                return;
            }
            match e.tool {
                "crop" => json!({"ask":"edit.crop","crop":Bounds(g.start,p).patch()}),
                "emoji" | "image" | "text" | "callout" => {
                    if !moved && e.tool == "callout" {
                        g.mark["w"] = json!(220);
                        g.mark["h"] = json!(80);
                        g.mark["tip"] = json!({"x":p[0]+160.,"y":p[1]+120.})
                    }
                    e.edit_field(if e.tool == "image" { "path" } else { "text" }, Some(g.mark), "", tx);
                    return;
                }
                _ => json!({"ask":"edit.add","mark":g.mark}),
            }
        }
        _ => return,
    };
    s.edit(action)
}

fn outline(shape: Shape, b: Bounds, w: f32, c: Color) -> Shape {
    let [a, u, v, d] = b.corners();
    shape.stroke([a, u, v, d, a], w, c)
}
fn stroke(mut shape: Shape, m: &Value, f: Frame, k: Look) -> Shape {
    let b = f.bounds(m);
    let b = Bounds(f.map(b.0), f.map(b.1));
    let color = rune::hex(field(m, "color")).unwrap_or(k.focus);
    let width = (n(m, "width") * f.scale).max(1.5);
    let [x, y, w, h] = b.rect();
    if m["points"].is_array() {
        let path = points(m).into_iter().map(|p| f.map(p)).collect::<Vec<_>>();
        if path.len() > 1 {
            shape = shape.stroke(path, width, if kind(m) == "marker" { color.alpha(0.48) } else { color })
        }
        return shape;
    }
    match kind(m) {
        "line" | "arrow" => {
            let [a, z] = [b.0, b.1];
            shape = shape.stroke([a, z], width, color);
            if kind(m) == "arrow" {
                let angle = (z[1] - a[1]).atan2(z[0] - a[0]);
                let tip = |offset: f32| [z[0] - width * 5. * (angle + offset).cos(), z[1] - width * 5. * (angle + offset).sin()];
                shape = shape.fill([z, tip(0.43), tip(-0.43)], color);
            }
            shape
        }
        "ellipse" => shape.stroke(
            (0..=64)
                .map(|i| {
                    let t = std::f32::consts::TAU * i as f32 / 64.;
                    [x + w * (1. + t.cos()) / 2., y + h * (1. + t.sin()) / 2.]
                })
                .collect::<Vec<_>>(),
            width,
            color,
        ),
        "redact" => shape.rect(b.rect(), color),
        "rect" => outline(shape, b, width, color),
        _ => outline(shape.rect(b.rect(), k.focus.alpha(0.08)), b, 1.5, k.focus),
    }
}

fn overlay(e: &Editor, f: Frame, k: Look) -> Shape {
    let mut shape = Shape::new();
    if e.tool == "words" {
        for (index, item) in e.words.iter().enumerate() {
            let b = bounds(item);
            let r = Bounds(f.map(b.0), f.map(b.1));
            shape = shape.rect(r.rect(), k.focus.alpha(if e.picked.contains(&index) { 0.42 } else { 0.09 }));
        }
    }
    if e.editing_marks() {
        for m in e.marks().iter().filter(|m| kind(m) == "cut" && m["hidden"] != true) {
            if field(m, "id") == e.selected && e.drag.is_some() {
                continue;
            }
            let b = f.bounds(m);
            shape = shape.rect(Bounds(f.map(b.0), f.map(b.1)).rect(), k.danger.alpha(0.24));
        }
    }
    let live = e.drag.as_ref().map(|g| &g.mark).filter(|m| !m.is_null()).or_else(|| e.input.as_ref()?.draft.as_ref());
    if let Some(m) = live {
        shape = stroke(shape, m, f, k)
    }
    if let Some(m) = live.or_else(|| e.current()).filter(|m| m["hidden"] != true && m["locked"] != true) {
        let b = f.bounds(m);
        if !matches!(kind(m), "line" | "arrow") {
            let rect = Bounds(f.map(b.0), f.map(b.1));
            shape = outline(outline(shape, rect, 2.5, Color::WHITE), rect, 1., k.focus);
        }
        for point in handles(m, f) {
            let [x, y] = f.map(point);
            shape = shape.rounded_rect([x - 4., y - 4., 8., 8.], 2., k.focus).rounded_rect([x - 2.5, y - 2.5, 5., 5.], 1., Color::WHITE);
        }
    }
    shape
}

pub fn view(e: &Editor, k: Look, w: f32, h: f32) -> El {
    let frame = Frame::new(e, w, h);
    let mut mat = el().key("canvas").role("image").label(format!("{} canvas", e.name)).size(w, h).fill(k.mat).clip_rounded(4.);
    if let Some(image) = e.displayed() {
        for (i, &(offset, ref tile)) in image.tiles.iter().enumerate() {
            let [x, y] = std::array::from_fn(|axis| frame.offset[axis] + offset[axis] * frame.scale);
            let (tw, th) = tile.size();
            let (tw, th) = (tw as f32 * frame.scale, th as f32 * frame.scale);
            if x < w && y < h && x + tw > 0. && y + th > 0. {
                mat = mat.child(el().key(format!("render-{i}")).absolute(x, y).size(tw, th).pixels(tile).a11y_hidden());
            }
        }
        mat = mat
            .child(canvas(overlay(e, frame, k)).absolute(0., 0.).size(w, h).a11y_hidden())
            .on_drag(move |s: &mut Window, d, tx| gesture(s, d, tx, frame));
    }
    mat
}
