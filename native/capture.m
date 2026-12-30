#import "drawing.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <VideoToolbox/VideoToolbox.h>
#import <stdatomic.h>

static BOOL Resident(void) {
  return NSApp && shatter_resident();
}

NSError *ShatterLiveRestriction(void) {
  if (!shatter_development()) return nil;
  return ShatterRefusal(@"refused", @"macOS asks again for every separate copy. Use a file, or the installed app.");
}

static BOOL Allowed(void) {
  return !ShatterLiveRestriction() && Resident() && CGPreflightScreenCaptureAccess();
}

static NSError *ScreenError(NSError *error) {
  if (([error.domain isEqual:SCStreamErrorDomain] && error.code == SCStreamErrorUserDeclined) || !Allowed()) {
    return ShatterRefusal(@"permission", @"Allow Shatter in System Settings > Privacy & Security > Screen & System Audio Recording.");
  }
  return error ?: ShatterRefusal(@"failed", @"ScreenCaptureKit did not return a picture.");
}

static _Atomic(bool) hideDesktopIcons;
static SCShareableContent *snapshot;
static dispatch_group_t loading;
static NSTimeInterval updated;
static NSError *loadError;
static _Atomic(NSUInteger) inventoryGeneration;

static void InvalidateInventory(void) {
  @synchronized (SCShareableContent.class) {
    snapshot = nil;
    loading = nil;
    loadError = nil;
    inventoryGeneration++;
  }
}

static dispatch_group_t Refresh(void) {
  @synchronized (SCShareableContent.class) {
    if (loading) return loading;
    dispatch_group_t group = dispatch_group_create();
    dispatch_group_enter(group);
    loading = group;
    [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:NO
        completionHandler:^(SCShareableContent *content, NSError *error) {
      @synchronized (SCShareableContent.class) {
        if (loading == group) {
          if (!ShatterCallback(^{
            snapshot = error ? nil : content;
            updated = NSProcessInfo.processInfo.systemUptime;
            loadError = error;
          })) {
            snapshot = nil;
            loadError = ShatterRefusal(@"failed", @"Could not refresh the display list.");
          }
          loading = nil;
        }
      }
      dispatch_group_leave(group);
    }];
    return group;
  }
}

static void Warm(void) {
  if (Allowed()) Refresh();
}

static SCShareableContent *Content(BOOL fresh, ShatterError error) {
  if (!Allowed()) {
    if (Resident() && !ShatterLiveRestriction()) InvalidateInventory();
    *error = ShatterLiveRestriction() ?: ScreenError(nil);
    return nil;
  }
  dispatch_group_t group;
  @synchronized (SCShareableContent.class) {
    NSTimeInterval age = NSProcessInfo.processInfo.systemUptime - updated;
    if (snapshot && (!fresh || age < 0.20)) {
      if (age > 1) Refresh();
      return snapshot;
    }
    group = Refresh();
  }
  if (dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC))) {
    @synchronized (SCShareableContent.class) {
      if (loading == group) loading = nil;
    }
    return ShatterFail(error, @"timeout", @"ScreenCaptureKit took too long to list the screens.");
  }
  if (!Allowed()) {
    InvalidateInventory();
    *error = ShatterLiveRestriction() ?: ScreenError(nil);
    return nil;
  }
  @synchronized (SCShareableContent.class) {
    if (!snapshot) *error = ScreenError(loadError);
    return snapshot;
  }
}

static BOOL ShatterBundle(NSString *identifier) {
  return [identifier isEqual:@"si.wlkr.shatter"] || [identifier hasPrefix:@"si.wlkr.shatter."];
}

static BOOL Ours(SCRunningApplication *app) {
  return app.processID == getpid() || ShatterBundle(app.bundleIdentifier);
}

static CGPoint Pointer(void) {
  CGEventRef event = CGEventCreate(NULL);
  if (!event) return CGPointZero;
  CGPoint point = CGEventGetLocation(event);
  CFRelease(event);
  return point;
}

static CGDirectDisplayID At(CGPoint point) {
  CGDirectDisplayID display = 0;
  uint32_t count = 0;
  CGGetDisplaysWithPoint(point, 1, &display, &count);
  if (!count) return 0;
  return CGDisplayMirrorsDisplay(display) ?: display;
}

static NSDictionary *Displays(void) {
  NSMutableArray *displays = [NSMutableArray array];
  for (NSScreen *screen in NSScreen.screens) {
    NSNumber *number = screen.deviceDescription[@"NSScreenNumber"];
    CGDirectDisplayID display = number.unsignedIntValue;
    CGRect frame = CGDisplayBounds(display);
    CGFloat scale = screen.backingScaleFactor;
    [displays addObject:@{@"id": number, @"main": @((BOOL)(display == CGMainDisplayID())), @"name": screen.localizedName,
                          @"x": @(frame.origin.x), @"y": @(frame.origin.y), @"w": @(frame.size.width), @"h": @(frame.size.height),
                          @"scale": @(scale), @"pixel_w": @(lround(frame.size.width * scale)), @"pixel_h": @(lround(frame.size.height * scale))}];
  }
  return @{@"displays": displays};
}

static NSDictionary *WindowInfo(SCWindow *window) {
  SCRunningApplication *app = window.owningApplication;
  CGRect frame = window.frame;
  return @{@"id": @(window.windowID), @"pid": @(app.processID), @"app": app.applicationName ?: @"",
           @"bundle": app.bundleIdentifier ?: @"", @"title": window.title ?: @"",
           @"x": @(frame.origin.x), @"y": @(frame.origin.y), @"w": @(frame.size.width), @"h": @(frame.size.height),
           @"display": @(At(CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame)))),
           @"onscreen": @(window.isOnScreen), @"active": @(window.isActive), @"layer": @(window.windowLayer)};
}

static BOOL RequestsShatter(NSDictionary *input) {
  NSString *app = [input[@"app"] isKindOfClass:NSString.class] ? input[@"app"] : @"";
  NSString *name = [app stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
  return [name isEqual:@"shatter"] || [name isEqual:@"si.wlkr.shatter"] || [name isEqual:@"si.wlkr.shatter.window"];
}

BOOL ShatterWindowLevel(NSInteger level) {
  return (level >= NSNormalWindowLevel && level < CGWindowLevelForKey(kCGDockWindowLevelKey)) || level == NSStatusWindowLevel;
}

static BOOL Selectable(SCWindow *window, BOOL shatter) {
  SCRunningApplication *app = window.owningApplication;
  if (!app || !ShatterWindowLevel(window.windowLayer) || CGRectIsEmpty(window.frame)) return NO;
  if (!shatter) return !Ours(app);
  if (window.windowLayer != NSNormalWindowLevel || ![app.bundleIdentifier isEqual:@"si.wlkr.shatter.window"]) return NO;
  NSURL *helper = [[NSBundle.mainBundle.bundleURL URLByAppendingPathComponent:@"Contents/Helpers"] URLByAppendingPathComponent:@"Shatter Window.app"];
  NSRunningApplication *owner = [NSRunningApplication runningApplicationWithProcessIdentifier:app.processID];
  return [owner.bundleURL.URLByResolvingSymlinksInPath.path isEqual:helper.URLByResolvingSymlinksInPath.path];
}

static NSArray *WindowOrder(void) {
  return CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
}

static BOOL VisibleWindow(NSDictionary *entry) {
  return ShatterWindowLevel([entry[(id)kCGWindowLayer] integerValue]) && [entry[(id)kCGWindowAlpha] doubleValue] > 0;
}

static NSArray *WindowTargets(void) {
  NSMutableArray *targets = [NSMutableArray array];
  NSMutableDictionary *owners = [NSMutableDictionary dictionary];
  for (NSDictionary *entry in WindowOrder()) {
    if (!VisibleWindow(entry)) continue;
    NSNumber *pid = entry[(id)kCGWindowOwnerPID];
    if (!pid || pid.intValue == getpid()) continue;
    if (!owners[pid]) {
      NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid.intValue];
      owners[pid] = @(app && !ShatterBundle(app.bundleIdentifier));
    }
    if (![owners[pid] boolValue]) continue;
    CGRect r;
    if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)entry[(id)kCGWindowBounds], &r) || CGRectIsEmpty(r)) continue;
    [targets addObject:@{@"x":@(r.origin.x), @"y":@(r.origin.y), @"w":@(r.size.width), @"h":@(r.size.height),
                         @"id":entry[(id)kCGWindowNumber] ?: @0, @"pid":pid,
                         @"app":entry[(id)kCGWindowOwnerName] ?: @"", @"title":entry[(id)kCGWindowName] ?: @""}];
  }
  return targets;
}

static NSDictionary *Windows(BOOL shatter, ShatterError error) {
  SCShareableContent *content = Content(YES, error);
  if (!content) return nil;
  NSMutableDictionary *remaining = [NSMutableDictionary dictionary];
  for (SCWindow *window in content.windows) {
    if (Selectable(window, shatter) && (window.isOnScreen || window.title.length)) remaining[@(window.windowID)] = window;
  }
  NSMutableArray *windows = [NSMutableArray array];
  for (NSDictionary *entry in WindowOrder()) {
    NSNumber *number = entry[(__bridge NSString *)kCGWindowNumber];
    SCWindow *window = remaining[number];
    if (window) {
      if (VisibleWindow(entry)) [windows addObject:WindowInfo(window)];
      [remaining removeObjectForKey:number];
    }
  }
  for (SCWindow *window in content.windows) {
    if (window.windowLayer == NSNormalWindowLevel && remaining[@(window.windowID)]) [windows addObject:WindowInfo(window)];
  }
  return @{@"windows": windows};
}

static void RegisterInventory(void) {
  if ([NSBundle.mainBundle.bundleIdentifier isEqual:@"si.wlkr.shatter"]) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
      ShatterCallback(^{
        Warm();
        NSNotificationCenter *workspace = NSWorkspace.sharedWorkspace.notificationCenter;
        for (NSNotificationName name in @[NSWorkspaceWillSleepNotification, NSWorkspaceDidWakeNotification,
                                         NSWorkspaceScreensDidSleepNotification, NSWorkspaceScreensDidWakeNotification,
                                         NSWorkspaceSessionDidResignActiveNotification, NSWorkspaceSessionDidBecomeActiveNotification,
                                         NSWorkspaceActiveSpaceDidChangeNotification]) {
          [workspace addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *event) {
            ShatterCallback(^{ InvalidateInventory(); });
          }];
        }
        [workspace addObserverForName:NSWorkspaceDidLaunchApplicationNotification object:nil queue:nil usingBlock:^(NSNotification *event) {
          ShatterCallback(^{
            NSRunningApplication *app = event.userInfo[NSWorkspaceApplicationKey];
            if (ShatterBundle(app.bundleIdentifier) || [app.bundleIdentifier isEqual:@"com.apple.finder"]) {
              InvalidateInventory();
              Warm();
            }
          });
        }];
      });
    }];
    [center addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
      ShatterCallback(^{
        InvalidateInventory();
        Warm();
      });
    }];
  }
  ShatterRegister(@"screen.permission", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    BOOL granted = Allowed();
    NSError *restriction = ShatterLiveRestriction();
    if (restriction) return @{@"granted":@NO, @"screen":@NO, @"restriction":restriction.localizedDescription};
    return @{@"granted": @(granted), @"screen": @(granted)};
  });
  ShatterRegisterMain(@"screen.displays", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Displays();
  });
  ShatterRegister(@"screen.pointer", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    CGPoint point = Pointer();
    return @{@"x": @(point.x), @"y": @(point.y), @"display": @(At(point))};
  });
  ShatterRegister(@"screen.windows", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Windows(NO, error);
  });
  ShatterRegister(@"screen.shatter-window", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Windows(YES, error);
  });
}

@interface ShatterTile : NSObject
@property(nonatomic) SCContentFilter *filter;
@property(nonatomic) CGRect frame;
@property(nonatomic) CGRect source;
@property(nonatomic) CGFloat scale;
@property(nonatomic) CGDirectDisplayID display;
@property(nonatomic) CGRect displayFrame;
@property(nonatomic) BOOL window;
@property(nonatomic) BOOL onscreen;
@property(nonatomic) NSError *failure;
@property(nonatomic) CGImageRef pixels;
@end

@implementation ShatterTile
- (void)dealloc {
  CGImageRelease(_pixels);
}
@end

static BOOL Empty(CGImageRef image);

@interface ShatterFrame : NSObject <SCStreamOutput, SCStreamDelegate>
@property(nonatomic) SCStream *stream;
@property(nonatomic) dispatch_group_t group;
@property(nonatomic) id image;
@property(nonatomic) NSError *failure;
@property(nonatomic) CGSize expectedSize;
@end

@implementation ShatterFrame
- (void)end:(CGImageRef)image error:(NSError *)failure {
  SCStream *stream;
  @synchronized (self) {
    if (!_group) return;
    _image = (__bridge id)image;
    _failure = failure;
    stream = _stream;
    _stream = nil;
    dispatch_group_leave(_group);
    _group = nil;
  }
  [stream stopCaptureWithCompletionHandler:nil];
}
- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
  if (type != SCStreamOutputTypeScreen || !CMSampleBufferIsValid(sample)) return;
  NSArray *notes = (__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample, false);
  NSNumber *status = notes.firstObject[SCStreamFrameInfoStatus];
  if (![status isKindOfClass:NSNumber.class]) return;
  if (status.integerValue == SCFrameStatusStopped) {
    [self end:NULL error:ShatterRefusal(@"refused", @"The stream stopped before a picture arrived.")];
    return;
  }
  if (status.integerValue != SCFrameStatusComplete && status.integerValue != SCFrameStatusStarted) return;
  if (!CMSampleBufferDataIsReady(sample)) return;
  CVPixelBufferRef buffer = CMSampleBufferGetImageBuffer(sample);
  CGImageRef image = NULL;
  if (buffer) VTCreateCGImageFromCVPixelBuffer(buffer, NULL, &image);
  if (status.integerValue == SCFrameStatusStarted) {
    CGSize expected = self.expectedSize;
    if (!image || (expected.width && (CGImageGetWidth(image) != expected.width || CGImageGetHeight(image) != expected.height)) ||
        Empty(image)) {
      CGImageRelease(image);
      return;
    }
  }
  [self end:image error:image ? nil : ShatterRefusal(@"failed", @"Could not read the captured picture.")];
  CGImageRelease(image);
}
- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error { [self end:NULL error:error]; }
@end

static void TakeFrame(SCContentFilter *filter, SCStreamConfiguration *config, ShatterFrame *frame) {
  config.queueDepth = 3;
  SCStream *stream = [[SCStream alloc] initWithFilter:filter configuration:config delegate:frame];
  frame.stream = stream;
  NSError *cause = nil;
  if (![stream addStreamOutput:frame type:SCStreamOutputTypeScreen sampleHandlerQueue:dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0) error:&cause]) {
    [frame end:NULL error:cause];
    return;
  }
  __weak SCStream *starting = stream;
  [stream startCaptureWithCompletionHandler:^(NSError *error) {
    if (error) [frame end:NULL error:error];
    else {
      @synchronized (frame) {
        if (frame.group) return;
      }
      [starting stopCaptureWithCompletionHandler:nil];
    }
  }];
}

static BOOL WindowBounds(CGImageRef image, CGRect *bounds, CGFloat scale, BOOL shadow);

static BOOL Empty(CGImageRef image) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  uint8_t alpha = 0;
  CGContextRef pixel = CGBitmapContextCreate(&alpha, 1, 1, 8, 1, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
  if (!pixel) return !WindowBounds(image, NULL, 1, NO);
  for (int i = 0; i < 9 && !alpha; ++i) {
    CGImageRef sample = CGImageCreateWithImageInRect(image, CGRectMake(w * (i % 3 + 1) / 4, h * (i / 3 + 1) / 4, 1, 1));
    if (sample) CGContextDrawImage(pixel, CGRectMake(0, 0, 1, 1), sample);
    CGImageRelease(sample);
  }
  CGContextRelease(pixel);
  return !alpha && !WindowBounds(image, NULL, 1, NO);
}

static void Take(ShatterTile *tile, NSUInteger way, BOOL cursor, BOOL shadow, ShatterFrame *frame) {
  NSInteger width = lround(tile.frame.size.width * tile.scale);
  NSInteger height = lround(tile.frame.size.height * tile.scale);
  if (@available(macOS 26.0, *)) {
    if (way == 0) {
      SCScreenshotConfiguration *config = [SCScreenshotConfiguration new];
      config.dynamicRange = SCScreenshotDynamicRangeSDR;
      config.displayIntent = SCScreenshotDisplayIntentLocal;
      config.showsCursor = cursor;
      if (tile.window) {
        config.ignoreShadows = !shadow;
        config.ignoreClipping = YES;
        config.includeChildWindows = NO;
      } else {
        config.sourceRect = tile.source;
        config.width = width;
        config.height = height;
      }
      [SCScreenshotManager captureScreenshotWithFilter:tile.filter configuration:config
          completionHandler:^(SCScreenshotOutput *result, NSError *failure) {
        if (!ShatterCallback(^{ [frame end:result.sdrImage error:failure]; }))
          [frame end:NULL error:ShatterRefusal(@"failed", @"Could not read the captured picture.")];
      }];
      return;
    }
  }
  SCStreamConfiguration *config = [SCStreamConfiguration new];
  config.captureResolution = SCCaptureResolutionBest;
  config.showsCursor = cursor;
  config.scalesToFit = NO;
  CGFloat margin = tile.window && shadow ? 64 * tile.scale : 0;
  config.width = width + 2 * margin;
  config.height = height + 2 * margin;
  if (tile.window) {
    config.ignoreShadowsSingleWindow = !shadow;
    config.ignoreGlobalClipSingleWindow = YES;
    config.includeChildWindows = NO;
    config.shouldBeOpaque = NO;
  } else {
    config.sourceRect = tile.source;
    config.pixelFormat = kCVPixelFormatType_32BGRA;
    config.captureDynamicRange = SCCaptureDynamicRangeSDR;
  }
  if (way == 2) {
    if (!tile.window) frame.expectedSize = CGSizeMake(width, height);
    TakeFrame(tile.filter, config, frame);
  } else [SCScreenshotManager captureImageWithFilter:tile.filter configuration:config completionHandler:^(CGImageRef image, NSError *failure) {
    [frame end:image error:failure];
  }];
}

static CGImageRef Compose(NSArray<ShatterTile *> *tiles, CGRect bounds, CGFloat scale, ShatterError error) {
  ShatterTile *first = tiles.firstObject;
  if (tiles.count == 1 && (first.window || CGRectEqualToRect(first.frame, bounds))) {
    return CGImageRetain(first.pixels);
  }
  CGColorSpaceRef space = CGImageGetColorSpace(first.pixels);
  space = tiles.count == 1 && space ? CGColorSpaceRetain(space) : CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
  size_t w = lround(bounds.size.width * scale), h = lround(bounds.size.height * scale);
  CGContextRef canvas = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!canvas) {
    *error = ShatterRefusal(@"failed", @"Could not allocate a picture for all displays.");
    return NULL;
  }
  CGContextSetInterpolationQuality(canvas, kCGInterpolationNone);
  for (ShatterTile *tile in tiles) {
    CGRect frame = tile.frame;
    CGRect dest = CGRectMake((frame.origin.x - bounds.origin.x) * scale, (CGRectGetMaxY(bounds) - CGRectGetMaxY(frame)) * scale,
                             frame.size.width * scale, frame.size.height * scale);
    CGContextDrawImage(canvas, dest, tile.pixels);
  }
  CGImageRef pixels = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  return pixels;
}

static NSError *CheckPoint(CGDirectDisplayID display, CGPoint point, CGRect bounds) {
  if (!CGDisplayIsBuiltin(display)) return nil;
  __block BOOL cutout = NO;
  void (^check)(void) = ^{
    for (NSScreen *screen in NSScreen.screens) {
      if ([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue] != display) continue;
      NSRect left = screen.auxiliaryTopLeftArea, right = screen.auxiliaryTopRightArea;
      CGFloat x = NSMinX(screen.frame) + point.x - CGRectGetMinX(bounds);
      cutout = !NSIsEmptyRect(left) && !NSIsEmptyRect(right) &&
          point.y - CGRectGetMinY(bounds) < screen.safeAreaInsets.top &&
          x >= NSMaxX(left) && x < NSMinX(right);
      break;
    }
  };
  if (!ShatterMain(check)) return ShatterRefusal(@"failed", @"Could not check the display shape.");
  return cutout ? ShatterRefusal(@"refused", @"The point is in the display’s camera cutout.") : nil;
}

static NSDictionary *Sample(CGImageRef pixels, CGPoint point, CGRect bounds, CGFloat scale, CGDirectDisplayID display,
                            ShatterError error) {
  CGRect pixel = CGRectMake(floor((point.x - bounds.origin.x) * scale), floor((point.y - bounds.origin.y) * scale), 1, 1);
  CGImageRef sample = CGImageCreateWithImageInRect(pixels, pixel);
  if (!sample) return ShatterFail(error, @"refused", @"ScreenCaptureKit returned no pixel at this display point.");
  uint8_t rgba[4] = {};
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef context = CGBitmapContextCreate(rgba, 1, 1, 8, 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
  CGColorSpaceRelease(space);
  if (!context) {
    CGImageRelease(sample);
    return ShatterFail(error, @"failed", @"Could not read the captured pixel.");
  }
  CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), sample);
  CGImageRelease(sample);
  CGContextRelease(context);
  if (rgba[3] != 255) {
    return ShatterFail(error, @"refused", @"ScreenCaptureKit returned a transparent pixel at this display point.");
  }
  NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X", rgba[0], rgba[1], rgba[2]];
  return @{@"x": @(point.x), @"y": @(point.y), @"display": @(display), @"hex": hex, @"color": hex,
           @"r": @(rgba[0]), @"g": @(rgba[1]), @"b": @(rgba[2])};
}

static NSDictionary *FrontWindow(CGRect bounds) {
  for (NSDictionary *entry in WindowOrder()) {
    if (!VisibleWindow(entry)) continue;
    CGRect frame;
    if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)entry[(__bridge NSString *)kCGWindowBounds], &frame) ||
        !CGRectIntersectsRect(bounds, frame)) continue;
    pid_t pid = [entry[(__bridge NSString *)kCGWindowOwnerPID] intValue];
    NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
    if (!app || pid == getpid() || ShatterBundle(app.bundleIdentifier)) continue;
    return @{@"app": app.localizedName ?: @"", @"bundle": app.bundleIdentifier ?: @"",
             @"title": entry[(__bridge NSString *)kCGWindowName] ?: @"", @"window": entry[(__bridge NSString *)kCGWindowNumber]};
  }
  return @{};
}

static ShatterTile *WindowTile(SCShareableContent *content, CGWindowID number, pid_t pid, BOOL shatter, NSMutableDictionary *meta, ShatterError error) {
  for (SCWindow *window in content.windows) {
    if (window.windowID != number || !Selectable(window, shatter) || (pid && window.owningApplication.processID != pid)) continue;
    ShatterTile *tile = [ShatterTile new];
    tile.window = YES;
    tile.onscreen = window.isOnScreen;
    tile.filter = [[SCContentFilter alloc] initWithDesktopIndependentWindow:window];
    tile.scale = MAX(1, tile.filter.pointPixelScale);
    tile.frame = window.frame;
    [meta addEntriesFromDictionary:WindowInfo(window)];
    [meta removeObjectForKey:@"id"];
    meta[@"window"] = @(number);
    return tile;
  }
  return ShatterFail(error, @"not-found", @"That window is unavailable. Restore it or choose another ID from windows.");
}

static BOOL WindowExists(CGWindowID number, pid_t pid) {
  NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionIncludingWindow, number));
  return windows.count && [windows.firstObject[(__bridge NSString *)kCGWindowOwnerPID] intValue] == pid;
}

NSArray<SCWindow *> *ShatterDesktopIcons(SCShareableContent *content, BOOL hide) {
  if (!hide) return @[];
  NSMutableArray *icons = [NSMutableArray array];
  NSInteger level = CGWindowLevelForKey(kCGDesktopIconWindowLevelKey);
  for (SCWindow *window in content.windows) {
    if (window.windowLayer == level && [window.owningApplication.bundleIdentifier isEqual:@"com.apple.finder"]) [icons addObject:window];
  }
  return icons;
}

static NSArray<ShatterTile *> *DisplayTiles(SCShareableContent *content, CGRect *bounds, CGDirectDisplayID display, ShatterError error) {
  NSMutableArray *excluded = [NSMutableArray array];
  for (SCRunningApplication *app in content.applications) {
    if (Ours(app)) [excluded addObject:app];
  }
  NSArray *icons = ShatterDesktopIcons(content, hideDesktopIcons);
  NSMutableArray *tiles = [NSMutableArray array];
  CGRect unionRect = CGRectNull;
  for (SCDisplay *screen in content.displays) {
    if (display && display != screen.displayID) continue;
    CGDirectDisplayID source = display ? 0 : CGDisplayMirrorsDisplay(screen.displayID);
    if (source) {
      BOOL present = NO;
      for (SCDisplay *other in content.displays) if (other.displayID == source) present = YES;
      if (present) continue;
    }
    CGRect frame = screen.frame;
    CGRect part = CGRectIsNull(*bounds) ? frame : CGRectIntersection(*bounds, frame);
    if (CGRectIsEmpty(part)) continue;
    ShatterTile *tile = [ShatterTile new];
    tile.filter = [[SCContentFilter alloc] initWithDisplay:screen excludingApplications:excluded exceptingWindows:icons];
    tile.scale = MAX(1, tile.filter.pointPixelScale);
    tile.display = screen.displayID;
    tile.displayFrame = frame;
    tile.frame = part;
    tile.source = CGRectOffset(part, -frame.origin.x, -frame.origin.y);
    [tiles addObject:tile];
    unionRect = CGRectUnion(unionRect, part);
  }
  if (!tiles.count) return ShatterFail(error, @"not-found", @"No display matches the requested ID or area. Check displays.");
  if (CGRectIsNull(*bounds)) *bounds = unionRect;
  return tiles;
}

static BOOL WindowBounds(CGImageRef image, CGRect *bounds, CGFloat scale, BOOL shadow) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGContextRef mask = CGBitmapContextCreate(NULL, w, h, 8, 0, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
  size_t top = h, bottom = 0;
  BOOL visible = !mask;
  if (mask) {
    CGContextDrawImage(mask, CGRectMake(0, 0, w, h), image);
    const uint8_t *alpha = CGBitmapContextGetData(mask);
    size_t stride = CGBitmapContextGetBytesPerRow(mask);
    for (size_t y = 0; y < h && (shadow || !visible); ++y) {
      const uint8_t *row = alpha + y * stride;
      if (shadow && row[w / 2] >= 242) {
        top = MIN(top, y);
        bottom = y + 1;
      }
      if (!visible) {
        for (size_t x = 0; x < w; ++x) {
          if (row[x]) { visible = YES; break; }
        }
      }
    }
    CGContextRelease(mask);
  }
  if (shadow) {
    size_t width = lround(bounds->size.width * scale), height = lround(bounds->size.height * scale);
    CGFloat y = (h - (CGFloat)height) / 2;
    if (bottom > top && fabs((CGFloat)(bottom - top) - height) <= 2) y = ((CGFloat)top + bottom - height) / 2;
    bounds->origin.x -= (w - (CGFloat)width) / (2 * scale);
    bounds->origin.y -= y / scale;
  }
  return visible;
}

static BOOL TakeTiles(NSArray<ShatterTile *> *tiles, BOOL cursor, BOOL shadow, BOOL freeze, NSMutableDictionary *meta,
                      CGRect bounds, NSTimeInterval deadline, NSUInteger generation, ShatterError error) {
  static NSUInteger preferred;
  static NSTimeInterval expires;
  BOOL window = tiles.firstObject.window;
  NSUInteger first = 1;
  if (@available(macOS 26.0, *)) first = 0;
  NSUInteger way = first;
  @synchronized (ShatterTile.class) {
    if (!window && NSProcessInfo.processInfo.systemUptime < expires) way = preferred;
  }
  NSArray<ShatterTile *> *pending = tiles;
  for (NSUInteger tried = 0; tried < 3 - first; ++tried) {
    if (generation != inventoryGeneration) break;
    NSTimeInterval left = deadline - NSProcessInfo.processInfo.systemUptime;
    if (left <= 0) {
      *error = ShatterRefusal(@"timeout", @"ScreenCaptureKit took too long to take the picture.");
      return NO;
    }
    dispatch_time_t limit = dispatch_time(DISPATCH_TIME_NOW, MIN(left, window && !tried ? 5 : 2) * NSEC_PER_SEC);
    dispatch_group_t group = dispatch_group_create();
    NSMutableArray<ShatterFrame *> *frames = [NSMutableArray array];
    for (ShatterTile *tile in pending) {
      ShatterFrame *frame = [ShatterFrame new];
      [frames addObject:frame];
      frame.group = group;
      dispatch_group_enter(group);
      if (!ShatterCallback(^{ Take(tile, way, cursor, shadow, frame); }))
        [frame end:NULL error:ShatterRefusal(@"failed", @"Could not take the picture.")];
    }
    if (freeze && meta) meta[@"windows"] = WindowTargets();
    else if (!tried && meta) [meta addEntriesFromDictionary:FrontWindow(bounds)];
    if (dispatch_group_wait(group, limit)) {
      NSError *timeout = ShatterRefusal(@"timeout", @"ScreenCaptureKit took too long to take the picture.");
      for (ShatterFrame *frame in frames) [frame end:NULL error:timeout];
    }
    if (!Allowed()) {
      *error = ShatterLiveRestriction() ?: ScreenError(nil);
      return NO;
    }
    if (generation != inventoryGeneration) break;
    NSMutableArray *retry = [NSMutableArray array];
    for (NSUInteger i = 0; i < pending.count; ++i) {
      ShatterTile *tile = pending[i];
      ShatterFrame *frame = frames[i];
      NSError *failure = frame.failure;
      if ([failure.domain isEqual:@"permission"] ||
          ([failure.domain isEqual:SCStreamErrorDomain] && failure.code == SCStreamErrorUserDeclined)) {
        *error = ScreenError(failure);
        return NO;
      }
      if ([failure.domain isEqual:@"refused"]) {
        *error = failure;
        return NO;
      }
      if ([failure.domain isEqual:SCStreamErrorDomain] && failure.code == SCStreamErrorUserStopped) {
        *error = ShatterRefusal(@"refused", @"Screen capture was stopped.");
        return NO;
      }
      CGImageRef image = (__bridge CGImageRef)frame.image;
      if (!window && image && !failure && (CGImageGetWidth(image) != (size_t)lround(tile.frame.size.width * tile.scale) ||
                                           CGImageGetHeight(image) != (size_t)lround(tile.frame.size.height * tile.scale)))
        failure = ShatterRefusal(@"failed", @"The display changed size during capture. Try again.");
      BOOL empty = NO;
      if (image && !failure) {
        CGRect rect = tile.frame;
        empty = shadow ? !WindowBounds(image, &rect, tile.scale, YES) : Empty(image);
        if (empty && window && tile.onscreen) {
          CGFloat w = lround(rect.size.width * tile.scale), h = lround(rect.size.height * tile.scale);
          CGFloat dx = CGImageGetWidth(image) - w, dy = CGImageGetHeight(image) - h;
          if (dx >= -1 && dy >= -1 && (shadow || (dx <= 1 && dy <= 1))) empty = NO;
        }
        if (!empty) tile.frame = rect;
      }
      if (failure || !image || empty) {
        if (failure) tile.failure = failure;
        [retry addObject:tile];
      } else {
        tile.pixels = CGImageRetain(image);
      }
    }
    if (!retry.count) {
      if (tried && !window) {
        @synchronized (ShatterTile.class) {
          preferred = way;
          expires = NSProcessInfo.processInfo.systemUptime + 600;
        }
      }
      return YES;
    }
    pending = retry;
    way = way == 2 ? first : way + 1;
  }
  if (generation != inventoryGeneration) {
    *error = ShatterRefusal(@"conflict", @"The desktop changed during capture. Try again.");
    return NO;
  }
  for (ShatterTile *tile in pending) {
    if (tile.failure) {
      *error = ScreenError(tile.failure);
      return NO;
    }
  }
  *error = window ? ShatterRefusal(@"refused", @"Restore the window before capturing it. macOS returned an empty picture.") :
      ShatterRefusal(@"failed", @"macOS returned an empty picture of the display. Nothing was saved. Try again.");
  return NO;
}

static NSDictionary *Capture(NSDictionary *input, BOOL color, BOOL freeze, ShatterError error) {
  if ((*error = ShatterLiveRestriction())) return nil;
  NSUInteger generation = inventoryGeneration;
  NSString *out = input[@"out"] ?: input[@"path"];
  if (!color && !freeze && !out.length) return ShatterFail(error, @"usage", @"Give an output path for the capture.");
  NSString *kind = color ? @"color" : (input[@"kind"] ?: @"screen");
  BOOL window = [kind isEqual:@"window"];
  BOOL all = [kind isEqual:@"all"] || [input[@"all"] boolValue] || [input[@"display"] isEqual:@"all"];
  CGDirectDisplayID display = 0;
  CGRect bounds = CGRectNull;
  CGPoint point = CGPointZero;
  if (color) {
    point = input[@"x"] && input[@"y"] ? CGPointMake([input[@"x"] doubleValue], [input[@"y"] doubleValue]) : Pointer();
    if (!isfinite(point.x) || !isfinite(point.y)) return ShatterFail(error, @"usage", @"Give a finite point on a display.");
    display = At(point);
    CGRect frame = CGDisplayBounds(display);
    if (!display || !CGRectContainsPoint(frame, point)) {
      return ShatterFail(error, @"not-found", @"The point is outside the displays.");
    }
    if ((*error = CheckPoint(display, point, frame))) return nil;
    bounds = CGRectIntersection(frame, CGRectMake(floor(point.x) - 8, floor(point.y) - 8, 17, 17));
  } else if ([kind isEqual:@"region"]) {
    NSDictionary *rect = input[@"rect"] ?: input;
    bounds = ShatterRect(rect);
    if (bounds.size.width < 1 || bounds.size.height < 1 || !rect[@"x"] || !rect[@"y"]) {
      return ShatterFail(error, @"usage", @"Give the area in points as x, y, width and height.");
    }
  } else if ([kind isEqual:@"screen"] || [kind isEqual:@"display"] || [kind isEqual:@"all"]) {
    if (!all) display = [input[@"display"] intValue] ?: CGMainDisplayID();
  } else if (!window) {
    return ShatterFail(error, @"usage", @"Choose screen, window or region.");
  }
  NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 5;
  SCShareableContent *content = Content(window || color || hideDesktopIcons, error);
  if (generation != inventoryGeneration && ![(*error).domain isEqual:@"permission"]) {
    return ShatterFail(error, @"conflict", @"The desktop changed during capture. Try again.");
  }
  if (!content) return nil;
  NSMutableDictionary *meta = [@{@"kind": kind, @"app": @"", @"bundle": @"", @"title": @""} mutableCopy];
  NSArray<ShatterTile *> *tiles;
  if (window) {
    ShatterTile *tile = WindowTile(content, [(input[@"window"] ?: input[@"id"]) intValue], [input[@"pid"] intValue], RequestsShatter(input), meta, error);
    if (!tile) return nil;
    tiles = @[tile];
    bounds = tile.frame;
  } else {
    tiles = DisplayTiles(content, &bounds, display, error);
    if (!tiles) return nil;
    if (color && !CGRectContainsPoint(tiles.firstObject.frame, point)) {
      return ShatterFail(error, @"not-found", @"The display geometry changed during capture. Try again.");
    }
    if (!display && tiles.count == 1) display = tiles.firstObject.display;
    meta[@"display"] = @(display);
    NSArray<ShatterTile *> *ordered = [tiles sortedArrayUsingComparator:^NSComparisonResult(ShatterTile *a, ShatterTile *b) {
      return [@(a.display) compare:@(b.display)];
    }];
    NSMutableArray *layout = [NSMutableArray arrayWithCapacity:ordered.count];
    for (ShatterTile *tile in ordered) {
      CGRect frame = tile.frame;
      CGRect full = tile.displayFrame;
      [layout addObject:@[@(tile.display), @(frame.origin.x), @(frame.origin.y),
                          @(frame.size.width), @(frame.size.height), @(tile.scale),
                          @(full.origin.x), @(full.origin.y), @(full.size.width), @(full.size.height)]];
    }
    meta[@"display_layout"] = layout;
  }
  CGFloat scale = 1;
  for (ShatterTile *tile in tiles) scale = MAX(scale, tile.scale);
  if (bounds.size.width * bounds.size.height * scale * scale > 134217728) {
    return ShatterFail(error, @"refused", @"Choose a smaller area or a single display.");
  }
  BOOL cursor = !color && [(input[@"pointer"] ?: input[@"cursor"]) boolValue];
  BOOL shadow = window && [input[@"shadow"] boolValue];
  BOOL taken = TakeTiles(tiles, cursor, shadow, freeze, color || window ? nil : meta, bounds, deadline, generation, error);
  if (window) {
    if (!taken && ([(*error).domain isEqual:@"permission"] || [(*error).domain isEqual:@"refused"] || [(*error).domain isEqual:@"conflict"])) return nil;
    if (!WindowExists([meta[@"window"] unsignedIntValue], [meta[@"pid"] intValue])) {
      return ShatterFail(error, @"not-found", @"The window closed during capture. Choose another ID from windows.");
    }
    if (!taken && ![meta[@"onscreen"] boolValue]) {
      return ShatterFail(error, @"refused", @"Restore the window before capturing it. macOS did not supply its pixels.");
    }
    bounds = tiles.firstObject.frame;
  }
  if (!taken) return nil;
  CGImageRef image = Compose(tiles, bounds, scale, error);
  if (!image) return nil;
  if (!Allowed()) {
    CGImageRelease(image);
    *error = ScreenError(nil);
    return nil;
  }
  if (generation != inventoryGeneration) {
    CGImageRelease(image);
    return ShatterFail(error, @"conflict", @"The desktop changed during capture. Try again.");
  }
  if (color) {
    NSDictionary *result = Sample(image, point, bounds, scale, display, error);
    CGImageRelease(image);
    return result;
  }
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  if (freeze && window) {
    [meta addEntriesFromDictionary:@{@"image":CFBridgingRelease(image), @"scale":@(scale), @"pointer":@NO, @"shadow":@NO,
                                      @"x":@(bounds.origin.x), @"y":@(bounds.origin.y), @"w":@(w), @"h":@(h)}];
    return meta;
  }
  if (freeze) {
    return @{@"image":CFBridgingRelease(image), @"scale":@(scale), @"origin_x":@(bounds.origin.x), @"origin_y":@(bounds.origin.y),
             @"windows":meta[@"windows"] ?: @[]};
  }
  if (input[@"areas"]) {
    NSRect requested = ShatterRect(input[@"rect"]);
    CGImageRef cut = NSEqualRects(bounds,requested) ?
      ShatterCutArea(image,NSMakeRect(0,0,w,h),requested,scale,input[@"areas"],error) : NULL;
    CGImageRelease(image);
    if (!cut) {
      if (!*error) *error = ShatterRefusal(@"refused",@"The last area no longer fits. Select it again.");
      return nil;
    }
    image = cut;
  }
  BOOL saved = ShatterWritePNG(image, out, @"Could not encode the capture as a PNG.", @"Choose a new path for the capture.", error);
  CGImageRelease(image);
  if (!saved) return nil;
  [meta addEntriesFromDictionary:@{@"path": out, @"out": out, @"changed": @YES, @"scale": @(scale), @"pointer": @(cursor),
                                    @"shadow": @(shadow), @"x": @(bounds.origin.x), @"y": @(bounds.origin.y), @"w": @(w), @"h": @(h)}];
  return meta;
}

NSDictionary *ShatterFreezeWindow(NSDictionary *target, ShatterError error) {
  return Capture(@{@"kind":@"window", @"window":target[@"id"], @"pid":target[@"pid"]}, NO, YES, error);
}

NSDictionary *ShatterFreeze(ShatterError error) {
  if ((*error = ShatterLiveRestriction())) return nil;
  NSMutableDictionary *frame = [Capture(@{@"kind":@"all"}, NO, YES, error) mutableCopy];
  if (!frame) return nil;
  CGPoint point = Pointer();
  frame[@"x"] = @(point.x);
  frame[@"y"] = @(point.y);
  return frame;
}

void ShatterOpenCapture(void) {
  RegisterInventory();
  ShatterRegister(@"screen.desktop", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    hideDesktopIcons = [input[@"hide"] boolValue];
    return @{@"hide_desktop_icons":@(hideDesktopIcons)};
  });
  ShatterRegister(@"screen.timer", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    double seconds = [input[@"seconds"] doubleValue];
    if (!Resident() || !isfinite(seconds) || seconds < 0 || seconds > 86400) {
      return ShatterFail(error, @"usage", @"Schedule a timer in the resident within the next day.");
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      ShatterEmit(@"capture.tick", input);
    });
    return @{@"changed": @YES};
  });
  ShatterRegister(@"screen.capture", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Capture(input, NO, NO, error);
  });
  ShatterRegister(@"screen.color", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Capture(input, YES, NO, error);
  });
}
