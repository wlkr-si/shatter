#import "bridge.h"
#import <ImageIO/ImageIO.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static BOOL Resident(void) {
  return NSApp && [NSBundle.mainBundle.bundleIdentifier isEqual:@"si.wlkr.shatter"];
}

static BOOL Allowed(void) {
  return Resident() && CGPreflightScreenCaptureAccess();
}

static NSError *ScreenError(NSError *error) {
  if (error.code == SCStreamErrorUserDeclined || !Allowed()) {
    return ShatterRefusal(@"permission", @"Allow Shatter in System Settings > Privacy & Security > Screen & System Audio Recording.");
  }
  return error ?: ShatterRefusal(@"failed", @"ScreenCaptureKit did not return a picture.");
}

static SCShareableContent *snapshot;
static dispatch_group_t loading;
static NSTimeInterval updated;
static NSError *loadError;

static dispatch_group_t Refresh(void) {
  @synchronized (SCShareableContent.class) {
    if (loading) return loading;
    dispatch_group_t group = dispatch_group_create();
    dispatch_group_enter(group);
    loading = group;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:NO
        completionHandler:^(SCShareableContent *content, NSError *error) {
      @synchronized (SCShareableContent.class) {
        if (loading == group) {
          snapshot = content;
          updated = NSProcessInfo.processInfo.systemUptime;
          loadError = error;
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

static SCShareableContent *Content(BOOL fresh, NSError **error) {
  if (!Allowed()) {
    *error = ScreenError(nil);
    return nil;
  }
  dispatch_group_t group;
  @synchronized (SCShareableContent.class) {
    NSTimeInterval age = NSProcessInfo.processInfo.systemUptime - updated;
    if (snapshot && !fresh) {
      if (age > 1) Refresh();
      return snapshot;
    }
    group = Refresh();
  }
  if (dispatch_group_wait(group, dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC))) {
    @synchronized (SCShareableContent.class) {
      if (loading == group) loading = nil;
    }
    *error = ShatterRefusal(@"timeout", @"ScreenCaptureKit took too long to list the screens.");
    return nil;
  }
  @synchronized (SCShareableContent.class) {
    if (!snapshot) *error = ScreenError(loadError);
    return snapshot;
  }
}

static BOOL Ours(SCRunningApplication *app) {
  return app.processID == getpid() || [app.bundleIdentifier isEqual:@"si.wlkr.shatter"] ||
         [app.bundleIdentifier hasPrefix:@"si.wlkr.shatter."];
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
  return count ? display : 0;
}

static NSDictionary *Displays(void) {
  NSMutableArray *displays = [NSMutableArray array];
  for (NSScreen *screen in NSScreen.screens) {
    NSNumber *number = screen.deviceDescription[@"NSScreenNumber"];
    CGDirectDisplayID display = number.unsignedIntValue;
    CGRect frame = CGDisplayBounds(display);
    CGFloat scale = screen.backingScaleFactor;
    [displays addObject:@{@"id": number, @"main": @(display == CGMainDisplayID()), @"name": screen.localizedName,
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

static BOOL Selectable(SCWindow *window) {
  return window.owningApplication && !Ours(window.owningApplication) && window.windowLayer == 0 && !CGRectIsEmpty(window.frame);
}

static NSArray *WindowOrder(void) {
  return CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
}

static NSDictionary *Windows(NSError **error) {
  SCShareableContent *content = Content(YES, error);
  if (!content) return nil;
  NSMutableDictionary *remaining = [NSMutableDictionary dictionary];
  for (SCWindow *window in content.windows) {
    if (Selectable(window)) remaining[@(window.windowID)] = window;
  }
  NSMutableArray *windows = [NSMutableArray array];
  for (NSDictionary *entry in WindowOrder()) {
    NSNumber *number = entry[(__bridge NSString *)kCGWindowNumber];
    SCWindow *window = remaining[number];
    if (window) {
      [windows addObject:WindowInfo(window)];
      [remaining removeObjectForKey:number];
    }
  }
  for (SCWindow *window in content.windows) {
    if (remaining[@(window.windowID)]) [windows addObject:WindowInfo(window)];
  }
  return @{@"windows": windows};
}

static void RegisterInventory(void) {
  if ([NSBundle.mainBundle.bundleIdentifier isEqual:@"si.wlkr.shatter"]) {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
      Warm();
      [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidLaunchApplicationNotification object:nil queue:nil usingBlock:^(NSNotification *event) {
        NSRunningApplication *app = event.userInfo[NSWorkspaceApplicationKey];
        if ([app.bundleIdentifier hasPrefix:@"si.wlkr.shatter."]) {
          @synchronized (SCShareableContent.class) { snapshot = nil; loading = nil; }
          Warm();
        }
      }];
    }];
    [center addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
      @synchronized (SCShareableContent.class) { snapshot = nil; loading = nil; }
      Warm();
    }];
  }
  ShatterRegister(@"screen.permission", ^NSDictionary *(NSDictionary *input, NSError **error) {
    BOOL granted = Allowed();
    return @{@"granted": @(granted), @"screen": @(granted)};
  });
  ShatterRegisterMain(@"screen.displays", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return Displays();
  });
  ShatterRegister(@"screen.pointer", ^NSDictionary *(NSDictionary *input, NSError **error) {
    CGPoint point = Pointer();
    return @{@"x": @(point.x), @"y": @(point.y), @"display": @(At(point))};
  });
  ShatterRegister(@"screen.windows", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return Windows(error);
  });
}

void ShatterOpenCapture(void) {
  RegisterInventory();
}
