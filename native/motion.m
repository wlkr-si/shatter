#import "motion.h"
#import "image.h"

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

static NSData *Cue(NSString *name, double gain, NSMutableDictionary *levels) {
  BOOL shutter = [name isEqual:@"shutter"], confirm = [name isEqual:@"confirm"];
  int ms = shutter ? 68 : confirm ? 84 : 114;
  int count = ms * 48;
  uint32_t header[] = {0x46464952, 36+count*2, 0x45564157, 0x20746d66, 16, 0x10001, 48000, 96000, 0x100002, 0x61746164, count*2};
  NSMutableData *wave = [NSMutableData dataWithLength:sizeof(header)+2*count];
  memcpy(wave.mutableBytes, header, sizeof(header));
  int16_t *samples = (int16_t *)((char *)wave.mutableBytes + sizeof(header));
  uint32_t seed = 1701;
  double sum = 0, peak = 0, previous = 0;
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
    samples[i] = lrint(10000*gain*value*MIN(1.,(count-1-i)/240.));
    double sample = samples[i]/32768.;
    sum += sample*sample;
    peak = MAX(peak, fabs(sample));
  }
  levels[@"duration_ms"] = @(ms);
  levels[@"peak_dbfs"] = @(20*log10(MAX(peak,1e-6)));
  levels[@"rms_dbfs"] = @(10*log10(MAX(sum/count,1e-12)));
  return wave;
}

void ShatterOpenMotion(void) {
  ShatterRegister(@"sound.render", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *out = input[@"out"];
    if (!ShatterPath(out)) return ShatterFail(error, @"usage", @"Give a new WAV path.");
    NSMutableDictionary *reply = [@{@"changed":@YES, @"path":out, @"name":input[@"name"], @"volume":input[@"volume"]} mutableCopy];
    NSData *data = Cue(input[@"name"], [input[@"volume"] doubleValue]/100., reply);
    if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
    return reply;
  });
  ShatterRegisterMain(@"sound.play", ^NSDictionary *(NSDictionary *input, NSError **error) {
    if (audioStreams) return @{@"changed":@NO, @"muted":@"recording"};
    if (![input[@"volume"] integerValue]) return @{@"changed":@NO, @"muted":@"volume"};
    NSData *wave = Cue(input[@"name"], [input[@"volume"] doubleValue]/100., nil);
    [playing stop];
    playing = [[NSSound alloc] initWithData:wave];
    if (![playing play]) return ShatterFail(error, @"failed", @"Could not play the sound.");
    return @{@"changed":@YES, @"name":input[@"name"]};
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
  if (delay > 0) {
    spring.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil]+delay;
    spring.fillMode = kCAFillModeBackwards;
  }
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
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,PoseTime(SHRest,SHExit)*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    [panel orderOut:nil];
  });
}

static const double StopHold = .125;

void SHStopBar(NSPanel *panel) {
  panel.ignoresMouseEvents = YES;
  if (!panel.visible) return;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,StopHold*NSEC_PER_SEC),dispatch_get_main_queue(),^{ SHDismiss(panel); });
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
  NSPoint center = NSIsEmptyRect(source) ? NSEvent.mouseLocation : NSMakePoint(NSMidX(source),NSMidY(source));
  NSScreen *display = NSScreen.screens.firstObject;
  for (NSScreen *screen in NSScreen.screens) if (NSPointInRect(center,screen.frame)) display = screen;
  return Corner(display.visibleFrame,SHToastSize(image));
}

static const double Snap = .025, Across = .166, Drop = .20, Develop = .10;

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
  CALayer *back = [CALayer layer];
  back.frame = card;
  back.backgroundColor = [NSColor colorWithWhite:.045 alpha:1].CGColor;
  back.cornerRadius = 8;
  if (SHContrast()) { back.borderWidth = 1; back.borderColor = NSColor.whiteColor.CGColor; }
  [stage addSublayer:back];
  Track(back,@"opacity",editing, !editing,t,editing || reduced ? 0 : Snap+.09,Develop);
  CALayer *tile = PictureLayer(target,picture);
  [stage addSublayer:tile];
  if (reduced) {
    tile.frame = editing ? source : target;
    Track(tile,@"opacity",editing,!editing,t,0,Develop);
    return;
  }
  double delay = editing ? 0 : Snap;
  double scale = MIN(NSWidth(source)/NSWidth(target),NSHeight(source)/NSHeight(target));
  Track(tile,@"transform.scale",scale,1,t,delay,Drop);
  Track(tile,@"transform.translation.x",NSMidX(source)-NSMidX(target),0,t,delay,Across);
  Track(tile,@"transform.translation.y",NSMidY(source)-NSMidY(target),0,t,delay,Drop);
  if (editing) {
    Track(tile,@"opacity",1,0,t,.125,Drop-.125);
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
    Track(edge,@"transform.scale",1+4/MAX(32,MAX(NSWidth(source),NSHeight(source))),1,t,0,Snap*2);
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
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  Flight(panel.contentView.layer,picture,NSOffsetRect(start,-span.origin.x,-span.origin.y),
         NSOffsetRect(end,-span.origin.x,-span.origin.y),editing,reduced,NAN);
  [panel orderFrontRegardless];
  [CATransaction commit];
  double duration = reduced ? Develop : editing ? Drop : Snap+Drop;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,duration*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    if (travel != panel) return;
    arrived();
    if (travel == panel) SHInterrupt();
  });
}
