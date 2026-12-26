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
