#import "drawing.h"
#import "motion.h"

static BOOL Coordinate(id value) {
  if (![value isKindOfClass:NSNumber.class]) return NO;
  double number = [value doubleValue];
  return isfinite(number) && fabs(number) <= 134217728;
}

static NSRect Box(NSDictionary *v) {
  if (![v isKindOfClass:NSDictionary.class]) return NSZeroRect;
  for (NSString *key in @[@"x",@"y",@"w",@"h"]) if (!Coordinate(v[key])) return NSZeroRect;
  return ShatterRect(v);
}

static NSDictionary *Coordinates(NSRect r) {
  if (NSIsEmptyRect(r)) return @{};
  return @{@"x": @(r.origin.x), @"y": @(r.origin.y), @"w": @(r.size.width), @"h": @(r.size.height)};
}

static void SelectionTargets(NSArray *windows, NSRect bounds, NSMutableArray *targets, NSMutableArray *controls, BOOL live) {
  if (![windows isKindOfClass:NSArray.class]) return;
  for (NSDictionary *item in windows) {
    if (![item isKindOfClass:NSDictionary.class]) continue;
    if (item[@"onscreen"] && ![item[@"onscreen"] isEqual:@YES]) continue;
    if (item[@"layer"] && (!Coordinate(item[@"layer"]) || !ShatterWindowLevel([item[@"layer"] integerValue]))) continue;
    if (item[@"alpha"] && (!Coordinate(item[@"alpha"]) || [item[@"alpha"] doubleValue] <= 0)) continue;
    NSRect frame = NSIntegralRect(Box(item[@"bounds"] ?: item));
    NSRect rect = NSIntersectionRect(bounds,frame);
    if (NSIsEmptyRect(rect)) continue;
    if ([item[@"kind"] isEqual:@"control"]) {
      [controls addObject:[NSValue valueWithRect:rect]];
      continue;
    }
    NSMutableDictionary *target = [@{@"rect":Coordinates(rect), @"slot":@(targets.count + 1)} mutableCopy];
    if (!NSEqualRects(rect,frame)) target[@"frame"] = Coordinates(frame);
    for (NSString *key in @[@"app", @"title"]) {
      if ([item[key] isKindOfClass:NSString.class]) target[key] = item[key];
    }
    if (live) {
      target[@"id"] = item[@"id"];
      target[@"pid"] = item[@"pid"];
    } else if ([item[@"image"] isKindOfClass:NSString.class]) {
      target[@"image"] = item[@"image"];
    }
    [targets addObject:target];
  }
}

static NSRect ImagePixels(CGImageRef image) {
  return NSMakeRect(0,0,CGImageGetWidth(image),CGImageGetHeight(image));
}

static NSRect PictureBounds(CGImageRef image, NSRect canvas, CGFloat scale) {
  return NSMakeRect(canvas.origin.x,canvas.origin.y,CGImageGetWidth(image)/scale,CGImageGetHeight(image)/scale);
}

static NSRect PixelRect(NSRect r, NSRect canvas, CGFloat scale) {
  return NSMakeRect(round((r.origin.x - canvas.origin.x) * scale), round((r.origin.y - canvas.origin.y) * scale),
                    round(r.size.width * scale), round(r.size.height * scale));
}

static NSRect DesktopRect(NSRect r) {
  r.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(r);
  return r;
}

@class SHPickView;

@interface SHFrozen : NSObject {
  uint8_t _swatch[4];
  NSPoint _samplePosition;
  BOOL _hasSwatch;
}
@property NSString *source;
@property id image;
@property NSBitmapImageRep *pixels;
@property NSRect bounds;
@property NSRect extent;
@property CGFloat scale;
@property NSArray *targets;
@property NSArray *controls;
@property NSDictionary *selection;
@property NSArray<NSPanel *> *panels;
@property NSMutableArray<CALayer *> *backings;
@property NSArray<NSScreen *> *screens;
@property NSArray *displays;
@property NSDictionary *options;
@property NSRect restriction;
@property double nextDraw;
@property NSTimer *drawTimer;
@property BOOL moveQueued;
@property NSDictionary *pendingMove;
@property NSMutableArray *pendingSamples;
@property NSMutableArray *inputTrace;
@property SHPickView *fieldView;
- (void)redraw;
- (void)emitInput:(NSDictionary *)input;
- (void)flushPointer;
- (NSPoint)limited:(NSPoint)p;
@property NSString *token;
@property NSString *purpose;
@property NSString *afterSelect;
@property NSUInteger revision;
@property NSTimeInterval eventTime;
@property double drawMS;
@property NSArray *marks;
@property NSDictionary *ruler;
@property NSDictionary *hoverRun;
@property NSDictionary *picker;
@property NSDictionary *style;
@property NSDictionary *guides;
@property NSArray *regionHandles;
@property NSArray *controlRows;
@property BOOL trackDraft;
@property BOOL clipMarks;
@property BOOL pending;
@property NSUInteger replacing;
@property NSValue *barPointer;
@property NSString *pressedTool;
@property NSString *focusedTool;
@property NSRect focusDisplay;
@property NSValue *livePointer;
@property NSRunningApplication *previousApp;
@property id preview;
@property NSDictionary *windowFrame;
@property NSRect previewRect;
@property NSBezierPath *previewMask;
@property NSArray *drawn;
@end

static NSDictionary *DraftInfo(SHPickView *view);
static NSArray *Buttons(SHFrozen *f, NSRect screen);
static NSString *ButtonAt(NSArray *buttons, NSPoint point);
static SHFrozen *frozen;
static NSUInteger displayGeneration;

@implementation SHFrozen

- (void)redraw {
  if (!_panels.count || _drawTimer) return;
  NSInteger fps = [_options[@"overlay_fps"] integerValue];
  double now = NSProcessInfo.processInfo.systemUptime;
  if (fps && _nextDraw > now) {
    __weak SHFrozen *weakFrame = self;
    _drawTimer = [NSTimer timerWithTimeInterval:_nextDraw-now repeats:NO block:^(NSTimer *timer) {
      SHFrozen *frame = weakFrame;
      if (!frame || frame != frozen) return;
      frame.drawTimer = nil;
      ShatterCallback(^{ [frame redraw]; });
    }];
    [NSRunLoop.mainRunLoop addTimer:_drawTimer forMode:NSRunLoopCommonModes];
    return;
  }
  if (fps) _nextDraw = now + 1.0/fps;
  for (NSPanel *panel in _panels) panel.contentView.subviews.lastObject.needsDisplay = YES;
}

- (void)emitInput:(NSDictionary *)input {
  if (_inputTrace) {
    NSMutableDictionary *event = [input mutableCopy];
    event[@"event"] = @"overlay.input";
    [_inputTrace addObject:event];
  } else ShatterEmit(@"overlay.input",input);
}

- (void)flushPointer {
  _moveQueued = NO;
  if (_pendingMove && self == frozen) {
    if (_pendingSamples.count) {
      NSMutableDictionary *batch = [_pendingMove mutableCopy];
      batch[@"samples"] = _pendingSamples;
      [self emitInput:batch];
    } else [self emitInput:_pendingMove];
  }
  _pendingMove = nil;
  _pendingSamples = nil;
}

- (NSPoint)limited:(NSPoint)p {
  if (NSIsEmptyRect(_restriction)) return p;
  return NSMakePoint(MAX(NSMinX(_restriction),MIN(p.x,NSMaxX(_restriction)-1)),
                     MAX(NSMinY(_restriction),MIN(p.y,NSMaxY(_restriction)-1)));
}

- (NSRect)pixelsFor:(NSRect)r {
  return PixelRect(r,_bounds,_scale);
}

- (NSRect)pictureBounds {
  return _source ? PictureBounds((__bridge CGImageRef)_image,_bounds,_scale) : _bounds;
}

- (CGFloat)scaleFor:(NSRect)r {
  if (!_screens) return _scale;
  CGFloat scale = 0;
  for (NSScreen *screen in _screens) {
    if (NSIntersectsRect(r,DesktopRect(screen.frame))) scale = MAX(scale,screen.backingScaleFactor);
  }
  return MIN(_scale,scale);
}

- (BOOL)readPixels {
  if (_pixels) return YES;
  CGImageRef image = (__bridge CGImageRef)_image;
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  NSBitmapImageRep *pixels = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:w pixelsHigh:h bitsPerSample:8
    samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:4*w bitsPerPixel:32];
  if (!pixels.bitmapData) return NO;
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef c = CGBitmapContextCreate(pixels.bitmapData,w,h,8,w*4,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!c) return NO;
  CGContextSetBlendMode(c,kCGBlendModeCopy);
  CGContextDrawImage(c,CGRectMake(0,0,w,h),image);
  CGContextRelease(c);
  _pixels = pixels;
  return YES;
}

- (BOOL)includeWindow:(NSNumber *)slot {
  if (![_windowFrame[@"slot"] isEqual:slot]) return NO;
  CGImageRef image = (__bridge CGImageRef)_image;
  NSRect dest = [self pixelsFor:Box(_windowFrame[@"frame"])];
  CGImageRef window = (__bridge CGImageRef)_windowFrame[@"image"];
  if (NSEqualRects(dest,ImagePixels(image)) && NSEqualRects(dest,ImagePixels(window))) {
    _image = _windowFrame[@"image"];
  } else {
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef c = CGBitmapContextCreate(NULL,w,h,8,0,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!c) return NO;
    CGContextSetBlendMode(c,kCGBlendModeCopy);
    CGContextDrawImage(c,CGRectMake(0,0,w,h),image);
    dest.origin.y = h - NSMaxY(dest);
    CGContextDrawImage(c,dest,window);
    CGImageRef updated = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    if (!updated) return NO;
    _image = CFBridgingRelease(updated);
  }
  _pixels = nil;
  _hasSwatch = NO;
  _preview = nil;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (CALayer *layer in _backings) layer.contents = _image;
  [CATransaction commit];
  return YES;
}

- (const uint8_t *)sampleX:(NSInteger)x y:(NSInteger)y {
  if (_pixels) {
    x = MAX(0, MIN(x, _pixels.pixelsWide - 1));
    y = MAX(0, MIN(y, _pixels.pixelsHigh - 1));
    return _pixels.bitmapData + y * _pixels.bytesPerRow + x * 4;
  }
  CGImageRef image = (__bridge CGImageRef)_image;
  x = MAX(0, MIN(x, (NSInteger)CGImageGetWidth(image)-1));
  y = MAX(0, MIN(y, (NSInteger)CGImageGetHeight(image)-1));
  NSPoint at = NSMakePoint(x,y);
  if (_hasSwatch && NSEqualPoints(_samplePosition,at)) return _swatch;
  _hasSwatch = NO;
  memset(_swatch,0,sizeof(_swatch));
  CGImageRef sample = CGImageCreateWithImageInRect(image,CGRectMake(x,y,1,1));
  if (!sample) return _swatch;
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef c = CGBitmapContextCreate(_swatch,1,1,8,4,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (c) {
    CGContextSetBlendMode(c,kCGBlendModeCopy);
    CGContextDrawImage(c,CGRectMake(0,0,1,1),sample);
    CGContextRelease(c);
    _samplePosition = at;
    _hasSwatch = YES;
  }
  CGImageRelease(sample);
  return _swatch;
}

- (NSString *)colorAt:(NSPoint)p {
  const uint8_t *rgb = [self sampleX:p.x y:p.y];
  CGFloat alpha = MAX(1,rgb[3]);
  return [NSString stringWithFormat:@"#%02lX%02lX%02lX", lround(rgb[0]*255/alpha), lround(rgb[1]*255/alpha), lround(rgb[2]*255/alpha)];
}

- (NSInteger)boundary:(NSInteger)start across:(NSInteger)cross step:(NSInteger)step vertical:(BOOL)vertical {
  NSInteger reach = (vertical ? 220 : 480) * _scale;
  NSInteger end = vertical ? _pixels.pixelsHigh : _pixels.pixelsWide;
  for (NSInteger i = start; i >= 0 && i < end && labs(i - start) < reach; i += step) {
    int votes = 0;
    for (int d = -24; d <= 24; d += 4) {
      NSInteger j = cross + d * _scale;
      const uint8_t *a = vertical ? [self sampleX:j y:i] : [self sampleX:i y:j];
      const uint8_t *b = vertical ? [self sampleX:j y:i + step] : [self sampleX:i + step y:j];
      if (abs(a[0]-b[0]) + abs(a[1]-b[1]) + abs(a[2]-b[2]) >= 18) votes++;
    }
    if (votes >= 8) return step < 0 ? i : i + 1;
    if (i + step < 0 || i + step >= end) return step < 0 ? 0 : end;
  }
  return -1;
}

- (NSRect)controlAt:(NSPoint)p {
  if (![self readPixels]) return NSZeroRect;
  NSPoint q = [self pixelsFor:NSMakeRect(p.x,p.y,1,1)].origin;
  NSInteger l = [self boundary:q.x across:q.y step:-1 vertical:NO];
  NSInteger r = [self boundary:q.x across:q.y step:1 vertical:NO];
  NSInteger t = [self boundary:q.y across:q.x step:-1 vertical:YES];
  NSInteger b = [self boundary:q.y across:q.x step:1 vertical:YES];
  if (l < 0 || t < 0 || r-l < 12*_scale || b-t < 10*_scale) return NSZeroRect;
  return NSIntegralRect(NSMakeRect(_bounds.origin.x+l/_scale, _bounds.origin.y+t/_scale, (r-l)/_scale, (b-t)/_scale));
}

- (NSRect)targetAt:(NSPoint)p control:(BOOL)control {
  for (id item in control ? _controls : _targets) {
    NSRect r = control ? [item rectValue] : ShatterRect(item[@"rect"]);
    if (NSPointInRect(p, r)) return r;
  }
  return control ? NSIntersectionRect(_bounds, [self controlAt:p]) : NSZeroRect;
}

- (NSArray *)windowsAt:(NSPoint)p {
  NSMutableArray *matches = [NSMutableArray array];
  for (NSDictionary *item in _targets) {
    if (NSPointInRect(p,ShatterRect(item[@"rect"]))) [matches addObject:item];
  }
  return matches;
}

- (NSDictionary *)runAt:(NSPoint)point {
  if (![self readPixels]) return nil;
  NSPoint pixel = [self pixelsFor:NSMakeRect(point.x,point.y,1,1)].origin;
  BOOL vertical = [_selection[@"axis"] isEqual:@"vertical"];
  NSInteger length = vertical ? _pixels.pixelsHigh : _pixels.pixelsWide;
  NSInteger start = vertical ? pixel.y : pixel.x, cross = vertical ? pixel.x : pixel.y;
  if (start < 0 || start >= length) return nil;
  int maxDelta = (int)floor(255 * [_selection[@"tolerance"] doubleValue] / 100);
  const uint8_t *sample = [self sampleX:pixel.x y:pixel.y];
  NSInteger first = start, end = start + 1;
  for (int delta = -1; delta <= 1; delta += 2) {
    for (NSInteger i = start + delta; i >= 0 && i < length; i += delta) {
      const uint8_t *value = vertical ? [self sampleX:cross y:i] : [self sampleX:i y:cross];
      int difference = 0;
      for (int k = 0; k < 4; k++) difference = MAX(difference, abs(value[k] - sample[k]));
      if (difference > maxDelta) break;
      if (delta < 0) first = i; else end = i + 1;
    }
  }
  CGFloat origin = vertical ? _bounds.origin.y : _bounds.origin.x;
  return @{@"first":@(origin + floor(first / _scale)), @"end":@(origin + ceil(end / _scale)),
           @"pixels":@(end - first), @"scale":@(_scale)};
}

- (NSRect)contentIn:(NSRect)rect {
  if (NSIsEmptyRect(rect) || !NSContainsRect(_bounds,rect) || ![self readPixels]) return NSZeroRect;
  NSRect pixels = NSIntersectionRect([self pixelsFor:rect],NSMakeRect(0,0,_pixels.pixelsWide,_pixels.pixelsHigh));
  if (NSIsEmptyRect(pixels)) return NSZeroRect;
  NSInteger x0 = NSMinX(pixels), y0 = NSMinY(pixels), x1 = NSMaxX(pixels), y1 = NSMaxY(pixels);
  NSInteger l = x1, t = y1, r = x0, b = y0;
  const uint8_t *base = [self sampleX:x0 y:y0];
  for (NSInteger y=y0; y<y1; y++) {
    const uint8_t *p = [self sampleX:x0 y:y];
    for (NSInteger x=x0; x<x1; x++, p+=4) {
      if (abs(p[0]-base[0]) <= 2 && abs(p[1]-base[1]) <= 2 && abs(p[2]-base[2]) <= 2 && abs(p[3]-base[3]) <= 2) continue;
      l = MIN(l,x);
      t = MIN(t,y);
      r = MAX(r,x+1);
      b = y+1;
    }
  }
  if (l >= r || t >= b || l == x0 || t == y0 || r == x1 || b == y1) return NSZeroRect;
  return NSIntersectionRect(rect,NSIntegralRect(NSMakeRect(NSMinX(_bounds)+l/_scale,NSMinY(_bounds)+t/_scale,(r-l)/_scale,(b-t)/_scale)));
}

- (NSDictionary *)state:(NSDictionary *)input {
  NSPoint p = NSMakePoint([_selection[@"x"] doubleValue], [_selection[@"y"] doubleValue]);
  BOOL move = [input[@"action"] isEqual:@"move"] && (!input[@"button"] || [input[@"button"] isEqual:@"left"]);
  BOOL partial = _trackDraft && move;
  BOOL motion = move && [_selection[@"dragging"] boolValue];
  BOOL brief = [input[@"event"] isEqual:@"overlay.input"] || (partial && [_selection[@"dragging"] boolValue]);
  NSMutableDictionary *reply = [@{@"open":@YES, @"front":(_panels.count ? @YES : @NO), @"selection":_selection,
    @"rect":_selection[@"rect"] ?: @{}, @"scale":@(_scale),
    @"session":_token, @"revision":@(_revision), @"purpose":_purpose, @"after_select":_afterSelect} mutableCopy];
  if (_fieldView) reply[@"field"] = DraftInfo(_fieldView);
  if (_drawMS > 0) reply[@"draw_ms"] = @(_drawMS);
  if (_source) {
    reply[@"file_scale"] = @((NSInteger)_scale);
    reply[@"file_size"] = Coordinates(ImagePixels((__bridge CGImageRef)_image));
    reply[@"file_pixels"] = Coordinates([self pixelsFor:NSIntersectionRect(_extent,self.pictureBounds)]);
  }
  reply[@"selection_scale"] = @((NSInteger)MAX(1,[self scaleFor:_extent]));
  if (_displays) reply[@"displays"] = _displays;
  if (partial || motion) {
    NSMutableDictionary *draft = [_selection mutableCopy];
    [draft removeObjectsForKeys:@[@"history",@"undone",@"before_drag"]];
    if (partial) [draft removeObjectsForKeys:@[@"strokes",@"points"]];
    reply[@"selection"] = draft;
    reply[@"draft_only"] = @(partial);
    reply[@"motion_only"] = @(motion);
  } else if (!brief) reply[@"marks"] = _marks ?: @[];
  reply[@"extent"] = Coordinates(_extent);
  reply[@"shape"] = _selection[@"shape"] ?: @"rectangle";
  reply[@"combine"] = _selection[@"combine"] ?: @"joined";
  reply[@"area_count"] = @([_selection[@"areas"] count] + ([_selection[@"fixed"] boolValue] ? 1 : 0));
  reply[@"tool"] = _selection[@"tool"] ?: @"select";
  reply[@"options"] = _options;
  if (!NSIsEmptyRect(_restriction)) reply[@"pointer_bounds"] = Coordinates(_restriction);
  if (!brief) {
    reply[@"color"] = [self colorAt:[self pixelsFor:NSMakeRect(p.x,p.y,1,1)].origin];
    NSMutableArray *buttons = [NSMutableArray array];
    BOOL hitTest = !input[@"event"] && Coordinate(input[@"x"]) && Coordinate(input[@"y"]);
    for (NSDictionary *display in _displays) {
      NSArray *cells = Buttons(self,Box(display[@"rect"]));
      [buttons addObjectsFromArray:cells];
      if (hitTest) {
        NSString *key = ButtonAt(cells,[self limited:NSMakePoint([input[@"x"] doubleValue],[input[@"y"] doubleValue])]);
        if (key) reply[@"bar_key"] = key;
      }
    }
    reply[@"buttons"] = buttons;
  }
  reply[@"mode"] = _selection[@"mode"] ?: @"capture";
  if ([input[@"fit"] boolValue] && [_selection[@"fixed"] boolValue] && ![_selection[@"dragging"] boolValue])
    reply[@"content"] = Coordinates([self contentIn:Box(_selection[@"rect"])]);
  if (_ruler) reply[@"ruler"] = _ruler;
  if (_style) reply[@"style"] = _style;
  if (_guides) reply[@"guides"] = _guides;
  if (!brief && _regionHandles.count) reply[@"region_handles"] = _regionHandles;
  if ([input[@"stack"] boolValue]) {
    NSArray *matches = [self windowsAt:p];
    reply[@"stack"] = [matches valueForKey:@"rect"];
    reply[@"window_candidates"] = matches;
  }
  if (_hoverRun) reply[@"hover"] = _hoverRun;
  if (_picker) {
    reply[@"picker"] = _picker;
    reply[@"colors"] = _selection[@"colors"] ?: @[];
  }
  if (!input[@"x"] && !input[@"y"]) {
    NSPoint live = _livePointer ? _livePointer.pointValue : p;
    reply[@"pointer_x"] = @(live.x);
    reply[@"pointer_y"] = @(live.y);
  } else if (Coordinate(input[@"x"]) && Coordinate(input[@"y"])) {
    p = [self limited:NSMakePoint([input[@"x"] doubleValue], [input[@"y"] doubleValue])];
    reply[@"pointer_x"] = @(p.x);
    reply[@"pointer_y"] = @(p.y);
    if (![_selection[@"dragging"] boolValue] && [reply[@"mode"] isEqual:@"capture"])
      reply[@"snap"] = Coordinates([self targetAt:p control:[input[@"option"] boolValue]]);
  }
  NSUInteger slot = [_selection[@"window"][@"slot"] unsignedIntegerValue];
  if ([_purpose isEqual:@"window"] || (slot && [input[@"action"] isEqual:@"move"])) reply[@"window_candidates"] = [self windowsAt:p];
  else if (slot && slot <= _targets.count && !reply[@"window_candidates"]) reply[@"window_candidates"] = @[_targets[slot-1]];
  if (_windowFrame) reply[@"window_preview"] = _windowFrame[@"slot"];
  if (!brief || [reply[@"mode"] isEqual:@"picker"]) {
    NSPoint at = [self pixelsFor:NSMakeRect(p.x,p.y,1,1)].origin;
    NSString *hex = [self colorAt:at];
    uint8_t alpha = [self sampleX:at.x y:at.y][3];
    reply[@"sample"] = alpha == 255 ? hex : [hex stringByAppendingFormat:@"%02X",alpha];
  }
  NSDictionary *line = _selection[@"ruler"];
  NSPoint a = NSMakePoint([line[@"x"] doubleValue],[line[@"y"] doubleValue]);
  if ([reply[@"mode"] isEqual:@"ruler"] && [input[@"action"] isEqual:@"up"] && [_selection[@"dragging"] boolValue] &&
      NSEqualPoints(a,p) && NSPointInRect(p,_bounds)) reply[@"run"] = [self runAt:p];
  if (![_selection[@"dragging"] boolValue] && ![input[@"action"] isEqual:@"down"])
    p = NSMakePoint([line[@"x2"] doubleValue],[line[@"y2"] doubleValue]);
  if ([input[@"action"] isEqual:@"down"]) a = p;
  NSRect extent = NSMakeRect(MIN(a.x,p.x),MIN(a.y,p.y),MAX(1,fabs(a.x-p.x)),MAX(1,fabs(a.y-p.y)));
  reply[@"measure_scale"] = @((NSInteger)MAX(1,[self scaleFor:extent]));
  return reply;
}
@end

static void Paint(CGImageRef image, NSRect r) {
  CGContextRef c = NSGraphicsContext.currentContext.CGContext;
  CGContextSaveGState(c);
  CGContextTranslateCTM(c, NSMinX(r), NSMaxY(r));
  CGContextScaleCTM(c, 1, -1);
  CGContextSetInterpolationQuality(c, kCGInterpolationNone);
  CGContextDrawImage(c, NSMakeRect(0, 0, r.size.width, r.size.height), image);
  CGContextRestoreGState(c);
}

static void Plate(NSRect r) {
  [[NSColor colorWithWhite:0.035 alpha:SHSolid() || SHContrast() ? 1 : .96] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:r xRadius:6 yRadius:6] fill];
  [[NSColor colorWithWhite:1 alpha:SHContrast() ? 1 : .28] setStroke];
  [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,.5,.5) xRadius:6 yRadius:6] stroke];
}

static NSDictionary *Type(CGFloat size) {
  return @{ NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:size weight:NSFontWeightMedium],
            NSForegroundColorAttributeName:NSColor.whiteColor };
}

static CGFloat Fit(CGFloat p, CGFloat size, CGFloat low, CGFloat high) {
  return MAX(low, MIN(high-size, p));
}

static void Frame(NSRect r, CGFloat width, NSColor *color) {
  CGContextRef c = NSGraphicsContext.currentContext.CGContext;
  NSRect device = CGContextConvertRectToDeviceSpace(c,r);
  CGFloat x = round(NSMinX(device)), y = round(NSMinY(device));
  NSRect outer = NSMakeRect(x,y,round(NSMaxX(device))-x,round(NSMaxY(device))-y);
  CGSize step = CGContextConvertRectToDeviceSpace(c,NSMakeRect(0,0,width,width)).size;
  NSRect middle = NSInsetRect(outer,MAX(1,round(step.width)),MAX(1,round(step.height)));
  CGContextSetFillColorWithColor(c, color.CGColor);
  CGContextBeginPath(c);
  CGContextAddRect(c, CGContextConvertRectToUserSpace(c,outer));
  if (!NSIsEmptyRect(middle)) CGContextAddRect(c, CGContextConvertRectToUserSpace(c,middle));
  CGContextEOFillPath(c);
}

static NSPoint DisplayPointer(SHFrozen *f) {
  NSPoint p = f.livePointer ? f.livePointer.pointValue :
    NSMakePoint([f.selection[@"x"] doubleValue],[f.selection[@"y"] doubleValue]);
  NSPoint edge = NSMakePoint(MIN(p.x,NSMaxX(f.bounds)-1),MIN(p.y,NSMaxY(f.bounds)-1));
  for (NSDictionary *display in f.displays) {
    NSRect rect = Box(display[@"rect"]);
    if (NSPointInRect(p,rect)) return p;
    if (p.x >= NSMinX(rect) && p.x <= NSMaxX(rect) && p.y >= NSMinY(rect) && p.y <= NSMaxY(rect)) {
      edge = NSMakePoint(MIN(p.x,NSMaxX(rect)-1),MIN(p.y,NSMaxY(rect)-1));
    }
  }
  return edge;
}

static NSArray *DrawingChoices(void) {
  static NSArray *choices;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    choices = @[
      @[@"select",@"Select",@"select",@"V"], @[@"arrow",@"Arrow",@"arrow",@"A"],
      @[@"line",@"Line",@"line",@"⇧L"], @[@"box",@"Rectangle",@"rect",@"B"], @[@"oval",@"Ellipse",@"ellipse",@"⇧O"],
      @[@"pen",@"Pen",@"pen",@"⇧F"], @[@"highlight",@"Highlighter",@"marker",@"M"],
      @[@"text",@"Text",@"text",@"T"], @[@"callout",@"Callout",@"callout",@"⇧T"], @[@"step",@"Step",@"step",@"⇧S"],
      @[@"cursor",@"Pointer",@"cursor",@"⇧C"], @[@"emoji",@"Emoji",@"emoji",@"⇧J"],
      @[@"spotlight",@"Spotlight",@"spotlight",@"⇧P"], @[@"magnify",@"Magnify",@"magnify",@"⇧G"],
      @[@"clone",@"Clone",@"clone",@"⇧D"], @[@"blur",@"Blur",@"blur",@"⇧B"],
      @[@"pixelate",@"Pixelate",@"pixelate",@"I"], @[@"cover",@"Redact",@"redact",@"X"],
      @[@"erase",@"Erase",@"erase",@"⇧E"], @[@"tools",@"Back",@"chevron.left",@"Esc"]
    ];
  });
  return choices;
}

static NSString *DrawingKey(NSString *tool) {
  if (!tool.length) return @"select";
  return @{@"rect":@"box",@"marker":@"highlight",@"redact":@"cover",@"ellipse":@"oval"}[tool] ?: tool;
}

static NSArray *DrawingChoice(NSString *tool) {
  NSString *key = DrawingKey(tool);
  for (NSArray *choice in DrawingChoices()) if ([choice[0] isEqual:key]) return choice;
  return nil;
}

static CGFloat ToolWidth(NSArray *tool, CGFloat row) {
  if ([tool[0] isEqual:@"tools"] && ![tool[1] isEqual:@"Back"])
    return ceil([tool[1] sizeWithAttributes:Type(12)].width)+row+17;
  return [tool[2] length] ? row : 46;
}

static CGFloat ClearRow(SHFrozen *f, NSRect screen, NSRect frame, NSRect avoid) {
  CGFloat best = NSMinY(frame), distance = CGFLOAT_MAX;
  CGFloat gap = NSIsEmptyRect(avoid) ? 14 : 10;
  for (NSDictionary *row in f.controlRows) {
    NSRect space = NSIntersectionRect(screen,Box(row));
    CGFloat low = NSMinY(space)+gap, high = NSMaxY(space)-gap-NSHeight(frame);
    if (high < low) continue;
    CGFloat y = MIN(MAX(NSMinY(frame),low),high);
    NSRect candidate = NSMakeRect(NSMinX(frame),y,NSWidth(frame),NSHeight(frame));
    if (!NSIsEmptyRect(avoid) && NSIntersectsRect(NSInsetRect(avoid,-5,-5),candidate)) {
      CGFloat above = NSMinY(avoid)-6-NSHeight(frame), below = NSMaxY(avoid)+6;
      if (above >= low && (below > high || y-above <= below-y)) y = above;
      else if (below <= high) y = below;
      else continue;
    }
    CGFloat delta = fabs(y-NSMinY(frame));
    if (delta < distance) { best = y; distance = delta; }
  }
  return best;
}

static NSArray *Buttons(SHFrozen *f, NSRect screen) {
  NSDictionary *s = f.selection;
  if (!f || [s[@"dragging"] boolValue] || [s[@"hidden"] boolValue]) return @[];
  BOOL follow = [f.options[@"overlay_follow_pointer"] boolValue];
  NSPoint pointer = DisplayPointer(f);
  if (follow && !NSPointInRect(pointer,screen)) return @[];
  BOOL actionOnly = f.purpose.length && ![f.purpose isEqual:@"region"];
  if (actionOnly && (!f.afterSelect.length || ![s[@"fixed"] boolValue])) return @[];
  BOOL picking = [s[@"mode"] isEqual:@"picker"], measuring = [s[@"mode"] isEqual:@"ruler"];
  BOOL dock = picking || measuring || ![s[@"fixed"] boolValue];
  NSRect r = NSIntersectionRect(Box(s[@"rect"]),screen);
  if (dock || (follow && NSIsEmptyRect(r))) r = screen;
  if (NSIsEmptyRect(r)) return @[];
  BOOL choosing = [s[@"panel"] isEqual:@"tools"] && !measuring && !picking && !actionOnly;
  BOOL styling = [s[@"panel"] isEqual:@"style"] && f.style && !measuring && !picking && !actionOnly;
  NSString *toolKey = [s[@"next_tool"] length] ? s[@"next_tool"] : s[@"tool"];
  NSString *drawing = DrawingKey(toolKey);
  BOOL alternate = ![drawing isEqual:@"select"] && (dock ||
    ![@[@"arrow",@"box",@"text",@"step",@"pen",@"highlight",@"pixelate",@"cover"] containsObject:drawing]);
  NSArray *choice = alternate ? DrawingChoice(toolKey) : nil;
  NSArray *menu = choice ? @[@"tools",choice[1],choice[2],choice[3]] : @[@"tools",@"Mark up",@"markup",@""];
  NSArray *style = @[@"style",@"Color and weight",@"palette",@","];
  NSArray *tools = @[
    @[@"select",@"Select",@"select",@"V"], @[@"arrow",@"Arrow",@"arrow",@"A"],
    @[@"box",@"Rectangle",@"rect",@"R"], @[@"text",@"Text",@"text",@"T"],
    @[@"step",@"Step",@"step",@"⇧S"], @[@"pen",@"Pen",@"pen",@"⇧F"],
    @[@"highlight",@"Highlighter",@"marker",@"M"], @[@"pixelate",@"Pixelate",@"pixelate",@"I"],
    @[@"cover",@"Redact",@"redact",@"X"], menu, style, @[@"undo",@"Undo",@"undo",@"⌘Z"], @[@"redo",@"Redo",@"redo",@"⇧⌘Z"],
    @[@"copy",@"Copy",@"copy",@"⌘C"], @[@"save",@"Save",@"save",@"⌘S"],
    @[@"pin",@"Pin",@"pin",@"N"], @[@"share",@"Share",@"share",@"U"],
    @[@"edit",@"Edit",@"edit",@"E"],
    @[@"more",@"Selection options",@"ellipsis",@"."], @[@"return",@"Take picture",@"capture",@"↩"]
  ];
  if (dock) tools = @[@[@"capture",@"Capture",@"capture",@"V"],
    @[@"ruler",@"Ruler",@"ruler",@"⇧M"], @[@"picker",@"Color picker",@"picker",@"⇧I"]];
  BOOL more = [s[@"more"] boolValue] && !measuring && !picking;
  if (dock && !measuring && !picking) {
    tools = @[@[@"rectangle",@"Rectangle",@"area",@"R"], @[@"ellipse",@"Ellipse",@"area-ellipse",@"O"],
      @[@"freehand",@"Freehand",@"area-freehand",@"F"], menu, @[@"saved",@"Use saved size",@"size-saved",@"Y"],
      @[@"ruler",@"Ruler",@"ruler",@"⇧M"], @[@"picker",@"Color picker",@"picker",@"⇧I"],
      @[@"more",@"Selection options",@"ellipsis",@"."]];
    if (f.style) {
      NSMutableArray *withStyle = [tools mutableCopy];
      [withStyle insertObject:style atIndex:4];
      tools = withStyle;
    }
  }
  if (more) {
    tools = @[@[@"rectangle",@"Rectangle",@"area",@"R"], @[@"ellipse",@"Ellipse",@"area-ellipse",@"O"],
      @[@"freehand",@"Freehand",@"area-freehand",@"F"], @[@"add",@"Add area",@"area-add",@"+"],
      @[@"remove-area",@"Remove area",@"area-remove",@"-"], @[@"joined",@"Join areas",@"area-join",@"J"],
      @[@"separate",@"Separate captures",@"area-separate",@"K"],
      @[@"crosshair",@"Extend crosshair",@"crosshair",@"C"], @[@"loupe",@"Loupe",@"magnify",@"/"],
      @[@"geometry",@"Copy coordinates",@"coordinates",@"⇧⌘C"], @[@"fit-content",@"Fit to content",@"fit-content",@"Q"],
      @[@"toolbar",@"Toolbar size",@"toolbar-size",@"`"],
      @[@"aspect",@"Lock aspect ratio",@"aspect",@"⇧A"], @[@"lock",@"Lock size",@"lock",@"["], @[@"off",@"Unlock size",@"unlock",@"]"],
      @[@"save-size",@"Save size",@"size-save",@"G"], @[@"saved",@"Use saved size",@"size-saved",@"Y"],
      @[@"ruler",@"Ruler",@"ruler",@"⇧M"], @[@"picker",@"Color picker",@"picker",@"⇧I"]];
    tools = [tools arrayByAddingObject:@[@"more",@"Back",@"chevron.left",@"."]];
  }
  if (picking) tools = [tools arrayByAddingObjectsFromArray:@[
    @[@"hex",@"HEX",@"",@"1"], @[@"rgb",@"RGB",@"",@"2"],
    @[@"hsl",@"HSL",@"",@"3"], @[@"oklch",@"OKLCH",@"",@"4"],
    @[@"hsv",@"HSV",@"",@""], @[@"cmyk",@"CMYK",@"",@""],
    @[@"decimal",@"Decimal",@"number",@""], @[@"alpha",@"Alpha",@"alpha",@""],
    @[@"template",@"Custom format",@"template",@""], @[@"sliders",@"Color sliders",@"sliders",@""],
    @[@"loupe",@"Loupe",@"magnify",@"/"],
    @[@"palette",@"Standard colors",@"palette",@"5"],
    @[@"copy",@"Copy color",@"copy",@"⌘C"]]];
  if (actionOnly) {
    tools = [f.purpose isEqual:@"record"] ? @[@[@"return",@"Start recording",@"record",@"↩"]] :
      @[@[@"return",@"Copy text",@"copy",@"↩"]];
  }
  if (choosing) tools = DrawingChoices();
  if (styling) {
    NSMutableArray *paint = [NSMutableArray array];
    for (NSString *key in @[@"red",@"amber",@"yellow",@"green",@"blue",@"black",@"white"])
      [paint addObject:@[[@"color-" stringByAppendingString:key],key.capitalizedString,@"swatch",@""]];
    if (f.style[@"weight"]) {
      for (NSString *key in @[@"thin",@"regular",@"bold"])
        [paint addObject:@[[@"weight-" stringByAppendingString:key],key.capitalizedString,@"weight",@""]];
    }
    [paint addObject:@[@"color-default",@"Default color",@"palette",@""]];
    [paint addObject:@[@"style",@"Back",@"chevron.left",@","]];
    tools = paint;
  }
  NSArray *order = f.options[@"overlay_order"];
  if (order.count) {
    NSMutableArray *sorted = [NSMutableArray array];
    for (NSString *key in order) for (NSArray *tool in tools) if ([tool[0] isEqual:key]) [sorted addObject:tool];
    for (NSArray *tool in tools) if (![order containsObject:tool[0]]) [sorted addObject:tool];
    tools = sorted;
  }
  CGFloat row = [s[@"toolbar"] isEqual:@"compact"] ? 24 : [s[@"toolbar"] isEqual:@"large"] ? 36 : 29;
  NSArray *starts = styling ? @[@"weight-thin",@"color-default"] : picking ? @[@"hex",@"sliders",@"copy"] :
    more ? @[@"add",@"crosshair",@"geometry",@"aspect",@"save-size",@"ruler",@"more"] :
    dock ? @[@"tools",@"saved",@"ruler",@"more"] : @[@"arrow",@"pen",@"pixelate",@"tools",@"undo",@"copy",@"edit",@"more",@"return"];
  CGFloat room = NSWidth(screen)-16;
  NSInteger columns = room >= 592 ? 4 : room >= 296 ? 2 : 1;
  NSInteger rows = (tools.count + columns - 1) / columns;
  BOOL labeled = choosing && room >= 148 && rows * (row+2) + 16 <= NSHeight(screen);
  CGFloat gap = row == 24 ? 7 : 11;
  CGFloat total = 0;
  for (NSArray *tool in tools) {
    if (total && [starts containsObject:tool[0]]) total += gap;
    total += ToolWidth(tool,row);
  }
  CGFloat wrap = total > room && room > 0 ? ceil(total/ceil(total/room)) : room;
  CGFloat w = 0, h = row, cursor = 0;
  NSMutableArray<NSValue *> *cells = [NSMutableArray arrayWithCapacity:tools.count];
  for (NSArray *tool in tools) {
    if (labeled) {
      NSUInteger i = cells.count;
      [cells addObject:[NSValue valueWithRect:NSMakeRect((i/rows)*148,(i%rows)*(row+2),148,row)]];
      w = columns * 148;
      h = rows * (row+2) - 2;
      continue;
    }
    CGFloat cell = ToolWidth(tool,row);
    if (cell > room) return @[];
    BOOL group = cursor && [starts containsObject:tool[0]];
    if (group) cursor += gap;
    if (cursor+cell > room || (group && cursor >= wrap-row && total > room)) {
      cursor = 0;
      h += row+4;
    }
    [cells addObject:[NSValue valueWithRect:NSMakeRect(cursor,h-row,cell,row)]];
    cursor += cell;
    w = MAX(w,cursor);
  }
  if (h+16 > NSHeight(screen)) return @[];
  CGFloat x = Fit(floor(NSMidX(r)-w/2),w,NSMinX(screen)+8,NSMaxX(screen)-8);
  CGFloat top = NSMinY(screen)+8, bottom = NSMaxY(screen)-8-h;
  CGFloat above = NSMinY(r)-h-top, below = bottom-NSMaxY(r);
  CGFloat y;
  if (below >= 14) {
    y = NSMaxY(r)+14;
    if (!dock && NSMinY(r) < NSMinY(screen)+40 && below >= 48) y += 34;
  } else if (above >= 14) {
    y = NSMinY(r)-h-14;
  } else if (MAX(above,below) >= 10) {
    y = above > below ? top : bottom;
  } else {
    y = Fit(NSMaxY(r)-h-12,h,top,NSMaxY(screen)-8);
  }
  if (!dock) y = ClearRow(f,screen,NSMakeRect(x,y,w,h),NSZeroRect);
  NSString *active = !choosing && choice ? @"tools" : drawing;
  if (dock && !choosing && !choice) active = picking ? s[@"format"] : s[@"mode"] ?: @"capture";
  NSMutableArray *buttons = [NSMutableArray array];
  for (NSInteger i=0; i<tools.count; i++) {
    NSArray *tool = tools[i];
    NSRect rect = NSOffsetRect(cells[i].rectValue,x,y);
    NSString *key = tool[0];
    BOOL enabled = YES;
    if ([key isEqual:@"undo"]) enabled = [s[@"history"] count] || [s[@"strokes"] count] || f.pending;
    if ([key isEqual:@"redo"]) enabled = [s[@"undone"] count] && !f.pending;
    if ([key isEqual:@"style"]) enabled = f.style != nil;
    if ([key isEqual:@"saved"]) {
      NSRect size = Box(s[@"preset"]);
      enabled = !NSIsEmptyRect(size) && NSWidth(size) <= NSWidth(f.bounds) && NSHeight(size) <= NSHeight(f.bounds);
    }
    if ([key isEqual:@"add"] || [key isEqual:@"save-size"] || [key isEqual:@"lock"]) enabled = [s[@"fixed"] boolValue];
    if ([key isEqual:@"fit-content"]) enabled = [s[@"fixed"] boolValue] && [s[@"shape"] isEqual:@"rectangle"] &&
      NSIsEmptyRect(Box(s[@"size"])) && ![s[@"strokes"] count] && !f.pending;
    if ([key isEqual:@"remove-area"]) enabled = [s[@"areas"] count] > 0;
    BOOL locked = !NSIsEmptyRect(Box(s[@"size"]));
    if ([key isEqual:@"off"]) enabled = locked;
    BOOL selected = [active isEqual:key] || [key isEqual:s[@"shape"] ?: @"rectangle"] ||
      [key isEqual:s[@"combine"] ?: @"joined"] || ([key isEqual:@"lock"] && locked) || ([key isEqual:@"aspect"] && [s[@"aspect"] boolValue]);
    if ([key isEqual:@"sliders"]) selected = ![s[@"sliders"] isEqual:@"off"];
    if ([key isEqual:@"palette"]) selected = [s[@"palette"] boolValue];
    if ([key isEqual:@"crosshair"]) selected = [s[@"crosshair"] boolValue];
    if ([key isEqual:@"loupe"]) selected = [s[picking ? @"picker_loupe" : @"loupe"][@"visible"] ?: @YES boolValue];
    NSString *ink = nil;
    if (styling && [tool[2] isEqual:@"swatch"]) {
      ink = f.style[@"colors"][[key substringFromIndex:6]];
      selected = [ink caseInsensitiveCompare:f.style[@"color"]] == NSOrderedSame;
    } else if (styling && [key hasPrefix:@"weight-"]) {
      selected = [f.style[@"weight"] isEqual:[key substringFromIndex:7]];
    } else if (!styling && [key isEqual:@"style"]) {
      ink = f.style[@"color"];
    }
    NSString *alias = @{@"box":@"rect",@"cover":@"redact",@"highlight":@"marker"}[key] ?: key;
    NSDictionary *shortcuts = f.options[@"overlay_shortcuts"];
    NSString *other = shortcuts[key] ?: shortcuts[alias];
    NSString *shortcut = tool[3];
    if (other && !picking && !measuring) shortcut = [NSString stringWithFormat:@"%@ / %@",shortcut,
      [[other stringByReplacingOccurrencesOfString:@"shift+" withString:@"⇧"] uppercaseString]];
    [buttons addObject:@{@"key":tool[0],@"label":tool[1],@"symbol":tool[2],@"shortcut":shortcut,
      @"ink":ink ?: @"",
      @"labeled":@(labeled || ([key isEqual:@"tools"] && !choosing)),
      @"bounds":Coordinates(rect),@"active":@(selected),@"enabled":@(enabled),
      @"focused":enabled && [key isEqual:f.focusedTool] && NSEqualRects(screen,f.focusDisplay) ? @YES : @NO,
      @"pressed":enabled && [key isEqual:f.pressedTool ?: s[@"bar_down"]] && NSPointInRect(f.barPointer ? f.barPointer.pointValue : pointer,rect) ? @YES : @NO}];
  }
  return buttons;
}

static NSRect BarBounds(NSArray *buttons) {
  NSRect bounds = NSZeroRect;
  for (NSDictionary *b in buttons) bounds = NSUnionRect(bounds,Box(b[@"bounds"]));
  return NSIsEmptyRect(bounds) ? bounds : NSInsetRect(bounds,-4,-4);
}

static NSString *ButtonAt(NSArray *buttons, NSPoint point) {
  if (!NSPointInRect(point,BarBounds(buttons))) return nil;
  for (NSDictionary *button in buttons) {
    if ([button[@"enabled"] boolValue] && NSPointInRect(point,Box(button[@"bounds"]))) return button[@"key"];
  }
  return @"";
}

static void DrawName(NSDictionary *button, NSRect bar, NSRect screen, NSRect avoid, BOOL below) {
  NSDictionary *style = @{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightMedium],NSForegroundColorAttributeName:NSColor.whiteColor};
  NSDictionary *soft = @{NSFontAttributeName:style[NSFontAttributeName],NSForegroundColorAttributeName:[NSColor colorWithWhite:1 alpha:0.6]};
  NSString *name = button[@"label"], *key = button[@"shortcut"];
  CGFloat first = ceil([name sizeWithAttributes:style].width), w = first+ceil([key sizeWithAttributes:soft].width)+28;
  CGFloat x = Fit(floor(NSMidX(Box(button[@"bounds"]))-w/2),w,NSMinX(screen)+4,NSMaxX(screen)-4);
  if (w+8 > NSWidth(screen)) return;
  CGFloat y = NSMinY(bar)-30;
  if (NSIntersectsRect(NSMakeRect(x,y,w,24),avoid)) y = NSMinY(avoid)-30;
  if (y < NSMinY(screen)+4 || (below && NSMaxY(bar)+44 <= NSMaxY(screen))) {
    y = NSMaxY(bar)+16;
    if (NSIntersectsRect(NSMakeRect(x,y,w,24),avoid)) y = NSMaxY(avoid)+6;
  }
  if (y+28 > NSMaxY(screen)) return;
  Plate(NSMakeRect(x,y,w,24));
  [name drawAtPoint:NSMakePoint(x+10,y+4) withAttributes:style];
  [key drawAtPoint:NSMakePoint(x+first+18,y+4) withAttributes:soft];
}

static void DrawBar(NSArray *buttons, NSPoint p, NSColor *accent, NSRect screen, NSRect avoid, BOOL below) {
  if (!buttons.count) return;
  NSRect bar = BarBounds(buttons);
  Plate(bar);
  NSDictionary *named = nil;
  for (NSDictionary *b in buttons) {
    NSRect r = Box(b[@"bounds"]);
    BOOL active = [b[@"active"] boolValue], enabled = [b[@"enabled"] boolValue];
    BOOL hover = NSPointInRect(p,r), pressed = [b[@"pressed"] boolValue];
    BOOL focused = [b[@"focused"] boolValue];
    BOOL labeled = [b[@"labeled"] boolValue];
    if (!labeled && (focused || (hover && ![named[@"focused"] boolValue]))) named = b;
    NSColor *color = [NSColor colorWithWhite:enabled ? .97 : .52 alpha:1];
    if (enabled && (active || hover)) {
      CGFloat inset = pressed && !SHReduceMotion() ? 1.5 : 1;
      NSBezierPath *face = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,inset,inset) xRadius:4 yRadius:4];
      if (pressed || active) {
        [(pressed ? NSColor.whiteColor : accent) setFill];
        color = NSColor.blackColor;
      } else [[NSColor colorWithWhite:.24 alpha:1] setFill];
      [face fill];
      if (hover && !pressed && (active || SHContrast())) {
        [NSColor.whiteColor setStroke];
        [face stroke];
      }
    }
    if (focused) {
      NSBezierPath *ring = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,1,1) xRadius:4 yRadius:4];
      ring.lineWidth = 2;
      [(active ? NSColor.blackColor : NSColor.whiteColor) setStroke];
      [ring stroke];
    }
    if ([b[@"ink"] length]) {
      CGFloat size = round(NSHeight(r)*.58);
      NSRect ball = NSMakeRect(round(NSMidX(r)-size/2),round(NSMidY(r)-size/2),size,size);
      NSBezierPath *swatch = [NSBezierPath bezierPathWithOvalInRect:ball];
      [ShatterColor(b[@"ink"]) setFill];
      [swatch fill];
      [[NSColor colorWithWhite:active || pressed ? 0 : 1 alpha:.7] setStroke];
      [swatch stroke];
      continue;
    }
    if ([b[@"symbol"] isEqual:@"weight"]) {
      CGFloat thickness = [b[@"key"] isEqual:@"weight-thin"] ? 2 : [b[@"key"] isEqual:@"weight-bold"] ? 7 : 4;
      NSRect stroke = NSMakeRect(NSMinX(r)+6,round(NSMidY(r)-thickness/2),NSWidth(r)-12,thickness);
      [color setFill];
      [[NSBezierPath bezierPathWithRoundedRect:stroke xRadius:thickness/2 yRadius:thickness/2] fill];
      continue;
    }
    if (![b[@"symbol"] length]) {
      NSDictionary *style = @{NSFontAttributeName:[NSFont systemFontOfSize:11 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName:color};
      NSString *label = b[@"label"];
      NSSize size = [label sizeWithAttributes:style];
      [label drawAtPoint:NSMakePoint(round(NSMidX(r)-size.width/2),round(NSMidY(r)-size.height/2)) withAttributes:style];
      continue;
    }
    BOOL filled = enabled && (active || pressed);
    NSImage *icon = SHIcon(b[@"symbol"],round(NSHeight(r)*.62),filled) ?: SHSymbol(b[@"symbol"],round(NSHeight(r)*.48),color);
    NSRect dest = NSMakeRect(round(NSMidX(r)-icon.size.width/2),round(NSMidY(r)-icon.size.height/2),icon.size.width,icon.size.height);
    if (labeled) {
      dest.origin.x = NSMinX(r)+7;
      NSDictionary *label = @{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightMedium],NSForegroundColorAttributeName:color};
      NSString *key = [b[@"shortcut"] componentsSeparatedByString:@" / "].firstObject;
      CGFloat baseline = round(NSMidY(r)-7.5);
      [b[@"label"] drawAtPoint:NSMakePoint(NSMaxX(dest)+7,baseline) withAttributes:label];
      if (key.length && NSWidth(r) == 148) {
        NSDictionary *keys = @{NSFontAttributeName:[NSFont systemFontOfSize:11 weight:NSFontWeightMedium],
          NSForegroundColorAttributeName:[color colorWithAlphaComponent:filled ? .8 : .68]};
        [key drawAtPoint:NSMakePoint(round(NSMaxX(r)-10-[key sizeWithAttributes:keys].width),baseline+1) withAttributes:keys];
      }
    }
    [icon drawInRect:dest fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:enabled ? 1 : .35 respectFlipped:YES hints:nil];
  }
  if (named) DrawName(named,bar,screen,avoid,below);
}

static CGImageRef CropArea(CGImageRef image, NSRect pixels, NSRect points, CGFloat scale, NSArray<NSBezierPath *> *masks) {
  if (NSIsEmptyRect(points) || !scale || !NSContainsRect(ImagePixels(image),pixels)) return NULL;
  CGImageRef crop = CGImageCreateWithImageInRect(image,pixels);
  size_t w = lround(points.size.width*scale), h = lround(points.size.height*scale);
  if (!crop || (!masks.count && w == CGImageGetWidth(crop) && h == CGImageGetHeight(crop))) return crop;
  CGContextRef c = ShatterCanvas(CGSizeMake(w,h));
  CGImageRef result = NULL;
  if (c) {
    for (NSBezierPath *mask in masks) {
      CGContextSaveGState(c);
      CGContextTranslateCTM(c,0,h);
      CGContextScaleCTM(c,scale,-scale);
      CGContextTranslateCTM(c,-points.origin.x,-points.origin.y);
      CGContextAddPath(c,mask.CGPath);
      CGContextRestoreGState(c);
      CGContextEOClip(c);
    }
    CGContextSetInterpolationQuality(c,kCGInterpolationNone);
    CGContextDrawImage(c,CGRectMake(0,0,w,h),crop);
    result = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
  }
  CGImageRelease(crop);
  return result;
}

static CGImageRef SelectedImage(SHFrozen *f, NSRect points, NSBezierPath *mask) {
  if (!NSContainsRect(f.bounds,points)) return NULL;
  if (f.source) points = NSIntersectionRect(points,f.pictureBounds);
  return CropArea((__bridge CGImageRef)f.image,[f pixelsFor:points],points,[f scaleFor:points],mask ? @[mask] : nil);
}

static BOOL NeedsMask(NSArray *areas) {
  return areas.count > 1 || [areas.firstObject[@"shape"] isEqual:@"ellipse"] || [areas.firstObject[@"shape"] isEqual:@"freehand"];
}

static void DrawMarks(SHFrozen *f, NSRect r, NSBezierPath *mask, BOOL editingText) {
  if (f.source) r = NSIntersectionRect(r,f.pictureBounds);
  if (NSIsEmptyRect(r) || !f.marks.count) return;
  CGFloat scale = [f scaleFor:r];
  if (scale < 1) return;
  BOOL last = f.pending && (!f.replacing || f.replacing == f.marks.count);
  NSArray *done = last ? [f.marks subarrayWithRange:NSMakeRange(0,f.marks.count-1)] : f.marks;
  if (editingText && f.replacing && !last) {
    NSMutableArray *rest = [done mutableCopy];
    [rest removeObjectAtIndex:f.replacing-1];
    done = rest;
  }
  BOOL sameMask = (!mask && !f.previewMask) || (mask && f.previewMask && CGPathEqualToPath(mask.CGPath,f.previewMask.CGPath));
  if (!NSEqualRects(f.previewRect,r) || !sameMask || ![done isEqual:f.drawn]) {
    CGImageRef crop = SelectedImage(f,r,mask);
    if (!crop) return;
    f.preview = CFBridgingRelease(ShatterMarkedImage(crop,CGImageGetWidth(crop),CGImageGetHeight(crop),done,mask && f.clipMarks));
    CGImageRelease(crop);
    f.previewRect = r;
    f.previewMask = mask;
    f.drawn = done;
  }
  if (!f.preview) return;
  [NSGraphicsContext saveGraphicsState];
  CGContextRef c = NSGraphicsContext.currentContext.CGContext;
  CGContextClipToRect(c,r);
  Paint((__bridge CGImageRef)f.preview,r);
  if (last && !editingText) {
    if (mask && f.clipMarks) [mask addClip];
    CGContextTranslateCTM(c,r.origin.x,r.origin.y);
    CGContextScaleCTM(c,1/scale,1/scale);
    ShatterDrawDraft((__bridge CGImageRef)f.preview,f.marks.lastObject);
  }
  [NSGraphicsContext restoreGraphicsState];
}

static NSBezierPath *Outline(NSDictionary *area, NSRect bounds) {
  NSRect rect = NSIntersectionRect(Box(area[@"rect"]),bounds);
  if ([area[@"shape"] isEqual:@"ellipse"]) return [NSBezierPath bezierPathWithOvalInRect:rect];
  if (![area[@"shape"] isEqual:@"freehand"]) return [NSBezierPath bezierPathWithRect:rect];
  NSBezierPath *path = NSBezierPath.bezierPath;
  for (NSDictionary *pt in area[@"points"]) {
    NSPoint p = NSMakePoint(MIN([pt[@"x"] doubleValue],NSMaxX(bounds)),MIN([pt[@"y"] doubleValue],NSMaxY(bounds)));
    if (path.empty) [path moveToPoint:p];
    else [path lineToPoint:p];
  }
  if (!path.empty) [path closePath];
  path.windingRule = NSWindingRuleEvenOdd;
  return path;
}

static NSBezierPath *Mask(NSArray *areas, NSRect bounds) {
  NSBezierPath *mask = nil;
  for (NSDictionary *area in areas) {
    NSBezierPath *path = Outline(area,bounds);
    if (!mask) { mask = path; continue; }
    if (!NSIntersectsRect(mask.bounds,path.bounds)) {
      [mask appendBezierPath:path];
      continue;
    }
    CGPathRef joined = CGPathCreateCopyByUnioningPath(mask.CGPath,path.CGPath,true);
    if (!joined) return nil;
    mask = [NSBezierPath bezierPathWithCGPath:joined];
    CGPathRelease(joined);
  }
  mask.windingRule = NSWindingRuleEvenOdd;
  return mask;
}

CGImageRef ShatterCutArea(CGImageRef image, NSRect pixels, NSRect points, CGFloat scale, NSArray *areas, ShatterError error) {
  if (![areas isKindOfClass:NSArray.class] || !areas.count || areas.count > 16 || !isfinite(scale) || scale < 1 || scale > 8 ||
      points.size.width != pixels.size.width / scale || points.size.height != pixels.size.height / scale) {
    *error = ShatterRefusal(@"refused",@"The last area no longer fits. Select it again.");
    return NULL;
  }
  NSBezierPath *mask = Mask(areas,points);
  CGImageRef result = mask && !mask.empty ? CropArea(image,pixels,points,scale,@[mask]) : NULL;
  if (!result) *error = ShatterRefusal(@"refused",@"The last outline no longer fits. Select it again.");
  return result;
}

static NSBezierPath *CropPath(NSDictionary *shape, NSRect bounds) {
  NSMutableArray *points = [NSMutableArray array];
  for (NSArray *point in shape[@"points"]) [points addObject:@{@"x":point[0],@"y":point[1]}];
  return Outline(@{@"rect":shape,@"shape":shape[@"shape"] ?: @"rectangle",@"points":points},bounds);
}

CGImageRef ShatterCropImage(CGImageRef image, NSRect pixels, NSArray *shapes) {
  NSMutableArray *masks = [NSMutableArray arrayWithCapacity:shapes.count];
  for (NSDictionary *shape in shapes) {
    NSBezierPath *path = CropPath(shape,ImagePixels(image));
    if (!path || path.empty) return NULL;
    [masks addObject:path];
  }
  return CropArea(image,pixels,pixels,1,masks);
}

static void DrawAreas(SHFrozen *f, NSRect screen, NSColor *accent, BOOL editingText) {
  NSDictionary *s = f.selection;
  NSMutableArray *areas = [s[@"areas"] mutableCopy] ?: [NSMutableArray array];
  if (!NSIsEmptyRect(Box(s[@"rect"])) || [s[@"points"] count]) [areas addObject:s];
  NSRect bounds = f.pictureBounds;
  NSBezierPath *mask = Mask(areas,bounds);
  if (f.marks.count && mask) DrawMarks(f,f.extent,NeedsMask(areas) ? mask : nil,editingText);
  NSBezierPath *shade = [NSBezierPath bezierPathWithRect:screen];
  if (mask) [shade appendBezierPath:mask];
  shade.windingRule = NSWindingRuleEvenOdd;
  CGFloat dim = [s[@"dim"] ?: @40 doubleValue] / 100;
  [[NSColor colorWithWhite:0 alpha:SHContrast() ? MAX(.54,dim) : dim] setFill];
  [shade fill];
  NSUInteger slot = [s[@"window"][@"slot"] unsignedIntegerValue];
  if (!f.windowFrame && slot > 1 && slot <= f.targets.count) {
    NSRect chosen = Box(s[@"rect"]);
    NSBezierPath *covers = [NSBezierPath bezierPath];
    for (NSUInteger i=0; i+1<slot; ++i) {
      NSRect cover = NSIntersectionRect(chosen,ShatterRect(f.targets[i][@"rect"]));
      if (!NSIsEmptyRect(cover)) [covers appendBezierPathWithRect:cover];
    }
    [covers fill];
  }
  CGFloat weight = SHContrast() || [s[@"dragging"] boolValue] ? 2 : 1;
  for (NSDictionary *area in areas) {
    NSRect rect = NSIntersectionRect(Box(area[@"rect"]),bounds);
    if ([area[@"shape"] isEqual:@"ellipse"] || [area[@"shape"] isEqual:@"freehand"]) {
      NSBezierPath *path = Outline(area,bounds);
      path.lineJoinStyle = NSLineJoinStyleRound;
      [[NSColor colorWithWhite:0 alpha:0.6] setStroke];
      path.lineWidth = weight+2;
      [path stroke];
      [accent setStroke];
      path.lineWidth = weight;
      [path stroke];
    } else {
      Frame(NSInsetRect(rect,-1,-1),1,[NSColor colorWithWhite:0 alpha:0.60]);
      Frame(rect,weight,accent);
    }
  }
}

static NSRect DrawRuler(SHFrozen *f, NSRect screen, NSColor *accent, NSRect bar) {
  NSDictionary *line = f.selection[@"ruler"], *pt = f.ruler[@"points"], *px = f.ruler[@"pixels"];
  CGFloat bottom = NSIsEmptyRect(bar) ? NSMaxY(screen)-6 : NSMinY(bar)-6;
  NSRect tag = NSZeroRect;
  if (f.hoverRun) {
    BOOL vertical = [f.selection[@"axis"] isEqual:@"vertical"];
    CGFloat first = [f.hoverRun[@"first"] doubleValue], end = [f.hoverRun[@"end"] doubleValue];
    NSPoint p = NSMakePoint([f.selection[@"x"] doubleValue],[f.selection[@"y"] doubleValue]);
    NSBezierPath *guide = NSBezierPath.bezierPath;
    [guide moveToPoint:vertical ? NSMakePoint(p.x,first) : NSMakePoint(first,p.y)];
    [guide lineToPoint:vertical ? NSMakePoint(p.x,end) : NSMakePoint(end,p.y)];
    [[NSColor colorWithWhite:0 alpha:.55] setStroke];
    guide.lineWidth = 3;
    [guide stroke];
    [NSColor.whiteColor setStroke];
    guide.lineWidth = 1;
    [guide stroke];
    if (NSPointInRect(p,screen) && !NSPointInRect(p,bar)) {
      NSString *label = [NSString stringWithFormat:@"%@ px   %@%%",f.hoverRun[@"pixels"],f.selection[@"tolerance"]];
      CGFloat w = ceil([label sizeWithAttributes:Type(12)].width)+18;
      CGFloat x = Fit(p.x+16,w,NSMinX(screen)+6,NSMaxX(screen)-6);
      CGFloat y = Fit(p.y+40 <= bottom ? p.y+14 : p.y-40,26,NSMinY(screen)+6,bottom);
      tag = NSMakeRect(x,y,w,26);
      Plate(tag);
      [label drawAtPoint:NSMakePoint(x+9,y+5) withAttributes:Type(12)];
    }
  }
  if (!pt || !px) return tag;
  for (NSDictionary *previous in f.selection[@"rulers"]) {
    NSPoint start = NSMakePoint([previous[@"x"] doubleValue], [previous[@"y"] doubleValue]);
    NSPoint end = NSMakePoint([previous[@"x2"] doubleValue], [previous[@"y2"] doubleValue]);
    NSBezierPath *saved = NSBezierPath.bezierPath;
    [saved moveToPoint:start];
    [saved lineToPoint:end];
    [[NSColor colorWithWhite:0 alpha:.65] setStroke];
    saved.lineWidth = 4;
    [saved stroke];
    [[accent colorWithAlphaComponent:.8] setStroke];
    saved.lineWidth = 2;
    [saved stroke];
  }
  NSPoint a = NSMakePoint([line[@"x"] doubleValue],[line[@"y"] doubleValue]);
  NSPoint b = NSMakePoint([line[@"x2"] doubleValue],[line[@"y2"] doubleValue]);
  NSBezierPath *path = NSBezierPath.bezierPath;
  [path moveToPoint:a];
  [path lineToPoint:b];
  [[NSColor colorWithWhite:0 alpha:0.65] setStroke];
  path.lineWidth = 4;
  [path stroke];
  [accent setStroke];
  path.lineWidth = 2;
  [path stroke];
  for (NSValue *point in @[[NSValue valueWithPoint:a],[NSValue valueWithPoint:b]]) {
    NSPoint p = point.pointValue;
    NSBezierPath *dot = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(p.x-4,p.y-4,8,8)];
    [NSColor.blackColor setStroke];
    [dot stroke];
    [accent setFill];
    [dot fill];
  }
  if (!NSPointInRect(b,NSInsetRect(screen,-1,-1))) return tag;
  NSString *points = [NSString stringWithFormat:@"%.2f pt    %.2f × %.2f pt    %.2f°",
    [pt[@"distance"] doubleValue],[pt[@"w"] doubleValue],[pt[@"h"] doubleValue],[pt[@"degrees"] doubleValue]];
  NSString *pixels = [NSString stringWithFormat:@"%.2f px    %.0f × %.0f px",
    [px[@"distance"] doubleValue],[px[@"w"] doubleValue],[px[@"h"] doubleValue]];
  CGFloat w = ceil(MAX([points sizeWithAttributes:Type(13)].width,[pixels sizeWithAttributes:Type(13)].width))+24;
  CGFloat x = Fit((a.x+b.x-w)/2,w,NSMinX(screen)+6,NSMaxX(screen)-6);
  CGFloat y = MIN(a.y,b.y)-66;
  if (y < NSMinY(screen)+6) y = MAX(a.y,b.y)+18;
  y = Fit(y,52,NSMinY(screen)+6,bottom);
  if (NSIntersectsRect(NSMakeRect(x,y,w,52),tag)) {
    y = NSMinY(tag)-58 >= NSMinY(screen)+6 ? NSMinY(tag)-58 : NSMaxY(tag)+6;
  }
  NSRect readout = NSMakeRect(x,y,w,52);
  Plate(readout);
  [points drawAtPoint:NSMakePoint(x+12,y+7) withAttributes:Type(13)];
  [pixels drawAtPoint:NSMakePoint(x+12,y+28) withAttributes:Type(13)];
  return readout;
}

static NSRect SamplePlate(SHFrozen *f, NSRect screen, NSRect bar) {
  if (NSIsEmptyRect(bar)) return NSZeroRect;
  NSUInteger count = [f.picker[@"sliders"] count];
  CGFloat w = count ? 336 : MAX(190,ceil([f.picker[@"info"] sizeWithAttributes:Type(13)].width)+24);
  w = MIN(w,MAX(1,NSWidth(screen)-16));
  CGFloat h = 58 + count*24;
  return NSMakeRect(round(NSMidX(screen)-w/2),NSMinY(bar)-h-7,w,h);
}

static NSRect Swatch(NSRect plate, NSInteger i) {
  return NSMakeRect(NSMinX(plate)+12+i*21,NSMinY(plate)+32,17,17);
}

static NSRect SliderTrack(NSRect plate, NSInteger i) {
  return NSMakeRect(NSMinX(plate)+34,NSMinY(plate)+65+i*24,MAX(1,NSWidth(plate)-84),4);
}

static void DrawSample(SHFrozen *f, NSRect screen, NSRect bar) {
  NSString *value = f.picker[@"info"];
  if (!value.length) return;
  NSArray *colors = f.picker[@"swatches"];
  NSRect plate = SamplePlate(f,screen,bar);
  CGFloat x = NSMinX(plate), y = NSMinY(plate);
  Plate(plate);
  NSMutableParagraphStyle *line = [NSMutableParagraphStyle new];
  line.lineBreakMode = NSLineBreakByTruncatingTail;
  NSMutableDictionary *style = [Type(13) mutableCopy];
  style[NSParagraphStyleAttributeName] = line;
  [value drawInRect:NSMakeRect(x+12,y+8,MAX(1,NSWidth(plate)-24),18) withAttributes:style];
  NSInteger row = 0;
  for (NSDictionary *slider in f.picker[@"sliders"]) {
    NSRect track = SliderTrack(plate,row++);
    CGFloat fraction = [slider[@"value"] doubleValue]/[slider[@"max"] doubleValue];
    CGFloat thumb = NSMinX(track)+NSWidth(track)*fraction;
    [[slider[@"key"] uppercaseString] drawAtPoint:NSMakePoint(x+12,NSMidY(track)-7) withAttributes:Type(12)];
    [[NSColor colorWithWhite:1 alpha:.26] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:track xRadius:2 yRadius:2] fill];
    [[NSColor colorWithSRGBRed:0.2 green:0.95 blue:0.51 alpha:1] setFill];
    NSRectFill(NSMakeRect(NSMinX(track),NSMinY(track),NSWidth(track)*fraction,NSHeight(track)));
    [NSColor.whiteColor setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(thumb-5,NSMidY(track)-5,10,10)] fill];
    NSString *number = [slider[@"value"] stringValue];
    [number drawAtPoint:NSMakePoint(NSMaxX(plate)-12-[number sizeWithAttributes:Type(12)].width,NSMidY(track)-7) withAttributes:Type(12)];
  }
  BOOL adjusting = [f.picker[@"sliders"] count] && NSWidth(plate) > 218;
  NSInteger i = 0;
  if (adjusting || !colors.count) colors = [colors arrayByAddingObject:f.picker[@"hex"]];
  for (NSString *hex in colors) {
    if (hex.length != 7 && hex.length != 9) continue;
    [ShatterColor([hex substringToIndex:7]) setFill];
    NSRect bounds = adjusting && i == colors.count-1 ? NSMakeRect(NSMaxX(plate)-36,y+29,24,24) : Swatch(plate,i);
    NSBezierPath *swatch = [NSBezierPath bezierPathWithRoundedRect:bounds xRadius:3 yRadius:3];
    [swatch fill];
    [[NSColor colorWithWhite:1 alpha:0.25] setStroke];
    [swatch stroke];
    i++;
  }
}

static BOOL IsLabelDraft(NSDictionary *draft) {
  NSString *kind = draft[@"kind"];
  return [kind isEqual:@"text"] || [kind isEqual:@"callout"] || [kind isEqual:@"emoji"];
}

static void DrawGrips(NSDictionary *guides, NSColor *accent) {
  NSRect box = Box(guides[@"box"]);
  if (!NSIsEmptyRect(box)) {
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:box xRadius:5 yRadius:5];
    [[NSColor colorWithWhite:0 alpha:.7] setStroke];
    outline.lineWidth = 3;
    [outline stroke];
    [accent setStroke];
    outline.lineWidth = 1.5;
    [outline stroke];
  }
  for (NSDictionary *point in guides[@"points"]) {
    NSRect frame = NSMakeRect([point[@"x"] doubleValue]-4,[point[@"y"] doubleValue]-4,8,8);
    [NSColor.blackColor setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(frame,-1,-1)] fill];
    [NSColor.whiteColor setFill];
    [[NSBezierPath bezierPathWithOvalInRect:frame] fill];
    [accent setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(frame,2,2)] fill];
  }
}

static NSPoint LoupeOrigin(NSRect frame, NSRect room, NSPoint point, NSRect region, NSRect badge) {
  if (NSIsEmptyRect(region) || !NSIntersectsRect(frame,region)) return frame.origin;
  CGFloat w = NSWidth(frame), h = NSHeight(frame);
  CGFloat x = NSMinX(frame), y = NSMinY(frame);
  NSPoint choices[] = {
    {NSMinX(region)-w-10,y}, {NSMaxX(region)+10,y}, {x,NSMinY(region)-h-10}, {x,NSMaxY(region)+10},
    {point.x-w-24,point.y+24}, {point.x+24,point.y-24-h}, {point.x-w-24,point.y-24-h},
    {point.x+24,point.y+24}
  };
  NSPoint best = frame.origin;
  CGFloat cost = MAX(w,h)*2;
  for (NSUInteger i = 0; i < sizeof choices / sizeof *choices; i++) {
    NSRect candidate = NSMakeRect(choices[i].x,choices[i].y,w,h);
    if (!NSContainsRect(room,candidate) || NSIntersectsRect(candidate,NSInsetRect(region,-7,-7))) continue;
    if (!NSIsEmptyRect(badge) && NSIntersectsRect(candidate,NSInsetRect(badge,-6,-6))) continue;
    if (NSPointInRect(point,NSInsetRect(candidate,-18,-18))) continue;
    CGFloat distance = fabs(NSMidX(candidate)-point.x) + fabs(NSMidY(candidate)-point.y) - (w+h)/2;
    if (distance < cost) { best = choices[i]; cost = distance; }
  }
  return best;
}

static void DrawSelection(SHFrozen *f, NSRect screen, BOOL editingText) {
  NSDictionary *s = f.selection;
  NSRect r = Box(s[@"rect"]);
  if (f.source) r = NSIntersectionRect(r,f.pictureBounds);
  NSColor *accent = [NSColor colorWithSRGBRed:0.2 green:0.95 blue:0.51 alpha:1];
  NSArray *buttons = Buttons(f,screen);
  NSRect bar = BarBounds(buttons);
  BOOL measuring = [s[@"mode"] isEqual:@"ruler"], picking = [s[@"mode"] isEqual:@"picker"];
  NSPoint p = DisplayPointer(f);
  NSRect badge = measuring ? DrawRuler(f,screen,accent,bar) : NSZeroRect;
  NSString *size = nil;
  BOOL choosingWindow = [f.purpose isEqual:@"window"] || [s[@"window"][@"slot"] unsignedIntegerValue] > 0;
  NSCursor *cursor = choosingWindow ? (NSIsEmptyRect(r) ? NSCursor.arrowCursor : NSCursor.pointingHandCursor) : nil;
  if (choosingWindow && [f.windowFrame[@"slot"] isEqual:s[@"window"][@"slot"]]) {
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(r);
    [[NSColor colorWithWhite:.15 alpha:1] setFill];
    NSRectFill(r);
    Paint((__bridge CGImageRef)f.windowFrame[@"image"],Box(f.windowFrame[@"frame"]));
    [NSGraphicsContext restoreGraphicsState];
  }
  if (picking && buttons.count) DrawSample(f,screen,bar);
  if (!measuring && !picking) {
    DrawAreas(f,screen,accent,editingText);
    if (f.guides) DrawGrips(f.guides,accent);
    NSDictionary *draft = s[@"draft"];
    if (!editingText && IsLabelDraft(draft) && ![draft[@"text"] length]) {
      NSRect caret = NSMakeRect([draft[@"x"] doubleValue],[draft[@"y"] doubleValue],2,20);
      [NSColor.blackColor setFill];
      NSRectFill(NSInsetRect(caret,-1,-1));
      [accent setFill];
      NSRectFill(caret);
    }
    if (!NSIsEmptyRect(r)) {
      for (NSDictionary *item in f.regionHandles) {
        NSRect handle = NSMakeRect([item[@"x"] doubleValue]-3,[item[@"y"] doubleValue]-3,6,6);
        BOOL active = [item[@"active"] boolValue];
        [NSColor.blackColor setFill];
        NSRectFill(NSInsetRect(handle,-1,-1));
        [(active ? accent : NSColor.whiteColor) setFill];
        NSRectFill(handle);
        if (active) {
          NSInteger dx = [item[@"dx"] integerValue], dy = [item[@"dy"] integerValue];
          NSCursorFrameResizePosition position = dx < 0 ? NSCursorFrameResizePositionLeft : dx > 0 ? NSCursorFrameResizePositionRight : 0;
          if (dy) position |= dy < 0 ? NSCursorFrameResizePositionTop : NSCursorFrameResizePositionBottom;
          cursor = [NSCursor frameResizeCursorFromPosition:position inDirections:NSCursorFrameResizeDirectionsAll];
        }
      }
      NSUInteger slot = [s[@"window"][@"slot"] unsignedIntegerValue];
      NSDictionary *target = choosingWindow && slot && slot <= f.targets.count ? f.targets[slot-1] : nil;
      NSRect frame = target[@"frame"] ? Box(target[@"frame"]) : r;
      CGFloat scale = [f scaleFor:r];
      CGFloat width = f.windowFrame ? [f.windowFrame[@"w"] doubleValue] : frame.size.width*scale;
      CGFloat height = f.windowFrame ? [f.windowFrame[@"h"] doubleValue] : frame.size.height*scale;
      size = [NSString stringWithFormat:@"%.0f × %.0f", width, height];
      if ([s[@"window"][@"count"] integerValue] > 1)
        size = [NSString stringWithFormat:@"%@ of %@   %@",s[@"window"][@"index"],s[@"window"][@"count"],size];
      else if ([s[@"fixed"] boolValue] && [s[@"areas"] count])
        size = [NSString stringWithFormat:@"%@ of %lu   %@",s[@"active_area"],(unsigned long)[s[@"areas"] count]+1,size];
      if (target) {
        NSString *app = target[@"app"], *title = target[@"title"];
        if (app.length) size = [NSString stringWithFormat:@"%@   %@",app,size];
        if (title.length && ![title isEqual:app]) size = [NSString stringWithFormat:@"%@   %@",size,title];
        size = [[size componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
      }
      if ([s[@"redraw_freehand"] boolValue]) size = [@"Freehand   " stringByAppendingString:size];
      if ([s[@"next_tool"] length]) {
        NSArray *next = DrawingChoice(s[@"next_tool"]);
        if (next) size = [NSString stringWithFormat:@"%@   %@",next[1],size];
      }
      if ([s[@"notice"] length]) size = s[@"notice"];
      CGFloat w = ceil([size sizeWithAttributes:Type(13)].width) + 20;
      if (choosingWindow) w = MIN(w,MIN(480,NSWidth(screen)-8));
      CGFloat x = Fit(floor(NSMidX(r)-w/2), w, NSMinX(screen)+4, NSMaxX(screen)-4);
      CGFloat y = NSMinY(r) - 36;
      if (y < NSMinY(screen)+4) y = (NSMinY(bar) > NSMaxY(r) || NSHeight(r) < 46 ? NSMaxY(r) : MAX(NSMinY(screen),NSMinY(r)))+10;
      if (NSPointInRect(p, screen) && w+8 <= NSWidth(screen) && NSHeight(screen) >= 34) {
        y = Fit(y,26,NSMinY(screen)+4,NSMaxY(screen)-4);
        if (NSIntersectsRect(bar,NSMakeRect(x,y,w,26))) {
          CGFloat above = NSMinY(bar)-32, below = NSMaxY(bar)+6;
          CGFloat left = NSMinX(bar)-w-6, right = NSMaxX(bar)+6;
          if (NSMaxY(bar) <= NSMinY(r) && above >= NSMinY(screen)+4) y = above;
          else if (NSMinY(bar) >= NSMaxY(r) && below+26 <= NSMaxY(screen)-4) y = below;
          else if (left >= NSMinX(screen)+4) x = left;
          else if (right+w <= NSMaxX(screen)-4) x = right;
          else if (NSMaxY(bar) <= NSMinY(r)) y = NSMinY(r)+10;
          else if (NSMinY(bar) >= NSMaxY(r)) y = NSMaxY(r)-36;
          else y = above >= NSMinY(screen)+4 ? above : below;
        }
        y = ClearRow(f,screen,NSMakeRect(x,y,w,26),bar);
        if (y >= NSMinY(screen)+4 && y+26 <= NSMaxY(screen)-4) badge = NSMakeRect(x,y,w,26);
      }
    }
  }
  if ([s[@"crosshair"] boolValue] && !f.barPointer && !NSPointInRect(p,bar) && NSPointInRect(p,screen)) {
    for (int i=1; i>=0; i--) {
      [(i ? [NSColor colorWithWhite:0 alpha:.5] : [NSColor colorWithWhite:1 alpha:.85]) setFill];
      NSRectFillUsingOperation(NSMakeRect(NSMinX(screen),p.y-i,p.x-NSMinX(screen)-4,1+2*i),NSCompositingOperationSourceOver);
      NSRectFillUsingOperation(NSMakeRect(p.x+5,p.y-i,NSMaxX(screen)-p.x-5,1+2*i),NSCompositingOperationSourceOver);
      NSRectFillUsingOperation(NSMakeRect(p.x-i,NSMinY(screen),1+2*i,p.y-NSMinY(screen)-4),NSCompositingOperationSourceOver);
      NSRectFillUsingOperation(NSMakeRect(p.x-i,p.y+5,1+2*i,NSMaxY(screen)-p.y-5),NSCompositingOperationSourceOver);
    }
  }
  if (size && !NSIsEmptyRect(badge)) {
    Plate(badge);
    if (choosingWindow) [size drawWithRect:NSInsetRect(badge,10,5) options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine attributes:Type(13) context:nil];
    else [size drawAtPoint:NSMakePoint(NSMinX(badge)+10,NSMinY(badge)+5) withAttributes:Type(13)];
  }
  if (f.barPointer) p = f.barPointer.pointValue;
  NSRect sample = picking ? SamplePlate(f,screen,bar) : NSZeroRect;
  DrawBar(buttons,p,accent,screen,picking ? sample : badge,!NSIsEmptyRect(r) && NSMinY(bar) > NSMaxY(r));
  if (!NSPointInRect(p, screen)) return;
  if (NSPointInRect(p,bar) || NSPointInRect(p,sample)) cursor = NSCursor.arrowCursor;
  if (cursor) {
    NSImage *image = cursor.image;
    NSPoint hot = cursor.hotSpot;
    [image drawInRect:(NSRect){{p.x-hot.x,p.y-hot.y},image.size} fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    return;
  }
  for (int i=0; i<2; i++) {
    [(i ? NSColor.whiteColor : [NSColor colorWithWhite:0 alpha:0.58]) setFill];
    CGFloat d = 1-i;
    for (int side=0; side<2; side++) {
      CGFloat start = side ? 4 : -16;
      NSRectFill(NSMakeRect(p.x + start, p.y-d, 13, 1+2*d));
      NSRectFill(NSMakeRect(p.x-d, p.y + start, 1+2*d, 13));
    }
  }
  if (measuring || (!picking && [s[@"fixed"] boolValue] && ![s[@"dragging"] boolValue])) return;
  if ([s[@"tool"] length] && ![s[@"tool"] isEqual:@"select"]) return;
  NSDictionary *loupe = s[picking ? @"picker_loupe" : @"loupe"];
  if (loupe && ![loupe[@"visible"] boolValue]) return;
  NSInteger columns = [loupe[@"pixels"] ?: @13 integerValue], rows = columns-2;
  CGFloat cell = [loupe[@"scale"] ?: @10 doubleValue];
  CGFloat bottom = !NSIsEmptyRect(sample) ? NSMinY(sample)-6 : !NSIsEmptyRect(bar) ? NSMinY(bar)-6 : NSMaxY(screen)-4;
  while (cell > 4 && (columns*cell+16 > NSWidth(screen) || rows*cell+52 > bottom-NSMinY(screen))) cell -= 2;
  CGFloat w = MAX(138,columns*cell+8), h = rows*cell+48;
  if (NSWidth(screen) < w+8 || bottom-NSMinY(screen) < h+4) return;
  CGFloat lx = p.x+24+w <= NSMaxX(screen) ? p.x+24 : p.x-24-w;
  CGFloat ly = p.y+24+h <= bottom ? p.y+24 : p.y-24-h;
  lx = Fit(lx,w,NSMinX(screen)+4,NSMaxX(screen)-4);
  ly = Fit(ly,h,NSMinY(screen)+4,bottom);
  if (!NSIsEmptyRect(badge) && NSIntersectsRect(NSMakeRect(lx,ly,w,h),NSInsetRect(badge,-6,-6))) {
    if (NSMaxY(badge)+6+h <= bottom) ly = NSMaxY(badge)+6;
    else if (NSMinY(badge)-h-6 >= NSMinY(screen)+4) ly = NSMinY(badge)-h-6;
    else lx = NSMidX(badge) < NSMidX(screen) ? NSMaxX(screen)-4-w : NSMinX(screen)+4;
  }
  if (!picking) {
    NSRect room = NSMakeRect(NSMinX(screen)+4,NSMinY(screen)+4,NSWidth(screen)-8,bottom-NSMinY(screen)-4);
    NSPoint origin = LoupeOrigin(NSMakeRect(lx,ly,w,h),room,p,r,badge);
    lx = origin.x;
    ly = origin.y;
  }
  Plate(NSMakeRect(lx,ly,w,h));
  NSPoint q = [f pixelsFor:NSMakeRect(p.x,p.y,1,1)].origin;
  NSRect lens = NSMakeRect(lx+(w-columns*cell)/2,ly+4,columns*cell,rows*cell);
  [NSGraphicsContext saveGraphicsState];
  [[NSBezierPath bezierPathWithRoundedRect:lens xRadius:3 yRadius:3] addClip];
  NSRect patch = NSMakeRect(q.x-columns/2,q.y-rows/2,columns,rows);
  CGImageRef source = (__bridge CGImageRef)f.image;
  NSRect part = NSIntersectionRect(patch,NSMakeRect(0,0,CGImageGetWidth(source),CGImageGetHeight(source)));
  CGImageRef detail = CGImageCreateWithImageInRect(source,part);
  if (detail) {
    Paint(detail,NSMakeRect(lens.origin.x+cell*(part.origin.x-patch.origin.x),lens.origin.y+cell*(part.origin.y-patch.origin.y),
                           part.size.width*cell,part.size.height*cell));
    CGImageRelease(detail);
  }
  [[NSColor colorWithWhite:0 alpha:0.14] setFill];
  for (int i=1; i<columns; i++) NSRectFillUsingOperation(NSMakeRect(NSMinX(lens)+cell*i,NSMinY(lens),1,NSHeight(lens)),NSCompositingOperationSourceOver);
  for (int i=1; i<rows; i++) NSRectFillUsingOperation(NSMakeRect(NSMinX(lens),NSMinY(lens)+cell*i,NSWidth(lens),1),NSCompositingOperationSourceOver);
  NSRect center = NSMakeRect(NSMidX(lens)-cell/2,NSMidY(lens)-cell/2,cell,cell);
  Frame(NSInsetRect(center,-2,-2),2,NSColor.blackColor);
  Frame(NSInsetRect(center,-1,-1),1,accent);
  [NSGraphicsContext restoreGraphicsState];
  NSString *position = [NSString stringWithFormat:@"%.0f, %.0f",p.x,p.y];
  [position drawAtPoint:NSMakePoint(lx+10,ly+h-40) withAttributes:Type(12)];
  [[f colorAt:q] drawAtPoint:NSMakePoint(lx+10,ly+h-22) withAttributes:Type(12)];
  const uint8_t *rgb = [f sampleX:q.x y:q.y];
  [[NSColor colorWithSRGBRed:rgb[0]/255. green:rgb[1]/255. blue:rgb[2]/255. alpha:1] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(lx+w-28,ly+h-25,18,18) xRadius:3 yRadius:3] fill];
}

@interface SHPickPanel : NSPanel
@end
@implementation SHPickPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

@interface SHPickButton : NSAccessibilityElement
@property NSString *session;
@end
@implementation SHPickButton
- (BOOL)accessibilityPerformPress {
  if (!self.accessibilityEnabled || ![_session isEqual:frozen.token]) return NO;
  return ShatterCallback(^{
    ShatterEmit(@"overlay.input",@{@"session":self.session,@"action":@"key",@"key":self.accessibilityIdentifier});
  });
}
@end

@interface SHTextDraft : NSTextView
@property BOOL showsWords;
@property NSTextStorage *draftStorage;
@property (weak) SHPickView *owner;
@end

@interface SHDraftLayout : NSLayoutManager
@end

@implementation SHDraftLayout
- (void)drawGlyphsForGlyphRange:(NSRange)range atPoint:(NSPoint)point {
  SHTextDraft *editor = (SHTextDraft *)self.firstTextView;
  if (editor.showsWords || editor.hasMarkedText) [super drawGlyphsForGlyphRange:range atPoint:point];
}
@end

@interface SHPickView : NSView <NSTextViewDelegate>
@property BOOL barClick;
@property NSDictionary *slider;
@property NSRect sliderTrack;
@property CGFloat wheel;
@property NSRect desktop;
@property (weak) SHFrozen *frameSource;
@property SHTextDraft *textEditor;
@property NSClipView *textClip;
@property NSDictionary *laidOutDraft;
@property NSUInteger editing;
@property NSString *sentText;
@property NSUndoManager *textUndo;
- (void)sendKey:(NSString *)key shift:(BOOL)shift;
- (void)updateTextEditor:(BOOL)syncText;
- (void)removeTextEditor;
- (void)publishText;
- (void)refreshComposition;
@end

@implementation SHTextDraft
- (void)keyDown:(NSEvent *)event {
  if (event.isARepeat && (event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 53)) return;
  if (event.keyCode == 53 && !self.hasMarkedText) {
    [self.owner sendKey:@"escape" shift:NO];
    return;
  }
  [super keyDown:event];
}
- (void)setMarkedText:(id)text selectedRange:(NSRange)selection replacementRange:(NSRange)replacement {
  [super setMarkedText:text selectedRange:selection replacementRange:replacement];
  [self.owner refreshComposition];
}
- (void)unmarkText {
  [super unmarkText];
  [self.owner publishText];
  [self.owner refreshComposition];
}
@end

@implementation SHPickView
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (BOOL)needsPanelToBecomeKey { return YES; }
- (void)resetCursorRects {
  NSImage *blank = [[NSImage alloc] initWithSize:NSMakeSize(1,1)];
  [self addCursorRect:self.bounds cursor:[[NSCursor alloc] initWithImage:blank hotSpot:NSZeroPoint]];
}
- (void)cursorUpdate:(NSEvent *)event {
  NSImage *blank = [[NSImage alloc] initWithSize:NSMakeSize(1,1)];
  [[[NSCursor alloc] initWithImage:blank hotSpot:NSZeroPoint] set];
}
- (void)drawRect:(NSRect)dirty {
  if (!_frameSource) return;
  CGContextTranslateCTM(NSGraphicsContext.currentContext.CGContext, -_desktop.origin.x, -_desktop.origin.y);
  DrawSelection(_frameSource, _desktop, _textEditor.showsWords || _textEditor.hasMarkedText);
  if ((_textEditor.showsWords && _frameSource.pending) || _textEditor.hasMarkedText)
    Plate(NSOffsetRect(NSInsetRect(_textClip.frame,-8,-6),_desktop.origin.x,_desktop.origin.y));
  if (_frameSource.eventTime && !_frameSource.drawMS)
    _frameSource.drawMS = (NSProcessInfo.processInfo.systemUptime - _frameSource.eventTime) * 1000;
}
- (NSArray *)accessibilityChildren {
  NSMutableArray *children = [NSMutableArray array];
  if (_textEditor) [children addObject:_textEditor];
  for (NSDictionary *b in Buttons(_frameSource,_desktop)) {
    NSRect frame = DesktopRect(Box(b[@"bounds"]));
    SHPickButton *item = [SHPickButton new];
    item.accessibilityParent = self;
    item.accessibilityRole = NSAccessibilityButtonRole;
    item.accessibilityFrame = frame;
    item.accessibilityLabel = b[@"label"];
    item.accessibilityIdentifier = b[@"key"];
    item.accessibilityHelp = b[@"shortcut"];
    item.accessibilityEnabled = [b[@"enabled"] boolValue];
    item.accessibilitySelected = [b[@"active"] boolValue];
    item.accessibilityFocused = [b[@"focused"] boolValue];
    item.session = _frameSource.token;
    [children addObject:item];
  }
  return children;
}
- (void)sendKey:(NSString *)key shift:(BOOL)shift {
  if (!key || !_frameSource) return;
  [_frameSource flushPointer];
  [_frameSource emitInput:@{@"session":_frameSource.token,@"action":@"key",@"key":key,@"shift":@(shift)}];
}
- (void)removeTextEditor {
  if (!_textEditor) return;
  _textEditor.owner = nil;
  _textEditor.delegate = nil;
  [_textEditor.inputContext discardMarkedText];
  if (self.window.firstResponder == _textEditor) [self.window makeFirstResponder:self];
  _textClip.documentView = nil;
  [_textClip removeFromSuperview];
  _textClip = nil;
  _laidOutDraft = nil;
  _textEditor = nil;
  _sentText = nil;
  _textUndo = nil;
}
- (void)sizeTextEditor {
  SHFrozen *f = _frameSource;
  NSDictionary *draft = f.selection[@"draft"];
  NSDictionary *layout = draft[@"layout"];
  if ([_laidOutDraft isEqual:draft] && !_textEditor.hasMarkedText) return;
  _laidOutDraft = draft;
  CGFloat scale = MAX(1,[f scaleFor:f.extent]);
  BOOL problem = [layout[@"problem"] length] > 0;
  NSDictionary *mark = f.replacing ? f.marks[f.replacing-1] : f.marks.lastObject;
  NSDictionary *field = f.pending && !problem ? ShatterDraftField(mark) : nil;
  NSDictionary *attributes = field[@"attributes"];
  NSRect area = NSIntersectionRect(_desktop,Box(f.selection[@"rect"]));
  NSRect content = [field[@"content"] rectValue];
  if (field) {
    content.origin.x = f.extent.origin.x + content.origin.x/scale;
    content.origin.y = f.extent.origin.y + content.origin.y/scale;
  } else {
    NSRect body = Box(layout[@"body"]);
    CGFloat size = MAX(14,[layout[@"size"] doubleValue]);
    if (problem) {
      NSRect room = NSInsetRect(_desktop,12,12);
      NSRect bar = BarBounds(Buttons(f,_desktop));
      CGFloat width = MIN(NSWidth(room),MAX(290,size*18));
      CGFloat height = MIN(NSHeight(room),MAX(72,size*5));
      CGFloat above = NSMinY(area)-52-height, below = NSMaxY(area)+52;
      if (!NSIsEmptyRect(bar)) {
        if (NSMidY(bar) < NSMidY(area)) above = MIN(above,NSMinY(bar)-16-height);
        else below = MAX(below,NSMaxY(bar)+16);
      }
      CGFloat y = above >= NSMinY(room) ? above : below+height <= NSMaxY(room) ? below : NSMidY(area)-height/2;
      content = NSMakeRect(Fit(NSMidX(area)-width/2,width,NSMinX(room),NSMaxX(room)),
        Fit(y,height,NSMinY(room),NSMaxY(room)),width*scale,height*scale);
    } else {
      CGFloat width = MAX(size,NSWidth(body)), height = MAX(size*1.4,NSHeight(body));
      content = NSMakeRect(Fit([draft[@"x"] doubleValue],width,NSMinX(area),NSMaxX(area)),
        Fit([draft[@"y"] doubleValue],height,NSMinY(area),NSMaxY(area)),width*scale,height*scale);
    }
    attributes = @{NSFontAttributeName:[NSFont systemFontOfSize:size*scale weight:NSFontWeightMedium],
      NSForegroundColorAttributeName:NSColor.whiteColor};
  }
  if (!_textEditor.hasMarkedText) {
    NSFont *font = attributes[NSFontAttributeName];
    if (![_textEditor.font isEqual:font]) _textEditor.font = font;
    NSColor *ink = attributes[NSForegroundColorAttributeName] ?: NSColor.whiteColor;
    if (![_textEditor.textColor isEqual:ink]) _textEditor.textColor = ink;
    NSParagraphStyle *style = attributes[NSParagraphStyleAttributeName] ?: NSParagraphStyle.defaultParagraphStyle;
    if (![_textEditor.defaultParagraphStyle isEqual:style]) {
      _textEditor.defaultParagraphStyle = style;
      [_textEditor.textStorage addAttribute:NSParagraphStyleAttributeName value:style range:NSMakeRange(0,_textEditor.string.length)];
    }
    _textEditor.typingAttributes = attributes;
  }
  BOOL composing = _textEditor.hasMarkedText;
  _textEditor.showsWords = !field;
  _textClip.drawsBackground = composing;
  if (composing) {
    NSColor *ink = [_textEditor.textColor colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    _textClip.backgroundColor = ink.brightnessComponent < .6 ? NSColor.whiteColor : [NSColor colorWithWhite:.06 alpha:1];
  }
  NSSize box = NSMakeSize(MAX(1,NSWidth(content)),MAX(1,NSHeight(content)));
  if (composing && !problem) {
    CGFloat available = MAX(1,NSWidth(_desktop)-24)*scale;
    box.width = MIN(available,MAX(box.width,ceil(_textEditor.textStorage.size.width)+4*scale));
  }
  _textEditor.textContainer.containerSize = NSMakeSize(box.width,1000000);
  [_textEditor.layoutManager ensureLayoutForTextContainer:_textEditor.textContainer];
  NSRect used = [_textEditor.layoutManager usedRectForTextContainer:_textEditor.textContainer];
  if (composing && !problem) {
    NSRect room = NSInsetRect(_desktop,12,12);
    box.height = MAX(1,MIN(NSHeight(room)*scale,MAX(box.height,ceil(NSMaxY(used))+2*scale)));
    NSRect within = NSContainsRect(room,area) && box.width/scale <= NSWidth(area) && box.height/scale <= NSHeight(area) ? area : room;
    content.origin.x = Fit(content.origin.x,box.width/scale,NSMinX(within),NSMaxX(within));
    content.origin.y = Fit(content.origin.y,box.height/scale,NSMinY(within),NSMaxY(within));
  } else if (problem) {
    CGFloat height = MIN(box.height,MAX(ceil(NSMaxY(used))+scale*2,scale*20));
    if (content.origin.y < NSMinY(area)) content.origin.y += (box.height-height)/scale;
    box.height = height;
  }
  box.width += 2*scale;
  _textClip.frame = NSMakeRect(content.origin.x-_desktop.origin.x,content.origin.y-_desktop.origin.y,box.width/scale,box.height/scale);
  [_textClip setBoundsSize:box];
  _textEditor.frame = NSMakeRect(0,0,box.width,MAX(box.height,ceil(NSMaxY(used))+1));
  if (problem || composing) [_textEditor scrollRangeToVisible:_textEditor.selectedRange];
  else [_textClip scrollToPoint:NSZeroPoint];
  _textEditor.needsDisplay = YES;
}
- (void)updateTextEditor:(BOOL)syncText {
  NSDictionary *draft = _frameSource.selection[@"draft"];
  NSPoint at = NSMakePoint([draft[@"x"] doubleValue],[draft[@"y"] doubleValue]);
  if (!IsLabelDraft(draft) || [_frameSource.selection[@"dragging"] boolValue] || !NSPointInRect(at,_desktop)) {
    [self removeTextEditor];
    return;
  }
  NSString *text = draft[@"text"] ?: @"";
  NSUInteger editing = [_frameSource.selection[@"editing"] unsignedIntegerValue];
  if (_textEditor && _editing != editing) [self removeTextEditor];
  _editing = editing;
  if (!_textEditor) {
    NSTextStorage *storage = [NSTextStorage new];
    SHDraftLayout *manager = [SHDraftLayout new];
    NSTextContainer *container = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(1,1)];
    [storage addLayoutManager:manager];
    [manager addTextContainer:container];
    _textEditor = [[SHTextDraft alloc] initWithFrame:NSMakeRect(0,0,1,1) textContainer:container];
    _textEditor.draftStorage = storage;
    _textEditor.owner = self;
    _textEditor.accessibilityLabel = @"Selection text";
    _textEditor.delegate = self;
    _textEditor.drawsBackground = NO;
    _textEditor.richText = NO;
    _textEditor.allowsUndo = YES;
    _textUndo = [NSUndoManager new];
    _textEditor.automaticTextCompletionEnabled = NO;
    _textEditor.textContainerInset = NSZeroSize;
    container.lineFragmentPadding = 0;
    container.widthTracksTextView = NO;
    container.heightTracksTextView = NO;
    _textEditor.insertionPointColor = [NSColor colorWithSRGBRed:0.2 green:0.95 blue:0.51 alpha:1];
    _textEditor.selectedTextAttributes = @{NSBackgroundColorAttributeName:[NSColor.selectedTextBackgroundColor colorWithAlphaComponent:.48]};
    _textEditor.string = text;
    _sentText = [text copy];
    _textClip = [[NSClipView alloc] initWithFrame:NSMakeRect(0,0,1,1)];
    _textClip.documentView = _textEditor;
    [self addSubview:_textClip];
    if (self.window) [self.window makeFirstResponder:_textEditor];
    [_textEditor setSelectedRange:editing ? NSMakeRange(0,text.length) : NSMakeRange(text.length,0)];
  } else if (syncText && ![_textEditor.string isEqual:text]) {
    [_textEditor.inputContext discardMarkedText];
    _textEditor.string = text;
    [_textUndo removeAllActions];
    _sentText = [text copy];
    [_textEditor setSelectedRange:NSMakeRange(text.length,0)];
  }
  [self sizeTextEditor];
}
- (void)refreshComposition {
  if (!_textEditor || !_frameSource) return;
  _laidOutDraft = nil;
  [self sizeTextEditor];
  self.needsDisplay = YES;
}
- (void)publishText {
  if (!_frameSource || !_textEditor || _textEditor.hasMarkedText) return;
  NSString *text = _textEditor.string;
  if ([_sentText isEqual:text]) return;
  _sentText = [text copy];
  [_frameSource emitInput:@{@"session":_frameSource.token,@"action":@"type",@"text":text,@"replace":@YES}];
}
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view { return _textUndo; }
- (void)textDidChange:(NSNotification *)notification {
  ShatterCallback(^{
    self.needsDisplay = YES;
    [self publishText];
  });
}
- (BOOL)textView:(NSTextView *)view shouldChangeTextInRange:(NSRange)range replacementString:(NSString *)replacement {
  if (!replacement) return YES;
  __block BOOL allowed = NO;
  ShatterCallback(^{
    allowed = [[view.string stringByReplacingCharactersInRange:range withString:replacement] lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 4096;
  });
  return allowed;
}
- (BOOL)textView:(NSTextView *)view doCommandBySelector:(SEL)command {
  if (view.hasMarkedText || command != @selector(insertNewline:)) return NO;
  if (NSApp.currentEvent.modifierFlags & NSEventModifierFlagShift) return NO;
  return ShatterCallback(^{
    [self publishText];
    [self sendKey:@"return" shift:NO];
  });
}
- (void)slideAt:(NSPoint)p {
  [_frameSource flushPointer];
  double t = MAX(0,MIN(1,(p.x-NSMinX(_sliderTrack))/NSWidth(_sliderTrack)));
  [_frameSource emitInput:@{@"session":_frameSource.token,@"action":@"slide",
    @"channel":_slider[@"key"],@"value":@(lround(t*[_slider[@"max"] doubleValue]))}];
}
- (void)pointer:(NSEvent *)e action:(NSString *)action {
  if (!_frameSource) return;
  SHFrozen *frame = _frameSource;
  CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
  NSPoint raw = frame.inputTrace ? (e.window ? [e.window convertPointToScreen:e.locationInWindow] : e.locationInWindow) : NSEvent.mouseLocation;
  NSPoint current = NSMakePoint(floor(raw.x),floor(top-raw.y));
  NSPoint live = [frame limited:current];
  if (!NSEqualPoints(current,live) && frame == frozen && frame.screens && NSApp.active && self.window.visible &&
      CGWarpMouseCursorPosition(live) != kCGErrorSuccess) {
    frame.restriction = NSZeroRect;
    live = current;
  }
  frame.livePointer = [NSValue valueWithPoint:live];
  NSPoint p = live;
  BOOL mouse = e.type != NSEventTypeMouseMoved && e.type != NSEventTypeFlagsChanged;
  if (!mouse || _barClick || frame.barPointer || frame.focusedTool) [frame redraw];
  if (mouse) {
    frame.focusedTool = nil;
    NSPoint at = e.window ? [e.window convertPointToScreen:e.locationInWindow] : e.locationInWindow;
    p = [frame limited:NSMakePoint(floor(at.x),floor(top-at.y))];
  }
  NSArray *names = @[@"left",@"right",@"middle",@"back",@"forward"];
  if (mouse && (e.buttonNumber < 0 || e.buttonNumber >= names.count)) return;
  NSString *button = mouse ? names[e.buttonNumber] : nil;
  BOOL left = [button isEqual:@"left"];
  if (left && _slider) {
    [self slideAt:p];
    if ([action isEqual:@"up"]) { _barClick = NO; _slider = nil; }
    return;
  }
  NSArray *buttons = e.type == NSEventTypeMouseMoved || (left && ([action isEqual:@"down"] || _barClick)) ? Buttons(frame,_desktop) : nil;
  if (_frameSource.picker && buttons.count && (e.type == NSEventTypeMouseMoved || (left && [action isEqual:@"down"]))) {
    NSRect plate = SamplePlate(_frameSource,_desktop,BarBounds(buttons));
    if (NSPointInRect(p,plate)) {
      _frameSource.barPointer = nil;
      if ([action isEqual:@"down"]) {
        _barClick = YES;
        NSInteger row = 0;
        for (NSDictionary *slider in _frameSource.picker[@"sliders"]) {
          NSRect track = SliderTrack(plate,row++);
          if (NSPointInRect(p,NSInsetRect(track,-6,-9))) {
            _slider = slider;
            _sliderTrack = track;
            [self slideAt:p];
            return;
          }
        }
        for (NSInteger i = 0; i < (NSInteger)[_frameSource.picker[@"swatches"] count]; i++) {
          if (NSPointInRect(p,Swatch(plate,i))) [self sendKey:[NSString stringWithFormat:@"swatch-%ld",(long)i+1] shift:NO];
        }
      }
      return;
    }
  }
  if (left && _barClick) {
    frame.barPointer = [NSValue valueWithPoint:p];
    if ([action isEqual:@"up"]) {
      _barClick = NO;
      NSString *key = frame.pressedTool;
      frame.pressedTool = nil;
      frame.barPointer = nil;
      if (key.length && [key isEqual:ButtonAt(buttons,p)]) [self sendKey:key shift:NO];
    }
    return;
  }
  if (e.type == NSEventTypeMouseMoved && NSPointInRect(p,BarBounds(buttons))) {
    _frameSource.barPointer = [NSValue valueWithPoint:p];
    return;
  }
  _frameSource.barPointer = nil;
  if (left && [action isEqual:@"down"]) {
    _barClick = NO;
    NSString *key = ButtonAt(buttons,p);
    if (key) {
      _barClick = YES;
      frame.barPointer = [NSValue valueWithPoint:p];
      frame.pressedTool = key;
      [frame redraw];
      return;
    }
  }
  NSMutableDictionary *input = [@{@"session":_frameSource.token, @"action":action, @"x":@(p.x), @"y":@(p.y),
    @"shift":ShatterModifier(e,NSEventModifierFlagShift),
    @"option":ShatterModifier(e,NSEventModifierFlagOption),
    @"control":ShatterModifier(e,NSEventModifierFlagControl),
    @"command":ShatterModifier(e,NSEventModifierFlagCommand)} mutableCopy];
  if (button) input[@"button"] = button;
  if (left && [action isEqual:@"down"] && e.clickCount == 2) input[@"double"] = @YES;
  if ([action isEqual:@"move"]) {
    NSDictionary *prior = frame.pendingMove;
    if (prior && (prior[@"button"] || button)) {
      if (![prior[@"button"] isEqual:button] || ![prior[@"shift"] isEqual:input[@"shift"]] ||
          ![prior[@"option"] isEqual:input[@"option"]] || ![prior[@"command"] isEqual:input[@"command"]] ||
          ![prior[@"control"] isEqual:input[@"control"]] || frame.pendingSamples.count >= 255) {
        [frame flushPointer];
      } else if (![prior[@"x"] isEqual:input[@"x"]] || ![prior[@"y"] isEqual:input[@"y"]]) {
        if (!frame.pendingSamples) frame.pendingSamples = [NSMutableArray array];
        [frame.pendingSamples addObject:@[prior[@"x"],prior[@"y"]]];
      }
    }
    frame.pendingMove = input;
    if (!frame.moveQueued && !frame.inputTrace) {
      frame.moveQueued = YES;
      __weak SHFrozen *weakFrame = frame;
      dispatch_async(dispatch_get_main_queue(), ^{
        ShatterCallback(^{ [weakFrame flushPointer]; });
      });
    }
  } else {
    [_frameSource flushPointer];
    [frame emitInput:input];
  }
}
- (void)scrollWheel:(NSEvent *)e {
  CGFloat delta = e.scrollingDeltaY;
  if (!delta && (e.modifierFlags & NSEventModifierFlagShift)) delta = e.scrollingDeltaX;
  if (!_frameSource || !delta || e.momentumPhase != NSEventPhaseNone) return;
  if (e.phase == NSEventPhaseBegan) _wheel = 0;
  _wheel += e.hasPreciseScrollingDeltas ? delta / 18 : delta;
  NSInteger steps = trunc(_wheel);
  if (!steps) return;
  _wheel -= steps;
  [_frameSource flushPointer];
  ShatterEmit(@"overlay.input",@{@"session":_frameSource.token,@"action":@"wheel",@"steps":@(MAX(-100,MIN(100,steps))),
    @"option":ShatterModifier(e,NSEventModifierFlagOption),@"shift":ShatterModifier(e,NSEventModifierFlagShift)});
}
- (void)mouseMoved:(NSEvent *)e { [self pointer:e action:@"move"]; }
- (void)mouseDragged:(NSEvent *)e { [self pointer:e action:@"move"]; }
- (void)mouseDown:(NSEvent *)e { [self pointer:e action:@"down"]; }
- (void)mouseUp:(NSEvent *)e { [self pointer:e action:@"up"]; }
- (void)otherMouseDown:(NSEvent *)e { [self pointer:e action:@"down"]; }
- (void)otherMouseDragged:(NSEvent *)e { [self pointer:e action:@"move"]; }
- (void)otherMouseUp:(NSEvent *)e { [self pointer:e action:@"up"]; }
- (void)rightMouseDown:(NSEvent *)e { [self pointer:e action:@"down"]; }
- (void)rightMouseDragged:(NSEvent *)e { [self pointer:e action:@"move"]; }
- (void)rightMouseUp:(NSEvent *)e { [self pointer:e action:@"up"]; }
- (void)flagsChanged:(NSEvent *)e { [self pointer:e action:@"move"]; }
- (BOOL)performKeyEquivalent:(NSEvent *)e {
  if (!_textEditor && (e.modifierFlags & NSEventModifierFlagCommand) && ([@[@"s",@"c",@"z"] containsObject:e.charactersIgnoringModifiers.lowercaseString] || (_frameSource.picker && [e.charactersIgnoringModifiers.lowercaseString isEqual:@"v"]))) {
    [self keyDown:e];
    return YES;
  }
  return [super performKeyEquivalent:e];
}
- (BOOL)toolbarKey:(NSEvent *)event {
  SHFrozen *frame = _frameSource;
  BOOL tab = event.keyCode == 48;
  NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
  if (_textEditor || (mods & (NSEventModifierFlagCommand | NSEventModifierFlagOption)) ||
      ((mods & NSEventModifierFlagControl) && !tab) || (!frame.focusedTool && !(tab && (mods & NSEventModifierFlagControl)))) return NO;
  NSArray *buttons = [Buttons(frame,_desktop) filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *b, NSDictionary *bindings) {
    return [b[@"enabled"] boolValue];
  }]];
  NSInteger count = buttons.count;
  NSUInteger at = [[buttons valueForKey:@"key"] indexOfObject:frame.focusedTool ?: @""];
  NSString *target = frame.focusedTool;
  frame.focusedTool = nil;
  self.needsDisplay = YES;
  if (event.keyCode == 53) return YES;
  if (event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 49) {
    if (!event.isARepeat && at != NSNotFound) [self sendKey:target shift:NO];
    return YES;
  }
  if (!tab && (event.keyCode < 123 || event.keyCode > 126)) return NO;
  if (!count) return YES;
  BOOL previous = tab ? (event.modifierFlags & NSEventModifierFlagShift) != 0 : event.keyCode == 123 || event.keyCode == 126;
  NSInteger next = at == NSNotFound ? (previous ? count-1 : 0) : ((NSInteger)at+count+(previous ? -1 : 1))%count;
  frame.focusedTool = buttons[next][@"key"];
  frame.focusDisplay = _desktop;
  [frame redraw];
  for (NSAccessibilityElement *item in self.accessibilityChildren) {
    if ([item.accessibilityIdentifier isEqual:frame.focusedTool]) {
      NSAccessibilityPostNotification(item,NSAccessibilityFocusedUIElementChangedNotification);
      break;
    }
  }
  return YES;
}
- (void)keyDown:(NSEvent *)e {
  if (!_frameSource || (e.isARepeat && (e.keyCode == 36 || e.keyCode == 76 || e.keyCode == 49 || e.keyCode == 53))) return;
  if ([self toolbarKey:e]) return;
  NSString *key = @{@53:@"escape",@36:@"return",@76:@"return",@123:@"left",@124:@"right",
                    @125:@"down",@126:@"up",@51:@"backspace",@117:@"delete",@48:@"tab"}[@(e.keyCode)];
  BOOL command = (e.modifierFlags & NSEventModifierFlagCommand) != 0;
  if (e.isARepeat && (!key || [@[@"return",@"tab"] containsObject:key])) return;
  if (!key) {
    key = e.keyCode == 49 ? @"space" : e.charactersIgnoringModifiers.lowercaseString;
    if ([e.characters isEqual:@"~"]) key = @"~";
    if (command) key = [@"cmd+" stringByAppendingString:key ?: @""];
  }
  if ([key length] && (e.modifierFlags & (NSEventModifierFlagControl | NSEventModifierFlagOption)) &&
      [@[@"left",@"right",@"up",@"down"] containsObject:key]) {
    [_frameSource flushPointer];
    ShatterEmit(@"overlay.input",@{@"session":_frameSource.token,@"action":@"key",@"key":key,
      @"shift":ShatterModifier(e,NSEventModifierFlagShift),
      @"control":ShatterModifier(e,NSEventModifierFlagControl),
      @"option":ShatterModifier(e,NSEventModifierFlagOption)});
    return;
  }
  [self sendKey:key shift:(e.modifierFlags & NSEventModifierFlagShift) != 0];
}
- (void)keyUp:(NSEvent *)e {
  if (e.keyCode == 49) [self sendKey:@"space-up" shift:NO];
}
@end

static void Present(SHFrozen *f) {
  if (!f.eventTime) {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (front && front.processIdentifier != NSProcessInfo.processInfo.processIdentifier) f.previousApp = front;
  }
  NSMutableArray *panels = [NSMutableArray array];
  if (!f.eventTime) f.panels = panels;
  f.backings = [NSMutableArray array];
  NSPanel *key = nil;
  for (NSScreen *display in f.screens ?: NSScreen.screens) {
    NSRect desktop = NSIntersectionRect(DesktopRect(display.frame),f.bounds);
    if (NSIsEmptyRect(desktop)) continue;
    NSRect screen = DesktopRect(desktop);
    NSPanel *panel = [[SHPickPanel alloc] initWithContentRect:NSMakeRect(0,0,screen.size.width,screen.size.height)
      styleMask:NSWindowStyleMaskBorderless
      backing:NSBackingStoreBuffered defer:NO screen:display];
    [panel setFrame:screen display:NO];
    panel.level = NSScreenSaverWindowLevel;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
                               NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    panel.becomesKeyOnlyIfNeeded = NO;
    panel.hidesOnDeactivate = NO;
    panel.acceptsMouseMovedEvents = YES;
    panel.ignoresMouseEvents = NO;
    panel.hasShadow = NO;
    panel.animationBehavior = NSWindowAnimationBehaviorNone;
    panel.backgroundColor = NSColor.blackColor;
    panel.sharingType = NSWindowSharingNone;
    NSView *base = panel.contentView;
    base.wantsLayer = YES;
    NSRect local = NSOffsetRect(DesktopRect(f.pictureBounds),-NSMinX(screen),-NSMinY(screen));
    CALayer *back = [CALayer layer];
    back.frame = local;
    back.contents = f.image;
    back.contentsGravity = kCAGravityResize;
    back.magnificationFilter = kCAFilterNearest;
    back.minificationFilter = kCAFilterNearest;
    [base.layer addSublayer:back];
    [f.backings addObject:back];
    SHPickView *view = [[SHPickView alloc] initWithFrame:base.bounds];
    view.desktop = desktop;
    view.accessibilityElement = YES;
    view.accessibilityRole = NSAccessibilityGroupRole;
    view.accessibilityLabel = @"Frozen picture";
    view.accessibilityHelp = @"Control-Tab moves to the selection tools.";
    view.frameSource = f;
    view.wantsLayer = YES;
    [view addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingActiveAlways |
      NSTrackingMouseMoved | NSTrackingCursorUpdate | NSTrackingInVisibleRect owner:view userInfo:nil]];
    [base addSubview:view];
    if ([f.options[@"overlay_animation"] boolValue]) SHAnimate(view,SHFreeze,SHRest);
    if (f.eventTime) {
      NSBitmapImageRep *target = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
      if (target) [view cacheDisplayInRect:view.bounds toBitmapImageRep:target];
      continue;
    }
    [panels addObject:panel];
    [panel makeFirstResponder:view];
    [panel orderFrontRegardless];
    if (NSPointInRect(NSEvent.mouseLocation,screen)) key = panel;
  }
  if (f.eventTime || !panels.count) return;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  [NSApp activateIgnoringOtherApps:YES];
#pragma clang diagnostic pop
  NSPanel *active = key ?: f.panels.firstObject;
  [active makeKeyAndOrderFront:nil];
  if (active) {
    SHPickView *activeView = (SHPickView *)active.contentView.subviews.lastObject;
    [active makeFirstResponder:activeView];
    [active invalidateCursorRectsForView:activeView];
  }
}

static id FileImage(NSString *path, ShatterError error) {
  if (![path isKindOfClass:NSString.class] || !path.length) {
    return ShatterFail(error, @"usage", @"Give the frozen picture path.");
  }
  if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
    return ShatterFail(error, @"not-found", @"The frozen picture was not found.");
  }
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  NSDictionary *props = source ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source,0,NULL)) : nil;
  NSInteger w = [props[(__bridge NSString *)kCGImagePropertyPixelWidth] integerValue];
  NSInteger h = [props[(__bridge NSString *)kCGImagePropertyPixelHeight] integerValue];
  if (w <= 0 || h <= 0 || w > 134217728/h) {
    if (source) CFRelease(source);
    return ShatterFail(error, @"refused", @"Choose a readable image up to 128 megapixels.");
  }
  NSDictionary *opts = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
    (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
    (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(MAX(w,h))};
  CGImageRef raw = [props[(__bridge NSString *)kCGImagePropertyOrientation] integerValue] > 1 ?
    CGImageSourceCreateThumbnailAtIndex(source,0,(__bridge CFDictionaryRef)opts) : CGImageSourceCreateImageAtIndex(source,0,NULL);
  CFRelease(source);
  if (!raw) return ShatterFail(error, @"failed", @"ImageIO could not read the frozen picture.");
  return CFBridgingRelease(raw);
}

static NSDictionary *End(BOOL confirmed);

static NSDictionary *Start(NSDictionary *input, NSDictionary *frame, ShatterError error) {
  if (frozen) return ShatterFail(error, @"busy", @"Finish the current selection or close the overlay first.");
  if (input[@"display_generation"] && (![input[@"display_generation"] isKindOfClass:NSNumber.class] ||
      [input[@"display_generation"] unsignedIntegerValue] != displayGeneration)) {
    return ShatterFail(error, @"conflict",@"The displays changed. Start a new selection.");
  }
  NSString *path = frame ? nil : input[@"path"];
  id image = frame ? frame[@"image"] : FileImage(path,error);
  if (!image) return nil;
  CGImageRef raw = (__bridge CGImageRef)image;
  NSInteger w = CGImageGetWidth(raw), h = CGImageGetHeight(raw);
  if (frame) {
    NSMutableDictionary *merged = [input mutableCopy];
    [merged addEntriesFromDictionary:frame];
    input = merged;
  }
  SHFrozen *f = [SHFrozen new];
  for (NSString *key in @[@"scale",@"origin_x",@"origin_y",@"x",@"y",@"front"]) {
    if (input[key] && !Coordinate(input[key])) {
      return ShatterFail(error, @"usage", @"Give valid display coordinates and scale.");
    }
  }
  f.scale = [(input[@"scale"] ?: @1) doubleValue];
  if (f.scale < 1 || f.scale > 8 || !isfinite(f.scale) || (!frame && f.scale != floor(f.scale))) {
    return ShatterFail(error, @"usage", @"Use a display scale from 1 to 8.");
  }
  f.bounds = NSMakeRect([input[@"origin_x"] integerValue], [input[@"origin_y"] integerValue],
                        frame ? floor(w/f.scale) : ceil(w/f.scale),frame ? floor(h/f.scale) : ceil(h/f.scale));
  if (NSIsEmptyRect(f.bounds)) return ShatterFail(error, @"usage",@"The picture is smaller than one point at that scale.");
  f.options = input[@"options"] ?: @{};
  if (frame || ([input[@"front"] boolValue] && !input[@"displays"])) {
    NSArray *screens = NSScreen.screens;
    if (frame) f.screens = screens;
    NSMutableArray *displays = [NSMutableArray array];
    for (NSScreen *screen in screens) {
      NSRect rect = NSIntersectionRect(DesktopRect(screen.frame),f.bounds);
      if (!NSIsEmptyRect(rect))
        [displays addObject:@{@"rect":Coordinates(rect),@"scale":@(frame ? MIN(f.scale,screen.backingScaleFactor) : f.scale)}];
    }
    f.displays = displays;
  } else {
    NSArray *layout = input[@"displays"] ?: @[Coordinates(f.bounds)];
    if (![layout isKindOfClass:NSArray.class] || !layout.count || layout.count > 9 ||
        (input[@"displays"] && [input[@"front"] boolValue])) {
      return ShatterFail(error, @"usage",@"Give one to nine simulated displays on an offscreen picture.");
    }
    NSMutableArray *displays = [NSMutableArray array];
    for (NSDictionary *item in layout) {
      NSRect r = Box(item);
      if (NSIsEmptyRect(r) || !NSEqualRects(r,NSIntegralRect(r)) || !NSContainsRect(f.bounds,r)) {
        return ShatterFail(error, @"usage",@"Give whole display rectangles inside the picture.");
      }
      for (NSDictionary *prior in displays) {
        if (NSIntersectsRect(Box(prior[@"rect"]),r)) return ShatterFail(error, @"usage",@"Simulated displays cannot overlap.");
      }
      [displays addObject:@{@"rect":Coordinates(r),@"scale":@((NSInteger)f.scale)}];
    }
    f.displays = displays;
  }
  NSMutableArray *targets = [NSMutableArray array], *controls = [NSMutableArray array];
  SelectionTargets(input[@"windows"],f.bounds,targets,controls,frame != nil);
  f.targets = targets;
  f.controls = controls;
  f.source = path;
  f.token = NSUUID.UUID.UUIDString;
  f.purpose = [input[@"purpose"] isKindOfClass:NSString.class] ? input[@"purpose"] : @"";
  f.afterSelect = [input[@"after_select"] isKindOfClass:NSString.class] ? input[@"after_select"] : @"";
  f.image = image;
  NSPoint p = NSMakePoint([input[@"x"] ?: @(floor(NSMidX(f.bounds))) doubleValue],
                          [input[@"y"] ?: @(floor(NSMidY(f.bounds))) doubleValue]);
  p.x = floor(Fit(p.x,1,NSMinX(f.bounds),NSMaxX(f.bounds)));
  p.y = floor(Fit(p.y,1,NSMinY(f.bounds),NSMaxY(f.bounds)));
  if ([f.options[@"overlay_restrict_pointer"] boolValue]) {
    f.restriction = Box(f.displays.firstObject[@"rect"]);
    for (NSDictionary *d in f.displays) if (NSPointInRect(p,Box(d[@"rect"]))) f.restriction = Box(d[@"rect"]);
    p = [f limited:p];
  }
  NSRect last = NSIntersectionRect(f.bounds, Box(input[@"last"]));
  f.selection = @{@"bounds":Coordinates(f.bounds),@"rect":Coordinates([f targetAt:p control:NO]),
                  @"x":@(p.x),@"y":@(p.y),@"last":Coordinates(last),@"preset":input[@"preset"] ?: @{}};
  if ([f.purpose isEqual:@"window"]) {
    NSArray *stack = [f windowsAt:p];
    if (stack.count) {
      NSMutableDictionary *initial = [f.selection mutableCopy];
      initial[@"window"] = @{@"index":@1, @"count":@(stack.count), @"front":initial[@"rect"], @"slot":stack[0][@"slot"]};
      f.selection = initial;
    }
  }
  f.extent = Box(f.selection[@"rect"]);
  if (![input[@"front"] boolValue] && [input[@"event_time"] isKindOfClass:NSNumber.class]) {
    f.eventTime = [input[@"event_time"] doubleValue];
    if (f.eventTime) Present(f);
  }
  frozen = f;
  if ([input[@"front"] boolValue]) {
    if (!ShatterMain(^{ Present(f); })) {
      End(NO);
      return ShatterFail(error, @"failed",@"Could not open the selection panels.");
    }
    if (!f.panels.count) {
      frozen = nil;
      return ShatterFail(error, @"not-found",@"No display matches the frozen picture.");
    }
  }
  __block NSMutableDictionary *reply;
  if (!ShatterMain(^{ reply = [[f state:@{}] mutableCopy]; })) {
    End(NO);
    return ShatterFail(error, @"failed",@"Could not read the selection.");
  }
  reply[@"changed"] = @YES;
  return reply;
}

static void ClosePanel(NSPanel *panel) {
  if (!ShatterCallback(^{ [panel close]; })) ShatterCallback(^{ [panel orderOut:nil]; });
}

static NSDictionary *End(BOOL confirmed) {
  if (!frozen) return @{@"open":@NO,@"changed":@NO};
  SHFrozen *ending = frozen;
  frozen = nil;
  [ending.drawTimer invalidate];
  ending.drawTimer = nil;
  ending.pendingMove = nil;
  NSRect rect = ending.extent;
  NSDictionary *receipt = @{@"session":ending.token,@"rect":Coordinates(rect),@"confirmed":@(confirmed),
    @"open":@NO,@"changed":@YES,@"front":(ending.panels.count ? @YES : @NO),@"scale":@(confirmed ? [ending scaleFor:rect] : ending.scale)};
  NSPanel *key = nil;
  for (NSPanel *panel in ending.panels) {
    ShatterCallback(^{
      SHPickView *view = (SHPickView *)panel.contentView.subviews.lastObject;
      view.frameSource = nil;
      [view removeTextEditor];
    });
    if (panel.isKeyWindow) key = panel;
    else ClosePanel(panel);
  }
  if (key) ClosePanel(key);
  if (ending.panels.count && NSApp.active) {
    [NSCursor.arrowCursor set];
    if (ending.previousApp && !ending.previousApp.terminated) [ending.previousApp activateWithOptions:0];
  }
  ShatterEmit(@"overlay.done",receipt);
  return receipt;
}

static NSDictionary *PickPicture(NSString *out, NSDictionary *group, id __strong *deferred, ShatterError error) {
  if (![out isKindOfClass:NSString.class] || !out.length) return ShatterFail(error, @"usage", @"Give a PNG output path.");
  if ([out.stringByResolvingSymlinksInPath isEqual:frozen.source.stringByResolvingSymlinksInPath]) {
    return ShatterFail(error, @"conflict", @"Choose a different output path from the frozen picture.");
  }
  if (group) {
    NSRect points = Box(group[@"rect"]);
    NSArray *areas = group[@"areas"];
    BOOL masked = NeedsMask(areas);
    NSBezierPath *mask = masked ? Mask(areas,frozen.pictureBounds) : nil;
    if (masked && (!mask || mask.empty)) return ShatterFail(error, @"usage",@"Draw a closed area.");
    CGImageRef crop = SelectedImage(frozen,points,mask);
    if (!crop) return ShatterFail(error, @"failed",@"Could not crop the frozen picture.");
    *deferred = CFBridgingRelease(crop);
  } else {
    CGImageRef image = (__bridge CGImageRef)frozen.image;
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:CGImageGetWidth(image)
      pixelsHigh:CGImageGetHeight(image) bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
      colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    CGContextRef c = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap].CGContext;
    if (!c) return ShatterFail(error, @"failed", @"Could not allocate the overlay picture.");
    [NSGraphicsContext saveGraphicsState];
    CGContextTranslateCTM(c,0,bitmap.pixelsHigh);
    CGContextScaleCTM(c,frozen.scale,-frozen.scale);
    CGContextTranslateCTM(c,-frozen.bounds.origin.x,-frozen.bounds.origin.y);
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
    Paint((__bridge CGImageRef)frozen.image, frozen.pictureBounds);
    for (NSDictionary *display in frozen.displays) {
      NSRect screen = Box(display[@"rect"]);
      [NSGraphicsContext saveGraphicsState];
      NSRectClip(screen);
      SHPickView *view = frozen.fieldView;
      BOOL field = view.textEditor.showsWords && frozen.pending;
      DrawSelection(frozen,screen,field);
      if (field) {
        NSClipView *clip = view.textClip;
        SHTextDraft *editor = view.textEditor;
        NSRect box = NSOffsetRect(clip.frame,view.desktop.origin.x,view.desktop.origin.y);
        Plate(NSInsetRect(box,-8,-6));
        NSRectClip(box);
        CGContextTranslateCTM(c,NSMinX(box),NSMinY(box));
        CGContextScaleCTM(c,NSWidth(box)/NSWidth(clip.bounds),NSHeight(box)/NSHeight(clip.bounds));
        CGContextTranslateCTM(c,-NSMinX(clip.bounds),-NSMinY(clip.bounds));
        NSRange range = [editor.layoutManager glyphRangeForTextContainer:editor.textContainer];
        [editor.layoutManager drawGlyphsForGlyphRange:range atPoint:editor.textContainerOrigin];
      }
      [NSGraphicsContext restoreGraphicsState];
    }
    [NSGraphicsContext restoreGraphicsState];
    *deferred = (__bridge id)bitmap.CGImage;
    if (!*deferred) return ShatterFail(error,@"failed",@"Could not prepare the selection preview.");
  }
  CGImageRef picture = (__bridge CGImageRef)*deferred;
  NSMutableDictionary *reply = group ? [NSMutableDictionary dictionary] : [[frozen state:@{}] mutableCopy];
  if (group) reply[@"scale"] = @((NSInteger)[frozen scaleFor:Box(group[@"rect"])]);
  reply[@"path"] = out;
  reply[@"w"] = @(CGImageGetWidth(picture));
  reply[@"h"] = @(CGImageGetHeight(picture));
  reply[@"changed"] = @YES;
  return reply;
}

static BOOL Current(NSDictionary *input, ShatterError error) {
  if (!frozen) {
    *error = ShatterRefusal(@"not-running", @"Open the overlay first.");
    return NO;
  }
  if ((input[@"session"] && ![input[@"session"] isEqual:frozen.token]) ||
      (input[@"revision"] && (![input[@"revision"] isKindOfClass:NSNumber.class] ||
       [input[@"revision"] unsignedIntegerValue] != frozen.revision))) {
    *error = ShatterRefusal(@"conflict", @"The selection changed. Read the current overlay state.");
    return NO;
  }
  return YES;
}

static NSArray<NSNumber *> *CharacterBoundaries(NSString *text) {
  NSMutableArray *stops = [NSMutableArray arrayWithObject:@0];
  [text enumerateSubstringsInRange:NSMakeRange(0,text.length)
    options:NSStringEnumerationByComposedCharacterSequences | NSStringEnumerationSubstringNotRequired
    usingBlock:^(NSString *value, NSRange range, NSRange enclosing, BOOL *stop) {
      [stops addObject:@(NSMaxRange(range))];
    }];
  return stops;
}

static NSDictionary *DraftInfo(SHPickView *view) {
  SHTextDraft *editor = view.textEditor;
  if (!editor) return nil;
  NSRange selection = editor.selectedRange;
  NSArray *stops = CharacterBoundaries(editor.string);
  NSUInteger start = [stops indexOfObject:@(selection.location)];
  NSUInteger end = [stops indexOfObject:@(NSMaxRange(selection))];
  return @{@"bounds":Coordinates(view.textClip.frame),@"range":@[@(start),@(end)],
    @"characters":@(stops.count-1),@"can_undo":@(view.textUndo.canUndo)};
}

static NSDictionary *TraceField(NSDictionary *input, ShatterError error) {
  if (!Current(input,error)) return nil;
  SHFrozen *frame = frozen;
  if (!frame.source || frame.panels.count || frame.inputTrace || frame.pendingMove)
    return ShatterFail(error,@"busy",@"Open a picture in the background first.");
  SHPickView *view = frame.fieldView;
  SHTextDraft *editor = view.textEditor;
  if (!editor) return ShatterFail(error,@"usage",@"Place text, a callout or an emoji first.");
  NSString *text = input[@"text"];
  NSRange range = editor.selectedRange;
  if ([input[@"replace"] boolValue]) range = NSMakeRange(0,editor.string.length);
  if (input[@"range"]) {
    NSArray *stops = CharacterBoundaries(editor.string);
    NSUInteger start = [input[@"range"][0] unsignedIntegerValue], end = [input[@"range"][1] unsignedIntegerValue];
    if (start > end || end >= stops.count) return ShatterFail(error,@"usage",@"Keep the range inside the current text.");
    range.location = [stops[start] unsignedIntegerValue];
    range.length = [stops[end] unsignedIntegerValue]-range.location;
  }
  NSString *expected = [editor.string stringByReplacingCharactersInRange:range withString:text];
  if ([expected lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 4096)
    return ShatterFail(error,@"usage",@"Use up to 4096 bytes for a label.");
  if ([input[@"dry"] boolValue]) return @{@"dry":@YES,@"changed":@NO};
  NSMutableArray *events = [NSMutableArray array];
  frame.inputTrace = events;
  NSDictionary *composition = nil;
  @try {
    [editor setSelectedRange:range];
    if ([input[@"compose"] boolValue]) {
      [editor setMarkedText:text selectedRange:NSMakeRange(text.length,0) replacementRange:range];
      [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
      NSRect used = [editor.layoutManager usedRectForTextContainer:editor.textContainer];
      composition = @{@"marked":@(editor.hasMarkedText),@"field":Coordinates(view.textClip.bounds),
        @"used":Coordinates(used),@"changes_before_commit":@(events.count)};
      [editor unmarkText];
    } else if (text.length || range.length) [editor insertText:text replacementRange:range];
  } @finally {
    frame.inputTrace = nil;
  }
  if (![editor.string isEqual:expected]) {
    [view updateTextEditor:YES];
    return ShatterFail(error,@"failed",@"The text field could not apply that edit.");
  }
  return composition ? @{@"events":events,@"composition":composition} : @{@"events":events};
}

static NSDictionary *TracePointer(NSDictionary *input, ShatterError error) {
  if (!Current(input,error)) return nil;
  SHFrozen *frame = frozen;
  if (!frame.source || frame.panels.count || frame.inputTrace || frame.pendingMove)
    return ShatterFail(error,@"busy",@"Open a picture in the background first.");
  NSArray *points = input[@"points"];
  if (![points isKindOfClass:NSArray.class] || points.count < 2 || points.count > 4096)
    return ShatterFail(error,@"usage",@"Give 2 to 4096 points.");
  for (NSArray *point in points) {
    if (![point isKindOfClass:NSArray.class] || point.count != 2 || !Coordinate(point[0]) || !Coordinate(point[1]))
      return ShatterFail(error,@"usage",@"Give a path of [x,y] pairs.");
  }
  NSPoint start = NSMakePoint([points[0][0] doubleValue],[points[0][1] doubleValue]);
  NSRect desktop = frame.bounds;
  for (NSDictionary *display in frame.displays) {
    if (NSPointInRect(start,Box(display[@"rect"]))) { desktop = Box(display[@"rect"]); break; }
  }
  NSEventModifierFlags flags = 0;
  if ([input[@"shift"] boolValue]) flags |= NSEventModifierFlagShift;
  if ([input[@"control"] boolValue]) flags |= NSEventModifierFlagControl;
  if ([input[@"option"] boolValue]) flags |= NSEventModifierFlagOption;
  if ([input[@"command"] boolValue]) flags |= NSEventModifierFlagCommand;
  NSPanel *panel = [[NSPanel alloc] initWithContentRect:DesktopRect(desktop)
    styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
  panel.releasedWhenClosed = NO;
  SHPickView *view = [[SHPickView alloc] initWithFrame:panel.contentView.bounds];
  view.desktop = desktop;
  view.frameSource = frame;
  [panel.contentView addSubview:view];
  CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
  NSMutableArray *events = [NSMutableArray array];
  frame.inputTrace = events;
  @try {
    NSUInteger clicks = [input[@"double"] boolValue] ? 2 : 1;
    for (NSUInteger index = 0; index < points.count * clicks; index++) {
      @autoreleasepool {
        NSUInteger i = index % points.count;
        NSEventType type = !i ? NSEventTypeLeftMouseDown : i+1 == points.count ? NSEventTypeLeftMouseUp : NSEventTypeLeftMouseDragged;
        NSPoint screen = NSMakePoint([points[i][0] doubleValue],top-[points[i][1] doubleValue]);
        NSEvent *event = [NSEvent mouseEventWithType:type location:[panel convertPointFromScreen:screen]
          modifierFlags:flags timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:panel.windowNumber
          context:nil eventNumber:index clickCount:1+index/points.count pressure:type == NSEventTypeLeftMouseUp ? 0 : 1];
        if (!i) [view mouseDown:event];
        else if (i+1 == points.count) [view mouseUp:event];
        else [view mouseDragged:event];
      }
    }
    [frame flushPointer];
  } @finally {
    frame.inputTrace = nil;
    frame.pendingMove = nil;
    frame.pendingSamples = nil;
    frame.livePointer = nil;
    frame.barPointer = nil;
    frame.pressedTool = nil;
    [panel close];
  }
  return @{@"events":events};
}

static NSDictionary *SavePick(NSDictionary *input, NSDictionary *group, BOOL finish, BOOL lift, ShatterError error) {
  NSString *out = group ? group[@"out"] : input[@"out"] ?: input[@"path"];
  __block id image;
  __block NSDictionary *reply;
  __block NSError *failure;
  if (!ShatterMain(^{
    if (!Current(input,&failure)) return;
    if (input[@"include_window"] && ![frozen includeWindow:input[@"include_window"]]) {
      failure = ShatterRefusal(@"not-found", @"The window preview is no longer available. Select the window again.");
      return;
    }
    NSDictionary *part = group && input[@"confirm"] && !input[@"rect"] ? @{@"rect":frozen.selection[@"rect"]} : group;
    NSDictionary *picture = PickPicture(out,part,&image,&failure);
    if (!picture || !finish) { reply = picture; return; }
    SHFrozen *f = frozen;
    NSRect points = Box(part[@"rect"]);
    CGImageRef visible = (__bridge CGImageRef)image;
    if (f.marks.count) {
      visible = NSEqualRects(points,f.previewRect) && [f.drawn isEqual:f.marks] ? (__bridge CGImageRef)f.preview : NULL;
    }
    NSMutableDictionary *finished = [End(YES) mutableCopy];
    [finished addEntriesFromDictionary:picture];
    finished[@"pictures"] = @[picture];
    if (lift && visible && f.panels.count) {
      NSImage *tile = [[NSImage alloc] initWithCGImage:visible size:points.size];
      SHBeginToast(tile,DesktopRect(points),f.token);
      finished[@"lift"] = f.token;
    }
    reply = finished;
  })) return ShatterFail(error, @"failed", @"Could not draw the selection.");
  if (!reply) { *error = failure; return nil; }
  if (!ShatterWritePNG((__bridge CGImageRef)image,out,@"Could not encode the selection.",@"Choose a new output path.",error)) return nil;
  return reply;
}

static NSDictionary *Confirm(NSDictionary *input, NSArray *groups, ShatterError error) {
  if (![groups isKindOfClass:NSArray.class] || !groups.count || groups.count > 16) {
    return ShatterFail(error, @"usage",@"Choose one to sixteen areas.");
  }
  if (groups.count == 1) return SavePick(input,groups.firstObject,YES,NO,error);
  NSMutableArray *pictures = [NSMutableArray array];
  for (NSDictionary *group in groups) {
    @autoreleasepool {
      NSDictionary *picture = SavePick(input,group,NO,NO,error);
      if (!picture) return nil;
      [pictures addObject:picture];
    }
  }
  __block NSMutableDictionary *reply;
  __block NSError *failure;
  if (!ShatterMain(^{
    if (Current(input,&failure)) reply = [End(YES) mutableCopy];
  })) return ShatterFail(error, @"failed", @"Could not finish the selection.");
  if (!reply) { *error = failure; return nil; }
  reply[@"pictures"] = pictures;
  return reply;
}

static NSDictionary *WindowPicture(NSDictionary *input, ShatterError error) {
  NSUInteger slot = [input[@"slot"] unsignedIntegerValue];
  NSString *out = input[@"out"];
  __block NSDictionary *target, *cached;
  __block CGFloat scale = 0;
  __block NSError *failure;
  if (!ShatterMain(^{
    if (!Current(input,&failure)) return;
    if (!slot || slot > frozen.targets.count) {
      failure = ShatterRefusal(@"not-found", @"Point at a window first.");
      return;
    }
    target = frozen.targets[slot-1];
    if (frozen.source) scale = frozen.scale;
    if ([frozen.windowFrame[@"slot"] isEqual:@(slot)]) cached = frozen.windowFrame;
  })) return ShatterFail(error, @"failed", @"Could not read the selection.");
  if (!target) { *error = failure; return nil; }
  NSMutableDictionary *picture;
  if (cached) {
    picture = [cached mutableCopy];
  } else if (scale) {
    id image = FileImage(target[@"image"],error);
    if (!image) return nil;
    NSRect frame = Box(target[@"frame"] ?: target[@"rect"]);
    NSRect pixels = ImagePixels((__bridge CGImageRef)image);
    if (ceil(NSWidth(pixels)/scale) != NSWidth(frame) || ceil(NSHeight(pixels)/scale) != NSHeight(frame))
      return ShatterFail(error, @"refused", @"Use a picture that matches the window size and display scale.");
    picture = [Coordinates(frame) mutableCopy];
    [picture addEntriesFromDictionary:@{@"image":image, @"scale":@(scale), @"w":@(NSWidth(pixels)), @"h":@(NSHeight(pixels))}];
    for (NSString *key in @[@"app", @"title"]) picture[key] = target[key];
  } else {
    picture = [ShatterFreezeWindow(target,error) mutableCopy];
    if (!picture) return nil;
  }
  picture[@"slot"] = @(slot);
  picture[@"frame"] = target[@"frame"] ?: target[@"rect"];
  if (!ShatterMain(^{
    if (!Current(input,&failure)) return;
    if (out) End(YES);
    else frozen.windowFrame = [picture copy];
  })) return ShatterFail(error, @"failed", @"Could not finish the selection.");
  if (failure) { *error = failure; return nil; }
  if (out && !ShatterWritePNG((__bridge CGImageRef)picture[@"image"],out,@"Could not encode the window.",@"Choose a new output path.",error)) return nil;
  [picture removeObjectForKey:@"image"];
  return picture;
}

static void InterruptSelection(BOOL restoreFocus) {
  ShatterCallback(^{
    displayGeneration++;
    if (frozen.screens || frozen.panels.count) {
      if (!restoreFocus) frozen.previousApp = nil;
      End(NO);
    }
  });
}

void ShatterOpenOverlay(void) {
  NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
  [center addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil
    queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
      InterruptSelection(YES);
    }];
  [center addObserverForName:NSApplicationDidResignActiveNotification object:nil
    queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
      if (frozen.panels.count) InterruptSelection(NO);
    }];
  [center addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil
    queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
      NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
      for (NSNotificationName name in @[NSWorkspaceWillSleepNotification, NSWorkspaceScreensDidSleepNotification,
                                         NSWorkspaceSessionDidResignActiveNotification, NSWorkspaceActiveSpaceDidChangeNotification]) {
        [workspace addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
          usingBlock:^(NSNotification *event) { InterruptSelection(NO); }];
      }
    }];
  ShatterRegister(@"image.crop-bounds", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSRect bounds = NSMakeRect(0,0,[input[@"w"] doubleValue],[input[@"h"] doubleValue]);
    CGPathRef region = CGPathCreateCopy(CropPath(input[@"crop"],bounds).CGPath);
    if (!region) return ShatterFail(error,@"failed",@"Could not measure the crop.");
    for (NSDictionary *shape in input[@"masks"]) {
      NSBezierPath *path = CropPath(shape,bounds);
      CGPathRef part = CGPathCreateCopyByIntersectingPath(region,path.CGPath,true);
      CGPathRelease(region);
      if (!part) return ShatterFail(error,@"failed",@"Could not measure the crop.");
      region = part;
      if (CGPathIsEmpty(region)) break;
    }
    CGRect result = CGPathGetPathBoundingBox(region);
    CGPathRelease(region);
    return CGRectIsEmpty(result) ? @{} : Coordinates(result);
  });
  ShatterRegister(@"image.selection", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    id image = FileImage(input[@"from"],error);
    if (!image) return nil;
    CGImageRef source = (__bridge CGImageRef)image;
    CGFloat scale = [input[@"file_scale"] doubleValue];
    NSRect rect = Box(input[@"rect"]), points = rect, pixels = Box(input[@"file_pixels"]);
    if (input[@"file_canvas"]) {
      NSRect canvas = Box(input[@"file_canvas"]);
      if (!NSEqualRects(ImagePixels(source),Box(input[@"file_size"])))
        return ShatterFail(error,@"refused",@"This picture is a different size. Select the area again.");
      if (!(scale >= 1 && scale <= 8) || scale != floor(scale) || !NSContainsRect(canvas,rect) ||
          !NSEqualRects(pixels,NSIntersectionRect(PixelRect(rect,canvas,scale),ImagePixels(source))))
        return ShatterFail(error,@"refused",@"The last area no longer fits. Select it again.");
      points.size = NSMakeSize(pixels.size.width/scale,pixels.size.height/scale);
    }
    CGImageRef cut = input[@"areas"] ? ShatterCutArea(source,pixels,points,scale,input[@"areas"],error)
                                     : CropArea(source,pixels,points,scale,nil);
    if (!cut && !input[@"areas"]) return ShatterFail(error,@"refused",@"The last area no longer fits. Select it again.");
    if (!cut) return nil;
    BOOL saved = ShatterWritePNG(cut,input[@"out"],@"Could not encode the selection.",@"Choose a new output path.",error);
    CGImageRelease(cut);
    if (!saved) return nil;
    NSMutableDictionary *result = [Coordinates(rect) mutableCopy];
    result[@"scale"] = @(scale);
    return result;
  });
  ShatterRegisterMain(@"overlay.open", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Start(input,nil,error);
  });
  ShatterRegister(@"overlay.freeze", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if ((*error = ShatterLiveRestriction())) return nil;
    BOOL front = [input[@"front"] boolValue];
    __block pid_t owner = 0;
    if (front && !ShatterMain(^{ owner = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier; }))
      return ShatterFail(error, @"failed", @"Could not read the active app.");
    NSDictionary *frame = ShatterFreeze(error);
    if (!frame) return nil;
    __block NSDictionary *result;
    __block NSError *failure = nil;
    if (!ShatterMain(^{
      if (front && owner != NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier) {
        failure = ShatterRefusal(@"conflict", @"The active app changed. Start a new selection.");
        return;
      }
      result = Start(input,frame,&failure);
    }))
      failure = ShatterRefusal(@"failed", @"Could not open the frozen selection.");
    if (!result) *error = failure;
    return result;
  });
  ShatterRegisterMain(@"overlay.state", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return frozen ? [frozen state:input] : @{@"open":@NO,@"display_generation":@(displayGeneration)};
  });
  ShatterRegisterMain(@"overlay.field", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return TraceField(input,error);
  });
  ShatterRegisterMain(@"overlay.trace", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return TracePointer(input,error);
  });
  ShatterRegister(@"overlay.lift", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return SavePick(input,input[@"group"],YES,YES,error);
  });
  ShatterOp update = ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (!Current(input,error)) return nil;
    NSDictionary *model = [input[@"selection"] isKindOfClass:NSDictionary.class] ? input[@"selection"] : nil;
    NSRect r = Box(model[@"rect"]);
    if (!Coordinate(model[@"x"]) || !Coordinate(model[@"y"]) || !NSEqualRects(frozen.bounds,Box(model[@"bounds"])) ||
        (!NSIsEmptyRect(r) && !NSContainsRect(frozen.bounds,r))) {
      return ShatterFail(error, @"usage", @"Supply a selection within the frozen picture.");
    }
    BOOL partial = [input[@"draft_only"] boolValue];
    BOOL motion = [input[@"motion_only"] boolValue];
    if (partial || motion) {
      if ((partial && !frozen.trackDraft) || (motion && ![frozen.selection[@"dragging"] boolValue]))
        return ShatterFail(error,@"conflict",@"The selection changed. Read the current overlay state.");
      NSMutableDictionary *merged = [model mutableCopy];
      for (NSString *key in @[@"history",@"undone",@"before_drag"]) merged[key] = frozen.selection[key];
      if (partial) for (NSString *key in @[@"strokes",@"points"]) merged[key] = frozen.selection[key];
      model = merged;
    }
    BOOL changed = ![model isEqual:frozen.selection];
    if (changed) {
      if (input[@"include_window"] && ![frozen includeWindow:input[@"include_window"]])
        return ShatterFail(error, @"not-found", @"The window preview is no longer available. Select the window again.");
      if (![input[@"input_event"] boolValue]) frozen.livePointer = nil;
      BOOL syncText = ![input[@"native_text"] boolValue] &&
        ![frozen.selection[@"draft"][@"text"] isEqual:model[@"draft"][@"text"]];
      frozen.selection = model;
      if (![frozen.windowFrame[@"slot"] isEqual:model[@"window"][@"slot"]]) frozen.windowFrame = nil;
      frozen.extent = input[@"extent"] ? Box(input[@"extent"]) : r;
      frozen.trackDraft = [input[@"track_draft"] boolValue];
      if (partial) {
        if (frozen.pending || [input[@"marks"] count]) {
          NSMutableArray *marks = [frozen.marks mutableCopy] ?: [NSMutableArray array];
          if (frozen.pending) [marks removeLastObject];
          [marks addObjectsFromArray:input[@"marks"]];
          frozen.marks = marks;
        }
      } else frozen.marks = input[@"marks"] ?: @[];
      frozen.picker = input[@"picker"];
      frozen.style = input[@"style"];
      frozen.guides = input[@"guides"];
      frozen.regionHandles = input[@"region_handles"];
      frozen.controlRows = input[@"control_rows"];
      frozen.ruler = input[@"ruler"];
      NSPoint at = NSMakePoint([model[@"x"] doubleValue],[model[@"y"] doubleValue]);
      frozen.hoverRun = [model[@"mode"] isEqual:@"ruler"] && [model[@"hovering"] boolValue] && NSPointInRect(at,frozen.bounds) ? [frozen runAt:at] : nil;
      if (!partial && frozen.clipMarks != [input[@"clip_marks"] boolValue]) {
        frozen.clipMarks = [input[@"clip_marks"] boolValue];
        frozen.drawn = nil;
      }
      frozen.pending = [input[@"pending"] boolValue];
      frozen.replacing = [input[@"replacing"] unsignedIntegerValue];
      if (!frozen.marks.count) { frozen.preview = nil; frozen.drawn = nil; frozen.previewMask = nil; }
      frozen.revision++;
      for (NSPanel *panel in frozen.panels) {
        SHPickView *view = (SHPickView *)panel.contentView.subviews.lastObject;
        [view updateTextEditor:syncText];
      }
      if (frozen.source && !frozen.panels.count && IsLabelDraft(model[@"draft"]) && ![model[@"dragging"] boolValue] && !frozen.fieldView) {
        frozen.fieldView = [[SHPickView alloc] initWithFrame:(NSRect){NSZeroPoint,frozen.bounds.size}];
        frozen.fieldView.desktop = frozen.bounds;
        frozen.fieldView.frameSource = frozen;
      }
      if (frozen.fieldView) {
        [frozen.fieldView updateTextEditor:syncText];
        if (!frozen.fieldView.textEditor) frozen.fieldView = nil;
      }
      [frozen redraw];
    }
    if ([input[@"input_event"] boolValue] || [input[@"brief"] boolValue])
      return @{@"open":@YES,@"changed":@(changed),@"revision":@(frozen.revision)};
    NSMutableDictionary *reply = [[frozen state:@{}] mutableCopy];
    reply[@"changed"] = @(changed);
    return reply;
  };
  ShatterRegister(@"overlay.act", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (input[@"groups"]) return Confirm(input,input[@"groups"],error);
    if (input[@"confirm"]) return Confirm(input,@[@{@"out":input[@"confirm"],@"rect":input[@"rect"] ?: @{}}],error);
    __block NSDictionary *reply;
    __block NSError *failure;
    if (!ShatterMain(^{ reply = update(input,&failure); })) return ShatterFail(error, @"failed", @"Could not update the selection.");
    if (!reply) *error = failure;
    return reply;
  });
  ShatterRegister(@"overlay.shot", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return SavePick(input,nil,NO,NO,error);
  });
  ShatterRegister(@"overlay.window", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return WindowPicture(input,error);
  });
  ShatterRegisterMain(@"overlay.close", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (frozen && !Current(input,error)) return nil;
    return End(NO);
  });
}

SHSelection SHFilmSelection(CGImageRef image) {
  SHFrozen *f = [SHFrozen new];
  f.image = (__bridge id)image;
  f.pixels = [[NSBitmapImageRep alloc] initWithCGImage:image];
  f.bounds = NSMakeRect(0,0,CGImageGetWidth(image),CGImageGetHeight(image));
  f.scale = 1;
  return ^(NSRect rect, NSPoint cursor, BOOL dragging) {
    f.extent = rect;
    f.selection = @{@"x":@(cursor.x), @"y":@(cursor.y), @"rect":Coordinates(rect), @"bounds":Coordinates(f.bounds),
      @"tool":@"select", @"dragging":@(dragging), @"fixed":NSIsEmptyRect(rect) ? @NO : @YES, @"shape":@"rectangle"};
    DrawSelection(f,f.bounds,NO);
  };
}
