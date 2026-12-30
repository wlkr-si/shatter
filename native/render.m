#import "drawing.h"
#import <Accelerate/Accelerate.h>
#import <CoreText/CoreText.h>
#import <sys/stat.h>

static NSArray *Kinds(void) {
  return @[@"rect", @"ellipse", @"triangle", @"polygon", @"star", @"freeform", @"line", @"arrow", @"pen", @"marker", @"text", @"callout", @"step",
           @"redact", @"pixelate", @"blur", @"spotlight", @"magnify", @"erase", @"image", @"cursor", @"emoji", @"cut"];
}

static CGFloat Number(NSDictionary *d, NSString *key, CGFloat fallback) {
  return d[key] ? [d[key] doubleValue] : fallback;
}

static BOOL Revised(NSDictionary *mark) {
  return [mark[@"drawing"] integerValue] >= 2;
}

static CGFloat Grid(CGFloat point, CGFloat width) {
  return round(point - width / 2) + width / 2;
}

static CGPoint ReadPoint(NSDictionary *a) {
  return CGPointMake([a[@"x"] doubleValue], [a[@"y"] doubleValue]);
}

static CGPoint Mix(CGPoint a, CGPoint b, CGFloat t) {
  return CGPointMake(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);
}

static CGFloat Distance(CGPoint a, CGPoint b) {
  return hypot(b.x - a.x, b.y - a.y);
}

static CGPoint Offset(CGPoint p, CGPoint a, CGPoint b, CGFloat d) {
  CGFloat k = d / MAX(0.0001, Distance(a, b));
  return CGPointMake(p.x - (b.y - a.y) * k, p.y + (b.x - a.x) * k);
}

static NSBezierPath *Rounded(CGRect r, CGFloat radius) {
  CGFloat v = MIN(radius, MIN(r.size.width, r.size.height) / 2);
  return [NSBezierPath bezierPathWithRoundedRect:r xRadius:v yRadius:v];
}

static void Rotate(CGContextRef c, CGPoint center, CGFloat angle) {
  if (!angle) return;
  CGContextTranslateCTM(c, center.x, center.y);
  CGContextRotateCTM(c, angle * M_PI / 180);
  CGContextTranslateCTM(c, -center.x, -center.y);
}

static void Shadow(CGContextRef c, CGFloat v, CGFloat alpha) {
  NSColor *ink = [NSColor colorWithWhite:0 alpha:alpha];
  CGContextSetShadowWithColor(c, CGSizeMake(0, -v * 0.6), v * 1.35, ink.CGColor);
}

static void Stroke(NSBezierPath *p, CGFloat width, id dash) {
  if (width <= 0) return;
  p.lineWidth = width;
  p.lineJoinStyle = NSLineJoinStyleRound;
  p.lineCapStyle = NSLineCapStyleRound;
  if ([dash isKindOfClass:NSArray.class]) {
    CGFloat segments[32];
    NSUInteger n = MIN([dash count], 32);
    for (NSUInteger i = 0; i < n; i++) segments[i] = MAX(0.1, [dash[i] doubleValue]);
    [p setLineDash:segments count:n phase:0];
  } else if ([dash boolValue]) {
    CGFloat segments[] = {width * 3.4, width * 2.1};
    [p setLineDash:segments count:2 phase:0];
  }
  [p stroke];
}

static CGPoint Pair(NSArray *p) {
  return CGPointMake([p[0] doubleValue], [p[1] doubleValue]);
}

static NSArray *Steady(NSArray *points, CGFloat width) {
  CGFloat threshold = MIN(8, MAX(1.5, width * 0.7));
  NSMutableArray *result = [NSMutableArray arrayWithObject:points.firstObject];
  CGPoint last = Pair(points.firstObject);
  for (NSUInteger i = 1; i + 1 < points.count; i++) {
    CGPoint raw = Pair(points[i]), q = raw;
    CGFloat total = 4;
    for (NSUInteger j = 1; j <= 3 && j <= i && i + j < points.count; j++) {
      CGPoint a = Pair(points[i-j]), b = Pair(points[i+j]);
      if (MAX(Distance(a, raw), Distance(b, raw)) > threshold * 2) break;
      CGFloat weight = (4 - j) * 2;
      total += weight;
      q = Mix(q, Mix(a, b, 0.5), weight / total);
    }
    if (Distance(q, last) < threshold) continue;
    [result addObject:@[@(q.x), @(q.y)]];
    last = q;
  }
  [result addObject:points.lastObject];
  return result;
}

static NSBezierPath *Ink(NSArray *points) {
  NSBezierPath *p = NSBezierPath.bezierPath;
  CGPoint a = Pair(points.firstObject);
  [p moveToPoint:a];
  for (NSUInteger i = 1; i + 1 < points.count; i++) {
    CGPoint b = Pair(points[i]);
    CGPoint end = Mix(b, Pair(points[i + 1]), 0.5);
    [p curveToPoint:end controlPoint1:Mix(a, b, 2.0 / 3) controlPoint2:Mix(end, b, 2.0 / 3)];
    a = end;
  }
  [p lineToPoint:Pair(points.lastObject)];
  return p;
}

static NSBezierPath *Shape(NSDictionary *m, CGRect r) {
  NSString *kind = m[@"kind"];
  if ([kind isEqual:@"rect"]) return Rounded(r, [m[@"radius"] doubleValue]);
  if ([kind isEqual:@"ellipse"]) return [NSBezierPath bezierPathWithOvalInRect:r];
  NSBezierPath *path = NSBezierPath.bezierPath;
  NSArray *points = m[@"points"];
  if (points.count) {
    if ([kind isEqual:@"freeform"]) {
      CGPoint start = Mix(Pair(points.lastObject), Pair(points.firstObject), 0.5);
      [path moveToPoint:start];
      for (NSUInteger i = 0; i < points.count; i++) {
        CGPoint point = Pair(points[i]), end = Mix(point, Pair(points[(i+1)%points.count]), 0.5);
        [path curveToPoint:end controlPoint1:Mix(start,point,2.0/3) controlPoint2:Mix(end,point,2.0/3)];
        start = end;
      }
    } else {
      [path moveToPoint:Pair(points.firstObject)];
      for (NSUInteger i = 1; i < points.count; i++) [path lineToPoint:Pair(points[i])];
    }
  } else {
    BOOL star = [kind isEqual:@"star"];
    NSInteger sides = [kind isEqual:@"triangle"] ? 3 : Number(m,@"sides",star ? 5 : 6);
    NSInteger count = star ? sides * 2 : sides;
    for (NSInteger i = 0; i < count; i++) {
      CGFloat angle = 2 * M_PI * i / count;
      CGFloat radius = star && (i % 2) ? 0.46 : 1;
      CGPoint point = CGPointMake(radius * sin(angle), -radius * cos(angle));
      if (i) [path lineToPoint:point]; else [path moveToPoint:point];
    }
    CGRect b = path.bounds;
    NSAffineTransform *fit = [NSAffineTransform transform];
    [fit translateXBy:r.origin.x yBy:r.origin.y];
    [fit scaleXBy:r.size.width / b.size.width yBy:r.size.height / b.size.height];
    [fit translateXBy:-b.origin.x yBy:-b.origin.y];
    [path transformUsingAffineTransform:fit];
  }
  [path closePath];
  return path;
}

static NSBezierPath *Head(CGPoint tip, CGPoint base, CGFloat half, CGFloat radius) {
  NSBezierPath *p = NSBezierPath.bezierPath;
  CGPoint left = Offset(base, base, tip, half), right = Offset(base, base, tip, -half);
  CGFloat t = MIN(0.26, radius / MAX(half, 0.001));
  [p moveToPoint:Mix(tip, right, t)];
  if (t) [p curveToPoint:Mix(tip, left, t) controlPoint1:tip controlPoint2:tip];
  [p lineToPoint:Mix(left, tip, t)];
  CGPoint l = Mix(left, tip, 0.28), r = Mix(right, tip, 0.28);
  if (t) [p curveToPoint:Mix(left, r, t) controlPoint1:left controlPoint2:left];
  [p curveToPoint:Mix(right, l, t) controlPoint1:Mix(l, r, t) controlPoint2:Mix(r, l, t)];
  if (t) [p curveToPoint:Mix(right, tip, t) controlPoint1:right controlPoint2:right];
  [p closePath];
  return p.bezierPathByReversingPath;
}

static void Freehand(NSDictionary *m, CGFloat width) {
  NSBezierPath *line = Ink(Revised(m) ? Steady(m[@"points"], width) : m[@"points"]);
  if (!m[@"heads"] || width <= 0) {
    Stroke(line, width, m[@"dash"]);
    return;
  }
  NSBezierPath *flat = line.bezierPathByFlatteningPath;
  CGPoint a = Pair([m[@"points"] firstObject]), b = Pair([m[@"points"] lastObject]), prev = a;
  CGFloat length = 0;
  for (NSInteger i = 1; i < flat.elementCount; i++) {
    CGPoint pt[3];
    [flat elementAtIndex:i associatedPoints:pt];
    length += Distance(prev, pt[0]);
    prev = pt[0];
  }
  if (length < 0.25) return;
  BOOL start = ![m[@"heads"] isEqual:@"end"], end = ![m[@"heads"] isEqual:@"start"];
  CGFloat head = MIN(width * 5.4, length * (start && end ? 0.34 : 0.54));
  CGFloat lo = start ? head * 0.68 : 0, hi = end ? length - head * 0.68 : length;
  NSBezierPath *shaft = NSBezierPath.bezierPath;
  CGPoint from = a, to = b;
  prev = a;
  CGFloat distance = 0;
  for (NSInteger i = 1; i < flat.elementCount && distance < hi; i++) {
    CGPoint pt[3];
    [flat elementAtIndex:i associatedPoints:pt];
    CGFloat span = Distance(prev, pt[0]);
    if (span && distance + span > lo) {
      if (shaft.empty) {
        from = Mix(prev, pt[0], (lo - distance) / span);
        [shaft moveToPoint:from];
      }
      to = Mix(prev, pt[0], MIN(1, (hi - distance) / span));
      [shaft lineToPoint:to];
    }
    distance += span;
    prev = pt[0];
  }
  Stroke(shaft, MIN(width, head / 2.5), m[@"dash"]);
  CGFloat radius = [m[@"radius"] doubleValue];
  if (start) [Head(a, Mix(a, from, 1 / 0.68), head * 0.44, radius) fill];
  if (end) [Head(b, Mix(b, to, 1 / 0.68), head * 0.44, radius) fill];
}

static CGPoint Curve(CGPoint a, CGPoint control, CGPoint b, CGFloat u, CGFloat v) {
  return Mix(Mix(a, control, u), Mix(control, b, u), v);
}

static CGFloat Neck(CGPoint tip, CGPoint control, CGPoint end, CGFloat length) {
  CGFloat lo = 0, hi = 0.5;
  for (int i = 0; i < 16; i++) {
    CGFloat t = (lo + hi) / 2;
    if (Distance(tip, Curve(tip, control, end, t, t)) < length) lo = t;
    else hi = t;
  }
  return hi;
}

static void ArrowEnd(NSBezierPath *path, NSDictionary *mark, CGPoint tip, CGPoint base, CGFloat half, CGFloat width) {
  NSString *head = mark[@"head"];
  CGPoint middle = Mix(tip, base, 0.5);
  if ([head isEqual:@"open"]) {
    NSBezierPath *v = NSBezierPath.bezierPath;
    [v moveToPoint:Offset(base, base, tip, half)];
    [v lineToPoint:tip];
    [v lineToPoint:Offset(base, base, tip, -half)];
    Stroke(v, width, nil);
  } else if ([head isEqual:@"circle"]) {
    [[NSBezierPath bezierPathWithOvalInRect:CGRectMake(middle.x-half, middle.y-half, 2*half, 2*half)] fill];
  } else if ([head isEqual:@"diamond"]) {
    NSBezierPath *diamond = NSBezierPath.bezierPath;
    [diamond moveToPoint:tip];
    [diamond lineToPoint:Offset(middle, base, tip, half)];
    [diamond lineToPoint:base];
    [diamond lineToPoint:Offset(middle, base, tip, -half)];
    [diamond closePath];
    [diamond fill];
  } else {
    [path appendBezierPath:Head(tip, base, half, [mark[@"radius"] doubleValue])];
  }
}

static void Connector(NSDictionary *m, CGFloat width) {
  CGPoint a = ReadPoint(m), b = CGPointMake([m[@"x2"] doubleValue], [m[@"y2"] doubleValue]);
  BOOL revised = Revised(m);
  if (revised && [m[@"kind"] isEqual:@"line"] && !m[@"bend"] && ![m[@"rotate"] doubleValue] && width == round(width)) {
    if (a.y == b.y) a.y = b.y = Grid(a.y, width);
    if (a.x == b.x) a.x = b.x = Grid(a.x, width);
  }
  CGPoint mid = Mix(a, b, 0.5);
  CGPoint control = m[@"bend"] ? Mix(mid, ReadPoint(m[@"bend"]), 2) : mid;
  if ([m[@"kind"] isEqual:@"line"]) {
    NSBezierPath *p = NSBezierPath.bezierPath;
    [p moveToPoint:a];
    [p curveToPoint:b controlPoint1:Mix(a, control, 2.0 / 3) controlPoint2:Mix(b, control, 2.0 / 3)];
    Stroke(p, width, m[@"dash"]);
    return;
  }
  BOOL start = [m[@"heads"] isEqual:@"start"] || [m[@"heads"] isEqual:@"both"];
  BOOL end = ![m[@"heads"] isEqual:@"start"];
  CGFloat length = Distance(a, mid) + Distance(mid, b);
  if (m[@"bend"]) length = Distance(a, ReadPoint(m[@"bend"])) + Distance(ReadPoint(m[@"bend"]), b);
  if (length < 0.25) return;
  CGFloat head = MIN(width * 5.4, length * (start && end ? 0.34 : 0.54));
  if (revised) {
    CGFloat span = MIN(width * 5.4, width * 3.8 + length * 0.032);
    head = MIN(span, length * (start && end ? 0.32 : 0.46));
  }
  width = MIN(width, head / (revised ? 3.25 : 2.5));
  CGFloat u = start ? Neck(a, control, b, head * 0.68) : 0;
  CGFloat v = end ? 1 - Neck(b, control, a, head * 0.68) : 1;
  CGPoint from = Curve(a, control, b, u, u), to = Curve(a, control, b, v, v);
  CGPoint first = Mix(a, from, 1 / 0.68), last = Mix(b, to, 1 / 0.68);
  if ([m[@"head"] isEqual:@"open"]) {
    from = a;
    to = b;
  } else control = Curve(a, control, b, u, v);
  NSBezierPath *p = NSBezierPath.bezierPath;
  if ([m[@"style"] isEqual:@"classic"] || [m[@"dash"] isKindOfClass:NSArray.class] || [m[@"dash"] boolValue]) {
    [p moveToPoint:from];
    [p curveToPoint:to controlPoint1:Mix(from, control, 2.0 / 3) controlPoint2:Mix(to, control, 2.0 / 3)];
    Stroke(p, width, m[@"dash"]);
    [p removeAllPoints];
  } else {
    for (int side = 0; side < 2; side++) {
      for (int i = 0; i <= 96; i++) {
        CGFloat t = (side ? 96 - i : i) / 96.0;
        CGPoint u = Mix(from, control, t), v = Mix(control, to, t);
        CGFloat taper = start && end ? 1 : 0.19 + 1.03 * (start ? 1 - t : t);
        if (revised && !(start && end)) {
          CGFloat along = start ? 1 - t : t;
          taper = 0.36 + 0.84 * along * (1.35 - 0.35 * along);
        }
        CGPoint q = Offset(Mix(u, v, t), u, v, width * taper * (side ? -0.5 : 0.5));
        if (!side && !i) [p moveToPoint:q]; else [p lineToPoint:q];
      }
    }
    [p closePath];
  }
  CGFloat half = head * (revised ? ([m[@"head"] isEqual:@"circle"] ? 0.5 : 0.4) : 0.44);
  if (start) ArrowEnd(p, m, a, first, half, width);
  if (end) ArrowEnd(p, m, b, last, half, width);
  [p fill];
}

static CGFloat Linear(CGFloat channel) {
  return channel < 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4);
}

static NSColor *Contrast(NSColor *surface, BOOL revised) {
  if (revised) {
    CGFloat luma = 0.2126 * Linear(surface.redComponent) + 0.7152 * Linear(surface.greenComponent) + 0.0722 * Linear(surface.blueComponent);
    return luma > 0.179 ? NSColor.blackColor : NSColor.whiteColor;
  }
  CGFloat light = surface.redComponent * 0.213 + surface.greenComponent * 0.715 + surface.blueComponent * 0.072;
  return light > 0.62 ? [NSColor colorWithWhite:0.09 alpha:1] : NSColor.whiteColor;
}

static void Disc(CGContextRef c, CGPoint center, CGFloat size, NSDictionary *m, NSColor *ink) {
  NSString *s = m[@"label"] ?: [m[@"n"] stringValue];
  CGFloat radius = size / 2;
  NSFont *font = [NSFont systemFontOfSize:size * (s.length == 1 ? 0.60 : MIN(0.49, 1.18 / s.length)) weight:[m[@"bold"] isEqual:@NO] ? NSFontWeightRegular : NSFontWeightBold];
  NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:CGRectMake(center.x - radius, center.y - radius, size, size)];
  if (m[@"tip"] && ![m[@"tail"] isEqual:@NO]) {
    CGPoint tip = ReadPoint(m[@"tip"]);
    if (Distance(tip, center) > radius) {
      CGFloat angle = atan2(tip.y-center.y, tip.x-center.x) * 180 / M_PI;
      circle = NSBezierPath.bezierPath;
      [circle moveToPoint:tip];
      [circle appendBezierPathWithArcWithCenter:center radius:radius startAngle:angle+24 endAngle:angle+336];
      [circle closePath];
    }
  }
  [ink setFill];
  [circle fill];
  [NSColor.whiteColor setStroke];
  Stroke(circle, MAX(1, size * 0.046), nil);
  NSAttributedString *label = [[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName:font, NSForegroundColorAttributeName:Contrast(ink, Revised(m))}];
  CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)label);
  CGRect bounds = CTLineGetBoundsWithOptions(line, kCTLineBoundsUseGlyphPathBounds);
  CGContextSaveGState(c);
  CGContextTranslateCTM(c, center.x, center.y);
  CGFloat scale = Revised(m) && bounds.size.width > size * 0.75 ? size * 0.75 / bounds.size.width : 1;
  CGContextScaleCTM(c, scale, -scale);
  CGContextSetTextMatrix(c, CGAffineTransformIdentity);
  CGContextSetTextPosition(c, -CGRectGetMidX(bounds), -CGRectGetMidY(bounds));
  CTLineDraw(line, c);
  CGContextRestoreGState(c);
  CFRelease(line);
}

static void Gradient(CGContextRef c, NSArray *colors, CGPoint start, CGPoint end) {
  NSMutableArray *ramp = [NSMutableArray array];
  for (NSString *s in colors) [ramp addObject:(__bridge id)ShatterColor(s).CGColor];
  CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGGradientRef gradient = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)ramp, NULL);
  CGContextDrawLinearGradient(c, gradient, start, end, 0);
  CGGradientRelease(gradient);
  CGColorSpaceRelease(rgb);
}

static NSBezierPath *WithTail(NSBezierPath *body, CGRect rect, CGPoint tip, CGFloat size) {
  if ([body containsPoint:tip]) return body;
  CGPoint center = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
  CGFloat distance = Distance(center, tip);
  if (distance < 0.5) return body;
  CGFloat half = MIN(size * 0.5, MIN(rect.size.width, rect.size.height) * 0.28);
  CGFloat lo = 0, hi = 1;
  for (int i = 0; i < 24; i++) {
    CGFloat t = (lo + hi) / 2;
    CGPoint base = Mix(center, tip, t);
    if ([body containsPoint:Offset(base, center, tip, half)] && [body containsPoint:Offset(base, center, tip, -half)]) lo = t;
    else hi = t;
  }
  CGPoint anchor = Mix(center, tip, MAX(0, lo - 0.5 / distance));
  NSBezierPath *tail = NSBezierPath.bezierPath;
  [tail moveToPoint:Offset(anchor, center, tip, half)];
  [tail lineToPoint:tip];
  [tail lineToPoint:Offset(anchor, center, tip, -half)];
  [tail closePath];
  CGPathRef joined = CGPathCreateCopyByUnioningPath(body.CGPath, tail.CGPath, false);
  if (!joined) return body;
  NSBezierPath *result = [NSBezierPath bezierPathWithCGPath:joined];
  CGPathRelease(joined);
  return result;
}

static BOOL StartsRightToLeft(NSString *string, NSFont *font) {
  NSRange letter = [string rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet];
  if (letter.location == NSNotFound) return NO;
  NSString *first = [string substringWithRange:letter];
  NSAttributedString *sample = [[NSAttributedString alloc] initWithString:first attributes:@{NSFontAttributeName:font}];
  CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)sample);
  CFArrayRef runs = CTLineGetGlyphRuns(line);
  BOOL rtl = CFArrayGetCount(runs) && (CTRunGetStatus(CFArrayGetValueAtIndex(runs, 0)) & kCTRunStatusRightToLeft);
  CFRelease(line);
  return rtl;
}

static CGRect Label(CGContextRef c, NSDictionary *m, CGFloat size, NSColor *ink, NSDictionary **field) {
  BOOL bubble = [m[@"kind"] isEqual:@"callout"];
  BOOL revised = Revised(m);
  BOOL automatic = revised && !bubble && !m[@"fill"] && !m[@"outline"] && !m[@"colors"];
  NSFont *font = m[@"font"] ? [NSFont fontWithName:m[@"font"] size:size] : nil;
  if (!font) font = [NSFont systemFontOfSize:size weight:[m[@"bold"] boolValue] ? NSFontWeightBold : NSFontWeightMedium];
  NSFontDescriptorSymbolicTraits traits = font.fontDescriptor.symbolicTraits;
  if ([m[@"bold"] boolValue]) traits |= NSFontDescriptorTraitBold;
  if ([m[@"italic"] boolValue]) traits |= NSFontDescriptorTraitItalic;
  font = [NSFont fontWithDescriptor:[font.fontDescriptor fontDescriptorWithSymbolicTraits:traits] size:size] ?: font;
  NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
  if (revised) {
    style.lineSpacing = size * 0.1;
    if (!bubble && !m[@"align"] && StartsRightToLeft(m[@"text"], font)) style.alignment = NSTextAlignmentRight;
    if ([m[@"align"] isEqual:@"left"]) style.alignment = NSTextAlignmentLeft;
  }
  if ([m[@"align"] isEqual:@"right"]) style.alignment = NSTextAlignmentRight;
  if ([m[@"align"] isEqual:@"center"] || (bubble && !m[@"align"])) style.alignment = NSTextAlignmentCenter;
  BOOL plate = bubble || m[@"fill"] || automatic;
  CGFloat pad = plate ? size * (automatic ? 0.34 : 0.44) : 0;
  NSColor *fill = m[@"fill"] ? ShatterColor(m[@"fill"]) : ink;
  if (automatic) fill = [Contrast(ink, YES) isEqual:NSColor.blackColor] ? [NSColor colorWithWhite:0.045 alpha:0.97] : NSColor.whiteColor;
  NSMutableDictionary *attributes = [@{NSFontAttributeName:font, NSParagraphStyleAttributeName:style,
    NSForegroundColorAttributeName:bubble && !m[@"fill"] ? Contrast(ink, revised) : ink} mutableCopy];
  if ([m[@"underline"] boolValue]) attributes[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
  if (m[@"outline"] && ![m[@"outline"] isEqual:@NO]) {
    attributes[NSStrokeWidthAttributeName] = @(-3);
    attributes[NSStrokeColorAttributeName] = [m[@"outline"] isKindOfClass:NSString.class] ? ShatterColor(m[@"outline"]) : NSColor.whiteColor;
  }
  NSString *string = m[@"text"];
  BOOL vertical = [m[@"vertical"] boolValue];
  if (vertical) {
    NSMutableArray *letters = [NSMutableArray array];
    [string enumerateSubstringsInRange:NSMakeRange(0,string.length) options:NSStringEnumerationByComposedCharacterSequences
      usingBlock:^(NSString *part, NSRange range, NSRange enclosing, BOOL *stop) {
        [letters addObject:part];
      }];
    string = [letters componentsJoinedByString:@"\n"];
    if (!m[@"align"]) style.alignment = NSTextAlignmentCenter;
  }
  NSAttributedString *text = [[NSAttributedString alloc] initWithString:string attributes:attributes];
  CGRect r = ShatterRect(m);
  if (revised && r.size.width) r.size.width = MAX(r.size.width, 2 * pad + size);
  CGFloat max = r.size.width ? MAX(1, r.size.width - 2 * pad) : revised ? MIN(100000, size * 24) : 100000;
  NSStringDrawingOptions options = NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading;
  NSRect fit = [text boundingRectWithSize:NSMakeSize(max, 100000) options:options];
  if (!r.size.width) r.size.width = ceil(fit.size.width + 2 * pad + 1);
  CGFloat height = ceil(fit.size.height + pad * (automatic ? 1.15 : 1.5));
  if (!r.size.height || (revised && r.size.height < height)) r.size.height = height;
  CGRect content = CGRectInset(r, pad, 0);
  content.origin.y = round(CGRectGetMidY(r) - ceil(fit.size.height) / 2);
  content.size.height = ceil(fit.size.height) + 1;
  if (field) *field = @{@"content":[NSValue valueWithRect:content],@"attributes":attributes};
  if (!c) return r;
  if (plate) {
    CGRect bounds = bubble ? CGRectUnion(r, (CGRect){ReadPoint(m[@"tip"]),{1,1}}) : r;
    CGContextBeginTransparencyLayerWithRect(c, CGRectInset(bounds, -size, -size), NULL);
    [fill setFill];
    CGFloat rad = MIN(Number(m, @"radius", size * (revised ? 0.27 : 0.43)), MIN(r.size.width, r.size.height) / 2);
    NSBezierPath *p = Rounded(r, rad);
    if (bubble && ![m[@"tail"] isEqual:@NO]) {
      CGPoint tip = ReadPoint(m[@"tip"]);
      CGPoint center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
      CGFloat dx = tip.x - center.x, dy = tip.y - center.y;
      if (revised) p = WithTail(p, r, tip, size);
      else if (!CGRectContainsPoint(r, tip)) {
        BOOL vertical = fabs(dy) * r.size.width > fabs(dx) * r.size.height;
        CGFloat half = MIN(size * 0.54, ((vertical ? r.size.width : r.size.height) - 2 * rad) / 2);
        CGFloat x = vertical ? fmax(CGRectGetMinX(r) + rad + half, fmin(CGRectGetMaxX(r) - rad - half, tip.x)) : center.x + copysign(r.size.width / 2 - rad, dx);
        CGFloat y = vertical ? center.y + copysign(r.size.height / 2 - rad, dy) : fmax(CGRectGetMinY(r) + rad + half, fmin(CGRectGetMaxY(r) - rad - half, tip.y));
        NSBezierPath *tail = NSBezierPath.bezierPath;
        [tail moveToPoint:CGPointMake(x - (vertical ? half : 0), y - (vertical ? 0 : half))];
        [tail lineToPoint:tip];
        [tail lineToPoint:CGPointMake(x + (vertical ? half : 0), y + (vertical ? 0 : half))];
        [tail closePath];
        [tail fill];
      }
    }
    [p fill];
  }
  if (m[@"colors"]) CGContextBeginTransparencyLayerWithRect(c, CGRectInset(content,-size,-size), NULL);
  [text drawWithRect:content options:options];
  if (m[@"colors"]) {
    CGContextSetBlendMode(c, kCGBlendModeSourceIn);
    CGFloat x = content.origin.x;
    if (style.alignment == NSTextAlignmentCenter) x += (content.size.width - fit.size.width) / 2;
    if (style.alignment == NSTextAlignmentRight) x += content.size.width - fit.size.width;
    CGPoint start = CGPointMake(x, content.origin.y);
    CGPoint end = vertical ? CGPointMake(x, CGRectGetMaxY(content)) : CGPointMake(x + fit.size.width, content.origin.y);
    Gradient(c, m[@"colors"], start, end);
    CGContextEndTransparencyLayer(c);
  }
  if (plate) CGContextEndTransparencyLayer(c);
  return r;
}

static CGContextRef Canvas(size_t w, size_t h) {
  if (!w || !h || w > 134217728 / h) return NULL;
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space, kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
  CGColorSpaceRelease(space);
  if (c) {
    CGContextTranslateCTM(c, 0, h);
    CGContextScaleCTM(c, 1, -1);
  }
  return c;
}

static void Draw(CGContextRef c, CGImageRef image, CGRect rect) {
  CGContextSaveGState(c);
  CGContextTranslateCTM(c, rect.origin.x, CGRectGetMaxY(rect));
  CGContextScaleCTM(c, 1, -1);
  CGContextDrawImage(c, CGRectMake(0, 0, rect.size.width, rect.size.height), image);
  CGContextRestoreGState(c);
}

static CGImageRef Decode(NSString *path, ShatterError error) {
  CGImageSourceRef source = ShatterOpenPicture(path, NULL, error);
  if (!source) return NULL;
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  NSUInteger w = [properties[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
  NSUInteger h = [properties[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
  NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
                            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(MAX(w, h)),
                            (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
  BOOL direct = [properties[(__bridge NSString *)kCGImagePropertyOrientation] integerValue] <= 1 &&
                [properties[(__bridge NSString *)kCGImagePropertyDepth] integerValue] == 8;
  CGImageRef image = direct ? CGImageSourceCreateImageAtIndex(source, 0, NULL)
                             : CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
  CFRelease(source);
  if (!image) *error = ShatterRefusal(@"failed", @"The picture could not be decoded.");
  return image;
}

static void Pixels(uint8_t *data, size_t w, size_t h, size_t block) {
  for (size_t y = 0, bottom; y < h; y = bottom) {
    bottom = h - y <= block + 1 ? h : y + block;
    for (size_t x = 0, right; x < w; x = right) {
      right = w - x <= block + 1 ? w : x + block;
      uint64_t sums[4] = {0};
      for (size_t j = y; j < bottom; j++) {
        for (size_t i = x; i < right; i++) {
          for (int k = 0; k < 4; k++) sums[k] += data[(j * w + i) * 4 + k];
        }
      }
      uint8_t average[4];
      int grain = (int)((x * 41 + y * 29 + (x * y) % 23) % 9) - 4;
      for (int k = 3; k >= 0; k--) {
        int channel = (int)(sums[k] / ((bottom - y) * (right - x)));
        average[k] = k == 3 ? channel : MAX(0, MIN(average[3], channel + grain));
      }
      for (size_t j = y; j < bottom; j++) {
        for (size_t i = x; i < right; i++) memcpy(data + (j * w + i) * 4, average, 4);
      }
    }
  }
}

static void Heal(uint8_t *data, size_t w, size_t h, CGRect r, CGRect bounds) {
  BOOL top = CGRectGetMinY(r) > 0, bottom = CGRectGetMaxY(r) < bounds.size.height;
  BOOL left = CGRectGetMinX(r) > 0, right = CGRectGetMaxX(r) < bounds.size.width;
  for (size_t y = 1; y + 1 < h; y++) {
    CGFloat a = top ? 1.0 / (y * y) : 0;
    CGFloat b = bottom ? 1.0 / ((h - y - 1) * (h - y - 1)) : 0;
    for (size_t x = 1; x + 1 < w; x++) {
      CGFloat d = left ? 1.0 / (x * x) : 0;
      CGFloat e = right ? 1.0 / ((w - x - 1) * (w - x - 1)) : 0;
      for (int k = 0; k < 4; k++) {
        CGFloat sum = a * data[x * 4 + k] + b * data[((h - 1) * w + x) * 4 + k] +
                      d * data[y * w * 4 + k] + e * data[(y * w + w - 1) * 4 + k];
        data[(y * w + x) * 4 + k] = a + b + d + e > 0 ? round(sum / (a + b + d + e)) : 255;
      }
    }
  }
}

static CGRect Inside(CGRect r) {
  CGFloat x = ceil(CGRectGetMinX(r)), y = ceil(CGRectGetMinY(r));
  CGRect whole = CGRectMake(x, y, floor(CGRectGetMaxX(r)) - x, floor(CGRectGetMaxY(r)) - y);
  return whole.size.width > 0 && whole.size.height > 0 ? whole : CGRectNull;
}

static NSArray *CropMasks(NSDictionary *edit) {
  NSArray *masks = edit[@"crop_masks"] ?: @[];
  return edit[@"crop"][@"shape"] ? [masks arrayByAddingObject:edit[@"crop"]] : masks;
}

static BOOL Filter(CGContextRef c, NSDictionary *m, CGRect r, CGFloat size) {
  NSString *kind = m[@"kind"];
  CGRect bounds = CGRectMake(0, 0, CGBitmapContextGetWidth(c), CGBitmapContextGetHeight(c));
  BOOL heal = [kind isEqual:@"erase"];
  BOOL lens = [kind isEqual:@"magnify"];
  CGFloat angle = [m[@"rotate"] doubleValue];
  if (!angle) r = CGRectIntersection(bounds, CGRectIntegral(r));
  if (CGRectIsEmpty(r)) return YES;
  if (heal) r = CGRectInset(r, -1, -1);
  size_t w = ceil(r.size.width), h = ceil(r.size.height);
  CGContextRef patch = Canvas(w, h);
  if (!patch) return NO;
  CGImageRef image = CGBitmapContextCreateImage(c);
  CGRect source = bounds;
  if (image && m[@"sourceCrop"]) {
    source = Inside(ShatterRect(m[@"sourceCrop"]));
    CGImageRef clipped = ShatterCropImage(image, source, m[@"sourceMasks"]);
    CGImageRelease(image);
    image = clipped;
  }
  if (!image) { CGContextRelease(patch); return NO; }
  CGContextTranslateCTM(patch, -r.origin.x, -r.origin.y);
  Rotate(patch, CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)), -angle);
  Draw(patch, image, source);
  CGImageRelease(image);
  uint8_t *data = CGBitmapContextGetData(patch);
  if ([kind isEqual:@"pixelate"]) {
    Pixels(data, w, h, MAX(2, round(size)));
  } else if ([kind isEqual:@"blur"]) {
    vImage_Buffer a = {data, h, w, w * 4}, b = {malloc(w * h * 4), h, w, w * 4};
    if (!b.data) { CGContextRelease(patch); return NO; }
    uint32_t kernel = 2 * (uint32_t)MIN(MIN(w, h) / 2, MIN(512, MAX(1, round(size / 2)))) + 1;
    BOOL ok = YES;
    for (int i = 0; i < 4; i++) {
      if (vImageBoxConvolve_ARGB8888(i % 2 ? &b : &a, i % 2 ? &a : &b, NULL, 0, 0, kernel, kernel, NULL, kvImageEdgeExtend)) ok = NO;
    }
    free(b.data);
    if (!ok) { CGContextRelease(patch); return NO; }
  } else if (heal) {
    Heal(data, w, h, CGRectInset(r, 1, 1), bounds);
    CGContextClipToRect(c, CGRectInset(r, 1, 1));
  } else if (lens) {
    CGPoint to = ReadPoint(m[@"to"]);
    CGFloat zoom = Number(m, @"zoom", 2);
    r.size.width *= zoom;
    r.size.height *= zoom;
    r.origin = CGPointMake(to.x - r.size.width / 2, to.y - r.size.height / 2);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
  }
  image = CGBitmapContextCreateImage(patch);
  CGContextRelease(patch);
  if ([kind isEqual:@"pixelate"]) {
    CGContextSetAlpha(c, 1);
    CGContextSetShouldAntialias(c, false);
    CGContextSetBlendMode(c, kCGBlendModeCopy);
  } else if (!lens && Number(m, @"opacity", 1) == 1) CGContextSetBlendMode(c, kCGBlendModeCopy);
  if (lens) {
    NSBezierPath *edge = [m[@"shape"] isEqual:@"ellipse"] ? [NSBezierPath bezierPathWithOvalInRect:r] : [NSBezierPath bezierPathWithRect:r];
    if (Revised(m) && !m[@"shape"] && Number(m, @"zoom", 2) > 1)
      edge = Rounded(r, MIN(MIN(r.size.width, r.size.height) / 12, MIN(bounds.size.width, bounds.size.height) / 100));
    CGContextSaveGState(c);
    if (Revised(m)) CGContextBeginTransparencyLayerWithRect(c, CGRectInset(r, -1, -1), NULL);
    CGContextSaveGState(c);
    [edge addClip];
    Draw(c, image, r);
    CGContextRestoreGState(c);
    if (Revised(m)) CGContextEndTransparencyLayer(c);
    CGContextRestoreGState(c);
    if ([m[@"drawing"] isEqual:@3] && !m[@"width"]) {
      CGFloat line = MAX(1, round(MIN(bounds.size.width, bounds.size.height) / 800));
      CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
      [[NSColor colorWithWhite:0.08 alpha:0.9] setStroke];
      Stroke(edge, line * 3, nil);
      [[NSColor colorWithWhite:1 alpha:0.95] setStroke];
      Stroke(edge, line, nil);
    } else {
      [ShatterColor(m[@"color"] ?: @"#FF3B30") setStroke];
      Stroke(edge, Number(m, @"width", 0), nil);
    }
  } else Draw(c, image, r);
  CGImageRelease(image);
  return YES;
}

static void Spotlights(CGContextRef c, NSArray *spots) {
  CGFloat dim = 0;
  for (NSDictionary *m in spots) dim = MAX(dim, Number(m, @"dim", 0.55) * Number(m, @"opacity", 1));
  CGContextSetBlendMode(c, kCGBlendModeSourceAtop);
  CGContextBeginTransparencyLayer(c, NULL);
  CGContextSetRGBFillColor(c, 0, 0, 0, dim);
  CGContextFillRect(c, CGRectMake(0, 0, CGBitmapContextGetWidth(c), CGBitmapContextGetHeight(c)));
  CGContextSetBlendMode(c, kCGBlendModeClear);
  for (NSDictionary *m in spots) {
    CGRect r = ShatterRect(m);
    CGContextSaveGState(c);
    Rotate(c, CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)), [m[@"rotate"] doubleValue]);
    if (Revised(m)) {
      CGContextSetBlendMode(c, kCGBlendModeDestinationOut);
      CGContextSetRGBFillColor(c, 0, 0, 0, 1);
      CGFloat feather = MIN(MIN(r.size.width, r.size.height) / 6, MAX(2, MIN(CGBitmapContextGetWidth(c), CGBitmapContextGetHeight(c)) / 200.0));
      for (int i = 8; i >= 0; i--) {
        CGFloat margin = feather * i / 8;
        CGContextSetAlpha(c, 1.0 / (i + 1));
        CGRect box = CGRectInset(r, -margin, -margin);
        if ([m[@"shape"] isEqual:@"ellipse"]) CGContextFillEllipseInRect(c, box);
        else [Rounded(box, [m[@"radius"] doubleValue] + margin) fill];
      }
    } else if ([m[@"shape"] isEqual:@"ellipse"]) CGContextFillEllipseInRect(c, r);
    else [Rounded(r, [m[@"radius"] doubleValue]) fill];
    CGContextRestoreGState(c);
  }
  CGContextEndTransparencyLayer(c);
}

static void Pointer(CGPoint origin, CGFloat size) {
  CGFloat points[][2] = {{0,0}, {0,0.84}, {0.2,0.65}, {0.36,1}, {0.52,0.93}, {0.36,0.58}, {0.65,0.58}};
  NSBezierPath *p = NSBezierPath.bezierPath;
  [p moveToPoint:origin];
  for (int i = 1; i < 7; i++) [p lineToPoint:CGPointMake(origin.x + size * points[i][0], origin.y + size * points[i][1])];
  [p closePath];
  [NSColor.whiteColor setStroke];
  Stroke(p, size * 0.086, nil);
  [p fill];
}

static CGPoint PathCenter(NSArray *points) {
  CGRect bounds = CGRectNull;
  for (NSArray *point in points) bounds = CGRectUnion(bounds, (CGRect){Pair(point), {0,0}});
  return CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
}

static CGFloat MarkerOpacity(NSDictionary *mark) {
  CGFloat opacity = [mark[@"drawing"] isEqual:@3] ? 0.46 : Revised(mark) ? 0.32 : 0.58;
  return Number(mark, @"opacity", opacity);
}

static NSRect EmojiBox(NSDictionary *mark, CGFloat size, NSDictionary **attributes) {
  NSFont *font = [NSFont fontWithName:@"Apple Color Emoji" size:size] ?: [NSFont systemFontOfSize:size];
  NSDictionary *style = @{NSFontAttributeName:font};
  NSSize fit = [mark[@"text"] sizeWithAttributes:style];
  NSRect r = ShatterRect(mark);
  r.origin.y += (size-fit.height)/2;
  r.size = fit;
  if (attributes) *attributes = style;
  return r;
}

static BOOL Paint(CGContextRef c, NSDictionary *m, CGFloat unit, ShatterError error) {
  NSString *kind = m[@"kind"];
  CGRect r = ShatterRect(m);
  CGPoint center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
  BOOL connector = [kind isEqual:@"arrow"] || [kind isEqual:@"line"];
  BOOL marker = [kind isEqual:@"marker"];
  BOOL cover = [kind isEqual:@"redact"];
  BOOL shape = [@[@"rect", @"ellipse", @"triangle", @"star", @"polygon", @"freeform"] containsObject:kind];
  CGFloat width = Number(m, @"width", unit * (marker ? 4 : 1));
  if (Revised(m) && [kind isEqual:@"rect"] && ![m[@"rotate"] doubleValue] && width == round(width)) {
    r.origin.x = Grid(r.origin.x, width);
    r.origin.y = Grid(r.origin.y, width);
    r.size.width = MAX(1, round(r.size.width));
    r.size.height = MAX(1, round(r.size.height));
  }
  NSBezierPath *outline = shape ? Shape(m, r) : nil;
  BOOL label = [kind isEqual:@"text"] || [kind isEqual:@"callout"];
  BOOL step = [kind isEqual:@"step"];
  BOOL cursor = [kind isEqual:@"cursor"];
  BOOL emoji = [kind isEqual:@"emoji"];
  BOOL customShadow = m[@"shadow-x"] || m[@"shadow-y"] || m[@"shadow-blur"] || m[@"shadow-color"];
  BOOL shadow = m[@"shadow"] ? [m[@"shadow"] boolValue] : customShadow || connector || shape || step || label || cursor;
  CGFloat defaultSize = [kind isEqual:@"pixelate"] ? MAX(8, ceil(r.size.height / 3)) :
                        unit * (emoji ? 14 : step ? 11 : cursor ? 9 : label ? 7 : 4);
  CGFloat size = Number(m, @"size", defaultSize);
  if (emoji) center = CGPointMake(r.origin.x + size/2, r.origin.y + size/2);
  if (connector) center = Mix(r.origin, CGPointMake([m[@"x2"] doubleValue], [m[@"y2"] doubleValue]), 0.5);
  if (m[@"points"]) center = PathCenter(m[@"points"]);
  if ([kind isEqual:@"magnify"]) center = ReadPoint(m[@"to"]);
  Rotate(c, center, [m[@"rotate"] doubleValue]);
  NSColor *ink = ShatterColor(m[@"color"] ?: (marker ? @"#FFE600" : cover || cursor ? @"#000000" : @"#FF3B30"));
  if (cover) {
    CGContextSetShouldAntialias(c, false);
    CGContextSetBlendMode(c, kCGBlendModeCopy);
    [[ink colorWithAlphaComponent:1] setFill];
    CGContextFillRect(c, CGRectIntegral(r));
    return YES;
  }
  CGFloat opacity = marker ? MarkerOpacity(m) : Number(m, @"opacity", 1);
  CGContextSetAlpha(c, opacity);
  if (marker && !Revised(m)) CGContextSetBlendMode(c, kCGBlendModeMultiply);
  CGFloat shade = MAX(1.5, unit * 0.85);
  if (shadow && customShadow) {
    NSColor *color = m[@"shadow-color"] ? ShatterColor(m[@"shadow-color"]) : [NSColor colorWithWhite:0 alpha:0.32];
    CGSize offset = CGSizeMake(Number(m,@"shadow-x",0), -Number(m,@"shadow-y",shade * 0.6));
    CGContextSetShadowWithColor(c, offset, Number(m,@"shadow-blur",shade * 1.35), color.CGColor);
  } else if (shadow) Shadow(c, shade, Revised(m) ? 0.22 : 0.32);
  BOOL group = (shadow || opacity != 1) && ((shape && m[@"fill"]) || step || cursor);
  if (group) {
    CGRect area = r;
    if (step || cursor) {
      area = CGRectInset(r, -size, -size);
      if (step && m[@"tip"]) area = CGRectUnion(area, CGRectInset((CGRect){ReadPoint(m[@"tip"]),{1,1}}, -size/10, -size/10));
    } else {
      area = CGRectInset(m[@"points"] ? outline.bounds : area, -width, -width);
    }
    CGContextBeginTransparencyLayerWithRect(c, CGRectInset(area, -2, -2), NULL);
  }
  [ink set];
  if (shape) {
    if (m[@"fill"]) { [ShatterColor(m[@"fill"]) setFill]; [outline fill]; }
    Stroke(outline, width, m[@"dash"]);
  } else if (connector) {
    Connector(m, width);
  } else if ([kind isEqual:@"pen"] || marker) {
    if (m[@"points"]) Freehand(m, width);
    else CGContextFillRect(c, r);
  } else if (emoji) {
    NSDictionary *attrs;
    NSRect content = EmojiBox(m,size,&attrs);
    [m[@"text"] drawAtPoint:content.origin withAttributes:attrs];
  } else if (label) {
    Label(c, m, size, ink, NULL);
  } else if (step) {
    Disc(c, r.origin, size, m, ink);
  } else if (cursor) {
    Pointer(r.origin, size);
  } else if ([kind isEqual:@"image"]) {
    CGImageRef image = Decode(m[@"path"], error);
    if (!image) return NO;
    Draw(c, image, r);
    CGImageRelease(image);
  } else if (!Filter(c, m, r, size)) {
    *error = ShatterRefusal(@"failed", @"The selected area could not be rendered.");
    return NO;
  }
  if (group) CGContextEndTransparencyLayer(c);
  return YES;
}

static NSData *Snapshot(CGContextRef c) {
  return [NSData dataWithBytes:CGBitmapContextGetData(c) length:CGBitmapContextGetBytesPerRow(c) * CGBitmapContextGetHeight(c)];
}

static void PreserveAlphaRegion(CGContextRef c, NSData *original, size_t w, size_t h, size_t left, size_t top) {
  uint8_t *pixels = CGBitmapContextGetData(c);
  const uint8_t *base = original.bytes;
  size_t stride = CGBitmapContextGetBytesPerRow(c);
  for (size_t y = 0; y < h; y++) {
    uint8_t *row = pixels + (y + top) * stride + left * 4;
    const uint8_t *source = base + y * w * 4;
    for (size_t a = 3; a < w * 4; a += 4) {
      unsigned alpha = row[a], limit = source[a];
      if (alpha <= limit) continue;
      for (size_t channel = a - 3; channel < a; channel++)
        row[channel] = (row[channel] * limit + alpha / 2) / alpha;
      row[a] = limit;
    }
  }
}

static void PreserveAlpha(CGContextRef c, NSData *original) {
  PreserveAlphaRegion(c, original, CGBitmapContextGetWidth(c), CGBitmapContextGetHeight(c), 0, 0);
}

static NSString *Stamp(NSString *path);

static BOOL GroupMarker(NSDictionary *m) {
  return Revised(m) && [m[@"kind"] isEqual:@"marker"] && ![m[@"shadow"] boolValue] &&
         !m[@"shadow-x"] && !m[@"shadow-y"] && !m[@"shadow-color"] && !m[@"shadow-blur"];
}

static void Markers(CGContextRef c, NSArray *run, CGFloat unit) {
  NSDictionary *first = run.firstObject;
  NSColor *color = ShatterColor(first[@"color"] ?: @"#FFE600");
  CGContextSetAlpha(c, MarkerOpacity(first) * color.alphaComponent);
  CGContextBeginTransparencyLayer(c, NULL);
  [[color colorWithAlphaComponent:1] set];
  for (NSDictionary *m in run) {
    CGContextSaveGState(c);
    CGRect bounds = ShatterRect(m);
    CGPoint center = m[@"points"] ? PathCenter(m[@"points"]) : CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    Rotate(c, center, [m[@"rotate"] doubleValue]);
    if (m[@"points"]) Freehand(m, Number(m, @"width", unit * 4));
    else CGContextFillRect(c, bounds);
    CGContextRestoreGState(c);
  }
  CGContextEndTransparencyLayer(c);
}

static NSArray *MarkLayers(NSArray *marks, NSDictionary *edit, ShatterError error) {
  NSMutableArray *layers = [NSMutableArray array], *spots = [NSMutableArray array];
  NSMutableArray *covers = [NSMutableArray array];
  for (NSDictionary *m in marks)
    if ([m[@"kind"] isEqual:@"redact"] && ![m[@"hidden"] boolValue]) [covers addObject:m];
  NSUInteger painted = 0;
  NSArray *masks = CropMasks(edit);
  NSDictionary *crop = edit[@"crop"];
  NSInteger n = 0;
  for (NSDictionary *m in marks) {
    NSString *kind = m[@"kind"];
    if (![Kinds() containsObject:kind]) {
      *error = ShatterRefusal(@"usage", [NSString stringWithFormat:@"Unknown mark kind %@.", kind]);
      return NULL;
    }
    NSMutableDictionary *layer = [m mutableCopy];
    if ([kind isEqual:@"step"]) {
      n = m[@"n"] ? [m[@"n"] integerValue] : n + 1;
      layer[@"n"] = @(n);
    }
    if ([m[@"hidden"] boolValue] || [kind isEqual:@"cut"]) continue;
    if ([kind isEqual:@"redact"]) painted++;
    if ([kind isEqual:@"magnify"] || [kind isEqual:@"erase"] || [kind isEqual:@"blur"] || [kind isEqual:@"pixelate"]) {
      if (crop && (!crop[@"points"] || masks.count)) {
        layer[@"sourceCrop"] = crop;
        layer[@"sourceMasks"] = masks;
      }
      if (painted < covers.count) {
        layer[@"covers"] = covers;
        layer[@"painted"] = @(painted);
      }
    }
    if ([kind isEqual:@"spotlight"]) {
      if (!spots.count) [layers addObject:@{@"spots":spots}];
      [spots addObject:m];
    } else if (GroupMarker(m)) {
      NSDictionary *last = layers.lastObject;
      NSMutableArray *run = last[@"markers"];
      NSDictionary *prior = run ? run.lastObject : last;
      if (GroupMarker(prior) && [(prior[@"color"] ?: @"#FFE600") isEqual:(m[@"color"] ?: @"#FFE600")] &&
          MarkerOpacity(prior) == MarkerOpacity(m)) {
        if (!run) {
          run = [NSMutableArray arrayWithObject:last];
          layers[layers.count-1] = @{@"markers":run};
        }
        [run addObject:m];
      } else [layers addObject:m];
    } else {
      if ([kind isEqual:@"image"]) layer[@"stamp"] = Stamp(m[@"path"]) ?: @"";
      [layers addObject:layer];
    }
  }
  return layers;
}

static BOOL PaintLayer(CGContextRef c, NSDictionary *layer, CGFloat unit, ShatterError error) {
  NSArray *covers = layer[@"covers"];
  if (covers.count) {
    CGRect source = CGRectInset(CGRectIntegral(ShatterRect(layer)), -2, -2);
    for (NSUInteger i = [layer[@"painted"] unsignedIntegerValue]; i < covers.count; i++) {
      NSDictionary *cover = covers[i];
      if (![cover[@"rotate"] doubleValue] && ![layer[@"rotate"] doubleValue] &&
          !CGRectIntersectsRect(source, CGRectIntegral(ShatterRect(cover)))) continue;
      CGContextSaveGState(c);
      BOOL ok = Paint(c, cover, unit, error);
      CGContextRestoreGState(c);
      if (!ok) return NO;
    }
  }
  if (layer[@"spots"]) Spotlights(c, layer[@"spots"]);
  else if (layer[@"markers"]) Markers(c, layer[@"markers"], unit);
  else return Paint(c, layer, unit, error);
  return YES;
}

CGImageRef ShatterMarkedImage(CGImageRef source, size_t w, size_t h, NSArray *marks, BOOL preserveAlpha) {
  CGContextRef c = Canvas(w,h);
  if (!c) return NULL;
  CGContextSetInterpolationQuality(c,kCGInterpolationNone);
  Draw(c,source,CGRectMake(0,0,w,h));
  NSData *original = preserveAlpha && marks.count ? Snapshot(c) : nil;
  CGFloat unit = MAX(2, round(MIN(w,h)/200.0));
  [NSGraphicsContext saveGraphicsState];
  NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
  NSError *error = nil;
  NSArray *layers = MarkLayers(marks, nil, &error);
  for (NSDictionary *layer in layers) {
    CGContextSaveGState(c);
    BOOL painted = PaintLayer(c, layer, unit, &error);
    CGContextRestoreGState(c);
    if (!painted) break;
  }
  [NSGraphicsContext restoreGraphicsState];
  if (original && !error) PreserveAlpha(c,original);
  CGImageRef result = error ? NULL : CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  return result;
}

NSDictionary *ShatterDraftField(NSDictionary *mark) {
  CGFloat size = [mark[@"size"] doubleValue];
  if ([mark[@"kind"] isEqual:@"emoji"]) {
    NSDictionary *attributes;
    NSRect content = EmojiBox(mark,size,&attributes);
    content.size.width += 1;
    content.size.height += 1;
    return @{@"content":[NSValue valueWithRect:content],@"attributes":attributes};
  }
  NSDictionary *field;
  Label(NULL,mark,size,ShatterColor(mark[@"color"]),&field);
  return field;
}

void ShatterDrawDraft(CGImageRef base, NSDictionary *mark) {
  CGContextRef c = NSGraphicsContext.currentContext.CGContext;
  if ([mark[@"kind"] isEqual:@"magnify"]) {
    CGRect source = ShatterRect(mark);
    CGImageRef patch = CGImageCreateWithImageInRect(base, source);
    if (!patch) return;
    CGPoint to = ReadPoint(mark[@"to"]);
    CGFloat w = source.size.width * [mark[@"zoom"] doubleValue], h = source.size.height * [mark[@"zoom"] doubleValue];
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    Draw(c, patch, CGRectMake(to.x - w / 2, to.y - h / 2, w, h));
    CGImageRelease(patch);
    return;
  }
  if ([mark[@"kind"] isEqual:@"spotlight"] || [mark[@"kind"] isEqual:@"erase"]) {
    CGContextSetRGBStrokeColor(c, 1, .23, .19, 1);
    CGContextStrokeRectWithWidth(c, ShatterRect(mark), 2);
    return;
  }
  if ([mark[@"kind"] isEqual:@"pixelate"] || [mark[@"kind"] isEqual:@"blur"]) {
    CGRect r = ShatterRect(mark);
    CGImageRef patch = CGImageCreateWithImageInRect(base,r);
    if (!patch) return;
    NSMutableDictionary *local = [mark mutableCopy];
    local[@"x"] = local[@"y"] = @0;
    CGImageRef result = ShatterMarkedImage(patch,CGImageGetWidth(patch),CGImageGetHeight(patch),@[local],NO);
    CGImageRelease(patch);
    if (result) {
      Draw(c,result,r);
      CGImageRelease(result);
    }
  } else {
    NSError *error = nil;
    Paint(c,mark,MAX(2,round(MIN(CGImageGetWidth(base),CGImageGetHeight(base))/200.0)),&error);
  }
}

static CGContextRef SmartPadding(CGImageRef image, NSDictionary *back, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGContextRef source = Canvas(w,h);
  if (!source) {
    *error = ShatterRefusal(@"refused", @"The picture is too large to measure.");
    return NULL;
  }
  Draw(source,image,CGRectMake(0,0,w,h));
  const uint32_t *pixels = CGBitmapContextGetData(source);
  uint32_t corners[] = {pixels[0], pixels[w-1], pixels[(h-1)*w], pixels[h*w-1]};
  uint32_t color = 0;
  int best = 1;
  for (int i = 0; i < 4; i++) {
    int matches = 0;
    for (int j = 0; j < 4; j++) matches += corners[i] == corners[j];
    if (matches > best) { best = matches; color = corners[i]; }
  }
  size_t left = w, top = h, right = w, bottom = h;
  for (size_t y = 0; y < h; y++) {
    for (size_t x = 0; x < w; x++) {
      if (pixels[y*w+x] == color) continue;
      left = MIN(left,x);
      right = MIN(right,w-1-x);
      top = MIN(top,y);
      bottom = MIN(bottom,h-1-y);
    }
  }
  if (left == w) left = top = right = bottom = 0;
  size_t pad = round(Number(back,@"pad",MAX(MAX(left,right),MAX(top,bottom))));
  left = pad > left ? pad-left : 0;
  right = pad > right ? pad-right : 0;
  top = pad > top ? pad-top : 0;
  bottom = pad > bottom ? pad-bottom : 0;
  if (!left && !right && !top && !bottom) return source;
  size_t width = w+left+right, height = h+top+bottom;
  CGContextRef result = Canvas(width,height);
  if (result) {
    uint32_t *dst = CGBitmapContextGetData(result);
    for (size_t i = 0; i < width*height; i++) dst[i] = color;
    for (size_t y = 0; y < h; y++) memcpy(dst+(y+top)*width+left,pixels+y*w,w*4);
  } else *error = ShatterRefusal(@"refused", @"The padded picture is too large.");
  CGContextRelease(source);
  return result;
}

static CGContextRef Backdrop(CGImageRef image, NSDictionary *back, ShatterError error) {
  if ([back[@"kind"] isEqual:@"smart"]) return SmartPadding(image, back, error);
  CGFloat pad = round(Number(back, @"pad", 64));
  CGFloat radius = Number(back, @"radius", 12);
  CGRect outer = CGRectMake(0, 0, CGImageGetWidth(image) + pad * 2, CGImageGetHeight(image) + pad * 2);
  if (pad < 0 || pad > 32768) {
    *error = ShatterRefusal(@"usage", @"Choose backdrop padding from 0 to 32768.");
    return NULL;
  }
  CGContextRef result = Canvas(outer.size.width, outer.size.height);
  if (!result) {
    *error = ShatterRefusal(@"refused", @"The backdrop is too large.");
    return NULL;
  }
  NSArray *colors = back[@"colors"] ?: @[@"#1E1E2E", @"#45475A"];
  if ([back[@"kind"] isEqual:@"gradient"] && colors.count > 1) {
    Gradient(result, colors, CGPointZero, CGPointMake(outer.size.width, outer.size.height));
  } else {
    CGContextSetFillColorWithColor(result, ShatterColor(back[@"color"] ?: colors.firstObject).CGColor);
    CGContextFillRect(result, outer);
  }
  CGRect frame = CGRectInset(outer, pad, pad);
  CGFloat rad = MIN(radius, MIN(frame.size.width, frame.size.height) / 2);
  CGPathRef border = CGPathCreateWithRoundedRect(frame, rad, rad, NULL);
  CGFloat shadow = Number(back, @"shadow", 0.4);
  if (shadow > 0 && pad > 0) {
    CGContextSaveGState(result);
    CGContextAddRect(result, outer);
    CGContextAddPath(result, border);
    CGContextEOClip(result);
    Shadow(result, pad * 0.46, shadow);
    CGContextSetRGBFillColor(result, 0, 0, 0, 1);
    CGContextAddPath(result, border);
    CGContextFillPath(result);
    CGContextRestoreGState(result);
  }
  CGContextAddPath(result, border);
  CGContextClip(result);
  CGPathRelease(border);
  Draw(result, image, frame);
  return result;
}

static void JoinEdge(CGContextRef c, CGFloat at, CGFloat length, BOOL vertical, NSString *style) {
  if (!style || [style isEqual:@"straight"]) return;
  BOOL wave = [style isEqual:@"waved"];
  BOOL teeth = [style isEqual:@"sawtooth"];
  CGMutablePathRef path = CGPathCreateMutable();
  uint32_t seed = 73;
  for (NSInteger i = 0; i <= length + 3; i += wave ? 1 : 3) {
    seed = 1664525u * seed + 1013904223u;
    CGFloat shift = wave ? 4 * sin(i * M_PI / 20) : (seed >> 24) / 32.0 - 4;
    if (teeth) shift = abs((int)(i % 24) - 12) - 6;
    CGFloat x = vertical ? at + shift : i, y = vertical ? i : at + shift;
    if (!i) CGPathMoveToPoint(path,NULL,x,y);
    else CGPathAddLineToPoint(path,NULL,x,y);
  }
  CGContextSetLineJoin(c,kCGLineJoinRound);
  CGContextSetRGBStrokeColor(c,0,0,0,0.45);
  CGContextSetLineWidth(c,6);
  CGContextAddPath(c,path);
  CGContextStrokePath(c);
  CGContextSetRGBStrokeColor(c,1,1,1,1);
  CGContextSetLineWidth(c,4);
  CGContextAddPath(c,path);
  CGContextStrokePath(c);
  CGPathRelease(path);
}

static CGImageRef CutStrips(CGImageRef source, NSArray *cuts, NSInteger offset, BOOL vertical, ShatterError error) {
  NSInteger w = CGImageGetWidth(source), h = CGImageGetHeight(source);
  NSInteger length = vertical ? w : h;
  NSMutableIndexSet *removed = [NSMutableIndexSet indexSet];
  NSMutableDictionary *styles = [NSMutableDictionary dictionary];
  for (NSDictionary *m in cuts) {
    if ((m[@"x"] != nil) != vertical) continue;
    NSInteger start = [m[vertical ? @"x" : @"y"] integerValue] - offset;
    NSInteger end = MIN(length, start + [m[vertical ? @"w" : @"h"] integerValue]);
    start = MAX(0,start);
    if (start >= end) continue;
    [removed addIndexesInRange:NSMakeRange(start,end-start)];
    styles[@(start)] = m[@"edge"] ?: @"straight";
  }
  if (!removed.count) return CGImageRetain(source);
  if (removed.count == length) {
    *error = ShatterRefusal(@"usage",@"Leave some of the cropped picture outside the cuts.");
    return NULL;
  }
  CGContextRef c = Canvas(vertical ? w-removed.count : w, vertical ? h : h-removed.count);
  if (!c) {
    *error = ShatterRefusal(@"failed",@"Could not allocate the cut picture.");
    return NULL;
  }
  __block NSUInteger from = 0, to = 0;
  void (^copyUntil)(NSUInteger) = ^(NSUInteger end) {
    if (end <= from) return;
    CGContextSaveGState(c);
    CGContextClipToRect(c,vertical ? CGRectMake(to,0,end-from,h) : CGRectMake(0,to,w,end-from));
    CGFloat delta = (CGFloat)to - from;
    Draw(c,source,CGRectMake(vertical ? delta : 0,vertical ? 0 : delta,w,h));
    CGContextRestoreGState(c);
    to += end - from;
  };
  [removed enumerateRangesUsingBlock:^(NSRange strip, BOOL *stop) {
    copyUntil(strip.location);
    from = NSMaxRange(strip);
  }];
  copyUntil(length);
  __block NSUInteger skipped = 0;
  [removed enumerateRangesUsingBlock:^(NSRange strip, BOOL *stop) {
    if (strip.location && NSMaxRange(strip) < length)
      JoinEdge(c,strip.location-skipped,vertical ? h : w,vertical,styles[@(strip.location)]);
    skipped += strip.length;
  }];
  CGImageRef result = CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  return result;
}

static CGImageRef Perspective(CGImageRef image, NSArray *points, ShatterError error) {
  CGFloat height = CGImageGetHeight(image);
  NSMutableDictionary *params = [NSMutableDictionary dictionary];
  NSArray *names = @[@"inputTopLeft",@"inputTopRight",@"inputBottomRight",@"inputBottomLeft"];
  for (NSUInteger i = 0; i < 4; i++) {
    CGPoint point = Pair(points[i]);
    params[names[i]] = [CIVector vectorWithX:point.x Y:height-point.y];
  }
  CIImage *source = [CIImage imageWithCGImage:image];
  CIImage *corrected = [source imageByApplyingFilter:@"CIPerspectiveCorrection" withInputParameters:params];
  CGRect rect = CGRectIntegral(corrected.extent);
  if (!corrected || !isfinite(rect.size.width) || !isfinite(rect.size.height) || CGRectIsEmpty(rect) ||
      rect.size.width * rect.size.height > 134217728) {
    *error = ShatterRefusal(@"refused", @"Choose a perspective crop within 128 megapixels.");
    return NULL;
  }
  CIContext *context = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO}];
  CGImageRef result = [context createCGImage:corrected fromRect:rect];
  if (!result) *error = ShatterRefusal(@"failed", @"Could not straighten the crop.");
  return result;
}

static CGContextRef Finish(CGContextRef c, NSDictionary *edit, ShatterError error) {
  CGRect bounds = CGRectMake(0, 0, CGBitmapContextGetWidth(c), CGBitmapContextGetHeight(c));
  NSDictionary *region = edit[@"crop"];
  NSArray *masks = CropMasks(edit);
  NSArray *corners = masks.count ? nil : region[@"points"];
  CGRect crop = region && !corners ? Inside(ShatterRect(region)) : bounds;
  NSArray *effects = edit[@"effects"];
  NSDictionary *back = edit[@"backdrop"];
  if (effects && ![effects isKindOfClass:NSArray.class]) {
    *error = ShatterRefusal(@"usage", @"Give effects as an ordered array.");
    return NULL;
  }
  if (CGRectIsEmpty(crop) || !CGRectContainsRect(bounds, crop)) {
    *error = ShatterRefusal(@"usage", @"Keep at least one whole pixel inside the original picture.");
    return NULL;
  }
  NSMutableArray *cuts = [NSMutableArray array];
  for (NSDictionary *m in edit[@"marks"])
    if ([m[@"kind"] isEqual:@"cut"] && ![m[@"hidden"] boolValue]) [cuts addObject:m];
  if (!masks.count && !corners && !cuts.count && !back && !effects.count && CGRectEqualToRect(crop, bounds)) return CGContextRetain(c);
  CGImageRef image = CGBitmapContextCreateImage(c);
  if (image && (masks.count || !CGRectEqualToRect(crop, bounds))) {
    CGImageRef cropped = ShatterCropImage(image, crop, masks);
    CGImageRelease(image);
    image = cropped;
  }
  if (!image) {
    *error = ShatterRefusal(@"failed", @"Could not read the composite pixels.");
    return NULL;
  }
  if (corners) {
    CGImageRef corrected = Perspective(image, corners, error);
    CGImageRelease(image);
    if (!corrected) return NULL;
    image = corrected;
  }
  if (cuts.count) {
    for (int axis = 0; axis < 2; axis++) {
      CGImageRef trimmed = CutStrips(image,cuts,axis ? crop.origin.y : crop.origin.x,!axis,error);
      CGImageRelease(image);
      if (!trimmed) return NULL;
      image = trimmed;
    }
  }
  if (effects.count) {
    CGContextRef filtered = ShatterApplyEffects(image, effects, error);
    CGImageRelease(image);
    if (!filtered || !back) return filtered;
    image = CGBitmapContextCreateImage(filtered);
    CGContextRelease(filtered);
    if (!image) {
      *error = ShatterRefusal(@"failed", @"Could not read the filtered picture.");
      return NULL;
    }
  }
  CGContextRef result;
  if (back) {
    result = Backdrop(image, back, error);
  } else {
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    result = Canvas(width, height);
    if (result) Draw(result, image, CGRectMake(0, 0, width, height));
    else *error = ShatterRefusal(@"refused", @"The composite is too large.");
  }
  CGImageRelease(image);
  return result;
}

static NSString *Stamp(NSString *path) {
  struct stat s;
  if (!path.length || stat(path.fileSystemRepresentation, &s) != 0 || !S_ISREG(s.st_mode)) return nil;
  return [NSString stringWithFormat:@"%@:%d:%llu:%lld:%ld:%ld:%ld:%ld", path, s.st_dev, s.st_ino, s.st_size,
          s.st_mtimespec.tv_sec, s.st_mtimespec.tv_nsec, s.st_ctimespec.tv_sec, s.st_ctimespec.tv_nsec];
}

@interface SHComposite : NSObject {
  NSData *base, *prefix;
  NSArray *previous;
  NSUInteger w, h, depth;
}
@end

@implementation SHComposite
- (instancetype)initWithImage:(CGImageRef)image {
  self = [super init];
  if (!self) return nil;
  w = CGImageGetWidth(image);
  h = CGImageGetHeight(image);
  CGContextRef decoded = Canvas(w, h);
  if (!decoded) return nil;
  Draw(decoded, image, CGRectMake(0, 0, w, h));
  base = [[NSData alloc] initWithBytesNoCopy:CGBitmapContextGetData(decoded) length:w * h * 4
                         deallocator:^(void *bytes, NSUInteger length) { CGContextRelease(decoded); }];
  return self;
}

- (CGContextRef)paint:(NSDictionary *)edit cache:(BOOL)cache error:(ShatterError)error {
  NSArray *layers = MarkLayers(edit[@"marks"], edit, error);
  if (!layers) return NULL;
  NSDictionary *outset = edit[@"outset"];
  size_t left = [outset[@"left"] unsignedIntegerValue], top = [outset[@"top"] unsignedIntegerValue];
  size_t width = w + left + [outset[@"right"] unsignedIntegerValue];
  size_t height = h + top + [outset[@"bottom"] unsignedIntegerValue];
  BOOL expanded = width != w || height != h;
  NSUInteger common = 0;
  while (common < MIN(layers.count, previous.count) && [previous[common] isEqual:layers[common]]) common++;
  NSUInteger target = layers.count ? MIN(layers.count - 1, common) : 0;
  if (!previous.count) target = layers.count ? layers.count - 1 : 0;
  if (!cache || expanded || base.length > 96 * 1024 * 1024) target = 0;
  BOOL reuse = !expanded && prefix && common >= depth && target >= depth;
  NSUInteger start = reuse ? depth : 0;
  CGContextRef c = Canvas(width, height);
  if (!c) {
    *error = ShatterRefusal(@"refused", @"The composite is too large.");
    return NULL;
  }
  if (expanded) {
    CGContextClearRect(c, CGRectMake(0, 0, width, height));
    uint8_t *dest = CGBitmapContextGetData(c);
    const uint8_t *source = base.bytes;
    for (size_t y = 0; y < h; y++)
      memcpy(dest + ((y + top) * width + left) * 4, source + y * w * 4, w * 4);
  } else {
    memcpy(CGBitmapContextGetData(c), (reuse ? prefix : base).bytes, base.length);
  }
  CGFloat unit = MAX(2, round(MIN(w, h) / 200.0));
  [NSGraphicsContext saveGraphicsState];
  NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
  BOOL ok = YES;
  NSData *next = target == start && reuse ? prefix : nil;
  @try {
    for (NSUInteger i = start; i < layers.count; i++) {
      if (i == target && target && !next) next = Snapshot(c);
      NSDictionary *m = layers[i];
      CGContextSaveGState(c);
      ok = PaintLayer(c, m, unit, error);
      CGContextRestoreGState(c);
      if (!ok) break;
    }
    if (ok) {
      if (cache && !expanded) {
        previous = layers;
        prefix = next;
        depth = target;
      }
      if (layers.count && [edit[@"preserve_alpha"] boolValue]) PreserveAlphaRegion(c, base, w, h, left, top);
    }
    return ok ? CGContextRetain(c) : NULL;
  } @finally {
    [NSGraphicsContext restoreGraphicsState];
    CGContextRelease(c);
  }
}

@end

static CGContextRef Composite(NSString *path, NSDictionary *edit, ShatterError error) {
  static NSString *key;
  static SHComposite *stored;
  NSString *stamp = Stamp(path);
  if (!stamp) {
    *error = ShatterRefusal(@"not-found", @"The original picture was not found.");
    return NULL;
  }
  if (![key isEqual:stamp]) {
    CGImageRef image = Decode(path, error);
    if (!image) return NULL;
    SHComposite *decoded = [[SHComposite alloc] initWithImage:image];
    CGImageRelease(image);
    if (!decoded) {
      ShatterFail(error, @"refused", @"The composite is too large.");
      return NULL;
    }
    if (![stamp isEqual:Stamp(path)]) {
      ShatterFail(error, @"conflict", @"The original picture changed while rendering.");
      return NULL;
    }
    key = stamp;
    stored = decoded;
  }
  return [stored paint:edit cache:YES error:error];
}

static BOOL InRange(id value, double min, double max) {
  if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return NO;
  double number = [value doubleValue];
  return number >= min && number <= max;
}

static BOOL PointNumber(id value) {
  return InRange(value,-1000000,1000000);
}

static NSString *BadGeometry(NSDictionary *shape, BOOL backdrop) {
  if (![shape isKindOfClass:NSDictionary.class]) return @"object";
  for (NSString *key in @[@"x",@"y",@"x2",@"y2",@"rotate"]) {
    if (shape[key] && !PointNumber(shape[key])) return key;
  }
  for (NSString *key in @[@"w",@"h"]) {
    if (shape[key] && (!InRange(shape[key],0,131072) || [shape[key] doubleValue] == 0)) return key;
  }
  for (NSString *key in @[@"width",@"pad",@"radius"]) {
    if (shape[key] && !InRange(shape[key],0,32768)) return key;
  }
  for (NSString *key in @[@"size",@"zoom",@"n"]) {
    double max = [key isEqual:@"size"] ? 8192 : [key isEqual:@"zoom"] ? 100 : 999999;
    if (shape[key] && (!InRange(shape[key],0,max) || (![key isEqual:@"n"] && [shape[key] doubleValue] == 0))) return key;
  }
  for (NSString *key in backdrop ? @[@"opacity",@"dim",@"shadow"] : @[@"opacity",@"dim"]) {
    if (shape[key] && !InRange(shape[key],0,1)) return key;
  }
  for (NSString *key in @[@"bend",@"tip",@"to"]) {
    id point = shape[key];
    if (point && (![point isKindOfClass:NSDictionary.class] || !PointNumber(point[@"x"]) || !PointNumber(point[@"y"]))) return key;
  }
  if (shape[@"sides"] && !InRange(shape[@"sides"],3,128)) return @"sides";
  for (NSString *key in @[@"shadow-x",@"shadow-y"])
    if (shape[key] && !InRange(shape[key],-8192,8192)) return key;
  if (shape[@"shadow-blur"] && !InRange(shape[@"shadow-blur"],0,1024)) return @"shadow-blur";
  id points = shape[@"points"];
  if (points) {
    if (![points isKindOfClass:NSArray.class] || [points count] < 2) return @"points";
    for (id pair in points) {
      if (![pair isKindOfClass:NSArray.class] || [pair count] != 2 || !PointNumber(pair[0]) || !PointNumber(pair[1])) return @"points";
    }
  }
  id dash = shape[@"dash"];
  if ([dash isKindOfClass:NSArray.class]) {
    if (![dash count] || [dash count] > 32) return @"dash";
    for (id value in dash) if (!InRange(value,0,1000000) || [value doubleValue] == 0) return @"dash";
  } else if (dash && CFGetTypeID((__bridge CFTypeRef)dash) != CFBooleanGetTypeID()) return @"dash";
  return nil;
}

static NSString *RenderProblem(NSDictionary *input, NSDictionary *edit) {
  if (![edit isKindOfClass:NSDictionary.class]) return @"Give a JSON edit document.";
  NSArray *marks = edit[@"marks"];
  if (marks && ![marks isKindOfClass:NSArray.class]) return @"Give marks as an array.";
  for (NSDictionary *mark in marks) {
    NSString *bad = BadGeometry(mark,NO);
    if (bad) return [NSString stringWithFormat:@"Invalid mark field %@.",bad];
    if (mark[@"note"] && (![mark[@"note"] isKindOfClass:NSString.class] ||
        ![mark[@"note"] length] || [mark[@"note"] lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 240 ||
        ![@[@"arrow",@"line",@"rect",@"ellipse"] containsObject:mark[@"kind"] ?: @""]))
      return @"Use a note up to 240 bytes on an arrow, line, rectangle or ellipse.";
    if ([mark[@"kind"] isEqual:@"emoji"] && (![mark[@"text"] isKindOfClass:NSString.class] || ![mark[@"text"] length]))
      return @"Give emoji a text character.";
    if ([mark[@"kind"] isEqual:@"cut"]) {
      BOOL vertical = mark[@"x"] != nil;
      if (vertical ? (!mark[@"w"] || mark[@"y"] || mark[@"h"]) : (!mark[@"y"] || !mark[@"h"] || mark[@"w"]))
        return @"Give cut either x and w or y and h.";
      if (mark[@"edge"] && ![@[@"straight",@"torn",@"waved",@"sawtooth"] containsObject:mark[@"edge"]]) return @"Invalid cut edge.";
    }
  }
  for (NSString *key in @[@"crop",@"backdrop"]) {
    if (!edit[key]) continue;
    NSString *bad = BadGeometry(edit[key],[key isEqual:@"backdrop"]);
    if (bad) return [NSString stringWithFormat:@"Invalid %@ field %@.",key,bad];
  }
  NSDictionary *crop = edit[@"crop"];
  NSArray *earlier = edit[@"crop_masks"];
  if (earlier && (![earlier isKindOfClass:NSArray.class] || earlier.count > 15 || !crop))
    return @"Give the crop and up to 15 earlier outlines.";
  for (NSDictionary *mask in CropMasks(edit)) {
    if (BadGeometry(mask, NO)) return @"Give a valid crop outline.";
    if ([mask[@"shape"] isEqual:@"freehand"]) {
      if ([mask[@"points"] count] < 3 || [mask[@"points"] count] > 4096) return @"Give a freehand crop 3 to 4096 points.";
    } else if (![mask[@"shape"] isEqual:@"ellipse"] || mask[@"points"]) {
      return @"Choose an ellipse or freehand crop.";
    }
  }
  if (!crop[@"shape"] && crop[@"points"] && ([crop[@"points"] count] != 4 || earlier.count)) return @"Give four crop corners.";
  NSDictionary *outset = edit[@"outset"];
  if (outset && ![outset isKindOfClass:NSDictionary.class]) return @"Give a canvas margin object.";
  for (NSString *key in outset) {
    if (![@[@"left", @"top", @"right", @"bottom"] containsObject:key] ||
        !InRange(outset[key], 0, 8192) || [outset[key] doubleValue] != floor([outset[key] doubleValue]))
      return @"Keep each canvas margin within 8192 whole pixels.";
  }
  if (input[@"quality"] && !InRange(input[@"quality"],0,100)) return @"Choose a quality from 0 to 100.";
  return nil;
}

static CGContextRef Notes(CGContextRef picture, NSArray *marks, ShatterError error) {
  NSMutableArray<NSDictionary *> *noted = [NSMutableArray array];
  for (NSDictionary *mark in marks) {
    if (mark[@"note"] && ![mark[@"hidden"] boolValue]) [noted addObject:mark];
  }
  if (!noted.count) return CGContextRetain(picture);
  size_t w = CGBitmapContextGetWidth(picture), h = CGBitmapContextGetHeight(picture);
  size_t width = MAX(w, 140);
  CGFloat size = MIN(32, MAX(14, round(w / 65.0)));
  CGFloat pad = ceil(size / 2);
  NSFont *font = [NSFont systemFontOfSize:size weight:NSFontWeightMedium];
  NSDictionary *attrs = @{NSFontAttributeName:font, NSForegroundColorAttributeName:NSColor.whiteColor};
  NSStringDrawingOptions options = NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading;
  NSMutableArray<NSNumber *> *heights = [NSMutableArray array];
  CGFloat height = h + pad;
  for (NSDictionary *mark in noted) {
    NSString *text = mark[@"note"];
    CGFloat rows = ceil([text boundingRectWithSize:NSMakeSize(width - 4 * pad, CGFLOAT_MAX) options:options attributes:attrs].size.height);
    [heights addObject:@(rows)];
    height += rows + pad;
  }
  CGContextRef canvas = Canvas(width, (size_t)height);
  if (!canvas) {
    *error = ShatterRefusal(@"refused", @"Use fewer notes or a smaller picture.");
    return NULL;
  }
  CGImageRef pixels = CGBitmapContextCreateImage(picture);
  if (!pixels) {
    CGContextRelease(canvas);
    *error = ShatterRefusal(@"failed", @"Could not read the picture for notes.");
    return NULL;
  }
  Draw(canvas, pixels, CGRectMake(0, 0, w, h));
  CGImageRelease(pixels);
  CGContextSetRGBFillColor(canvas, .08, .09, .11, 1);
  CGContextFillRect(canvas, CGRectMake(0, h, width, height - h));
  [NSGraphicsContext saveGraphicsState];
  NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:canvas flipped:YES];
  CGFloat y = h + pad;
  for (NSUInteger i = 0; i < noted.count; i++) {
    NSDictionary *mark = noted[i];
    CGFloat rows = heights[i].doubleValue;
    [ShatterColor(mark[@"color"] ?: @"#FF3B30") setFill];
    CGContextFillRect(canvas, CGRectMake(pad, y, 3, rows));
    [mark[@"note"] drawWithRect:NSMakeRect(2 * pad, y, width - 4 * pad, rows + 1) options:options attributes:attrs];
    y += rows + pad;
  }
  [NSGraphicsContext restoreGraphicsState];
  return canvas;
}

static CGContextRef FinishComposite(CGContextRef canvas, NSDictionary *edit, ShatterError error) {
  if (!canvas) return NULL;
  CGContextRef finished = Finish(canvas, edit, error);
  CGContextRelease(canvas);
  if (!finished) return NULL;
  CGContextRef result = Notes(finished, edit[@"marks"], error);
  CGContextRelease(finished);
  return result;
}

CGImageRef ShatterRenderFrame(CGImageRef frame, NSDictionary *edit, ShatterError failure) {
  SHComposite *decoded = [[SHComposite alloc] initWithImage:frame];
  if (!decoded) {
    ShatterFail(failure, @"refused", @"The composite is too large.");
    return NULL;
  }
  CGContextRef result = FinishComposite([decoded paint:edit cache:NO error:failure], edit, failure);
  if (!result) return NULL;
  CGImageRef next = CGBitmapContextCreateImage(result);
  CGContextRelease(result);
  if (!next) ShatterFail(failure, @"failed", @"Could not read the animation frame.");
  return next;
}

static ShatterOp const Render = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"] ?: input[@"in"] ?: input[@"source"];
  NSString *out = input[@"out"];
  NSDictionary *edit = input[@"edit"] ?: input[@"document"] ?: input;
  if (![path isKindOfClass:NSString.class] || ![out isKindOfClass:NSString.class] || !path.length || !out.length) {
    return ShatterFail(error, @"usage", @"Give the original path and an out path.");
  }
  NSString *problem = RenderProblem(input,edit);
  if (problem) return ShatterFail(error, @"usage",problem);
  struct stat a, b;
  if ([path.stringByResolvingSymlinksInPath isEqual:out.stringByResolvingSymlinksInPath] ||
      (!stat(path.fileSystemRepresentation, &a) && !stat(out.fileSystemRepresentation, &b) && a.st_dev == b.st_dev && a.st_ino == b.st_ino)) {
    return ShatterFail(error, @"conflict", @"The output must be separate from the original.");
  }
  NSString *format = [input[@"format"] ?: out.pathExtension lowercaseString];
  if (!format.length) format = @"png";
  if ([format isEqual:@"jpg"]) format = @"jpeg";
  BOOL raw = [format isEqual:@"bgra"];
  if (!raw && !ShatterPictureOptions(input, NO, error)) return nil;
  if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The picture request was canceled.");
  CGContextRef c;
  static NSObject *lock;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ lock = [NSObject new]; });
  @synchronized (lock) {
    c = Composite(path, edit, error);
  }
  c = FinishComposite(c, edit, error);
  if (!c) return nil;
  size_t w = CGBitmapContextGetWidth(c), h = CGBitmapContextGetHeight(c);
  if (!raw) {
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    if (!image) return ShatterFail(error, @"failed", @"Could not read the picture pixels.");
    NSDictionary *reply = [input[@"motion"] boolValue] ? ShatterWriteEditedAnimation(image, input,
        ^CGImageRef(CGImageRef frame, ShatterError failure) {
          return ShatterRenderFrame(frame, edit, failure);
        }, error) : ShatterWritePicture(image, input, error);
    NSDictionary *thumbnail = input[@"thumbnail"];
    if (reply && thumbnail && !ShatterWritePicture(image, thumbnail, error)) reply = nil;
    if (image) CGImageRelease(image);
    return reply;
  }
  NSData *bytes = [NSData dataWithBytesNoCopy:CGBitmapContextGetData(c) length:w * h * 4 freeWhenDone:NO];
  NSDataWritingOptions mode = [input[@"exclusive"] boolValue] ? NSDataWritingWithoutOverwriting : NSDataWritingAtomic;
  BOOL ok = ShatterWriteImageForRequest(bytes, out, mode, input, error);
  CGContextRelease(c);
  if (!ok) {
    if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
    return nil;
  }
  return @{@"path":out, @"out":out, @"format":format, @"w":@(w), @"h":@(h), @"bytes":@(bytes.length), @"stride":@(w * 4)};
};

void ShatterOpenRender(void) {
  ShatterRegister(@"render.measure", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSMutableDictionary *sizes = [NSMutableDictionary dictionary];
    for (NSDictionary *mark in input[@"marks"]) {
      BOOL emoji = [mark[@"kind"] isEqual:@"emoji"];
      if (!emoji && ![mark[@"kind"] isEqual:@"text"] && ![mark[@"kind"] isEqual:@"callout"]) continue;
      CGFloat size = [mark[@"size"] doubleValue];
      CGRect bounds = emoji ? EmojiBox(mark,size,NULL) : Label(NULL,mark,size,ShatterColor(mark[@"color"]),NULL);
      if ([input[@"bodies"] boolValue]) {
        sizes[mark[@"id"]] = @{@"w":@(bounds.size.width), @"h":@(bounds.size.height)};
        continue;
      }
      if (mark[@"tip"] && ![mark[@"tail"] isEqual:@NO])
        bounds = CGRectUnion(bounds, (CGRect){ReadPoint(mark[@"tip"]), {1,1}});
      CGRect r = ShatterRect(mark);
      CGFloat x = CGRectGetMidX(r), y = CGRectGetMidY(r);
      if (emoji) { x = r.origin.x + size/2; y = r.origin.y + size/2; }
      CGAffineTransform t = CGAffineTransformMakeTranslation(x, y);
      t = CGAffineTransformRotate(t, [mark[@"rotate"] doubleValue] * M_PI / 180);
      bounds = CGRectApplyAffineTransform(bounds, CGAffineTransformTranslate(t, -x, -y));
      sizes[mark[@"id"]] = @{@"x":@(bounds.origin.x), @"y":@(bounds.origin.y), @"w":@(bounds.size.width), @"h":@(bounds.size.height)};
    }
    return sizes;
  });
  ShatterRegister(@"render.kinds", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"kinds":Kinds()};
  });
  ShatterRegister(@"render", Render);
}
