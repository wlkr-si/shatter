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
    pub(super) fn grow(self, by: f32) -> Self {
        let Self([x, y], [u, v]) = self.ordered();
        Self([x - by, y - by], [u + by, v + by])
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
            "cut" | "line" | "arrow" | "pen" | "marker" => b.center(),
            "emoji" => [n(m, "x") + n(m, "size") / 2., n(m, "y") + n(m, "size") / 2.],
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
            return self.oval_bounds(b);
        }
        if m["points"].is_array() {
            return Bounds::enclosing(points(m).into_iter().map(|p| self.apply(p)));
        }
        if matches!(kind(m), "line" | "arrow") {
            return Bounds(self.apply(b.0), self.apply(b.1)).ordered();
        }
        Bounds::enclosing(b.corners().map(|p| self.apply(p)))
    }
    fn oval_bounds(&self, b: Bounds) -> Bounds {
        let [_, _, w, h] = b.rect();
        let [x, y] = self.apply(b.center());
        let rx = (w * self.cos).hypot(h * self.sin) / 2.;
        let ry = (w * self.sin).hypot(h * self.cos) / 2.;
        Bounds([x - rx, y - ry], [x + rx, y + ry])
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
        "step" if anchored(m) => vec![b.1, [n(&m["tip"], "x"), n(&m["tip"], "y")]],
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
    } else if matches!(tool, "freeform" | "pen" | "marker") {
        let closed = tool == "freeform";
        let last = path[path.len() - 1];
        let mut start = if closed { Bounds(last, path[0]).center() } else { path[0] };
        let mut curve = Vec::with_capacity(path.len() + 1);
        curve.push(start);
        for i in if closed { 0..path.len() } else { 1..path.len() - 1 } {
            let control = path[i];
            let end = Bounds(control, path[(i + 1) % path.len()]).center();
            let steps = ((distance(control, start, end) * 2.).sqrt().ceil() as usize).clamp(1, 32);
            for j in 1..=steps {
                let t = j as f32 / steps as f32;
                curve.push(std::array::from_fn(|a| (1. - t).powi(2) * start[a] + 2. * (1. - t) * t * control[a] + t * t * end[a]));
            }
            start = end;
        }
        if !closed {
            curve.push(last);
        }
        return curve;
    }
    path
}

pub fn polygon_outline(m: &Value, b: Bounds) -> Vec<Point> {
    let star = kind(m) == "star";
    let sides = match kind(m) {
        "triangle" => 3,
        _ => m["sides"].as_u64().unwrap_or(if star { 5 } else { 6 }).clamp(3, 128),
    };
    let count = if star { 2 * sides } else { sides };
    let mut path = Vec::with_capacity(count as usize + 1);
    for i in 0..count {
        let (sin, cos) = (std::f32::consts::TAU * i as f32 / count as f32).sin_cos();
        let radius = if star && i % 2 == 1 { 0.46 } else { 1. };
        path.push([radius * sin, -radius * cos]);
    }
    let [left, top, width, height] = Bounds::enclosing(path.iter().copied()).rect();
    let [x, y, w, h] = b.rect();
    for p in &mut path {
        *p = [x + (p[0] - left) * w / width, y + (p[1] - top) * h / height];
    }
    path.push(path[0]);
    path
}

fn rounded_distance(b: Bounds, radius: f32, p: Point) -> f32 {
    let [_, _, w, h] = b.rect();
    let [x, y] = b.center();
    let dx = (p[0] - x).abs() - w / 2. + radius;
    let dy = (p[1] - y).abs() - h / 2. + radius;
    dx.max(0.).hypot(dy.max(0.)) + dx.max(dy).min(0.) - radius
}

fn oval_distance(b: Bounds, p: Point) -> f32 {
    let [_, _, w, h] = b.rect();
    let [cx, cy] = b.center();
    let (rx, ry) = (w * 0.5, h * 0.5);
    let (x, y) = ((p[0] - cx).abs(), (p[1] - cy).abs());
    if rx == ry {
        return x.hypot(y) - rx;
    }
    if rx == 0. || ry == 0. {
        return distance(p, b.0, b.1);
    }
    let (mut lo, mut hi) = (0., std::f32::consts::FRAC_PI_2);
    for _ in 0..20 {
        let angle = (lo + hi) * 0.5;
        let (sin, cos) = angle.sin_cos();
        if rx * x * sin - ry * y * cos < (rx * rx - ry * ry) * sin * cos {
            lo = angle;
        } else {
            hi = angle;
        }
    }
    let (sin, cos) = ((lo + hi) * 0.5).sin_cos();
    let d = (rx * cos - x).hypot(ry * sin - y);
    if (x / rx).hypot(y / ry) <= 1. { -d } else { d }
}

enum Surface<'a> {
    Rect(Bounds, f32),
    Oval(Bounds),
    Path(&'a [Point]),
}

impl Surface<'_> {
    fn bounds(&self, rotation: &Rotation) -> Bounds {
        match *self {
            Self::Rect(b, r) => Bounds::enclosing(b.grow(-r).corners().map(|q| rotation.apply(q))).grow(r),
            Self::Oval(b) => rotation.oval_bounds(b),
            Self::Path(path) => Bounds::enclosing(path.iter().map(|&p| rotation.apply(p))),
        }
    }

    fn covers(&self, p: Point, tolerance: f32, filled: bool) -> bool {
        let d = match *self {
            Self::Rect(b, r) => rounded_distance(b, r, p),
            Self::Oval(b) => oval_distance(b, p),
            Self::Path(path) => {
                let mut winding = 0;
                for pair in path.windows(2) {
                    let (a, b) = (pair[0], pair[1]);
                    if distance(p, a, b) <= tolerance {
                        return true;
                    }
                    if filled && (a[1] > p[1]) != (b[1] > p[1]) && p[0] < a[0] + (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) {
                        winding += if b[1] > a[1] { 1 } else { -1 };
                    }
                }
                return winding != 0;
            }
        };
        if filled { d <= tolerance } else { d.abs() <= tolerance }
    }
}

fn segment(a: Point, b: Point, t: f32) -> Point {
    std::array::from_fn(|i| a[i] + (b[i] - a[i]) * t)
}

fn length(a: Point, b: Point) -> f32 {
    (a[0] - b[0]).hypot(a[1] - b[1])
}

fn crossbar(at: Point, a: Point, b: Point, half: f32) -> [Point; 2] {
    let k = half / length(a, b).max(0.0001);
    [k, -k].map(|t| [at[0] - (b[1] - a[1]) * t, at[1] + (b[0] - a[0]) * t])
}

fn tail(m: &Value, b: Bounds, radius: f32) -> Option<[Point; 4]> {
    if !m["tip"].is_object() || m["tail"] == false {
        return None;
    }
    let tip = [n(&m["tip"], "x"), n(&m["tip"], "y")];
    let center = b.center();
    let d = length(center, tip);
    if d < 0.5 || rounded_distance(b, radius, tip) <= 0. {
        return None;
    }
    let [_, _, w, h] = b.rect();
    let [left, right] = if kind(m) == "step" {
        let (sin, cos) = 24_f32.to_radians().sin_cos();
        crossbar(segment(center, tip, radius * cos / d), center, tip, radius * sin)
    } else {
        let half = (n(m, "size") * 0.5).min(w.min(h) * 0.28);
        let (mut lo, mut hi) = (0., 1.);
        for _ in 0..20 {
            let t = (lo + hi) / 2.;
            if crossbar(segment(center, tip, t), center, tip, half).iter().all(|&p| rounded_distance(b, radius, p) <= 0.) {
                lo = t;
            } else {
                hi = t;
            }
        }
        crossbar(segment(center, tip, (lo - 0.5 / d).max(0.)), center, tip, half)
    };
    Some([left, tip, right, left])
}

fn heads(m: &Value, path: &[Point], emit: &mut impl FnMut(Surface<'_>, f32, bool)) {
    if path.len() < 2 || (kind(m) != "arrow" && m["heads"].is_null()) {
        return;
    }
    let start = matches!(field(m, "heads"), "start" | "both");
    let end = m["heads"] != "start";
    let revised = kind(m) == "arrow" && n(m, "drawing") >= 2.;
    let width = n(m, "width");
    let span = if m["bend"].is_object() {
        let mid = [n(&m["bend"], "x"), n(&m["bend"], "y")];
        length(path[0], mid) + length(mid, path[path.len() - 1])
    } else {
        path.windows(2).map(|p| length(p[0], p[1])).sum()
    };
    if span < 0.25 {
        return;
    }
    let head = if revised {
        (width * 5.4).min(width * 3.8 + span * 0.032).min(span * if start && end { 0.32 } else { 0.46 })
    } else {
        (width * 5.4).min(span * if start && end { 0.34 } else { 0.54 })
    };
    let style = field(m, "head");
    let half = head
        * if !revised {
            0.44
        } else if style == "circle" {
            0.5
        } else {
            0.4
        };
    for (reverse, enabled) in [(false, start), (true, end)] {
        if !enabled {
            continue;
        }
        let point = |i| path[if reverse { path.len() - 1 - i } else { i }];
        let tip = point(0);
        let mut left = head * 0.68;
        let mut base = tip;
        for i in 1..path.len() {
            let (a, b) = (point(i - 1), point(i));
            let d = length(a, b);
            if d >= left && d > 0. {
                base = segment(tip, segment(a, b, left / d), 1. / 0.68);
                break;
            }
            left -= d;
        }
        let mid = segment(tip, base, 0.5);
        let [l, r] = crossbar(if style == "diamond" { mid } else { base }, base, tip, half);
        match style {
            "open" => emit(Surface::Path(&[l, tip, r]), width.min(head / if revised { 3.25 } else { 2.5 }) / 2., false),
            "circle" => emit(Surface::Oval(Bounds(mid, mid).grow(half)), 0., true),
            "diamond" => emit(Surface::Path(&[l, tip, r, base, l]), 0., true),
            _ => emit(Surface::Path(&[l, tip, r, segment(base, tip, 0.21), l]), 0., true),
        }
    }
}

fn visible(color: &Value) -> bool {
    color.as_str().is_none_or(|s| s.len() != 9 || !s.ends_with("00"))
}

fn surfaces(m: &Value, b: Bounds, mut emit: impl FnMut(Surface<'_>, f32, bool)) {
    let [x, y, w, h] = b.rect();
    let stroke = if visible(&m["color"]) { n(m, "width") * 0.5 } else { 0. };
    let filled = m["fill"].is_string() && visible(&m["fill"]);
    let max_radius = w.min(h) / 2.;
    let radius = n(m, "radius").min(max_radius);
    let size = n(m, "size");
    match kind(m) {
        "rect" => emit(Surface::Rect(b, radius), stroke, filled),
        "ellipse" => emit(Surface::Oval(b), stroke, filled),
        "polygon" | "freeform" if m["points"].is_array() => emit(Surface::Path(&outline(kind(m), points(m))), stroke, filled),
        "triangle" | "star" | "polygon" => emit(Surface::Path(&polygon_outline(m, b)), stroke, filled),
        "line" | "arrow" | "pen" | "marker" if kind(m) != "marker" || m["points"].is_array() => {
            let path = if m["points"].is_array() { outline(kind(m), points(m)) } else { shaft(m, b) };
            emit(Surface::Path(&path), stroke, false);
            if stroke > 0. {
                heads(m, &path, &mut emit);
            }
        }
        "step" | "callout" | "text" => {
            let step = kind(m) == "step";
            let edge = if step { (size * 0.023).max(0.5) } else { 0. };
            let radius = if step {
                max_radius
            } else if m["radius"].is_number() {
                radius
            } else {
                (size * if n(m, "drawing") >= 2. { 0.27 } else { 0.43 }).min(max_radius)
            };
            emit(Surface::Rect(b, radius), edge, true);
            if let Some(path) = tail(m, b, radius) {
                emit(Surface::Path(&path), edge, true);
            }
        }
        "magnify" => {
            let (cx, cy) = (n(&m["to"], "x"), n(&m["to"], "y"));
            let zoom = m["zoom"].as_f64().unwrap_or(2.) as f32;
            let (rx, ry) = (w * zoom / 2., h * zoom / 2.);
            let lens = Bounds([cx - rx, cy - ry], [cx + rx, cy + ry]);
            let shape = if m["shape"] == "ellipse" { Surface::Oval(lens) } else { Surface::Rect(lens, 0.) };
            emit(shape, stroke, true);
        }
        "spotlight" if m["shape"] == "ellipse" => emit(Surface::Oval(b), 0., true),
        "cursor" => {
            let path = [[0., 0.], [0., 0.84], [0.2, 0.65], [0.36, 1.], [0.52, 0.93], [0.36, 0.58], [0.65, 0.58], [0., 0.]];
            emit(Surface::Path(&path.map(|[u, v]| [x + size * u, y + size * v])), size * 0.043, true);
        }
        _ => emit(Surface::Rect(b, radius), 0., true),
    }
}

pub fn selection_bounds(m: &Value, b: Bounds) -> Bounds {
    let rotation = Rotation::new(m, b);
    let mut result = None;
    surfaces(m, b, |shape, stroke, _| {
        let bounds = shape.bounds(&rotation).grow(stroke);
        result = Some(match result {
            Some(Bounds(a, z)) => Bounds::enclosing([a, z, bounds.0, bounds.1]),
            None => bounds,
        });
    });
    result.unwrap_or_else(|| b.ordered())
}

fn pick(m: &Value, p: Point, margin: f32, b: Bounds, interior: bool) -> bool {
    if m["hidden"] == true || m["locked"] == true || m["opacity"].as_f64() == Some(0.) {
        return false;
    }
    let tool = kind(m);
    let closed = matches!(tool, "rect" | "ellipse" | "triangle" | "polygon" | "star" | "freeform");
    if interior && !closed && tool != "magnify" {
        return false;
    }
    let p = Rotation::new(m, b).inverse(p);
    if interior && tool == "magnify" {
        return b.contains(p, margin);
    }
    let reach = match tool {
        "arrow" | "pen" => n(m, "width") * 6.,
        "step" => (n(m, "size") * 0.023).max(0.5),
        "cursor" => n(m, "size") * 0.043,
        _ => n(m, "width") * 0.5,
    };
    let envelope = if m["tip"].is_object() && m["tail"] != false { Bounds::enclosing([b.0, b.1, [n(&m["tip"], "x"), n(&m["tip"], "y")]]) } else { b };
    if tool != "magnify" && !m["bend"].is_object() && !envelope.contains(p, margin + reach) {
        return false;
    }
    let mut found = false;
    surfaces(m, b, |shape, stroke, filled| {
        if !found && (filled || stroke > 0.) {
            found = shape.covers(p, stroke + margin, filled || interior);
        }
    });
    found
}

pub fn hit(m: &Value, p: Point, margin: f32, b: Bounds) -> bool {
    pick(m, p, margin, b, false)
}

pub fn fallback_hit(m: &Value, p: Point, margin: f32, b: Bounds) -> bool {
    pick(m, p, margin, b, true)
}

pub fn strip(columns: bool, a: Point, b: Point) -> Value {
    let i = usize::from(!columns);
    let (a, b) = (a[i].round().max(0.), b[i].round().max(0.));
    let (start, length) = (a.min(b) as u32, (b - a).abs().max(1.) as u32);
    if columns { json!({"x":start,"w":length}) } else { json!({"y":start,"h":length}) }
}

pub fn tip_handle(m: &Value, index: usize) -> bool {
    matches!((kind(m), index), ("callout", 4) | ("step", 1))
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
    if tip_handle(m, index) {
        return json!({"tip":{"x":x,"y":y}});
    }
    if index == 4 {
        return json!({"to":{"x":x,"y":y}});
    }
    match kind(m) {
        "line" | "arrow" => return if index == 0 { json!({"x":x,"y":y}) } else { json!({"x2":x,"y2":y}) },
        "step" => return json!({"size":(2.*(x-n(m,"x")).abs().max((y-n(m,"y")).abs())).max(4.)}),
        "cut" => return strip(m["x"].is_number(), if index == 0 { b.1 } else { b.0 }, p),
        "emoji" => {
            let [w, h] = [b.1[0] - b.0[0], b.1[1] - b.0[1]];
            let ratio = ((x - b.0[0]) * w + (y - b.0[1]) * h) / (w * w + h * h).max(1.);
            let old = n(m, "size").max(1.);
            let size = (ratio * old).round().clamp(4., 8192.);
            let top = b.0[1] + (h - old) * size / old / 2.;
            return json!({"size":size,"y":top});
        }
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

pub fn anchored(m: &Value) -> bool {
    matches!(kind(m), "callout" | "step") && m["tip"].is_object() && m["tail"] != false
}

pub fn shift(m: &Value, [dx, dy]: Point, keep_tip: bool) -> Value {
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
    if keep_tip {
        let tip = [n(&m["tip"], "x"), n(&m["tip"], "y")];
        let fixed = Rotation::new(m, bounds(m)).apply(tip);
        let [x, y] = Rotation::new(&updated, bounds(&updated)).inverse(fixed);
        updated["tip"] = json!({"x":x,"y":y});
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
            if zoom.fract() == 0. { ((start + e.canvas_origin[i]) * e.backing_scale).round() / e.backing_scale - e.canvas_origin[i] } else { start }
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
        if matches!(kind(m), "text" | "callout" | "emoji") {
            let size = &e.label_sizes[field(m, "id")];
            if size.is_object() {
                if kind(m) == "emoji" {
                    b.0[1] += (n(m, "size") - n(size, "h")) / 2.;
                }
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
