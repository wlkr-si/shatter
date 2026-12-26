#import "image.h"
#import "video.h"
#import <CoreAudio/CoreAudio.h>
#import <CoreAudio/CATapDescription.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <VideoToolbox/VideoToolbox.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#include <errno.h>
#include <mach/mach_time.h>
#include <sys/mount.h>
#include <sys/stat.h>

extern NSArray<SCWindow *> *ShatterDesktopIcons(SCShareableContent *content, BOOL hide);

static NSError *ScreenPermission(void) {
  return ShatterRefusal(@"permission", @"Allow Shatter in System Settings > Privacy & Security > Screen & System Audio Recording.");
}

static NSError *MicrophonePermission(void) {
  return ShatterRefusal(@"permission", @"Allow Shatter in System Settings > Privacy & Security > Microphone or record without the microphone.");
}

NSDictionary *ShatterRecordingInputs(void) {
  AVCaptureDeviceDiscoverySession *known = [AVCaptureDeviceDiscoverySession
      discoverySessionWithDeviceTypes:@[AVCaptureDeviceTypeMicrophone,AVCaptureDeviceTypeExternal]
      mediaType:AVMediaTypeAudio position:AVCaptureDevicePositionUnspecified];
  NSString *preferred = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio].uniqueID;
  NSMutableArray *inputs = [NSMutableArray array];
  for (AVCaptureDevice *device in known.devices) {
    if (!device.connected || !device.uniqueID.length || ![device hasMediaType:AVMediaTypeAudio]) continue;
    [inputs addObject:@{@"id":device.uniqueID,@"name":device.localizedName,@"default":@([preferred isEqual:device.uniqueID])}];
  }
  BOOL authorized = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusAuthorized;
  return @{@"inputs":inputs,@"authorized":@(authorized)};
}

static BOOL ConnectedMicrophone(NSString *identifier) {
  AVCaptureDevice *device = [AVCaptureDevice deviceWithUniqueID:identifier];
  return device.connected && [device hasMediaType:AVMediaTypeAudio];
}

static NSError *RecordProblem(NSError *error) {
  for (NSError *cause = error; cause; cause = cause.userInfo[NSUnderlyingErrorKey]) {
    if ([cause.domain isEqual:SCStreamErrorDomain] && cause.code == SCStreamErrorUserDeclined) return ScreenPermission();
    if (([cause.domain isEqual:AVFoundationErrorDomain] && cause.code == AVErrorDiskFull) ||
        ([cause.domain isEqual:NSCocoaErrorDomain] && cause.code == NSFileWriteOutOfSpaceError) ||
        ([cause.domain isEqual:NSPOSIXErrorDomain] && cause.code == ENOSPC))
      return ShatterRefusal(@"failed", @"The recording disk is full. Free space and check record status for the take.");
    if (([cause.domain isEqual:AVFoundationErrorDomain] && cause.code == AVErrorMaximumFileSizeReached) ||
        ([cause.domain isEqual:NSPOSIXErrorDomain] && cause.code == EFBIG))
      return ShatterRefusal(@"failed", @"The recording reached the file size limit. Check record status for the take.");
    if ([cause.domain isEqual:AVFoundationErrorDomain] &&
        (cause.code == AVErrorEncoderNotFound || cause.code == AVErrorEncoderTemporarilyUnavailable))
      return ShatterRefusal(@"failed", @"The recording encoder stopped. Check record status for the take.");
    if ([cause.domain isEqual:NSCocoaErrorDomain] && cause.code == NSFileWriteFileExistsError)
      return ShatterRefusal(@"conflict", @"Choose a new output file.");
  }
  return error;
}

static NSDictionary *WrittenAudio(NSURL *url, ShatterError error) {
  AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:@{AVURLAssetReferenceRestrictionsKey:@(AVAssetReferenceRestrictionForbidAll)}];
  AVAssetTrack *track = asset.tracks.firstObject;
  if (asset.tracks.count != 1 || !track.selfContained || ![track.mediaType isEqual:AVMediaTypeAudio] ||
      !CMTIME_IS_NUMERIC(asset.duration) || asset.duration.value <= 0)
    return ShatterFail(error, @"failed", @"The M4A has no playable sound.");
  NSNumber *bytes;
  [url getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
  return @{@"path":url.path,@"duration":@(CMTimeGetSeconds(asset.duration)),@"codec":@"aac",
      @"bitrate":@(llround(track.estimatedDataRate)),@"audio_tracks":@1,@"bytes":bytes ?: @0,@"changed":@YES};
}

static BOOL SampleSound(AVAssetWriterInput *track, int channels, int64_t offset, int count) {
  AudioStreamBasicDescription pcm = {48000,kAudioFormatLinearPCM,kAudioFormatFlagIsSignedInteger|kAudioFormatFlagIsPacked,
      2*channels,1,2*channels,channels,16,0};
  CMAudioFormatDescriptionRef format = NULL;
  CMBlockBufferRef block = NULL;
  CMSampleBufferRef sample = NULL;
  size_t stride = 2*channels;
  CMSampleTimingInfo timing = {CMTimeMake(1,48000),CMTimeMake(offset,48000),kCMTimeInvalid};
  int16_t samples[2048];
  for (int i = 0; i < count; i++) {
    int16_t value = (int16_t)(4000*sin(2*M_PI*(channels == 1 ? 320 : 480)*(offset+i)/48000.));
    for (int c = 0; c < channels; c++) samples[i*channels+c] = value;
  }
  BOOL ok = !CMAudioFormatDescriptionCreate(NULL,&pcm,0,NULL,0,NULL,NULL,&format) &&
      !CMBlockBufferCreateWithMemoryBlock(NULL,NULL,stride*count,NULL,NULL,0,stride*count,0,&block) &&
      !CMBlockBufferReplaceDataBytes(samples,block,0,stride*count) &&
      !CMSampleBufferCreateReady(NULL,block,format,count,1,&timing,1,&stride,&sample) &&
      [track appendSampleBuffer:sample];
  if (sample) CFRelease(sample);
  if (block) CFRelease(block);
  if (format) CFRelease(format);
  return ok;
}

static NSColor *ControlTint(unsigned lightRGB, unsigned darkRGB) {
  return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
    BOOL dark = [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameDarkAqua,NSAppearanceNameAqua]] isEqual:NSAppearanceNameDarkAqua];
    unsigned rgb = dark ? darkRGB : lightRGB;
    return [NSColor colorWithSRGBRed:(rgb>>16)/255. green:((rgb>>8)&255)/255. blue:(rgb&255)/255. alpha:1];
  }];
}

@interface ShatterRecordBar : NSView
@property NSString *session;
@property NSTextField *time;
@property NSButton *pauseButton;
@property NSButton *stopButton;
@property NSButton *restartButton;
@property NSButton *discardButton;
@property BOOL setup;
@property BOOL showTimer;
@property BOOL hideDesktopIcons;
@property BOOL labels;
@property BOOL audio;
@property NSDictionary *plan;
@property BOOL paused;
@property BOOL starting;
@property BOOL stopped;
@end

@implementation ShatterRecordBar
- (NSButton *)button:(NSString *)key label:(NSString *)label symbol:(NSString *)symbol x:(CGFloat)x {
  NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:label];
  NSButton *button = [[SHPlateButton alloc] initWithFrame:NSMakeRect(x,6,32,32)];
  button.image = image;
  button.imagePosition = NSImageOnly;
  button.imageHugsTitle = YES;
  button.target = self;
  button.action = @selector(press:);
  button.wantsLayer = YES;
  button.identifier = key;
  button.toolTip = label;
  button.accessibilityLabel = label;
  button.accessibilityIdentifier = key;
  button.bordered = NO;
  button.contentTintColor = NSColor.labelColor;
  button.focusRingType = NSFocusRingTypeExterior;
  [self addSubview:button];
  return button;
}

- (instancetype)initWithSession:(NSString *)session {
  self = [super initWithFrame:NSMakeRect(0, 0, 200, 44)];
  if (!self) return nil;
  _session = session;
  _showTimer = YES;
  _starting = YES;
  _time = [NSTextField labelWithString:@"Starting"];
  _time.font = [NSFont fontWithName:@"GeistMono-Medium" size:14] ?: [NSFont monospacedDigitSystemFontOfSize:14 weight:NSFontWeightMedium];
  _time.frame = NSMakeRect(31, 12, 86, 20);
  _time.accessibilityIdentifier = @"record.elapsed";
  _time.accessibilityLabel = @"Recording time";
  self.accessibilityElement = YES;
  self.accessibilityRole = NSAccessibilityGroupRole;
  self.accessibilityLabel = @"Recording controls";
  [self addSubview:_time];
  _pauseButton = [self button:@"record.pause" label:@"Pause" symbol:@"pause.fill" x:122];
  _pauseButton.enabled = NO;
  _restartButton = [self button:@"record.restart" label:@"Restart Recording" symbol:@"arrow.counterclockwise" x:49];
  _discardButton = [self button:@"record.discard" label:@"Move to Trash" symbol:@"trash" x:84];
  _restartButton.hidden = _discardButton.hidden = YES;
  _stopButton = [self button:@"record.stop" label:@"Stop" symbol:@"stop.fill" x:160];
  return self;
}

- (void)resizeBar:(CGFloat)width {
  if (width == NSWidth(self.bounds)) return;
  if (self.window) {
    NSRect rect = self.window.frame;
    rect.origin.x += round((NSWidth(rect)-width)/(_setup ? 2 : 1));
    rect.size.width = width;
    NSScreen *screen = self.window.screen ?: NSScreen.mainScreen;
    rect.origin.x = MAX(NSMinX(screen.visibleFrame),MIN(rect.origin.x,NSMaxX(screen.visibleFrame)-width));
    [self.window setFrame:rect display:YES];
  } else [self setFrameSize:NSMakeSize(width,44)];
}

- (void)layoutControls {
  BOOL paused = _paused && !_audio;
  _time.hidden = !_starting && !_showTimer;
  _restartButton.hidden = _discardButton.hidden = !paused;
  CGFloat x = _time.hidden ? 34 : 122;
  BOOL compact = paused && !_labels && _showTimer;
  if (compact) x = MAX(64,ceil(_time.intrinsicContentSize.width)+24);
  _time.frame = compact ? NSMakeRect(20,12,x-21,20) : NSMakeRect(31,12,86,20);
  for (NSButton *button in @[_restartButton,_discardButton,_pauseButton,_stopButton]) {
    if (button.hidden) continue;
    if (_labels) {
      button.imagePosition = NSImageLeading;
      button.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
      button.title = button == _restartButton ? @"Restart" : button == _discardButton ? @"Trash" : button.accessibilityLabel;
    }
    BOOL extra = compact && (button == _restartButton || button == _discardButton);
    CGFloat width = _labels ? ceil(button.intrinsicContentSize.width)+12 : extra ? 29 : 32;
    button.frame = NSMakeRect(x,6,width,32);
    x += width+(extra ? 0 : 6);
  }
  [self resizeBar:x+2];
  self.needsDisplay = YES;
}

- (void)configure:(NSDictionary *)options {
  _showTimer = [options[@"timer"] ?: @YES boolValue];
  _hideDesktopIcons = [options[@"hide_desktop_icons"] boolValue];
  _labels = [options[@"labels"] boolValue];
  _audio = [options[@"format"] isEqual:@"m4a"];
  _setup = [options[@"ask"] isEqual:@"record.setup"];
  _plan = options[@"start_request"];
  if (!_setup) { [self layoutControls]; return; }
  for (NSView *view in self.subviews.copy) [view removeFromSuperview];
  BOOL gif = [options[@"format"] isEqual:@"gif"];
  BOOL sound = [options[@"system_audio"] boolValue], mic = [options[@"microphone"] boolValue];
  BOOL highlight = [options[@"highlight"] boolValue];
  NSString *area = options[@"w"] ? [NSString stringWithFormat:@"%@ × %@",options[@"w"],options[@"h"]] : options[@"window"] ? @"Window" : @"Screen";
  NSString *seconds = [NSString stringWithFormat:@"%@ s",options[@"countdown"]];
  NSString *fps = [NSString stringWithFormat:@"%@ fps",options[@"gif_fps"] ?: options[@"fps"]];
  NSArray *buttons = @[
    @[@"area",@"Choose area",options[@"w"] ? @"crop" : @"display",area,@YES,@(!_audio)],
    @[@"system_audio",@"System sound",sound ? @"speaker.wave.2.fill" : @"speaker.slash",_labels ? @"Sound" : @"",@(sound),@(!gif)],
    @[@"microphone",@"Microphone",mic ? @"mic.fill" : @"mic.slash",_labels ? @"Mic" : @"",@(mic),@(!gif)],
    @[@"countdown",@"Countdown",@"timer",seconds,@YES,@YES],
    @[@"fps",@"Frame rate",@"",fps,@YES,@(!_audio)],
    @[@"format",@"Format",@"",[options[@"format"] uppercaseString],@YES,@YES],
    @[@"highlight",@"Highlight pointer",highlight ? @"cursorarrow.rays" : @"cursorarrow",_labels ? @"Highlight" : @"",@(highlight),@(!_audio)],
    @[@"start",@"Record",@"record.circle.fill",@"Record",@YES,@YES],
    @[@"cancel",@"Cancel",@"xmark",@"",@NO,@YES]
  ];
  CGFloat x = 8;
  for (NSArray *item in buttons) {
    NSString *key = item[0], *symbol = item[2], *title = item[3];
    if (![item[5] boolValue]) continue;
    if ([key isEqual:@"countdown"] || [key isEqual:@"start"]) x += 8;
    NSButton *button = [self button:[@"record." stringByAppendingString:key] label:item[1] symbol:symbol.length ? symbol : @"circle" x:x];
    button.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    button.title = title;
    if (!symbol.length) button.image = nil;
    button.imagePosition = !symbol.length ? NSNoImage : title.length ? NSImageLeading : NSImageOnly;
    if ([key isEqual:@"start"]) button.contentTintColor = ControlTint(0xa11d13,0xffafa7);
    else if ([@[@"system_audio",@"microphone",@"highlight"] containsObject:key]) {
      button.contentTintColor = [item[4] boolValue] ? ControlTint(0x076d36,0x33f282) : ControlTint(0x535353,0xc4c4c4);
      button.accessibilityRole = NSAccessibilityCheckBoxRole;
      button.accessibilityValue = item[4];
      button.toolTip = [NSString stringWithFormat:@"%@ · %@",item[1],[item[4] boolValue] ? @"On" : @"Off"];
    }
    else if (title.length && ![key isEqual:@"start"]) {
      button.accessibilityValue = title;
      button.toolTip = [NSString stringWithFormat:@"%@ · %@",item[1],title];
    }
    CGFloat width = title.length ? ceil(button.intrinsicContentSize.width)+12 : 32;
    button.frame = NSMakeRect(x,6,width,32);
    x += width+4;
  }
  [self resizeBar:x+4];
  self.needsDisplay = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
  [[NSColor.windowBackgroundColor colorWithAlphaComponent:1] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:6 yRadius:6] fill];
  [[NSColor.labelColor colorWithAlphaComponent:SHContrast() ? 1 : .4] setStroke];
  [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,.5,.5) xRadius:6 yRadius:6] stroke];
  [[NSColor.labelColor colorWithAlphaComponent:SHContrast() ? .8 : .15] setFill];
  if (_setup) {
    for (NSView *control in self.subviews) {
      if ([control.identifier isEqual:@"record.start"]) {
        [[((NSButton *)control).contentTintColor colorWithAlphaComponent:.09] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:control.frame xRadius:4 yRadius:4] fill];
      }
    }
    return;
  }
  BOOL compact = _paused && !_audio && !_labels && _showTimer;
  if (!_time.hidden && !_stopped && !compact) NSRectFillUsingOperation(NSMakeRect(113, 11, 1, 22), NSCompositingOperationSourceOver);
  NSRect light = NSMakeRect(13,17,10,10);
  [NSColor.labelColor setFill];
  if (_stopped) NSRectFill(NSMakeRect(NSMinX(_time.frame)-16,17,10,10));
  else if (_starting) {
    [NSColor.labelColor setStroke];
    NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:light];
    ring.lineWidth = 2;
    [ring stroke];
  } else if (_paused) {
    CGFloat x = compact ? 7 : 13;
    NSRectFill(NSMakeRect(x,17,3,10));
    NSRectFill(NSMakeRect(x+6,17,3,10));
  } else {
    [NSColor.systemRedColor setFill];
    [[NSBezierPath bezierPathWithOvalInRect:light] fill];
  }
}

- (void)finish:(NSString *)message {
  _stopped = YES;
  if (_setup) return;
  _pauseButton.hidden = _stopButton.hidden = YES;
  _discardButton.hidden = _restartButton.hidden = YES;
  _time.hidden = NO;
  _time.stringValue = message;
  CGFloat width = ceil(_time.intrinsicContentSize.width) + 4;
  [self resizeBar:MAX(NSWidth(self.bounds),width + 44)];
  _time.frame = NSMakeRect(floor(NSMidX(self.bounds) - width/2) + 8,12,width,20);
  self.needsDisplay = YES;
}

- (void)showTime:(int)elapsed paused:(BOOL)paused {
  if (_stopped) return;
  if (_starting) {
    _starting = NO;
    self.needsDisplay = YES;
    _pauseButton.enabled = YES;
    [self layoutControls];
  }
  _time.stringValue = ShatterElapsed(elapsed);
  if (_paused == paused) return;
  _paused = paused;
  NSString *label = paused ? @"Resume" : @"Pause";
  _pauseButton.image = [NSImage imageWithSystemSymbolName:paused ? @"play.fill" : @"pause.fill" accessibilityDescription:label];
  _pauseButton.identifier = paused ? @"record.resume" : @"record.pause";
  _pauseButton.accessibilityIdentifier = _pauseButton.identifier;
  _pauseButton.accessibilityLabel = label;
  _pauseButton.toolTip = label;
  [self layoutControls];
}

- (NSBitmapImageRep *)snapshot {
  __block NSBitmapImageRep *bitmap;
  [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
    bitmap = [self bitmapImageRepForCachingDisplayInRect:self.bounds];
    [self cacheDisplayInRect:self.bounds toBitmapImageRep:bitmap];
  }];
  return bitmap;
}

- (void)press:(NSButton *)sender {
  if (_stopped || sender.hidden || !sender.enabled) return;
  if (_setup) ShatterEmit(@"record.control", @{@"ask":@"record.press",@"key":[sender.identifier substringFromIndex:7],@"recording":_session});
  else ShatterEmit(@"record.control", @{@"ask":sender.identifier, @"recording":_session});
}
@end

CGImageRef SHRecordPicture(NSString *state, NSAppearance *appearance) {
  ShatterRecordBar *view = [[ShatterRecordBar alloc] initWithSession:@""];
  if (![state isEqual:@"starting"]) [view showTime:1 paused:[state isEqual:@"paused"]];
  if ([state isEqual:@"saving"]) [view finish:@"Saving"];
  if ([state isEqual:@"stopped"]) [view finish:@"Stopped"];
  view.appearance = appearance;
  return CGImageRetain(view.snapshot.CGImage);
}

@interface ShatterMoveArea : NSView
@property NSString *session;
@property NSRect limits;
@property NSPoint anchor;
@end

@implementation ShatterMoveArea
- (void)drawRect:(NSRect)rect {
  [[NSColor.blackColor colorWithAlphaComponent:.12] setFill];
  NSRectFill(self.bounds);
  [[NSColor colorWithSRGBRed:.2 green:.95 blue:.51 alpha:1] setStroke];
  NSBezierPath *outline = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds,1,1)];
  outline.lineWidth = 2;
  [outline stroke];
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)mouseDown:(NSEvent *)event { _anchor = event.locationInWindow; }
- (void)mouseDragged:(NSEvent *)event {
  NSPoint p = NSEvent.mouseLocation;
  p.x = round(MAX(NSMinX(_limits),MIN(p.x-_anchor.x,NSMaxX(_limits)-NSWidth(self.bounds))));
  p.y = round(MAX(NSMinY(_limits),MIN(p.y-_anchor.y,NSMaxY(_limits)-NSHeight(self.bounds))));
  [self.window setFrameOrigin:p];
}
- (void)mouseUp:(NSEvent *)event {
  NSRect frame = self.window.frame;
  ShatterEmit(@"record.control", @{@"ask":@"record.move",@"recording":_session,@"x":@(lround(NSMinX(frame))),
      @"y":@(lround(NSMaxY(NSScreen.screens.firstObject.frame)-NSMaxY(frame)))});
}
@end

static NSPanel *movePanel;
static NSPanel *recordPanel;
static ShatterRecordBar *bar;

static NSArray *BarButtons(void) {
  return [bar.subviews sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
    return [@(NSMinX(a.frame)) compare:@(NSMinX(b.frame))];
  }];
}

void ShatterRecordingMenu(NSMutableArray *items, BOOL includeHidden) {
  if (!bar || bar.stopped || (!recordPanel.visible && !includeHidden)) return;
  NSMutableArray *rows = [NSMutableArray array];
  for (NSButton *button in BarButtons()) {
    if (button.hidden || ![button isKindOfClass:NSButton.class] || !button.enabled) continue;
    [rows addObject:@{@"name":button.identifier,@"title":button.toolTip,@"panel":@"record",@"recording":bar.session}];
  }
  if (rows.count) [items addObject:@{@"name":@"record-controls",@"title":bar.setup ? @"Recording Setup" : @"Recording Controls",
                                   @"panel":@"record",@"children":rows}];
}

void ShatterPressRecording(NSDictionary *item) {
  if (!recordPanel.visible || ![bar.session isEqual:item[@"recording"]]) return;
  for (NSButton *button in bar.subviews) {
    if ([button isKindOfClass:NSButton.class] && [button.identifier isEqual:item[@"name"]]) {
      [bar press:button];
      return;
    }
  }
}

static NSPanel *RecordingPanel(NSRect rect, NSWindowLevel level) {
  NSPanel *panel = [[NSPanel alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
      backing:NSBackingStoreBuffered defer:NO];
  panel.level = level;
  panel.hidesOnDeactivate = NO;
  panel.animationBehavior = NSWindowAnimationBehaviorNone;
  panel.opaque = NO;
  panel.backgroundColor = NSColor.clearColor;
  return panel;
}

static void ShowMoveArea(NSString *session, CGRect bounds, CGRect display) {
  [movePanel orderOut:nil];
  movePanel = nil;
  if (CGRectIsEmpty(bounds) || ![bar.session isEqual:session] || !recordPanel.visible) return;
  CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
  bounds.origin.y = top - CGRectGetMaxY(bounds);
  display.origin.y = top - CGRectGetMaxY(display);
  movePanel = RecordingPanel(bounds, NSFloatingWindowLevel - 1);
  movePanel.collectionBehavior = recordPanel.collectionBehavior;
  ShatterMoveArea *view = [[ShatterMoveArea alloc] initWithFrame:(NSRect){NSZeroPoint,bounds.size}];
  view.session = session;
  view.limits = display;
  view.accessibilityLabel = @"Move recording area";
  view.accessibilityIdentifier = @"record.move";
  view.toolTip = @"Drag to move the recording area";
  movePanel.contentView = view;
  [movePanel orderFrontRegardless];
}

static CGWindowID StartBar(NSString *identifier, BOOL visible, NSDictionary *options) {
  __block CGWindowID number;
  if (!ShatterMain(^{
    if ([bar.session isEqual:identifier]) {
      if (bar.setup) [bar configure:options];
      number = (CGWindowID)recordPanel.windowNumber;
      return;
    }
    [recordPanel orderOut:nil];
    bar = [[ShatterRecordBar alloc] initWithSession:identifier];
    [bar configure:options];
    NSRect desktop = NSScreen.mainScreen.visibleFrame;
    NSRect rect = bar.bounds;
    rect.origin = NSMakePoint(round(NSMidX(desktop) - rect.size.width / 2), NSMaxY(desktop) - rect.size.height - 16);
    recordPanel = RecordingPanel(rect, NSFloatingWindowLevel);
    recordPanel.movableByWindowBackground = YES;
    recordPanel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
        NSWindowCollectionBehaviorIgnoresCycle;
    recordPanel.hasShadow = YES;
    recordPanel.allowsToolTipsWhenApplicationIsInactive = YES;
    recordPanel.contentView = bar;
    bar.wantsLayer = YES;
    if (visible) {
      SHAnimate(bar,SHEnter,SHRest);
      [recordPanel orderFrontRegardless];
    }
    number = (CGWindowID)recordPanel.windowNumber;
  })) return 0;
  return number;
}

static void CloseRecordingBar(void) {
  if (bar.setup) [recordPanel orderOut:nil];
  else SHStopBar(recordPanel);
  recordPanel = nil;
  bar = nil;
}

static void FinishBar(NSString *session, BOOL saving) {
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    if (bar && ![bar.session isEqual:session]) return;
    ShatterTrayRecording(nil, 0);
    ShowMoveArea(nil, CGRectZero, CGRectZero);
    [bar finish:saving ? @"Saving" : @"Stopped"];
    if (!saving) CloseRecordingBar();
  });
}

static void RecordingNotice(NSString *session, NSString *message) {
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    if (![bar.session isEqual:session]) return;
    recordPanel.ignoresMouseEvents = YES;
    [bar finish:message];
    ShatterAfter(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC), ^{
      if ([bar.session isEqual:session]) CloseRecordingBar();
    });
  });
}

static void ShowCountdown(NSString *session, int seconds) {
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    if ([bar.session isEqual:session]) bar.time.stringValue = seconds ? [NSString stringWithFormat:@"Start in %d",seconds] : @"Starting";
  });
}

static ShatterOp const BarShot = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  if (!bar) return ShatterFail(error, @"not-running", @"Start a recording first.");
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  NSAppearance *previous = bar.appearance;
  NSBitmapImageRep *bitmap;
  @try {
    if (input[@"theme"]) bar.appearance = [NSAppearance appearanceNamed:[input[@"theme"] isEqual:@"light"] ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
    bitmap = bar.snapshot;
  } @finally { bar.appearance = previous; }
  NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
  NSError *cause = nil;
  if (![png writeToURL:out options:NSDataWritingWithoutOverwriting error:&cause]) { *error = cause; return nil; }
  NSMutableArray *keys = [NSMutableArray array];
  NSMutableArray *disabled = [NSMutableArray array];
  NSMutableDictionary *titles = [NSMutableDictionary dictionary];
  for (NSView *view in BarButtons()) {
    if (view.hidden || ![view isKindOfClass:NSButton.class]) continue;
    [keys addObject:view.identifier];
    if (![(NSButton *)view isEnabled]) [disabled addObject:view.identifier];
    titles[view.identifier] = view.toolTip;
  }
  return @{@"changed":@YES,@"path":out.path,@"w":@(bitmap.pixelsWide),@"h":@(bitmap.pixelsHigh),
      @"visible":@(recordPanel.visible),@"x":@(NSMinX(recordPanel.frame)),
      @"y":@(NSMaxY(NSScreen.screens.firstObject.frame)-NSMaxY(recordPanel.frame)),@"elapsed":bar.setup || bar.time.hidden ? @"" : bar.time.stringValue,
      @"recording":bar.session,@"keys":keys,@"disabled":disabled,@"titles":titles,@"timer":@(bar.showTimer),@"labels":@(bar.labels),
      @"setup":@(bar.setup),@"hide_desktop_icons":@(bar.hideDesktopIcons),@"plan":bar.plan ?: @{}};
};

static dispatch_queue_t recorderQueue;
static NSDictionary *setupState;
static NSDictionary *lastRecording;
static NSDictionary *recordTrace;

static NSDictionary *CancelSetup(NSString *identifier) {
  FinishBar(identifier, NO);
  lastRecording = @{@"state":@"idle",@"recording":identifier,@"changed":@YES,@"active":@NO,@"cancelled":@YES};
  return lastRecording;
}

static uint32_t MouseDowns(void) {
  return CGEventSourceCounterForEventType(kCGEventSourceStateCombinedSessionState, kCGEventLeftMouseDown)
       + CGEventSourceCounterForEventType(kCGEventSourceStateCombinedSessionState, kCGEventRightMouseDown)
       + CGEventSourceCounterForEventType(kCGEventSourceStateCombinedSessionState, kCGEventOtherMouseDown);
}

static CMTime HostTime(void) { return CMClockGetTime(CMClockGetHostTimeClock()); }

static BOOL SleepOffset(int64_t *offset) {
  uint64_t before = mach_absolute_time();
  uint64_t continuous = mach_continuous_time();
  uint64_t after = mach_absolute_time();
  if (CMTimeGetSeconds(CMClockMakeHostTimeFromSystemUnits(after - before)) > .01) return NO;
  *offset = (int64_t)continuous - (int64_t)(before + (after - before)/2);
  return YES;
}

@interface ShatterAudioTap : NSObject
- (BOOL)start:(void (^)(CMSampleBufferRef, CMTime))receive error:(ShatterError)error;
- (void)stop;
- (NSError *)problem;
@end

@implementation ShatterAudioTap {
  AudioObjectID _tap;
  AudioObjectID _device;
  AudioDeviceIOProcID _callback;
  AudioStreamBasicDescription _format;
  dispatch_queue_t _audioQueue;
  AudioObjectPropertyListenerBlock _formatListener;
  BOOL _running;
  BOOL (^_formatChanged)(void);
}

- (void)stop {
  if (_running) {
    AudioDeviceStop(_device, _callback);
    _running = NO;
  }
}

- (void)dealloc {
  [self stop];
  if (_formatListener) {
    AudioObjectPropertyAddress property = {kAudioTapPropertyFormat, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
    AudioObjectRemovePropertyListenerBlock(_tap, &property, _audioQueue, _formatListener);
  }
  if (_callback) AudioDeviceDestroyIOProcID(_device, _callback);
  if (_device) AudioHardwareDestroyAggregateDevice(_device);
  if (_tap) AudioHardwareDestroyProcessTap(_tap);
}

- (BOOL)start:(void (^)(CMSampleBufferRef, CMTime))receive error:(ShatterError)error {
  if ((*error = ShatterLiveRestriction())) return NO;
  AudioObjectID process = kAudioObjectUnknown;
  pid_t pid = getpid();
  UInt32 size = sizeof(process);
  AudioObjectPropertyAddress property = {kAudioHardwarePropertyTranslatePIDToProcessObject, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
  AudioObjectGetPropertyData(kAudioObjectSystemObject, &property, sizeof(pid), &pid, &size, &process);
  CATapDescription *tap = [[CATapDescription alloc] initStereoGlobalTapButExcludeProcesses:process ? @[@(process)] : @[]];
  tap.name = @"Shatter system audio";
  tap.privateTap = YES;
  if (AudioHardwareCreateProcessTap(tap, &_tap))
    return ShatterFail(error, @"failed", @"Could not create the system audio tap.");
  CFStringRef uid = NULL;
  size = sizeof(uid);
  property.mSelector = kAudioTapPropertyUID;
  OSStatus identified = AudioObjectGetPropertyData(_tap, &property, 0, NULL, &size, &uid);
  NSString *tapID = CFBridgingRelease(uid);
  if (identified || !tapID.length) return ShatterFail(error, @"failed", @"Could not identify the system audio tap.");
  NSDictionary *config = @{@kAudioAggregateDeviceNameKey:@"Shatter system audio", @kAudioAggregateDeviceUIDKey:NSUUID.UUID.UUIDString,
      @kAudioAggregateDeviceIsPrivateKey:@YES, @kAudioAggregateDeviceTapListKey:@[@{@kAudioSubTapUIDKey:tapID}]};
  if (AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)config, &_device))
    return ShatterFail(error, @"failed", @"Could not connect the system audio tap.");
  size = sizeof(_format);
  property.mSelector = kAudioTapPropertyFormat;
  CMAudioFormatDescriptionRef format = NULL;
  if (AudioObjectGetPropertyData(_tap, &property, 0, NULL, &size, &_format) || !_format.mBytesPerFrame ||
      CMAudioFormatDescriptionCreate(NULL, &_format, 0, NULL, 0, NULL, NULL, &format))
    return ShatterFail(error, @"failed", @"Could not read the system audio format.");
  id formatOwner = CFBridgingRelease(format);
  UInt32 stride = _format.mBytesPerFrame;
  UInt32 channels = _format.mChannelsPerFrame;
  BOOL planar = (_format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
  _audioQueue = dispatch_queue_create("si.wlkr.shatter.audio", DISPATCH_QUEUE_SERIAL);
  __block unsigned changed = 0;
  AudioObjectPropertyListenerBlock listener = ^(UInt32 count, const AudioObjectPropertyAddress *addresses) {
    __atomic_store_n(&changed, 1, __ATOMIC_RELAXED);
  };
  if (!AudioObjectAddPropertyListenerBlock(_tap, &property, _audioQueue, listener)) {
    _formatListener = listener;
    _formatChanged = ^BOOL{ return __atomic_load_n(&changed, __ATOMIC_RELAXED) != 0; };
  }
  dispatch_semaphore_t pending = dispatch_semaphore_create(8);
  OSStatus made = AudioDeviceCreateIOProcIDWithBlock(&_callback, _device, _audioQueue,
      ^(const AudioTimeStamp *now, const AudioBufferList *input, const AudioTimeStamp *time,
        AudioBufferList *output, const AudioTimeStamp *outputTime) {
    if (__atomic_load_n(&changed, __ATOMIC_RELAXED) || !input || !time || !(time->mFlags & kAudioTimeStampHostTimeValid) ||
        input->mNumberBuffers != (planar ? channels : 1)) return;
    UInt32 bytes = input->mBuffers[0].mDataByteSize;
    if (!bytes || bytes % stride) return;
    for (UInt32 i = 0; i < input->mNumberBuffers; i++) {
      const AudioBuffer *buffer = &input->mBuffers[i];
      if (!buffer->mData || buffer->mDataByteSize != bytes || buffer->mNumberChannels != (planar ? 1 : channels)) return;
    }
    if (dispatch_semaphore_wait(pending, DISPATCH_TIME_NOW)) return;
    CMTime stamp = CMClockMakeHostTimeFromSystemUnits(time->mHostTime);
    CMItemCount frames = bytes / stride;
    CMSampleBufferRef sample = NULL;
    if (frames && !CMAudioSampleBufferCreateWithPacketDescriptions(NULL, NULL, false, NULL, NULL,
          (__bridge CMAudioFormatDescriptionRef)formatOwner, frames, stamp, NULL, &sample) &&
        !CMSampleBufferSetDataBufferFromAudioBufferList(sample, NULL, NULL, 0, input) &&
        !CMSampleBufferSetDataReady(sample)) {
      dispatch_async(recorderQueue, ^{
        @try {
          receive(sample, stamp);
        } @finally {
          CFRelease(sample);
          dispatch_semaphore_signal(pending);
        }
      });
      return;
    }
    if (sample) CFRelease(sample);
    dispatch_semaphore_signal(pending);
  });
  if (made) return ShatterFail(error, @"failed", @"Could not connect the system audio input.");
  if (AudioDeviceStart(_device, _callback))
    return ShatterFail(error, @"permission", @"Allow Shatter in System Settings > Privacy & Security > Screen & System Audio Recording.");
  _running = YES;
  return YES;
}

- (NSError *)problem {
  AudioObjectPropertyAddress property = {kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
  UInt32 alive = 0, size = sizeof(alive);
  if (AudioObjectGetPropertyData(_device, &property, 0, NULL, &size, &alive) || !alive)
    return ShatterRefusal(@"not-found", @"The system audio input disconnected.");
  property.mSelector = kAudioTapPropertyFormat;
  AudioStreamBasicDescription format = {0};
  size = sizeof(format);
  if (AudioObjectGetPropertyData(_tap, &property, 0, NULL, &size, &format))
    return ShatterRefusal(@"failed", @"The system audio tap stopped recording.");
  if ((_formatChanged && _formatChanged()) || format.mSampleRate != _format.mSampleRate || format.mFormatID != _format.mFormatID ||
      format.mFormatFlags != _format.mFormatFlags || format.mBytesPerPacket != _format.mBytesPerPacket ||
      format.mFramesPerPacket != _format.mFramesPerPacket || format.mBytesPerFrame != _format.mBytesPerFrame ||
      format.mChannelsPerFrame != _format.mChannelsPerFrame || format.mBitsPerChannel != _format.mBitsPerChannel)
    return ShatterRefusal(@"failed", @"The system audio format changed. Start another recording.");
  return nil;
}
@end

typedef struct {
  AVAudioFormat *format;
  int32_t rate;
  int64_t next;
  int64_t silence;
  int64_t dropped;
} RecordingClock;

static BOOL WritePCM(AVAssetWriterInput *track, RecordingClock *clock, CMSampleBufferRef sample, int offset, int count, int lead) {
  int frames = count + lead;
  CMTime at = CMTimeMake(clock->next, clock->rate);
  CMSampleBufferRef audio = NULL;
  BOOL ok = NO;
  @try {
    if (sample && !offset && !lead && count == CMSampleBufferGetNumSamples(sample)) {
      CMSampleTimingInfo timing = {CMTimeMake(1,clock->rate),at,kCMTimeInvalid};
      if (CMSampleBufferCreateCopyWithNewTiming(NULL, sample, 1, &timing, &audio)) return NO;
    } else {
      AVAudioPCMBuffer *pcm = [[AVAudioPCMBuffer alloc] initWithPCMFormat:clock->format frameCapacity:frames];
      if (!pcm) return NO;
      pcm.frameLength = sample ? count : frames;
      AudioBufferList *list = pcm.mutableAudioBufferList;
      if (sample && CMSampleBufferCopyPCMDataIntoAudioBufferList(sample,offset,count,list)) return NO;
      if (lead) {
        size_t stride = clock->format.streamDescription->mBytesPerFrame;
        pcm.frameLength = frames;
        for (UInt32 i = 0; i < list->mNumberBuffers; i++) {
          uint8_t *data = list->mBuffers[i].mData;
          if (count) memmove(data + stride*lead,data,stride*count);
          memset(data,0,stride*lead);
        }
      }
      if (CMAudioSampleBufferCreateWithPacketDescriptions(NULL,NULL,false,NULL,NULL,clock->format.formatDescription,frames,at,NULL,&audio) ||
          CMSampleBufferSetDataBufferFromAudioBufferList(audio,NULL,NULL,0,pcm.audioBufferList) || CMSampleBufferSetDataReady(audio)) return NO;
    }
    ok = [track appendSampleBuffer:audio];
    if (ok) {
      clock->next += frames;
      clock->silence += lead;
    }
  } @catch (NSException *exception) {
    return NO;
  } @finally {
    if (audio) CFRelease(audio);
  }
  return ok;
}

static BOOL FillAudio(AVAssetWriterInput *track, RecordingClock *clock, int64_t until) {
  until = MIN(until, clock->next + clock->rate);
  while (clock->next < until && track.readyForMoreMediaData) {
    if (!WritePCM(track,clock,NULL,0,0,(int)MIN(8192,until-clock->next))) return NO;
  }
  return YES;
}

static int64_t SilenceMillis(RecordingClock *clock) {
  return clock->rate ? llround(1000. * clock->silence / clock->rate) : 0;
}

@interface ShatterRecording : NSObject <SCStreamDelegate, SCStreamOutput, AVCaptureAudioDataOutputSampleBufferDelegate> {
  CVPixelBufferRef _latest;
  CMTime _origin;
  CMTime _pauseTime;
  CMTime _resumeTime;
  double _started;
  int64_t _sleepOffset;
  BOOL _haveSleepOffset;
  CMTime _lastAwake;
  double _nextPermissionCheck;
  double _nextSpaceCheck;
  double _blockedSince;
  double _limit;
  int _fps;
  int64_t _next;
  int64_t _frames;
  int64_t _skippedFrames;
  BOOL _videoBackpressure;
  int64_t _samples;
  RecordingClock _soundClock;
  RecordingClock _micClock;
  CMTime _lastScreen;
  BOOL _audioOnly;
  BOOL _sample;
  BOOL _muted;
  BOOL _firstMovedFrame;
  ShatterAudioTap *_audioTap;
  AVCaptureSession *_voice;
  AVCaptureAudioDataOutput *_voiceOutput;
  NSString *_microphoneID;
  BOOL _paused;
  BOOL _finishing;
  BOOL _starting;
  BOOL _stopRequested;
  BOOL _discard;
  BOOL _restart;
  dispatch_source_t _timer;
  int _countdown;
  BOOL _canShow;
  int _shownSecond;
  NSError *_startupFailure;
  NSMutableArray *_events;
  NSMutableOrderedSet<NSString *> *_apps;
  CGRect _bounds;
  CGRect _displayFrame;
  size_t _displayPixelsWide;
  size_t _displayPixelsHigh;
  CGWindowID _controlWindow;
  NSSet<NSNumber *> *_iconIDs;
  BOOL _updatingIcons;
  SCStreamConfiguration *_config;
  CGPoint _highlightPoint;
  BOOL _held;
  CMTime _movedAt;
  CGSize _pixels;
  uint32_t _downs;
  NSUInteger _front;
  double _nextWindow;
  double _nextPoint;
  BOOL _truncated;
}
@property NSDictionary *options;
@property ShatterWriter *writer;
@property SCStream *stream;
@property NSURL *url;
@property NSString *identifier;
@property NSDictionary *location;
@end

static ShatterRecording *current;

@implementation ShatterRecording
- (void)dealloc {
  if (_latest) CVPixelBufferRelease(_latest);
}

- (SCContentFilter *)filterForDisplay:(SCDisplay *)screen content:(SCShareableContent *)content icons:(NSArray<SCWindow *> *)icons {
  NSMutableArray *exclude = [NSMutableArray array];
  BOOL includesResident = NO;
  for (SCRunningApplication *app in content.applications) {
    if (app.processID == getpid()) includesResident = YES;
    if (app.processID == getpid() || [app.bundleIdentifier isEqual:@"si.wlkr.shatter"] ||
        [app.bundleIdentifier hasPrefix:@"si.wlkr.shatter."]) [exclude addObject:app];
  }
  if (!includesResident && _controlWindow) {
    for (SCWindow *window in content.windows) {
      if (window.windowID != _controlWindow || window.owningApplication.processID != getpid()) continue;
      _canShow = YES;
      return [[SCContentFilter alloc] initWithDisplay:screen excludingWindows:[icons arrayByAddingObject:window]];
    }
  }
  if (_starting) _canShow = includesResident;
  else if (!includesResident && _controlWindow && _canShow) return nil;
  return [[SCContentFilter alloc] initWithDisplay:screen excludingApplications:exclude exceptingWindows:icons];
}

- (void)refreshDesktopIcons {
  if (!_iconIDs || _updatingIcons) return;
  NSMutableSet *pids = [NSMutableSet set];
  for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"]) {
    [pids addObject:@(app.processIdentifier)];
  }
  NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionAll, kCGNullWindowID));
  if (!windows) return;
  NSInteger level = CGWindowLevelForKey(kCGDesktopIconWindowLevelKey);
  NSMutableSet *ids = [NSMutableSet set];
  for (NSDictionary *window in windows) {
    if ([window[(id)kCGWindowLayer] integerValue] != level || ![pids containsObject:window[(id)kCGWindowOwnerPID]]) continue;
    NSNumber *number = window[(id)kCGWindowNumber];
    if (number) [ids addObject:number];
  }
  if ([_iconIDs isEqualToSet:ids]) return;
  _updatingIcons = YES;
  __weak ShatterRecording *recording = self;
  [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:NO
      completionHandler:^(SCShareableContent *content, NSError *failure) {
    dispatch_async(recorderQueue, ^{
      ShatterRecording *take = recording;
      if (!take || current != take || take->_finishing) return;
      take->_updatingIcons = NO;
      NSArray *icons = ShatterDesktopIcons(content, YES);
      NSSet *found = [NSSet setWithArray:[icons valueForKey:@"windowID"]];
      if (![found isEqualToSet:ids]) return;
      for (SCDisplay *screen in content.displays) {
        if (screen.displayID != [take.location[@"display"] unsignedIntValue]) continue;
        SCStream *stream = take.stream;
        SCContentFilter *filter = [take filterForDisplay:screen content:content icons:icons];
        if (!filter) return;
        take->_updatingIcons = YES;
        [stream updateContentFilter:filter completionHandler:^(NSError *problem) {
          dispatch_async(recorderQueue, ^{
            ShatterRecording *active = recording;
            if (!active || current != active || active.stream != stream) return;
            active->_updatingIcons = NO;
            if (!problem) active->_iconIDs = found;
          });
        }];
        break;
      }
    });
  }];
}

- (SCStreamConfiguration *)configure:(ShatterError)error {
  if (!shatter_resident() || !NSApp || !CGPreflightScreenCaptureAccess()) {
    *error = ScreenPermission();
    return nil;
  }
  BOOL microphone = [_options[@"microphone"] boolValue];
  if (microphone && [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) {
    *error = MicrophonePermission();
    return nil;
  }
  NSString *device = _options[@"microphone_id"];
  if (device && !ConnectedMicrophone(device)) return ShatterFail(error, @"not-found", @"The selected microphone is no longer connected.");
  if (microphone) _microphoneID = device ?: [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio].uniqueID;
  BOOL controls = [_options[@"controls"] ?: @YES boolValue];
  CGWindowID panel = controls ? StartBar(_identifier, YES, _options) : 0;
  if (controls && !panel) return ShatterFail(error, @"failed", @"Could not create the recording controls.");
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block SCShareableContent *content;
  __block NSError *failure;
  [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:NO completionHandler:^(SCShareableContent *list, NSError *problem) {
    content = list;
    failure = problem;
    dispatch_semaphore_signal(done);
  }];
  if (!ShatterVideoWait(done, 5, error)) return nil;
  if (!content) {
    *error = failure ?: ShatterRefusal(@"failed", @"Cannot list the screens.");
    return nil;
  }
  SCContentFilter *filter = nil;
  SCStreamConfiguration *config = [SCStreamConfiguration new];
  CGRect frame = CGRectZero;
  CGDirectDisplayID display = [_options[@"display"] unsignedIntValue];
  CGWindowID window = [_options[@"window"] unsignedIntValue];
  if (window) {
    for (SCWindow *item in content.windows) {
      if (item.windowID != window || !item.isOnScreen || item.owningApplication.processID == getpid()) continue;
      filter = [[SCContentFilter alloc] initWithDesktopIndependentWindow:item];
      frame = item.frame;
      config.ignoreShadowsSingleWindow = YES;
      _canShow = YES;
      break;
    }
    if (!filter) return ShatterFail(error, @"not-found", @"Choose a visible window outside Shatter.");
  } else {
    BOOL area = _options[@"w"] != nil;
    CGRect region = ShatterRect(_options);
    if (!display && !area) display = CGMainDisplayID();
    BOOL hide = [_options[@"hide_desktop_icons"] boolValue];
    NSArray *icons = ShatterDesktopIcons(content, hide);
    if (hide) _iconIDs = [NSSet setWithArray:[icons valueForKey:@"windowID"]];
    _controlWindow = panel;
    for (SCDisplay *screen in content.displays) {
      if (display && screen.displayID != display) continue;
      if (area && !CGRectContainsRect(screen.frame, region)) continue;
      display = screen.displayID;
      filter = [self filterForDisplay:screen content:content icons:icons];
      if (!_canShow && panel && !ShatterMain(^{ [recordPanel orderOut:nil]; }))
        return ShatterFail(error, @"failed", @"Could not hide the recording controls.");
      _displayFrame = screen.frame;
      _displayPixelsWide = CGDisplayPixelsWide(display);
      _displayPixelsHigh = CGDisplayPixelsHigh(display);
      frame = area ? region : screen.frame;
      if (area) config.sourceRect = CGRectOffset(region, -screen.frame.origin.x, -screen.frame.origin.y);
      break;
    }
    if (!filter) return ShatterFail(error, @"not-found", @"Choose a connected display or an area inside one display.");
  }
  CGFloat scale = MAX(1, filter.pointPixelScale);
  if (![_options[@"codec"] isEqual:@"hevc"]) scale = MIN(scale, MIN(4096 / frame.size.width, 2304 / frame.size.height));
  config.width = 2 * floor(frame.size.width * scale / 2);
  config.height = 2 * floor(frame.size.height * scale / 2);
  if (config.width < 2 || config.height < 2 || config.width * config.height > 36000000)
    return ShatterFail(error, @"usage", @"Choose a recording area between 2 pixels and 36 megapixels.");
  _bounds = frame;
  _location = @{@"x":@(frame.origin.x), @"y":@(frame.origin.y), @"scale":@(scale), @"display":@(display)};
  config.minimumFrameInterval = CMTimeMake(1, _fps);
  config.pixelFormat = kCVPixelFormatType_32BGRA;
  config.colorSpaceName = kCGColorSpaceITUR_709;
  config.showsCursor = [_options[@"pointer"] ?: @YES boolValue];
  config.showMouseClicks = [_options[@"clicks"] boolValue];
  config.capturesAudio = [_options[@"system_audio"] boolValue];
  config.excludesCurrentProcessAudio = YES;
  config.sampleRate = 48000;
  config.channelCount = 2;
  config.captureMicrophone = microphone;
  if (_microphoneID) config.microphoneCaptureDeviceID = _microphoneID;
  config.queueDepth = 4;
  config.shouldBeOpaque = YES;
  _config = config;
  SCStream *stream = [[SCStream alloc] initWithFilter:filter configuration:config delegate:self];
  dispatch_sync(recorderQueue, ^{ self.stream = stream; });
  NSError *cause = nil;
  if (![_stream addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:recorderQueue error:&cause]) { *error = cause; return nil; }
  if (config.capturesAudio && ![_stream addStreamOutput:self type:SCStreamOutputTypeAudio sampleHandlerQueue:recorderQueue error:&cause]) { *error = cause; return nil; }
  if (microphone && ![_stream addStreamOutput:self type:SCStreamOutputTypeMicrophone sampleHandlerQueue:recorderQueue error:&cause]) { *error = cause; return nil; }
  return config;
}

- (void)samplePointer:(double)elapsed {
  BOOL highlight = [_options[@"highlight"] boolValue];
  if (!highlight && (!_events || _truncated)) return;
  uint32_t count = _stream ? MouseDowns() : ([_options[@"clicks"] boolValue] ? (uint32_t)((elapsed + 2) / 4) : 0);
  BOOL click = _downs != count;
  if (!highlight && !click && elapsed < _nextPoint) return;
  _downs = count;
  int x = -1, y = -1;
  if (!_stream) {
    _front = elapsed < 10 ? 1 : 2;
    [_apps addObject:@"Sample"];
    if (_front == 2) [_apps addObject:@"Sample Preview"];
    x = lround((320 + 75 * sin(elapsed*M_PI/2) - _bounds.origin.x) * _pixels.width / _bounds.size.width);
    y = lround((180 - 75 * cos(elapsed*M_PI/2) - _bounds.origin.y) * _pixels.height / _bounds.size.height);
    if (x < 0 || y < 0 || x >= _pixels.width || y >= _pixels.height) x = y = -1;
  } else {
    if ((click || elapsed >= _nextWindow) && ((_events && !_truncated) || _options[@"window"])) {
      _nextWindow = elapsed + .25;
      CGWindowID target = [_options[@"window"] unsignedIntValue];
      NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
      _front = 0;
      for (NSDictionary *item in windows) {
        if ([item[(id)kCGWindowLayer] intValue] || [item[(id)kCGWindowOwnerPID] intValue] == getpid()) continue;
        CGWindowID wid = [item[(id)kCGWindowNumber] unsignedIntValue];
        NSString *owner = item[(id)kCGWindowOwnerName];
        if (!_front && owner.length) {
          [_apps addObject:owner];
          _front = [_apps indexOfObject:owner] + 1;
        }
        if (!target) break;
        if (wid == target) {
          CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)item[(id)kCGWindowBounds], &_bounds);
          break;
        }
      }
    }
    CGEventRef event = CGEventCreate(NULL);
    if (event) {
      CGPoint pos = CGEventGetLocation(event);
      CFRelease(event);
      if (CGRectContainsPoint(_bounds, pos)) {
        x = floor((pos.x - _bounds.origin.x) * _pixels.width / _bounds.size.width);
        y = floor((pos.y - _bounds.origin.y) * _pixels.height / _bounds.size.height);
      }
    }
  }
  if (highlight) {
    _highlightPoint = CGPointMake(x,y);
    _held = _stream ? CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonLeft) ||
        CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonRight) ||
        CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonCenter) :
        [_options[@"clicks"] boolValue] && fmod(elapsed,4) >= 2 && fmod(elapsed,4) < 3;
  }
  if (!_events || _truncated || (!click && elapsed < _nextPoint)) return;
  _nextPoint = elapsed + .05;
  NSArray *last = _events.lastObject;
  click = click && x >= 0;
  if (!click && last && [last[1] intValue] == x && [last[2] intValue] == y && [last[4] unsignedIntegerValue] == _front) return;
  if (_events.count >= 150000) { _truncated = YES; return; }
  [_events addObject:@[@(llround(elapsed * 1000)), @(x), @(y), @(click ? 1 : 0), @(_front)]];
}

- (double)elapsed {
  if (!CMTIME_IS_VALID(_origin)) return 0;
  BOOL waitingForMove = CMTIME_IS_VALID(_movedAt) && !_latest;
  double elapsed = CMTimeGetSeconds(CMTimeSubtract(_paused || waitingForMove ? _pauseTime : HostTime(), _origin));
  return MAX(0, _limit > 0 ? MIN(_limit, elapsed) : elapsed);
}

- (NSDictionary *)state:(BOOL)changed {
  if (_starting) {
    return @{@"active":@YES, @"state":_stopRequested ? @"stopping" : _countdown ? @"countdown" : @"starting", @"countdown":@(_countdown), @"changed":@(changed), @"discarded":_options[@"discarded"] ?: @"",
        @"recording":_identifier, @"path":_options[@"gif_out"] ?: _url.path, @"movie":_url.path, @"frames":@0, @"duration":@0,
        @"target":_options[@"target"] ?: @{}};
  }
  NSString *requested = [_options[@"encoders"] firstObject] ?: @"h264";
  NSString *used = _writer.encoder ?: requested;
  return @{@"format":_options[@"format"] ?: @"mp4", @"encoder":used, @"requested_codec":requested,
      @"fallback":@((BOOL)![requested isEqual:used]), @"active":@YES, @"state":_finishing ? @"finishing" : _paused ? @"paused" : @"recording", @"changed":@(changed),
      @"restart_pending":@(_restart), @"discard":@(_discard), @"discarded":_options[@"discarded"] ?: @"",
      @"controls":@(_canShow), @"recording":_identifier, @"path":_options[@"gif_out"] ?: _url.path, @"movie":_url.path,
      @"system_silence_ms":@(SilenceMillis(&_soundClock)), @"microphone_silence_ms":@(SilenceMillis(&_micClock)),
      @"skipped_frames":@(_skippedFrames), @"system_dropped_samples":@(_soundClock.dropped),
      @"microphone_dropped_samples":@(_micClock.dropped),
      @"source":_sample ? @"sample" : _audioOnly ? @"audio" : @"screen", @"duration":@([self elapsed]), @"limit":@(_limit),
      @"target":_options[@"target"] ?: @{},
      @"highlight":_options[@"highlight"] ?: @NO, @"hide_desktop_icons":_options[@"hide_desktop_icons"] ?: @NO,
      @"fps":@(_audioOnly ? 0 : _fps), @"frames":@(_frames), @"system_audio":@((BOOL)(_writer.sound != nil)), @"microphone":@((BOOL)(_writer.microphone != nil))};
}

- (void)refreshBar {
  int second = (int)[self elapsed];
  if (_shownSecond == second) return;
  _shownSecond = second;
  BOOL paused = _paused;
  CGRect area = paused && !_audioOnly && _stream && _options[@"w"] ? _bounds : CGRectZero;
  CGRect display = _displayFrame;
  NSDictionary *plan = _options[@"start_request"];
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    ShatterTrayRecording(self.identifier, second);
    if (![bar.session isEqual:self.identifier]) return;
    bar.plan = plan;
    if (bar.paused != paused || paused) ShowMoveArea(self.identifier,area,display);
    [bar showTime:second paused:paused];
  });
}

- (NSDictionary *)pause:(BOOL)pause {
  if (_finishing || _paused == pause) return [self state:NO];
  if (pause) {
    if (!CMTIME_IS_VALID(_movedAt) || _latest) _pauseTime = HostTime();
  } else {
    _resumeTime = HostTime();
    if (CMTIME_IS_VALID(_origin) && (!CMTIME_IS_VALID(_movedAt) || _latest)) {
      _origin = CMTimeAdd(_origin, CMTimeSubtract(_resumeTime, _pauseTime));
      _movedAt = kCMTimeInvalid;
    }
    _started = NSProcessInfo.processInfo.systemUptime;
    _blockedSince = 0;
    if (_stream && !_audioOnly) _downs = MouseDowns();
  }
  _paused = pause;
  _shownSecond = -1;
  [self refreshBar];
  return [self state:YES];
}

- (BOOL)displayChanged {
  CGDirectDisplayID display = [_location[@"display"] unsignedIntValue];
  return display && (!CGDisplayIsActive(display) || !CGRectEqualToRect(CGDisplayBounds(display), _displayFrame) ||
      CGDisplayPixelsWide(display) != _displayPixelsWide || CGDisplayPixelsHigh(display) != _displayPixelsHigh);
}

- (NSDictionary *)moveArea:(NSDictionary *)input error:(ShatterError)error {
  if (_starting || _finishing || !_paused) return ShatterFail(error, @"busy", @"Pause the recording before moving the area.");
  if (_audioOnly || !_options[@"w"]) return ShatterFail(error, @"refused", @"Start with an area to move it.");
  CGRect next = _bounds;
  next.origin = CGPointMake([input[@"x"] doubleValue],[input[@"y"] doubleValue]);
  if (!CGRectContainsRect(_displayFrame,next)) return ShatterFail(error, @"usage", @"Keep the whole area on the same display.");
  if ([input[@"dry"] boolValue]) return @{@"dry":@YES,@"changed":@NO,@"recording":_identifier};
  if (CGRectEqualToRect(next,_bounds)) return [self state:NO];
  if (_stream) {
    if ([self displayChanged]) {
      return ShatterFail(error, @"refused", @"The recording display changed. Stop to keep the take.");
    }
    CGRect previous = _config.sourceRect;
    _config.sourceRect = CGRectOffset(next,-_displayFrame.origin.x,-_displayFrame.origin.y);
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *issue;
    [_stream updateConfiguration:_config completionHandler:^(NSError *failure) {
      issue = failure;
      dispatch_semaphore_signal(done);
    }];
    if (!ShatterVideoWait(done,4,error)) {
      [self end:*error];
      return nil;
    }
    if (issue) {
      _config.sourceRect = previous;
      _shownSecond = -1;
      [self refreshBar];
      *error = RecordProblem(issue);
      return nil;
    }
    if (_latest) CVPixelBufferRelease(_latest);
    _latest = NULL;
    _movedAt = HostTime();
  }
  _firstMovedFrame = YES;
  _bounds = next;
  NSMutableDictionary *options = [_options mutableCopy];
  for (NSString *key in @[@"target",@"start_request"]) {
    NSMutableDictionary *value = [options[key] mutableCopy];
    if (!value) continue;
    value[@"x"] = input[@"x"];
    value[@"y"] = input[@"y"];
    options[key] = value;
  }
  options[@"x"] = input[@"x"];
  options[@"y"] = input[@"y"];
  _options = options;
  NSMutableDictionary *location = [_location mutableCopy] ?: [NSMutableDictionary dictionary];
  location[@"x"] = input[@"x"];
  location[@"y"] = input[@"y"];
  _location = location;
  _nextPoint = 0;
  _shownSecond = -1;
  [self refreshBar];
  return [self state:YES];
}

- (BOOL)isStarting { return _starting; }

- (NSDictionary *)finishTake:(BOOL)restart dry:(BOOL)dry error:(ShatterError)error {
  if (_audioOnly) return ShatterFail(error, @"refused", @"Stop the M4A to keep it in the save folder.");
  if (_starting || _finishing || !_frames) return ShatterFail(error, @"busy", @"Wait for the first frame or the current save.");
  if (dry) return @{@"dry":@YES,@"changed":@NO,@"recording":_identifier};
  _discard = YES;
  _restart = restart;
  return [self stop];
}

- (NSDictionary *)stop {
  if (_countdown) {
    dispatch_source_cancel(_timer);
    _timer = nil;
    NSDictionary *reply = CancelSetup(_identifier);
    current = nil;
    return reply;
  }
  if (_starting) {
    BOOL changed = !_stopRequested;
    _stopRequested = YES;
    return [self state:changed];
  }
  if (_finishing) {
    BOOL cancelled = _restart;
    _restart = NO;
    return [self state:cancelled];
  }
  [self end:nil];
  return [self state:YES];
}

- (void)stopStream {
  AVCaptureSession *voice = _voice;
  [_voiceOutput setSampleBufferDelegate:nil queue:nil];
  _voiceOutput = nil;
  _voice = nil;
  ShatterAudioTap *tap = _audioTap;
  _audioTap = nil;
  if (tap || voice) dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    [voice stopRunning];
    [tap stop];
  });
  if (_latest) {
    CVPixelBufferRelease(_latest);
    _latest = NULL;
  }
  SCStream *stream = _stream;
  BOOL muted = _muted;
  _muted = NO;
  BOOL system = [_options[@"system_audio"] boolValue], mic = [_options[@"microphone"] boolValue];
  if (stream) {
    [stream stopCaptureWithCompletionHandler:^(NSError *failure) {
      [stream removeStreamOutput:self type:SCStreamOutputTypeScreen error:nil];
      if (system) [stream removeStreamOutput:self type:SCStreamOutputTypeAudio error:nil];
      if (mic) [stream removeStreamOutput:self type:SCStreamOutputTypeMicrophone error:nil];
      if (muted) ShatterAfter(DISPATCH_TIME_NOW, ^{ ShatterMuteCues(NO); });
    }];
  } else if (muted) ShatterAfter(DISPATCH_TIME_NOW, ^{ ShatterMuteCues(NO); });
}

- (void)end:(NSError *)reason {
  if (_finishing) return;
  _finishing = YES;
  if (!_paused && (!CMTIME_IS_VALID(_movedAt) || _latest)) _pauseTime = HostTime();
  _paused = YES;
  _canShow = NO;
  FinishBar(_identifier, YES);
  double duration = [self elapsed];
  if (_videoBackpressure && _frames) _skippedFrames += MAX(0,(int64_t)ceil(duration*_fps - 1e-8) - _next);
  _movedAt = kCMTimeInvalid;
  if (_timer) {
    dispatch_source_cancel(_timer);
    _timer = nil;
  }
  [self stopStream];
  if (!_sample && _writer.file.status == AVAssetWriterStatusWriting && !reason) {
    int64_t soundEnd = llround(duration*_soundClock.rate);
    int64_t micEnd = llround(duration*_micClock.rate);
    if (!FillAudio(_writer.sound,&_soundClock,soundEnd) || !FillAudio(_writer.microphone,&_micClock,micEnd))
      reason = _writer.file.error ?: ShatterRefusal(@"failed", @"Could not finish the sound.");
    else if ((_writer.sound && !_soundClock.rate) || (_writer.microphone && !_micClock.rate))
      reason = ShatterRefusal(@"failed", @"A selected audio input did not send any sound.");
    else if (_soundClock.next < soundEnd || _micClock.next < micEnd)
      reason = ShatterRefusal(@"failed", @"The audio encoder could not finish the end of the take.");
  }
  NSDictionary *state = [self state:YES];
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSError *issue = nil;
    NSDictionary *result = nil;
    @try {
      if (self.writer.file.status == AVAssetWriterStatusFailed) {
        issue = self.writer.file.error;
      } else if (self->_audioOnly ? !self->_samples : !self->_frames) {
        [self.writer.file cancelWriting];
        issue = reason ?: ShatterRefusal(@"failed", self->_audioOnly ? @"No audio arrived." : @"No video frames arrived.");
      } else if (self.writer.file.status != AVAssetWriterStatusWriting) {
        issue = self.writer.file.error;
      } else if ([self.writer finish:ShatterVideoTime(duration > 0 ? duration : 1. / self->_fps) error:&issue]) {
        result = self->_audioOnly ? WrittenAudio(self.url, &issue) : ShatterWrittenVideo(self.url, &issue);
        if (result && self.options[@"gif_out"] && !reason) {
          NSMutableDictionary *gif = [self.options mutableCopy];
          gif[@"path"] = self.url.path;
          gif[@"out"] = self.options[@"gif_out"];
          int rate = [self.options[@"gif_fps"] ?: @(MIN(15,self->_fps)) intValue];
          double length = [result[@"duration"] doubleValue];
          if (length * rate > 18000) rate = MAX(1,(int)floor(18000 / length));
          gif[@"fps"] = @(rate);
          NSDictionary *animation = ShatterVideoGIF(gif, &issue);
          if (animation) result = animation;
          else if (!issue) issue = ShatterRefusal(@"failed", @"Could not finish the GIF.");
        }
      }
    } @catch (NSException *exception) {
      issue = ShatterRefusal(@"failed", @"Could not finish writing the recording.");
    }
    BOOL writerPending = [issue.domain isEqual:@"timeout"] && self.writer.file.status == AVAssetWriterStatusWriting;
    if (!result && !writerPending && (self->_audioOnly ? self->_samples > 0 : self->_frames > 0)) {
      NSError *unreadable = nil;
      result = self->_audioOnly ? WrittenAudio(self.url, &unreadable) : ShatterWrittenVideo(self.url, &unreadable);
      if (result && !issue && !reason) issue = ShatterRefusal(@"failed", @"Only the written fragments of this take could be kept.");
    }
    NSMutableDictionary *report = [state mutableCopy];
    [report addEntriesFromDictionary:self.location ?: @{}];
    if (result) [report addEntriesFromDictionary:result];
    else report[@"path"] = self.url.path;
    if (self.options[@"gif_out"] && [report[@"path"] isEqual:self.url.path]) {
      report[@"format"] = @"mp4";
      report[@"gif_fallback"] = @YES;
    }
    report[@"state"] = result ? @"saving" : @"failed";
    report[@"temporary"] = self.options[@"temporary"] ?: @NO;
    report[@"preview"] = self.options[@"front"] ?: @NO;
    if (issue || reason || !result) {
      NSError *problem = RecordProblem(reason ?: issue);
      NSString *code = [@[@"refused", @"timeout", @"conflict", @"permission", @"not-found"] containsObject:problem.domain] ? problem.domain : @"failed";
      report[result ? @"completion_code" : @"code"] = code;
      report[result ? @"completion_error" : @"error"] = problem.localizedDescription ?: @"Could not finish the recording.";
    }
    dispatch_async(recorderQueue, ^{
      if (current != self) return;
      if (result && self->_events) {
        recordTrace = @{@"events":self->_events, @"apps":self->_apps.array, @"truncated":@(self->_truncated),
                        @"burned":@((BOOL)(self.stream != nil && [self.options[@"pointer"] ?: @YES boolValue]))};
      }
      self.stream = nil;
      current = nil;
      report[@"restart_pending"] = @(self->_restart);
      lastRecording = [report copy];
      if (!result) RecordingNotice(self.identifier, @"Recording failed");
      if (self->_restart && self.options[@"start_request"]) report[@"restart"] = self.options[@"start_request"];
      ShatterEmit(@"record.ended", report);
    });
  });
}

- (CVPixelBufferRef)copyFrame:(double)seconds {
  BOOL highlight = [_options[@"highlight"] boolValue] && _highlightPoint.x >= 0;
  if (_stream && !highlight) return CVPixelBufferRetain(_latest);
  if (!_stream && !highlight && !_options[@"w"]) return ShatterDrawVideoFrame(_writer,seconds,ShatterSampleFrame);
  return ShatterDrawVideoFrame(_writer,seconds,^BOOL(CGContextRef ctx,double t) {
    size_t w = CGBitmapContextGetWidth(ctx), h = CGBitmapContextGetHeight(ctx);
    if (self.stream) {
      CVPixelBufferRef frame = self->_latest;
      if (CVPixelBufferGetWidth(frame) != w || CVPixelBufferGetHeight(frame) != h ||
          CVPixelBufferLockBaseAddress(frame,kCVPixelBufferLock_ReadOnly) != kCVReturnSuccess) return NO;
      const uint8_t *src = CVPixelBufferGetBaseAddress(frame);
      uint8_t *dst = CGBitmapContextGetData(ctx);
      for (size_t i = 0; i < h; i++) memcpy(dst+i*CGBitmapContextGetBytesPerRow(ctx),src+i*CVPixelBufferGetBytesPerRow(frame),4*w);
      CVPixelBufferUnlockBaseAddress(frame,kCVPixelBufferLock_ReadOnly);
    } else {
      CGContextSaveGState(ctx);
      if (self.options[@"w"]) {
        CGContextTranslateCTM(ctx,-self->_bounds.origin.x,CGRectGetMaxY(self->_bounds)-360);
        CGContextScaleCTM(ctx,640./w,360./h);
      }
      ShatterSampleFrame(ctx,t);
      CGContextRestoreGState(ctx);
    }
    if (highlight) {
      CGFloat r = MAX(8,28*w/self->_bounds.size.width);
      CGRect halo = CGRectMake(self->_highlightPoint.x-r,h-self->_highlightPoint.y-r,2*r,2*r);
      CGContextSetRGBFillColor(ctx,1,.78,0,.35);
      CGContextFillEllipseInRect(ctx,halo);
      CGContextSetRGBStrokeColor(ctx,1,self->_held ? .14 : .74,0,1);
      CGContextSetLineWidth(ctx,self->_held ? 5 : 2);
      CGContextStrokeEllipseInRect(ctx,halo);
    }
    return YES;
  });
}

- (BOOL)stopAfterSleep {
  if (_sample) return NO;
  int64_t offset;
  if (!SleepOffset(&offset)) return NO;
  if (_haveSleepOffset && offset > _sleepOffset && CMTimeGetSeconds(CMClockMakeHostTimeFromSystemUnits(offset - _sleepOffset)) > .25) {
    if (!_paused && CMTIME_IS_VALID(_lastAwake) && (!CMTIME_IS_VALID(_movedAt) || _latest)) {
      _pauseTime = _lastAwake;
      _paused = YES;
    }
    [self end:ShatterRefusal(@"failed", @"The Mac went to sleep. Start another recording.")];
    return YES;
  }
  _haveSleepOffset = YES;
  _sleepOffset = offset;
  _lastAwake = HostTime();
  return NO;
}

- (void)tick {
  if (_finishing || [self stopAfterSleep]) return;
  double now = NSProcessInfo.processInfo.systemUptime;
  if (!_sample && now >= _nextPermissionCheck) {
    _nextPermissionCheck = now + 1;
    if (_stream && !CGPreflightScreenCaptureAccess()) {
      [self end:ScreenPermission()];
      return;
    }
    if ([self displayChanged]) {
      [self end:ShatterRefusal(@"not-found", @"The recording display changed or disconnected. Choose the display again.")];
      return;
    }
    if (_writer.microphone && [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) {
      [self end:MicrophonePermission()];
      return;
    }
    if (_microphoneID && !ConnectedMicrophone(_microphoneID)) {
      [self end:ShatterRefusal(@"not-found", @"The recording microphone disconnected.")];
      return;
    }
    NSError *tapProblem = [_audioTap problem];
    if (tapProblem) {
      [self end:tapProblem];
      return;
    }
    if (_voice && !_voice.running) {
      [self end:ShatterRefusal(@"failed", @"The microphone stopped recording.")];
      return;
    }
    if (_stream) [self refreshDesktopIcons];
  }
  if (_writer.file.status == AVAssetWriterStatusFailed) {
    [self end:_writer.file.error];
    return;
  }
  if (now >= _nextSpaceCheck) {
    _nextSpaceCheck = now + 1;
    struct stat file;
    struct statfs space;
    if (lstat(_url.fileSystemRepresentation,&file) || !S_ISREG(file.st_mode) ||
        statfs(_url.fileSystemRepresentation,&space)) {
      [self end:ShatterRefusal(@"failed", @"The recording file is no longer available. Check the recording volume.")];
      return;
    }
    uint64_t reserve = 64ULL * 1024 * 1024 + 32ULL * (_frames + _samples/1024);
    if ((uint64_t)space.f_bavail * space.f_bsize <= reserve) {
      [self end:ShatterRefusal(@"failed", @"Recording stopped before the disk filled. Free space and check record status.")];
      return;
    }
    if ((uint64_t)file.st_size + reserve >= ShatterMovieByteLimit) {
      [self end:ShatterRefusal(@"refused", @"Recording stopped near the 32 GiB movie limit.")];
      return;
    }
  }
  if (_paused) return;
  if (!CMTIME_IS_VALID(_origin) || (!_audioOnly && _stream && !_latest)) {
    if (now - _started > 8)
      [self end:ShatterRefusal(@"timeout", _audioOnly ? @"No audio arrived." : @"No screen frame arrived. Check the selected display or window.")];
    return;
  }
  double elapsed = [self elapsed];
  if (!_sample && (!FillAudio(_writer.sound,&_soundClock,llround((elapsed-.25)*_soundClock.rate)) ||
      !FillAudio(_writer.microphone,&_micClock,llround((elapsed-.25)*_micClock.rate)))) {
    [self end:_writer.file.error ?: ShatterRefusal(@"failed", @"Could not keep sound in sync.")];
    return;
  }
  if (_sample && (_writer.sound || _writer.microphone)) {
    int64_t end = llround(elapsed*48000);
    while (_samples < end && (!_writer.sound || _writer.sound.readyForMoreMediaData) &&
        (!_writer.microphone || _writer.microphone.readyForMoreMediaData)) {
      int count = (int)MIN(1024,end-_samples);
      if ((_writer.sound && !SampleSound(_writer.sound,2,_samples,count)) ||
          (_writer.microphone && !SampleSound(_writer.microphone,1,_samples,count))) {
        [self end:_writer.file.error ?: ShatterRefusal(@"failed", @"Could not generate the audio sample.")];
        return;
      }
      _samples += count;
    }
    if (now - _started > 8 && end - _samples > 8 * 48000) {
      [self end:ShatterRefusal(@"timeout", @"The audio encoder stopped accepting samples.")];
      return;
    }
  }
  int64_t frameLimit = MAX(1,(int64_t)ceil(_limit * _fps - 1e-8));
  if (_limit > 0 && elapsed >= _limit && (_audioOnly ? _samples > 0 : _next >= frameLimit) &&
      (!_sample || (!_writer.sound && !_writer.microphone) || _samples >= llround(_limit*48000))) {
    [self end:nil];
    return;
  }
  BOOL stalled = (_limit > 0 && elapsed >= _limit) || (!_audioOnly && !_writer.video.readyForMoreMediaData) ||
      (_soundClock.rate && elapsed - (double)_soundClock.next/_soundClock.rate > 1) ||
      (_micClock.rate && elapsed - (double)_micClock.next/_micClock.rate > 1);
  if (!stalled) _blockedSince = 0;
  else if (!_blockedSince) _blockedSince = now;
  else if (now - _blockedSince > 8) {
    [self end:ShatterRefusal(@"timeout", @"The recording encoder stopped accepting data.")];
    return;
  }
  [self refreshBar];
  if (_audioOnly) {
    if (!_samples && now - _started > 8) [self end:ShatterRefusal(@"timeout", @"No audio arrived.")];
    return;
  }
  [self samplePointer:elapsed];
  int64_t tick = floor(elapsed * _fps + 1e-7);
  if (_limit > 0) tick = MIN(tick, frameLimit - 1);
  if (tick < _next) return;
  if (!_writer.video.readyForMoreMediaData) {
    _videoBackpressure = YES;
    return;
  }
  int64_t index = _sample || _firstMovedFrame || !_frames ? _next : tick;
  CVPixelBufferRef image = [self copyFrame:(double)index / _fps];
  NSError *failure = nil;
  CMTime at = CMTimeMake(index, _fps);
  BOOL lastAtLimit = _limit > 0 && index + 1 == frameLimit && CMTimeCompare(ShatterVideoTime(_limit),at) > 0;
  BOOL ok = image && (lastAtLimit ? ShatterWriteFrame(_writer.video,image,at,ShatterVideoTime(_limit),&failure) :
      [_writer append:image time:at error:&failure]);
  if (image) CVPixelBufferRelease(image);
  if (!ok) {
    [self end:failure ?: _writer.file.error ?: ShatterRefusal(@"failed", @"Could not make a video frame.")];
    return;
  }
  _frames++;
  if (_videoBackpressure && index > _next) _skippedFrames += index - _next;
  _videoBackpressure = NO;
  _firstMovedFrame = NO;
  _next = index + 1;
}

- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
  if (_stopRequested || _finishing || current != self || stream != _stream || !CMSampleBufferDataIsReady(sample)) return;
  if (!ShatterCallback(^{ [self receiveStreamSample:sample type:type]; })) {
    NSError *failure = ShatterRefusal(@"failed", @"Could not process the capture sample.");
    if (_starting) _startupFailure = failure;
    else [self end:failure];
  }
}

- (void)receiveStreamSample:(CMSampleBufferRef)sample type:(SCStreamOutputType)type {
  CMTime stamp = CMSampleBufferGetPresentationTimeStamp(sample);
  if (!CMTIME_IS_NUMERIC(stamp)) return;
  if (type == SCStreamOutputTypeScreen) {
    if (!_starting && [self stopAfterSleep]) return;
    if (_paused && !CMTIME_IS_VALID(_movedAt)) return;
    if ((CMTIME_IS_VALID(_resumeTime) && CMTimeCompare(stamp,_resumeTime) < 0) ||
        (CMTIME_IS_VALID(_movedAt) && CMTimeCompare(stamp,_movedAt) < 0) ||
        (CMTIME_IS_VALID(_lastScreen) && CMTimeCompare(stamp,_lastScreen) <= 0)) return;
    NSArray *attachments = (__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample, false);
    NSNumber *status = attachments.firstObject[SCStreamFrameInfoStatus];
    if (!status || (status.integerValue != SCFrameStatusComplete && status.integerValue != SCFrameStatusStarted)) return;
    CVPixelBufferRef frame = CMSampleBufferGetImageBuffer(sample);
    if (!frame) return;
    if (CVPixelBufferGetWidth(frame) != (size_t)_pixels.width || CVPixelBufferGetHeight(frame) != (size_t)_pixels.height) {
      NSError *changed = ShatterRefusal(@"failed", @"The recording size changed. Start another recording at the new size.");
      if (_starting) _startupFailure = changed;
      else [self end:changed];
      return;
    }
    _lastScreen = stamp;
    if (_latest) CVPixelBufferRelease(_latest);
    _latest = CVPixelBufferRetain(frame);
    if (_paused) return;
    if (CMTIME_IS_VALID(_movedAt)) {
      _resumeTime = stamp;
      if (CMTIME_IS_VALID(_origin)) _origin = CMTimeAdd(_origin, CMTimeSubtract(_resumeTime, _pauseTime));
      _movedAt = kCMTimeInvalid;
    }
    if (!CMTIME_IS_VALID(_origin)) {
      _origin = stamp;
      if (!_starting) [self tick];
    }
    return;
  }
  [self appendAudio:sample stamp:stamp track:type == SCStreamOutputTypeAudio ? _writer.sound : _writer.microphone];
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)sample fromConnection:(AVCaptureConnection *)connection {
  if (current != self || _starting || _finishing || output != _voiceOutput) return;
  CMClockRef clock = _voice.synchronizationClock;
  CMTime time = CMSampleBufferGetPresentationTimeStamp(sample);
  if (clock) time = CMSyncConvertTime(time, clock, CMClockGetHostTimeClock());
  CMTime stamp = time;
  if (!ShatterCallback(^{ [self appendAudio:sample stamp:stamp track:self.writer.microphone]; }))
    [self end:ShatterRefusal(@"failed", @"Could not process the microphone sample.")];
}

- (void)appendAudio:(CMSampleBufferRef)sample stamp:(CMTime)stamp track:(AVAssetWriterInput *)track {
  if (_stopRequested || _starting || _finishing || !CMTIME_IS_NUMERIC(stamp) || !track || [self stopAfterSleep]) return;
  if (_paused ? CMTimeCompare(stamp,_pauseTime) >= 0 : CMTIME_IS_VALID(_movedAt)) return;
  if (_audioOnly && !_paused && !CMTIME_IS_VALID(_origin))
    _origin = CMTIME_IS_VALID(_resumeTime) ? CMTimeMaximum(stamp,_resumeTime) : stamp;
  if (!CMTIME_IS_VALID(_origin)) return;
  CMTime boundary = CMTIME_IS_VALID(_resumeTime) ? CMTimeMaximum(_origin,_resumeTime) : _origin;
  CMTime sampleEnd = CMTimeAdd(stamp,CMSampleBufferGetDuration(sample));
  if (CMTIME_IS_NUMERIC(sampleEnd) && CMTimeCompare(sampleEnd,boundary) <= 0) return;
  RecordingClock *clock = track == _writer.sound ? &_soundClock : &_micClock;
  CMAudioFormatDescriptionRef desc = CMSampleBufferGetFormatDescription(sample);
  const AudioStreamBasicDescription *pcm = desc ? CMAudioFormatDescriptionGetStreamBasicDescription(desc) : NULL;
  if (!pcm || pcm->mFormatID != kAudioFormatLinearPCM || !(pcm->mSampleRate >= 1 && pcm->mSampleRate <= 384000) ||
      (clock->format && !CMAudioFormatDescriptionEqual(clock->format.formatDescription,desc,kCMAudioFormatDescriptionMask_StreamBasicDescription,NULL))) {
    [self end:ShatterRefusal(@"failed", @"The audio input format changed. Start another recording.")];
    return;
  }
  if (!clock->format) {
    clock->format = [[AVAudioFormat alloc] initWithCMAudioFormatDescription:desc];
    if (!clock->format) {
      [self end:ShatterRefusal(@"failed", @"Could not read the audio input format.")];
      return;
    }
    clock->rate = (int32_t)llround(pcm->mSampleRate);
  }
  int64_t start = CMTimeConvertScale(CMTimeSubtract(stamp,_origin),clock->rate,kCMTimeRoundingMethod_Default).value;
  int64_t first = MAX(start,CMTimeConvertScale(CMTimeSubtract(boundary,_origin),clock->rate,kCMTimeRoundingMethod_Default).value);
  int64_t end = start + CMSampleBufferGetNumSamples(sample);
  if (_paused) end = MIN(end,CMTimeConvertScale(CMTimeSubtract(_pauseTime,_origin),clock->rate,kCMTimeRoundingMethod_Default).value);
  if (_limit > 0) end = MIN(end,llround(_limit * clock->rate));
  if (end <= clock->next || first >= end) return;
  int64_t earliest = first - MIN(clock->rate/2,32768);
  BOOL ok = FillAudio(track,clock,earliest);
  int64_t keep = MAX(first,clock->next);
  int count = (int)(end-keep);
  if (ok && clock->next >= earliest && track.readyForMoreMediaData) {
    int lead = (int)MAX(0,first-clock->next);
    int offset = (int)(keep-start);
    ok = WritePCM(track,clock,sample,offset,count,lead);
    if (ok) _samples += count;
  } else if (ok) clock->dropped += count;
  if (!ok) [self end:_writer.file.error ?: ShatterRefusal(@"failed", @"Could not record the audio track.")];
}

- (void)streamDidBecomeInactive:(SCStream *)stream {
  dispatch_async(recorderQueue, ^{
    if (current != self || stream != self.stream || !self.options[@"window"]) return;
    NSError *missing = ShatterRefusal(@"not-found", @"The recording window is no longer available.");
    if (self->_starting) self->_startupFailure = missing;
    else [self end:missing];
  });
}

- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
  dispatch_async(recorderQueue, ^{
    if (current != self || stream != self.stream || self->_finishing) return;
    NSError *reason = error;
    if (!CGPreflightScreenCaptureAccess()) reason = ScreenPermission();
    else if ([error.domain isEqual:SCStreamErrorDomain]) {
      if (error.code == SCStreamErrorUserStopped && !self->_starting) reason = nil;
      if (error.code == SCStreamErrorNoCaptureSource)
        reason = ShatterRefusal(@"not-found", @"The recording source is no longer available.");
    }
    if (self->_starting) self->_startupFailure = reason;
    else [self end:reason];
  });
}

- (void)countDown {
  if (current != self || !_countdown) return;
  ShowCountdown(_identifier, --_countdown);
  if (_countdown) return;
  dispatch_source_cancel(_timer);
  _timer = nil;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSError *failure = nil;
    [self begin:self.options error:&failure];
  });
}

- (NSDictionary *)startCountdown:(int)seconds {
  if ([_options[@"controls"] ?: @YES boolValue] && NSApp && !StartBar(_identifier, !_sample, _options)) {
    current = nil;
    FinishBar(_identifier, NO);
    return nil;
  }
  _countdown = seconds;
  ShowCountdown(_identifier, seconds);
  _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, recorderQueue);
  dispatch_source_set_timer(_timer, dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC), NSEC_PER_SEC, NSEC_PER_MSEC);
  dispatch_source_set_event_handler(_timer, ^{ [self countDown]; });
  dispatch_resume(_timer);
  return [self state:YES];
}

- (NSDictionary *)start:(NSDictionary *)options error:(ShatterError)error {
  _options = options;
  _audioOnly = [options[@"format"] isEqual:@"m4a"];
  _sample = [options[@"source"] isEqual:@"sample"];
  _identifier = NSUUID.UUID.UUIDString;
  _fps = [options[@"fps"] ?: @30 intValue];
  _limit = [options[@"duration"] doubleValue];
  _url = ShatterVideoOutput(options, error);
  if (!_url) return nil;
  if (_fps < 1 || _fps > 120 || _limit < 0 || _limit > ShatterMovieSeconds || !isfinite(_limit))
    return ShatterFail(error, @"usage", @"Use 1–120 fps and a positive duration.");
  for (NSString *key in @[@"controls", @"system_audio", @"microphone"]) {
    if (options[key] && ![options[key] isKindOfClass:NSNumber.class])
      return ShatterFail(error, @"usage", @"Use true or false for recording controls and audio.");
  }
  int seconds = [options[@"countdown"] intValue];
  if (seconds < 0 || seconds > 30) return ShatterFail(error, @"usage", @"Use a countdown from 0 to 30 seconds.");
  __block NSDictionary *reply;
  __block NSError *failure;
  dispatch_sync(recorderQueue, ^{
    if (options[@"setup_id"] && ![setupState[@"recording"] isEqual:options[@"setup_id"]]) {
      failure = ShatterRefusal(@"conflict", @"Those controls have closed.");
      return;
    }
    BOOL saving = [lastRecording[@"state"] isEqual:@"saving"];
    BOOL replacing = options[@"prior"] && saving && [lastRecording[@"recording"] isEqual:options[@"prior"]];
    BOOL blocked = setupState && !options[@"setup_id"];
    if (!blocked && replacing && ![lastRecording[@"restart_pending"] boolValue]) {
      reply = @{@"cancelled":@YES,@"changed":@NO};
      return;
    }
    if (blocked || current || (options[@"prior"] ? !replacing : saving)) {
      failure = ShatterRefusal(@"busy", @"Stop the current recording and wait for it to finish.");
      return;
    }
    if (replacing) {
      recordTrace = nil;
      FinishBar(options[@"prior"], NO);
    }
    if (setupState) {
      FinishBar(setupState[@"recording"], NO);
      setupState = nil;
    }
    self->_starting = YES;
    current = self;
    ShatterAfter(DISPATCH_TIME_NOW, ^{
      if (bar.stopped) CloseRecordingBar();
      ShatterTrayRecording(self.identifier, 0);
    });
    if (seconds) reply = [self startCountdown:seconds];
  });
  if (failure) { *error = failure; return nil; }
  if (seconds && !reply) return ShatterFail(error, @"failed", @"Could not create the countdown.");
  return reply ?: [self begin:options error:error];
}

- (NSDictionary *)begin:(NSDictionary *)options error:(ShatterError)error {
  __block BOOL cancelled;
  dispatch_sync(recorderQueue, ^{ cancelled = self->_stopRequested; });
  BOOL ready = NO;
  __block NSDictionary *reply;
  @try {
    BOOL audio = !_sample && ([options[@"system_audio"] boolValue] || [options[@"microphone"] boolValue]);
    if (!cancelled) {
      if (audio) _muted = ShatterMain(^{ ShatterMuteCues(YES); });
      if (audio && !_muted) *error = ShatterRefusal(@"failed", @"Could not silence recording cues.");
      else ready = [self prepare:options error:error];
    }
  } @catch (NSException *exception) {
    *error = ShatterRefusal(@"failed", @"Could not prepare the recording.");
  } @finally {
    dispatch_sync(recorderQueue, ^{
      cancelled = self->_stopRequested;
      if (ready && !self->_stopRequested && !self->_startupFailure) {
        self->_starting = NO;
        if (!ShatterCallback(^{ reply = [self activate]; }))
          self->_startupFailure = ShatterRefusal(@"failed", @"Could not activate the recording.");
      }
      if (!reply) {
        [self stopStream];
        self.stream = nil;
        if (self.writer.file.status == AVAssetWriterStatusWriting) [self.writer.file cancelWriting];
        if (self.writer.encoder) [NSFileManager.defaultManager removeItemAtURL:self.url error:nil];
        FinishBar(self.identifier, NO);
        if (self->_stopRequested) lastRecording = @{@"state":@"idle", @"recording":self.identifier, @"cancelled":@YES};
        else if ([options[@"countdown"] intValue]) {
          NSError *failure = RecordProblem(*error ?: self->_startupFailure);
          NSString *code = [@[@"refused",@"timeout",@"conflict",@"permission",@"not-found"] containsObject:failure.domain] ? failure.domain : @"failed";
          lastRecording = @{@"state":@"failed",@"recording":self.identifier,@"code":code,@"error":failure.localizedDescription ?: @"Could not start the recording."};
        }
        current = nil;
      }
    });
  }
  if (!reply && cancelled) return ShatterFail(error, @"refused", @"The recording was stopped before it started.");
  if (!reply) *error = RecordProblem(*error ?: _startupFailure);
  return reply;
}

- (BOOL)prepare:(NSDictionary *)options error:(ShatterError)error {
  int w = [options[@"sample_width"] ?: @640 intValue], h = w * 9 / 16;
  if (!_sample && !_audioOnly) {
    SCStreamConfiguration *config = [self configure:error];
    if (!config) return NO;
    w = (int)config.width;
    h = (int)config.height;
  } else if (_sample) {
    _displayFrame = CGRectMake(0,0,640,360);
    _bounds = options[@"w"] ? ShatterRect(options) : _displayFrame;
    if (options[@"w"]) {
      w = _bounds.size.width;
      h = _bounds.size.height;
      _location = @{@"x":options[@"x"],@"y":options[@"y"]};
    }
  }
  __block BOOL cancelled;
  dispatch_sync(recorderQueue, ^{ cancelled = self->_stopRequested; });
  if (cancelled) return NO;
  _pixels = CGSizeMake(w, h);
  if (!_audioOnly && !options[@"gif_out"]) {
    _events = [NSMutableArray array];
    _apps = [NSMutableOrderedSet orderedSet];
  }
  _writer = [ShatterWriter new];
  if (![_writer open:_url width:w height:h fps:_fps options:options live:YES error:error]) return NO;
  if (_audioOnly && !_sample) return [self startAudio:error];
  if (_stream) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *failure;
    SCStream *stream = _stream;
    __weak ShatterRecording *recording = self;
    [stream startCaptureWithCompletionHandler:^(NSError *problem) {
      failure = problem;
      dispatch_semaphore_signal(done);
      if (!problem) dispatch_async(recorderQueue, ^{
        if (!current || current != recording) [stream stopCaptureWithCompletionHandler:nil];
      });
    }];
    if (!ShatterVideoWait(done, 8, error)) return NO;
    if (failure) {
      *error = CGPreflightScreenCaptureAccess() ? failure : ScreenPermission();
      return NO;
    }
  }
  return YES;
}

- (BOOL)startAudio:(ShatterError)error {
  if ((*error = ShatterLiveRestriction())) return NO;
  if (!shatter_resident() || !NSApp) return ShatterFail(error, @"refused", @"Start recording through the resident request socket.");
  if ([_options[@"controls"] ?: @YES boolValue]) _canShow = StartBar(_identifier, YES, _options) != 0;
  if (_writer.sound) {
    _audioTap = [ShatterAudioTap new];
    __weak ShatterRecording *recording = self;
    return [_audioTap start:^(CMSampleBufferRef sample, CMTime stamp) {
      ShatterRecording *take = recording;
      if (!take || current != take || take->_starting || take->_finishing) return;
      if (!ShatterCallback(^{ [take appendAudio:sample stamp:stamp track:take.writer.sound]; }))
        [take end:ShatterRefusal(@"failed", @"Could not process the system audio sample.")];
    } error:error];
  }
  if ([AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) {
    *error = MicrophonePermission();
    return NO;
  }
  NSString *identifier = _options[@"microphone_id"];
  AVCaptureDevice *device = identifier ? [AVCaptureDevice deviceWithUniqueID:identifier] : [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
  if (!device.connected) return ShatterFail(error, @"not-found", @"Choose a connected microphone.");
  _microphoneID = device.uniqueID;
  NSError *failure = nil;
  AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&failure];
  if (!input) {
    *error = failure;
    return NO;
  }
  _voice = [AVCaptureSession new];
  _voiceOutput = [AVCaptureAudioDataOutput new];
  if (![_voice canAddInput:input] || ![_voice canAddOutput:_voiceOutput])
    return ShatterFail(error, @"failed", @"Could not connect the microphone.");
  [_voice addInput:input];
  [_voice addOutput:_voiceOutput];
  [_voiceOutput setSampleBufferDelegate:self queue:recorderQueue];
  [_voice startRunning];
  if (!_voice.running) return ShatterFail(error, @"failed", @"Could not start the microphone.");
  return YES;
}

- (NSDictionary *)activate {
  if (_sample) _origin = HostTime();
  else {
    _haveSleepOffset = SleepOffset(&_sleepOffset);
    _lastAwake = HostTime();
    if (!_audioOnly) _downs = MouseDowns();
  }
  _started = NSProcessInfo.processInfo.systemUptime;
  BOOL controls = [_options[@"controls"] ?: @YES boolValue];
  _canShow = _canShow && controls;
  if (!_canShow && NSApp && controls && !StartBar(_identifier, NO, _options)) {
    _startupFailure = ShatterRefusal(@"failed", @"Could not create the recording controls.");
    return nil;
  }
  if (controls) ShatterAfter(DISPATCH_TIME_NOW, ^{
    if ([bar.session isEqual:self.identifier]) [bar showTime:0 paused:NO];
  });
  _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, recorderQueue);
  dispatch_source_set_timer(_timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / (_fps * 2), NSEC_PER_MSEC);
  dispatch_source_set_event_handler(_timer, ^{
    @autoreleasepool {
      if (!ShatterCallback(^{ [self tick]; })) [self end:ShatterRefusal(@"failed", @"Could not process the recording frame.")];
    }
  });
  dispatch_resume(_timer);
  return [self state:YES];
}
@end

static ShatterRecording *ActiveRecording(NSDictionary *input, ShatterError error) {
  if (input[@"recording"] && ![current.identifier isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"That recording ended.");
  if (!current) return ShatterFail(error, @"not-running", @"Start a recording first.");
  return current;
}

static void RecordOp(NSString *name, ShatterOp operation) {
  ShatterRegister(name, ^NSDictionary *(NSDictionary *input, ShatterError error) {
    __block NSDictionary *reply = nil;
    __block NSError *failure = nil;
    dispatch_sync(recorderQueue, ^{
      @try {
        reply = operation(input, &failure);
      } @catch (NSException *exception) {
        failure = ShatterRefusal(@"failed", exception.reason ?: @"Recording failed.");
      }
    });
    if (failure) *error = failure;
    return reply;
  });
}

void ShatterOpenRecord(void) {
  dispatch_queue_attr_t work = dispatch_queue_attr_make_with_autorelease_frequency(DISPATCH_QUEUE_SERIAL, DISPATCH_AUTORELEASE_FREQUENCY_WORK_ITEM);
  recorderQueue = dispatch_queue_create("si.wlkr.shatter.record", work);
  ShatterRegister(@"record.inputs", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *device = input[@"microphone_id"];
    if (!device) return ShatterRecordingInputs();
    if (!ConnectedMicrophone(device)) return ShatterFail(error, @"not-found", @"Choose a connected microphone from record inputs.");
    return @{@"connected":@YES};
  });
  ShatterRegisterMain(@"record.shot", BarShot);
  ShatterRegister(@"record.start", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![input[@"source"] isEqual:@"sample"] && (*error = ShatterLiveRestriction())) return nil;
    if (NSThread.isMainThread) return ShatterFail(error, @"refused", @"Start recording through the resident request socket.");
    return [[ShatterRecording new] start:input error:error];
  });
  RecordOp(@"record.setup", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    BOOL sample = [input[@"source"] isEqual:@"sample"];
    if (!sample && (*error = ShatterLiveRestriction())) return nil;
    if (input[@"setup_id"] && ![setupState[@"recording"] isEqual:input[@"setup_id"]])
      return ShatterFail(error, @"conflict", @"Those controls have closed.");
    if (current || [lastRecording[@"state"] isEqual:@"saving"] || (setupState && !input[@"setup_id"]))
      return ShatterFail(error, @"busy", @"Finish the current recording or setup first.");
    BOOL changed = ![setupState[@"plan"] isEqual:input[@"start_request"]];
    NSString *identifier = input[@"setup_id"] ?: NSUUID.UUID.UUIDString;
    if (changed && (!NSApp || !StartBar(identifier, !sample && [input[@"front"] boolValue], input)))
      return ShatterFail(error, @"failed", @"Could not create the recording controls.");
    setupState = @{@"state":@"setup",@"active":@YES,@"recording":identifier,@"plan":input[@"start_request"],
        @"target":input[@"target"],@"changed":@NO};
    NSMutableDictionary *reply = [setupState mutableCopy];
    reply[@"changed"] = @(changed);
    return reply;
  });
  RecordOp(@"record.state", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (setupState) return setupState;
    if (current) return [current state:NO];
    NSMutableDictionary *state = [lastRecording mutableCopy] ?: [@{@"state":@"idle"} mutableCopy];
    state[@"changed"] = @NO;
    state[@"active"] = @([state[@"state"] isEqual:@"saving"]);
    return state;
  });
  RecordOp(@"record.move", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return [ActiveRecording(input,error) moveArea:input error:error];
  });
  RecordOp(@"record.pause", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    ShatterRecording *take = ActiveRecording(input,error);
    if (!take) return nil;
    if ([take isStarting])
      return ShatterFail(error, @"busy", @"Wait for the recording to finish starting.");
    return [take pause:[input[@"paused"] ?: @YES boolValue]];
  });
  RecordOp(@"record.stop", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (setupState) {
      if (input[@"recording"] && ![setupState[@"recording"] isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"Those controls have closed.");
      if (![input[@"ask"] isEqual:@"record.stop"]) return ShatterFail(error, @"busy", @"Start the recording first.");
      NSString *identifier = setupState[@"recording"];
      setupState = nil;
      return CancelSetup(identifier);
    }
    BOOL restart = [input[@"ask"] isEqual:@"record.restart"];
    if (restart || [input[@"ask"] isEqual:@"record.discard"]) {
      ShatterRecording *take = ActiveRecording(input,error);
      return take ? [take finishTake:restart dry:[input[@"dry"] boolValue] error:error] : nil;
    }
    if (!current && [lastRecording[@"state"] isEqual:@"saving"] && [lastRecording[@"restart_pending"] boolValue] &&
        (!input[@"recording"] || [lastRecording[@"recording"] isEqual:input[@"recording"]])) {
      NSMutableDictionary *stopped = [lastRecording mutableCopy];
      stopped[@"restart_pending"] = @NO;
      lastRecording = stopped;
      return @{@"changed":@YES,@"state":@"saving",@"recording":lastRecording[@"recording"]};
    }
    if (!current && ([lastRecording[@"state"] isEqual:@"saving"] || [lastRecording[@"recording"] isEqual:input[@"recording"]])) {
      return @{@"changed":@NO, @"state":lastRecording[@"state"], @"recording":lastRecording[@"recording"]};
    }
    if (!current && !input[@"recording"]) return @{@"changed":@NO, @"state":lastRecording[@"state"] ?: @"idle"};
    return [ActiveRecording(input,error) stop];
  });
  RecordOp(@"record.trace", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return [lastRecording[@"recording"] isEqual:input[@"recording"]] ? recordTrace ?: @{} : @{};
  });
  RecordOp(@"record.saved", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![lastRecording[@"recording"] isEqual:input[@"recording"]]) return @{@"changed":@NO};
    if ([lastRecording[@"state"] isEqual:@"saving"]) {
      if ([input[@"state"] isEqual:@"failed"]) {
        NSString *message = input[@"capture"] ? @"Recording interrupted" : @"Couldn’t save recording";
        if (input[@"capture"] && [input[@"format"] isEqual:@"mp4"] && [input[@"gif_fallback"] boolValue])
          message = @"GIF failed · MP4 kept";
        RecordingNotice(input[@"recording"], message);
      } else if ([input[@"system_dropped_samples"] longLongValue] || [input[@"microphone_dropped_samples"] longLongValue])
        RecordingNotice(input[@"recording"], @"Recording saved · sound skipped");
      else if ([input[@"skipped_frames"] longLongValue])
        RecordingNotice(input[@"recording"], @"Recording saved · frames skipped");
      else FinishBar(input[@"recording"], NO);
    }
    recordTrace = nil;
    NSMutableDictionary *completed = [input mutableCopy];
    [completed removeObjectsForKeys:@[@"event", @"temporary", @"preview", @"completion_code", @"completion_error", @"restart", @"restart_pending"]];
    if (completed[@"capture"] || [completed[@"format"] isEqual:@"m4a"] || [completed[@"discard"] boolValue]) [completed removeObjectForKey:@"movie"];
    lastRecording = completed;
    return @{@"changed":@YES};
  });
}
