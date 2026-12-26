#import "motion.h"
#import "image.h"
#import <AudioToolbox/AudioToolbox.h>
#import <sys/stat.h>

static NSSound *playing;
static NSUInteger audioStreams;

void ShatterMuteCues(BOOL mute) {
  if (mute) {
    audioStreams++;
    [playing stop];
    playing = nil;
  } else if (audioStreams) audioStreams--;
}

static double Tap(double t, double frequency, double noise) {
  if (t < 0) return 0;
  double body = sin(2*M_PI*frequency*t)*exp(-235*t);
  double click = (noise + .45*sin(2*M_PI*frequency*3.71*t))*exp(-660*t);
  return (body + click)*(1-exp(-9500*t));
}

static NSMutableData *Wave(int count) {
  uint32_t header[] = {0x46464952, 36+count*2, 0x45564157, 0x20746d66, 16, 0x10001, 48000, 96000, 0x100002, 0x61746164, count*2};
  NSMutableData *wave = [NSMutableData dataWithLength:sizeof(header)+2*count];
  memcpy(wave.mutableBytes,header,sizeof(header));
  return wave;
}

static void MeasureWave(NSMutableData *wave, double gain, NSMutableDictionary *levels) {
  int count = (int)((wave.length-44)/2);
  int16_t *samples = (int16_t *)((char *)wave.mutableBytes+44);
  double sum = 0, peak = 0;
  for (int i=0; i<count; i++) {
    samples[i] = lrint(gain*samples[i]);
    double sample = samples[i]/32768.;
    sum += sample*sample;
    peak = MAX(peak,fabs(sample));
  }
  levels[@"duration_ms"] = @(count/48.);
  levels[@"peak_dbfs"] = @(20*log10(MAX(peak,1e-6)));
  levels[@"rms_dbfs"] = @(10*log10(MAX(sum/count,1e-12)));
}

static NSData *Cue(NSString *name, double gain, NSMutableDictionary *levels) {
  BOOL shutter = [name isEqual:@"shutter"], confirm = [name isEqual:@"confirm"];
  int ms = shutter ? 68 : confirm ? 84 : 114;
  int count = ms*48;
  NSMutableData *wave = Wave(count);
  int16_t *samples = (int16_t *)((char *)wave.mutableBytes+44);
  uint32_t seed = 1701;
  double previous = 0;
  for (int i=0; i<count; i++) {
    double t = i / 48000., value;
    if (shutter) {
      seed = 1664525u*seed + 1013904223u;
      double noise = (double)seed/UINT32_MAX - .5;
      double high = noise - previous;
      previous = noise;
      value = .68*Tap(t, 885, high) + Tap(t-.019, 435, high) + .21*Tap(t-.024, 1260, high);
    } else {
      double phase = confirm ? 610*t+860*t*t : 194*t-360*t*t;
      value = (sin(2*M_PI*phase)+.17*sin(4*M_PI*phase))*(1-exp(-680*t))*exp(-(confirm ? 68 : 47)*t);
    }
    samples[i] = lrint(10000*value*MIN(1.,(count-1-i)/240.));
  }
  MeasureWave(wave,gain,levels);
  return wave;
}

static OSStatus CueBytes(void *context, SInt64 offset, UInt32 count, void *buffer, UInt32 *actual) {
  NSData *data = (__bridge NSData *)context;
  *actual = 0;
  if (offset < 0 || (uint64_t)offset > data.length) return kAudioFilePositionError;
  *actual = (UInt32)MIN(count, data.length - (NSUInteger)offset);
  if (*actual) memcpy(buffer, (const char *)data.bytes + offset, *actual);
  return noErr;
}

static SInt64 CueSize(void *context) {
  return [(__bridge NSData *)context length];
}

static NSData *ReadCue(NSString *path, double gain, NSMutableDictionary *levels, ShatterError error) {
  __attribute__((objc_precise_lifetime)) NSData *data = ShatterReadMedia(path, 10, error);
  if (!data) return nil;
  AudioFileID source = NULL;
  ExtAudioFileRef file = NULL;
  OSStatus status = AudioFileOpenWithCallbacks((__bridge void *)data, CueBytes, NULL, CueSize, NULL, 0, &source);
  if (status || !source) return ShatterFail(error,@"usage",@"Choose a WAV, AIFF, MP3 or M4A audio file.");
  @try {
    AudioFileTypeID type = 0;
    UInt32 length = sizeof(type);
    status = AudioFileGetProperty(source,kAudioFilePropertyFileFormat,&length,&type);
    if (status || (type != kAudioFileWAVEType && type != kAudioFileAIFFType && type != kAudioFileAIFCType &&
        type != kAudioFileMP3Type && type != kAudioFileM4AType))
      return ShatterFail(error,@"usage",@"Choose a WAV, AIFF, MP3 or M4A audio file.");
    if (ExtAudioFileWrapAudioFileID(source, false, &file) || !file)
      return ShatterFail(error,@"refused",@"Could not read the sound.");
    SInt64 sourceFrames = 0;
    AudioStreamBasicDescription format = {0};
    length = sizeof(sourceFrames);
    status = ExtAudioFileGetProperty(file,kExtAudioFileProperty_FileLengthFrames,&length,&sourceFrames);
    length = sizeof(format);
    if (!status) status = ExtAudioFileGetProperty(file,kExtAudioFileProperty_FileDataFormat,&length,&format);
    if (status || !isfinite(format.mSampleRate) || format.mSampleRate < 1 || format.mSampleRate > 384000 || sourceFrames < 1 ||
        format.mChannelsPerFrame < 1 || format.mChannelsPerFrame > 2)
      return ShatterFail(error,@"usage",@"Choose a readable mono or stereo sound.");
    if (sourceFrames/format.mSampleRate > 5.)
      return ShatterFail(error,@"usage",@"Choose a sound that lasts at most five seconds.");
    AudioStreamBasicDescription pcm = {.mSampleRate=48000,.mFormatID=kAudioFormatLinearPCM,
      .mFormatFlags=kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
      .mBytesPerPacket=2,.mFramesPerPacket=1,.mBytesPerFrame=2,.mChannelsPerFrame=1,.mBitsPerChannel=16};
    status = ExtAudioFileSetProperty(file,kExtAudioFileProperty_ClientDataFormat,sizeof(pcm),&pcm);
    UInt32 maxFrames = 240001;
    NSMutableData *samples = [NSMutableData dataWithLength:2*maxFrames];
    UInt32 total = 0;
    while (!status && total < maxFrames) {
      UInt32 count = maxFrames-total;
      AudioBufferList buffer = {.mNumberBuffers=1,.mBuffers={{1,2*count,(char *)samples.mutableBytes+2*total}}};
      status = ExtAudioFileRead(file,&count,&buffer);
      if (!count) break;
      total += count;
    }
    if (status || !total || total == maxFrames)
      return ShatterFail(error,@"usage",@"Choose a readable sound that lasts at most five seconds.");
    NSMutableData *wave = Wave(total);
    memcpy((char *)wave.mutableBytes+44,samples.bytes,total*2);
    MeasureWave(wave,gain,levels);
    return wave;
  } @finally {
    if (file) ExtAudioFileDispose(file);
    AudioFileClose(source);
  }
}

static NSData *ConfiguredCue(NSDictionary *input, NSMutableDictionary *reply, ShatterError error) {
  double gain = MAX(0.,MIN(1.,[input[@"volume"] doubleValue]/100.));
  NSString *custom = input[@"custom"];
  if (!custom.length) return Cue(input[@"name"],gain,reply);
  reply[@"name"] = @"custom";
  return ReadCue(custom,gain,reply,error);
}

static NSDictionary *Film(NSDictionary *input, ShatterError error);

void ShatterOpenMotion(void) {
  ShatterRegister(@"motion.film", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Film(input,error);
  });
  ShatterRegister(@"sound.import", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *target = input[@"target"];
    if (!ShatterPath(target)) return ShatterFail(error,@"usage",@"Choose a sound destination.");
    BOOL dry = [input[@"dry"] boolValue];
    NSMutableDictionary *reply = [@{@"dry":@(dry),@"changed":@NO} mutableCopy];
    NSData *wave = ReadCue(input[@"path"],1.,reply,error);
    if (!wave) return nil;
    if (dry) return reply;
    struct stat info;
    if (!lstat(target.fileSystemRepresentation,&info)) {
      if (!S_ISREG(info.st_mode)) return ShatterFail(error,@"refused",@"Choose a regular sound file.");
      if (info.st_size == (off_t)wave.length && [[NSData dataWithContentsOfFile:target] isEqualToData:wave]) return reply;
    }
    if (!ShatterWriteImage(wave,target,NSDataWritingAtomic,error)) return nil;
    reply[@"changed"] = @YES;
    return reply;
  });
  ShatterRegister(@"sound.render", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *out = input[@"out"];
    if (!ShatterPath(out)) return ShatterFail(error, @"usage", @"Give a new WAV path.");
    NSMutableDictionary *reply = [@{@"changed":@YES, @"path":out, @"name":input[@"name"], @"volume":input[@"volume"]} mutableCopy];
    NSData *data = ConfiguredCue(input,reply,error);
    if (!data) return nil;
    if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
    return reply;
  });
  ShatterRegisterMain(@"sound.play", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (audioStreams) return @{@"changed":@NO, @"muted":@"recording"};
    if (![input[@"volume"] integerValue]) return @{@"changed":@NO, @"muted":@"volume"};
    NSMutableDictionary *reply = [@{@"changed":@YES,@"name":input[@"name"]} mutableCopy];
    NSData *wave = ConfiguredCue(input,reply,error);
    if (!wave) return nil;
    [playing stop];
    playing = [[NSSound alloc] initWithData:wave];
    if (![playing play]) return ShatterFail(error, @"failed", @"Could not play the sound.");
    return reply;
  });
}

BOOL SHReduceMotion(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }
BOOL SHSolid(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceTransparency; }
BOOL SHContrast(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldIncreaseContrast; }

typedef struct { CGFloat scale, opacity, y; } Pose;

static Pose PoseFor(SHPose pose, BOOL reduced) {
  Pose p;
  switch (pose) {
    case SHEnter: p = (Pose){.95,0,5}; break;
    case SHExit: p = (Pose){.96,0,4}; break;
    case SHPressed: p = (Pose){.97,.88,0}; break;
    case SHLift: p = (Pose){.985,.9,0}; break;
    case SHDragged: p = (Pose){.96,.42,0}; break;
    case SHHidden: p = (Pose){1,0,0}; break;
    case SHFreeze: p = (Pose){1,.76,0}; break;
    default: p = (Pose){1,1,0};
  }
  if (reduced) { p.scale = 1; p.y = 0; }
  return p;
}

static double PoseTime(SHPose from, SHPose to) {
  if (to == SHExit || from == SHFreeze) return .1;
  if (from == SHEnter) return .16;
  return .125;
}

static double Rate(double duration) { return 9.25/duration; }

static void Spring(CALayer *layer, NSString *key, id from, id to, double duration, double delay) {
  CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:key];
  double omega = Rate(duration);
  spring.mass = 1;
  spring.stiffness = omega*omega;
  spring.damping = 2*omega;
  spring.duration = duration;
  spring.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil]+delay;
  spring.fillMode = kCAFillModeBackwards;
  spring.fromValue = from;
  spring.toValue = to;
  spring.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
  [layer addAnimation:spring forKey:key];
}

static CATransform3D Centered(CALayer *layer, Pose p) {
  CGFloat x = (.5-layer.anchorPoint.x)*layer.bounds.size.width*(1-p.scale);
  CGFloat y = (.5-layer.anchorPoint.y)*layer.bounds.size.height*(1-p.scale);
  CATransform3D transform = CATransform3DMakeScale(p.scale,p.scale,1);
  transform.m41 = x;
  transform.m42 = y + (layer.geometryFlipped ? p.y : -p.y);
  return transform;
}

static void Change(NSView *view, Pose from, Pose to, double duration, BOOL fadeOnly) {
  CALayer *layer = view.layer;
  if (!layer) return;
  CALayer *shown = layer.presentationLayer;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  CGFloat alpha = shown && from.opacity > 0 ? shown.opacity : from.opacity;
  layer.opacity = to.opacity;
  Spring(layer,@"opacity",@(alpha),@(to.opacity),duration,0);
  if (!fadeOnly) {
    CATransform3D start = shown ? shown.transform : Centered(layer,from);
    CATransform3D end = Centered(layer,to);
    layer.transform = end;
    if (!CATransform3DEqualToTransform(start,end))
      Spring(layer,@"transform",[NSValue valueWithCATransform3D:start],[NSValue valueWithCATransform3D:end],duration,0);
    else [layer removeAnimationForKey:@"transform"];
  }
  [CATransaction commit];
}

@interface SHPlateButton ()
@property NSTrackingArea *hoverArea;
@property BOOL hovering;
@end

@implementation SHPlateButton
- (void)updateTrackingAreas {
  [super updateTrackingAreas];
  if (_hoverArea) [self removeTrackingArea:_hoverArea];
  _hoverArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingInVisibleRect |
    NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways owner:self userInfo:nil];
  [self addTrackingArea:_hoverArea];
}
- (void)tint:(BOOL)pressed {
  CALayer *layer = self.layer;
  if (!layer) return;
  BOOL dark = [[self.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameDarkAqua,NSAppearanceNameAqua]] isEqual:NSAppearanceNameDarkAqua];
  CGFloat alpha = pressed ? (dark ? .11 : .08) : _hovering ? (dark ? .08 : .06) : 0;
  NSColor *color = [NSColor colorWithWhite:dark ? 1 : 0 alpha:alpha];
  id start = (__bridge id)(layer.presentationLayer.backgroundColor ?: layer.backgroundColor ?: [color colorWithAlphaComponent:0].CGColor);
  layer.cornerRadius = 4;
  Spring(layer,@"backgroundColor",start,(__bridge id)color.CGColor,.1,0);
  layer.backgroundColor = color.CGColor;
}
- (void)mouseEntered:(NSEvent *)event {
  if (!self.enabled) return;
  _hovering = YES;
  [self tint:self.highlighted];
}
- (void)mouseExited:(NSEvent *)event {
  _hovering = NO;
  [self tint:NO];
}
- (void)setHidden:(BOOL)hidden {
  [super setHidden:hidden];
  if (hidden) {
    _hovering = NO;
    [self.layer removeAnimationForKey:@"backgroundColor"];
    self.layer.backgroundColor = nil;
  }
}
- (void)highlight:(BOOL)flag {
  [super highlight:flag];
  [self tint:flag];
  Pose rest = PoseFor(SHRest,NO), pressed = PoseFor(SHPressed,SHReduceMotion());
  pressed.opacity = 1;
  Change(self,flag ? rest : pressed,flag ? pressed : rest,.125,NO);
}
- (NSRect)focusRingMaskBounds { return self.bounds; }
- (void)drawFocusRingMask { [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:4 yRadius:4] fill]; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
@end

void SHAnimate(NSView *view, SHPose from, SHPose to) {
  BOOL reduced = SHReduceMotion();
  Change(view,PoseFor(from,reduced),PoseFor(to,reduced),PoseTime(from,to),NO);
}

void SHFade(NSView *view, CGFloat from, CGFloat to) {
  Change(view,(Pose){1,from,0},(Pose){1,to,0},PoseTime(SHRest,SHHidden),YES);
}

void SHDismiss(NSPanel *panel) {
  if (!panel.visible) { [panel orderOut:nil]; return; }
  panel.ignoresMouseEvents = YES;
  SHAnimate(panel.contentView,SHRest,SHExit);
  ShatterAfter(dispatch_time(DISPATCH_TIME_NOW,PoseTime(SHRest,SHExit)*NSEC_PER_SEC), ^{
    [panel orderOut:nil];
  });
}

static const double StopHold = .125;

void SHStopBar(NSPanel *panel) {
  panel.ignoresMouseEvents = YES;
  if (!panel.visible) return;
  ShatterAfter(dispatch_time(DISPATCH_TIME_NOW,StopHold*NSEC_PER_SEC), ^{ SHDismiss(panel); });
}

NSRect SHFit(NSSize image, NSRect area) {
  CGFloat ratio = MIN(area.size.width/image.width,area.size.height/image.height);
  NSSize fitted = NSMakeSize(MAX(1,round(image.width*ratio)),MAX(1,round(image.height*ratio)));
  return NSMakeRect(floor(NSMidX(area)-fitted.width/2),floor(NSMidY(area)-fitted.height/2),fitted.width,fitted.height);
}

NSSize SHToastSize(NSSize image) {
  CGFloat scale = MIN(208/image.width,136/image.height);
  return NSMakeSize(MAX(144,round(image.width*scale)+8),MAX(56,round(image.height*scale)+8));
}

static NSRect Corner(NSRect frame, NSSize size) {
  return NSMakeRect(NSMaxX(frame)-size.width-18,NSMinY(frame)+18,size.width,size.height);
}

NSRect SHToastFrame(NSRect source, NSSize image) {
  return SHToastPlacement(source,SHToastSize(image));
}

NSRect SHToastPlacement(NSRect source, NSSize size) {
  NSPoint center = NSIsEmptyRect(source) ? NSEvent.mouseLocation : NSMakePoint(NSMidX(source),NSMidY(source));
  NSScreen *display = NSScreen.screens.firstObject;
  for (NSScreen *screen in NSScreen.screens) if (NSPointInRect(center,screen.frame)) display = screen;
  return Corner(display.visibleFrame,size);
}

static const double Snap = .020, Across = .145, Drop = .170, Develop = .10;

static double Response(double t, double duration) {
  if (t <= 0) return 0;
  if (t >= duration) return 1;
  double x = Rate(duration)*t;
  return 1-(1+x)*exp(-x);
}

static void Track(CALayer *layer, NSString *key, double a, double b, double t, double delay, double duration) {
  if (isnan(t)) {
    [layer setValue:@(b) forKeyPath:key];
    Spring(layer,key,@(a),@(b),duration,delay);
  } else {
    [layer setValue:@(a+(b-a)*Response(t-delay,duration)) forKeyPath:key];
  }
}

static CALayer *PictureLayer(NSRect bounds, CGImageRef picture) {
  CALayer *layer = [CALayer layer];
  layer.frame = bounds;
  layer.contents = (__bridge id)picture;
  layer.contentsGravity = kCAGravityResize;
  layer.minificationFilter = kCAFilterTrilinear;
  return layer;
}

static void Flight(CALayer *stage, CGImageRef picture, NSRect from, NSRect to, BOOL editing, BOOL reduced, double t) {
  NSSize size = NSMakeSize(CGImageGetWidth(picture),CGImageGetHeight(picture));
  NSRect card = editing ? from : to;
  NSRect source = editing ? SHFit(size,NSInsetRect(from,4,4)) : from;
  NSRect target = editing ? to : SHFit(size,NSInsetRect(to,4,4));
  if (editing && !reduced) {
    CALayer *mat = [CALayer layer];
    mat.frame = target;
    BOOL dark = [NSApp.effectiveAppearance.name containsString:@"Dark"];
    mat.backgroundColor = [NSColor colorWithWhite:dark ? .039 : .969 alpha:1].CGColor;
    [stage addSublayer:mat];
    Track(mat,@"opacity",1,0,t,.10,.045);
  }
  CALayer *carrier = [CALayer layer];
  carrier.frame = reduced && editing ? source : target;
  [stage addSublayer:carrier];
  CALayer *back = [CALayer layer];
  NSRect local = NSOffsetRect(card,-NSMinX(target),-NSMinY(target));
  if (editing) {
    CGFloat scale = reduced ? 1 : NSWidth(target)/NSWidth(source);
    local = NSInsetRect(carrier.bounds,-scale*(NSWidth(card)-NSWidth(source))/2,-scale*(NSHeight(card)-NSHeight(source))/2);
  }
  back.frame = local;
  back.backgroundColor = [NSColor colorWithWhite:.045 alpha:1].CGColor;
  back.cornerRadius = 8;
  if (SHContrast()) { back.borderWidth = 1; back.borderColor = NSColor.whiteColor.CGColor; }
  [carrier addSublayer:back];
  Track(back,@"opacity",editing,!editing,t,editing || reduced ? 0 : Snap,Develop);
  CALayer *tile = PictureLayer(carrier.bounds,picture);
  if (!editing) {
    tile.cornerRadius = MIN(5,MIN(NSWidth(target),NSHeight(target))*.05);
    tile.masksToBounds = YES;
  }
  [carrier addSublayer:tile];
  if (reduced) {
    Track(tile,@"opacity",editing,!editing,t,0,Develop);
    return;
  }
  double delay = editing ? 0 : Snap;
  Track(carrier,@"transform.scale.x",NSWidth(source)/NSWidth(target),1,t,delay,Drop);
  Track(carrier,@"transform.scale.y",NSHeight(source)/NSHeight(target),1,t,delay,Drop);
  Track(carrier,@"transform.translation.x",NSMidX(source)-NSMidX(target),0,t,delay,Across);
  Track(carrier,@"transform.translation.y",NSMidY(source)-NSMidY(target),0,t,delay,Drop);
  if (editing) {
    Track(tile,@"opacity",1,0,t,.135,Drop-.135);
  } else {
    CALayer *shade = [CALayer layer];
    shade.frame = tile.bounds;
    shade.backgroundColor = NSColor.blackColor.CGColor;
    shade.mask = PictureLayer(tile.bounds,picture);
    [tile addSublayer:shade];
    Track(shade,@"opacity",.20,0,t,0,Develop);
    CALayer *edge = [CALayer layer];
    edge.frame = source;
    edge.borderWidth = 2;
    edge.borderColor = NSColor.blackColor.CGColor;
    edge.mask = PictureLayer(edge.bounds,picture);
    [stage addSublayer:edge];
    Track(edge,@"transform.scale.x",1+4/MAX(32,NSWidth(source)),1,t,0,Snap*2);
    Track(edge,@"transform.scale.y",1+4/MAX(32,NSHeight(source)),1,t,0,Snap*2);
    Track(edge,@"opacity",.7,0,t,Snap,Snap*2);
  }
}

static NSPanel *travel;

void SHInterrupt(void) {
  [travel orderOut:nil];
  travel = nil;
}

void SHFly(NSImage *image, NSRect start, NSRect end, BOOL editing, void (^arrived)(void)) {
  SHInterrupt();
  CGImageRef picture = [image CGImageForProposedRect:NULL context:nil hints:nil];
  BOOL reduced = SHReduceMotion();
  NSRect span = reduced ? (editing ? start : end) : NSInsetRect(NSUnionRect(start,end),-6,-6);
  if (!picture || NSIsEmptyRect(start) || NSIsEmptyRect(end) || NSWidth(span)*NSHeight(span) > 24000000) {
    arrived();
    return;
  }
  NSPanel *panel = [[NSPanel alloc] initWithContentRect:span styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
      backing:NSBackingStoreBuffered defer:NO];
  panel.level = NSPopUpMenuWindowLevel;
  panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
  panel.animationBehavior = NSWindowAnimationBehaviorNone;
  panel.opaque = NO;
  panel.backgroundColor = NSColor.clearColor;
  panel.hasShadow = NO;
  panel.hidesOnDeactivate = NO;
  panel.ignoresMouseEvents = YES;
  panel.contentView.wantsLayer = YES;
  travel = panel;
  double duration = reduced ? Develop : editing ? Drop : Snap+Drop;
  dispatch_time_t deadline = dispatch_time(DISPATCH_TIME_NOW,duration*NSEC_PER_SEC);
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  Flight(panel.contentView.layer,picture,NSOffsetRect(start,-span.origin.x,-span.origin.y),
         NSOffsetRect(end,-span.origin.x,-span.origin.y),editing,reduced,NAN);
  [panel orderFrontRegardless];
  [CATransaction commit];
  ShatterAfter(deadline, ^{
    if (travel != panel) return;
    arrived();
    if (travel == panel) SHInterrupt();
  });
}

static CGContextRef Canvas(NSSize size) {
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef ctx = CGBitmapContextCreate(NULL,size.width,size.height,8,0,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  return ctx;
}

static void DrawFlipped(CGContextRef c, CGFloat height, void (^draw)(void)) {
  [NSGraphicsContext saveGraphicsState];
  CGContextSaveGState(c);
  CGContextTranslateCTM(c,0,height);
  CGContextScaleCTM(c,1,-1);
  NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
  @try { draw(); }
  @finally {
    CGContextRestoreGState(c);
    [NSGraphicsContext restoreGraphicsState];
  }
}

static id FilmPicture(NSSize size, void (^draw)(void)) {
  CGContextRef c = Canvas(size);
  if (!c) return nil;
  DrawFlipped(c,size.height,draw);
  id image = CFBridgingRelease(CGBitmapContextCreateImage(c));
  CGContextRelease(c);
  return image;
}

static Pose Tween(SHPose from, SHPose to, double t, BOOL reduced) {
  Pose a = PoseFor(from,reduced), b = PoseFor(to,reduced);
  double u = Response(t,PoseTime(from,to));
  return (Pose){a.scale+(b.scale-a.scale)*u,a.opacity+(b.opacity-a.opacity)*u,a.y+(b.y-a.y)*u};
}

static void Place(CGContextRef c, id image, NSRect frame, Pose pose) {
  CGRect box = NSInsetRect(frame,NSWidth(frame)*(1-pose.scale)*.5,NSHeight(frame)*(1-pose.scale)*.5);
  CGContextSaveGState(c);
  CGContextSetAlpha(c,pose.opacity);
  CGContextDrawImage(c,NSOffsetRect(box,0,-pose.y),(__bridge CGImageRef)image);
  CGContextRestoreGState(c);
}

static void DrawFlight(CGContextRef c, NSRect bounds, id picture, NSRect start, NSRect end, BOOL edit, BOOL reduced, double t) {
  CALayer *stage = [CALayer layer];
  stage.frame = bounds;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  Flight(stage,(__bridge CGImageRef)picture,start,end,edit,reduced,t);
  [stage renderInContext:c];
  [CATransaction commit];
}

typedef void (^SHScene)(CGContextRef context, double seconds);

static SHScene SelectionScene(NSRect bounds, NSImage *image, NSString *moment, BOOL reduced, NSDictionary *area) {
  NSRect rect = [area isKindOfClass:NSDictionary.class] ? ShatterRect(area) : NSMakeRect(24,68,462,184);
  NSRect source = NSMakeRect(rect.origin.x,NSHeight(bounds)-NSMaxY(rect),NSWidth(rect),NSHeight(rect));
  NSRect target = Corner(bounds,SHToastSize(rect.size));
  id desktop = FilmPicture(bounds.size,^{
    [NSColor.whiteColor setFill];
    NSRectFill(bounds);
    [image drawInRect:SHFit(image.size,bounds) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
  });
  if (!desktop) return nil;
  id crop = CFBridgingRelease(CGImageCreateWithImageInRect((__bridge CGImageRef)desktop,rect));
  NSImage *tile = [[NSImage alloc] initWithCGImage:(__bridge CGImageRef)crop size:rect.size];
  id toast = FilmPicture(target.size,^{ SHDrawToast(tile,NO); });
  SHSelection draw = SHFilmSelection((__bridge CGImageRef)desktop);
  double start = [moment isEqual:@"drag"] ? .15 : [moment isEqual:@"release"] ? .45 : 0;
  return ^(CGContextRef c, double seconds) {
    double t = seconds+start;
    CGContextDrawImage(c,bounds,(__bridge CGImageRef)desktop);
    if (t < .45) {
      double u = MIN(1,MAX(0,(t-.15)/.2));
      NSRect selection = NSMakeRect(NSMinX(rect),NSMinY(rect),round(u*NSWidth(rect)),round(u*NSHeight(rect)));
      NSPoint cursor = NSMakePoint(NSMaxX(selection),NSMaxY(selection));
      DrawFlipped(c,NSHeight(bounds),^{
        CGContextSetAlpha(c,Tween(SHFreeze,SHRest,t,reduced).opacity);
        CGContextBeginTransparencyLayer(c,NULL);
        draw(selection,cursor,t >= .15);
        CGContextEndTransparencyLayer(c);
      });
    } else if (t-.45 < (reduced ? Develop : Snap+Drop)) {
      DrawFlight(c,bounds,crop,source,target,NO,reduced,t-.45);
    } else Place(c,toast,target,PoseFor(SHRest,reduced));
  };
}

static SHScene RecordScene(NSRect bounds, BOOL reduced, NSAppearance *appearance) {
  id starting = CFBridgingRelease(SHRecordPicture(@"starting",appearance));
  id recording = CFBridgingRelease(SHRecordPicture(@"recording",appearance));
  id paused = CFBridgingRelease(SHRecordPicture(@"paused",appearance));
  id saving = CFBridgingRelease(SHRecordPicture(@"saving",appearance));
  id stopped = CFBridgingRelease(SHRecordPicture(@"stopped",appearance));
  NSRect frame = NSMakeRect(NSMidX(bounds)-100,NSMidY(bounds)-22,200,44);
  if (!starting || !recording || !paused || !saving || !stopped) return nil;
  return ^(CGContextRef c, double t) {
    id image = t < .2 ? starting : t < .45 ? recording : t < .65 ? paused : t < .75 ? recording : t < .85 ? saving : stopped;
    Pose pose = t < .85 ? Tween(SHEnter,SHRest,t,reduced) : Tween(SHRest,SHExit,t-.85-StopHold,reduced);
    Place(c,image,frame,pose);
  };
}

static SHScene PinScene(NSRect bounds, NSImage *image, BOOL reduced) {
  NSRect frame = SHFit(image.size,NSInsetRect(bounds,74,40));
  id pin = FilmPicture(frame.size,^{ SHDrawPin(image,(NSRect){NSZeroPoint,frame.size}); });
  if (!pin) return nil;
  return ^(CGContextRef c, double t) {
    Pose pose = t < .2 ? Tween(SHEnter,SHRest,t,reduced) :
                t < .45 ? Tween(SHRest,SHLift,t-.2,reduced) :
                t < .825 ? Tween(SHLift,SHRest,t-.45,reduced) : Tween(SHRest,SHExit,t-.825,reduced);
    double drag = reduced ? 0 : MIN(1,MAX(0,(t-.25)/.2))-.5;
    pose.opacity *= 1-.5*Response(t-.625,PoseTime(SHRest,SHHidden));
    Place(c,pin,NSOffsetRect(frame,60*drag,32*drag),pose);
  };
}

static SHScene ToastScene(NSRect bounds, NSImage *image, NSString *moment, BOOL reduced) {
  NSSize size = SHToastSize(image.size);
  NSRect frame = Corner(bounds,size);
  NSRect expanded = frame;
  expanded.size.height += 32;
  id card = FilmPicture(size,^{ SHDrawToast(image,NO); });
  id hover = FilmPicture(expanded.size,^{ SHDrawToast(image,YES); });
  id picture = (__bridge id)[image CGImageForProposedRect:NULL context:nil hints:nil];
  if (!picture || !hover || !card) return nil;
  NSRect editor = SHFit(image.size,NSInsetRect(bounds,48,34));
  BOOL opening = [moment isEqual:@"edit"], settling = [moment isEqual:@"settle"];
  return ^(CGContextRef c, double t) {
    if (settling || opening) {
      if (opening) {
        CGFloat tone = [NSApp.effectiveAppearance.name containsString:@"Dark"] ? .039 : .969;
        CGContextSetRGBFillColor(c,tone,tone,tone,1);
        CGContextFillRect(c,bounds);
        CGContextDrawImage(c,editor,(__bridge CGImageRef)picture);
        DrawFlight(c,bounds,picture,frame,editor,YES,reduced,t);
      } else if (t < (reduced ? Develop : Snap+Drop)) {
        DrawFlight(c,bounds,picture,editor,frame,NO,reduced,t);
      } else Place(c,card,frame,PoseFor(SHRest,reduced));
    } else if ([moment isEqual:@"hover"]) {
      Place(c,card,frame,PoseFor(SHRest,reduced));
      Place(c,hover,expanded,Tween(SHHidden,SHRest,t,reduced));
    } else if ([moment isEqual:@"press"]) {
      Place(c,card,frame,t < .125 ? Tween(SHRest,SHPressed,t,reduced) : Tween(SHPressed,SHRest,t-.125,reduced));
    } else if ([moment isEqual:@"drag"]) {
      Pose pose = t < .125 ? Tween(SHRest,SHPressed,t,reduced) : t < .375 ? Tween(SHPressed,SHDragged,t-.125,reduced) : Tween(SHDragged,SHExit,t-.375,reduced);
      Place(c,card,frame,pose);
      if (t >= .125 && t < .375 && !reduced) {
        double u = (t-.125)/.25;
        NSRect ghost = SHFit(image.size,NSInsetRect(frame,4,4));
        Place(c,picture,NSOffsetRect(ghost,-160*u,90*u),(Pose){1,.85,0});
      }
    } else {
      BOOL ignored = [moment isEqual:@"ignore"];
      Place(c,ignored ? card : hover,ignored ? frame : expanded,Tween(SHRest,SHExit,t-(ignored ? 4 : 0),reduced));
    }
  };
}

static BOOL Strip(NSString *out, NSSize size, int count, int fps, SHFrame draw, ShatterError error) {
  int columns = ceil(sqrt(count*size.height/size.width));
  int rows = (count+columns-1)/columns;
  int w = MIN(384,floor(sqrt(18000000.*size.width/(size.height*rows*columns))));
  int h = round(w*size.height/size.width);
  NSSize total = NSMakeSize((w+2)*columns,(h+22)*rows);
  CGContextRef sheet = Canvas(total);
  if (!sheet) return ShatterFail(error,@"failed",@"Could not allocate the strip.");
  CGContextSetRGBFillColor(sheet,.075,.075,.075,1);
  CGContextFillRect(sheet,(NSRect){NSZeroPoint,total});
  for (int i=0; i<count; i++) @autoreleasepool {
    int x = (i%columns)*(w+2), y = (rows-1-i/columns)*(h+22);
    CGContextRef frame = Canvas(size);
    if (!frame) { CGContextRelease(sheet); return ShatterFail(error,@"failed",@"Could not allocate a film frame."); }
    if (!draw(frame,(double)i/fps)) {
      CGContextRelease(frame);
      CGContextRelease(sheet);
      return ShatterFail(error,@"failed",@"Could not draw the requested controls.");
    }
    CGImageRef image = CGBitmapContextCreateImage(frame);
    CGContextRelease(frame);
    CGContextSetInterpolationQuality(sheet,kCGInterpolationHigh);
    CGContextDrawImage(sheet,NSMakeRect(x,y+22,w,h),image);
    CGImageRelease(image);
    DrawFlipped(sheet,total.height,^{
      NSString *time = [NSString stringWithFormat:@"%03d   %7.2f ms",i,1000.*i/fps];
      [time drawAtPoint:NSMakePoint(x+8,total.height-y-18) withAttributes:@{
        NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName:NSColor.whiteColor}];
    });
  }
  CGImageRef strip = CGBitmapContextCreateImage(sheet);
  CGContextRelease(sheet);
  NSData *png = ShatterEncodeImage(strip,UTTypePNG,nil);
  CGImageRelease(strip);
  return ShatterWriteImage(png,out,NSDataWritingWithoutOverwriting,error);
}

static NSDictionary *SpringInfo(double duration) {
  double omega = Rate(duration);
  return @{@"ms":@(duration*1000),@"mass":@1,@"stiffness":@(omega*omega),@"damping":@(2*omega)};
}

CGImageRef SHCreateMotionImage(CIImage *source) {
  static CIContext *context;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    context = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO}];
  });
  return [context createCGImage:source fromRect:source.extent];
}

static NSDictionary *Film(NSDictionary *input, ShatterError error) {
  NSString *out = input[@"out"], *moment = input[@"moment"];
  int fps = [input[@"fps"] intValue];
  BOOL overlay = [input[@"ask"] isEqual:@"overlay.film"];
  NSDictionary *lengths = overlay ?
    @{@"capture":@.75,@"freeze":@.15,@"drag":@.3,@"release":@.3,@"pin":@1,@"record":@1.15} :
    @{@"settle":@.3,@"hover":@.2,@"press":@.3,@"drag":@.55,@"edit":@.3,@"close":@.15,@"ignore":@4.15};
  double seconds = [lengths[moment] doubleValue];
  if (!ShatterPath(out) || (fps != 60 && fps != 120) || !seconds)
    return ShatterFail(error,@"usage",@"Give a film moment, output and frame rate.");
  if ([NSFileManager.defaultManager fileExistsAtPath:out]) return ShatterFail(error,@"conflict",@"Choose a new output path.");
  int count = lround(fps*seconds);
  BOOL record = [moment isEqual:@"record"], pin = [moment isEqual:@"pin"];
  NSSize size = record ? NSMakeSize(320,144) : overlay && !pin ? NSMakeSize(768,512) : NSMakeSize(432,288);
  NSRect bounds = {NSZeroPoint,size};
  CIImage *source = ShatterReadImage(input[@"path"],@"usage",@"Choose a readable picture.",error);
  if (!source) return nil;
  if (CGRectIsEmpty(source.extent) || CGRectIsInfinite(source.extent) || CGRectGetWidth(source.extent)*CGRectGetHeight(source.extent) > 134217728)
    return ShatterFail(error,@"refused",@"Choose a picture up to 128 megapixels.");
  CGFloat scale = MIN(1.,1536/MAX(CGRectGetWidth(source.extent),CGRectGetHeight(source.extent)));
  source = [source imageByApplyingTransform:CGAffineTransformMakeScale(scale,scale)];
  id raster = CFBridgingRelease(SHCreateMotionImage(source));
  if (!raster) return ShatterFail(error,@"failed",@"Could not read this picture.");
  NSString *theme = [input[@"theme"] isKindOfClass:NSString.class] ? input[@"theme"] : nil;
  if (theme && (!record || ![@[@"light",@"dark"] containsObject:theme]))
    return ShatterFail(error,@"usage",@"Use a light or dark theme for the recording control.");
  BOOL dark = [theme isEqual:@"dark"];
  __block SHScene scene;
  __block BOOL reduced;
  BOOL ready = ShatterMain(^{
    reduced = [input[@"reduce_motion"] isEqual:@YES] || SHReduceMotion();
    NSImage *image = [[NSImage alloc] initWithCGImage:(__bridge CGImageRef)raster size:source.extent.size];
    if (record) {
      NSAppearance *appearance = theme ? [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua] : nil;
      scene = RecordScene(bounds,reduced,appearance);
    } else if (pin) scene = PinScene(bounds,image,reduced);
    else if (overlay) scene = SelectionScene(bounds,image,moment,reduced,input[@"area"]);
    else scene = ToastScene(bounds,image,moment,reduced);
  });
  if (!ready || !scene) return ShatterFail(error,@"failed",@"Could not draw the requested controls.");
  SHFrame draw = ^(CGContextRef c, double t) {
    if (dark) CGContextSetRGBFillColor(c,.12,.12,.13,1);
    else CGContextSetRGBFillColor(c,.89,.90,.91,1);
    CGContextFillRect(c,bounds);
    return ShatterMain(^{ @autoreleasepool { scene(c,t); } });
  };
  if ([out.pathExtension isEqual:@"mp4"]) {
    NSString *stage = [out.stringByDeletingLastPathComponent stringByAppendingPathComponent:
        [NSString stringWithFormat:@".shatter-%@.mp4", NSUUID.UUID.UUIDString]];
    BOOL published = NO;
    @try {
      if (!SHMovie(@{@"out":stage, @"fps":@(fps), @"duration":@(nextafter(seconds,0))},size,draw,error)) return nil;
      published = ShatterPublish(AT_FDCWD, stage.fileSystemRepresentation, AT_FDCWD, out.fileSystemRepresentation);
      if (!published) return ShatterFail(error, errno == EEXIST ? @"conflict" : @"failed", @"Choose a new writable video path.");
    } @finally {
      if (!published) unlink(stage.fileSystemRepresentation);
    }
  } else if (!Strip(out,size,count,fps,draw,error)) return nil;
  return @{@"changed":@YES,@"path":out,@"moment":moment,@"fps":@(fps),@"frames":@(count),@"duration":@(seconds),
    @"reduce_motion":@(reduced),@"release_ms":@((reduced ? Develop : Snap+Drop)*1000),
    @"curve":@"1 - (1 + t*sqrt(k/m))*exp(-t*sqrt(k/m))",
    @"springs":@{@"x":SpringInfo(Across),@"y_scale":SpringInfo(Drop),@"enter":SpringInfo(PoseTime(SHEnter,SHRest)),
                 @"press":SpringInfo(PoseTime(SHRest,SHPressed)),@"exit":SpringInfo(PoseTime(SHRest,SHExit))},
    @"snap_ms":@(reduced ? 0 : Snap*1000)};
}
