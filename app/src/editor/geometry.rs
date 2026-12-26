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
        let mut min = [f32::INFINITY; 2];
        let mut max = [f32::NEG_INFINITY; 2];
        for p in points(m) {
            for i in 0..2 {
                min[i] = min[i].min(p[i]);
                max[i] = max[i].max(p[i])
            }
        }
        return Bounds(min, max);
    }
    match kind(m) {
        "line" | "arrow" => Bounds([x, y], [n(m, "x2"), n(m, "y2")]),
        "step" => Bounds([x - size / 2., y - size / 2.], [x + size / 2., y + size / 2.]),
        "emoji" => Bounds([x, y], [x + size, y + size]),
        "cursor" => Bounds([x, y], [x + size * 0.7, y + size]),
        "text" | "callout" => {
            let width = if w > 0. { w } else { size * 0.58 * field(m, "text").chars().count() as f32 };
            let rows = (size * 0.54 * field(m, "text").chars().count() as f32 / width.max(1.)).ceil().max(1.);
            Bounds([x, y], [x + width, y + h.max(size * 1.25 * rows)])
        }
        _ => Bounds([x, y], [x + w, y + h]),
    }
}

pub fn handles(m: &Value, f: Frame) -> Vec<Point> {
    let b = f.bounds(m);
    match kind(m) {
        "line" | "arrow" => vec![b.0, b.1],
        "step" | "cursor" | "emoji" => vec![b.1],
        "cut" => {
            let [x, y, w, h] = b.rect();
            if m["x"].is_number() { vec![[x, y + h / 2.], [x + w, y + h / 2.]] } else { vec![[x + w / 2., y], [x + w / 2., y + h]] }
        }
        "callout" => [b.corners().to_vec(), vec![[n(&m["tip"], "x"), n(&m["tip"], "y")]]].concat(),
        "magnify" => [b.corners().to_vec(), vec![[n(&m["to"], "x"), n(&m["to"], "y")]]].concat(),
        _ => b.corners().to_vec(),
    }
}

fn distance(p: Point, a: Point, b: Point) -> f32 {
    let [x, y] = [p[0] - a[0], p[1] - a[1]];
    let [u, v] = [b[0] - a[0], b[1] - a[1]];
    let t = ((x * u + y * v) / (u * u + v * v).max(0.01)).clamp(0., 1.);
    (x - t * u).hypot(y - t * v)
}

pub fn hit(m: &Value, p: Point, margin: f32, f: Frame) -> bool {
    if m["hidden"] == true || m["locked"] == true {
        return false;
    }
    let b = f.bounds(m);
    let threshold = margin + n(m, "width") / 2.;
    if m["points"].is_array() {
        return points(m).windows(2).any(|pair| distance(p, pair[0], pair[1]) < threshold);
    }
    if matches!(kind(m), "line" | "arrow") {
        return distance(p, b.0, b.1) < threshold;
    }
    b.contains(p, margin)
}

pub fn strip(columns: bool, a: Point, b: Point) -> Value {
    let i = usize::from(!columns);
    let (a, b) = (a[i].round().max(0.), b[i].round().max(0.));
    let (start, length) = (a.min(b) as u32, (b - a).abs().max(1.) as u32);
    if columns { json!({"x":start,"w":length}) } else { json!({"y":start,"h":length}) }
}

pub fn resize(m: &Value, index: usize, p: Point) -> Value {
    let [x, y] = p;
    let b = bounds(m);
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
        return json!({"points":path});
    }
    let mut patch = new.patch();
    if kind(m) == "text" {
        let scale = (new.rect()[3] / b.rect()[3].max(1.)).clamp(0.1, 20.);
        patch.as_object_mut().unwrap().remove("h");
        patch["size"] = json!((n(m, "size") * scale).max(4.));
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
    pub scale: f32,
    pub offset: Point,
    pub origin: Point,
    pub size: Point,
    pub viewport: Point,
    pub crop: Bounds,
}
impl Frame {
    pub fn new(e: &Editor, w: f32, h: f32) -> Self {
        let scale = ((w - 32.) / e.size()[0]).min((h - 32.) / e.size()[1]).max(0.00001) * e.zoom;
        let crop = &e.doc["crop"];
        let pad = if e.doc["backdrop"].is_object() { e.doc["backdrop"]["pad"].as_f64().unwrap_or(64.) as f32 } else { 0. };
        let size = [e.size()[0] * scale, e.size()[1] * scale];
        let offset = [(w - size[0]) / 2. + e.pan[0], (h - size[1]) / 2. + e.pan[1]];
        let crop = Bounds([n(crop, "x"), n(crop, "y")], [n(crop, "x") + e.size()[0] - pad * 2., n(crop, "y") + e.size()[1] - pad * 2.]);
        Self { scale, size, offset, viewport: [w, h], crop, origin: [crop.0[0] - pad, crop.0[1] - pad] }
    }
    pub fn clamp_pan(self, pan: Point) -> Point {
        std::array::from_fn(|i| {
            let limit = ((self.size[i] - self.viewport[i]) / 2. + 16.).max(0.);
            pan[i].clamp(-limit, limit)
        })
    }
    pub fn bounds(self, m: &Value) -> Bounds {
        let mut b = bounds(m);
        if kind(m) == "cut" {
            let across = usize::from(m["x"].is_number());
            b.0[across] = self.crop.0[across];
            b.1[across] = self.crop.1[across];
        }
        b
    }
    pub fn map(self, p: Point) -> Point {
        [self.offset[0] + (p[0] - self.origin[0]) * self.scale, self.offset[1] + (p[1] - self.origin[1]) * self.scale]
    }
    pub fn unmap(self, p: Point) -> Point {
        std::array::from_fn(|i| self.origin[i] + (p[i] - self.offset[i]).clamp(0., self.size[i]) / self.scale)
    }
}
