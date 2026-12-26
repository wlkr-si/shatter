#import "image.h"
#import "convert.h"
#import <VideoToolbox/VideoToolbox.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/mount.h>
#include <sys/stat.h>

extern CGImageRef ShatterMarkedImage(CGImageRef source, size_t w, size_t h, NSArray *marks, BOOL preserveAlpha);

static const CMTimeScale FilmTimeScale = 600000;

static CMTime Stamp(double seconds) { return CMTimeMake(llround(seconds * FilmTimeScale), FilmTimeScale); }

static double Presentation(CMSampleBufferRef sample) {
  return CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample));
}

BOOL ShatterFilmClientGone(NSDictionary *input) {
  int client = [input[@"client"] ?: @(-1) intValue];
  if (client < 0) return NO;
  struct pollfd fd = {.fd = client, .events = POLLIN};
  if (poll(&fd, 1, 0) <= 0) return NO;
  if (fd.revents & (POLLHUP | POLLERR | POLLNVAL)) return YES;
  char byte;
  return (fd.revents & POLLIN) && recv(client, &byte, 1, MSG_DONTWAIT | MSG_PEEK) == 0;
}

static BOOL FilmWait(dispatch_semaphore_t done, NSDictionary *input, double seconds, ShatterFilmProgress stopped, ShatterError error) {
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
  while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
    if (stopped && stopped([input[@"duration"] doubleValue], error)) return NO;
    if (ShatterFilmClientGone(input)) {
      ShatterFail(error, @"refused", @"The video export was canceled.");
      return NO;
    }
    if (until.timeIntervalSinceNow <= 0) {
      ShatterFail(error, @"timeout", @"The video took too long to finish.");
      return NO;
    }
  }
  return YES;
}

static AVAssetReaderTrackOutput *Frames(AVAssetReader *reader, AVAssetTrack *track, OSType type, ShatterError error) {
  NSDictionary *format = @{(id)kCVPixelBufferPixelFormatTypeKey:@(type), (id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
  AVAssetReaderTrackOutput *frames = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:format];
  frames.alwaysCopiesSampleData = NO;
  if (![reader canAddOutput:frames]) return ShatterFail(error, @"refused", @"Cannot decode this video.");
  [reader addOutput:frames];
  if (![reader startReading]) { *error = reader.error; return nil; }
  return frames;
}

static NSDictionary *Still(AVAsset *movie, AVAssetTrack *video, NSDictionary *input, ShatterError error) {
  NSError *cause = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
  if (!reader) { *error = cause; return nil; }
  AVAssetReaderTrackOutput *frames = Frames(reader, video, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, error);
  if (!frames) return nil;
  NSMutableArray *ranges = [NSMutableArray array];
  NSUInteger count = 0;
  double start = 0, next = 0;
  uint8_t previous[72][128] = {};
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:60];
  while (reader.status == AVAssetReaderStatusReading) {
    if (ShatterFilmClientGone(input)) {
      [reader cancelReading];
      return ShatterFail(error, @"refused", @"The video export was canceled.");
    }
    if (until.timeIntervalSinceNow < 0) {
      [reader cancelReading];
      return ShatterFail(error, @"timeout", @"Try a shorter clip to find still parts.");
    }
    BOOL failed = NO;
    @autoreleasepool {
      CMSampleBufferRef sample = [frames copyNextSampleBuffer];
      if (!sample) break;
      double t = Presentation(sample);
      if (!isfinite(t) || ++count > ShatterFrameLimit) {
        CFRelease(sample);
        [reader cancelReading];
        return ShatterFail(error, @"refused", @"Choose a video with readable times and up to 10 million frames.");
      }
      if (t >= next) {
        CVPixelBufferRef pixel = CMSampleBufferGetImageBuffer(sample);
        failed = !pixel || CVPixelBufferLockBaseAddress(pixel, kCVPixelBufferLock_ReadOnly);
        if (!failed) {
          size_t w = CVPixelBufferGetWidthOfPlane(pixel, 0), h = CVPixelBufferGetHeightOfPlane(pixel, 0);
          size_t stride = CVPixelBufferGetBytesPerRowOfPlane(pixel, 0);
          const uint8_t *luma = CVPixelBufferGetBaseAddressOfPlane(pixel, 0);
          if (!luma || !ShatterMovieSize(w, h) || stride < w || stride > SIZE_MAX / h) {
            CVPixelBufferUnlockBaseAddress(pixel, kCVPixelBufferLock_ReadOnly);
            CFRelease(sample);
            [reader cancelReading];
            return ShatterFail(error, @"refused", @"Could not read the video frame.");
          }
          int changes = 0;
          for (int y = 0; y < 72; y++) for (int x = 0; x < 128; x++) {
            uint8_t v = luma[((2*y+1)*h/144)*stride + (2*x+1)*w/256];
            if (abs((int)v - previous[y][x]) > 8) changes++;
            previous[y][x] = v;
          }
          CVPixelBufferUnlockBaseAddress(pixel, kCVPixelBufferLock_ReadOnly);
          if (changes > 3) {
            if (t - start >= 1.5) [ranges addObject:@[@(start + .25), @(t - .25)]];
            start = t;
          }
          next = t + .24;
        }
      }
      CFRelease(sample);
    }
    if (failed) return ShatterFail(error, @"failed", @"Cannot read this frame.");
  }
  if (reader.status != AVAssetReaderStatusCompleted) { *error = reader.error; return nil; }
  double end = CMTimeGetSeconds(movie.duration);
  if (end - start >= 1.5) [ranges addObject:@[@(start + .25), @(end - .25)]];
  return @{@"ranges":ranges};
}

static CIImage *Shift(CIImage *image, CGFloat x, CGFloat y) {
  return [image imageByApplyingTransform:CGAffineTransformMakeTranslation(x, y)];
}

static CIImage *Surface(CGContextRef context) {
  CGImageRef image = CGBitmapContextCreateImage(context);
  CIImage *result = image ? [CIImage imageWithCGImage:image] : nil;
  if (image) CGImageRelease(image);
  CGContextRelease(context);
  return result;
}

static CGContextRef Canvas(CGSize size) {
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef c = CGBitmapContextCreate(NULL, size.width, size.height, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  return c;
}

static CIImage *Overlay(CGSize size, NSArray *marks) {
  CGContextRef empty = Canvas(CGSizeMake(1,1));
  if (!empty) return nil;
  CGImageRef source = CGBitmapContextCreateImage(empty);
  CGContextRelease(empty);
  if (!source) return nil;
  CGImageRef image = ShatterMarkedImage(source, size.width, size.height, marks, NO);
  CGImageRelease(source);
  if (!image) return nil;
  CIImage *layer = [CIImage imageWithCGImage:image];
  CGImageRelease(image);
  return layer;
}

static CIColor *Color(NSString *hex) {
  unsigned int v = 0;
  if (hex.length >= 7) [[NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(1,6)]] scanHexInt:&v];
  return [CIColor colorWithRed:(v>>16)/255. green:((v>>8)&255)/255. blue:(v&255)/255. alpha:1];
}

@interface ShatterFilm : NSObject
@property CIContext *context;
@property CGFloat sdrHeadroom;
@property BOOL straightAlpha;
@property CGRect crop;
@property CGRect canvas;
@property CGRect inset;
@property CGSize source;
@property CGAffineTransform orientation;
@property NSArray *marks;
@property NSArray *events;
@property CIImage *background;
@property CIImage *mask;
@property CIImage *cursor;
@property BOOL smooth;
@property NSArray *visible;
@property CIImage *labels;
@end

@implementation ShatterFilm
- (BOOL)prepare:(NSDictionary *)plan track:(AVAssetTrack *)track error:(ShatterError)error {
  CMFormatDescriptionRef format = (__bridge CMFormatDescriptionRef)track.formatDescriptions.firstObject;
  NSString *alpha = (__bridge NSString *)CMFormatDescriptionGetExtension(format,kCMFormatDescriptionExtension_AlphaChannelMode);
  _straightAlpha = [plan[@"codec"] isEqual:@"prores4444"] &&
      ![alpha isEqual:(__bridge NSString *)kCMFormatDescriptionAlphaChannelMode_PremultipliedAlpha];
  if ([plan[@"tone_map"] isEqual:@"system"]) {
    NSString *transfer = (__bridge NSString *)CMFormatDescriptionGetExtension(format,kCMFormatDescriptionExtension_TransferFunction);
    _sdrHeadroom = [transfer isEqual:AVVideoTransferFunction_ITU_R_2100_HLG] ? 12 : 50;
  }
  NSMutableDictionary *contextOptions = [@{kCIContextCacheIntermediates:@NO,
      kCIContextOutputPremultiplied:@(!_straightAlpha)} mutableCopy];
  if (!_sdrHeadroom) contextOptions[kCIContextWorkingColorSpace] = NSNull.null;
  _context = [CIContext contextWithOptions:contextOptions];
  NSMutableArray *marks = [NSMutableArray array];
  for (NSDictionary *m in plan[@"marks"]) {
    NSString *label = plan[@"overlays"][m[@"id"]];
    if (label) {
      NSMutableDictionary *overlay = [m mutableCopy];
      overlay[@"label"] = label;
      [marks addObject:overlay];
    } else [marks addObject:m];
  }
  _marks = marks;
  _events = plan[@"events"];
  CGSize natural = track.naturalSize;
  CGAffineTransform flip = CGAffineTransformMake(1,0,0,-1,0,natural.height);
  CGRect bounds = CGRectApplyAffineTransform((CGRect){CGPointZero,natural}, track.preferredTransform);
  _source = bounds.size;
  _orientation = CGAffineTransformConcat(CGAffineTransformConcat(flip, track.preferredTransform),
      CGAffineTransformMake(1,0,0,-1,-bounds.origin.x,CGRectGetMaxY(bounds)));
  _crop = (CGRect){CGPointZero,_source};
  NSDictionary *back = nil;
  for (NSDictionary *m in _marks) {
    if ([m[@"kind"] isEqual:@"crop"]) {
      _crop = ShatterRect(m);
      _crop.origin.y = _source.height - CGRectGetMaxY(_crop);
    }
    if ([m[@"kind"] isEqual:@"backdrop"]) back = m;
    if ([m[@"kind"] isEqual:@"pointer"]) {
      _smooth = [m[@"smooth"] ?: @YES boolValue];
      CGFloat size = [m[@"size"] ?: @36 doubleValue];
      _cursor = Overlay(CGSizeMake(ceil(size)+32,ceil(size)+32), @[@{@"kind":@"cursor",@"size":@(size),@"x":@16,@"y":@16}]);
      if (!_cursor) return NO;
    }
  }
  CGFloat pad = back ? round([back[@"pad"] ?: @64 doubleValue]) : 0;
  CGFloat w = _crop.size.width + 2*pad, h = _crop.size.height + 2*pad;
  if (CGRectIsEmpty(_crop) || !CGRectContainsRect((CGRect){CGPointZero,_source}, _crop) || !(pad >= 0 && pad <= 32768)) {
    ShatterFail(error, @"refused", @"Choose a different crop or a smaller output width.");
    return NO;
  }
  CGFloat scale = MIN(1, MIN(MIN([plan[@"width"] doubleValue]/w, 4096./h), sqrt(9437184./(w*h))));
  CGFloat width = MAX(2, 2*floor(w*scale/2)), height = MAX(2, 2*floor(h*scale/2));
  _canvas = CGRectMake(0, 0, MAX(16, width), MAX(16, height));
  CGFloat padX = (_canvas.size.width-width)/2 + MIN(round(pad*scale), width/2-1);
  CGFloat padY = (_canvas.size.height-height)/2 + MIN(round(pad*scale), height/2-1);
  _inset = CGRectInset(_canvas, padX, padY);
  if (!back) return YES;
  CGContextRef c = Canvas(_canvas.size);
  if (!c) return NO;
  NSArray *colors = back[@"colors"] ?: @[@"#1E1E2E", @"#45475A"];
  if ([back[@"style"] isEqual:@"gradient"] && colors.count > 1) {
    NSMutableArray *ramp = [NSMutableArray array];
    for (NSString *s in colors) [ramp addObject:CFBridgingRelease(CGColorCreateCopyWithAlpha([NSColor colorWithCIColor:Color(s)].CGColor,1))];
    CGGradientRef gradient = CGGradientCreateWithColors(CGBitmapContextGetColorSpace(c), (__bridge CFArrayRef)ramp, NULL);
    CGContextDrawLinearGradient(c, gradient, CGPointMake(0,_canvas.size.height), CGPointMake(_canvas.size.width,0),0);
    CGGradientRelease(gradient);
  } else {
    CIColor *ink = Color(back[@"color"] ?: colors.firstObject);
    CGContextSetRGBFillColor(c,ink.red,ink.green,ink.blue,1);
    CGContextFillRect(c,_canvas);
  }
  CGFloat radius = MIN([back[@"radius"] ?: @12 doubleValue]*scale, MIN(_inset.size.width,_inset.size.height)/2);
  CGPathRef path = CGPathCreateWithRoundedRect(_inset,radius,radius,NULL);
  CGFloat shadow = [back[@"shadow"] ?: @0.4 doubleValue];
  CGColorRef shade = CGColorCreateGenericGray(0,shadow);
  CGContextSetShadowWithColor(c, CGSizeMake(0,-pad*scale*.12),pad*scale*.46,shade);
  CGColorRelease(shade);
  CGContextSetRGBFillColor(c,0,0,0,1);
  CGContextAddPath(c,path);
  CGContextFillPath(c);
  _background = Surface(c);
  c = Canvas(_canvas.size);
  if (c) {
    CGContextSetRGBFillColor(c,1,1,1,1);
    CGContextAddPath(c,path);
    CGContextFillPath(c);
    _mask = Surface(c);
  }
  CGPathRelease(path);
  return _mask && _background;
}

- (CIImage *)pointer:(double)t over:(CIImage *)image {
  double ms = t*1000;
  NSUInteger lo = 0, hi = _events.count;
  while (lo < hi) {
    NSUInteger mid = (lo+hi)/2;
    if ([_events[mid][0] doubleValue] <= ms) lo = mid+1; else hi = mid;
  }
  if (!lo) return image;
  NSArray *a = _events[lo-1];
  CGFloat x = [a[1] doubleValue], y = [a[2] doubleValue];
  if (x < 0) return image;
  if (_smooth && lo < _events.count) {
    NSArray *b = _events[lo];
    double begin = MAX([a[0] doubleValue], [b[0] doubleValue]-120);
    if ([b[1] doubleValue] >= 0 && ms > begin) {
      double progress = (ms-begin)/([b[0] doubleValue]-begin);
      x += ([b[1] doubleValue]-x)*progress;
      y += ([b[2] doubleValue]-y)*progress;
    }
  }
  return [Shift(_cursor, x-16, _source.height-y-_cursor.extent.size.height+16) imageByCompositingOverImage:image];
}

- (CIImage *)frame:(CVPixelBufferRef)pixel time:(double)t {
  if (!pixel) return [[CIImage imageWithColor:CIColor.blackColor] imageByCroppingToRect:_canvas];
  CIImage *image = [CIImage imageWithCVPixelBuffer:pixel];
  if (_sdrHeadroom) image = [image imageByApplyingFilter:@"CIToneMapHeadroom"
      withInputParameters:@{@"inputSourceHeadroom":@(_sdrHeadroom),@"inputTargetHeadroom":@1}];
  image = [image imageByApplyingTransform:_orientation];
  CGRect view = _crop;
  NSMutableArray *labels = [NSMutableArray array];
  for (NSDictionary *m in _marks) {
    if (t < [m[@"from"] doubleValue] || (m[@"to"] && t >= [m[@"to"] doubleValue])) continue;
    NSString *kind = m[@"kind"];
    if ([kind isEqual:@"redact"] || [kind isEqual:@"pixelate"]) {
      CGRect box = CGRectIntegral(ShatterRect(m));
      box.origin.y = _source.height - CGRectGetMaxY(box);
      CIImage *cover;
      if ([kind isEqual:@"redact"]) cover = [CIImage imageWithColor:Color(m[@"color"])];
      else {
        CGFloat block = MAX(8, [m[@"size"] ?: @(ceil(box.size.height/3)) doubleValue]);
        CIImage *part = [[image imageByCroppingToRect:box] imageByClampingToExtent];
        cover = [part imageByApplyingFilter:@"CIPixellate" withInputParameters:@{kCIInputScaleKey:@(block),
            kCIInputCenterKey:[CIVector vectorWithX:box.origin.x+block/2 Y:box.origin.y+block/2]}];
      }
      image = [[cover imageByCroppingToRect:box] imageByCompositingOverImage:image];
    } else if ([kind isEqual:@"zoom"]) {
      double fade = MIN(t-[m[@"from"] doubleValue],[m[@"to"] doubleValue]-t);
      double f = MIN(1,fade/.32);
      double scale = [m[@"zoom"] doubleValue];
      CGFloat dx = _crop.size.width - _crop.size.width/scale, dy = _crop.size.height - _crop.size.height/scale;
      CGRect target = CGRectMake(_crop.origin.x + dx*MIN(1,MAX(0,([m[@"x"] doubleValue]-_crop.origin.x)/_crop.size.width)),
                        _crop.origin.y + dy*MIN(1,MAX(0,(_source.height-[m[@"y"] doubleValue]-_crop.origin.y)/_crop.size.height)),
                        _crop.size.width-dx,_crop.size.height-dy);
      CGFloat blend = f*f*(3-2*f);
      view = CGRectMake(view.origin.x + (target.origin.x-view.origin.x)*blend, view.origin.y + (target.origin.y-view.origin.y)*blend,
                        view.size.width + (target.size.width-view.size.width)*blend, view.size.height + (target.size.height-view.size.height)*blend);
    } else if (m[@"label"]) [labels addObject:m];
  }
  if (_cursor) image = [self pointer:t over:image];
  if (![_visible isEqual:labels]) {
    _visible = labels;
    _labels = labels.count ? Overlay(_source, labels) : nil;
    if (labels.count && !_labels) return nil;
  }
  if (_labels) image = [_labels imageByCompositingOverImage:image];
  CGFloat sx = _inset.size.width/view.size.width, sy = _inset.size.height/view.size.height;
  image = [[[image imageByCroppingToRect:_crop] imageByClampingToExtent] imageByApplyingTransform:
      CGAffineTransformMake(sx,0,0,sy,_inset.origin.x-view.origin.x*sx,_inset.origin.y-view.origin.y*sy)];
  if (_mask) image = [image imageByApplyingFilter:@"CIBlendWithAlphaMask" withInputParameters:@{kCIInputMaskImageKey:_mask,kCIInputBackgroundImageKey:_background}];
  else if (!CGRectEqualToRect(_canvas,_inset)) image = [[image imageByCroppingToRect:_inset] imageByCompositingOverImage:[CIImage imageWithColor:CIColor.blackColor]];
  return [image imageByCroppingToRect:_canvas];
}
@end

static NSArray *Tracks(AVAsset *movie, AVMediaType type) {
  NSMutableArray *tracks = [NSMutableArray array];
  for (AVAssetTrack *track in movie.tracks) if ([track.mediaType isEqual:type]) [tracks addObject:track];
  return tracks;
}

static AVAssetReaderAudioMixOutput *Audio(AVAsset *movie, NSArray *spans, float volume, AVAssetReader *__strong *reader, ShatterError error) {
  AVMutableComposition *composition = [AVMutableComposition composition];
  NSMutableArray *inputs = [NSMutableArray array];
  for (AVAssetTrack *track in Tracks(movie,AVMediaTypeAudio)) {
    AVMutableCompositionTrack *dest = [composition addMutableTrackWithMediaType:AVMediaTypeAudio preferredTrackID:kCMPersistentTrackID_Invalid];
    for (NSDictionary *span in spans) {
      CMTimeRange range = CMTimeRangeFromTimeToTime(Stamp([span[@"from"] doubleValue]),Stamp([span[@"to"] doubleValue]));
      CMTimeRange overlap = CMTimeRangeGetIntersection(range,track.timeRange);
      if (!CMTIMERANGE_IS_VALID(overlap) || CMTIMERANGE_IS_EMPTY(overlap)) continue;
      double rate = [span[@"rate"] doubleValue];
      CMTime at = CMTimeAdd(Stamp([span[@"at"] doubleValue]),CMTimeMultiplyByFloat64(CMTimeSubtract(overlap.start,range.start),1/rate));
      NSError *cause = nil;
      if (![dest insertTimeRange:overlap ofTrack:track atTime:at error:&cause]) { *error = cause; return nil; }
      if (rate != 1) [dest scaleTimeRange:CMTimeRangeMake(at,overlap.duration) toDuration:CMTimeMultiplyByFloat64(overlap.duration,1/rate)];
    }
    if (dest.segments.count == 0) { [composition removeTrack:dest]; continue; }
    AVMutableAudioMixInputParameters *level = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:dest];
    [level setVolume:volume atTime:kCMTimeZero];
    [inputs addObject:level];
  }
  if (!inputs.count) return nil;
  AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
  mix.inputParameters = inputs;
  NSError *cause = nil;
  *reader = [AVAssetReader assetReaderWithAsset:composition error:&cause];
  if (!*reader) { *error = cause; return nil; }
  NSDictionary *pcm = @{AVFormatIDKey:@(kAudioFormatLinearPCM),AVSampleRateKey:@48000,AVNumberOfChannelsKey:@2,
      AVLinearPCMBitDepthKey:@16,AVLinearPCMIsFloatKey:@NO,AVLinearPCMIsNonInterleaved:@NO};
  AVAssetReaderAudioMixOutput *audio = [AVAssetReaderAudioMixOutput assetReaderAudioMixOutputWithAudioTracks:composition.tracks audioSettings:pcm];
  audio.audioMix = mix;
  audio.audioTimePitchAlgorithm = AVAudioTimePitchAlgorithmVarispeed;
  if (![*reader canAddOutput:audio]) return ShatterFail(error, @"refused", @"Cannot mix this audio. Choose no sound.");
  [*reader addOutput:audio];
  if (![*reader startReading]) { *error = (*reader).error; return nil; }
  return audio;
}

static NSDictionary *Poster(AVAsset *movie, AVAssetTrack *track, NSDictionary *plan, ShatterError error) {
  ShatterFilm *film = [ShatterFilm new];
  if (![film prepare:plan track:track error:error]) return nil;
  double first = [plan[@"spans"][0][@"from"] doubleValue];
  NSError *cause = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
  if (!reader) { *error = cause; return nil; }
  AVAssetReaderTrackOutput *frames = Frames(reader, track, kCVPixelFormatType_32BGRA, error);
  if (!frames) return nil;
  CMSampleBufferRef held = NULL;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
  @try {
    while (reader.status == AVAssetReaderStatusReading) {
      if (until.timeIntervalSinceNow < 0) return ShatterFail(error, @"timeout", @"Try a shorter video.");
      @autoreleasepool {
        CMSampleBufferRef sample = [frames copyNextSampleBuffer];
        if (!sample) break;
        if (Presentation(sample) > first) { CFRelease(sample); break; }
        if (held) CFRelease(held);
        held = sample;
        if (Presentation(held) == first) break;
      }
    }
    if (reader.status == AVAssetReaderStatusFailed) { *error = reader.error; return nil; }
    CIImage *image = [film frame:held ? CMSampleBufferGetImageBuffer(held) : NULL time:first];
    if (!image) return nil;
    CGFloat scale = MIN(1, 1280./MAX(image.extent.size.width,image.extent.size.height));
    image = [image imageByApplyingTransform:CGAffineTransformMakeScale(scale,scale)];
    CGImageRef frame = [film.context createCGImage:image fromRect:image.extent];
    if (!frame) return nil;
    NSData *data = ShatterEncodeImage(frame,UTTypePNG,nil);
    CGImageRelease(frame);
    if (!data || !ShatterWriteImage(data,plan[@"out"],NSDataWritingWithoutOverwriting,error)) return nil;
    return @{@"changed":@YES};
  } @finally {
    if (held) CFRelease(held);
    if (reader.status == AVAssetReaderStatusReading) [reader cancelReading];
  }
}

static NSArray<NSNumber *> *VisualEdges(NSArray *marks) {
  NSSet *visual = [NSSet setWithArray:@[@"redact", @"pixelate", @"zoom"]];
  NSMutableSet *edges = [NSMutableSet set];
  for (NSDictionary *mark in marks) {
    if (!mark[@"label"] && ![visual containsObject:mark[@"kind"]]) continue;
    if (mark[@"from"]) [edges addObject:mark[@"from"]];
    if (mark[@"to"]) [edges addObject:mark[@"to"]];
  }
  return [edges.allObjects sortedArrayUsingSelector:@selector(compare:)];
}

BOOL ShatterWriteFrame(AVAssetWriterInput *input, CVPixelBufferRef frame, CMTime at, CMTime until, ShatterError error) {
  CMVideoFormatDescriptionRef format = NULL;
  CMSampleBufferRef sample = NULL;
  CMSampleTimingInfo timing = {CMTimeSubtract(until,at), at, kCMTimeInvalid};
  OSStatus status = CMVideoFormatDescriptionCreateForImageBuffer(NULL,frame,&format);
  if (status == noErr) status = CMSampleBufferCreateReadyWithImageBuffer(NULL,frame,format,&timing,&sample);
  if (format) CFRelease(format);
  if (status != noErr) {
    ShatterFail(error, @"failed", @"Cannot assign the frame's time in the exported video.");
    return NO;
  }
  BOOL written = [input appendSampleBuffer:sample];
  CFRelease(sample);
  return written;
}

static NSDictionary *FilmColor(AVAssetTrack *track, BOOL deep) {
  CMFormatDescriptionRef format = (__bridge CMFormatDescriptionRef)track.formatDescriptions.firstObject;
  NSDictionary *tags = (__bridge NSDictionary *)CMFormatDescriptionGetExtensions(format);
  NSString *primaries = tags[(id)kCMFormatDescriptionExtension_ColorPrimaries];
  NSString *transfer = tags[(id)kCMFormatDescriptionExtension_TransferFunction];
  NSString *matrix = tags[(id)kCMFormatDescriptionExtension_YCbCrMatrix];
  if (deep && ([primaries isEqual:AVVideoColorPrimaries_ITU_R_2020] || [primaries isEqual:AVVideoColorPrimaries_P3_D65]) &&
      ([transfer isEqual:AVVideoTransferFunction_SMPTE_ST_2084_PQ] || [transfer isEqual:AVVideoTransferFunction_ITU_R_2100_HLG] ||
       [transfer isEqual:AVVideoTransferFunction_ITU_R_709_2]) &&
      ([matrix isEqual:AVVideoYCbCrMatrix_ITU_R_2020] || [matrix isEqual:AVVideoYCbCrMatrix_ITU_R_709_2]))
    return @{AVVideoColorPrimariesKey:primaries,AVVideoTransferFunctionKey:transfer,AVVideoYCbCrMatrixKey:matrix};
  return @{AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,
           AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2};
}

static BOOL ProResSpace(NSDictionary *plan, CGSize size, AVAssetTrack *track, ShatterError error) {
  double fps = track.nominalFrameRate > 0 ? track.nominalFrameRate : 30;
  double frames = [plan[@"marks"] count] * 2;
  for (NSDictionary *span in plan[@"spans"])
    frames += 2 + ceil(([span[@"to"] doubleValue] - [span[@"from"] doubleValue]) * fps);
  double bytesPerPixel = [plan[@"codec"] isEqual:@"prores4444"] ? 2 : 1;
  double bytes = 1048576 + frames * size.width * size.height * bytesPerPixel + [plan[@"duration"] doubleValue] * 16000;
  if (bytes > ShatterMovieByteLimit) {
    ShatterFail(error, @"refused", @"The estimated ProRes export exceeds 32 GiB. Shorten the clip or reduce its width.");
    return NO;
  }
  NSString *stage = [plan[@"out"] stringByDeletingLastPathComponent];
  NSString *destination = [plan[@"destination"] stringByDeletingLastPathComponent] ?: stage;
  for (NSString *folder in @[stage, destination]) {
    struct statfs space;
    if (statfs(folder.fileSystemRepresentation, &space) != 0) {
      ShatterFail(error, @"failed", @"Could not measure free space for this ProRes export. Choose an existing folder.");
      return NO;
    }
    if ((double)space.f_bavail * space.f_bsize < bytes) {
      ShatterFail(error, @"refused", @"There is not enough free space for ProRes. Free space or shorten the clip.");
      return NO;
    }
  }
  return YES;
}

static NSDictionary *Compose(AVAsset *movie, AVAssetTrack *track, NSDictionary *plan, ShatterFilmProgress stopped, ShatterError error) {
  ShatterFilm *film = [ShatterFilm new];
  if (![film prepare:plan track:track error:error]) return nil;
  NSArray *spans = plan[@"spans"];
  double duration = [plan[@"duration"] doubleValue];
  if (!spans.count || spans.count > 4001 || !ShatterMovieRate(duration, 0) || !ShatterPath(plan[@"out"])) return ShatterFail(error, @"usage", @"Choose a time range and output.");
  NSString *name = plan[@"codec"] ?: @"h264";
  BOOL pro = [name hasPrefix:@"prores"];
  CGSize size = film.canvas.size;
  if (pro && !ProResSpace(plan,size,track,error)) return nil;
  if ([plan[@"dry"] boolValue]) return @{};
  NSURL *out = [NSURL fileURLWithPath:plan[@"out"]];
  NSError *cause = nil;
  AVFileType type = [out.pathExtension.lowercaseString isEqual:@"mov"] ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
  AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:out fileType:type error:&cause];
  if (!writer) { *error = cause; return nil; }
  writer.movieTimeScale = FilmTimeScale;
  int fps = MIN(120,MAX(1,lround(track.nominalFrameRate)));
  AVVideoCodecType codec = @{@"h264":AVVideoCodecTypeH264, @"hevc":AVVideoCodecTypeHEVC,
      @"prores422":AVVideoCodecTypeAppleProRes422, @"prores4444":AVVideoCodecTypeAppleProRes4444}[name];
  BOOL deep = pro || ([name isEqual:@"hevc"] && [plan[@"bit_depth"] intValue] >= 10);
  OSType pixel = deep ? kCVPixelFormatType_64RGBAHalf : kCVPixelFormatType_32BGRA;
  OSType readPixel = film.sdrHeadroom ? kCVPixelFormatType_64RGBAHalf : pixel;
  NSDictionary *colors = FilmColor(track,deep);
  NSMutableDictionary *settings = [@{AVVideoCodecKey:codec,AVVideoWidthKey:@(size.width),AVVideoHeightKey:@(size.height),
      AVVideoColorPropertiesKey:colors} mutableCopy];
  NSMutableDictionary *compression = [NSMutableDictionary dictionary];
  CFStringRef alphaMode = NULL;
  if ([name isEqual:@"prores4444"]) {
    alphaMode = film.straightAlpha ? kCVImageBufferAlphaChannelMode_StraightAlpha : kCVImageBufferAlphaChannelMode_PremultipliedAlpha;
    compression[(id)kVTCompressionPropertyKey_AlphaChannelMode] = (__bridge NSString *)alphaMode;
  }
  if (!pro) {
    [compression addEntriesFromDictionary:@{AVVideoExpectedSourceFrameRateKey:@(fps),AVVideoAllowFrameReorderingKey:@NO,
        AVVideoMaxKeyFrameIntervalKey:@(fps*2)}];
    if ([plan[@"bitrate"] doubleValue] > 0) compression[AVVideoAverageBitRateKey] = plan[@"bitrate"];
    if (plan[@"quality"]) compression[(id)kVTCompressionPropertyKey_Quality] = @([plan[@"quality"] doubleValue]/100);
    if (deep) compression[AVVideoProfileLevelKey] = (id)kVTProfileLevel_HEVC_Main10_AutoLevel;
  }
  NSData *mastering = nil, *light = nil;
  NSString *transfer = colors[AVVideoTransferFunctionKey];
  if ([transfer isEqual:AVVideoTransferFunction_SMPTE_ST_2084_PQ] || [transfer isEqual:AVVideoTransferFunction_ITU_R_2100_HLG]) {
    CMFormatDescriptionRef format = (__bridge CMFormatDescriptionRef)track.formatDescriptions.firstObject;
    id masterTag = (__bridge id)CMFormatDescriptionGetExtension(format,kCMFormatDescriptionExtension_MasteringDisplayColorVolume);
    id lightTag = (__bridge id)CMFormatDescriptionGetExtension(format,kCMFormatDescriptionExtension_ContentLightLevelInfo);
    if ([masterTag isKindOfClass:NSData.class] && [masterTag length] == 24) mastering = masterTag;
    if ([lightTag isKindOfClass:NSData.class] && [lightTag length] == 4) light = lightTag;
    if (mastering) compression[(id)kVTCompressionPropertyKey_MasteringDisplayColorVolume] = mastering;
    if (light) compression[(id)kVTCompressionPropertyKey_ContentLightLevelInfo] = light;
  }
  if (compression.count) settings[AVVideoCompressionPropertiesKey] = compression;
  if (![writer canApplyOutputSettings:settings forMediaType:AVMediaTypeVideo])
    return ShatterFail(error, @"refused", [NSString stringWithFormat:@"Apple cannot encode %@ with these settings.",name]);
  AVAssetWriterInput *video = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:settings];
  video.mediaTimeScale = FilmTimeScale;
  NSDictionary *attrs = @{(id)kCVPixelBufferPixelFormatTypeKey:@(pixel),
      (id)kCVPixelBufferWidthKey:@(size.width),(id)kCVPixelBufferHeightKey:@(size.height),(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
  if (![writer canAddInput:video]) return ShatterFail(error, @"refused", @"Choose a smaller output width.");
  [writer addInput:video];
  NSError *readError = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&readError];
  if (!reader) { *error = readError; return nil; }
  AVAssetReaderTrackOutput *frames = Frames(reader,track,readPixel,error);
  if (!frames) return nil;
  AVAssetReader *audioReader = nil;
  AVAssetReaderAudioMixOutput *sound = nil;
  AVAssetWriterInput *audio = nil;
  float volume = [plan[@"volume"] floatValue];
  if (volume > 0 && Tracks(movie,AVMediaTypeAudio).count) {
    sound = Audio(movie,spans,volume,&audioReader,error);
    if (*error) return nil;
    if (sound) {
      audio = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:
          @{AVFormatIDKey:@(kAudioFormatMPEG4AAC),AVSampleRateKey:@48000,AVNumberOfChannelsKey:@2,AVEncoderBitRateKey:@96000}];
      if (![writer canAddInput:audio]) return ShatterFail(error, @"refused", @"Cannot encode audio. Choose no sound.");
      [writer addInput:audio];
    }
  }
  if (![writer startWriting]) return ShatterFail(error, @"refused",
      [NSString stringWithFormat:@"Apple could not start the %@ encoder. Check the frame size and disk space.",name]);
  [writer startSessionAtSourceTime:kCMTimeZero];
  BOOL ended = NO, silent = !sound;
  NSArray<NSNumber *> *edges = VisualEdges(film.marks);
  NSUInteger index = 0, edge = 0, count = 0, read = 0;
  CMTime last = kCMTimeInvalid, end = Stamp(duration);
  double boundary = [spans.firstObject[@"from"] doubleValue];
  BOOL exhausted = NO;
  CMSampleBufferRef held = NULL, pending = NULL;
  CVPixelBufferRef previous = NULL;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:115];
  CVPixelBufferPoolRef pool = NULL;
  NSError *failure = nil;
  CGColorSpaceRef outputColor = film.sdrHeadroom ? CGColorSpaceCreateWithName(kCGColorSpaceITUR_709) : NULL;
  @try {
    if (CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)attrs, &pool) != kCVReturnSuccess)
      return ShatterFail(error, @"failed", @"Cannot allocate video frames. Try a smaller video.");
    while (!ended || !silent) @autoreleasepool {
      if (stopped && stopped(count ? CMTimeGetSeconds(last) : 0, &failure)) return nil;
      if (ShatterFilmClientGone(plan)) { failure = ShatterRefusal(@"refused", @"The video export was canceled."); return nil; }
      if (until.timeIntervalSinceNow < 0) { failure = ShatterRefusal(@"timeout", @"Try a shorter video."); return nil; }
      if (writer.status != AVAssetWriterStatusWriting) { failure = writer.error; return nil; }
      BOOL advanced = NO;
      if (!silent && audio.readyForMoreMediaData) {
        advanced = YES;
        CMSampleBufferRef sample = [sound copyNextSampleBuffer];
        if (sample) {
          BOOL ok = [audio appendSampleBuffer:sample];
          CFRelease(sample);
          if (!ok) { failure = writer.error; return nil; }
        } else {
          if (audioReader.status != AVAssetReaderStatusCompleted) { failure = audioReader.error; return nil; }
          [audio markAsFinished];
          silent = YES;
        }
      }
      if (!ended && video.readyForMoreMediaData) {
        advanced = YES;
        NSError *frameError = nil;
        if (index == spans.count) {
          if (previous && !ShatterWriteFrame(video,previous,last,end,&frameError)) {
            failure = frameError ?: writer.error;
            return nil;
          }
          [video markAsFinished];
          ended = YES;
          continue;
        }
        if (!pending && !exhausted) {
          pending = [frames copyNextSampleBuffer];
          if (!pending && reader.status != AVAssetReaderStatusCompleted) { failure = reader.error; return nil; }
          if (pending && (++read > ShatterFrameLimit || !isfinite(Presentation(pending)) || !CMSampleBufferGetImageBuffer(pending))) {
            failure = ShatterRefusal(@"refused", @"Choose a video with readable frames and times, up to 10 million frames.");
            return nil;
          }
          exhausted = !pending;
        }
        NSDictionary *span = spans[index];
        double from = [span[@"from"] doubleValue], to = [span[@"to"] doubleValue];
        double at = [span[@"at"] doubleValue], rate = [span[@"rate"] doubleValue];
        double t = pending ? Presentation(pending) : INFINITY;
        BOOL forced = boundary < to && t > boundary;
        if (forced) {
          t = boundary;
          while (edge < edges.count && edges[edge].doubleValue <= t) edge++;
          boundary = edge < edges.count ? MIN(to, edges[edge].doubleValue) : to;
        } else if (t >= to) {
          index++;
          if (index < spans.count) boundary = [spans[index][@"from"] doubleValue];
          continue;
        } else {
          if (held) CFRelease(held);
          held = pending;
          pending = NULL;
          if (t == boundary && boundary < to) continue;
        }
        if (t < from) continue;
        if (count >= ShatterFrameLimit) {
          failure = ShatterRefusal(@"refused", @"Choose an output with up to 10 million frames.");
          return nil;
        }
        CMTime stamp = Stamp(at + (t-from)/rate);
        if (CMTimeCompare(stamp, end) >= 0 || (count && CMTimeCompare(stamp, last) <= 0)) continue;
        if (!forced && (CMTimeCompare(stamp, Stamp(at + (boundary-from)/rate)) >= 0 ||
                        (rate > 1 && count && CMTimeGetSeconds(CMTimeSubtract(stamp, last)) < .95/MAX(30,fps)))) continue;
        if (previous) {
          if (!ShatterWriteFrame(video,previous,last,stamp,&frameError)) {
            failure = frameError ?: writer.error;
            return nil;
          }
          CVPixelBufferRelease(previous);
          previous = NULL;
        }
        CIImage *image = [film frame:held ? CMSampleBufferGetImageBuffer(held) : NULL time:t];
        if (!image || CVPixelBufferPoolCreatePixelBuffer(NULL,pool,&previous) != kCVReturnSuccess) {
          failure = ShatterRefusal(@"failed", @"Cannot draw this frame. Try a smaller video.");
          return nil;
        }
        [film.context render:image toCVPixelBuffer:previous bounds:film.canvas colorSpace:outputColor];
        if (alphaMode) CVBufferSetAttachment(previous,kCVImageBufferAlphaChannelModeKey,alphaMode,kCVAttachmentMode_ShouldPropagate);
        if (mastering) CVBufferSetAttachment(previous,kCVImageBufferMasteringDisplayColorVolumeKey,(__bridge CFDataRef)mastering,kCVAttachmentMode_ShouldPropagate);
        if (light) CVBufferSetAttachment(previous,kCVImageBufferContentLightLevelInfoKey,(__bridge CFDataRef)light,kCVAttachmentMode_ShouldPropagate);
        last = stamp;
        count++;
        struct stat file;
        if (pro && count % 16 == 0 && stat(out.fileSystemRepresentation, &file) == 0 &&
            (uint64_t)file.st_size > ShatterMovieByteLimit) {
          failure = ShatterRefusal(@"refused", @"The ProRes export exceeds 32 GiB. Shorten the clip or reduce its width.");
          return nil;
        }
      }
      if (!advanced) [NSThread sleepForTimeInterval:.001];
    }
    if (!count) return ShatterFail(error, @"refused", @"Keep at least one frame.");
    [writer endSessionAtSourceTime:end];
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(finished); }];
    if (!FilmWait(finished,plan,15,stopped,error)) return nil;
    if (writer.status != AVAssetWriterStatusCompleted) { *error = writer.error; return nil; }
  } @finally {
    if (writer.status == AVAssetWriterStatusWriting) [writer cancelWriting];
    if (reader.status == AVAssetReaderStatusReading) [reader cancelReading];
    if (audioReader.status == AVAssetReaderStatusReading) [audioReader cancelReading];
    if (held) CFRelease(held);
    if (pending) CFRelease(pending);
    if (previous) CVPixelBufferRelease(previous);
    if (pool) CVPixelBufferPoolRelease(pool);
    if (outputColor) CGColorSpaceRelease(outputColor);
    if (failure) *error = failure;
  }
  NSNumber *bytes = nil;
  if (![out getResourceValue:&bytes forKey:NSURLFileSizeKey error:&cause]) { *error = cause; return nil; }
  if (pro && bytes.unsignedLongLongValue > ShatterMovieByteLimit)
    return ShatterFail(error, @"refused", @"The ProRes export exceeds 32 GiB. Shorten the clip or reduce its width.");
  AVAsset *render = [AVURLAsset URLAssetWithURL:out options:@{AVURLAssetPreferPreciseDurationAndTimingKey:@YES}];
  return @{@"w":@(size.width),@"h":@(size.height),@"bytes":bytes,@"duration":@(CMTimeGetSeconds(render.duration)),
           @"audio_tracks":@(Tracks(render,AVMediaTypeAudio).count),@"frames":@(count)};
}

NSDictionary *ShatterConvertFilm(NSDictionary *plan, ShatterFilmProgress stopped, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(plan,error);
  if (!movie) return nil;
  return Compose(movie,Tracks(movie,AVMediaTypeVideo).firstObject,plan,stopped,error);
}

void ShatterOpenFilm(void) {
  ShatterRegister(@"film.check-client", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The video export was canceled.");
    return @{};
  });
  for (NSString *op in @[@"film.still", @"film.render", @"film.poster", @"film.prores-budget"]) {
    ShatterRegister(op, ^NSDictionary *(NSDictionary *input, ShatterError error) {
      AVURLAsset *movie = ShatterReadMovie(input,error);
      if (!movie) return nil;
      AVAssetTrack *video = Tracks(movie,AVMediaTypeVideo).firstObject;
      if (!video) return ShatterFail(error, @"refused", @"Choose a readable video.");
      if ([op isEqual:@"film.poster"]) return Poster(movie,video,input,error);
      if ([op isEqual:@"film.prores-budget"]) {
        NSMutableDictionary *budget = input.mutableCopy;
        budget[@"dry"] = @YES;
        return Compose(movie,video,budget,nil,error);
      }
      return [op isEqual:@"film.still"] ? Still(movie,video,input,error) : Compose(movie,video,input,nil,error);
    });
  }
}
