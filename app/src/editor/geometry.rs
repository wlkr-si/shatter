use super::*;

pub type Point = [f32; 2];

#[derive(Clone, Copy)]
pub struct Bounds(pub Point, pub Point);
impl Bounds {
    pub fn ordered(self) -> Self {
        let Self([x, y], [u, v]) = self;
        Self([x.min(u), y.min(v)], [x.max(u), y.max(v)])
    }
    pub fn rect(self) -> [f32; 4] {
        let Self([x, y], [u, v]) = self.ordered();
        [x, y, u - x, v - y]
    }
    pub fn corners(self) -> [Point; 4] {
        let Self([x, y], [u, v]) = self;
        [[x, y], [u, y], [u, v], [x, v]]
    }
    pub fn enclosing(points: impl IntoIterator<Item = Point>) -> Self {
        points.into_iter().fold(Self([f32::INFINITY; 2], [f32::NEG_INFINITY; 2]), |Self(a, b), p| {
            Self(std::array::from_fn(|i| a[i].min(p[i])), std::array::from_fn(|i| b[i].max(p[i])))
        })
    }
    pub fn center(self) -> Point {
        std::array::from_fn(|i| (self.0[i] + self.1[i]) / 2.)
    }
    pub fn contains(self, [x, y]: Point, gap: f32) -> bool {
        let [l, t, w, h] = self.rect();
        x >= l - gap && x <= l + w + gap && y >= t - gap && y <= t + h + gap
    }
    pub fn patch(self) -> Value {
        let [x, y, w, h] = self.rect();
        json!({"x":x,"y":y,"w":w.max(1.),"h":h.max(1.)})
    }
}

pub fn n(v: &Value, key: &str) -> f32 {
    v[key].as_f64().unwrap_or_default() as f32
}
pub fn kind(v: &Value) -> &str {
    field(v, "kind")
}
pub fn points(v: &Value) -> Vec<Point> {
    v["points"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|p| [p[0].as_f64().unwrap_or_default() as f32, p[1].as_f64().unwrap_or_default() as f32])
        .collect()
}
pub fn bounds(m: &Value) -> Bounds {
    let (x, y, w, h, size) = (n(m, "x"), n(m, "y"), n(m, "w"), n(m, "h"), n(m, "size"));
    if m["points"].is_array() {
        return Bounds::enclosing(points(m));
    }
    match kind(m) {
        "line" | "arrow" => Bounds([x, y], [n(m, "x2"), n(m, "y2")]),
        "step" => Bounds([x - size / 2., y - size / 2.], [x + size / 2., y + size / 2.]),
        "emoji" => Bounds([x, y], [x + size, y + size]),
        "cursor" => Bounds([x, y], [x + size * 0.7, y + size]),
        _ => Bounds([x, y], [x + w, y + h]),
    }
}

pub struct Rotation {
    center: Point,
    sin: f32,
    cos: f32,
}
impl Rotation {
    pub fn new(m: &Value, b: Bounds) -> Self {
        let center = match kind(m) {
            _ if m["points"].is_array() => b.center(),
            "cut" | "line" | "arrow" | "emoji" | "pen" | "marker" => b.center(),
            "magnify" => [n(&m["to"], "x"), n(&m["to"], "y")],
            _ => [n(m, "x") + n(m, "w") / 2., n(m, "y") + n(m, "h") / 2.],
        };
        let (sin, cos) = if kind(m) == "cut" { (0., 1.) } else { n(m, "rotate").to_radians().sin_cos() };
        Self { center, sin, cos }
    }
    pub fn apply(&self, p: Point) -> Point {
        self.turn(p, self.sin)
    }
    pub fn inverse(&self, p: Point) -> Point {
        self.turn(p, -self.sin)
    }
    fn turn(&self, [x, y]: Point, sin: f32) -> Point {
        if sin == 0. && self.cos == 1. {
            return [x, y];
        }
        let [cx, cy] = self.center;
        let (x, y) = (x - cx, y - cy);
        [cx + x * self.cos - y * sin, cy + x * sin + y * self.cos]
    }
    fn bounds(&self, m: &Value, b: Bounds) -> Bounds {
        if self.sin == 0. && self.cos == 1. {
            return b.ordered();
        }
        if kind(m) == "ellipse" {
            let [_, _, w, h] = b.rect();
            let [x, y] = b.center();
            let rx = (w * self.cos).hypot(h * self.sin) / 2.;
            let ry = (w * self.sin).hypot(h * self.cos) / 2.;
            return Bounds([x - rx, y - ry], [x + rx, y + ry]);
        }
        if m["points"].is_array() {
            return Bounds::enclosing(points(m).into_iter().map(|p| self.apply(p)));
        }
        if matches!(kind(m), "line" | "arrow") {
            return Bounds(self.apply(b.0), self.apply(b.1)).ordered();
        }
        Bounds::enclosing(b.corners().map(|p| self.apply(p)))
    }
}

fn midpoint(m: &Value, b: Bounds) -> Point {
    if m["bend"].is_object() { [n(&m["bend"], "x"), n(&m["bend"], "y")] } else { b.center() }
}

pub fn shaft(m: &Value, b: Bounds) -> Vec<Point> {
    if !m["bend"].is_object() {
        return vec![b.0, b.1];
    }
    let mid = midpoint(m, b);
    (0..=40)
        .map(|i| {
            let t = i as f32 / 40.;
            std::array::from_fn(|axis| b.0[axis] * (1. - t) + b.1[axis] * t + 4. * t * (1. - t) * (mid[axis] - b.center()[axis]))
        })
        .collect()
}

pub fn handles(m: &Value, b: Bounds) -> Vec<Point> {
    let points = match kind(m) {
        "line" | "arrow" => vec![b.0, b.1, midpoint(m, b)],
        "step" | "cursor" | "emoji" => vec![b.1],
        "cut" => {
            let [x, y, w, h] = b.rect();
            if m["x"].is_number() { vec![[x, y + h / 2.], [x + w, y + h / 2.]] } else { vec![[x + w / 2., y], [x + w / 2., y + h]] }
        }
        "callout" if m["tip"].is_object() && m["tail"] != false => [b.corners().to_vec(), vec![[n(&m["tip"], "x"), n(&m["tip"], "y")]]].concat(),
        "magnify" => [b.corners().to_vec(), vec![[n(&m["to"], "x"), n(&m["to"], "y")]]].concat(),
        _ => b.corners().to_vec(),
    };
    let rotation = Rotation::new(m, b);
    points.into_iter().map(|p| rotation.apply(p)).collect()
}

fn distance(p: Point, a: Point, b: Point) -> f32 {
    let [x, y] = [p[0] - a[0], p[1] - a[1]];
    let [u, v] = [b[0] - a[0], b[1] - a[1]];
    let t = ((x * u + y * v) / (u * u + v * v).max(0.01)).clamp(0., 1.);
    (x - t * u).hypot(y - t * v)
}

pub fn outline(tool: &str, mut path: Vec<Point>) -> Vec<Point> {
    if path.len() < 3 {
        return path;
    }
    if tool == "polygon" {
        path.push(path[0]);
    } else if tool == "freeform" {
        let midpoint = |a: Point, b: Point| Bounds(a, b).center();
        let mut start = midpoint(path[path.len() - 1], path[0]);
        let mut curve = vec![start];
        for (i, &control) in path.iter().enumerate() {
            let end = midpoint(control, path[(i + 1) % path.len()]);
            let steps = ((distance(control, start, end) * 2.).sqrt().ceil() as usize).clamp(1, 32);
            for j in 1..=steps {
                let t = j as f32 / steps as f32;
                curve.push(std::array::from_fn(|a| (1. - t).powi(2) * start[a] + 2. * (1. - t) * t * control[a] + t * t * end[a]));
            }
            start = end;
        }
        return curve;
    }
    path
}

pub fn hit(m: &Value, p: Point, margin: f32, b: Bounds) -> bool {
    if m["hidden"] == true || m["locked"] == true {
        return false;
    }
    let rotation = Rotation::new(m, b);
    let p = rotation.inverse(p);
    if kind(m) == "magnify" {
        let zoom = m["zoom"].as_f64().unwrap_or(2.) as f32;
        let [x, y] = rotation.center;
        if (p[0] - x).abs() <= n(m, "w") * zoom / 2. + margin && (p[1] - y).abs() <= n(m, "h") * zoom / 2. + margin {
            return true;
        }
    }
    let threshold = margin + n(m, "width") / 2.;
    if m["points"].is_array() {
        if !b.contains(p, threshold) {
            return false;
        }
        let path = outline(kind(m), points(m));
        if path.windows(2).any(|edge| distance(p, edge[0], edge[1]) <= threshold) {
            return true;
        }
        return matches!(kind(m), "freeform" | "polygon")
            && m["fill"].as_str().is_some_and(|v| v.len() != 9 || !v.ends_with("00"))
            && path.windows(2).fold(false, |inside, edge| {
                let [a, b] = [edge[0], edge[1]];
                inside ^ ((a[1] > p[1]) != (b[1] > p[1]) && p[0] < a[0] + (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]))
            });
    }
    if matches!(kind(m), "line" | "arrow") {
        return shaft(m, b).windows(2).any(|ab| distance(p, ab[0], ab[1]) < threshold);
    }
    b.contains(p, margin)
}

pub fn strip(columns: bool, a: Point, b: Point) -> Value {
    let i = usize::from(!columns);
    let (a, b) = (a[i].round().max(0.), b[i].round().max(0.));
    let (start, length) = (a.min(b) as u32, (b - a).abs().max(1.) as u32);
    if columns { json!({"x":start,"w":length}) } else { json!({"y":start,"h":length}) }
}

pub fn resize(m: &Value, b: Bounds, index: usize, p: Point) -> Value {
    let rotation = Rotation::new(m, b);
    if matches!(kind(m), "line" | "arrow") && index == 2 {
        let [x, y] = rotation.inverse(p);
        return json!({"bend":{"x":x,"y":y}});
    }
    if matches!(kind(m), "line" | "arrow") && n(m, "rotate") != 0. {
        let mut ends = [rotation.apply(b.0), rotation.apply(b.1)];
        ends[index] = p;
        let rotation = Rotation { center: Bounds(ends[0], ends[1]).center(), ..rotation };
        let [[x, y], [x2, y2]] = ends.map(|q| rotation.inverse(q));
        return json!({"x":x,"y":y,"x2":x2,"y2":y2});
    }
    let p = rotation.inverse(p);
    let [x, y] = p;
    if index == 4 {
        let key = if kind(m) == "callout" { "tip" } else { "to" };
        return json!({key:{"x":x,"y":y}});
    }
    match kind(m) {
        "line" | "arrow" => return if index == 0 { json!({"x":x,"y":y}) } else { json!({"x2":x,"y2":y}) },
        "step" => return json!({"size":(2.*(x-n(m,"x")).abs().max((y-n(m,"y")).abs())).max(4.)}),
        "cut" => return strip(m["x"].is_number(), if index == 0 { b.1 } else { b.0 }, p),
        "emoji" => return json!({"size":(x-b.0[0]).abs().max((y-b.0[1]).abs()).max(4.)}),
        "cursor" => return json!({"size":(y-b.0[1]).abs().max(4.)}),
        _ => {}
    }
    let from = b.corners()[(index + 2) % 4];
    let new = Bounds(from, p);
    if m["points"].is_array() {
        let old = b.corners()[index];
        let mut path = points(m);
        for q in &mut path {
            for i in 0..2 {
                if (old[i] - from[i]).abs() > 0.01 {
                    q[i] = from[i] + (q[i] - from[i]) * (p[i] - from[i]) / (old[i] - from[i]);
                }
            }
        }
        if n(m, "rotate") != 0. {
            let center = Bounds::enclosing(path.iter().copied()).center();
            let next = rotation.apply(center);
            for q in &mut path {
                for i in 0..2 {
                    q[i] += next[i] - center[i];
                }
            }
        }
        return json!({"points":path});
    }
    let mut patch = new.patch();
    if kind(m) == "text" {
        let scale = (new.rect()[3] / b.rect()[3].max(1.)).clamp(0.1, 20.);
        patch.as_object_mut().unwrap().remove("h");
        patch["size"] = json!((n(m, "size") * scale).max(4.));
    }
    if n(m, "rotate") != 0. && kind(m) != "magnify" {
        let next = Rotation::new(&preview(m, patch.clone()), new).center;
        let [cx, cy] = rotation.apply(next);
        patch["x"] = json!(n(&patch, "x") + cx - next[0]);
        patch["y"] = json!(n(&patch, "y") + cy - next[1]);
    }
    patch
}

pub fn preview(m: &Value, patch: Value) -> Value {
    let mut updated = m.clone();
    if let (Some(object), Some(changes)) = (updated.as_object_mut(), patch.as_object()) {
        object.extend(changes.clone());
    }
    updated
}

pub fn shift(m: &Value, [dx, dy]: Point) -> Value {
    let mut updated = m.clone();
    for item in ["x", "x2", "y", "y2"] {
        if m[item].is_number() {
            updated[item] = json!(n(m, item) + if item.starts_with('x') { dx } else { dy });
        }
    }
    for item in ["to", "tip", "bend"] {
        if m[item].is_object() {
            updated[item] = json!({"x":n(&m[item],"x")+dx,"y":n(&m[item],"y")+dy});
        }
    }
    if m["points"].is_array() {
        updated["points"] = json!(points(m).iter().map(|p| [p[0] + dx, p[1] + dy]).collect::<Vec<_>>());
    }
    updated
}

#[derive(Clone, Copy)]
pub struct Frame {
    turns: u8,
    pub scale: f32,
    pub offset: Point,
    pub origin: Point,
    pub size: Point,
    pub viewport: Point,
    pub crop: Bounds,
}
impl Editor {
    pub fn oriented(&self) -> Point {
        let [w, h] = self.size();
        if self.turns.is_multiple_of(2) { [w, h] } else { [h, w] }
    }
}
impl Frame {
    pub fn new(e: &Editor, w: f32, h: f32) -> Self {
        let zoom = e.zoom.unwrap_or_else(|| e.fit_zoom([w, h]));
        let scale = zoom / e.backing_scale;
        let crop = &e.doc["crop"];
        let backdrop = &e.doc["backdrop"];
        let pad = if e.tool != "words" && backdrop.is_object() && backdrop["kind"] != "smart" {
            backdrop["pad"].as_f64().unwrap_or(64.) as f32
        } else {
            0.
        };
        let size = e.oriented().map(|d| d * scale);
        let start = if e.tool == "words" {
            [0., 0.]
        } else if crop["x"].is_number() {
            [n(crop, "x").ceil(), n(crop, "y").ceil()]
        } else {
            let outset = &e.doc["outset"];
            [-n(outset, "left"), -n(outset, "top")]
        };
        let crop = Bounds(start, [start[0] + e.size()[0] - pad * 2., start[1] + e.size()[1] - pad * 2.]);
        let mut frame = Self { turns: e.turns, scale, size, offset: [0.; 2], viewport: [w, h], crop, origin: [crop.0[0] - pad, crop.0[1] - pad] };
        let pan = frame.clamp_pan(e.pan);
        frame.offset = std::array::from_fn(|i| {
            let start = (frame.viewport[i] - size[i]) / 2. + pan[i];
            if zoom.fract() == 0. {
                ((start + e.canvas_origin[i]) * e.backing_scale).round() / e.backing_scale - e.canvas_origin[i]
            } else {
                start
            }
        });
        frame
    }
    pub fn clamp_pan(self, pan: Point) -> Point {
        std::array::from_fn(|i| {
            let limit = ((self.size[i] - self.viewport[i]) / 2. + 16.).max(0.);
            pan[i].clamp(-limit, limit)
        })
    }
    pub fn crop_point(self, p: Point, source: Point) -> Point {
        std::array::from_fn(|i| {
            let low = self.crop.0[i].max(0.);
            p[i].clamp(low, self.crop.1[i].min(source[i]).max(low))
        })
    }
    pub fn bounds(self, e: &Editor, m: &Value) -> Bounds {
        let mut b = bounds(m);
        if matches!(kind(m), "text" | "callout") {
            let size = &e.label_sizes[field(m, "id")];
            if size.is_object() {
                b.1 = [b.0[0] + n(size, "w"), b.0[1] + n(size, "h")];
            }
        } else if kind(m) == "cut" {
            let across = usize::from(m["x"].is_number());
            b.0[across] = self.crop.0[across];
            b.1[across] = self.crop.1[across];
        }
        b
    }
    pub fn snap_bounds(self, e: &Editor, m: &Value) -> Bounds {
        let b = self.bounds(e, m);
        Rotation::new(m, b).bounds(m, b)
    }
    pub fn map(self, p: Point) -> Point {
        let [x, y] = std::array::from_fn(|i| (p[i] - self.origin[i]) * self.scale);
        let [w, h] = self.size;
        let q = match self.turns {
            1 => [w - y, x],
            2 => [w - x, h - y],
            3 => [y, h - x],
            _ => [x, y],
        };
        std::array::from_fn(|i| self.offset[i] + q[i])
    }
    pub fn unmap(self, p: Point) -> Point {
        self.pixel(std::array::from_fn(|i| (p[i] - self.offset[i]).clamp(0., self.size[i])))
    }
    pub fn unmap_handle(self, p: Point) -> Point {
        self.pixel(std::array::from_fn(|i| p[i] - self.offset[i]))
    }
    fn pixel(self, [x, y]: Point) -> Point {
        let [w, h] = self.size;
        let q = match self.turns {
            1 => [y, w - x],
            2 => [w - x, h - y],
            3 => [h - y, x],
            _ => [x, y],
        };
        let span = w.max(h).max(self.viewport[0]).max(self.viewport[1]) / self.scale;
        std::array::from_fn(|i| {
            let pixel = self.origin[i] + q[i] / self.scale;
            let tolerance = (4. * f32::EPSILON * (span + pixel.abs())).min(0.125);
            if (pixel - pixel.round()).abs() <= tolerance { pixel.round() } else { pixel }
        })
    }
}
