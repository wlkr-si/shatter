#import "image.h"
#import "convert.h"
#import "motion.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreText/CoreText.h>
#import <CoreAudio/CoreAudio.h>
#import <CoreAudio/CATapDescription.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <VideoToolbox/VideoToolbox.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#include <errno.h>

extern BOOL ShatterWriteFrame(AVAssetWriterInput *input, CVPixelBufferRef frame, CMTime at, CMTime until, ShatterError error);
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
      return ShatterRefusal(@"failed", @"The recording disk is full. Free space and check the video path for playable fragments.");
    if ([cause.domain isEqual:NSCocoaErrorDomain] && cause.code == NSFileWriteFileExistsError)
      return ShatterRefusal(@"conflict", @"Choose a new output file.");
  }
  return error;
}

static BOOL Wait(dispatch_semaphore_t done, double seconds, ShatterError error) {
  if (!dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC))) return YES;
  ShatterFail(error, @"timeout", @"The video operation took too long. Try a shorter clip.");
  return NO;
}

static NSURL *VideoURL(NSDictionary *input, NSString *key, ShatterError error) {
  NSString *path = input[key];
  if (!ShatterPath(path)) {
    return ShatterFail(error, @"usage", [NSString stringWithFormat:@"Supply a file name for %@.", key]);
  }
  NSURL *url = [NSURL fileURLWithPath:path.stringByExpandingTildeInPath];
  BOOL folder = NO;
  BOOL exists = [NSFileManager.defaultManager fileExistsAtPath:url.path isDirectory:&folder];
  if ([key isEqual:@"path"]) {
    if (!exists || folder) return ShatterFail(error, @"not-found", @"Choose an existing video file.");
  } else if (exists) return ShatterFail(error, @"conflict", @"Choose a new output path. That name is already in use.");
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
  AVAssetTrack *video = nil;
  int audio = 0;
  for (AVAssetTrack *track in movie.tracks) {
    if ([track.mediaType isEqual:AVMediaTypeVideo] && !video) video = track;
    if ([track.mediaType isEqual:AVMediaTypeAudio]) audio++;
  }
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

@interface ShatterGIF : NSObject
@property NSURL *url;
@property(nonatomic) CGImageSourceRef source;
@property NSData *bytes;
@property NSArray<NSNumber *> *starts;
@property double duration;
@property size_t width;
@property size_t height;
@end

@implementation ShatterGIF
- (void)dealloc { if (_source) CFRelease(_source); }
@end

static BOOL GIFPath(NSDictionary *input) {
  return [input[@"path"] isKindOfClass:NSString.class] && [((NSString *)input[@"path"]).pathExtension.lowercaseString isEqual:@"gif"];
}

static ShatterGIF *ReadGIF(NSDictionary *input, ShatterError error) {
  ShatterGIF *gif = [ShatterGIF new];
  NSData *data = nil;
  gif.source = ShatterOpenPicture(input[@"path"], &data, error);
  if (!gif.source) return nil;
  gif.bytes = data;
  gif.url = [NSURL fileURLWithPath:input[@"path"]];
  size_t count = gif.source ? CGImageSourceGetCount(gif.source) : 0;
  if (!count || ![(__bridge NSString *)CGImageSourceGetType(gif.source) isEqual:UTTypeGIF.identifier])
    return ShatterFail(error, @"refused", @"Choose a readable GIF.");
  NSDictionary *first = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(gif.source, 0, NULL));
  gif.width = [first[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
  gif.height = [first[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
  if (!gif.width || !gif.height || (double)gif.width * gif.height > 32000000)
    return ShatterFail(error, @"refused", @"Choose a GIF with smaller frames.");
  NSMutableArray *starts = [NSMutableArray arrayWithCapacity:count];
  double elapsed = 0;
  for (size_t i = 0; i < count; i++) {
    @autoreleasepool {
      NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(gif.source, i, NULL));
      NSDictionary *timing = props[(__bridge NSString *)kCGImagePropertyGIFDictionary];
      double delay = [timing[(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime] doubleValue];
      if (!(delay > 0)) delay = [timing[(__bridge NSString *)kCGImagePropertyGIFDelayTime] doubleValue];
      [starts addObject:@(elapsed)];
      elapsed += delay > 0 ? delay : .1;
    }
  }
  if (!isfinite(elapsed) || elapsed > 3600.000001) return ShatterFail(error, @"refused", @"Choose a GIF lasting at most one hour.");
  gif.duration = elapsed;
  gif.starts = starts;
  return gif;
}

static size_t GIFIndex(ShatterGIF *gif, double at) {
  size_t start = 0, end = gif.starts.count;
  while (end - start > 1) {
    size_t middle = start + (end - start) / 2;
    if (gif.starts[middle].doubleValue <= at + 1e-9) start = middle;
    else end = middle;
  }
  return start;
}

static CGImageRef GIFImage(ShatterGIF *gif, size_t index, ShatterError error) {
  CGImageRef image = CGImageSourceCreateImageAtIndex(gif.source, index, NULL);
  if (!image) ShatterFail(error, @"failed", @"The GIF frame could not be decoded.");
  return image;
}

static NSNumber *GIFPlays(ShatterGIF *gif) {
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyProperties(gif.source, NULL));
  NSNumber *loops = properties[(__bridge NSString *)kCGImagePropertyGIFDictionary][(__bridge NSString *)kCGImagePropertyGIFLoopCount];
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

static NSDictionary *TrimGIFBlocks(ShatterGIF *gif, NSURL *out, NSUInteger first, NSUInteger stop, NSDictionary *input, ShatterError error) {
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
           @"w":@(gif.width),@"h":@(gif.height),@"duration":@(end-gif.starts[first].doubleValue),@"plays":GIFPlays(gif),@"bytes":@(data.length)};
}

static NSDictionary *GIFSequence(NSDictionary *input, ShatterGIF *gif, ShatterError error) {
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  NSArray *paths = input[@"paths"];
  NSUInteger first = 0, stop = paths.count;
  size_t w = [input[@"width"] unsignedIntegerValue], h = [input[@"height"] unsignedIntegerValue];
  CGRect crop = CGRectZero;
  NSNumber *plays = gif ? GIFPlays(gif) : input[@"plays"];
  double delay = [input[@"delay_ms"] doubleValue] / 1000;
  if (gif) {
    double start = [input[@"from"] doubleValue], end = input[@"to"] ? [input[@"to"] doubleValue] : gif.duration;
    if (!(start >= 0 && start < end && end <= gif.duration + 1e-9))
      return ShatterFail(error, @"usage", @"Choose start and end times inside the GIF, in seconds.");
    first = GIFIndex(gif, start);
    stop = first + 1;
    while (stop < gif.starts.count && gif.starts[stop].doubleValue < end - 1e-9) stop++;
    if (input[@"first"]) first = [input[@"first"] unsignedIntegerValue];
    if (input[@"last"]) stop = [input[@"last"] unsignedIntegerValue] + 1;
    if (first >= stop || stop > gif.starts.count)
      return ShatterFail(error, @"usage", @"Choose an inclusive range of GIF frames starting at zero.");
    if ([input[@"lossless"] boolValue]) return TrimGIFBlocks(gif,out,first,stop,input,error);
    if (input[@"crop"]) {
      NSDictionary *r = input[@"crop"];
      crop = CGRectMake([r[@"x"] doubleValue], [r[@"y"] doubleValue], [r[@"w"] doubleValue], [r[@"h"] doubleValue]);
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
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:100];
  double duration = 0;
  @try {
    if (dest && plays.integerValue != 1) {
      NSDictionary *options = @{(__bridge NSString *)kCGImagePropertyGIFDictionary:
          @{(__bridge NSString *)kCGImagePropertyGIFLoopCount:plays}};
      CGImageDestinationSetProperties(dest, (__bridge CFDictionaryRef)options);
    }
    for (NSUInteger i = first; i < stop; i++) @autoreleasepool {
      if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The GIF export was canceled.");
      if (until.timeIntervalSinceNow <= 0) return ShatterFail(error, @"timeout", @"Try a shorter GIF.");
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
        frame = GIFImage(gif, i, error);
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

static NSDictionary *GIFInfo(ShatterGIF *gif) {
  NSNumber *bytes = @(gif.bytes.length);
  return @{@"path":gif.url.path, @"w":@(gif.width), @"h":@(gif.height), @"duration":@(gif.duration),
           @"fps":@(gif.starts.count / gif.duration), @"frames":@(gif.starts.count), @"audio_tracks":@0,
           @"codec":@"gif", @"plays":GIFPlays(gif), @"bytes":bytes ?: @0};
}

static NSDictionary *Written(NSURL *out, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(@{@"path":out.path}, error);
  if (!movie) return nil;
  NSMutableDictionary *result = [Info(movie) mutableCopy];
  result[@"changed"] = @YES;
  return result;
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

static CMTime Seconds(double value) { return CMTimeMakeWithSeconds(value, 60000); }

static NSDictionary *Trim(NSDictionary *input, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  double start = [input[@"from"] doubleValue], duration = CMTimeGetSeconds(movie.duration);
  double end = input[@"to"] ? [input[@"to"] doubleValue] : duration;
  if (!(0 <= start && start < end && end <= duration)) return ShatterFail(error, @"usage", @"Choose start and end times inside the video, in seconds.");
  BOOL whole = [input[@"keep_encoding"] boolValue] && !input[@"from"] && !input[@"to"];
  AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:movie presetName:whole ? AVAssetExportPresetPassthrough : AVAssetExportPresetHighestQuality];
  if (![session.supportedFileTypes containsObject:AVFileTypeMPEG4]) return ShatterFail(error, @"refused", @"This video cannot be exported to MP4.");
  session.outputURL = out;
  session.outputFileType = AVFileTypeMPEG4;
  if (!whole) session.timeRange = CMTimeRangeFromTimeToTime(Seconds(start), Seconds(end));
  AVMutableMetadataItem *tool = [AVMutableMetadataItem metadataItem];
  tool.identifier = AVMetadataCommonIdentifierSoftware;
  tool.value = @"Shatter";
  session.metadata = @[tool];
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
  while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
    BOOL cancelled = ShatterFilmClientGone(input);
    if (cancelled || until.timeIntervalSinceNow <= 0) {
      [session cancelExport];
      return ShatterFail(error, cancelled ? @"refused" : @"timeout",
                         cancelled ? @"The video export was canceled." : @"The video operation took too long. Try a shorter clip.");
    }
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

static CGImageRef CopyFrame(AVAssetImageGenerator *frames, CMTime time, ShatterError error) {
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
  BOOL animation = GIFPath(input);
  ShatterGIF *gif = animation ? ReadGIF(input, error) : nil;
  AVURLAsset *movie = animation ? nil : ShatterReadMovie(input, error);
  if (!gif && !movie) return nil;
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  AVAssetImageGenerator *frames = movie ? Frames(movie) : nil;
  double duration = gif ? gif.duration : CMTimeGetSeconds(movie.duration);
  double at = [input[@"at"] doubleValue];
  if (input[@"index"]) {
    NSUInteger index = [input[@"index"] unsignedIntegerValue];
    if (!gif || index >= gif.starts.count) return ShatterFail(error, @"usage", @"Choose a frame in the GIF, starting at zero.");
    at = gif.starts[index].doubleValue;
  }
  if (!(at >= 0 && at < duration)) return ShatterFail(error, @"usage", @"Choose a frame time inside the video, in seconds.");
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
  for (int i = 0; i < count; i++) {
    double t = sheet ? duration * (fractions ? [fractions[i] doubleValue] : (i + .5) / count) : at;
    [times addObject:@(t)];
  }
  for (int i = 0; i < count; i++) {
    if (ShatterFilmClientGone(input)) {
      if (ctx) CGContextRelease(ctx);
      return ShatterFail(error, @"refused", @"The contact sheet or frame was canceled.");
    }
    double t = [times[i] doubleValue];
    CGImageRef frame = gif ? GIFImage(gif, GIFIndex(gif, t), error) : CopyFrame(frames, Seconds(t), error);
    if (gif && frame && width > 0 && CGImageGetWidth(frame) > (size_t)width) {
      size_t height = MAX(1, lround((double)CGImageGetHeight(frame) * width / CGImageGetWidth(frame)));
      CGContextRef scaled = Bitmap(NULL, width, height, 0);
      if (scaled) CGContextDrawImage(scaled, CGRectMake(0, 0, width, height), frame);
      CGImageRelease(frame);
      if (!scaled) {
        if (ctx) CGContextRelease(ctx);
        return ShatterFail(error, @"failed", @"Could not resize the GIF frame.");
      }
      frame = CGBitmapContextCreateImage(scaled);
      CGContextRelease(scaled);
    }
    if (!frame) {
      if (ctx) CGContextRelease(ctx);
      return nil;
    }
    if (!sheet && dry) {
      w = (int)CGImageGetWidth(frame);
      h = (int)CGImageGetHeight(frame);
      CGImageRelease(frame);
      break;
    }
    if (!sheet) {
      picture = frame;
      break;
    }
    if (!ctx) {
      w = (int)CGImageGetWidth(frame);
      h = (int)CGImageGetHeight(frame);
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
        NSDictionary *info = gif ? GIFInfo(gif) : Info(movie);
        NSString *summary = [NSString stringWithFormat:@"%@ × %@    %.2f s    %@    %.2f fps",
                              info[@"w"], info[@"h"], duration, info[@"codec"], [info[@"fps"] doubleValue]];
        if (gridWidth - 2 * margin < 210) summary = [NSString stringWithFormat:@"%@×%@", info[@"w"], info[@"h"]];
        CGFloat size = MIN(13, (gridWidth - 2 * margin - 8) / (summary.length * 0.62));
        Label(ctx, summary, margin + 4, gridHeight - margin - 22, size);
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
  if (dry) return @{@"path":out.path, @"w":@(w), @"h":@(h), @"dry":@YES, @"changed":@NO, @"times":times, @"frames":@(count)};
  if (ctx) {
    picture = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
  }
  if (!picture) return ShatterFail(error, @"failed", @"Could not make the picture.");
  BOOL jpeg = [input[@"encoding"] isEqual:@"jpeg"];
  NSData *data = ShatterEncodeImage(picture, jpeg ? UTTypeJPEG : UTTypePNG, jpeg ? (input[@"quality"] ?: @0.9) : nil);
  w = (int)CGImageGetWidth(picture);
  h = (int)CGImageGetHeight(picture);
  CGImageRelease(picture);
  if (!data) return ShatterFail(error, @"failed", @"Could not encode the picture.");
  if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The contact sheet or frame was canceled.");
  if (!ShatterWriteImageForRequest(data, out.path, NSDataWritingWithoutOverwriting, input, error)) return nil;
  return @{@"path":out.path, @"w":@(w), @"h":@(h), @"frames":@(count), @"times":times, @"changed":@YES, @"format":jpeg ? @"jpeg" : @"png"};
}

@interface ShatterWriter : NSObject
@property NSString *encoder;
@property AVAssetWriter *file;
@property AVAssetWriterInput *video;
@property AVAssetWriterInput *sound;
@property AVAssetWriterInput *microphone;
@property AVAssetWriterInputPixelBufferAdaptor *pixels;
@end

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
    if (live) {
      _file.movieFragmentInterval = CMTimeMake(1, 1);
      _file.initialMovieFragmentInterval = CMTimeMake(1, 4);
    }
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
      if (!live) _file.movieFragmentInterval = CMTimeMake(1, 1);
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
  if (!Wait(done, 30, error)) return NO;
  if (_file.status == AVAssetWriterStatusCompleted) return YES;
  *error = _file.error;
  return NO;
}
@end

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

static CVPixelBufferRef DrawVideoFrame(ShatterWriter *writer, double t, SHFrame draw) {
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
  BOOL drawn = draw(ctx,t);
  CGContextRelease(ctx);
  CVPixelBufferUnlockBaseAddress(frame, 0);
  if (!drawn) CVPixelBufferRelease(frame);
  return drawn ? frame : NULL;
}

static SHFrame DrawSample = ^(CGContextRef ctx, double t) {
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

NSDictionary *SHMovie(NSDictionary *input, NSSize size, SHFrame draw, ShatterError error) {
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  int fps = [input[@"fps"] ?: @30 intValue];
  double duration = [input[@"duration"] ?: @10 doubleValue];
  if (fps < 1 || fps > 120 || !(duration > 0 && duration <= 600))
    return ShatterFail(error, @"usage", @"Choose 1–120 fps and a sample up to 600 seconds long.");
  ShatterWriter *writer = [ShatterWriter new];
  if (![writer open:out width:size.width height:size.height fps:fps options:input live:NO error:error]) return nil;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
  for (int i = 0; i < ceil(duration * fps); i++) {
    while (!writer.video.readyForMoreMediaData && writer.file.status == AVAssetWriterStatusWriting && until.timeIntervalSinceNow > 0 && !ShatterFilmClientGone(input))
      [NSThread sleepForTimeInterval:.002];
    if (ShatterFilmClientGone(input)) {
      [writer.file cancelWriting];
      return ShatterFail(error, @"refused", @"The video export was canceled.");
    }
    if (!writer.video.readyForMoreMediaData || until.timeIntervalSinceNow <= 0) {
      *error = writer.file.error ?: ShatterRefusal(@"timeout", @"Timed out waiting for the video encoder.");
      [writer.file cancelWriting];
      return nil;
    }
    CVPixelBufferRef image;
    @autoreleasepool { image = DrawVideoFrame(writer, (double)i / fps, draw); }
    if (!image) *error = ShatterRefusal(@"failed", @"Could not draw a video frame.");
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

static NSDictionary *JoinVideo(NSDictionary *input, ShatterError error) {
  if ([input[@"format"] isEqual:@"gif"]) return GIFSequence(input, nil, error);
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  int w = [input[@"width"] intValue], h = [input[@"height"] intValue];
  BOOL dry = [input[@"dry"] boolValue];
  ShatterWriter *writer = [ShatterWriter new];
  if (!dry && ![writer open:out width:w height:h fps:30 options:@{} live:NO error:error]) return nil;
  CIContext *context = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO,kCIContextWorkingColorSpace:NSNull.null}];
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:115];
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
        AVAssetTrack *track = nil;
        for (AVAssetTrack *item in movie.tracks) if ([item.mediaType isEqual:AVMediaTypeVideo]) { track = item; break; }
        duration = CMTimeGetSeconds(movie.duration);
        CGSize size = track.naturalSize;
        if (!(size.width > 0 && size.height > 0 && size.width * size.height <= 36000000))
          return ShatterFail(error, @"refused", @"Choose videos up to 36 megapixels.");
        CGAffineTransform flip = CGAffineTransformMakeScale(1,-1);
        orientation = CGAffineTransformConcat(CGAffineTransformConcat(flip, track.preferredTransform), flip);
        NSError *cause = nil;
        reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
        if (!reader) { *error = cause; return nil; }
        frames = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:
            @{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA), (id)kCVPixelBufferIOSurfacePropertiesKey:@{}}];
        frames.alwaysCopiesSampleData = NO;
        if (![reader canAddOutput:frames]) return ShatterFail(error, @"refused", @"Cannot decode this video.");
        [reader addOutput:frames];
        if (!dry && ![reader startReading]) { *error = reader.error; return nil; }
      }
      if (!(duration > 0 && at + duration <= 3600)) return ShatterFail(error, @"usage", @"Join up to one hour at a time.");
      CMTime last = kCMTimeInvalid;
      id previous = nil;
      while (!dry) @autoreleasepool {
        if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The video export was canceled.");
        while (!writer.video.readyForMoreMediaData && writer.file.status == AVAssetWriterStatusWriting && until.timeIntervalSinceNow > 0)
          [NSThread sleepForTimeInterval:.002];
        if (!writer.video.readyForMoreMediaData || until.timeIntervalSinceNow <= 0) {
          *error = writer.file.error ?: ShatterRefusal(@"timeout", @"Try fewer clips.");
          return nil;
        }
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
          CMTime stamp = Seconds(at + (CMTIME_IS_VALID(last) ? t : 0));
          if (CMTIME_IS_VALID(last) && (CMTimeCompare(stamp,last) <= 0 || CMTimeCompare(stamp,Seconds(at+duration)) >= 0)) continue;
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
      if (previous && !ShatterWriteFrame(writer.video,(__bridge CVPixelBufferRef)previous,last,Seconds(at),error)) {
        if (!*error) *error = writer.file.error ?: ShatterRefusal(@"failed", @"Cannot write the last frame.");
        return nil;
      }
    }
    if (dry) return @{@"dry":@YES,@"changed":@NO,@"duration":@(at),@"w":@(w),@"h":@(h),@"audio_tracks":@0};
    if (![writer finish:Seconds(at) error:error]) return nil;
    return Written(out, error);
  } @finally {
    if (writer.file.status == AVAssetWriterStatusWriting) [writer.file cancelWriting];
  }
}

static NSDictionary *TrimGIF(NSDictionary *input, ShatterError error) {
  ShatterGIF *gif = ReadGIF(input, error);
  if (!gif) return nil;
  if ([input[@"format"] isEqual:@"gif"]) return GIFSequence(input, gif, error);
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  if (![out.pathExtension.lowercaseString isEqual:@"mp4"])
    return ShatterFail(error, @"usage", @"Give video trim a new MP4 path.");
  double start = [input[@"from"] doubleValue];
  double end = input[@"to"] ? [input[@"to"] doubleValue] : gif.duration;
  if (!(start >= 0 && start < end && end <= gif.duration + 1e-9 &&
        CMTimeCompare(Seconds(end - start), kCMTimeZero) > 0))
    return ShatterFail(error, @"usage", @"Choose start and end times inside the GIF, in seconds.");
  end = MIN(end, gif.duration);
  ShatterWriter *writer = [ShatterWriter new];
  int w = (int)((gif.width + 1) & ~1), h = (int)((gif.height + 1) & ~1);
  int fps = MAX(1, MIN(100, lround(gif.starts.count / gif.duration)));
  if (![writer open:out width:w height:h fps:fps options:@{} live:NO error:error]) return nil;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
  for (size_t i = GIFIndex(gif, start); i < gif.starts.count && gif.starts[i].doubleValue < end - 1e-9; i++) {
    while (!writer.video.readyForMoreMediaData && writer.file.status == AVAssetWriterStatusWriting && until.timeIntervalSinceNow > 0)
      [NSThread sleepForTimeInterval:.002];
    if (!writer.video.readyForMoreMediaData || until.timeIntervalSinceNow <= 0) {
      *error = writer.file.error ?: ShatterRefusal(@"timeout", @"Try a shorter GIF segment.");
      [writer.file cancelWriting];
      return nil;
    }
    @autoreleasepool {
      CGImageRef image = GIFImage(gif, i, error);
      CVPixelBufferRef frame = image ? DrawVideoFrame(writer, 0, ^(CGContextRef ctx, double t) {
        CGContextSetRGBFillColor(ctx, 0, 0, 0, 1);
        CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
        CGContextDrawImage(ctx, CGRectMake(0, h - gif.height, gif.width, gif.height), image);
        return YES;
      }) : NULL;
      if (image) CGImageRelease(image);
      BOOL ok = frame && [writer append:frame time:Seconds(MAX(0, gif.starts[i].doubleValue - start)) error:error];
      if (frame) CVPixelBufferRelease(frame);
      if (!ok) {
        [writer.file cancelWriting];
        return nil;
      }
    }
  }
  if (![writer finish:Seconds(end - start) error:error]) return nil;
  return Written(out, error);
}

static NSDictionary *Sample(NSDictionary *input, ShatterError error) {
  return SHMovie(input,NSMakeSize(640,360),DrawSample,error);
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
  AVAssetImageGenerator *generator = Frames(movie);
  generator.maximumSize = CGSizeMake(192,192);
  int frames = MIN(8,count);
  NSMutableData *storage = [NSMutableData dataWithLength:frames*96*96*sizeof(GIFColor)];
  GIFColor *samples = storage.mutableBytes;
  for (int i=0; i<frames; i++) {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The video export was canceled.");
    int index = frames == 1 ? 0 : i*(count-1)/(frames-1);
    CGImageRef picture = CopyFrame(generator, CMTimeMakeWithSeconds(from + duration*index/count,600000), error);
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
                          double from, double duration, NSDictionary *input, ShatterError error) {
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
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:10];
  while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
    BOOL canceled = ShatterFilmClientGone(input);
    if (!canceled && until.timeIntervalSinceNow > 0) continue;
    [frames cancelAllCGImageGeneration];
    return canceled ? ShatterFail(error, @"refused", @"The GIF export was canceled.")
                    : ShatterFail(error, @"timeout", @"The video took too long to read a batch of GIF frames.");
  }
  return batch;
}

static NSData *Animation(AVAsset *movie, double sourceFPS, int w, int h, int count, int ticks, double from, double duration,
                         NSUInteger limit, NSDictionary *input, NSData *table, int *written, NSDate *until, ShatterError error) {
  uint8_t header[] = {'G','I','F','8','9','a', w, w >> 8, h, h >> 8, 0x70, 0, 0,
      0x21, 0xff, 11, 'N','E','T','S','C','A','P','E','2','.','0', 3, 1, 0, 0, 0};
  NSMutableData *gif = [NSMutableData dataWithBytes:header length:sizeof(header)];
  AVAssetImageGenerator *frames = Frames(movie);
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
    if (until.timeIntervalSinceNow <= 0) return ShatterFail(error, @"timeout", @"Try a shorter video or smaller GIF.");
    int start = (int)llround((double)i * ticks / count);
    int end = (int)llround((double)(i + 1) * ticks / count);
    if (batchSize > 1 && i % batchSize == 0) {
      batch = nil;
      batch = GIFFrames(frames, i, MIN(i + batchSize, count), count, from, duration, input, error);
      if (!batch) return nil;
    }
    id frame = batch[i % batchSize];
    if (!frame || frame == NSNull.null) {
      CMTime at = CMTimeMake(llround((from + i * duration / count) * 600000), 600000);
      frame = CFBridgingRelease(CopyFrame(frames, at, error));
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

static NSDictionary *GIF(NSDictionary *input, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  NSURL *out = VideoURL(input, @"out", error);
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
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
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
      button.accessibilityValue = item[4];
      button.toolTip = [NSString stringWithFormat:@"%@ · %@",item[1],[item[4] boolValue] ? @"On" : @"Off"];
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
  if (_stopped) NSRectFill(NSMakeRect(floor(NSMidX(self.bounds)-36),17,10,10));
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
  _time.frame = NSMakeRect(floor(NSMidX(self.bounds)-20),12,68,20);
  _time.stringValue = message;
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
  __block NSBitmapImageRep *bitmap;
  [view.effectiveAppearance performAsCurrentDrawingAppearance:^{
    bitmap = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
  }];
  return CGImageRetain(bitmap.CGImage);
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

static void ShowMoveArea(NSString *session, CGRect bounds, CGRect display) {
  [movePanel orderOut:nil];
  movePanel = nil;
  if (CGRectIsEmpty(bounds) || ![bar.session isEqual:session] || !recordPanel.visible) return;
  CGFloat top = NSMaxY(NSScreen.screens.firstObject.frame);
  bounds.origin.y = top - CGRectGetMaxY(bounds);
  display.origin.y = top - CGRectGetMaxY(display);
  movePanel = [[NSPanel alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
      backing:NSBackingStoreBuffered defer:NO];
  movePanel.level = NSFloatingWindowLevel - 1;
  movePanel.collectionBehavior = recordPanel.collectionBehavior;
  movePanel.animationBehavior = NSWindowAnimationBehaviorNone;
  movePanel.hidesOnDeactivate = NO;
  movePanel.opaque = NO;
  movePanel.backgroundColor = NSColor.clearColor;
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
    recordPanel = [[NSPanel alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    recordPanel.hidesOnDeactivate = NO;
    recordPanel.movableByWindowBackground = YES;
    recordPanel.level = NSFloatingWindowLevel;
    recordPanel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
        NSWindowCollectionBehaviorIgnoresCycle;
    recordPanel.animationBehavior = NSWindowAnimationBehaviorNone;
    recordPanel.opaque = NO;
    recordPanel.backgroundColor = NSColor.clearColor;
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

static void CloseBar(NSString *session) {
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    if (bar && ![bar.session isEqual:session]) return;
    ShatterTrayRecording(nil, 0);
    ShowMoveArea(nil, CGRectZero, CGRectZero);
    [bar finish:@"Stopped"];
    if (bar.setup) [recordPanel orderOut:nil];
    else SHStopBar(recordPanel);
    recordPanel = nil;
    bar = nil;
  });
}

static NSDictionary *BarShot(NSDictionary *input, ShatterError error) {
  if (!bar) return ShatterFail(error, @"not-running", @"Start a recording first.");
  NSURL *out = VideoURL(input, @"out", error);
  if (!out) return nil;
  NSAppearance *previous = bar.appearance;
  __block NSBitmapImageRep *bitmap;
  @try {
    if (input[@"theme"]) bar.appearance = [NSAppearance appearanceNamed:[input[@"theme"] isEqual:@"light"] ? NSAppearanceNameAqua : NSAppearanceNameDarkAqua];
    [bar.effectiveAppearance performAsCurrentDrawingAppearance:^{
      bitmap = [bar bitmapImageRepForCachingDisplayInRect:bar.bounds];
      [bar cacheDisplayInRect:bar.bounds toBitmapImageRep:bitmap];
    }];
  } @finally { bar.appearance = previous; }
  NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
  NSError *cause = nil;
  if (![png writeToURL:out options:NSDataWritingWithoutOverwriting error:&cause]) { *error = cause; return nil; }
  NSMutableArray *keys = [NSMutableArray array];
  NSMutableArray *disabled = [NSMutableArray array];
  NSMutableDictionary *titles = [NSMutableDictionary dictionary];
  for (NSView *view in [bar.subviews sortedArrayUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
    return [@(NSMinX(a.frame)) compare:@(NSMinX(b.frame))];
  }]) {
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
}

static dispatch_queue_t recorderQueue;
static NSDictionary *setupState;
static NSDictionary *lastRecording;
static NSDictionary *recordTrace;

static uint32_t MouseDowns(void) {
  return CGEventSourceCounterForEventType(kCGEventSourceStateCombinedSessionState, kCGEventLeftMouseDown)
       + CGEventSourceCounterForEventType(kCGEventSourceStateCombinedSessionState, kCGEventRightMouseDown)
       + CGEventSourceCounterForEventType(kCGEventSourceStateCombinedSessionState, kCGEventOtherMouseDown);
}

static CMTime HostTime(void) { return CMClockGetTime(CMClockGetHostTimeClock()); }

@interface ShatterAudioTap : NSObject
- (BOOL)start:(void (^)(CMSampleBufferRef, CMTime))receive error:(ShatterError)error;
- (void)stop;
@end

@implementation ShatterAudioTap {
  AudioObjectID _tap;
  AudioObjectID _device;
  AudioDeviceIOProcID _callback;
  BOOL _running;
}

- (void)stop {
  if (_running) {
    AudioDeviceStop(_device, _callback);
    _running = NO;
  }
}

- (void)dealloc {
  [self stop];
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
  AudioStreamBasicDescription pcm;
  size = sizeof(pcm);
  property.mSelector = kAudioTapPropertyFormat;
  CMAudioFormatDescriptionRef format = NULL;
  if (AudioObjectGetPropertyData(_tap, &property, 0, NULL, &size, &pcm) || !pcm.mBytesPerFrame ||
      CMAudioFormatDescriptionCreate(NULL, &pcm, 0, NULL, 0, NULL, NULL, &format))
    return ShatterFail(error, @"failed", @"Could not read the system audio format.");
  id formatOwner = CFBridgingRelease(format);
  UInt32 stride = pcm.mBytesPerFrame;
  dispatch_queue_t audioQueue = dispatch_queue_create("si.wlkr.shatter.audio", DISPATCH_QUEUE_SERIAL);
  dispatch_semaphore_t pending = dispatch_semaphore_create(8);
  OSStatus made = AudioDeviceCreateIOProcIDWithBlock(&_callback, _device, audioQueue,
      ^(const AudioTimeStamp *now, const AudioBufferList *input, const AudioTimeStamp *time,
        AudioBufferList *output, const AudioTimeStamp *outputTime) {
    if (!input->mNumberBuffers || !(time->mFlags & kAudioTimeStampHostTimeValid) ||
        dispatch_semaphore_wait(pending, DISPATCH_TIME_NOW)) return;
    CMTime stamp = CMClockMakeHostTimeFromSystemUnits(time->mHostTime);
    CMItemCount frames = input->mBuffers[0].mDataByteSize / stride;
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
@end

@interface ShatterRecording : NSObject <SCStreamDelegate, SCStreamOutput, AVCaptureAudioDataOutputSampleBufferDelegate> {
  CVPixelBufferRef _latest;
  CMTime _origin;
  CMTime _pauseTime;
  CMTime _resumeTime;
  double _started;
  double _nextPermissionCheck;
  double _limit;
  int _fps;
  int64_t _next;
  int64_t _frames;
  int64_t _samples;
  BOOL _audioOnly;
  BOOL _sample;
  BOOL _muted;
  BOOL _firstMovedFrame;
  ShatterAudioTap *_audioTap;
  AVCaptureSession *_voice;
  AVCaptureAudioDataOutput *_voiceOutput;
  BOOL _paused;
  BOOL _finishing;
  BOOL _starting;
  BOOL _stopRequested;
  BOOL _discard;
  BOOL _restart;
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
@property dispatch_source_t timer;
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
  if (!Wait(done, 5, error)) return nil;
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
  if (device) config.microphoneCaptureDeviceID = device;
  config.queueDepth = 4;
  config.shouldBeOpaque = YES;
  _config = config;
  _stream = [[SCStream alloc] initWithFilter:filter configuration:config delegate:self];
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
    if (_stream && !_audioOnly) _downs = MouseDowns();
  }
  _paused = pause;
  _shownSecond = -1;
  [self refreshBar];
  return [self state:YES];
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
    CGDirectDisplayID display = [_location[@"display"] unsignedIntValue];
    if (!CGDisplayIsActive(display) || !CGRectEqualToRect(CGDisplayBounds(display), _displayFrame) ||
        CGDisplayPixelsWide(display) != _displayPixelsWide || CGDisplayPixelsHigh(display) != _displayPixelsHigh) {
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
    if (!Wait(done,4,error)) {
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
    CloseBar(_identifier);
    lastRecording = @{@"state":@"idle",@"recording":_identifier,@"changed":@YES,@"active":@NO,@"cancelled":@YES};
    current = nil;
    return lastRecording;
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
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    if (bar && ![bar.session isEqual:self.identifier]) return;
    ShatterTrayRecording(nil,0);
    ShowMoveArea(nil,CGRectZero,CGRectZero);
    [bar finish:@"Saving"];
  });
  double duration = [self elapsed];
  _movedAt = kCMTimeInvalid;
  if (_timer) {
    dispatch_source_cancel(_timer);
    _timer = nil;
  }
  [self stopStream];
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
      } else if ([self.writer finish:Seconds(MAX(duration, 1. / self->_fps)) error:&issue]) {
        result = self->_audioOnly ? WrittenAudio(self.url, &issue) : Written(self.url, &issue);
        if (result && self.options[@"gif_out"] && !reason) {
          NSMutableDictionary *gif = [self.options mutableCopy];
          gif[@"path"] = self.url.path;
          gif[@"out"] = self.options[@"gif_out"];
          gif[@"fps"] = self.options[@"gif_fps"] ?: @(MIN(15, self->_fps));
          NSDictionary *animation = GIF(gif, &issue);
          if (animation) result = animation;
          else if (!issue) issue = ShatterRefusal(@"failed", @"Could not finish the GIF.");
        }
      }
    } @catch (NSException *exception) {
      issue = ShatterRefusal(@"failed", @"Could not finish writing the recording.");
    }
    if (!result && (self->_audioOnly ? self->_samples > 0 : self->_frames > 0)) {
      NSError *unreadable = nil;
      result = self->_audioOnly ? WrittenAudio(self.url, &unreadable) : Written(self.url, &unreadable);
      if (result && !issue && !reason) issue = ShatterRefusal(@"failed", @"Only the written fragments of this take could be kept.");
    }
    NSMutableDictionary *report = [state mutableCopy];
    [report addEntriesFromDictionary:self.location ?: @{}];
    if (result) [report addEntriesFromDictionary:result];
    else report[@"path"] = self.url.path;
    if (self.options[@"gif_out"] && [report[@"path"] isEqual:self.url.path]) report[@"format"] = @"mp4";
    report[@"state"] = result ? @"saving" : @"failed";
    report[@"temporary"] = self.options[@"temporary"] ?: @NO;
    report[@"preview"] = self.options[@"front"] ?: @NO;
    if (issue || reason || !result) {
      NSError *problem = RecordProblem(issue ?: reason);
      NSString *code = [@[@"refused", @"timeout", @"conflict", @"permission"] containsObject:problem.domain] ? problem.domain : @"failed";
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
      if (!result) CloseBar(self.identifier);
      if (self->_restart && self.options[@"start_request"]) report[@"restart"] = self.options[@"start_request"];
      ShatterEmit(@"record.ended", report);
    });
  });
}

- (CVPixelBufferRef)copyFrame:(double)seconds {
  BOOL highlight = [_options[@"highlight"] boolValue] && _highlightPoint.x >= 0;
  if (_stream && !highlight) return CVPixelBufferRetain(_latest);
  if (!_stream && !highlight && !_options[@"w"]) return DrawVideoFrame(_writer,seconds,DrawSample);
  return DrawVideoFrame(_writer,seconds,^BOOL(CGContextRef ctx,double t) {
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
      DrawSample(ctx,t);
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

- (void)tick {
  if (_finishing) return;
  double now = NSProcessInfo.processInfo.systemUptime;
  if (!_sample && now >= _nextPermissionCheck) {
    _nextPermissionCheck = now + 1;
    if (_stream && !CGPreflightScreenCaptureAccess()) {
      [self end:ScreenPermission()];
      return;
    }
    if (_writer.microphone && [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] != AVAuthorizationStatusAuthorized) {
      [self end:MicrophonePermission()];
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
  if (_paused) return;
  if (!CMTIME_IS_VALID(_origin) || (!_audioOnly && _stream && !_latest)) {
    if (now - _started > 8)
      [self end:ShatterRefusal(@"timeout", _audioOnly ? @"No audio arrived." : @"No screen frame arrived. Check the selected display or window.")];
    return;
  }
  double elapsed = [self elapsed];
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
  if (_limit > 0 && elapsed >= _limit && (_audioOnly ? _samples > 0 : _next >= ceil(_limit * _fps))) {
    [self end:nil];
    return;
  }
  [self refreshBar];
  if (_audioOnly) {
    if (!_samples && now - _started > 8) [self end:ShatterRefusal(@"timeout", @"No audio arrived.")];
    return;
  }
  [self samplePointer:elapsed];
  int64_t tick = floor(elapsed * _fps);
  if (_limit > 0) tick = MIN(tick, (int64_t)ceil(_limit * _fps) - 1);
  if (!_writer.video.readyForMoreMediaData) {
    if (elapsed - (double)_next / _fps > 8 || (!_frames && NSProcessInfo.processInfo.systemUptime - _started > 8))
      [self end:ShatterRefusal(@"timeout", @"The video encoder stopped accepting frames.")];
    return;
  }
  if (tick < _next) return;
  int64_t index = _sample || _firstMovedFrame || !_frames ? _next : tick;
  CVPixelBufferRef image = [self copyFrame:(double)index / _fps];
  NSError *failure = nil;
  BOOL ok = image && [_writer append:image time:CMTimeMake(index, _fps) error:&failure];
  if (image) CVPixelBufferRelease(image);
  if (!ok) {
    [self end:failure ?: ShatterRefusal(@"failed", @"Could not make a video frame.")];
    return;
  }
  _frames++;
  _firstMovedFrame = NO;
  _next = index + 1;
}

- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
  if (_stopRequested || _finishing || current != self || stream != _stream || !CMSampleBufferDataIsReady(sample)) return;
  if (!ShatterCallback(^{ [self receiveStreamSample:sample type:type]; }))
    [self end:ShatterRefusal(@"failed", @"Could not process the capture sample.")];
}

- (void)receiveStreamSample:(CMSampleBufferRef)sample type:(SCStreamOutputType)type {
  if (_paused && (type != SCStreamOutputTypeScreen || !CMTIME_IS_VALID(_movedAt))) return;
  CMTime stamp = CMSampleBufferGetPresentationTimeStamp(sample);
  if (!CMTIME_IS_NUMERIC(stamp) || (CMTIME_IS_VALID(_resumeTime) && CMTimeCompare(stamp, _resumeTime) < 0)) return;
  if (type == SCStreamOutputTypeScreen) {
    if (CMTIME_IS_VALID(_movedAt) && CMTimeCompare(stamp,_movedAt) < 0) return;
    NSArray *attachments = (__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample, false);
    NSNumber *status = attachments.firstObject[SCStreamFrameInfoStatus];
    if (!status || status.integerValue != SCFrameStatusComplete) return;
    CVPixelBufferRef frame = CMSampleBufferGetImageBuffer(sample);
    if (!frame || CVPixelBufferGetWidth(frame) != (size_t)_pixels.width ||
        CVPixelBufferGetHeight(frame) != (size_t)_pixels.height) return;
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
  if (current != self || output != _voiceOutput) return;
  CMClockRef clock = _voice.synchronizationClock;
  CMTime time = CMSampleBufferGetPresentationTimeStamp(sample);
  if (clock) time = CMSyncConvertTime(time, clock, CMClockGetHostTimeClock());
  CMTime stamp = time;
  if (!ShatterCallback(^{ [self appendAudio:sample stamp:stamp track:self.writer.microphone]; }))
    [self end:ShatterRefusal(@"failed", @"Could not process the microphone sample.")];
}

- (void)appendAudio:(CMSampleBufferRef)sample stamp:(CMTime)stamp track:(AVAssetWriterInput *)track {
  if (_stopRequested || _starting || _finishing || _paused || CMTIME_IS_VALID(_movedAt) || !CMTIME_IS_NUMERIC(stamp) ||
      (CMTIME_IS_VALID(_resumeTime) && CMTimeCompare(stamp, _resumeTime) < 0)) return;
  if (_audioOnly && !CMTIME_IS_VALID(_origin)) _origin = stamp;
  if (!CMTIME_IS_VALID(_origin) || CMTimeCompare(stamp, _origin) < 0) return;
  if (!track.readyForMoreMediaData) return;
  CMSampleTimingInfo timing;
  if (CMSampleBufferGetSampleTimingInfo(sample, 0, &timing) != noErr) return;
  timing.presentationTimeStamp = CMTimeSubtract(stamp, _origin);
  timing.decodeTimeStamp = kCMTimeInvalid;
  CMSampleBufferRef audio = NULL;
  if (CMSampleBufferCreateCopyWithNewTiming(NULL, sample, 1, &timing, &audio) != noErr) return;
  BOOL ok = NO;
  @try { ok = [track appendSampleBuffer:audio]; }
  @finally { CFRelease(audio); }
  if (ok) _samples += CMSampleBufferGetNumSamples(sample);
  else [self end:_writer.file.error ?: ShatterRefusal(@"failed", @"Could not record the audio track.")];
}

- (void)streamDidBecomeInactive:(SCStream *)stream {
  dispatch_async(recorderQueue, ^{
    if (current != self || stream != self.stream || !self.options[@"window"]) return;
    NSError *missing = ShatterRefusal(@"not-found", @"The window closed before recording began.");
    if (self->_starting) self->_startupFailure = missing;
    else [self end:self->_frames ? nil : missing];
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
        reason = self.options[@"window"] && self->_frames ? nil : ShatterRefusal(@"not-found", @"The recording source is no longer available.");
    }
    if (self->_starting) self->_startupFailure = reason;
    else [self end:reason];
  });
}

- (void)countDown {
  if (current != self || !_countdown) return;
  int remaining = --_countdown;
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    if ([bar.session isEqual:self.identifier]) bar.time.stringValue = remaining ? [NSString stringWithFormat:@"Start in %d",remaining] : @"Starting";
  });
  if (remaining) return;
  dispatch_source_cancel(_timer);
  _timer = nil;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSError *failure = nil;
    [self begin:self.options error:&failure];
  });
}

- (NSDictionary *)start:(NSDictionary *)options error:(ShatterError)error {
  _options = options;
  _audioOnly = [options[@"format"] isEqual:@"m4a"];
  _sample = [options[@"source"] isEqual:@"sample"];
  _identifier = NSUUID.UUID.UUIDString;
  _fps = [options[@"fps"] ?: @30 intValue];
  _limit = [options[@"duration"] doubleValue];
  _url = VideoURL(options, @"out", error);
  if (!_url) return nil;
  if (_fps < 1 || _fps > 120 || _limit < 0 || !isfinite(_limit))
    return ShatterFail(error, @"usage", @"Use 1–120 fps and a positive duration.");
  for (NSString *key in @[@"controls", @"system_audio", @"microphone"]) {
    if (options[key] && ![options[key] isKindOfClass:NSNumber.class])
      return ShatterFail(error, @"usage", @"Use true or false for recording controls and audio.");
  }
  __block BOOL reserved = NO;
  __block BOOL cancelled = NO;
  __block BOOL expired = NO;
  __block NSDictionary *waiting;
  int seconds = [options[@"countdown"] intValue];
  if (seconds < 0 || seconds > 30) return ShatterFail(error, @"usage", @"Use a countdown from 0 to 30 seconds.");
  dispatch_sync(recorderQueue, ^{
    if (options[@"setup_id"] && ![setupState[@"recording"] isEqual:options[@"setup_id"]]) {
      expired = YES;
      return;
    }
    if (setupState && !options[@"setup_id"]) return;
    BOOL saving = [lastRecording[@"state"] isEqual:@"saving"];
    BOOL replacing = options[@"prior"] && saving && [lastRecording[@"recording"] isEqual:options[@"prior"]];
    if (replacing && ![lastRecording[@"restart_pending"] boolValue]) {
      cancelled = YES;
      return;
    }
    if (!current && (options[@"prior"] ? replacing : !saving)) {
      if (replacing) {
        recordTrace = nil;
        CloseBar(options[@"prior"]);
      }
      if (setupState) {
        CloseBar(setupState[@"recording"]);
        setupState = nil;
      }
      self->_starting = YES;
      current = self;
      reserved = YES;
      ShatterAfter(DISPATCH_TIME_NOW, ^{ ShatterTrayRecording(self.identifier, 0); });
      if (seconds) {
        if ([options[@"controls"] ?: @YES boolValue] && NSApp && !StartBar(self.identifier, ![options[@"source"] isEqual:@"sample"], options)) {
          current = nil;
          CloseBar(self.identifier);
          return;
        }
        self->_countdown = seconds;
        ShatterAfter(DISPATCH_TIME_NOW, ^{
          if ([bar.session isEqual:self.identifier]) bar.time.stringValue = [NSString stringWithFormat:@"Start in %d",seconds];
        });
        self.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, recorderQueue);
        dispatch_source_set_timer(self.timer, dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC), NSEC_PER_SEC, NSEC_PER_MSEC);
        dispatch_source_set_event_handler(self.timer, ^{ [self countDown]; });
        dispatch_resume(self.timer);
        waiting = [self state:YES];
      }
    }
  });
  if (expired) return ShatterFail(error, @"conflict", @"Those controls have closed.");
  if (cancelled) return @{@"cancelled":@YES,@"changed":@NO};
  if (!reserved) return ShatterFail(error, @"busy", @"Stop the current recording and wait for it to finish.");
  if (seconds) return waiting ?: ShatterFail(error, @"failed", @"Could not create the countdown.");
  return [self begin:options error:error];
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
        CloseBar(self.identifier);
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
  BOOL sample = [options[@"source"] isEqual:@"sample"];
  int w = [options[@"sample_width"] ?: @640 intValue], h = w * 9 / 16;
  if (!sample && !_audioOnly) {
    SCStreamConfiguration *config = [self configure:error];
    if (!config) return NO;
    w = (int)config.width;
    h = (int)config.height;
  } else if (sample) {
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
  if (_audioOnly && !sample) return [self startAudio:error];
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
    if (!Wait(done, 8, error)) return NO;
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
      if (!take || current != take) return;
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
  else if (!_audioOnly) _downs = MouseDowns();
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

static void OpenRecorder(void) {
  dispatch_queue_attr_t work = dispatch_queue_attr_make_with_autorelease_frequency(DISPATCH_QUEUE_SERIAL, DISPATCH_AUTORELEASE_FREQUENCY_WORK_ITEM);
  recorderQueue = dispatch_queue_create("si.wlkr.shatter.record", work);
  ShatterRegister(@"record.inputs", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *device = input[@"microphone_id"];
    if (!device) return ShatterRecordingInputs();
    if (!ConnectedMicrophone(device)) return ShatterFail(error, @"not-found", @"Choose a connected microphone from record inputs.");
    return @{@"connected":@YES};
  });
  ShatterRegisterMain(@"record.shot", ^NSDictionary *(NSDictionary *input, ShatterError error) { return BarShot(input, error); });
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
    if (input[@"recording"] && ![current.identifier isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"That recording ended.");
    if (!current) return ShatterFail(error, @"not-running", @"Start a recording first.");
    return [current moveArea:input error:error];
  });
  RecordOp(@"record.pause", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (input[@"recording"] && ![current.identifier isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"That recording ended.");
    if (!current) return ShatterFail(error, @"not-running", @"Start a recording first.");
    if ([current isStarting])
      return ShatterFail(error, @"busy", @"Wait for the recording to finish starting.");
    return [current pause:[input[@"paused"] ?: @YES boolValue]];
  });
  RecordOp(@"record.stop", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (setupState) {
      if (input[@"recording"] && ![setupState[@"recording"] isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"Those controls have closed.");
      if (![input[@"ask"] isEqual:@"record.stop"]) return ShatterFail(error, @"busy", @"Start the recording first.");
      NSString *identifier = setupState[@"recording"];
      setupState = nil;
      CloseBar(identifier);
      lastRecording = @{@"state":@"idle",@"recording":identifier,@"active":@NO,@"changed":@YES,@"cancelled":@YES};
      return lastRecording;
    }
    BOOL restart = [input[@"ask"] isEqual:@"record.restart"];
    if (restart || [input[@"ask"] isEqual:@"record.discard"]) {
      if (input[@"recording"] && ![current.identifier isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"That recording ended.");
      if (!current) return ShatterFail(error, @"not-running", @"Start a recording first.");
      return [current finishTake:restart dry:[input[@"dry"] boolValue] error:error];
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
    if (input[@"recording"] && ![current.identifier isEqual:input[@"recording"]]) return ShatterFail(error, @"conflict", @"That recording ended.");
    if (!current) return @{@"changed":@NO, @"state":lastRecording[@"state"] ?: @"idle"};
    return [current stop];
  });
  RecordOp(@"record.trace", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return [lastRecording[@"recording"] isEqual:input[@"recording"]] ? recordTrace ?: @{} : @{};
  });
  RecordOp(@"record.saved", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![lastRecording[@"recording"] isEqual:input[@"recording"]]) return @{@"changed":@NO};
    if ([lastRecording[@"state"] isEqual:@"saving"]) CloseBar(input[@"recording"]);
    recordTrace = nil;
    NSMutableDictionary *completed = [input mutableCopy];
    [completed removeObjectForKey:@"event"];
    [completed removeObjectForKey:@"temporary"];
    [completed removeObjectForKey:@"preview"];
    [completed removeObjectForKey:@"completion_code"];
    [completed removeObjectForKey:@"completion_error"];
    [completed removeObjectForKey:@"restart"];
    [completed removeObjectForKey:@"restart_pending"];
    if (completed[@"capture"] || [completed[@"format"] isEqual:@"m4a"] || [completed[@"discard"] boolValue]) [completed removeObjectForKey:@"movie"];
    lastRecording = completed;
    return @{@"changed":@YES};
  });
}

void ShatterOpenRecord(void) {
  OpenRecorder();
  ShatterRegister(@"video.join", ^NSDictionary *(NSDictionary *input, ShatterError error) { return JoinVideo(input, error); });
  ShatterRegister(@"video.gif", ^NSDictionary *(NSDictionary *input, ShatterError error) { return GIF(input, error); });
  ShatterRegister(@"video.info", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (GIFPath(input)) {
      ShatterGIF *gif = ReadGIF(input, error);
      return gif ? GIFInfo(gif) : nil;
    }
    AVURLAsset *movie = ShatterReadMovie(input, error);
    return movie ? Info(movie) : nil;
  });
  ShatterRegister(@"video.frame", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Pictures(input, NO, error); });
  ShatterRegister(@"video.sheet", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Pictures(input, YES, error); });
  ShatterRegister(@"video.trim", ^NSDictionary *(NSDictionary *input, ShatterError error) { return GIFPath(input) ? TrimGIF(input, error) : Trim(input, error); });
  ShatterRegister(@"video.sample", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Sample(input, error); });
}
