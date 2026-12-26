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

static void Spring(CALayer *layer, NSString *key, id from, id to, double duration) {
  CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:key];
  double omega = Rate(duration);
  spring.mass = 1;
  spring.stiffness = omega*omega;
  spring.damping = 2*omega;
  spring.duration = duration;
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
  CGFloat alpha = shown ? shown.opacity : from.opacity;
  layer.opacity = to.opacity;
  Spring(layer,@"opacity",@(alpha),@(to.opacity),duration);
  if (!fadeOnly) {
    CATransform3D start = shown ? shown.transform : Centered(layer,from);
    CATransform3D end = Centered(layer,to);
    layer.transform = end;
    if (!CATransform3DEqualToTransform(start,end))
      Spring(layer,@"transform",[NSValue valueWithCATransform3D:start],[NSValue valueWithCATransform3D:end],duration);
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
