#import "drawing.h"
#import "motion.h"

@interface ShatterPin : NSPanel
@property(copy) NSString *identifierKey;
@property(copy) NSString *sourcePath;
@property(copy) NSString *sourceKey;
@property(copy) NSDate *modified;
@property(strong) NSImage *picture;
@property CGFloat zoom;
@property CGFloat opacity;
@property BOOL collapsed;
@property BOOL smooth;
@property BOOL centered;
@property BOOL keyboardEligible;
@property BOOL keyboardArmed;
@property NSUInteger keyboardTicket;
@property(strong) id localClick;
@property(strong) id outsideClick;
- (void)holdKeyboard;
- (void)releaseKeyboard;
@property NSInteger collapsedSize;
@property NSInteger zoomStep;
@property NSInteger opacityStep;
@property NSInteger border;
@property(copy) NSString *borderColor;
@property(copy) NSString *backdrop;
@end

@implementation ShatterPin
- (BOOL)canBecomeKeyWindow { return self.keyboardArmed; }
- (BOOL)canBecomeMainWindow { return NO; }
- (void)disarmKeyboard {
  self.keyboardArmed = NO;
  if (self.localClick) [NSEvent removeMonitor:self.localClick];
  if (self.outsideClick) [NSEvent removeMonitor:self.outsideClick];
  self.localClick = nil;
  self.outsideClick = nil;
}
- (void)resignKeyWindow {
  [self disarmKeyboard];
  [super resignKeyWindow];
}
- (void)holdKeyboard {
  if (!self.keyboardEligible || !self.visible || self.ignoresMouseEvents) return;
  [self disarmKeyboard];
  self.keyboardArmed = YES;
  [self makeKeyWindow];
  if (!self.keyWindow) {
    self.keyboardArmed = NO;
    return;
  }
  NSUInteger ticket = ++self.keyboardTicket;
  __weak ShatterPin *weakPin = self;
  NSEventMask clicks = NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown;
  self.localClick = [NSEvent addLocalMonitorForEventsMatchingMask:clicks handler:^NSEvent *(NSEvent *event) {
    ShatterPin *pin = weakPin;
    if (pin.keyboardTicket == ticket && event.window != pin) [pin releaseKeyboard];
    return event;
  }];
  self.outsideClick = [NSEvent addGlobalMonitorForEventsMatchingMask:clicks handler:^(NSEvent *event) {
    ShatterPin *pin = weakPin;
    if (pin.keyboardTicket == ticket) [pin releaseKeyboard];
  }];
  ShatterAfter(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC), ^{
    ShatterPin *pin = weakPin;
    if (pin.keyboardTicket == ticket) [pin releaseKeyboard];
  });
}
- (void)releaseKeyboard {
  [self disarmKeyboard];
  if (!self.keyWindow) return;
  [self orderOut:nil];
  [self orderFrontRegardless];
}
- (BOOL)performKeyEquivalent:(NSEvent *)event {
  if (!self.keyboardArmed || !self.keyWindow) return [super performKeyEquivalent:event];
  if (event.keyCode == 53) {
    [self disarmKeyboard];
    [self orderOut:nil];
    ShatterEmit(@"pin.input", @{@"id":self.identifierKey, @"action":@"close"});
    return YES;
  }
  NSEventModifierFlags mods = event.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagOption |
                                                    NSEventModifierFlagControl);
  if (mods != NSEventModifierFlagCommand) return [super performKeyEquivalent:event];
  NSString *key = event.charactersIgnoringModifiers.lowercaseString;
  NSString *action = nil;
  NSInteger steps = 0;
  if ([key isEqual:@"c"]) action = @"copy";
  else if ([key isEqual:@"0"]) action = @"reset";
  else if ([key isEqual:@"="] || [key isEqual:@"+"]) { action = @"wheel"; steps = 1; }
  else if ([key isEqual:@"-"]) { action = @"wheel"; steps = -1; }
  if (!action) return [super performKeyEquivalent:event];
  [self releaseKeyboard];
  ShatterEmit(@"pin.input", @{@"id":self.identifierKey, @"action":action, @"steps":@(steps)});
  return YES;
}
- (void)keyDown:(NSEvent *)event {
  if (!self.keyboardArmed) return;
  if ([self performKeyEquivalent:event]) return;
  [self releaseKeyboard];
}
@end

static NSColor *PinColor(NSString *text) {
  return text.length == 7 ? ShatterColor(text) : NSColor.clearColor;
}

static void DrawPicture(NSImage *image, NSRect bounds, CGFloat border, NSString *color, NSString *backdrop) {
  NSRect content = NSInsetRect(bounds,border,border);
  if (border > 0) {
    [PinColor(color) setStroke];
    NSBezierPath *frame = [NSBezierPath bezierPathWithRect:NSInsetRect(bounds,border/2,border/2)];
    frame.lineWidth = border;
    [frame stroke];
  }
  [PinColor(backdrop) setFill];
  NSRectFillUsingOperation(content,NSCompositingOperationCopy);
  [image drawInRect:content fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
  if (SHContrast() && MIN(NSWidth(bounds),NSHeight(bounds)) >= 4) {
    [NSColor.blackColor setStroke];
    [NSBezierPath strokeRect:NSInsetRect(bounds,.5,.5)];
    [NSColor.whiteColor setStroke];
    [NSBezierPath strokeRect:NSInsetRect(bounds,1.5,1.5)];
  }
}

void SHDrawPin(NSImage *image, NSRect bounds) {
  DrawPicture(image,bounds,0,@"#FFFFFF",@"clear");
}

static NSArray *PinActions(NSSize size, BOOL collapsed) {
  if (MIN(size.width,size.height) < 42 || MAX(size.width,size.height) < 72) return @[];
  NSArray *actions = @[@[@"copy",@"Copy",@"doc.on.doc"],
    collapsed ? @[@"expand",@"Expand",@"arrow.up.left.and.arrow.down.right"] : @[@"collapse",@"Collapse",@"arrow.down.right.and.arrow.up.left"],
    @[@"close",@"Close",@"xmark"]];
  return (size.width < 72 ? size.height : size.width) < 100 ? @[actions[0],actions[2]] : actions;
}

static NSRect PinPlate(NSSize size, NSUInteger count) {
  if (size.width < 72) return NSMakeRect(size.width-36,size.height-10-28*count,30,4+28*count);
  return NSMakeRect(size.width-10-28*count,size.height-36,4+28*count,30);
}

static NSRect PinControl(NSRect plate, NSUInteger i) {
  if (NSWidth(plate) < NSHeight(plate)) return NSMakeRect(NSMinX(plate)+1,NSMaxY(plate)-30-28*i,28,28);
  return NSMakeRect(NSMinX(plate)+2+28*i,NSMinY(plate)+1,28,28);
}

static void DrawPinActions(NSSize size, NSArray *actions) {
  if (!actions.count) return;
  NSRect plate = PinPlate(size,actions.count);
  [[NSColor colorWithWhite:.035 alpha:SHSolid() || SHContrast() ? 1 : .96] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:plate xRadius:6 yRadius:6] fill];
  [[NSColor colorWithWhite:1 alpha:SHContrast() ? 1 : .3] setStroke];
  [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(plate,.5,.5) xRadius:6 yRadius:6] stroke];
  for (NSUInteger i=0; i<actions.count; i++) {
    NSArray *item = actions[i];
    NSImage *symbol = [NSImage imageWithSystemSymbolName:item[2] accessibilityDescription:item[1]];
    NSImage *icon = [symbol imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor]]];
    if (!icon || NSIsEmptyRect((NSRect){NSZeroPoint,icon.size})) continue;
    CGFloat scale = 16 / MAX(icon.size.width,icon.size.height);
    NSSize fit = NSMakeSize(icon.size.width*scale,icon.size.height*scale);
    NSRect cell = PinControl(plate,i);
    NSRect rect = NSMakeRect(round(NSMidX(cell)-fit.width/2),round(NSMidY(cell)-fit.height/2),fit.width,fit.height);
    [icon drawInRect:rect];
  }
}

@interface ShatterPinView : NSView
@property NSTrackingArea *tracking;
@property BOOL hovering;
@property NSRect toolsArea;
@property CGFloat wheel;
@property NSPoint pressPoint;
@property NSPoint pressOrigin;
@property BOOL moved;
@end

@implementation ShatterPinView
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)drawRect:(NSRect)rect {
  ShatterPin *pin = (ShatterPin *)self.window;
  NSGraphicsContext.currentContext.imageInterpolation = pin.smooth ? NSImageInterpolationHigh : NSImageInterpolationNone;
  DrawPicture(pin.picture,self.bounds,pin.border,pin.borderColor,pin.backdrop);
  if (_hovering) {
    [NSGraphicsContext saveGraphicsState];
    CGContextTranslateCTM(NSGraphicsContext.currentContext.CGContext,NSMinX(_toolsArea),NSMinY(_toolsArea));
    DrawPinActions(_toolsArea.size,PinActions(_toolsArea.size,pin.collapsed));
    [NSGraphicsContext restoreGraphicsState];
  }
}
- (void)updateTrackingAreas {
  [super updateTrackingAreas];
  if (_tracking) [self removeTrackingArea:_tracking];
  _tracking = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingInVisibleRect|NSTrackingActiveAlways|NSTrackingMouseEnteredAndExited owner:self userInfo:nil];
  [self addTrackingArea:_tracking];
}
- (void)press:(NSButton *)sender {
  ShatterPin *pin = (ShatterPin *)self.window;
  ShatterEmit(@"pin.input", @{@"id":pin.identifierKey, @"action":sender.identifier});
}
- (void)showTools:(BOOL)show {
  ShatterPin *pin = (ShatterPin *)self.window;
  _hovering = show && !pin.ignoresMouseEvents;
  for (NSView *old in self.subviews.copy) [old removeFromSuperview];
  _toolsArea = self.bounds;
  if (_hovering && pin.screen) {
    NSRect visible = [pin convertRectFromScreen:pin.screen.visibleFrame];
    _toolsArea = NSIntersectionRect(self.bounds,[self convertRect:visible fromView:nil]);
  }
  NSArray *actions = _hovering ? PinActions(_toolsArea.size,pin.collapsed) : @[];
  NSRect plate = NSOffsetRect(PinPlate(_toolsArea.size,actions.count),NSMinX(_toolsArea),NSMinY(_toolsArea));
  for (NSUInteger i=0; i<actions.count; i++) {
    NSArray *item = actions[i];
    NSButton *button = [[SHPlateButton alloc] initWithFrame:PinControl(plate,i)];
    button.target = self;
    button.action = @selector(press:);
    button.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    button.wantsLayer = YES;
    button.identifier = item[0];
    button.accessibilityIdentifier = item[0];
    button.accessibilityLabel = item[1];
    button.toolTip = item[1];
    button.transparent = YES;
    [self addSubview:button];
  }
  self.needsDisplay = YES;
}
- (void)mouseEntered:(NSEvent *)event { [self showTools:YES]; }
- (void)mouseExited:(NSEvent *)event { [self showTools:NO]; }
- (void)settle {
  if (!self.window.visible) return;
  if (!(NSEvent.pressedMouseButtons & 1)) {
    if (_hovering) [self showTools:YES];
    SHAnimate(self,SHLift,SHRest);
    return;
  }
  __weak ShatterPinView *weak = self;
  ShatterAfter(dispatch_time(DISPATCH_TIME_NOW,16*NSEC_PER_MSEC), ^{ [weak settle]; });
}
- (void)mouseDown:(NSEvent *)event {
  ShatterPin *pin = (ShatterPin *)self.window;
  if (event.clickCount == 2) {
    if (event.modifierFlags & NSEventModifierFlagOption)
      ShatterEmit(@"pin.input", @{@"id": pin.identifierKey, @"action": @"close", @"all":@YES});
    else ShatterEmit(@"pin.input", @{@"id": pin.identifierKey, @"action": @"toggle"});
  } else if (pin.keyboardEligible) {
    _pressPoint = NSEvent.mouseLocation;
    _pressOrigin = pin.frame.origin;
    _moved = NO;
    SHAnimate(self,SHRest,SHLift);
  } else {
    SHAnimate(self,SHRest,SHLift);
    [pin performWindowDragWithEvent:event];
    [self settle];
  }
}
- (void)mouseDragged:(NSEvent *)event {
  ShatterPin *pin = (ShatterPin *)self.window;
  if (!pin.keyboardEligible || event.clickCount != 1) return;
  NSPoint point = NSEvent.mouseLocation;
  CGFloat dx = point.x - _pressPoint.x, dy = point.y - _pressPoint.y;
  if (!_moved && hypot(dx, dy) < 3) return;
  _moved = YES;
  [pin setFrameOrigin:NSMakePoint(_pressOrigin.x + dx, _pressOrigin.y + dy)];
}
- (void)mouseUp:(NSEvent *)event {
  ShatterPin *pin = (ShatterPin *)self.window;
  if (!pin.keyboardEligible || event.clickCount != 1) return;
  SHAnimate(self,SHLift,SHRest);
  if (_moved && _hovering) [self showTools:YES];
  if (!_moved && [self mouse:[self convertPoint:event.locationInWindow fromView:nil] inRect:self.bounds]) {
    [pin holdKeyboard];
  }
}
- (void)rightMouseUp:(NSEvent *)event {
  ShatterPin *pin = (ShatterPin *)self.window;
  ShatterEmit(@"pin.input", @{@"id":pin.identifierKey,@"action":@"close"});
}
- (void)otherMouseUp:(NSEvent *)event {
  if (event.buttonNumber != 2) return;
  ShatterPin *pin = (ShatterPin *)self.window;
  ShatterEmit(@"pin.input", @{@"id":pin.identifierKey,@"action":@"reset"});
}
- (void)scrollWheel:(NSEvent *)event {
  if (!event.scrollingDeltaY || event.momentumPhase != NSEventPhaseNone) return;
  ShatterPin *pin = (ShatterPin *)self.window;
  if (event.phase == NSEventPhaseBegan) _wheel = 0;
  _wheel += event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 18 : event.scrollingDeltaY;
  NSInteger steps = trunc(_wheel);
  if (!steps) return;
  _wheel -= steps;
  ShatterEmit(@"pin.input", @{@"id":pin.identifierKey,@"action":@"wheel",@"steps":@(MAX(-100,MIN(100,steps))),
                              @"option":@((event.modifierFlags & NSEventModifierFlagOption) != 0)});
}
@end

static NSMutableDictionary<NSString *, ShatterPin *> *pins;

void ShatterPinMenus(NSMutableArray *items, BOOL includeHidden) {
  for (NSString *key in [pins.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
    ShatterPin *pin = pins[key];
    if (!pin.visible && !includeHidden) continue;
    NSString *name = [@"pin-" stringByAppendingString:key];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *pair in @[@[@"copy",@"Copy"],pin.collapsed ? @[@"expand",@"Expand"] : @[@"collapse",@"Collapse"],
                             @[@"wheel",@"Zoom In",@1],@[@"wheel",@"Zoom Out",@(-1)],@[@"reset",@"Actual Size"],@[@"close",@"Close"]]) {
      [rows addObject:@{@"name":[NSString stringWithFormat:@"%@-%lu",name,rows.count],@"title":pair[1],@"panel":@"pin",
                        @"id":key,@"action":pair[0],@"steps":pair.count > 2 ? pair[2] : @0}];
    }
    [items addObject:@{@"name":name,@"title":pin.title,@"panel":@"pin",@"children":rows}];
  }
}

static NSImage *PinImage(NSString *path, ShatterError error) {
  NSString *limit = @"Choose a readable picture of at most 128 megapixels.";
  CIImage *source = ShatterReadImage(path, @"refused", limit, error);
  if (!source) return nil;
  if (CGRectIsEmpty(source.extent) || source.extent.size.width * source.extent.size.height > 134217728) {
    return ShatterFail(error, @"refused", limit);
  }
  CGImageRef frame = SHCreateMotionImage(source);
  if (!frame) return ShatterFail(error, @"failed", @"Could not draw this picture.");
  NSImage *image = [[NSImage alloc] initWithCGImage:frame size:source.extent.size];
  CGImageRelease(frame);
  return image;
}

static CGFloat ScreenTop(void) {
  return NSMaxY(NSScreen.screens.firstObject.frame);
}

static NSDictionary *PinState(ShatterPin *pin) {
  NSRect frame = pin.frame;
  return @{@"id": pin.identifierKey, @"path": pin.sourcePath, @"source_id": pin.sourceKey,
           @"x": @(NSMinX(frame)), @"y": @(ScreenTop() - NSMaxY(frame)),
           @"w": @(NSWidth(frame)), @"h": @(NSHeight(frame)),
           @"zoom": @(pin.zoom), @"opacity": @(pin.opacity), @"click_through": @(pin.ignoresMouseEvents),
           @"border":@(pin.border), @"border_color":pin.borderColor, @"background":pin.backdrop,
           @"collapsed": @(pin.collapsed), @"collapsed_size": @(pin.collapsedSize), @"center": @(pin.centered),
           @"smooth": @(pin.smooth), @"shadow": @(pin.hasShadow), @"zoom_step": @(pin.zoomStep), @"opacity_step": @(pin.opacityStep),
           @"hidden": pin.visible ? @NO : @YES, @"key": @(pin.keyWindow),
           @"keyboard_eligible": @(pin.keyboardEligible), @"label":pin.title};
}

static NSSize PinSize(NSImage *image, CGFloat zoom, BOOL collapsed, NSInteger limit, NSInteger border) {
  if (collapsed) zoom = MIN(zoom,(limit - 2*border) / MAX(image.size.width,image.size.height));
  return NSMakeSize(2*border + MAX(1, round(image.size.width * zoom)), 2*border + MAX(1, round(image.size.height * zoom)));
}

static ShatterPin *FindPin(NSDictionary *input, ShatterError error) {
  ShatterPin *pin = pins[input[@"id"] ?: @""];
  if (!pin) *error = ShatterRefusal(@"not-found", @"Use an open ID from pin list.");
  return pin;
}

static NSDictionary *PlacePin(NSDictionary *input, BOOL opening, ShatterError error) {
  if (!shatter_resident()) return ShatterFail(error, @"not-running", @"Open pins through the Shatter resident.");
  ShatterPin *pin = nil;
  NSString *source = [input[@"source_id"] isKindOfClass:NSString.class] ? input[@"source_id"] : input[@"path"];
  if (opening) {
    for (ShatterPin *other in pins.allValues) {
      if ([other.sourceKey isEqual:source]) { pin = other; break; }
    }
  } else {
    pin = FindPin(input, error);
    if (!pin) return nil;
  }
  NSDictionary *before = pin ? PinState(pin) : @{};
  NSDate *modified = opening ? [NSFileManager.defaultManager attributesOfItemAtPath:input[@"path"] error:nil].fileModificationDate : nil;
  BOOL reload = opening && (!pin || ![modified isEqual:pin.modified] || ![pin.sourcePath isEqual:input[@"path"]]);
  NSImage *image = reload ? PinImage(input[@"path"], error) : pin.picture;
  if (!image) return nil;
  CGFloat zoom = [input[@"zoom"] ?: before[@"zoom"] ?: @1 doubleValue];
  CGFloat opacity = [input[@"opacity"] ?: before[@"opacity"] ?: @1 doubleValue];
  BOOL collapsed = [input[@"collapsed"] ?: before[@"collapsed"] boolValue];
  BOOL centered = [input[@"center"] ?: before[@"center"] ?: @YES boolValue];
  NSInteger limit = [input[@"collapsed_size"] ?: before[@"collapsed_size"] ?: @96 integerValue];
  NSInteger border = [input[@"border"] ?: before[@"border"] ?: @0 integerValue];
  NSSize size = PinSize(image, zoom, collapsed, limit, border);
  if (size.width * size.height > 33554432 || size.width > 16384 || size.height > 16384) {
    return ShatterFail(error, @"refused", @"Choose a lower zoom for this picture.");
  }
  CGFloat x = [input[@"x"] ?: before[@"x"] ?: @64 doubleValue];
  CGFloat y = [input[@"y"] ?: before[@"y"] ?: @64 doubleValue];
  NSString *anchor = input[@"anchor"];
  if (anchor) {
    NSRect visible = (pin.screen ?: NSScreen.screens.firstObject).visibleFrame;
    CGFloat inset = [input[@"inset"] ?: @16 doubleValue];
    if ([anchor isEqual:@"center"]) {
      x = round(NSMidX(visible)-size.width/2);
      y = round(ScreenTop()-NSMidY(visible)-size.height/2);
    } else {
      if (inset >= MIN(visible.size.width,visible.size.height))
        return ShatterFail(error,@"usage",@"Choose an inset inside the display.");
      x = [anchor hasSuffix:@"left"] ? NSMinX(visible)+inset : NSMaxX(visible)-inset-size.width;
      y = ScreenTop()-([anchor hasPrefix:@"top"] ? NSMaxY(visible)-inset : NSMinY(visible)+inset+size.height);
    }
  } else if (pin && centered) {
    if (!input[@"x"]) x += ([before[@"w"] doubleValue]-size.width)/2;
    if (!input[@"y"]) y += ([before[@"h"] doubleValue]-size.height)/2;
  }
  NSRect frame = NSMakeRect(x, ScreenTop() - y - size.height, size.width, size.height);
  BOOL hidden = [input[@"hidden"] ?: before[@"hidden"] boolValue];
  BOOL through = [input[@"click_through"] ?: before[@"click_through"] boolValue];
  if ([input[@"dry"] boolValue]) return @{@"dry": @YES, @"changed": @NO, @"w": @(size.width), @"h": @(size.height)};
  int publication __attribute__((cleanup(ShatterEndCapturePublication))) = -1;
  if (opening && !ShatterBeginCapturePublication(input[@"source_guard"], &publication, NO, error)) return nil;
  if (!pin) {
    pin = [[ShatterPin alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    pin.identifierKey = NSUUID.UUID.UUIDString;
    pin.sourceKey = source;
    pin.releasedWhenClosed = NO;
    pin.hidesOnDeactivate = NO;
    pin.allowsToolTipsWhenApplicationIsInactive = YES;
    pin.opaque = NO;
    pin.backgroundColor = NSColor.clearColor;
    pin.level = NSStatusWindowLevel + 1;
    pin.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    ShatterPinView *picture = [[ShatterPinView alloc] initWithFrame:pin.contentView.bounds];
    picture.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    picture.wantsLayer = YES;
    [pin.contentView addSubview:picture];
    pin.animationBehavior = NSWindowAnimationBehaviorNone;
    pin.contentView.wantsLayer = YES;
    pins[pin.identifierKey] = pin;
  }
  if (reload) {
    pin.picture = image;
    pin.modified = modified;
    pin.sourcePath = [source hasPrefix:@"/"] ? source : input[@"path"];
  }
  if (opening && input[@"interactive_keyboard"]) {
    pin.keyboardEligible = [input[@"interactive_keyboard"] isEqual:@YES] && !ShatterLiveRestriction();
  }
  if (hidden) [pin disarmKeyboard];
  else if (through || !pin.keyboardEligible) [pin releaseKeyboard];
  pin.hasShadow = [input[@"shadow"] ?: before[@"shadow"] ?: @YES boolValue];
  pin.smooth = [input[@"smooth"] ?: before[@"smooth"] ?: @YES boolValue];
  pin.centered = centered;
  pin.collapsed = collapsed;
  pin.collapsedSize = limit;
  pin.zoomStep = [input[@"zoom_step"] ?: before[@"zoom_step"] ?: @8 integerValue];
  pin.opacityStep = [input[@"opacity_step"] ?: before[@"opacity_step"] ?: @4 integerValue];
  pin.border = border;
  pin.borderColor = input[@"border_color"] ?: before[@"border_color"] ?: @"#FFFFFF";
  pin.backdrop = input[@"background"] ?: before[@"background"] ?: @"clear";
  pin.zoom = zoom;
  pin.opacity = opacity;
  pin.contentView.alphaValue = opacity;
  pin.ignoresMouseEvents = through;
  [pin setFrame:frame display:YES];
  ShatterPinView *view = (ShatterPinView *)pin.contentView.subviews.firstObject;
  NSString *title = pin.sourceKey.lastPathComponent;
  if (!title.length || [title hasPrefix:@"transfer-"]) title = [pin.identifierKey substringToIndex:8];
  pin.title = [@"Pin · " stringByAppendingString:title];
  view.accessibilityElement = YES;
  view.accessibilityRole = NSAccessibilityGroupRole;
  view.accessibilityLabel = pin.title;
  view.accessibilityValue = [NSString stringWithFormat:@"%@%.0f%% zoom, %.0f%% opacity",collapsed ? @"Collapsed, " : @"",100*zoom,100*opacity];
  [view showTools:!hidden && view.hovering];
  if (hidden) [pin orderOut:nil];
  else if (!pin.visible) {
    SHAnimate(pin.contentView.subviews.firstObject,SHEnter,SHRest);
    [pin orderFrontRegardless];
  } else if ([before[@"opacity"] doubleValue] != opacity) {
    SHFade(pin.contentView,[before[@"opacity"] doubleValue],opacity);
  }
  NSMutableDictionary *answer = [PinState(pin) mutableCopy];
  answer[@"changed"] = !reload && [answer isEqual:before] ? @NO : @YES;
  return answer;
}

static ShatterOp const PinShot = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  ShatterPin *pin = input[@"id"] ? FindPin(input, error) : nil;
  if (input[@"id"] && !pin) return nil;
  NSImage *image = pin ? pin.picture : PinImage(input[@"path"], error);
  if (!image) return nil;
  CGFloat zoom = pin ? pin.zoom : [input[@"zoom"] ?: @1 doubleValue];
  CGFloat opacity = pin ? pin.opacity : [input[@"opacity"] ?: @1 doubleValue];
  BOOL collapsed = pin ? pin.collapsed : [input[@"collapsed"] boolValue];
  BOOL smooth = pin ? pin.smooth : [input[@"smooth"] ?: @YES boolValue];
  NSInteger limit = pin ? pin.collapsedSize : [input[@"collapsed_size"] ?: @96 integerValue];
  NSInteger border = pin ? pin.border : [input[@"border"] integerValue];
  NSString *color = pin ? pin.borderColor : input[@"border_color"] ?: @"#FFFFFF";
  NSString *backdrop = pin ? pin.backdrop : input[@"background"] ?: @"clear";
  if ([input[@"content_only"] boolValue]) {
    border = 0;
    zoom = opacity = 1;
    collapsed = NO;
  }
  NSSize size = PinSize(image, zoom, collapsed, limit, border);
  if (size.width * size.height > 33554432 || size.width > 16384 || size.height > 16384) {
    return ShatterFail(error, @"refused", @"Choose a lower zoom for this picture.");
  }
  NSArray *actions = [input[@"hover"] boolValue] ? PinActions(size,collapsed) : @[];
  NSString *out = input[@"out"];
  if (!out.length) return ShatterFail(error, @"usage", @"Give a new PNG output path.");
  if ([input[@"dry"] boolValue]) return @{@"dry": @YES, @"changed": @NO, @"w": @(size.width), @"h": @(size.height)};
  NSBitmapImageRep *png = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:size.width pixelsHigh:size.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
  NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:png];
  if (!context) return ShatterFail(error, @"failed", @"Could not draw the pin.");
  [NSGraphicsContext saveGraphicsState];
  @try {
    NSGraphicsContext.currentContext = context;
    context.imageInterpolation = smooth ? NSImageInterpolationHigh : NSImageInterpolationNone;
    NSRect bounds = NSMakeRect(0,0,size.width,size.height);
    if ([input[@"content_only"] boolValue]) {
      [image drawInRect:bounds fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1];
    } else {
      CGContextSetAlpha(context.CGContext,opacity);
      CGContextBeginTransparencyLayer(context.CGContext,NULL);
      DrawPicture(image,bounds,border,color,backdrop);
      DrawPinActions(size,actions);
      CGContextEndTransparencyLayer(context.CGContext);
    }
  } @finally {
    [NSGraphicsContext restoreGraphicsState];
  }
  NSData *data = [png representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
  if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
  NSMutableArray *keys = [NSMutableArray array];
  for (NSArray *item in actions) [keys addObject:item[0]];
  return @{@"path": out, @"w": @(size.width), @"h": @(size.height), @"opacity": @(opacity), @"zoom": @(zoom), @"controls":keys, @"changed": @YES};
};

void ShatterOpenPin(void) {
  pins = [NSMutableDictionary dictionary];
  ShatterRegisterMain(@"pin.open", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return PlacePin(input, YES, error);
  });
  ShatterRegisterMain(@"pin.set", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return PlacePin(input, NO, error);
  });
  ShatterRegisterMain(@"pin.list", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSMutableArray *items = [NSMutableArray array];
    for (ShatterPin *pin in pins.allValues) [items addObject:PinState(pin)];
    return @{@"pins": items};
  });
  ShatterRegisterMain(@"pin.refresh", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    for (ShatterPin *pin in pins.allValues) {
      if (![pin.sourceKey isEqual:input[@"source_id"]]) continue;
      pin.modified = nil;
      NSDictionary *updated = PlacePin(input, YES, error);
      if (!updated) {
        [pins removeObjectForKey:pin.identifierKey];
        [pin disarmKeyboard];
        [pin close];
        ShatterEmit(@"pin.closed", @{@"id": pin.identifierKey});
      }
      return updated;
    }
    return @{@"changed": @NO};
  });
  ShatterRegisterMain(@"pin.shot", PinShot);
  ShatterRegisterMain(@"pin.close", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    ShatterPin *pin = pins[input[@"id"] ?: @""];
    BOOL all = [input[@"all"] boolValue];
    if ((!all || input[@"id"]) && !pin) return @{@"changed":@NO};
    NSArray *targets = all ? pins.allValues : @[pin];
    if ([input[@"dry"] boolValue]) return @{@"changed":@NO,@"dry":@YES,@"count":@(targets.count)};
    for (ShatterPin *target in targets) {
      [target disarmKeyboard];
      if (target.keyWindow) [target orderOut:nil];
      [pins removeObjectForKey:target.identifierKey];
      SHDismiss(target);
      ShatterEmit(@"pin.closed", @{@"id":target.identifierKey});
    }
    if (all) return @{@"changed":targets.count ? @YES : @NO,@"count":@(targets.count)};
    return @{@"changed":@YES,@"id":pin.identifierKey};
  });
}
