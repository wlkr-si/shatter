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
  for (int i = 0; i < ceil(duration * fps); i++) {
    while (!writer.video.readyForMoreMediaData && writer.file.status == AVAssetWriterStatusWriting && until.timeIntervalSinceNow > 0)
      [NSThread sleepForTimeInterval:.002];
    if (!writer.video.readyForMoreMediaData) {
      *error = writer.file.error ?: ShatterRefusal(@"timeout", @"Timed out waiting for the video encoder.");
      [writer.file cancelWriting];
      return nil;
    }
    CVPixelBufferRef image;
    @autoreleasepool { image = SampleFrame(writer, (double)i / fps); }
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

static BOOL AppendDelta(NSMutableData *gif, CGImageRef image, int x, int y, int delay, NSUInteger *delayAt) {
  NSMutableData *frame = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)frame,
      (__bridge CFStringRef)UTTypeGIF.identifier, 1, NULL);
  if (!dest) return NO;
  CGImageDestinationAddImage(dest, image, NULL);
  BOOL ok = CGImageDestinationFinalize(dest);
  CFRelease(dest);
  const uint8_t *data = frame.bytes;
  if (!ok || frame.length < 24 || data[frame.length - 1] != 0x3b) return NO;
  size_t pos = 13, palette = 13;
  uint8_t bits = data[10] & 7, transparent = 0, index = 0;
  if (data[10] & 128) pos += 6 << bits;
  while (pos + 3 < frame.length && data[pos] == 0x21) {
    if (data[pos + 1] == 0xf9 && pos + 8 <= frame.length) {
      transparent = data[pos + 3] & 1;
      index = data[pos + 6];
    }
    pos += 2;
    while (pos < frame.length && data[pos]) pos += 1 + data[pos];
    pos++;
  }
  if (pos + 10 >= frame.length || data[pos] != 0x2c) return NO;
  uint8_t flags = data[pos + 9];
  pos += 10;
  if (flags & 128) {
    bits = flags & 7;
    palette = pos;
    pos += 6 << bits;
  } else if (!(data[10] & 128)) return NO;
  if (pos >= frame.length - 1) return NO;
  int w = (int)CGImageGetWidth(image), h = (int)CGImageGetHeight(image);
  uint8_t header[] = {0x21, 0xf9, 4, 4 | transparent, delay, delay >> 8, index, 0,
                      0x2c, x, x >> 8, y, y >> 8, w, w >> 8, h, h >> 8, 128 | (flags & 64) | bits};
  *delayAt = gif.length + 4;
  [gif appendBytes:header length:sizeof(header)];
  [gif appendBytes:data + palette length:6 << bits];
  [gif appendBytes:data + pos length:frame.length - pos - 1];
  return YES;
}

static CGRect Difference(uint8_t *pixels, uint8_t *previous, int w, int h, BOOL first) {
  static const int bayer[] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
  int left = w, right = -1, top = h, bottom = -1;
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++, pixels += 4, previous += 4) {
      if (!first && abs(pixels[0] - previous[0]) <= 3 && abs(pixels[1] - previous[1]) <= 3 &&
          abs(pixels[2] - previous[2]) <= 3) {
        memset(pixels, 0, 4);
        continue;
      }
      memcpy(previous, pixels, 4);
      left = MIN(left, x);
      right = MAX(right, x);
      top = MIN(top, y);
      bottom = MAX(bottom, y);
      int noise = (bayer[(y & 3) * 4 + (x & 3)] * 5 / 16) - 2;
      for (int c = 0; c < 3; c++) pixels[c] = MIN(255, MAX(0, pixels[c] + noise));
      pixels[3] = 255;
    }
  }
  return right < left ? CGRectZero : CGRectMake(left, top, right - left + 1, bottom - top + 1);
}

static NSData *Animation(AVAsset *movie, int w, int h, int count, int ticks, NSUInteger limit,
                         int *written, NSDate *until, NSError **error) {
  uint8_t header[] = {'G','I','F','8','9','a', w, w >> 8, h, h >> 8, 0x70, 0, 0,
      0x21, 0xff, 11, 'N','E','T','S','C','A','P','E','2','.','0', 3, 1, 0, 0, 0};
  NSMutableData *gif = [NSMutableData dataWithBytes:header length:sizeof(header)];
  AVAssetImageGenerator *frames = Frames(movie);
  frames.maximumSize = CGSizeMake(w, h);
  NSMutableData *previous = [NSMutableData dataWithLength:w * h * 4];
  NSMutableData *pixels = [NSMutableData dataWithLength:w * h * 4];
  NSUInteger delayAt = 0;
  int last = 0;
  *written = 0;
  for (int i = 0; i < count; i++) {
    if (until.timeIntervalSinceNow <= 0) return Refuse(error, @"timeout", @"Try a shorter video or smaller GIF.");
    int start = (int)llround((double)i * ticks / count);
    int end = (int)llround((double)(i + 1) * ticks / count);
    CGImageRef frame = CopyFrame(frames, CMTimeMultiplyByRatio(movie.duration, i, count), error);
    if (!frame) return nil;
    CGContextRef ctx = Bitmap(pixels.mutableBytes, w, h, w * 4);
    if (!ctx) {
      CGImageRelease(frame);
      return Refuse(error, @"failed", @"Could not allocate a GIF frame.");
    }
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), frame);
    CGContextRelease(ctx);
    CGImageRelease(frame);
    CGRect rect = Difference(pixels.mutableBytes, previous.mutableBytes, w, h, i == 0);
    if (CGRectIsEmpty(rect) && end - last <= 65535) {
      uint8_t *delay = (uint8_t *)gif.mutableBytes + delayAt;
      delay[0] = end - last;
      delay[1] = (end - last) >> 8;
      continue;
    }
    if (CGRectIsEmpty(rect)) rect = CGRectMake(0, 0, 1, 1);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    ctx = CGBitmapContextCreate(pixels.mutableBytes, w, h, 8, w * 4, space,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    CGImageRef full = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGImageRef delta = CGImageCreateWithImageInRect(full, rect);
    CGImageRelease(full);
    BOOL ok;
    @autoreleasepool { ok = delta && AppendDelta(gif, delta, rect.origin.x, rect.origin.y, end - start, &delayAt); }
    if (delta) CGImageRelease(delta);
    if (!ok) return Refuse(error, @"failed", @"ImageIO could not encode a GIF frame.");
    (*written)++;
    last = start;
    if (gif.length >= limit) return nil;
  }
  [gif appendBytes:"\x3b" length:1];
  return gif;
}

static NSDictionary *GIF(NSDictionary *input, NSError **error) {
  AVURLAsset *movie = Movie(input, error);
  if (!movie) return nil;
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  NSDictionary *info = Info(movie);
  int width = [input[@"width"] ?: @960 intValue], fps = [input[@"fps"] ?: @15 intValue];
  int original = [info[@"w"] intValue], height = [info[@"h"] intValue];
  double duration = CMTimeGetSeconds(movie.duration);
  long long budget = [input[@"max_bytes"] ?: @134217728 longLongValue];
  if (width < 1 || width > 4096 || fps < 1 || fps > 50 || budget < 1)
    return Refuse(error, @"usage", @"Use 1–50 fps, a width of 1–4096 and a positive byte limit.");
  if (original <= 0 || height <= 0 || duration * fps > 18000)
    return Refuse(error, @"refused", @"Trim the video first or use a lower frame rate.");
  int w = MIN(width, original), ticks = MAX(2, (int)llround(duration * 100));
  int count = MAX(1, MIN(ticks / 2, (int)llround(duration * fps)));
  int readable = MIN(w, 320);
  NSUInteger limit = MIN(budget, 134217728);
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
  for (;;) {
    int h = MAX(1, (int)llround((double)w * height / original));
    if (h > 8192 || w * h > 12000000) return Refuse(error, @"refused", @"Choose a smaller GIF width.");
    int written;
    NSData *data;
    NSError *failure = nil;
    @autoreleasepool { data = Animation(movie, w, h, count, ticks, limit, &written, until, &failure); }
    if (data) {
      if (![data writeToURL:out options:NSDataWritingWithoutOverwriting error:error]) return nil;
      return @{@"changed":@YES, @"path":out.path, @"bytes":@(data.length), @"w":@(w), @"h":@(h),
               @"frames":@(written), @"duration":@(ticks / 100.), @"fps":@(count * 100. / ticks)};
    }
    if (failure) {
      *error = failure;
      return nil;
    }
    if (w > readable) w = MAX(readable, w * 3 / 4);
    else if (count > MAX(2, duration * 4)) count = MAX(2, count * 2 / 3);
    else if (w > 48) w = MAX(48, w * 3 / 4);
    else if (count > 2 && ticks <= 65535 * (count / 2)) count = MAX(2, count / 2);
    else return Refuse(error, @"refused", @"The GIF cannot fit. Increase the byte limit or trim the video.");
  }
}

void ShatterOpenRecord(void) {
  ShatterRegister(@"video.gif", ^NSDictionary *(NSDictionary *input, NSError **error) { return GIF(input, error); });
  ShatterRegister(@"video.info", ^NSDictionary *(NSDictionary *input, NSError **error) {
    AVURLAsset *movie = Movie(input, error);
    return movie ? Info(movie) : nil;
  });
  ShatterRegister(@"video.frame", ^NSDictionary *(NSDictionary *input, NSError **error) { return Pictures(input, NO, error); });
  ShatterRegister(@"video.sheet", ^NSDictionary *(NSDictionary *input, NSError **error) { return Pictures(input, YES, error); });
  ShatterRegister(@"video.trim", ^NSDictionary *(NSDictionary *input, NSError **error) { return Trim(input, error); });
  ShatterRegister(@"video.sample", ^NSDictionary *(NSDictionary *input, NSError **error) { return Sample(input, error); });
}
