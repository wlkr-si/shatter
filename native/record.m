#import "bridge.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreText/CoreText.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static id Refuse(NSError **error, NSString *code, NSString *message) {
  *error = ShatterRefusal(code, message);
  return nil;
}

static BOOL Wait(dispatch_semaphore_t done, double seconds, NSError **error) {
  if (!dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC))) return YES;
  Refuse(error, @"timeout", @"The video operation took too long. Try a shorter clip.");
  return NO;
}

static NSURL *VideoURL(NSDictionary *input, NSString *key, NSError **error) {
  NSString *path = input[key];
  if (![path isKindOfClass:NSString.class] || !path.length || [path containsString:@"\0"]) {
    return Refuse(error, @"usage", [NSString stringWithFormat:@"Supply a file name for %@.", key]);
  }
  NSURL *url = [NSURL fileURLWithPath:path.stringByExpandingTildeInPath];
  BOOL folder = NO;
  BOOL exists = [NSFileManager.defaultManager fileExistsAtPath:url.path isDirectory:&folder];
  if ([key isEqual:@"path"]) {
    if (!exists || folder) return Refuse(error, @"not-found", @"Choose an existing video file.");
  } else if (exists) {
    return Refuse(error, @"conflict", @"Choose a new output path. That name is already in use.");
  }
  return url;
}

static AVURLAsset *Movie(NSDictionary *input, NSError **error) {
  NSURL *url = VideoURL(input, @"path", error);
  if (!url) return nil;
  AVURLAsset *movie = [AVURLAsset URLAssetWithURL:url options:@{AVURLAssetPreferPreciseDurationAndTimingKey : @YES}];
  for (AVAssetTrack *track in movie.tracks) {
    if ([track.mediaType isEqual:AVMediaTypeVideo] && CMTIME_IS_NUMERIC(movie.duration) && movie.duration.value > 0) return movie;
  }
  return Refuse(error, @"refused", @"Choose a readable movie with a video track.");
}

static NSDictionary *Info(AVURLAsset *movie) {
  AVAssetTrack *video = nil;
  int audio = 0;
  for (AVAssetTrack *track in movie.tracks) {
    if ([track.mediaType isEqual:AVMediaTypeVideo] && !video) video = track;
    if ([track.mediaType isEqual:AVMediaTypeAudio]) audio++;
  }
  CGSize size = CGSizeApplyAffineTransform(video.naturalSize, video.preferredTransform);
  CMFormatDescriptionRef format = (__bridge CMFormatDescriptionRef)video.formatDescriptions.firstObject;
  uint32_t code = CFSwapInt32HostToBig(format ? CMFormatDescriptionGetMediaSubType(format) : 0);
  NSString *codec = [[NSString alloc] initWithBytes:&code length:4 encoding:NSASCIIStringEncoding];
  NSNumber *bytes = nil;
  [movie.URL getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
  return @{@"path":movie.URL.path, @"w":@(lround(fabs(size.width))), @"h":@(lround(fabs(size.height))),
           @"duration":@(CMTimeGetSeconds(movie.duration)), @"fps":@(video.nominalFrameRate),
           @"audio_tracks":@(audio), @"codec":codec ?: @"unknown", @"bytes":bytes ?: @0};
}

static NSDictionary *Written(NSURL *out, NSError **error) {
  AVURLAsset *movie = Movie(@{@"path":out.path}, error);
  if (!movie) return nil;
  NSMutableDictionary *result = [Info(movie) mutableCopy];
  result[@"changed"] = @YES;
  return result;
}

static CMTime Seconds(double value) { return CMTimeMakeWithSeconds(value, 60000); }

static NSDictionary *Trim(NSDictionary *input, NSError **error) {
  AVURLAsset *movie = Movie(input, error);
  if (!movie) return nil;
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  double start = [input[@"from"] doubleValue], duration = CMTimeGetSeconds(movie.duration);
  double end = input[@"to"] ? [input[@"to"] doubleValue] : duration;
  if (!(0 <= start && start < end && end <= duration)) return Refuse(error, @"usage", @"Choose start and end times inside the video, in seconds.");
  AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:movie presetName:AVAssetExportPresetHighestQuality];
  if (![session.supportedFileTypes containsObject:AVFileTypeMPEG4]) return Refuse(error, @"refused", @"This video cannot be exported to MP4.");
  session.outputURL = out;
  session.outputFileType = AVFileTypeMPEG4;
  session.timeRange = CMTimeRangeFromTimeToTime(Seconds(start), Seconds(end));
  session.metadata = @[];
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  if (!Wait(done, 120, error)) {
    [session cancelExport];
    return nil;
  }
  if (session.status != AVAssetExportSessionStatusCompleted) {
    *error = session.error;
    return nil;
  }
  return Written(out, error);
}

static AVAssetImageGenerator *Frames(AVAsset *movie) {
  AVAssetImageGenerator *frames = [AVAssetImageGenerator assetImageGeneratorWithAsset:movie];
  frames.appliesPreferredTrackTransform = YES;
  frames.requestedTimeToleranceBefore = kCMTimeZero;
  frames.requestedTimeToleranceAfter = kCMTimeZero;
  return frames;
}

static CGImageRef CopyFrame(AVAssetImageGenerator *frames, CMTime time, NSError **error) {
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block id frame = nil;
  __block NSError *failure = nil;
  [frames generateCGImageAsynchronouslyForTime:time completionHandler:^(CGImageRef image, CMTime actual, NSError *problem) {
    frame = (__bridge id)image;
    failure = problem;
    dispatch_semaphore_signal(done);
  }];
  if (!Wait(done, 10, error)) {
    [frames cancelAllCGImageGeneration];
    return NULL;
  }
  if (!frame) *error = failure ?: ShatterRefusal(@"failed", @"The video frame could not be decoded.");
  return CGImageRetain((__bridge CGImageRef)frame);
}

static CGContextRef Bitmap(void *bytes, size_t width, size_t height, size_t stride) {
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef ctx = CGBitmapContextCreate(bytes, width, height, 8, stride, space,
                                          kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
  CGColorSpaceRelease(space);
  return ctx;
}

static void Label(CGContextRef ctx, NSString *value, CGFloat x, CGFloat y, CGFloat size) {
  CTFontRef font = CTFontCreateWithName(CFSTR("Menlo-Bold"), size, NULL);
  NSAttributedString *text = [[NSAttributedString alloc] initWithString:value attributes:@{
    (__bridge NSString *)kCTFontAttributeName:(__bridge id)font,
    (__bridge NSString *)kCTForegroundColorAttributeName:(__bridge id)CGColorGetConstantColor(kCGColorWhite)
  }];
  CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text);
  CGContextSetTextPosition(ctx, x, y);
  CTLineDraw(line, ctx);
  CFRelease(line);
  CFRelease(font);
}

static NSDictionary *Pictures(NSDictionary *input, BOOL sheet, NSError **error) {
  AVURLAsset *movie = Movie(input, error);
  if (!movie) return nil;
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  AVAssetImageGenerator *frames = Frames(movie);
  double duration = CMTimeGetSeconds(movie.duration), at = [input[@"at"] doubleValue];
  if (!(at >= 0 && at < duration)) return Refuse(error, @"usage", @"Choose a frame time inside the video, in seconds.");
  int columns = sheet ? [input[@"columns"] ?: @4 intValue] : 1;
  int rows = sheet ? [input[@"rows"] ?: @3 intValue] : 1;
  int width = [input[@"width"] ?: (sheet ? @256 : @0) intValue];
  if (columns < 1 || rows < 1 || columns > 12 || rows > 12 || width < (sheet ? 64 : 0) || width > 8192)
    return Refuse(error, @"usage", @"Use 1–12 rows and columns and tiles 64–8192 pixels wide.");
  if (width) frames.maximumSize = CGSizeMake(width, 8192);
  CGImageRef picture = NULL;
  CGContextRef ctx = NULL;
  int w = 0, h = 0, count = rows * columns;
  for (int i = 0; i < count; i++) {
    double t = sheet ? duration * (i + .5) / count : at;
    CGImageRef frame = CopyFrame(frames, Seconds(t), error);
    if (!frame) {
      if (ctx) CGContextRelease(ctx);
      return nil;
    }
    if (!sheet) {
      picture = frame;
      break;
    }
    if (!ctx) {
      w = (int)CGImageGetWidth(frame);
      h = (int)CGImageGetHeight(frame) + 24;
      if ((double)w * h * count > 32000000 || !(ctx = Bitmap(NULL, w * columns, h * rows, 0))) {
        CGImageRelease(frame);
        return Refuse(error, @"refused", @"Choose fewer or smaller contact sheet tiles.");
      }
      CGContextSetRGBFillColor(ctx, .07, .08, .1, 1);
      CGContextFillRect(ctx, CGRectMake(0, 0, w * columns, h * rows));
    }
    int x = i % columns * w, y = (rows - 1 - i / columns) * h;
    CGContextDrawImage(ctx, CGRectMake(x, y + 24, w, h - 24), frame);
    Label(ctx, [NSString stringWithFormat:@"%02d:%05.2f", (int)t / 60, fmod(t, 60)], x + 6, y + 7, 10);
    CGImageRelease(frame);
  }
  if (ctx) {
    picture = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
  }
  if (!picture) return Refuse(error, @"failed", @"Could not make the picture.");
  NSMutableData *png = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)png, (__bridge CFStringRef)UTTypePNG.identifier, 1, NULL);
  CGImageDestinationAddImage(dest, picture, NULL);
  BOOL ok = CGImageDestinationFinalize(dest);
  CFRelease(dest);
  w = (int)CGImageGetWidth(picture);
  h = (int)CGImageGetHeight(picture);
  CGImageRelease(picture);
  if (!ok || ![png writeToURL:out options:NSDataWritingWithoutOverwriting error:error]) return nil;
  return @{@"path":out.path, @"w":@(w), @"h":@(h), @"frames":@(count), @"changed":@YES};
}

@interface ShatterWriter : NSObject
@property AVAssetWriter *file;
@property AVAssetWriterInput *video;
@property AVAssetWriterInputPixelBufferAdaptor *pixels;
@end

@implementation ShatterWriter
- (BOOL)open:(NSURL *)out width:(int)w height:(int)h fps:(int)fps hevc:(BOOL)hevc live:(BOOL)live error:(NSError **)error {
  _file = [AVAssetWriter assetWriterWithURL:out fileType:AVFileTypeMPEG4 error:error];
  if (!_file) return NO;
  _file.movieFragmentInterval = CMTimeMake(1, 1);
  NSDictionary *settings = @{AVVideoCodecKey:hevc ? AVVideoCodecTypeHEVC : AVVideoCodecTypeH264,
    AVVideoWidthKey:@(w), AVVideoHeightKey:@(h), AVVideoCompressionPropertiesKey:@{
      AVVideoExpectedSourceFrameRateKey:@(fps), AVVideoMaxKeyFrameIntervalKey:@(fps), AVVideoAllowFrameReorderingKey:@NO}};
  _video = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:settings];
  _video.expectsMediaDataInRealTime = live;
  _pixels = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:_video
      sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
      (id)kCVPixelBufferWidthKey:@(w), (id)kCVPixelBufferHeightKey:@(h), (id)kCVPixelBufferIOSurfacePropertiesKey:@{}}];
  if (![_file canAddInput:_video]) {
    Refuse(error, @"refused", @"The movie cannot use those video settings.");
    return NO;
  }
  [_file addInput:_video];
  if (![_file startWriting]) {
    *error = _file.error;
    return NO;
  }
  [_file startSessionAtSourceTime:kCMTimeZero];
  return YES;
}

- (BOOL)append:(CVPixelBufferRef)image time:(CMTime)time error:(NSError **)error {
  if ([_pixels appendPixelBuffer:image withPresentationTime:time]) return YES;
  *error = _file.error ?: ShatterRefusal(@"failed", @"Could not write the video frame.");
  return NO;
}

- (BOOL)finish:(CMTime)end error:(NSError **)error {
  [_file endSessionAtSourceTime:end];
  [_video markAsFinished];
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [_file finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  if (!Wait(done, 30, error)) return NO;
  if (_file.status == AVAssetWriterStatusCompleted) return YES;
  *error = _file.error;
  return NO;
}
@end

static CVPixelBufferRef SampleFrame(ShatterWriter *writer, double t) {
  CVPixelBufferRef frame = NULL;
  if (CVPixelBufferPoolCreatePixelBuffer(NULL, writer.pixels.pixelBufferPool, &frame) != kCVReturnSuccess) return NULL;
  CVPixelBufferLockBaseAddress(frame, 0);
  size_t w = CVPixelBufferGetWidth(frame), h = CVPixelBufferGetHeight(frame);
  CGContextRef ctx = Bitmap(CVPixelBufferGetBaseAddress(frame), w, h, CVPixelBufferGetBytesPerRow(frame));
  CGContextScaleCTM(ctx, w / 640., h / 360.);
  CGContextSetRGBFillColor(ctx, .055, .102, .188, 1);
  CGContextFillRect(ctx, CGRectMake(0, 0, 640, 360));
  for (int i = 0; i < 36; i++) {
    double angle = M_PI * (i / 18. + t / 4.);
    CGContextSetRGBFillColor(ctx, .12 + .016 * i, .46 + .012 * i, .91, 1);
    CGContextFillEllipseInRect(ctx, CGRectMake(313 + 115 * cos(angle), 173 + 115 * sin(angle), 14, 14));
  }
  CGContextSetRGBFillColor(ctx, 1, .52, .24, 1);
  CGContextFillEllipseInRect(ctx, CGRectMake(300 + 75 * sin(t * M_PI / 2), 160 + 75 * cos(t * M_PI / 2), 40, 40));
  Label(ctx, @"SHATTER", 25, 316, 17);
  Label(ctx, [NSString stringWithFormat:@"%06.2f s", t], 508, 24, 20);
  CGContextRelease(ctx);
  CVPixelBufferUnlockBaseAddress(frame, 0);
  return frame;
}

static NSDictionary *Sample(NSDictionary *input, NSError **error) {
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  int fps = [input[@"fps"] ?: @30 intValue];
  double duration = [input[@"duration"] ?: @10 doubleValue];
  if (fps < 1 || fps > 120 || !(duration > 0 && duration <= 600))
    return Refuse(error, @"usage", @"Choose 1–120 fps and a sample up to 600 seconds long.");
  ShatterWriter *writer = [ShatterWriter new];
  if (![writer open:out width:640 height:360 fps:fps hevc:[input[@"codec"] isEqual:@"hevc"] live:NO error:error]) return nil;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
  for (int i = 0; i < ceil(duration * fps); i++) @autoreleasepool {
    while (!writer.video.readyForMoreMediaData && writer.file.status == AVAssetWriterStatusWriting && until.timeIntervalSinceNow > 0)
      [NSThread sleepForTimeInterval:.002];
    if (!writer.video.readyForMoreMediaData) {
      *error = writer.file.error ?: ShatterRefusal(@"timeout", @"Timed out waiting for the video encoder.");
      [writer.file cancelWriting];
      return nil;
    }
    CVPixelBufferRef image = SampleFrame(writer, (double)i / fps);
    BOOL ok = image && [writer append:image time:CMTimeMake(i, fps) error:error];
    if (image) CVPixelBufferRelease(image);
    if (!ok) {
      [writer.file cancelWriting];
      return nil;
    }
  }
  if (![writer finish:Seconds(duration) error:error]) return nil;
  return Written(out, error);
}

void ShatterOpenRecord(void) {
  ShatterRegister(@"video.info", ^NSDictionary *(NSDictionary *input, NSError **error) {
    AVURLAsset *movie = Movie(input, error);
    return movie ? Info(movie) : nil;
  });
  ShatterRegister(@"video.frame", ^NSDictionary *(NSDictionary *input, NSError **error) { return Pictures(input, NO, error); });
  ShatterRegister(@"video.sheet", ^NSDictionary *(NSDictionary *input, NSError **error) { return Pictures(input, YES, error); });
  ShatterRegister(@"video.trim", ^NSDictionary *(NSDictionary *input, NSError **error) { return Trim(input, error); });
  ShatterRegister(@"video.sample", ^NSDictionary *(NSDictionary *input, NSError **error) { return Sample(input, error); });
}
