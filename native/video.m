#import "video.h"
#import "drawing.h"
#import <CoreText/CoreText.h>
#import <VideoToolbox/VideoToolbox.h>

BOOL ShatterVideoWait(dispatch_semaphore_t done, double seconds, ShatterError error) {
  if (!dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC))) return YES;
  ShatterFail(error, @"timeout", @"The video operation took too long. Try a shorter clip.");
  return NO;
}

NSURL *ShatterVideoOutput(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"out"];
  if (!ShatterPath(path)) return ShatterFail(error, @"usage", @"Supply a file name for out.");
  NSURL *url = [NSURL fileURLWithPath:path.stringByExpandingTildeInPath];
  if ([NSFileManager.defaultManager fileExistsAtPath:url.path])
    return ShatterFail(error, @"conflict", @"Choose a new output path. That name is already in use.");
  return url;
}

static unsigned AVCDepth(NSData *config) {
  if (config.length < 7) return 8;
  const uint8_t *bytes = config.bytes;
  if (bytes[0] != 1) return 8;
  NSUInteger at = 6, count = bytes[5] & 31;
  for (NSUInteger section = 0; section < 2; section++) {
    for (NSUInteger i = 0; i < count; i++) {
      if (config.length - at < 2) return 8;
      NSUInteger size = ((NSUInteger)bytes[at] << 8) | bytes[at + 1];
      at += 2;
      if (size > config.length - at) return 8;
      at += size;
    }
    if (!section) {
      if (at == config.length) return 8;
      count = bytes[at++];
    }
  }
  if (config.length - at < 4 || (bytes[at] & 252) != 252 || (bytes[at + 1] & 248) != 248) return 8;
  return 8 + (bytes[at + 1] & 7);
}

static unsigned ComponentDepth(CMFormatDescriptionRef format) {
  if (!format) return 0;
  FourCharCode codec = CMFormatDescriptionGetMediaSubType(format);
  if (codec == kCMVideoCodecType_AppleProRes4444 || codec == kCMVideoCodecType_AppleProRes4444XQ) return 12;
  if (codec == kCMVideoCodecType_AppleProRes422 || codec == kCMVideoCodecType_AppleProRes422HQ ||
      codec == kCMVideoCodecType_AppleProRes422LT || codec == kCMVideoCodecType_AppleProRes422Proxy) return 10;
  NSNumber *bits = (__bridge NSNumber *)CMFormatDescriptionGetExtension(format, kCMFormatDescriptionExtension_BitsPerComponent);
  if ([bits isKindOfClass:NSNumber.class] && bits.unsignedIntValue) return bits.unsignedIntValue;
  NSDictionary *atoms = (__bridge NSDictionary *)CMFormatDescriptionGetExtension(format, kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms);
  NSData *config = [atoms isKindOfClass:NSDictionary.class] ? atoms[@"hvcC"] : nil;
  if ([config isKindOfClass:NSData.class] && config.length > 17) return 8 + (((const uint8_t *)config.bytes)[17] & 7);
  id avc = [atoms isKindOfClass:NSDictionary.class] ? atoms[@"avcC"] : nil;
  return [avc isKindOfClass:NSData.class] ? AVCDepth(avc) : 8;
}

static NSDictionary *Info(AVURLAsset *movie) {
  AVAssetTrack *video = ShatterTracks(movie, AVMediaTypeVideo).firstObject;
  NSUInteger audio = ShatterTracks(movie, AVMediaTypeAudio).count;
  CGSize size = CGRectApplyAffineTransform((CGRect){CGPointZero, video.naturalSize}, video.preferredTransform).size;
  CMFormatDescriptionRef format = (__bridge CMFormatDescriptionRef)video.formatDescriptions.firstObject;
  uint32_t code = CFSwapInt32HostToBig(format ? CMFormatDescriptionGetMediaSubType(format) : 0);
  NSString *codec = [[NSString alloc] initWithBytes:&code length:4 encoding:NSASCIIStringEncoding];
  NSNumber *bytes = nil;
  [movie.URL getResourceValue:&bytes forKey:NSURLFileSizeKey error:nil];
  return @{@"path":ShatterMoviePath(movie), @"w":@(lround(fabs(size.width))), @"h":@(lround(fabs(size.height))),
           @"duration":@(CMTimeGetSeconds(movie.duration)), @"fps":@(video.nominalFrameRate),
           @"bit_depth":@(ComponentDepth(format)), @"hdr":@([video hasMediaCharacteristic:AVMediaCharacteristicContainsHDRVideo]),
           @"alpha":@([video hasMediaCharacteristic:AVMediaCharacteristicContainsAlphaChannel]),
           @"bitrate":@(llround(fmin(1e12, fmax(0, video.estimatedDataRate)))), @"audio_tracks":@(audio), @"codec":codec ?: @"unknown", @"bytes":bytes ?: @0};
}

@interface ShatterAnimation : NSObject
@property NSURL *url;
@property(nonatomic) CGImageSourceRef source;
@property NSData *bytes;
@property NSArray<NSNumber *> *starts;
@property NSDictionary *info;
@property double duration;
@property size_t width;
@property size_t height;
@end

@implementation ShatterAnimation
- (void)dealloc { if (_source) CFRelease(_source); }
@end

static BOOL GIFPath(NSDictionary *input) {
  return [input[@"path"] isKindOfClass:NSString.class] && [((NSString *)input[@"path"]).pathExtension.lowercaseString isEqual:@"gif"];
}

static ShatterAnimation *ReadAnimation(NSDictionary *input, BOOL gifOnly, ShatterError error) {
  ShatterAnimation *gif = [ShatterAnimation new];
  NSData *data = nil;
  gif.source = ShatterOpenPicture(input[@"path"], &data, error);
  if (!gif.source) return nil;
  gif.bytes = data;
  gif.url = [NSURL fileURLWithPath:input[@"path"]];
  size_t count = CGImageSourceGetCount(gif.source);
  NSString *type = (__bridge NSString *)CGImageSourceGetType(gif.source);
  NSString *key = ShatterAnimationDictionary(type);
  if (gifOnly && ![type isEqual:UTTypeGIF.identifier]) return ShatterFail(error, @"refused", @"Choose a readable GIF.");
  if (!key || !count || (count == 1 && ![type isEqual:UTTypeGIF.identifier]))
    return ShatterFail(error, @"refused", @"Choose an animated GIF, PNG or WebP picture.");
  gif.info = ShatterPictureInfo(gif.source, error);
  if (!gif.info) return nil;
  gif.width = [gif.info[@"w"] unsignedIntegerValue];
  gif.height = [gif.info[@"h"] unsignedIntegerValue];
  if ((double)gif.width * gif.height > 32000000)
    return ShatterFail(error, @"refused", @"Choose an animation with smaller frames.");
  NSMutableArray *starts = [NSMutableArray arrayWithCapacity:count];
  double elapsed = 0;
  for (size_t i = 0; i < count; i++) {
    @autoreleasepool {
      NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(gif.source, i, NULL));
      [starts addObject:@(elapsed)];
      elapsed += ShatterAnimationDelay(props[key]);
    }
  }
  if (!isfinite(elapsed) || elapsed > 3600.000001) return ShatterFail(error, @"refused", @"Choose an animation lasting at most one hour.");
  gif.duration = elapsed;
  gif.starts = starts;
  return gif;
}

static size_t AnimationIndex(ShatterAnimation *gif, double at) {
  size_t start = 0, end = gif.starts.count;
  while (end - start > 1) {
    size_t middle = start + (end - start) / 2;
    if (gif.starts[middle].doubleValue <= at + 1e-9) start = middle;
    else end = middle;
  }
  return start;
}

static CGImageRef AnimationImage(ShatterAnimation *gif, size_t index, ShatterError error) {
  return ShatterCopyAnimationFrame(gif.source, index, gif.info, 0, error);
}

static NSNumber *AnimationPlays(ShatterAnimation *gif) {
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyProperties(gif.source, NULL));
  NSNumber *loops = properties[ShatterAnimationDictionary((__bridge NSString *)CGImageSourceGetType(gif.source))][@"LoopCount"];
  return loops ?: @1;
}

static size_t GIFBlockEnd(const uint8_t *p, size_t length, size_t pos) {
  while (pos < length) {
    size_t n = p[pos++];
    if (!n) return pos;
    if (n > length-pos) break;
    pos += n;
  }
  return 0;
}

static NSData *CopyGIFRange(NSData *file, NSUInteger first, NSUInteger stop, NSUInteger count, ShatterError error) {
  const uint8_t *p = file.bytes;
  size_t length = file.length;
  if (length < 14 || (memcmp(p,"GIF89a",6) && memcmp(p,"GIF87a",6))) return nil;
  size_t pos = 13 + ((p[10] & 128) ? 6 << (p[10] & 7) : 0);
  if (pos >= length) return nil;
  NSMutableData *result = [NSMutableData dataWithBytes:p length:pos];
  const uint8_t *control = NULL;
  NSUInteger index = 0;
  while (pos < length) {
    size_t start = pos;
    uint8_t tag = p[pos++];
    if (tag == 0x3b) {
      if (index != count) return nil;
      [result appendBytes:&tag length:1];
      return result;
    }
    if (tag == 0x21) {
      if (pos >= length) return nil;
      uint8_t kind = p[pos++];
      pos = GIFBlockEnd(p,length,pos);
      if (!pos) return nil;
      if (kind == 0xf9) {
        if (pos-start != 8 || p[start+2] != 4 || control) return nil;
        control = p+start;
      } else if (kind == 0xff && pos-start == 19 && p[start+2] == 11 &&
                 (!memcmp(p+start+3,"NETSCAPE2.0",11) || !memcmp(p+start+3,"ANIMEXTS1.0",11)) &&
                 p[start+14] == 3 && p[start+15] == 1) {
        [result appendBytes:p+start length:pos-start];
      } else if (kind != 0xfe) return nil;
      continue;
    }
    if (tag != 0x2c || length-pos < 10) return nil;
    if (index == first && first > 0) {
      BOOL full = !p[pos] && !p[pos+1] && !p[pos+2] && !p[pos+3] && !memcmp(p+pos+4,p+6,4);
      if (!full || (control && ((control[3] & 1) || ((control[3] >> 2) & 7) == 3))) {
        ShatterFail(error,@"refused",@"This frame may depend on earlier pixels. Start at a full opaque frame or omit --lossless.");
        return nil;
      }
    }
    uint8_t flags = p[pos+8];
    pos += 9 + ((flags & 128) ? 6 << (flags & 7) : 0);
    if (pos >= length || p[pos] < 2 || p[pos] > 8) return nil;
    pos = GIFBlockEnd(p,length,pos+1);
    if (!pos) return nil;
    if (index >= first && index < stop) {
      if (control) [result appendBytes:control length:8];
      [result appendBytes:p+start length:pos-start];
    }
    control = NULL;
    index++;
  }
  return nil;
}

static NSDictionary *TrimGIFBlocks(ShatterAnimation *gif, NSURL *out, NSUInteger first, NSUInteger stop, NSDictionary *input, ShatterError error) {
  if (ShatterFilmClientGone(input)) return ShatterFail(error,@"refused",@"The GIF trim was canceled.");
  if (gif.bytes.length > 134217728) return ShatterFail(error,@"refused",@"Choose a GIF of at most 128 MiB for lossless trimming.");
  NSData *data = CopyGIFRange(gif.bytes,first,stop,gif.starts.count,error);
  if (!data) {
    if (!*error) ShatterFail(error,@"refused",@"Cannot preserve these GIF blocks. Omit --lossless to re-encode.");
    return nil;
  }
  CGImageSourceRef check = CGImageSourceCreateWithData((__bridge CFDataRef)data,NULL);
  BOOL complete = check && CGImageSourceGetCount(check) == stop-first && CGImageSourceGetStatus(check) == kCGImageStatusComplete;
  if (check) CFRelease(check);
  if (!complete) return ShatterFail(error,@"refused",@"Could not verify the trimmed GIF.");
  if (ShatterFilmClientGone(input)) return ShatterFail(error,@"refused",@"The GIF trim was canceled.");
  BOOL dry = [input[@"dry"] boolValue];
  if (!dry && !ShatterWriteImage(data,out.path,NSDataWritingWithoutOverwriting,error)) return nil;
  double end = stop == gif.starts.count ? gif.duration : gif.starts[stop].doubleValue;
  return @{@"changed":@((BOOL)!dry),@"dry":@(dry),@"path":out.path,@"frames":@(stop-first),@"lossless":@YES,
           @"w":@(gif.width),@"h":@(gif.height),@"duration":@(end-gif.starts[first].doubleValue),@"plays":AnimationPlays(gif),@"bytes":@(data.length)};
}

static NSDictionary *GIFSequence(NSDictionary *input, ShatterAnimation *gif, ShatterError error) {
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  NSArray *paths = input[@"paths"];
  NSUInteger first = 0, stop = paths.count;
  size_t w = [input[@"width"] unsignedIntegerValue], h = [input[@"height"] unsignedIntegerValue];
  CGRect crop = CGRectZero;
  NSNumber *plays = gif ? AnimationPlays(gif) : input[@"plays"];
  double delay = [input[@"delay_ms"] doubleValue] / 1000;
  if (gif) {
    double start = [input[@"from"] doubleValue], end = input[@"to"] ? [input[@"to"] doubleValue] : gif.duration;
    if (!(start >= 0 && start < end && end <= gif.duration + 1e-9))
      return ShatterFail(error, @"usage", @"Choose start and end times inside the GIF, in seconds.");
    first = AnimationIndex(gif, start);
    stop = first + 1;
    while (stop < gif.starts.count && gif.starts[stop].doubleValue < end - 1e-9) stop++;
    if (input[@"first"]) first = [input[@"first"] unsignedIntegerValue];
    if (input[@"last"]) stop = [input[@"last"] unsignedIntegerValue] + 1;
    if (first >= stop || stop > gif.starts.count)
      return ShatterFail(error, @"usage", @"Choose an inclusive range of GIF frames starting at zero.");
    if ([input[@"lossless"] boolValue]) return TrimGIFBlocks(gif,out,first,stop,input,error);
    if (input[@"crop"]) {
      NSDictionary *r = input[@"crop"];
      crop = ShatterRect(r);
      if (CGRectIsEmpty(crop) || !CGRectContainsRect(CGRectMake(0, 0, gif.width, gif.height), crop))
        return ShatterFail(error, @"usage", @"Choose a crop inside the GIF canvas.");
    }
    CGFloat sourceWidth = CGRectIsEmpty(crop) ? gif.width : crop.size.width;
    CGFloat sourceHeight = CGRectIsEmpty(crop) ? gif.height : crop.size.height;
    if (!w && !h) {
      w = sourceWidth;
      h = sourceHeight;
    } else if (!w) {
      w = MAX(1, round(h * sourceWidth / sourceHeight));
    } else if (!h) {
      h = MAX(1, round(w * sourceHeight / sourceWidth));
    }
    if ((double)gif.width * gif.height * (stop - first) > 67108864)
      return ShatterFail(error, @"refused", @"Choose a shorter GIF segment.");
  }
  BOOL dry = [input[@"dry"] boolValue];
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = dry ? NULL : CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)UTTypeGIF.identifier, stop-first, NULL);
  if (!dry && !dest) return ShatterFail(error, @"failed", @"Cannot start GIF encoding.");
  CIContext *context = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO}];
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 100;
  double duration = 0;
  @try {
    if (dest && plays.integerValue != 1) {
      NSDictionary *options = @{(__bridge NSString *)kCGImagePropertyGIFDictionary:
          @{(__bridge NSString *)kCGImagePropertyGIFLoopCount:plays}};
      CGImageDestinationSetProperties(dest, (__bridge CFDictionaryRef)options);
    }
    for (NSUInteger i = first; i < stop; i++) @autoreleasepool {
      if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The GIF export was canceled.");
      if (NSProcessInfo.processInfo.systemUptime >= until) return ShatterFail(error, @"timeout", @"Try a shorter GIF.");
      CIImage *picture = nil;
      if (gif) {
        double next = i+1 < gif.starts.count ? gif.starts[i+1].doubleValue : gif.duration;
        delay = next - gif.starts[i].doubleValue;
      } else {
        picture = ShatterReadImage(paths[i], @"refused", @"Choose readable still pictures for the GIF.", error);
        if (!picture) return nil;
        if (!w) w = picture.extent.size.width;
        if (!h) h = picture.extent.size.height;
      }
      if (!w || !h || w > 16384 || h > 16384 || w*h > 16777216 || w*h > 67108864 / (stop-first))
        return ShatterFail(error, @"refused", @"Use smaller frames or fewer than 64 megapixels in total.");
      duration += delay;
      if (dry) continue;
      CGImageRef frame = NULL;
      if (gif) {
        frame = AnimationImage(gif, i, error);
        if (!frame) return nil;
        if (!CGRectIsEmpty(crop)) {
          CGImageRef tile = CGImageCreateWithImageInRect(frame, crop);
          CGImageRelease(frame);
          if (!tile) return ShatterFail(error, @"failed", @"Could not crop the GIF frame.");
          frame = tile;
        }
        if (CGImageGetWidth(frame) != w || CGImageGetHeight(frame) != h) {
          picture = [CIImage imageWithCGImage:frame];
          CGImageRelease(frame);
          frame = NULL;
        }
      }
      if (!frame) {
        CGRect extent = picture.extent;
        if (!(extent.size.width > 0 && extent.size.height > 0)) return ShatterFail(error, @"refused", @"Choose a nonempty picture.");
        double scale = MIN(w / extent.size.width, h / extent.size.height);
        CGAffineTransform transform = CGAffineTransformMake(scale, 0, 0, scale,
            w/2.0 - scale*CGRectGetMidX(extent), h/2.0 - scale*CGRectGetMidY(extent));
        frame = [context createCGImage:[picture imageByApplyingTransform:transform] fromRect:CGRectMake(0,0,w,h)];
        if (!frame) return ShatterFail(error, @"failed", @"Cannot fit a picture to this GIF.");
      }
      NSDictionary *timing = @{(__bridge NSString *)kCGImagePropertyGIFDictionary:
          @{(__bridge NSString *)kCGImagePropertyGIFDelayTime:@(delay), (__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime:@(delay)}};
      CGImageDestinationAddImage(dest, frame, (__bridge CFDictionaryRef)timing);
      CGImageRelease(frame);
    }
    if (dest) {
      if (!CGImageDestinationFinalize(dest)) return ShatterFail(error, @"failed", @"The GIF could not be encoded.");
      if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The GIF export was canceled.");
      if (!ShatterWriteImageForRequest(data, out.path, NSDataWritingWithoutOverwriting, input, error)) return nil;
    }
    return @{@"changed":@((BOOL)!dry), @"dry":@(dry), @"path":out.path, @"frames":@(stop-first), @"w":@(w), @"h":@(h),
             @"duration":@(duration), @"plays":plays, @"bytes":@(data.length)};
  } @finally {
    if (dest) CFRelease(dest);
  }
}

static NSDictionary *AnimationInfo(ShatterAnimation *gif) {
  NSNumber *bytes = @(gif.bytes.length);
  return @{@"path":gif.url.path, @"w":@(gif.width), @"h":@(gif.height), @"duration":@(gif.duration),
           @"fps":@(gif.starts.count / gif.duration), @"frames":@(gif.starts.count), @"audio_tracks":@0,
           @"codec":[gif.info[@"format"] isEqual:@"png"] ? @"apng" : gif.info[@"format"], @"plays":AnimationPlays(gif), @"bytes":bytes ?: @0};
}

NSDictionary *ShatterWrittenVideo(NSURL *out, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(@{@"path":out.path}, error);
  if (!movie) return nil;
  NSMutableDictionary *result = [Info(movie) mutableCopy];
  result[@"changed"] = @YES;
  return result;
}

static NSDictionary *Trim(NSDictionary *input, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  double start = [input[@"from"] doubleValue], duration = CMTimeGetSeconds(movie.duration);
  double end = input[@"to"] ? [input[@"to"] doubleValue] : duration;
  if (!(0 <= start && start < end && end <= duration)) return ShatterFail(error, @"usage", @"Choose start and end times inside the video, in seconds.");
  BOOL whole = [input[@"keep_encoding"] boolValue] && !input[@"from"] && !input[@"to"];
  AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:movie presetName:whole ? AVAssetExportPresetPassthrough : AVAssetExportPresetHighestQuality];
  if (![session.supportedFileTypes containsObject:AVFileTypeMPEG4]) return ShatterFail(error, @"refused", @"This video cannot be exported to MP4.");
  session.outputURL = out;
  session.outputFileType = AVFileTypeMPEG4;
  if (!whole) session.timeRange = CMTimeRangeFromTimeToTime(ShatterVideoTime(start), ShatterVideoTime(end));
  AVMutableMetadataItem *tool = [AVMutableMetadataItem metadataItem];
  tool.identifier = AVMetadataCommonIdentifierSoftware;
  tool.value = @"Shatter";
  session.metadata = @[tool];
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 120;
  while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
    BOOL cancelled = ShatterFilmClientGone(input);
    if (cancelled || NSProcessInfo.processInfo.systemUptime >= until) {
      [session cancelExport];
      return ShatterFail(error, cancelled ? @"refused" : @"timeout",
                         cancelled ? @"The video export was canceled." : @"The video operation took too long. Try a shorter clip.");
    }
  }
  if (session.status != AVAssetExportSessionStatusCompleted) {
    *error = session.error;
    return nil;
  }
  return ShatterWrittenVideo(out, error);
}

AVAssetImageGenerator *ShatterFrames(AVAsset *movie, CMTime tolerance) {
  AVAssetImageGenerator *frames = [AVAssetImageGenerator assetImageGeneratorWithAsset:movie];
  frames.appliesPreferredTrackTransform = YES;
  frames.requestedTimeToleranceBefore = tolerance;
  frames.requestedTimeToleranceAfter = tolerance;
  return frames;
}

CGImageRef ShatterCopyFrame(AVAssetImageGenerator *frames, CMTime time, ShatterError error) {
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block id frame = nil;
  __block NSError *failure = nil;
  [frames generateCGImageAsynchronouslyForTime:time completionHandler:^(CGImageRef image, CMTime actual, NSError *problem) {
    frame = (__bridge id)image;
    failure = problem;
    dispatch_semaphore_signal(done);
  }];
  if (!ShatterVideoWait(done, 10, error)) {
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

static CGImageRef CopyPicture(ShatterAnimation *gif, NSUInteger index, int width, NSDictionary *edit, ShatterError error) {
  CGImageRef frame = AnimationImage(gif, index, error);
  if (!frame) return NULL;
  if (edit) {
    if (CGImageGetWidth(frame) != gif.width || CGImageGetHeight(frame) != gif.height) {
      CGImageRelease(frame);
      ShatterFail(error, @"refused", @"The animation frames have different sizes.");
      return NULL;
    }
    CGImageRef painted = ShatterRenderFrame(frame, edit, error);
    CGImageRelease(frame);
    if (!painted) return NULL;
    frame = painted;
  }
  if (width > 0 && CGImageGetWidth(frame) > (size_t)width) {
    size_t height = MAX(1, lround((double)CGImageGetHeight(frame) * width / CGImageGetWidth(frame)));
    CGContextRef scaled = ShatterCanvas(CGSizeMake(width, height));
    if (scaled) {
      CGContextSetInterpolationQuality(scaled, kCGInterpolationHigh);
      CGContextDrawImage(scaled, CGRectMake(0, 0, width, height), frame);
    }
    CGImageRelease(frame);
    frame = scaled ? CGBitmapContextCreateImage(scaled) : NULL;
    if (scaled) CGContextRelease(scaled);
    if (!frame) ShatterFail(error, @"failed", @"Could not resize the animation frame.");
  }
  return frame;
}

static NSData *PictureData(CGImageRef picture, NSDictionary *input, ShatterError error) {
  BOOL jpeg = [input[@"encoding"] isEqual:@"jpeg"];
  NSData *data = ShatterEncodeImage(picture, jpeg ? UTTypeJPEG : UTTypePNG, jpeg ? (input[@"quality"] ?: @0.9) : nil);
  return data ?: ShatterFail(error, @"failed", @"Could not encode the picture.");
}

static NSDictionary *Pictures(NSDictionary *input, BOOL sheet, ShatterError error) {
  for (NSString *key in @[@"at", @"index", @"columns", @"rows", @"width", @"gap", @"margin", @"border", @"quality", @"client"]) {
    if (input[key] && ![input[key] isKindOfClass:NSNumber.class])
      return ShatterFail(error, @"usage", [NSString stringWithFormat:@"Give a number for %@.", key]);
  }
  for (NSString *key in @[@"dry", @"no_times", @"header", @"shadow"]) {
    if (input[key] && CFGetTypeID((__bridge CFTypeRef)input[key]) != CFBooleanGetTypeID())
      return ShatterFail(error, @"usage", [NSString stringWithFormat:@"Give true or false for %@.", key]);
  }
  NSArray *fractions = input[@"fractions"];
  if (fractions && ![fractions isKindOfClass:NSArray.class])
    return ShatterFail(error, @"usage", @"Give a list of sample times.");
  for (NSNumber *fraction in fractions) {
    if (![fraction isKindOfClass:NSNumber.class] || !(fraction.doubleValue >= 0 && fraction.doubleValue < 1))
      return ShatterFail(error, @"usage", @"Choose sample times within the clip.");
  }
  BOOL animation = [input[@"animation"] boolValue] || GIFPath(input);
  ShatterAnimation *gif = animation ? ReadAnimation(input, NO, error) : nil;
  AVURLAsset *movie = animation ? nil : ShatterReadMovie(input, error);
  if (!gif && !movie) return nil;
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  AVAssetImageGenerator *frames = movie ? ShatterFrames(movie, kCMTimeZero) : nil;
  double duration = gif ? gif.duration : CMTimeGetSeconds(movie.duration);
  double at = [input[@"at"] doubleValue];
  if (input[@"index"]) {
    NSUInteger index = [input[@"index"] unsignedIntegerValue];
    if (!gif || index >= gif.starts.count) return ShatterFail(error, @"usage", @"Choose a frame in the animation, starting at zero.");
    at = gif.starts[index].doubleValue;
  }
  if (!(at >= 0 && at < duration)) return ShatterFail(error, @"usage", @"Choose a time inside the clip, in seconds.");
  int columns = sheet ? [input[@"columns"] ?: @4 intValue] : 1;
  int rows = sheet ? [input[@"rows"] ?: @3 intValue] : 1;
  int width = [input[@"width"] ?: (sheet ? @256 : @0) intValue];
  if (columns < 1 || rows < 1 || columns > 12 || rows > 12 || width < 0 || (sheet && width && width < 64) || width > 8192)
    return ShatterFail(error, @"usage", @"Use 1–12 rows and columns and tiles 64–8192 pixels wide.");
  int gap = [input[@"gap"] intValue], margin = [input[@"margin"] intValue], border = [input[@"border"] intValue];
  int caption = [input[@"no_times"] boolValue] ? 0 : 24, header = [input[@"header"] boolValue] ? 36 : 0;
  NSMutableArray *times = [NSMutableArray array];
  if (gap < 0 || gap > 1024 || margin < 0 || margin > 1024 || border < 0 || border > 64 ||
      (fractions && fractions.count != (NSUInteger)(columns * rows))) return ShatterFail(error, @"usage", @"Check the sheet layout.");
  if (width) frames.maximumSize = CGSizeMake(width, 8192);
  CGImageRef picture = NULL;
  CGContextRef ctx = NULL;
  int w = 0, h = 0, count = rows * columns;
  BOOL dry = [input[@"dry"] boolValue];
  NSArray<NSString *> *tiles = input[@"tiles"];
  if (tiles && (!sheet || tiles.count != (NSUInteger)count)) return ShatterFail(error, @"usage", @"Check the number of separate frames.");
  for (int i = 0; i < count; i++) {
    double t = sheet ? duration * (fractions ? [fractions[i] doubleValue] : (i + .5) / count) : at;
    [times addObject:@(t)];
  }
  NSUInteger previous = NSNotFound;
  id cached = nil;
  NSData *tileData = nil;
  for (int i = 0; i < count; i++) @autoreleasepool {
    if (ShatterFilmClientGone(input)) {
      if (ctx) CGContextRelease(ctx);
      return ShatterFail(error, @"refused", @"The contact sheet or frame was canceled.");
    }
    double t = [times[i] doubleValue];
    NSUInteger index = gif ? AnimationIndex(gif, t) : NSNotFound;
    CGImageRef frame;
    if (cached && previous == index) {
      frame = CGImageRetain((__bridge CGImageRef)cached);
    } else {
      cached = nil;
      tileData = nil;
      frame = gif ? CopyPicture(gif, index, width, input[@"edit"], error) : ShatterCopyFrame(frames, ShatterVideoTime(t), error);
      if (gif && frame && i + 1 < count && AnimationIndex(gif, [times[i + 1] doubleValue]) == index) {
        previous = index;
        cached = CFBridgingRelease(CGImageRetain(frame));
      }
    }
    if (!frame) {
      if (ctx) CGContextRelease(ctx);
      return nil;
    }
    if (!ctx) {
      w = (int)CGImageGetWidth(frame);
      h = (int)CGImageGetHeight(frame);
      if (!sheet) {
        if (dry) CGImageRelease(frame);
        else picture = frame;
        break;
      }
      int gridWidth = (w + 2 * border) * columns + gap * (columns - 1) + 2 * margin;
      int gridHeight = (h + 2 * border + caption) * rows + gap * (rows - 1) + 2 * margin + header;
      if ((double)gridWidth * gridHeight > 32000000 || (!dry && !(ctx = Bitmap(NULL, gridWidth, gridHeight, 0)))) {
        CGImageRelease(frame);
        return ShatterFail(error, @"refused", @"Choose fewer or smaller contact sheet tiles.");
      }
      if (dry) {
        w = gridWidth;
        h = gridHeight;
        CGImageRelease(frame);
        break;
      }
      CGContextSetRGBFillColor(ctx, .07, .08, .1, 1);
      CGContextFillRect(ctx, CGRectMake(0, 0, gridWidth, gridHeight));
      if (header) {
        NSDictionary *info = gif ? AnimationInfo(gif) : Info(movie);
        NSString *summary = [NSString stringWithFormat:@"%@ × %@    %.2f s    %@    %.2f fps",
                              info[@"w"], info[@"h"], duration, info[@"codec"], [info[@"fps"] doubleValue]];
        if (gridWidth - 2 * margin < 210) summary = [NSString stringWithFormat:@"%@×%@", info[@"w"], info[@"h"]];
        CGFloat size = MIN(13, (gridWidth - 2 * margin - 8) / (summary.length * 0.62));
        Label(ctx, summary, margin + 4, gridHeight - margin - 22, size);
      }
    }
    if (tiles) {
      if (!tileData) tileData = PictureData(frame, input, error);
      if (!tileData || !ShatterWriteImageForRequest(tileData, tiles[i], NSDataWritingWithoutOverwriting, input, error)) {
        CGImageRelease(frame);
        CGContextRelease(ctx);
        return nil;
      }
    }
    int x = margin + i % columns * (w + border * 2 + gap);
    int y = margin + (rows - 1 - i / columns) * (h + border * 2 + caption + gap);
    CGRect area = CGRectMake(x, y + caption, w + border * 2, h + border * 2);
    CGContextSaveGState(ctx);
    if ([input[@"shadow"] boolValue]) CGContextSetShadow(ctx, CGSizeMake(0, -2), 6);
    if (border) {
      CGContextSetRGBFillColor(ctx, .78, .8, .83, 1);
      CGContextFillRect(ctx, area);
      CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);
    }
    CGContextDrawImage(ctx, CGRectInset(area, border, border), frame);
    CGContextRestoreGState(ctx);
    if (caption) Label(ctx, [NSString stringWithFormat:@"%02d:%05.2f", (int)t / 60, fmod(t, 60)], x + 6, y + 7, 10);
    CGImageRelease(frame);
  }
  NSMutableDictionary *result = [@{@"path":out.path, @"times":times, @"frames":@(count), @"changed":@(!dry)} mutableCopy];
  if (gif && !sheet) result[@"frame_index"] = @(AnimationIndex(gif, at));
  if (dry) {
    [result addEntriesFromDictionary:@{@"w":@(w), @"h":@(h), @"dry":@YES}];
    return result;
  }
  if (ctx) {
    picture = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
  }
  if (!picture) return ShatterFail(error, @"failed", @"Could not make the picture.");
  BOOL jpeg = [input[@"encoding"] isEqual:@"jpeg"];
  NSData *data = PictureData(picture, input, error);
  w = (int)CGImageGetWidth(picture);
  h = (int)CGImageGetHeight(picture);
  CGImageRelease(picture);
  if (!data) return nil;
  if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The contact sheet or frame was canceled.");
  if (!ShatterWriteImageForRequest(data, out.path, NSDataWritingWithoutOverwriting, input, error)) return nil;
  [result addEntriesFromDictionary:@{@"w":@(w), @"h":@(h), @"format":jpeg ? @"jpeg" : @"png"}];
  return result;
}

@implementation ShatterWriter
- (AVAssetWriterInput *)audioTrack:(int)channels error:(ShatterError)error {
  NSDictionary *settings = @{AVFormatIDKey:@(kAudioFormatMPEG4AAC), AVSampleRateKey:@48000,
      AVNumberOfChannelsKey:@(channels), AVEncoderBitRateKey:@(channels * 96000)};
  AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:settings];
  input.expectsMediaDataInRealTime = YES;
  if (![_file canAddInput:input]) return ShatterFail(error, @"refused", @"Cannot add this audio track to the video.");
  [_file addInput:input];
  return input;
}

- (BOOL)open:(NSURL *)out width:(int)w height:(int)h fps:(int)fps options:(NSDictionary *)options live:(BOOL)live error:(ShatterError)error {
  NSArray *encoders = options[@"encoders"] ?: @[options[@"codec"] ?: @"h264"];
  BOOL audio = [options[@"format"] isEqual:@"m4a"];
  for (NSString *name in encoders) {
    NSError *cause = nil;
    _file = [AVAssetWriter assetWriterWithURL:out fileType:audio ? AVFileTypeAppleM4A : AVFileTypeMPEG4 error:&cause];
    if (!_file) { *error = cause; return NO; }
    if (live || !audio) _file.movieFragmentInterval = CMTimeMake(1, 1);
    if (live) _file.initialMovieFragmentInterval = CMTimeMake(1, 4);
    if (!audio) {
      AVVideoCodecType codec = @{@"hevc":AVVideoCodecTypeHEVC,@"h264":AVVideoCodecTypeH264,@"av1":@"av01"}[name];
      if (!codec) continue;
      NSMutableDictionary *compression = [@{AVVideoExpectedSourceFrameRateKey:@(fps), AVVideoMaxKeyFrameIntervalKey:@(live ? MAX(1, fps / 2) : fps),
        AVVideoAllowFrameReorderingKey:@NO} mutableCopy];
      if (options[@"quality"]) compression[(id)kVTCompressionPropertyKey_Quality] = @([options[@"quality"] doubleValue]/100);
      if (options[@"bitrate"]) compression[AVVideoAverageBitRateKey] = options[@"bitrate"];
      NSDictionary *settings = @{AVVideoCodecKey:codec,
        AVVideoColorPropertiesKey:@{AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
          AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2},
        AVVideoWidthKey:@(w), AVVideoHeightKey:@(h), AVVideoCompressionPropertiesKey:compression};
      if (![_file canApplyOutputSettings:settings forMediaType:AVMediaTypeVideo]) continue;
      if ([name isEqual:@"av1"]) {
        VTCompressionSessionRef test = NULL;
        if (VTCompressionSessionCreate(NULL,w,h,kCMVideoCodecType_AV1,NULL,NULL,NULL,NULL,NULL,&test)) continue;
        OSStatus prepared = VTCompressionSessionPrepareToEncodeFrames(test);
        VTCompressionSessionInvalidate(test);
        CFRelease(test);
        if (prepared) continue;
      }
      _video = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:settings];
      _video.expectsMediaDataInRealTime = live;
      if (![_file canAddInput:_video]) continue;
      _pixels = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:_video
          sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
          (id)kCVPixelBufferWidthKey:@(w), (id)kCVPixelBufferHeightKey:@(h), (id)kCVPixelBufferIOSurfacePropertiesKey:@{}}];
      [_file addInput:_video];
    }
    if ([options[@"system_audio"] boolValue] && !(_sound = [self audioTrack:2 error:error])) return NO;
    if ([options[@"microphone"] boolValue] && !(_microphone = [self audioTrack:1 error:error])) return NO;
    if (![_file startWriting]) {
      *error = _file.error;
      if (audio || ![_file.error.domain isEqual:AVFoundationErrorDomain] ||
          (_file.error.code != AVErrorEncoderNotFound && _file.error.code != AVErrorEncoderTemporarilyUnavailable &&
           _file.error.code != AVErrorOperationNotSupportedForAsset)) return NO;
      if ([NSFileManager.defaultManager fileExistsAtPath:out.path]) {
        NSError *removeError = nil;
        if (![NSFileManager.defaultManager removeItemAtURL:out error:&removeError]) return NO;
      }
      continue;
    }
    _encoder = name;
    [_file startSessionAtSourceTime:kCMTimeZero];
    *error = nil;
    return YES;
  }
  if (!*error) ShatterFail(error, @"refused", @"No encoder accepted this size and frame rate.");
  return NO;
}

- (BOOL)waitUntil:(NSTimeInterval)until client:(NSDictionary *)input timeout:(NSString *)message error:(ShatterError)error {
  while (!_video.readyForMoreMediaData && _file.status == AVAssetWriterStatusWriting && NSProcessInfo.processInfo.systemUptime < until && !(input && ShatterFilmClientGone(input)))
    [NSThread sleepForTimeInterval:.002];
  if (input && ShatterFilmClientGone(input)) *error = ShatterRefusal(@"refused", @"The video export was canceled.");
  else if (!_video.readyForMoreMediaData || NSProcessInfo.processInfo.systemUptime >= until) *error = _file.error ?: ShatterRefusal(@"timeout", message);
  else return YES;
  return NO;
}

- (BOOL)append:(CVPixelBufferRef)image time:(CMTime)time error:(ShatterError)error {
  if ([_pixels appendPixelBuffer:image withPresentationTime:time]) return YES;
  *error = _file.error ?: ShatterRefusal(@"failed", @"Could not write the video frame.");
  return NO;
}

- (BOOL)finish:(CMTime)end error:(ShatterError)error {
  [_file endSessionAtSourceTime:end];
  [_video markAsFinished];
  [_sound markAsFinished];
  [_microphone markAsFinished];
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [_file finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  if (!ShatterVideoWait(done, 30, error)) return NO;
  if (_file.status == AVAssetWriterStatusCompleted) return YES;
  *error = _file.error;
  return NO;
}
@end

CVPixelBufferRef ShatterDrawVideoFrame(ShatterWriter *writer, double t, SHFrame draw) {
  CVPixelBufferRef frame = NULL;
  if (CVPixelBufferPoolCreatePixelBuffer(NULL, writer.pixels.pixelBufferPool, &frame) != kCVReturnSuccess) return NULL;
  if (CVPixelBufferLockBaseAddress(frame, 0) != kCVReturnSuccess) {
    CVPixelBufferRelease(frame);
    return NULL;
  }
  size_t w = CVPixelBufferGetWidth(frame), h = CVPixelBufferGetHeight(frame);
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceITUR_709);
  CGContextRef ctx = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(frame), w, h, 8, CVPixelBufferGetBytesPerRow(frame),
      space, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
  CVBufferSetAttachment(frame, kCVImageBufferCGColorSpaceKey, space, kCVAttachmentMode_ShouldPropagate);
  CGColorSpaceRelease(space);
  if (!ctx) {
    CVPixelBufferUnlockBaseAddress(frame, 0);
    CVPixelBufferRelease(frame);
    return NULL;
  }
  BOOL drawn = NO;
  @try {
    drawn = draw(ctx,t);
  } @finally {
    CGContextRelease(ctx);
    CVPixelBufferUnlockBaseAddress(frame, 0);
    if (!drawn) CVPixelBufferRelease(frame);
  }
  return drawn ? frame : NULL;
}

SHFrame const ShatterSampleFrame = ^(CGContextRef ctx, double t) {
  CGContextScaleCTM(ctx, CGBitmapContextGetWidth(ctx) / 640., CGBitmapContextGetHeight(ctx) / 360.);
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
  return YES;
};

static BOOL WriteDrawing(ShatterWriter *writer, NSDictionary *input, NSTimeInterval until, NSString *timeout,
                         CMTime at, SHFrame draw, ShatterError error) {
  if ([writer waitUntil:until client:input timeout:timeout error:error]) {
    CVPixelBufferRef frame = ShatterDrawVideoFrame(writer, CMTimeGetSeconds(at), draw);
    if (frame) {
      BOOL written = [writer append:frame time:at error:error];
      CVPixelBufferRelease(frame);
      if (written) return YES;
    } else if (!*error) *error = ShatterRefusal(@"failed", @"Could not draw a video frame.");
  }
  [writer.file cancelWriting];
  return NO;
}

NSDictionary *SHMovie(NSDictionary *input, NSSize size, SHFrame draw, ShatterError error) {
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  int fps = [input[@"fps"] ?: @30 intValue];
  double duration = [input[@"duration"] ?: @10 doubleValue];
  if (fps < 1 || fps > 120 || !(duration > 0 && duration <= 600))
    return ShatterFail(error, @"usage", @"Choose 1–120 fps and a sample up to 600 seconds long.");
  ShatterWriter *writer = [ShatterWriter new];
  if (![writer open:out width:size.width height:size.height fps:fps options:input live:NO error:error]) return nil;
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 120;
  for (int i = 0; i < ceil(duration * fps); i++) @autoreleasepool {
    if (!WriteDrawing(writer, input, until, @"Timed out waiting for the video encoder.", CMTimeMake(i, fps), draw, error)) return nil;
  }
  if (![writer finish:ShatterVideoTime(duration) error:error]) return nil;
  return ShatterWrittenVideo(out, error);
}

static ShatterOp const JoinVideo = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  if ([input[@"format"] isEqual:@"gif"]) return GIFSequence(input, nil, error);
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  int w = [input[@"width"] intValue], h = [input[@"height"] intValue];
  BOOL dry = [input[@"dry"] boolValue];
  ShatterWriter *writer = [ShatterWriter new];
  if (!dry && ![writer open:out width:w height:h fps:30 options:@{} live:NO error:error]) return nil;
  CIContext *context = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO,kCIContextWorkingColorSpace:NSNull.null}];
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 115;
  double at = 0;
  @try {
    NSUInteger index = 0;
    NSArray *starts = input[@"starts"];
    for (NSString *path in input[@"paths"]) @autoreleasepool {
      BOOL picture = [@[@"png",@"jpg",@"jpeg",@"heic",@"tiff",@"webp",@"avif"] containsObject:path.pathExtension.lowercaseString];
      CIImage *still = nil;
      AVAssetReader *reader = nil;
      AVAssetReaderTrackOutput *frames = nil;
      CGAffineTransform orientation = CGAffineTransformIdentity;
      double duration = [input[@"still"] doubleValue];
      if (starts) {
        index++;
        double end = [index < starts.count ? starts[index] : input[@"duration"] doubleValue];
        duration = end - at;
      }
      if (picture) {
        still = ShatterReadImage(path, @"refused", @"Choose a readable picture.", error);
        if (!still) return nil;
      } else {
        AVAsset *movie = ShatterReadMovie(@{@"path":path}, error);
        if (!movie) return nil;
        AVAssetTrack *track = ShatterTracks(movie, AVMediaTypeVideo).firstObject;
        duration = CMTimeGetSeconds(movie.duration);
        CGSize size = track.naturalSize;
        if (!(size.width > 0 && size.height > 0 && size.width * size.height <= 36000000))
          return ShatterFail(error, @"refused", @"Choose videos up to 36 megapixels.");
        CGAffineTransform flip = CGAffineTransformMakeScale(1,-1);
        orientation = CGAffineTransformConcat(CGAffineTransformConcat(flip, track.preferredTransform), flip);
        frames = ShatterReadFrames(movie, track, kCVPixelFormatType_32BGRA, dry, &reader, error);
        if (!frames) return nil;
      }
      if (!(duration > 0 && at + duration <= 3600)) return ShatterFail(error, @"usage", @"Join up to one hour at a time.");
      CMTime last = kCMTimeInvalid;
      id previous = nil;
      while (!dry) @autoreleasepool {
        if (![writer waitUntil:until client:input timeout:@"Try fewer clips." error:error]) return nil;
        CMSampleBufferRef sample = frames ? [frames copyNextSampleBuffer] : NULL;
        if (frames && !sample) {
          if (reader.status != AVAssetReaderStatusCompleted || !CMTIME_IS_VALID(last)) {
            *error = reader.error ?: ShatterRefusal(@"failed", @"Could not read the video frames.");
            return nil;
          }
          break;
        }
        CVPixelBufferRef buffer = NULL;
        @try {
          double t = sample ? CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)) : 0;
          CMTime stamp = ShatterVideoTime(at + (CMTIME_IS_VALID(last) ? t : 0));
          if (CMTIME_IS_VALID(last) && (CMTimeCompare(stamp,last) <= 0 || CMTimeCompare(stamp,ShatterVideoTime(at+duration)) >= 0)) continue;
          CIImage *image = still;
          if (sample && CMSampleBufferGetImageBuffer(sample))
            image = [[CIImage imageWithCVPixelBuffer:CMSampleBufferGetImageBuffer(sample)] imageByApplyingTransform:orientation];
          CGRect bounds = image.extent;
          if (!image || CGRectIsEmpty(bounds) || CGRectIsInfinite(bounds)) return ShatterFail(error, @"failed", @"Cannot draw an empty frame.");
          CGFloat scale = MIN(w/bounds.size.width, h/bounds.size.height);
          image = [image imageByApplyingTransform:CGAffineTransformMake(scale,0,0,scale,
              w*.5-scale*CGRectGetMidX(bounds),h*.5-scale*CGRectGetMidY(bounds))];
          image = [image imageByCompositingOverImage:[CIImage imageWithColor:CIColor.blackColor]];
          if (CVPixelBufferPoolCreatePixelBuffer(NULL,writer.pixels.pixelBufferPool,&buffer) != kCVReturnSuccess)
            return ShatterFail(error, @"failed", @"Try a smaller output.");
          [context render:image toCVPixelBuffer:buffer bounds:CGRectMake(0,0,w,h) colorSpace:NULL];
          if (previous && !ShatterWriteFrame(writer.video,(__bridge CVPixelBufferRef)previous,last,stamp,error)) {
            if (!*error) *error = writer.file.error ?: ShatterRefusal(@"failed", @"Cannot write the frame.");
            return nil;
          }
          previous = CFBridgingRelease(buffer);
          buffer = NULL;
          last = stamp;
        } @finally {
          if (buffer) CVPixelBufferRelease(buffer);
          if (sample) CFRelease(sample);
        }
        if (picture) break;
      }
      at += duration;
      if (previous && !ShatterWriteFrame(writer.video,(__bridge CVPixelBufferRef)previous,last,ShatterVideoTime(at),error)) {
        if (!*error) *error = writer.file.error ?: ShatterRefusal(@"failed", @"Cannot write the last frame.");
        return nil;
      }
    }
    if (dry) return @{@"dry":@YES,@"changed":@NO,@"duration":@(at),@"w":@(w),@"h":@(h),@"audio_tracks":@0};
    if (![writer finish:ShatterVideoTime(at) error:error]) return nil;
    return ShatterWrittenVideo(out, error);
  } @finally {
    if (writer.file.status == AVAssetWriterStatusWriting) [writer.file cancelWriting];
  }
};

static NSDictionary *TrimGIF(NSDictionary *input, ShatterError error) {
  ShatterAnimation *gif = ReadAnimation(input, YES, error);
  if (!gif) return nil;
  if ([input[@"format"] isEqual:@"gif"]) return GIFSequence(input, gif, error);
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  if (![out.pathExtension.lowercaseString isEqual:@"mp4"])
    return ShatterFail(error, @"usage", @"Give video trim a new MP4 path.");
  double start = [input[@"from"] doubleValue];
  double end = input[@"to"] ? [input[@"to"] doubleValue] : gif.duration;
  if (!(start >= 0 && start < end && end <= gif.duration + 1e-9 &&
        CMTimeCompare(ShatterVideoTime(end - start), kCMTimeZero) > 0))
    return ShatterFail(error, @"usage", @"Choose start and end times inside the GIF, in seconds.");
  end = MIN(end, gif.duration);
  ShatterWriter *writer = [ShatterWriter new];
  int w = (int)((gif.width + 1) & ~1), h = (int)((gif.height + 1) & ~1);
  int fps = MAX(1, MIN(100, lround(gif.starts.count / gif.duration)));
  if (![writer open:out width:w height:h fps:fps options:@{} live:NO error:error]) return nil;
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 120;
  for (size_t i = AnimationIndex(gif, start); i < gif.starts.count && gif.starts[i].doubleValue < end - 1e-9; i++) @autoreleasepool {
    CMTime at = ShatterVideoTime(MAX(0, gif.starts[i].doubleValue - start));
    SHFrame draw = ^(CGContextRef ctx, double t) {
      CGImageRef image = AnimationImage(gif, i, error);
      if (!image) return NO;
      CGContextSetRGBFillColor(ctx, 0, 0, 0, 1);
      CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
      CGContextDrawImage(ctx, CGRectMake(0, h - gif.height, gif.width, gif.height), image);
      CGImageRelease(image);
      return YES;
    };
    if (!WriteDrawing(writer, input, until, @"Try a shorter GIF segment.", at, draw, error)) return nil;
  }
  if (![writer finish:ShatterVideoTime(end - start) error:error]) return nil;
  return ShatterWrittenVideo(out, error);
}

static BOOL AppendDelta(NSMutableData *gif, CGImageRef image, int x, int y, int delay, NSUInteger *delayAt) {
  NSData *frame = ShatterEncodeImage(image, UTTypeGIF, nil);
  const uint8_t *data = frame.bytes;
  if (frame.length < 24 || data[frame.length - 1] != 0x3b) return NO;
  size_t pos = 13, palette = 13;
  uint8_t bits = data[10] & 7, transparent = 0, index = 0;
  if (data[10] & 128) pos += 6 << bits;
  while (pos + 3 < frame.length && data[pos] == 0x21) {
    if (data[pos + 1] == 0xf9 && pos + 8 <= frame.length) {
      transparent = data[pos + 3] & 1;
      index = data[pos + 6];
    }
    pos = GIFBlockEnd(data, frame.length, pos + 2);
    if (!pos) return NO;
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

typedef struct { uint8_t rgb[3]; } GIFColor;
typedef struct { int start, count, axis, range; } GIFBox;

static GIFBox ColorBox(GIFColor *samples, int start, int count) {
  GIFBox box = {start, count, 0, 0};
  for (int channel=0; channel<3; channel++) {
    int low = 255, high = 0;
    for (int i=start; i<start+count; i++) {
      int value = samples[i].rgb[channel];
      low = MIN(low,value);
      high = MAX(high,value);
    }
    if (high-low > box.range) { box.axis = channel; box.range = high-low; }
  }
  return box;
}

static NSData *GIFColorLookup(AVAsset *movie, double from, double duration, int count, int colors, NSDictionary *input, ShatterError error) {
  AVAssetImageGenerator *generator = ShatterFrames(movie, kCMTimeZero);
  generator.maximumSize = CGSizeMake(192,192);
  int frames = MIN(8,count);
  NSMutableData *storage = [NSMutableData dataWithLength:frames*96*96*sizeof(GIFColor)];
  GIFColor *samples = storage.mutableBytes;
  for (int i=0; i<frames; i++) {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The video export was canceled.");
    int index = frames == 1 ? 0 : i*(count-1)/(frames-1);
    CGImageRef picture = ShatterCopyFrame(generator, CMTimeMakeWithSeconds(from + duration*index/count,600000), error);
    if (!picture) return nil;
    CGContextRef ctx = Bitmap(NULL,96,96,96*4);
    if (!ctx) { CGImageRelease(picture); return ShatterFail(error, @"failed", @"Could not sample the GIF colors."); }
    CGContextSetInterpolationQuality(ctx,kCGInterpolationNone);
    CGContextDrawImage(ctx, CGRectMake(0,0,96,96), picture);
    const uint8_t *pixel = CGBitmapContextGetData(ctx);
    for (int j=0; j<96*96; j++) memcpy(samples[i*96*96+j].rgb,pixel+j*4,3);
    CGContextRelease(ctx);
    CGImageRelease(picture);
  }
  GIFBox boxes[256] = {ColorBox(samples,0,frames*96*96)};
  int used = 1;
  while (used < colors) {
    int pick = 0;
    for (int i=1; i<used; i++)
      if (boxes[i].range > boxes[pick].range || (boxes[i].range == boxes[pick].range && boxes[i].count > boxes[pick].count)) pick = i;
    GIFBox box = boxes[pick];
    if (!box.range) break;
    qsort_b(samples+box.start,box.count,sizeof(GIFColor),^(const void *a,const void *b) {
      return ((const GIFColor *)a)->rgb[box.axis] - ((const GIFColor *)b)->rgb[box.axis];
    });
    int mid = box.count/2;
    int cut = samples[box.start+mid].rgb[box.axis];
    while (mid && samples[box.start+mid-1].rgb[box.axis] == cut) mid--;
    if (!mid) while (mid < box.count && samples[box.start+mid].rgb[box.axis] == cut) mid++;
    boxes[pick] = ColorBox(samples,box.start,mid);
    boxes[used++] = ColorBox(samples,box.start+mid,box.count-mid);
  }
  GIFColor palette[256];
  for (int i=0; i<used; i++) {
    GIFBox box = boxes[i];
    for (int c=0; c<3; c++) {
      int sum = 0;
      for (int j=0; j<box.count; j++) sum += samples[box.start+j].rgb[c];
      palette[i].rgb[c] = (sum + box.count/2)/box.count;
    }
  }
  NSMutableData *data = [NSMutableData dataWithLength:32768*sizeof(GIFColor)];
  GIFColor *table = data.mutableBytes;
  for (int i=0; i<32768; i++) {
    int best = INT_MAX;
    for (int j=0; j<used; j++) {
      int distance = 0;
      for (int c=0; c<3; c++) {
        int delta = ((i >> (5*c)) & 31)*8 + 4 - palette[j].rgb[c];
        distance += delta*delta;
      }
      if (distance < best) { best = distance; table[i] = palette[j]; }
    }
  }
  return data;
}

static CGRect Difference(uint8_t *pixels, uint8_t *previous, int w, int h, BOOL first,
                         const GIFColor *table, int gray, BOOL ordered) {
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
      int threshold = bayer[(y & 3) * 4 + (x & 3)];
      if (gray) {
        int light = (19*pixels[0] + 183*pixels[1] + 54*pixels[2] + 128) / 256;
        int shade = (light*(gray-1) + (ordered ? threshold*16+7 : 127))/255;
        memset(pixels,(shade*255+(gray-1)/2)/(gray-1),3);
      } else {
        int noise = !ordered ? 0 : table ? threshold*2-15 : threshold*5/16-2;
        for (int c=0; c<3; c++) pixels[c] = MIN(255,MAX(0,pixels[c]+noise));
        if (table) {
          int index = (pixels[0] >> 3) | ((pixels[1] >> 3) << 5) | ((pixels[2] >> 3) << 10);
          memcpy(pixels,table[index].rgb,3);
        }
      }
      pixels[3] = 255;
    }
  }
  return right < left ? CGRectZero : CGRectMake(left, top, right - left + 1, bottom - top + 1);
}

static NSArray *GIFFrames(AVAssetImageGenerator *frames, int first, int stop, int count,
                          double from, double duration, NSDictionary *input, NSTimeInterval deadline, ShatterError error) {
  NSMutableArray<NSValue *> *times = [NSMutableArray array];
  NSMutableArray *batch = [NSMutableArray array];
  for (int i = first; i < stop; i++) {
    CMTime at = CMTimeMake(llround((from + i * duration / count) * 600000), 600000);
    [times addObject:[NSValue valueWithCMTime:at]];
    [batch addObject:NSNull.null];
  }
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block NSUInteger remaining = times.count;
  [frames generateCGImagesAsynchronouslyForTimes:times completionHandler:
      ^(CMTime requested, CGImageRef image, CMTime actual, AVAssetImageGeneratorResult result, NSError *problem) {
    @synchronized (batch) {
      NSUInteger index = [times indexOfObject:[NSValue valueWithCMTime:requested]];
      if (image && index != NSNotFound) batch[index] = (__bridge id)image;
      if (!--remaining) dispatch_semaphore_signal(done);
    }
  }];
  NSTimeInterval until = MIN(deadline, NSProcessInfo.processInfo.systemUptime + 10);
  while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
    BOOL canceled = ShatterFilmClientGone(input);
    if (!canceled && NSProcessInfo.processInfo.systemUptime < until) continue;
    [frames cancelAllCGImageGeneration];
    return canceled ? ShatterFail(error, @"refused", @"The GIF export was canceled.")
                    : ShatterFail(error, @"timeout", @"The video took too long to read a batch of GIF frames.");
  }
  return batch;
}

static NSData *Animation(AVAsset *movie, double sourceFPS, int w, int h, int count, int ticks, double from, double duration,
                         NSUInteger limit, NSDictionary *input, NSData *table, int *written, NSTimeInterval until, ShatterError error) {
  uint8_t header[] = {'G','I','F','8','9','a', w, w >> 8, h, h >> 8, 0x70, 0, 0,
      0x21, 0xff, 11, 'N','E','T','S','C','A','P','E','2','.','0', 3, 1, 0, 0, 0};
  NSMutableData *gif = [NSMutableData dataWithBytes:header length:sizeof(header)];
  AVAssetImageGenerator *frames = ShatterFrames(movie, kCMTimeZero);
  frames.maximumSize = CGSizeMake(w, h);
  NSMutableData *previous = [NSMutableData dataWithLength:w * h * 4];
  NSMutableData *pixels = [NSMutableData dataWithLength:w * h * 4];
  int colors = [input[@"colors"] ?: @256 intValue];
  BOOL ordered = ![input[@"dither"] isEqual:@"none"];
  BOOL gray = [input[@"palette"] isEqual:@"gray"];
  NSUInteger delayAt = 0;
  int last = 0;
  *written = 0;
  int batchSize = MAX(1, MIN(16, 4194304 / (w * h)));
  if (count > duration * sourceFPS + .5) batchSize = 1;
  NSArray *batch = nil;
  for (int i = 0; i < count; i++) @autoreleasepool {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The video export was canceled.");
    if (NSProcessInfo.processInfo.systemUptime >= until) return ShatterFail(error, @"timeout", @"Try a shorter video or smaller GIF.");
    int start = (int)llround((double)i * ticks / count);
    int end = (int)llround((double)(i + 1) * ticks / count);
    if (batchSize > 1 && i % batchSize == 0) {
      batch = nil;
      batch = GIFFrames(frames, i, MIN(i + batchSize, count), count, from, duration, input, until, error);
      if (!batch) return nil;
    }
    id frame = batch[i % batchSize];
    if (!frame || frame == NSNull.null) {
      CMTime at = CMTimeMake(llround((from + i * duration / count) * 600000), 600000);
      frame = CFBridgingRelease(ShatterCopyFrame(frames, at, error));
      if (!frame) return nil;
    }
    CGContextRef ctx = Bitmap(pixels.mutableBytes, w, h, w * 4);
    if (!ctx) return ShatterFail(error, @"failed", @"Could not allocate a GIF frame.");
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), (__bridge CGImageRef)frame);
    CGContextRelease(ctx);
    CGRect rect = Difference(pixels.mutableBytes, previous.mutableBytes, w, h, i == 0, table.bytes, gray ? MIN(255,colors) : 0, ordered);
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
    BOOL ok = delta && AppendDelta(gif, delta, rect.origin.x, rect.origin.y, end - start, &delayAt);
    if (delta) CGImageRelease(delta);
    if (!ok) return ShatterFail(error, @"failed", @"ImageIO could not encode a GIF frame.");
    (*written)++;
    last = start;
    if (gif.length >= limit) return nil;
  }
  [gif appendBytes:"\x3b" length:1];
  return gif;
}

NSDictionary *ShatterVideoGIF(NSDictionary *input, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  NSURL *out = ShatterVideoOutput(input, error);
  if (!out) return nil;
  NSDictionary *info = Info(movie);
  int width = [input[@"width"] ?: @960 intValue], fps = [input[@"fps"] ?: @15 intValue];
  int original = [info[@"w"] intValue], height = [info[@"h"] intValue];
  double length = CMTimeGetSeconds(movie.duration);
  double from = [input[@"from"] doubleValue], to = [input[@"to"] ?: @(length) doubleValue];
  if (!(from >= 0 && from < MIN(length,to) && to <= length + .000001))
    return ShatterFail(error, @"usage", @"Choose start and end times inside the video, in seconds.");
  double duration = MIN(length,to)-from;
  long long budget = [input[@"max_bytes"] ?: @134217728 longLongValue];
  if (width < 1 || width > 4096 || fps < 1 || fps > 50 || budget < 1)
    return ShatterFail(error, @"usage", @"Use 1–50 fps, a width of 1–4096 and a positive byte limit.");
  if (original <= 0 || height <= 0 || duration * fps > 18000)
    return ShatterFail(error, @"refused", @"Trim the video first or use a lower frame rate.");
  int w = MIN(width, original), ticks = MAX(2, (int)llround(duration * 100));
  int count = MAX(1, MIN(ticks / 2, (int)llround(duration * fps)));
  int readable = MIN(w, 320);
  NSUInteger limit = MIN(budget, 134217728);
  BOOL fixed = [input[@"fixed_fps"] boolValue];
  NSTimeInterval until = NSProcessInfo.processInfo.systemUptime + 120;
  int colors = [input[@"colors"] ?: @256 intValue];
  if (colors < 2 || colors > 256) return ShatterFail(error, @"usage", @"Choose 2 to 256 GIF colors.");
  BOOL gray = [input[@"palette"] isEqual:@"gray"];
  NSData *table = nil;
  if (!gray && (input[@"colors"] || input[@"palette"] || input[@"dither"])) {
    table = GIFColorLookup(movie,from,duration,count,MIN(255,colors),input,error);
    if (!table) return nil;
  }
  for (;;) {
    int h = MAX(1, (int)llround((double)w * height / original));
    if (h > 8192 || w * h > 12000000) return ShatterFail(error, @"refused", @"Choose a smaller GIF width.");
    int written;
    NSData *data;
    NSError *failure = nil;
    @autoreleasepool { data = Animation(movie, [info[@"fps"] doubleValue], w, h, count, ticks, from, duration, limit, input, table, &written, until, &failure); }
    if (data) {
      if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The GIF export was canceled.");
      if (!ShatterWriteImageForRequest(data, out.path, NSDataWritingWithoutOverwriting, input, error)) return nil;
      return @{@"changed":@YES, @"path":out.path, @"bytes":@(data.length), @"w":@(w), @"h":@(h),
               @"colors":input[@"colors"] ?: @256, @"dither":input[@"dither"] ?: @"ordered",
               @"palette":input[@"palette"] ?: (input[@"colors"] || input[@"dither"] ? @"adaptive" : @"system"),
               @"frames":@(written), @"duration":@(ticks / 100.), @"fps":@(count * 100. / ticks)};
    }
    if (failure) {
      *error = failure;
      return nil;
    }
    if (w > readable) w = MAX(readable, w * 3 / 4);
    else if (!fixed && count > MAX(2, duration * 4)) count = MAX(2, count * 2 / 3);
    else if (w > 48) w = MAX(48, w * 3 / 4);
    else if (!fixed && count > 2 && ticks <= 65535 * (count / 2)) count = MAX(2, count / 2);
    else return ShatterFail(error, @"refused", @"The GIF cannot fit. Increase the byte limit or trim the video.");
  }
}

void ShatterOpenVideo(void) {
  ShatterRegister(@"video.join", JoinVideo);
  ShatterRegister(@"video.gif", ^NSDictionary *(NSDictionary *input, ShatterError error) { return ShatterVideoGIF(input, error); });
  ShatterRegister(@"video.info", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (GIFPath(input)) {
      ShatterAnimation *gif = ReadAnimation(input, YES, error);
      return gif ? AnimationInfo(gif) : nil;
    }
    AVURLAsset *movie = ShatterReadMovie(input, error);
    return movie ? Info(movie) : nil;
  });
  ShatterRegister(@"video.frame", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Pictures(input, NO, error); });
  ShatterRegister(@"video.sheet", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Pictures(input, YES, error); });
  ShatterRegister(@"video.trim", ^NSDictionary *(NSDictionary *input, ShatterError error) { return GIFPath(input) ? TrimGIF(input, error) : Trim(input, error); });
  ShatterRegister(@"video.sample", ^NSDictionary *(NSDictionary *input, ShatterError error) { return SHMovie(input, NSMakeSize(640,360), ShatterSampleFrame, error); });
}
