#import <Carbon/Carbon.h>
#import <stdatomic.h>
#import <sys/socket.h>
#import <sys/stat.h>
#import "motion.h"
#import "support.h"

static NSDictionary<NSNumber *, NSString *> *actions;
static NSDictionary<NSNumber *, NSValue *> *bindings;
static NSDictionary *shortcuts;
static NSStatusItem *statusItem;
static NSArray *menuItems;
static NSDictionary *deskOptions;

static BOOL Roomy(void) { return [deskOptions[@"ui_spacing"] isEqual:@"roomy"]; }

static NSArray *DisplayMenu(void) {
  NSMutableArray *rows = [NSMutableArray array];
  for (NSScreen *screen in NSScreen.screens) {
    NSNumber *display = screen.deviceDescription[@"NSScreenNumber"];
    if (!display) continue;
    [rows addObject:@{@"name":[NSString stringWithFormat:@"screen-%@",display],
      @"title":screen.localizedName,@"display":display}];
  }
  if (rows.count > 1) [rows addObject:@{@"name":@"screen-all",@"title":@"All Displays",@"display":@"all"}];
  return rows;
}

static NSArray *MenuChildren(NSArray *children, NSArray *hidden) {
  NSMutableArray *rows = [NSMutableArray array];
  for (NSDictionary *child in children) {
    if (![hidden containsObject:child[@"name"]]) [rows addObject:child];
  }
  return rows;
}
static NSString *trayRecording;
static NSUInteger recordingElapsed;
static NSNumber *trayScroll;
static NSTimeInterval scrollStarted;

void ShatterTrayRecording(NSString *session, NSUInteger elapsed) {
  trayRecording = session;
  recordingElapsed = elapsed;
}

void ShatterTrayScroll(NSNumber *session) {
  if (![trayScroll isEqual:session]) scrollStarted = NSProcessInfo.processInfo.systemUptime;
  trayScroll = session;
}

NSString *ShatterElapsed(NSUInteger seconds) {
  if (seconds < 3600) return [NSString stringWithFormat:@"%lu:%02lu",seconds / 60,seconds % 60];
  return [NSString stringWithFormat:@"%lu:%02lu:%02lu",seconds / 3600,seconds / 60 % 60,seconds % 60];
}

static void PreviewMenu(NSMutableArray *items, BOOL includeHidden);
static void PressPreview(NSDictionary *item);
static void HoldPreview(BOOL hold);

static NSArray *TrayItems(BOOL includeHidden) {
  NSMutableArray *items = [NSMutableArray array];
  BOOL haveStop = NO;
  NSArray *hidden = deskOptions[@"tray_hidden"];
  for (__strong NSDictionary *item in menuItems) {
    NSString *name = item[@"name"];
    if (name && ![item[@"required"] boolValue] && [hidden containsObject:name]) continue;
    NSArray *children = item[@"displays"] ? DisplayMenu() : item[@"children"];
    if (children) {
      if (!item[@"displays"] || children.count > 1) children = MenuChildren(children,hidden);
      if (!children.count) continue;
      NSMutableDictionary *parent = [item mutableCopy];
      parent[@"children"] = children;
      item = parent;
    }
    NSString *activity = item[@"activity"];
    if (activity) {
      BOOL recording = [activity isEqual:@"recording"];
      id session = recording ? trayRecording : trayScroll;
      BOOL stop = [item[@"stop"] boolValue];
      if (stop != (session != nil)) continue;
      if (stop) {
        NSUInteger elapsed = recording ? recordingElapsed : (NSUInteger)MAX(0,NSProcessInfo.processInfo.systemUptime-scrollStarted);
        [items addObject:@{@"name":item[@"name"],@"key":item[@"key"],activity:session,
          @"title":[NSString stringWithFormat:@"%@ · %@",item[@"title"],ShatterElapsed(elapsed)],@"elapsed":@(elapsed)}];
        haveStop = YES;
        continue;
      }
    }
    if (haveStop) [items addObject:@{}];
    haveStop = NO;
    if (![item[@"name"] length] && ![items.lastObject[@"name"] length]) continue;
    if ([name isEqual:@"quit"] && ShatterQuitReason().length)
      [items addObject:@{@"name":@"quit-reason",@"title":ShatterQuitReason(),@"disabled":@YES}];
    [items addObject:item];
  }
  if (items.lastObject && ![items.lastObject[@"name"] length]) [items removeLastObject];
  NSMutableArray *panels = [NSMutableArray array];
  ShatterRecordingMenu(panels,includeHidden);
  PreviewMenu(panels,includeHidden);
  ShatterPinMenus(panels,includeHidden);
  if (panels.count) {
    NSUInteger at = 0;
    while (at < items.count && (items[at][@"elapsed"] || !items[at][@"name"])) at++;
    [panels addObject:@{}];
    [items insertObjects:panels atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(at,panels.count)]];
  }
  return items;
}
static NSPanel *toast;
static NSString *incoming;
static void InterruptToast(void);

static NSNumber *Chord(NSString *text) {
  if (![text isKindOfClass:NSString.class]) return nil;
  NSDictionary *codes = @{
    @"a":@0,@"s":@1,@"d":@2,@"f":@3,@"h":@4,@"g":@5,@"z":@6,@"x":@7,@"c":@8,@"v":@9,
    @"b":@11,@"q":@12,@"w":@13,@"e":@14,@"r":@15,@"y":@16,@"t":@17,@"1":@18,@"2":@19,
    @"3":@20,@"4":@21,@"6":@22,@"5":@23,@"=":@24,@"9":@25,@"7":@26,@"-":@27,@"8":@28,@"0":@29,
    @"]":@30,@"o":@31,@"u":@32,@"[":@33,@"i":@34,@"p":@35,@"l":@37,@"j":@38,@"'":@39,
    @"k":@40,@";":@41,@"\\":@42,@",":@43,@"/":@44,@"n":@45,@"m":@46,@".":@47,@"space":@49,@"`":@50,
    @"f1":@122,@"f2":@120,@"f3":@99,@"f4":@118,@"f5":@96,@"f6":@97,@"f7":@98,@"f8":@100,
    @"f9":@101,@"f10":@109,@"f11":@103,@"f12":@111,@"f13":@105,@"f14":@107,@"f15":@113,
    @"f16":@106,@"f17":@64,@"f18":@79,@"f19":@80,@"f20":@90
  };
  NSDictionary *modifiers = @{@"cmd":@(cmdKey),@"command":@(cmdKey),@"shift":@(shiftKey),
    @"alt":@(optionKey),@"option":@(optionKey),@"ctrl":@(controlKey),@"control":@(controlKey)};
  NSArray *parts = [text.lowercaseString componentsSeparatedByString:@"+"];
  NSNumber *key = codes[parts.lastObject];
  if (!key) return nil;
  UInt32 flags = 0;
  for (NSUInteger i=0; i+1<parts.count; i++) {
    UInt32 bit = [modifiers[parts[i]] unsignedIntValue];
    if (!bit || (flags & bit)) return nil;
    flags |= bit;
  }
  if (!(flags & (cmdKey | optionKey | controlKey)) && !([parts.lastObject hasPrefix:@"f"] && [parts.lastObject length] > 1)) return nil;
  return @(flags | key.unsignedIntValue);
}

static OSStatus HotKey(EventHandlerCallRef next, EventRef event, void *context) {
  EventHotKeyID key;
  if (GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof(key),NULL,&key) != noErr ||
      key.signature != 'Shtr' || !actions[@(key.id)]) return eventNotHandledErr;
  return ShatterCallback(^{
    InterruptToast();
    ShatterEmit(@"key",@{@"name":actions[@(key.id)],@"front":@YES});
  }) ? noErr : eventNotHandledErr;
}

static NSDictionary *SetKeys(NSDictionary *table, BOOL apply, ShatterError error) {
  if (![table isKindOfClass:NSDictionary.class]) {
    return ShatterFail(error, @"usage",@"Give keys as a table of names and shortcuts.");
  }
  NSMutableDictionary *desired = [NSMutableDictionary dictionary];
  for (NSString *name in [table.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
    NSString *label = table[name];
    if ([label isEqual:@""]) continue;
    NSNumber *value = Chord(label);
    if (!value || !name.length) {
      return ShatterFail(error, @"usage",[NSString stringWithFormat:@"Give %@ a shortcut like cmd+shift+2, or an empty string.",name]);
    }
    if (desired[value]) {
      NSString *why = [NSString stringWithFormat:@"%@ and %@ both use %@.",desired[value],name,label];
      return @{@"code":@"conflict",@"error":why,@"names":@[desired[value],name],@"key":label};
    }
    desired[value] = name;
  }
  if (!apply) return @{@"keys":table,@"changed":@NO,@"registered":@NO};
  if (!shatter_resident() || shatter_development()) {
    return ShatterFail(error, @"refused",@"Only the installed Shatter resident can register shortcuts.");
  }
  static EventHandlerRef handler;
  EventTypeSpec type = { kEventClassKeyboard, kEventHotKeyPressed };
  if (!handler && InstallApplicationEventHandler(HotKey,1,&type,NULL,&handler) != noErr) {
    return ShatterFail(error, @"failed",@"macOS could not listen for shortcuts.");
  }
  NSMutableDictionary *next = [NSMutableDictionary dictionary];
  for (NSNumber *value in desired) {
    if (bindings[value]) {
      next[value] = bindings[value];
      continue;
    }
    EventHotKeyRef ref = NULL;
    UInt32 chord = value.unsignedIntValue;
    EventHotKeyID key = {'Shtr',chord};
    OSStatus status = RegisterEventHotKey(chord & 255, chord & ~255u, key, GetApplicationEventTarget(), kEventHotKeyExclusive, &ref);
    if (status != noErr) {
      for (NSNumber *n in next) if (!bindings[n]) UnregisterEventHotKey([next[n] pointerValue]);
      NSString *name = desired[value];
      NSString *why = [NSString stringWithFormat:@"macOS could not register %@ for %@. Choose a free shortcut.",table[name],name];
      return @{@"code":@"conflict",@"error":why,@"names":@[name],@"key":table[name]};
    }
    next[value] = [NSValue valueWithPointer:ref];
  }
  for (NSNumber *n in bindings) if (!next[n]) UnregisterEventHotKey(bindings[n].pointerValue);
  BOOL changed = ![table isEqual:shortcuts];
  actions = desired;
  bindings = next;
  shortcuts = table;
  return @{@"changed":@(changed),@"keys":table,@"registered":@YES};
}

static BOOL SaveDeskPicture(NSString *path, NSSize size, void (^draw)(void), ShatterError error) {
  if (!path.length) {
    *error = ShatterRefusal(@"usage",@"Give a PNG output path.");
    return NO;
  }
  NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:size.width*2
    pixelsHigh:size.height*2 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
    bytesPerRow:0 bitsPerPixel:0];
  [NSGraphicsContext saveGraphicsState];
  CGContextRef ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap].CGContext;
  CGContextTranslateCTM(ctx,0,size.height*2);
  CGContextScaleCTM(ctx,2,-2);
  @try {
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:ctx flipped:YES];
    draw();
  } @finally { [NSGraphicsContext restoreGraphicsState]; }
  NSData *data = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
  return ShatterWriteNew(data, path, @"Give a new output path.", error);
}

@interface SHMenuTarget : NSObject <NSMenuDelegate>
@property NSTimer *clock;
- (void)choose:(NSMenuItem *)sender;
@end

static NSString *ShortcutLabel(NSString *chord) {
  if (!chord.length) return @"";
  UInt32 flags = Chord(chord).unsignedIntValue;
  NSMutableString *label = [NSMutableString string];
  if (flags & controlKey) [label appendString:@"⌃"];
  if (flags & optionKey) [label appendString:@"⌥"];
  if (flags & shiftKey) [label appendString:@"⇧"];
  if (flags & cmdKey) [label appendString:@"⌘"];
  [label appendString:[chord componentsSeparatedByString:@"+"].lastObject.uppercaseString];
  return label;
}

static void MenuTitle(NSMenuItem *row, NSString *title) {
  NSMutableCharacterSet *breaks = NSCharacterSet.newlineCharacterSet.mutableCopy;
  [breaks addCharactersInRange:NSMakeRange(0,32)];
  [breaks addCharactersInRange:NSMakeRange(0x7f,33)];
  [breaks addCharactersInRange:NSMakeRange(0x202a,5)];
  [breaks addCharactersInRange:NSMakeRange(0x2066,4)];
  NSString *line = [[title componentsSeparatedByCharactersInSet:breaks] componentsJoinedByString:@" "];
  NSDictionary *style = @{NSFontAttributeName:[NSFont menuFontOfSize:Roomy() ? 16 : 14]};
  NSString *visible = line;
  if ([line sizeWithAttributes:style].width > 380) {
    NSUInteger low = 0, high = line.length;
    visible = @"…";
    while (high-low > 1) {
      NSUInteger keep = (low+high)/2;
      NSRange cut = [line rangeOfComposedCharacterSequencesForRange:NSMakeRange(keep/2,line.length-keep)];
      NSString *shorter = [line stringByReplacingCharactersInRange:cut withString:@"…"];
      if ([shorter sizeWithAttributes:style].width <= 380) {
        low = keep;
        visible = shorter;
      } else high = keep;
    }
    row.toolTip = line;
  }
  row.title = visible;
  row.accessibilityLabel = line;
}

static void FillMenu(NSMenu *menu, NSArray *items, SHMenuTarget *target) {
  [menu removeAllItems];
  menu.font = Roomy() ? [NSFont menuFontOfSize:16] : nil;
  for (NSDictionary *item in items) {
    if (![item[@"name"] length]) {
      [menu addItem:NSMenuItem.separatorItem];
      continue;
    }
    NSMenuItem *row = [[NSMenuItem alloc] initWithTitle:@"" action:@selector(choose:) keyEquivalent:@""];
    row.target = target;
    row.representedObject = item;
    row.identifier = item[@"name"];
    MenuTitle(row,item[@"title"]);
    if ([item[@"disabled"] boolValue]) row.action = NULL;
    if (item[@"children"]) {
      row.submenu = [[NSMenu alloc] initWithTitle:item[@"title"]];
      FillMenu(row.submenu,item[@"children"],target);
    } else if ([row.identifier isEqual:@"record-audio"]) {
      row.submenu = [[NSMenu alloc] initWithTitle:item[@"title"]];
      row.submenu.delegate = target;
    }
    if ([item[@"key"] length]) {
      NSString *key = [[item[@"key"] lowercaseString] componentsSeparatedByString:@"+"].lastObject;
      UInt32 mods = Chord(item[@"key"]).unsignedIntValue;
      if (key.length == 1 || [key isEqual:@"space"]) {
        row.keyEquivalent = [key isEqual:@"space"] ? @" " : key;
        row.keyEquivalentModifierMask = ((mods & cmdKey) ? NSEventModifierFlagCommand : 0) |
          ((mods & shiftKey) ? NSEventModifierFlagShift : 0) | ((mods & optionKey) ? NSEventModifierFlagOption : 0) |
          ((mods & controlKey) ? NSEventModifierFlagControl : 0);
      }
    }
    [menu addItem:row];
  }
}

@implementation SHMenuTarget
- (void)menuNeedsUpdate:(NSMenu *)menu {
  if (menu.supermenu) {
    [menu removeAllItems];
    menu.font = Roomy() ? [NSFont menuFontOfSize:16] : nil;
    NSArray *hidden = deskOptions[@"tray_hidden"];
    NSDictionary *choices = ShatterRecordingInputs();
    NSMenuItem *system = [menu addItemWithTitle:@"System Audio" action:@selector(choose:) keyEquivalent:@""];
    system.target = self;
    system.representedObject = @{@"name":@"record-audio",@"system_audio":@YES};
    if ([hidden containsObject:@"record-system-audio"]) [menu removeItem:system];
    if (![choices[@"authorized"] boolValue]) {
      [menu addItemWithTitle:@"Microphone Access Required" action:nil keyEquivalent:@""];
      return;
    }
    for (NSDictionary *input in choices[@"inputs"]) {
      for (NSNumber *mix in @[@NO,@YES]) {
        NSString *name = [NSString stringWithFormat:@"record-%@-%@",mix.boolValue ? @"mix" : @"mic",input[@"id"]];
        if ([hidden containsObject:name]) continue;
        NSString *prefix = mix.boolValue ? @"System Audio + " : @"Microphone · ";
        NSMenuItem *row = [menu addItemWithTitle:@"" action:@selector(choose:) keyEquivalent:@""];
        MenuTitle(row,[prefix stringByAppendingString:input[@"name"]]);
        row.target = self;
        row.representedObject = @{@"name":@"record-audio",@"system_audio":mix,@"microphone_id":input[@"id"]};
      }
    }
    return;
  }
  FillMenu(menu,TrayItems(NO),self);
}
- (void)menuWillOpen:(NSMenu *)menu {
  if (menu.supermenu) return;
  [_clock invalidate];
  HoldPreview(YES);
  __weak NSMenu *tracked = menu;
  __weak SHMenuTarget *target = self;
  _clock = [NSTimer timerWithTimeInterval:.25 repeats:YES block:^(NSTimer *timer) {
    ShatterCallback(^{
      NSMenu *current = tracked;
      SHMenuTarget *owner = target;
      if (!current || !owner) { [timer invalidate]; return; }
      NSArray *latest = TrayItems(NO);
      NSArray *rows = current.itemArray;
      if (rows.count == latest.count) {
        BOOL same = YES;
        for (NSUInteger i = 0; i < rows.count; i++) {
          NSMenuItem *row = rows[i];
          NSDictionary *item = latest[i];
          if (row.separatorItem ? item.count != 0 : ![row.identifier isEqual:item[@"name"]]) {
            same = NO;
            break;
          }
        }
        if (same) {
          for (NSUInteger i = 0; i < rows.count; i++) {
            NSMenuItem *row = rows[i];
            NSDictionary *item = latest[i];
            if ([row.representedObject isEqual:item]) continue;
            if (item[@"children"]) FillMenu(row.submenu,item[@"children"],owner);
            if (!item[@"elapsed"]) {
              row.representedObject = item;
              MenuTitle(row,item[@"title"]);
              if (!row.submenu) row.action = [item[@"disabled"] boolValue] ? NULL : @selector(choose:);
              continue;
            }
            row.title = item[@"title"];
            row.accessibilityLabel = row.title;
            row.representedObject = item;
          }
          return;
        }
      }
      FillMenu(current,latest,owner);
    });
  }];
  [NSRunLoop.mainRunLoop addTimer:_clock forMode:NSEventTrackingRunLoopMode];
}
- (void)menuDidClose:(NSMenu *)menu {
  if (menu.supermenu) return;
  [_clock invalidate];
  _clock = nil;
  HoldPreview(NO);
}
- (void)choose:(NSMenuItem *)sender {
  if ([sender.identifier isEqual:@"quit"]) { [NSApp terminate:sender]; return; }
  NSDictionary *item = sender.representedObject;
  if ([item[@"panel"] isEqual:@"record"]) { ShatterPressRecording(item); return; }
  if ([item[@"panel"] isEqual:@"preview"]) { PressPreview(item); return; }
  if ([item[@"panel"] isEqual:@"pin"] && item[@"action"]) {
    ShatterEmit(@"pin.input",@{@"id":item[@"id"],@"action":item[@"action"],@"steps":item[@"steps"]});
    return;
  }
  NSMutableDictionary *event = [item mutableCopy];
  event[@"front"] = @YES;
  ShatterEmit(@"tray",event);
}
@end

static NSMenu *BuildMenu(void) {
  static SHMenuTarget *target;
  if (!target) target = [SHMenuTarget new];
  NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Shatter"];
  menu.delegate = target;
  return menu;
}

static NSDictionary *TrayState(void) {
  NSArray *items = TrayItems(NO);
  NSMutableArray *actions = [NSMutableArray array];
  for (NSDictionary *item in items) {
    if (!item[@"name"] || item[@"panel"] || [item[@"disabled"] boolValue]) continue;
    [actions addObject:item];
    if (item[@"children"]) [actions addObjectsFromArray:item[@"children"]];
  }
  NSMutableArray *choices = [NSMutableArray array];
  for (NSDictionary *item in menuItems) {
    if (!item[@"name"] || [item[@"required"] boolValue]) continue;
    [choices addObject:@{@"name":item[@"name"],@"title":item[@"title"]}];
    NSArray *children = item[@"displays"] ? DisplayMenu() : item[@"children"];
    if (item[@"displays"] && children.count < 2) continue;
    for (NSDictionary *child in children) {
      [choices addObject:@{@"name":child[@"name"],@"title":child[@"title"],@"child":@YES}];
    }
  }
  return @{@"visible":statusItem ? @YES : @NO,@"items":items,@"actions":actions,@"choices":choices,
    @"hidden":deskOptions[@"tray_hidden"] ?: @[],@"spacing":Roomy() ? @"roomy" : @"compact",
    @"quit_reason":ShatterQuitReason()};
}

static NSAppearance *DeskAppearance(void) {
  NSString *choice = deskOptions[@"appearance"];
  if ([choice isEqual:@"light"]) return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
  if ([choice isEqual:@"dark"]) return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
  return NSApp.effectiveAppearance ?: NSAppearance.currentDrawingAppearance;
}

static NSImage *TrayIcon(void) {
  NSImage *icon = [SHIcon(@"shatter",18,YES) copy];
  icon.template = YES;
  icon.accessibilityDescription = @"Shatter";
  return icon;
}

static ShatterOp const TrayShot = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *out = input[@"out"];
  NSString *name = [input[@"menu"] isKindOfClass:NSString.class] ? input[@"menu"] : @"";
  if ([name isEqual:@"icon"]) {
    NSImage *icon = TrayIcon();
    if (!icon) return ShatterFail(error,@"failed",@"The Shatter menu icon is missing.");
    if (!SaveDeskPicture(out,icon.size,^{
      [icon drawInRect:NSMakeRect(0,0,icon.size.width,icon.size.height) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    },error)) return nil;
    return @{@"path":out,@"menu":name,@"changed":@YES,@"template":@(icon.template)};
  }
  NSArray *items = TrayItems(name.length > 0);
  if (name.length) {
    NSArray *children = nil;
    NSString *menuKey = [name isEqual:@"tools"] ? @"tools-menu" : name;
    for (NSDictionary *item in items) if ([item[@"name"] isEqual:menuKey]) children = item[@"children"];
    if (!children) return ShatterFail(error,@"not-found",@"Choose a submenu from tray state.");
    items = children;
  }
  NSMenu *menu = BuildMenu();
  FillMenu(menu,items,nil);
  BOOL dark = [[DeskAppearance() bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
  CGFloat fontSize = Roomy() ? 16 : 14;
  CGFloat rowHeight = Roomy() ? 33 : 27;
  CGFloat height = 12, width = 244;
  NSDictionary *type = @{NSForegroundColorAttributeName:dark ? NSColor.whiteColor : NSColor.blackColor,
    NSFontAttributeName:[NSFont menuFontOfSize:fontSize]};
  NSDictionary *hint = @{NSForegroundColorAttributeName:[NSColor colorWithWhite:dark ? .65 : .37 alpha:1],
    NSFontAttributeName:[NSFont menuFontOfSize:fontSize-1]};
  for (NSMenuItem *row in menu.itemArray) {
    height += row.separatorItem ? 9 : rowHeight;
    NSString *label = row.submenu ? @"›" : ShortcutLabel(row.representedObject[@"key"]);
    width = MAX(width,ceil([row.title sizeWithAttributes:type].width+[label sizeWithAttributes:hint].width+50));
  }
  NSSize size = NSMakeSize(width,height);
  if (!SaveDeskPicture(out,size,^{
    [[NSColor colorWithWhite:dark ? .07 : .98 alpha:1] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(0,0,width,height) xRadius:8 yRadius:8] fill];
    [[NSColor colorWithWhite:dark ? 1 : 0 alpha:SHContrast() ? 1 : .3] setStroke];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(.5,.5,width-1,height-1) xRadius:8 yRadius:8] stroke];
    CGFloat y = 6;
    for (NSMenuItem *row in menu.itemArray) {
      if (row.separatorItem) {
        [[NSColor colorWithWhite:dark ? .22 : .85 alpha:1] setFill];
        NSRectFill(NSMakeRect(12,y+4,width-24,.5));
        y += 9;
        continue;
      }
      [row.title drawAtPoint:NSMakePoint(16,y+(rowHeight-[row.title sizeWithAttributes:type].height)/2) withAttributes:type];
      NSString *label = row.submenu ? @"›" : ShortcutLabel(row.representedObject[@"key"]);
      [label drawAtPoint:NSMakePoint(width-16-[label sizeWithAttributes:hint].width,y+(rowHeight-[label sizeWithAttributes:hint].height)/2) withAttributes:hint];
      y += rowHeight;
    }
  },error)) return nil;
  return @{@"path":out,@"items":items,@"menu":name,@"changed":@YES};
};

static NSArray<NSDictionary *> *ToastButtons(void) {
  return @[@{@"key":@"edit",@"title":@"Edit",@"symbol":@"edit"},
           @{@"key":@"copy",@"title":@"Copy",@"symbol":@"copy"},
           @{@"key":@"pin",@"title":@"Pin",@"symbol":@"pin"},
           @{@"key":@"close",@"title":@"Close",@"symbol":@"xmark"}];
}

static CGFloat ToastScale(void) {
  NSString *choice = deskOptions[@"toast_size"];
  return [choice isEqual:@"small"] ? .8 : [choice isEqual:@"large"] ? 1.4 : 1.;
}

static NSSize ToastSize(NSImage *image) {
  NSSize size = SHToastSize(image.size);
  CGFloat scale = ToastScale();
  return NSMakeSize(round(size.width*scale),round(size.height*scale));
}

static NSRect ToastLocation(NSRect screen, NSSize size, NSString *corner) {
  return NSMakeRect([corner hasSuffix:@"left"] ? NSMinX(screen)+18 : NSMaxX(screen)-size.width-18,
    [corner hasPrefix:@"top"] ? NSMaxY(screen)-size.height-18 : NSMinY(screen)+18,size.width,size.height);
}

static NSScreen *ToastDisplay(NSRect source, NSNumber *captured) {
  NSScreen *main = NSScreen.screens.firstObject;
  NSString *choice = deskOptions[@"toast_display"];
  if ([choice isEqual:@"main"]) return main;
  uint32_t display = (uint32_t)choice.longLongValue;
  if (display || (NSIsEmptyRect(source) && ![choice isEqual:@"pointer"] && captured.unsignedIntValue)) {
    for (NSScreen *screen in NSScreen.screens) {
      if ([screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue] == (display ?: captured.unsignedIntValue)) return screen;
    }
    return main;
  }
  NSPoint pointer = NSEvent.mouseLocation;
  NSPoint point = [choice isEqual:@"pointer"] || NSIsEmptyRect(source) ? pointer : NSMakePoint(NSMidX(source),NSMidY(source));
  for (NSScreen *screen in NSScreen.screens) if (NSPointInRect(point,screen.frame)) return screen;
  if (![choice isEqual:@"pointer"] && !NSIsEmptyRect(source)) {
    NSScreen *best = main;
    CGFloat area = 0;
    for (NSScreen *screen in NSScreen.screens) {
      NSRect part = NSIntersectionRect(source,screen.frame);
      CGFloat covered = part.size.width*part.size.height;
      if (covered > area) { best = screen; area = covered; }
    }
    return best;
  }
  return main;
}

static NSString *ToastClick(NSDictionary *clicks, NSString *button) {
  return clicks[button] ?: ([button isEqual:@"left"] ? @"open" : @"none");
}

@interface SHToastView : NSView <NSDraggingSource>
@property NSImage *image;
@property NSURL *file;
@property NSString *captureID;
@property(copy) NSDictionary *sourceGuard;
@property BOOL dragging;
@property BOOL draggedPress;
@property NSString *dropToken;
@property NSArray *dropRevision;
@property NSEvent *dropEvent;
@property NSFileHandle *dropCancel;
- (void)cancelDrop;
@property BOOL failure;
@property BOOL failedCopy;
@property(nonatomic) BOOL retrying;
@property BOOL unconfirmed;
@property NSNumber *duration;
@property BOOL hovered;
@property BOOL mirrorButtons;
@property NSArray<NSButton *> *buttons;
@property NSString *token;
@property BOOL ephemeral;
@property CGFloat controlScale;
@property NSDictionary *options;
@property NSRect displayFrame;
@property NSRect target;
@property NSNumber *displayID;
- (NSString *)click:(NSString *)button;
- (void)expireLater;
- (NSArray<NSDictionary *> *)controls;
- (NSDictionary *)details:(BOOL)hover;
@end

static NSArray *DropRevision(SHToastView *view) {
  if (!view.captureID.length) return @[];
  NSString *dir = view.file.path.stringByDeletingLastPathComponent;
  struct stat info;
  if (lstat(dir.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode)) return nil;
  NSNumber *directory = @(info.st_ino);
  if (lstat([dir stringByAppendingPathComponent:@"edit.json"].fileSystemRepresentation, &info)) {
    if (errno != ENOENT || !lstat([dir stringByAppendingPathComponent:@"edit-history.json"].fileSystemRepresentation, &info) || errno != ENOENT) return nil;
    return @[directory];
  }
  if (!S_ISREG(info.st_mode)) return nil;
  return @[directory, @(info.st_ino), @(info.st_ctimespec.tv_sec), @(info.st_ctimespec.tv_nsec)];
}

static atomic_bool dropWaiting;
static NSFileHandle *dropReader;
static SHToastView *preview;
static NSTimer *expiry;
static BOOL menuTracking;

static void CancelExpiry(void) {
  [expiry invalidate];
  expiry = nil;
}

static void InterruptToast(void) {
  [preview cancelDrop];
  CancelExpiry();
  SHInterrupt();
  incoming = nil;
  [toast orderOut:nil];
  toast = nil;
  preview = nil;
}

static BOOL CloseToast(void) {
  if (!preview && !toast) return NO;
  [preview cancelDrop];
  CancelExpiry();
  SHInterrupt();
  incoming = nil;
  NSUInteger fade = [preview.options[@"toast_fade_ms"] unsignedIntegerValue];
  NSPanel *panel = toast;
  if (!preview || fade == 100) SHDismiss(panel);
  else if (!fade || SHReduceMotion()) [panel orderOut:nil];
  else if (panel) {
    panel.ignoresMouseEvents = YES;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
      context.duration = fade/1000.;
      panel.animator.alphaValue = 0;
    } completionHandler:^{ [panel orderOut:nil]; }];
  }
  toast = nil;
  preview = nil;
  return YES;
}

static NSImage *ToastIcon(NSDictionary *control, CGFloat scale) {
  return SHIcon(control[@"symbol"],round(18*scale),NO) ?: SHSymbol(control[@"symbol"],13*scale,NSColor.whiteColor);
}

@implementation SHToastView
- (void)dealloc {
  if (_ephemeral) [NSFileManager.defaultManager removeItemAtURL:_file error:nil];
}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (NSRect)panelFrame:(BOOL)hover {
  NSRect frame = NSIsEmptyRect(_target) ? self.bounds : _target;
  if (hover && !_failure && !_duration && [self controls].count) {
    CGFloat extra = ceil(28*_controlScale)+4;
    if ([_options[@"toast_corner"] hasPrefix:@"top"]) frame.origin.y -= extra;
    frame.size.height += extra;
  }
  return frame;
}
- (NSRect)pictureFrame {
  NSRect frame = [self panelFrame:NO];
  CGFloat offset = NSHeight([self panelFrame:_hovered || _mirrorButtons])-NSHeight(frame);
  frame.origin = NSMakePoint(0,[_options[@"toast_corner"] hasPrefix:@"top"] ? 0 : offset);
  return NSInsetRect(frame,4,4);
}
- (NSRect)strip {
  CGFloat wide = [self controls].count*32*_controlScale;
  CGFloat high = 28*_controlScale;
  CGFloat y = [_options[@"toast_corner"] hasPrefix:@"top"] ? NSHeight([self panelFrame:NO]) : 4;
  return NSMakeRect(floor((self.bounds.size.width-wide)/2),y,wide,high);
}
- (NSArray<NSDictionary *> *)controls {
  if (_failedCopy) return @[@{@"key":@"copy",@"title":@"Copy"}];
  if (_failure) return @[@{@"key":@"open-capture",@"title":@"Open Capture"}];
  if (_duration) return @[@{@"key":@"play",@"title":@"Play Video",@"symbol":@"play"},
                          @{@"key":@"close",@"title":@"Close",@"symbol":@"xmark"}];
  NSArray *all = ToastButtons();
  NSArray *selected = _options[@"toast_buttons"];
  if (!selected) return all;
  NSMutableArray *buttons = [NSMutableArray array];
  for (NSString *key in selected) {
    for (NSDictionary *button in all) if ([button[@"key"] isEqual:key]) [buttons addObject:button];
  }
  return buttons;
}
- (NSString *)click:(NSString *)button {
  return _failure ? @"none" : ToastClick(_options[@"toast_clicks"],button);
}
- (NSDictionary *)details:(BOOL)hover {
  NSMutableDictionary *details = [@{@"kind":_failedCopy ? @"failed-copy" : _failure ? @"failed-save" : _duration ? @"video" : @"picture",
    @"buttons":[self controls],@"id":_captureID ?: @"",@"file":_file.path ?: @"",@"session":_token ?: @""} mutableCopy];
  if (_duration) {
    details[@"duration"] = _duration;
    details[@"elapsed"] = ShatterElapsed(_duration.unsignedIntegerValue);
  }
  NSMutableDictionary *clicks = [NSMutableDictionary dictionary];
  for (NSString *button in @[@"left",@"right",@"middle",@"back",@"forward"]) clicks[button] = [self click:button];
  details[@"clicks"] = clicks;
  details[@"corner"] = _options[@"toast_corner"] ?: @"bottom-right";
  details[@"display_preference"] = _options[@"toast_display"] ?: @"capture";
  details[@"display"] = _displayID ?: @0;
  details[@"size"] = _options[@"toast_size"] ?: @"standard";
  details[@"seconds"] = _options[@"toast_seconds"] ?: @4;
  details[@"fade_ms"] = _options[@"toast_fade_ms"] ?: @100;
  NSRect panel = [self panelFrame:hover];
  if (_failedCopy) details[@"retrying"] = @(_retrying);
  details[@"rect"] = @{@"x":@(NSMinX(panel)-NSMinX(_displayFrame)),@"y":@(NSMaxY(_displayFrame)-NSMaxY(panel)),
    @"w":@(NSWidth(panel)),@"h":@(NSHeight(panel))};
  if (_failure) details[@"message"] = _unconfirmed ? @"Copy unconfirmed" : _failedCopy ? @"Not copied" : @"Couldn’t save capture.";
  else details[@"drag"] = @"copy";
  return details;
}
- (NSRect)boundsForControl:(NSString *)key index:(NSUInteger)index {
  NSRect frame = self.bounds;
  if (_failure) return NSMakeRect(NSMaxX(frame)-(_failedCopy ? 74 : 106),9,_failedCopy ? 65 : 97,28);
  if (_duration) {
    if ([key isEqual:@"play"]) return NSMakeRect(NSMidX(frame)-19,NSMidY(frame)-19,38,38);
    return NSMakeRect(NSMaxX(frame)-29,7,22,22);
  }
  NSRect strip = [self strip];
  return NSMakeRect(NSMinX(strip)+32*_controlScale*index,NSMinY(strip),32*_controlScale,28*_controlScale);
}
- (void)loadButtons {
  NSMutableArray *buttons = [NSMutableArray array];
  for (NSDictionary *control in [self controls]) {
    NSButton *button = [[SHPlateButton alloc] initWithFrame:[self boundsForControl:control[@"key"] index:buttons.count]];
    button.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    if (!_failure && !_duration) button.image = ToastIcon(control,_controlScale);
    else button.title = @"";
    button.imagePosition = NSImageOnly;
    button.target = self;
    button.action = @selector(choose:);
    button.bordered = NO;
    button.contentTintColor = NSColor.whiteColor;
    button.identifier = control[@"key"];
    button.toolTip = control[@"title"];
    button.accessibilityIdentifier = control[@"key"];
    button.accessibilityLabel = control[@"title"];
    button.wantsLayer = YES;
    button.hidden = !_failure && ![control[@"key"] isEqual:@"play"];
    [self addSubview:button];
    [buttons addObject:button];
  }
  self.buttons = buttons;
  [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
    options:NSTrackingMouseEnteredAndExited | NSTrackingInVisibleRect | NSTrackingActiveAlways owner:self userInfo:nil]];
}
- (void)expireLater {
  if (self != preview || !toast) return;
  CancelExpiry();
  NSUInteger seconds = [_options[@"toast_seconds"] unsignedIntegerValue];
  if (!_options[@"toast_seconds"]) seconds = 4;
  if (menuTracking || !seconds || self.hovered || self.dragging || self.retrying) return;
  expiry = [NSTimer scheduledTimerWithTimeInterval:(_failure && seconds == 4 ? 8 : seconds) repeats:NO block:^(NSTimer *timer) {
    ShatterCallback(^{ if (timer == expiry) CloseToast(); });
  }];
}
- (void)hover:(BOOL)on {
  if (self.hovered == on) return;
  if (on && self == preview) CancelExpiry();
  self.hovered = on;
  if (self == preview && toast) [toast setFrame:[self panelFrame:on] display:NO];
  for (NSButton *button in self.buttons) {
    BOOL pinned = _failure || [button.identifier isEqual:@"play"];
    button.hidden = !(on || pinned);
    if (on && !pinned) SHAnimate(button,SHHidden,SHRest);
  }
  self.needsDisplay = YES;
  if (!on) [self expireLater];
}
- (void)mouseEntered:(NSEvent *)event { [self hover:YES]; }
- (void)mouseExited:(NSEvent *)event { [self hover:NO]; }
- (void)setRetrying:(BOOL)retrying {
  _retrying = retrying;
  self.buttons.firstObject.enabled = !retrying;
  self.needsDisplay = YES;
}
- (void)performAction:(NSString *)name {
  if (self != preview || [name isEqual:@"none"]) return;
  if ([name isEqual:@"close"]) {
    CloseToast();
    return;
  }
  if (_failedCopy && [name isEqual:@"copy"]) {
    self.retrying = YES;
    CancelExpiry();
  }
  ShatterEmit(@"toast",@{@"name":name,@"id":_captureID,@"path":_file.path ?: @"",@"front":@YES,@"session":_token,
    @"kind":_failedCopy ? @"failed-copy" : _duration ? @"video" : @"picture"});
}
- (void)choose:(NSButton *)button { [self performAction:button.identifier]; }
- (void)drawRect:(NSRect)dirty {
  NSRect frame = (NSRect){NSZeroPoint,[self panelFrame:_hovered || _mirrorButtons].size};
  [[NSColor colorWithWhite:0.045 alpha:1] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:8 yRadius:8] fill];
  [[NSColor colorWithWhite:1 alpha:SHContrast() ? 1 : .3] setStroke];
  [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame,.5,.5) xRadius:8 yRadius:8] stroke];
  if (_failure) {
    NSRect action = [self boundsForControl:[self controls].firstObject[@"key"] index:0];
    [[NSColor colorWithWhite:.17 alpha:1] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:action xRadius:4 yRadius:4] fill];
    NSDictionary *text = @{NSForegroundColorAttributeName:NSColor.whiteColor,
      NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium]};
    NSString *title = _retrying ? @"Copying" : [self controls].firstObject[@"title"];
    [title drawAtPoint:NSMakePoint(NSMidX(action)-[title sizeWithAttributes:text].width/2,NSMinY(action)+6) withAttributes:text];
    NSDictionary *danger = @{NSForegroundColorAttributeName:[NSColor colorWithSRGBRed:1 green:.58 blue:.54 alpha:1],
      NSFontAttributeName:[NSFont systemFontOfSize:13 weight:NSFontWeightMedium]};
    [(_unconfirmed ? @"Copy unconfirmed" : _failedCopy ? @"Not copied" : @"Couldn’t save capture.") drawAtPoint:NSMakePoint(12,15) withAttributes:danger];
    return;
  }
  [NSGraphicsContext saveGraphicsState];
  NSRect image = SHFit(_image.size,[self pictureFrame]);
  [[NSBezierPath bezierPathWithRoundedRect:image xRadius:4 yRadius:4] addClip];
  [[NSColor colorWithWhite:.16 alpha:1] setFill];
  NSRectFill(image);
  [_image drawInRect:image fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1
      respectFlipped:YES hints:@{NSImageHintInterpolation:@(NSImageInterpolationHigh)}];
  [NSGraphicsContext restoreGraphicsState];
  if (_duration) {
    NSString *length = ShatterElapsed(_duration.unsignedIntegerValue);
    NSDictionary *type = @{NSForegroundColorAttributeName:NSColor.whiteColor,
      NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium]};
    NSRect duration = NSMakeRect(8,NSMaxY(frame)-27,ceil([length sizeWithAttributes:type].width)+12,19);
    [[NSColor colorWithWhite:.06 alpha:.96] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:duration xRadius:4 yRadius:4] fill];
    [length drawAtPoint:NSMakePoint(NSMinX(duration)+6,NSMinY(duration)+3) withAttributes:type];
    for (NSDictionary *control in [self controls]) {
      BOOL play = [control[@"key"] isEqual:@"play"];
      if (!play && !self.hovered && !self.mirrorButtons) continue;
      NSRect button = [self boundsForControl:control[@"key"] index:0];
      [[NSColor colorWithWhite:.06 alpha:.96] setFill];
      [[NSBezierPath bezierPathWithOvalInRect:button] fill];
      NSImage *icon = ToastIcon(control,_controlScale);
      [icon drawInRect:NSMakeRect(NSMidX(button)-icon.size.width/2,NSMidY(button)-icon.size.height/2,icon.size.width,icon.size.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    }
    return;
  }
  if ((!self.hovered && !self.mirrorButtons) || ![self controls].count) return;
  NSRect strip = [self strip];
  if (self.mirrorButtons) {
    NSUInteger i = 0;
    for (NSDictionary *control in [self controls]) {
      NSImage *icon = ToastIcon(control,_controlScale);
      CGFloat x = NSMinX(strip)+(32*i+16)*_controlScale-icon.size.width/2;
      i++;
      [icon drawInRect:NSMakeRect(x,NSMidY(strip)-icon.size.height/2,icon.size.width,icon.size.height)
        fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    }
  }
}
- (void)mouseDown:(NSEvent *)e {
  [self cancelDrop];
  _dragging = NO;
  _draggedPress = NO;
  SHAnimate(self,SHRest,SHPressed);
}
- (void)cancelDrop {
  if (!_dropToken) return;
  _dropToken = nil;
  _dropRevision = nil;
  [_dropCancel closeAndReturnError:nil];
  _dropCancel = nil;
  _dropEvent = nil;
  atomic_store(&dropWaiting, false);
}
- (void)mouseDragged:(NSEvent *)e {
  if (!_file || self != preview || (_draggedPress && !_dragging)) return;
  if (_dragging) {
    if (_dropToken) _dropEvent = e;
    return;
  }
  _draggedPress = YES;
  _dragging = YES;
  CancelExpiry();
  SHAnimate(self,SHPressed,SHDragged);
  _dropEvent = e;
  _dropRevision = DropRevision(self);
  _dropToken = NSUUID.UUID.UUIDString;
  atomic_store(&dropWaiting, true);
  ShatterEmit(@"toast.drag", @{@"token":_dropToken});
}
- (void)finishDrop:(NSString *)path {
  NSEvent *event = [_dropRevision isEqual:DropRevision(self)] ? _dropEvent : nil;
  [self cancelDrop];
  if (!path.length || !event || !(NSEvent.pressedMouseButtons & 1)) {
    _dragging = NO;
    SHAnimate(self,SHDragged,SHRest);
    [self expireLater];
    return;
  }
  NSString *url = [NSURL fileURLWithPath:path isDirectory:NO].absoluteString;
  NSPasteboardItem *item = [NSPasteboardItem new];
  [item setString:url forType:NSPasteboardTypeFileURL];
  [item setString:url forType:NSPasteboardTypeURL];
  NSDraggingItem *drag = [[NSDraggingItem alloc] initWithPasteboardWriter:item];
  [drag setDraggingFrame:SHFit(_image.size,[self pictureFrame]) contents:_image];
  [self beginDraggingSessionWithItems:@[drag] event:event source:self];
}
- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
  return NSDragOperationCopy;
}
- (void)draggingSession:(NSDraggingSession *)session endedAtPoint:(NSPoint)point operation:(NSDragOperation)op {
  ShatterCallback(^{
    self->_dragging = NO;
    if (preview == self && op != NSDragOperationNone) CloseToast();
    else { SHAnimate(self,SHDragged,SHRest); [self expireLater]; }
  });
}
- (void)mouseUp:(NSEvent *)e {
  if (_dropToken) [self finishDrop:nil];
  if (_draggedPress) return;
  SHAnimate(self,SHPressed,SHRest);
  [self performAction:[self click:@"left"]];
}
- (void)rightMouseDown:(NSEvent *)event {}
- (void)otherMouseDown:(NSEvent *)event {}
- (void)rightMouseUp:(NSEvent *)event { [self performAction:[self click:@"right"]]; }
- (void)otherMouseUp:(NSEvent *)event {
  NSArray *buttons = @[@"middle",@"back",@"forward"];
  if (event.buttonNumber >= 2 && event.buttonNumber <= 4) {
    [self performAction:[self click:buttons[event.buttonNumber-2]]];
  }
}
@end

static void HoldPreview(BOOL hold) {
  menuTracking = hold;
  if (!toast.visible || !preview) return;
  if (hold) CancelExpiry();
  else [preview expireLater];
}

static void PreviewMenu(NSMutableArray *items, BOOL includeHidden) {
  if (!preview || (!toast.visible && !includeHidden)) return;
  NSMutableArray *rows = [NSMutableArray array];
  for (NSButton *button in preview.buttons) {
    if (!button.enabled) continue;
    [rows addObject:@{@"name":[@"preview-" stringByAppendingString:button.identifier],@"title":button.accessibilityLabel,
                      @"action":button.identifier,@"panel":@"preview",@"session":preview.token}];
  }
  if (rows.count) [items addObject:@{@"name":@"preview-controls",@"title":@"Capture Preview",@"panel":@"preview",@"children":rows}];
}

static void PressPreview(NSDictionary *item) {
  if (!toast.visible || ![preview.token isEqual:item[@"session"]]) return;
  for (NSButton *button in preview.buttons) {
    if (button.enabled && [button.identifier isEqual:item[@"action"]]) {
      [preview performAction:button.identifier];
      return;
    }
  }
}

static NSDictionary *ToastState(void) {
  NSMutableDictionary *state = [[preview details:preview.hovered] mutableCopy] ?: [@{@"id":@"",@"file":@"",@"session":@"",@"buttons":ToastButtons()} mutableCopy];
  [state addEntriesFromDictionary:@{@"open":(preview ? @YES : @NO),@"visible":@(toast.visible),@"hover":@(preview.hovered)}];
  return state;
}

static BOOL ToastShot(SHToastView *view, NSString *out, BOOL hover, BOOL layout, ShatterError error) {
  view.mirrorButtons = hover;
  NSSize panel = [view panelFrame:hover].size;
  NSSize size = layout ? NSMakeSize(640,400) : panel;
  NSString *corner = view.options[@"toast_corner"] ?: @"bottom-right";
  BOOL written = SaveDeskPicture(out,size,^{
    if (layout) {
      BOOL dark = [[DeskAppearance() bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
      [[NSColor colorWithWhite:dark ? .13 : .91 alpha:1] setFill];
      NSRectFill(NSMakeRect(0,0,size.width,size.height));
      NSRect frame = ToastLocation(NSMakeRect(0,0,size.width,size.height),panel,corner);
      NSAffineTransform *offset = [NSAffineTransform transform];
      [offset translateXBy:frame.origin.x yBy:size.height-NSMaxY(frame)];
      [offset concat];
    }
    [view drawRect:view.bounds];
  },error);
  view.mirrorButtons = NO;
  return written;
}

@interface SHToastPanel : NSPanel
@end

@implementation SHToastPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

static NSPanel *ToastPanel(SHToastView *view, NSRect target) {
  NSPanel *panel = [[SHToastPanel alloc] initWithContentRect:target styleMask:NSWindowStyleMaskBorderless |
    NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
  panel.level = NSPopUpMenuWindowLevel;
  panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
  panel.animationBehavior = NSWindowAnimationBehaviorNone;
  panel.opaque = NO;
  panel.backgroundColor = NSColor.clearColor;
  panel.hasShadow = YES;
  panel.allowsToolTipsWhenApplicationIsInactive = YES;
  panel.hidesOnDeactivate = NO;
  panel.contentView = view;
  view.wantsLayer = YES;
  return panel;
}

void SHBeginToast(NSImage *image, NSRect source, NSString *session) {
  InterruptToast();
  NSString *corner = deskOptions[@"toast_corner"] ?: @"bottom-right";
  NSRect target = ToastLocation(ToastDisplay(source,nil).visibleFrame,ToastSize(image),corner);
  SHToastView *view = [[SHToastView alloc] initWithFrame:(NSRect){NSZeroPoint,target.size}];
  view.image = image;
  NSPanel *panel = ToastPanel(view,target);
  incoming = session;
  toast = panel;
  panel.ignoresMouseEvents = YES;
  SHFly(image,source,target,NO,^{ if (toast == panel) [panel orderFrontRegardless]; });
  NSUInteger seconds = [deskOptions[@"toast_seconds"] unsignedIntegerValue];
  expiry = [NSTimer scheduledTimerWithTimeInterval:MAX(4,seconds) repeats:NO block:^(NSTimer *timer) {
    ShatterCallback(^{ if (timer == expiry && [session isEqual:incoming]) InterruptToast(); });
  }];
}

static ShatterOp const ShowToast = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"];
  NSString *poster = [input[@"poster"] isKindOfClass:NSString.class] ? input[@"poster"] : nil;
  BOOL failedCopy = [input[@"failed_copy"] isEqual:@YES];
  BOOL failure = failedCopy || [input[@"failed_save"] isEqual:@YES];
  NSImage *image = nil;
  if (poster) {
    NSData *data = [NSData dataWithContentsOfFile:poster];
    if (data) image = [[NSImage alloc] initWithData:data];
  } else if (path.length) image = [[NSImage alloc] initWithContentsOfFile:path];
  if (!failure && (!image || image.size.width <= 0 || image.size.height <= 0))
    return ShatterFail(error,@"not-found",@"Give the path of a readable picture or video.");
  NSSize size = failure ? NSMakeSize(failedCopy ? ([input[@"unconfirmed"] boolValue] ? 222 : 174) : 272,46) : ToastSize(image);
  SHToastView *view = [[SHToastView alloc] initWithFrame:NSMakeRect(0,0,size.width,size.height)];
  view.image = image;
  view.options = deskOptions;
  view.controlScale = ToastScale();
  view.failure = failure;
  view.failedCopy = failedCopy;
  view.unconfirmed = failedCopy && [input[@"unconfirmed"] isEqual:@YES];
  if (poster && [input[@"duration"] isKindOfClass:NSNumber.class]) view.duration = input[@"duration"];
  view.captureID = input[@"id"] ?: @"";
  view.sourceGuard = input[@"source_guard"];
  if (!failure) view.file = [NSURL fileURLWithPath:path];
  NSString *home = NSProcessInfo.processInfo.environment[@"SHATTER_HOME"];
  view.ephemeral = [input[@"ephemeral"] isEqual:@YES] && home.length &&
    [path.stringByDeletingLastPathComponent isEqual:[home stringByAppendingPathComponent:@"run/inbox"]] &&
    [path.lastPathComponent hasPrefix:@"transfer-toast-"];
  view.token = NSUUID.UUID.UUIDString;
  view.accessibilityElement = YES;
  view.accessibilityRole = NSAccessibilityGroupRole;
  NSString *title = view.captureID.length ? view.captureID : path.lastPathComponent;
  if ([title hasPrefix:@"transfer-"]) title = @"";
  NSString *kind = failure ? (failedCopy ? (view.unconfirmed ? @"Copy unconfirmed" : @"Not copied") : @"Couldn’t save capture") :
    (view.duration ? @"Video preview" : @"Capture preview");
  view.accessibilityLabel = title.length ? [NSString stringWithFormat:@"%@ · %@",kind,title] : kind;
  [view loadButtons];
  BOOL visible = [input[@"front"] isEqual:@YES];
  NSDictionary *from = [input[@"from"] isKindOfClass:NSDictionary.class] ? input[@"from"] : nil;
  for (NSString *key in @[@"x",@"y",@"w",@"h"]) {
    if (![from[key] isKindOfClass:NSNumber.class] || fabs([from[key] doubleValue]) > 65536) from = nil;
  }
  NSRect start = ShatterRect(from);
  if (from) start.origin.y = NSMaxY(NSScreen.screens.firstObject.frame)-NSMaxY(start);
  NSNumber *captured = [input[@"capture_display"] isKindOfClass:NSNumber.class] ? input[@"capture_display"] : nil;
  NSScreen *display = ToastDisplay(start,captured);
  view.displayFrame = display.visibleFrame;
  view.displayID = display.deviceDescription[@"NSScreenNumber"];
  view.target = ToastLocation(view.displayFrame,size,deskOptions[@"toast_corner"] ?: @"bottom-right");
  NSString *out = [input[@"out"] isKindOfClass:NSString.class] ? input[@"out"] : nil;
  if (out.length && !ToastShot(view,out,[input[@"hover"] boolValue],[input[@"layout"] boolValue],error)) return nil;
  int publication __attribute__((cleanup(ShatterEndCapturePublication))) = -1;
  if (!ShatterBeginCapturePublication(view.sourceGuard, &publication, NO, error)) return nil;
  BOOL animated = visible && !SHReduceMotion();
  NSString *session = input[@"lift"];
  if (visible && session.length) {
    if (![session isEqual:incoming] || !toast) return @{@"changed":@NO,@"interrupted":@YES};
    incoming = nil;
    preview = view;
    view.target = toast.frame;
    toast.contentView = view;
    view.wantsLayer = YES;
    toast.ignoresMouseEvents = NO;
    [view expireLater];
  } else if (visible || !out.length) {
    InterruptToast();
    preview = view;
    if (visible) {
      NSRect target = view.target;
      NSPanel *panel = ToastPanel(view,target);
      toast = panel;
      if (image && !NSIsEmptyRect(start)) {
        __block BOOL starting = YES;
        SHFly(image,start,target,NO,^{
          if (toast != panel) return;
          if (starting) { [panel orderFrontRegardless]; return; }
          int lock __attribute__((cleanup(ShatterEndCapturePublication))) = -1;
          NSError *failure = nil;
          if (!ShatterBeginCapturePublication(view.sourceGuard, &lock, NO, &failure)) { InterruptToast(); return; }
          [panel orderFrontRegardless];
        });
        starting = NO;
      }
      else {
        SHAnimate(view,SHEnter,SHRest);
        [panel orderFrontRegardless];
      }
      [view expireLater];
    }
  }
  NSMutableDictionary *result = [[view details:out.length && [input[@"hover"] boolValue]] mutableCopy];
  result[@"label"] = view.accessibilityLabel;
  if (visible && preview == view) {
    NSAccessibilityPostNotificationWithUserInfo(NSApp,NSAccessibilityAnnouncementRequestedNotification,
      @{NSAccessibilityAnnouncementKey:view.accessibilityLabel,NSAccessibilityPriorityKey:@(failure ? NSAccessibilityPriorityHigh : NSAccessibilityPriorityMedium)});
  }
  [result addEntriesFromDictionary:@{@"changed":@YES,@"open":(preview == view ? @YES : @NO),@"visible":@(visible),@"animated":@(animated),@"path":out ?: @""}];
  return result;
};

void ShatterOpenDesk(void) {
  [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
    ShatterCallback(^{
      if (incoming) { InterruptToast(); return; }
      if (!preview) return;
      NSScreen *display = NSScreen.screens.firstObject;
      for (NSScreen *screen in NSScreen.screens) {
        if ([screen.deviceDescription[@"NSScreenNumber"] isEqual:preview.displayID]) { display = screen; break; }
      }
      if (!display) { InterruptToast(); return; }
      preview.displayFrame = display.visibleFrame;
      preview.displayID = display.deviceDescription[@"NSScreenNumber"];
      preview.target = ToastLocation(preview.displayFrame,preview.target.size,preview.options[@"toast_corner"] ?: @"bottom-right");
      [toast setFrame:[preview panelFrame:preview.hovered] display:YES];
    });
  }];
  [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidFinishLaunchingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
    ShatterCallback(^{ ShatterEmit(@"desk.ready",@{}); });
  }];
  ShatterRegisterMain(@"keys.check", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return SetKeys(input[@"keys"],NO,error);
  });
  ShatterRegisterMain(@"keys.set", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return SetKeys(input[@"keys"],YES,error);
  });
  ShatterRegisterMain(@"keys.list", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"keys":shortcuts ?: @{},@"registered":@(bindings.count)};
  });
  ShatterRegisterMain(@"tray.set", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSArray *items = input[@"items"];
    if (![items isKindOfClass:NSArray.class]) return ShatterFail(error, @"usage",@"Give an array of menu items.");
    BOOL visible = [input[@"visible"] boolValue];
    NSDictionary *options = [input[@"options"] isKindOfClass:NSDictionary.class] ? input[@"options"] : @{};
    BOOL changed = visible != (statusItem != nil) || ![items isEqual:menuItems] || ![options isEqual:deskOptions];
    menuItems = items;
    deskOptions = options;
    if (visible && !statusItem) {
      statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
      statusItem.button.image = TrayIcon();
      statusItem.button.accessibilityLabel = @"Shatter";
      statusItem.button.accessibilityIdentifier = @"tray";
      ShatterSystemTray(statusItem.button);
    }
    if (!visible && statusItem) {
      ShatterSystemTray(nil);
      [NSStatusBar.systemStatusBar removeStatusItem:statusItem];
      statusItem = nil;
    }
    if (visible && changed) { NSApp.appearance = [options[@"appearance"] isEqual:@"system"] ? nil : DeskAppearance(); statusItem.menu = BuildMenu(); }
    return @{@"changed":@(changed),@"visible":@(visible),@"items":items};
  });
  ShatterRegisterMain(@"tray.state", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return TrayState();
  });
  ShatterRegisterMain(@"tray.shot", TrayShot);
  ShatterRegisterMain(@"desk.press", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *event = input[@"kind"];
    if (![@[@"key",@"tray",@"toast"] containsObject:event]) {
      return ShatterFail(error, @"usage",@"Choose a key, menu item or toast.");
    }
    if ([event isEqual:@"tray"] && [input[@"name"] isEqual:@"quit"]) {
      ShatterAfter(DISPATCH_TIME_NOW, ^{ [NSApp terminate:nil]; });
      return @{@"queued":@YES,@"changed":@YES,@"event":event,@"name":@"quit"};
    }
    if ([event isEqual:@"key"] && [input[@"front"] isEqual:@YES]) InterruptToast();
    if ([event isEqual:@"key"] && [input[@"measure"] isEqual:@YES] && ![input[@"front"] boolValue]) {
      NSMutableDictionary *timed = [input mutableCopy];
      timed[@"event_time"] = @(NSProcessInfo.processInfo.systemUptime);
      ShatterEmit(event,timed);
    } else ShatterEmit(event,input);
    return @{@"queued":@YES,@"changed":@YES,@"event":event,@"name":input[@"name"] ?: @""};
  });
  ShatterRegister(@"toast.waiting", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"waiting":@(atomic_load(&dropWaiting))};
  });
  ShatterRegisterMain(@"toast.claim", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![preview.dropToken isEqual:input[@"token"]]) return @{};
    int sockets[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, sockets)) {
      [preview finishDrop:nil];
      return @{};
    }
    dropReader = [[NSFileHandle alloc] initWithFileDescriptor:sockets[0] closeOnDealloc:YES];
    preview.dropCancel = [[NSFileHandle alloc] initWithFileDescriptor:sockets[1] closeOnDealloc:YES];
    return @{@"client":@(sockets[0]), @"path":preview.captureID.length ? preview.captureID : preview.file.path};
  });
  ShatterRegisterMain(@"toast.drop", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    dropReader = nil;
    if ([preview.dropToken isEqual:input[@"token"]]) [preview finishDrop:[input[@"files"] firstObject]];
    return @{};
  });
  ShatterRegisterMain(@"toast.show", ShowToast);
  ShatterRegisterMain(@"toast.state", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return ToastState();
  });
  ShatterRegisterMain(@"toast.cancel", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    BOOL match = [incoming isEqual:input[@"lift"]];
    if (match) InterruptToast();
    return @{@"changed":@(match)};
  });
  ShatterRegisterMain(@"toast.edited", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (!preview.image || ![preview.token isEqual:input[@"session"]] || !toast.visible) return @{@"changed":@NO};
    NSImage *picture = preview.image;
    NSRect start = preview.target;
    NSRect image = NSZeroRect;
    for (NSArray *tile in input[@"tiles"]) {
      if (![tile isKindOfClass:NSArray.class] || tile.count != 4) continue;
      NSRect part = NSMakeRect([tile[0] doubleValue],[tile[1] doubleValue],[tile[2] doubleValue],[tile[3] doubleValue]);
      image = NSUnionRect(image,part);
    }
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!NSIsEmptyRect(image) && [app.bundleIdentifier isEqual:@"si.wlkr.shatter.window"]) {
      NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly,kCGNullWindowID));
      for (NSDictionary *window in windows) {
        if ([window[(id)kCGWindowOwnerPID] intValue] != app.processIdentifier || [window[(id)kCGWindowLayer] intValue]) continue;
        CGRect frame;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[(id)kCGWindowBounds],&frame)) continue;
        CGFloat x = NSMinX(frame)+NSMinX(image);
        CGFloat y = NSMaxY(NSScreen.screens.firstObject.frame)-NSMaxY(frame)+[input[@"height"] doubleValue]-NSMaxY(image);
        InterruptToast();
        SHFly(picture,start,(NSRect){NSMakePoint(x,y),image.size},YES,^{});
        return @{@"changed":@YES};
      }
    }
    CloseToast();
    return @{@"changed":@YES};
  });
  ShatterRegisterMain(@"toast.invalidate", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    BOOL match = [preview.captureID isEqual:input[@"id"]];
    if (match) InterruptToast();
    return @{@"changed":@(match)};
  });
  ShatterRegisterMain(@"toast.shot", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (!preview) return ShatterFail(error, @"not-running",@"Show a capture preview first.");
    NSString *out = input[@"out"];
    if (!ToastShot(preview,out,[input[@"hover"] boolValue] || preview.hovered,[input[@"layout"] boolValue],error)) return nil;
    int publication __attribute__((cleanup(ShatterEndCapturePublication))) = -1;
    if (!ShatterBeginCapturePublication(preview.sourceGuard, &publication, NO, error)) {
      [NSFileManager.defaultManager removeItemAtPath:out error:nil];
      return nil;
    }
    NSMutableDictionary *result = [[preview details:[input[@"hover"] boolValue] || preview.hovered] mutableCopy];
    [result addEntriesFromDictionary:@{@"path":out,@"changed":@YES}];
    return result;
  });
  ShatterRegisterMain(@"toast.copied", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (!preview.failedCopy || ![preview.token isEqual:input[@"session"]]) return @{@"changed":@NO};
    preview.retrying = NO;
    if ([input[@"copied"] isEqual:@YES]) return @{@"changed":@(CloseToast())};
    [preview expireLater];
    return @{@"changed":@NO};
  });
  ShatterRegisterMain(@"toast.press", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if ([input[@"name"] isEqual:@"close"]) return @{@"changed":@(CloseToast()),@"open":@NO};
    if (!preview) return ShatterFail(error, @"not-running",@"Show a capture preview first.");
    NSString *button = [input[@"button"] isKindOfClass:NSString.class] ? input[@"button"] : nil;
    if (button.length) {
      NSString *action = [preview click:button];
      if ([action isEqual:@"close"]) return @{@"changed":@(CloseToast()),@"open":@NO,@"action":action};
      if ([action isEqual:@"none"]) return @{@"changed":@NO,@"open":@YES,@"action":action};
      [preview expireLater];
      NSMutableDictionary *state = [ToastState() mutableCopy];
      state[@"action"] = action;
      return state;
    }
    if ([input[@"name"] isEqual:@"drag"] && preview.file) return ToastState();
    for (NSDictionary *control in [preview controls]) {
      if ([control[@"key"] isEqual:input[@"name"]]) {
        if (preview.failedCopy && [input[@"name"] isEqual:@"copy"]) {
          preview.retrying = YES;
          CancelExpiry();
        } else [preview expireLater];
        return ToastState();
      }
    }
    return ShatterFail(error,@"not-found",@"Choose a button from toast state.");
  });
  ShatterRegisterMain(@"open.path", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    if (!path.length || ![NSFileManager.defaultManager fileExistsAtPath:path]) {
      return ShatterFail(error, @"not-found",@"Choose an existing path.");
    }
    NSWorkspaceOpenConfiguration *config = NSWorkspaceOpenConfiguration.configuration;
    config.activates = [input[@"front"] boolValue];
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:path] configuration:config completionHandler:nil];
    return @{@"changed":@YES,@"path":path};
  });
}

void SHDrawToast(NSImage *image, BOOL hover) {
  SHToastView *view = [[SHToastView alloc] initWithFrame:(NSRect){NSZeroPoint,SHToastSize(image.size)}];
  view.image = image;
  view.controlScale = 1;
  view.mirrorButtons = hover;
  [view drawRect:view.bounds];
}
