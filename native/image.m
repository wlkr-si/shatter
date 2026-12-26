#import "image.h"
#import <CommonCrypto/CommonDigest.h>
#import "src/webp/encode.h"
#import "src/webp/mux.h"
#import <zlib.h>
#import <copyfile.h>
#import <fcntl.h>
#import <libkern/OSByteOrder.h>
#import <sys/stat.h>
#import <unistd.h>

static NSString *InputPath(NSDictionary *input) {
  return input[@"path"] ?: input[@"in"] ?: input[@"source"];
}

static NSString *Format(NSString *extension) {
  NSString *name = extension.lowercaseString;
  if ([name isEqual:@"jpg"]) return @"jpeg";
  if ([name isEqual:@"tif"]) return @"tiff";
  if ([name isEqual:@"heif"]) return @"heic";
  return name;
}

static NSDictionary *PictureTypes(void) {
  return @{@"png": UTTypePNG.identifier, @"jpeg": UTTypeJPEG.identifier, @"heic": UTTypeHEIC.identifier,
           @"tiff": UTTypeTIFF.identifier, @"gif": UTTypeGIF.identifier, @"webp": UTTypeWebP.identifier,
           @"avif": @"public.avif", @"apng": UTTypePNG.identifier};
}

static NSArray *Writers(void) {
  static NSArray *types;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ types = CFBridgingRelease(CGImageDestinationCopyTypeIdentifiers()); });
  return types;
}

static BOOL CanWrite(NSString *format) {
  NSString *type = PictureTypes()[format];
  return type && ([format isEqual:@"webp"] || [Writers() containsObject:type]);
}

NSDictionary *ShatterPictureOptions(NSDictionary *input, BOOL thumb, ShatterError error) {
  NSString *out = input[@"out"];
  if (!ShatterPath(out)) return ShatterFail(error, @"usage", @"Give an output path.");
  id requested = input[@"format"] ?: (out.pathExtension.length ? out.pathExtension : (thumb ? @"jpeg" : @"png"));
  if (![requested isKindOfClass:NSString.class]) return ShatterFail(error, @"usage", @"Give a picture format.");
  NSString *format = Format(requested);
  if (!PictureTypes()[format]) return ShatterFail(error, @"usage", @"Run image formats for available formats.");
  if (!CanWrite(format)) return ShatterFail(error, @"refused", [NSString stringWithFormat:@"This Mac cannot write %@ pictures.", format]);
  NSNumber *option = input[@"quality"] ?: @0.9;
  if (![option isKindOfClass:NSNumber.class])
    return ShatterFail(error, @"usage", @"Give a numeric quality.");
  double quality = option.doubleValue;
  if (quality > 1) quality /= 100;
  NSNumber *dimension = input[@"max"] ?: input[@"size"] ?: (thumb ? @400 : @0);
  NSInteger limit = [dimension isKindOfClass:NSNumber.class] ? dimension.integerValue : -1;
  if (quality < 0 || quality > 1 || !isfinite(quality) || limit < (thumb ? 1 : 0) || limit > 32768)
    return ShatterFail(error, @"usage", @"Use quality 0 to 100 and a size between 1 and 32768.");
  NSNumber *budget = input[@"max_bytes"];
  if (budget && (![budget isKindOfClass:NSNumber.class] || !isfinite(budget.doubleValue) ||
                 budget.doubleValue < 1 || budget.doubleValue > 2147483647 ||
                 budget.doubleValue != budget.unsignedIntegerValue))
    return ShatterFail(error, @"usage", @"Give a positive whole byte limit up to 2147483647.");
  NSNumber *lossless = input[@"lossless"] ?: @NO, *optimize = input[@"optimize_png"] ?: @NO;
  if (CFGetTypeID((__bridge CFTypeRef)lossless) != CFBooleanGetTypeID() ||
      CFGetTypeID((__bridge CFTypeRef)optimize) != CFBooleanGetTypeID())
    return ShatterFail(error, @"usage", @"Use true or false for lossless and optimize_png.");
  if (lossless.boolValue && ![format isEqual:@"webp"])
    return ShatterFail(error, @"usage", @"Use lossless with WebP.");
  BOOL keep = [input[@"profile"] isEqual:@"source"] || [input[@"preserve"] boolValue];
  return @{@"path": out, @"format": format, @"quality": @(quality), @"max": @(limit),
           @"keep": @(keep), @"lossless": lossless, @"optimize_png": optimize, @"max_bytes": budget ?: @0};
}

static CGImageSourceRef OpenPicture(NSString *path, ShatterError error) {
  if (!ShatterPath(path)) {
    *error = ShatterRefusal(@"usage", @"Give the path of a picture.");
    return NULL;
  }
  if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
    *error = ShatterRefusal(@"not-found", @"The picture was not found.");
    return NULL;
  }
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!source) *error = ShatterRefusal(@"failed", @"ImageIO could not open this picture.");
  return source;
}

static NSDictionary *PictureInfo(CGImageSourceRef source, ShatterError error) {
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  NSNumber *w = properties[(__bridge NSString *)kCGImagePropertyPixelWidth];
  NSNumber *h = properties[(__bridge NSString *)kCGImagePropertyPixelHeight];
  if (w.integerValue <= 0 || h.integerValue <= 0) return ShatterFail(error, @"failed", @"The file has no readable picture.");
  NSInteger orientation = [properties[(__bridge NSString *)kCGImagePropertyOrientation] integerValue];
  BOOL swap = orientation >= 5 && orientation <= 8;
  NSString *type = (__bridge NSString *)CGImageSourceGetType(source);
  return @{@"w": swap ? h : w, @"h": swap ? w : h,
           @"format": Format([UTType typeWithIdentifier:type].preferredFilenameExtension) ?: type,
           @"profile": properties[(__bridge NSString *)kCGImagePropertyProfileName] ?: @"",
           @"alpha": properties[(__bridge NSString *)kCGImagePropertyHasAlpha] ?: @NO,
           @"orientation": @(orientation ?: 1), @"frames": @(CGImageSourceGetCount(source))};
}

static CGImageRef Decode(CGImageSourceRef source, NSInteger limit, ShatterError error) {
  NSDictionary *info = PictureInfo(source, error);
  if (!info || !ShatterPictureFits(source, error)) return NULL;
  NSInteger w = [info[@"w"] integerValue], h = [info[@"h"] integerValue];
  double ratio = limit ? MIN(1, limit / (double)MAX(w, h)) : 1;
  if (limit < 0 || ceil(w * ratio) * ceil(h * ratio) > 134217728) {
    *error = ShatterRefusal(@"refused", @"Choose a smaller picture or thumbnail size.");
    return NULL;
  }
  CGImageRef image;
  if ([info[@"orientation"] integerValue] == 1 && (!limit || MAX(w, h) <= limit)) {
    image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
  } else {
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                              (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                              (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(limit ? MIN(limit, MAX(w, h)) : MAX(w, h))};
    image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
  }
  if (!image) *error = ShatterRefusal(@"failed", @"ImageIO could not read the pixels.");
  return image;
}

static CGImageRef Normalize(CGImageRef image, size_t w, size_t h, BOOL opaque, BOOL keepProfile, ShatterError error) {
  CGColorSpaceRef space = CGImageGetColorSpace(image);
  BOOL rgb = keepProfile && space && CGColorSpaceGetModel(space) == kCGColorSpaceModelRGB;
  space = rgb ? CGColorSpaceRetain(space) : CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef canvas = CGBitmapContextCreate(NULL, w, h, 8, 0, space, kCGBitmapByteOrder32Big |
      (opaque ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast));
  CGColorSpaceRelease(space);
  if (!canvas) {
    ShatterFail(error, @"failed", @"Could not allocate the picture.");
    return NULL;
  }
  CGRect bounds = CGRectMake(0, 0, w, h);
  if (opaque) {
    CGContextSetRGBFillColor(canvas, 1, 1, 1, 1);
    CGContextFillRect(canvas, bounds);
  }
  CGContextSetInterpolationQuality(canvas, kCGInterpolationHigh);
  CGContextDrawImage(canvas, bounds, image);
  CGImageRef pixels = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  if (!pixels) ShatterFail(error, @"failed", @"Could not prepare the picture.");
  return pixels;
}

static BOOL ImportWebP(CGImageRef image, WebPPicture *picture) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  NSMutableData *data = [NSMutableData dataWithLength:w * h * 4];
  CGColorSpaceRef space = CGImageGetColorSpace(image);
  CGContextRef canvas = CGBitmapContextCreate(data.mutableBytes, w, h, 8, w * 4, space,
      kCGBitmapByteOrder32Big | kCGImageAlphaPremultipliedLast);
  if (!canvas) return NO;
  CGContextSetBlendMode(canvas, kCGBlendModeCopy);
  CGContextDrawImage(canvas, CGRectMake(0, 0, w, h), image);
  CGContextRelease(canvas);
  uint8_t *rgba = data.mutableBytes;
  for (size_t i = 0; i < w * h * 4; i += 4) {
    unsigned alpha = rgba[i + 3];
    if (alpha && alpha < 255) {
      for (size_t c = 0; c < 3; c++) rgba[i + c] = MIN(255, (rgba[i + c] * 255 + alpha / 2) / alpha);
    }
  }
  picture->width = (int)w;
  picture->height = (int)h;
  return WebPPictureImportRGBA(picture, rgba, (int)(w * 4));
}

static NSData *WebPStill(CGImageRef image, double quality, BOOL lossless, BOOL keep, ShatterError error) {
  WebPConfig config;
  WebPPicture picture;
  if (!WebPConfigInit(&config) || !WebPPictureInit(&picture)) {
    return ShatterFail(error, @"failed", @"Could not initialize the WebP encoder.");
  }
  config.lossless = lossless;
  config.quality = lossless ? 75 : quality * 100;
  config.use_sharp_yuv = 1;
  picture.use_argb = 1;
  WebPMemoryWriter writer;
  WebPMemoryWriterInit(&writer);
  picture.writer = WebPMemoryWrite;
  picture.custom_ptr = &writer;
  BOOL ok = ImportWebP(image, &picture) && WebPEncode(&config, &picture);
  NSData *data = ok ? [NSData dataWithBytes:writer.mem length:writer.size] : nil;
  WebPPictureFree(&picture);
  WebPMemoryWriterClear(&writer);
  if (data && keep) {
    NSData *icc = CFBridgingRelease(CGColorSpaceCopyICCData(CGImageGetColorSpace(image)));
    if (icc.length) {
      WebPData source = {data.bytes, data.length}, profile = {icc.bytes, icc.length}, output = {0};
      WebPMux *mux = WebPMuxCreate(&source, 0);
      if (mux && WebPMuxSetChunk(mux, "ICCP", &profile, 0) == WEBP_MUX_OK && WebPMuxAssemble(mux, &output) == WEBP_MUX_OK)
        data = [NSData dataWithBytes:output.bytes length:output.size];
      else data = nil;
      WebPDataClear(&output);
      if (mux) WebPMuxDelete(mux);
    }
  }
  return data ?: ShatterFail(error, @"failed", @"Could not encode the WebP picture.");
}

static NSData *ImageIOStill(CGImageRef image, NSString *type, NSDictionary *options) {
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)type, 1, NULL);
  if (!dest) return nil;
  CGImageDestinationAddImage(dest, image, (__bridge CFDictionaryRef)options);
  BOOL ok = CGImageDestinationFinalize(dest);
  CFRelease(dest);
  return ok ? data : nil;
}

static NSData *RecompressPNG(NSData *data, CGImageRef image) {
  const uint8_t *png = data.bytes;
  NSUInteger start = 0, end = 0;
  NSMutableData *stream = [NSMutableData data];
  for (NSUInteger pos = 8; pos + 12 <= data.length;) {
    uint32_t length;
    memcpy(&length, png + pos, 4);
    length = CFSwapInt32BigToHost(length);
    if (length > data.length - pos - 12) return data;
    if (!memcmp(png + pos + 4, "IDAT", 4)) {
      if (end && pos != end) return data;
      if (!start) start = pos;
      end = pos + length + 12;
      [stream appendBytes:png + pos + 8 length:length];
    }
    pos += length + 12;
  }
  if (!stream.length) return data;
  uLongf rawSize = (CGImageGetWidth(image) * 4 + 1) * CGImageGetHeight(image);
  NSMutableData *raw = [NSMutableData dataWithLength:rawSize];
  if (uncompress(raw.mutableBytes, &rawSize, stream.bytes, stream.length) != Z_OK) return data;
  uLongf compressedSize = compressBound(rawSize);
  NSMutableData *compressed = [NSMutableData dataWithLength:compressedSize];
  if (compress2(compressed.mutableBytes, &compressedSize, raw.bytes, rawSize, Z_BEST_COMPRESSION) != Z_OK ||
      compressedSize + 12 >= end - start) return data;
  uint32_t length = CFSwapInt32HostToBig((uint32_t)compressedSize);
  uLong checksum = crc32(0, (const Bytef *)"IDAT", 4);
  uint32_t crc = CFSwapInt32HostToBig((uint32_t)crc32(checksum, compressed.bytes, (uInt)compressedSize));
  NSMutableData *result = [NSMutableData dataWithBytes:png length:start];
  [result appendBytes:&length length:4];
  [result appendBytes:"IDAT" length:4];
  [result appendBytes:compressed.bytes length:compressedSize];
  [result appendBytes:&crc length:4];
  [result appendBytes:png + end length:data.length - end];
  return result;
}

static NSData *EncodePicture(CGImageRef image, NSString *format, double quality, BOOL lossless,
                             BOOL keep, BOOL optimize, ShatterError error) {
  NSString *type = PictureTypes()[format];
  if ([format isEqual:@"webp"] && (lossless || ![Writers() containsObject:type]))
    return WebPStill(image, quality, lossless, keep, error);
  NSDictionary *options = @{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality: @(quality)};
  if ([format isEqual:@"tiff"]) {
    options = @{(__bridge NSString *)kCGImagePropertyTIFFDictionary:
                    @{(__bridge NSString *)kCGImagePropertyTIFFCompression: @5}};
  }
  NSData *best = ImageIOStill(image, type, options);
  if (optimize && [format isEqual:@"png"]) {
    const long filters[] = {IMAGEIO_PNG_FILTER_NONE, IMAGEIO_PNG_FILTER_SUB, IMAGEIO_PNG_FILTER_UP,
                            IMAGEIO_PNG_FILTER_AVG, IMAGEIO_PNG_FILTER_PAETH};
    for (size_t i = 0; i < sizeof filters / sizeof *filters; i++) {
      @autoreleasepool {
        NSDictionary *png = @{(__bridge NSString *)kCGImagePropertyPNGCompressionFilter: @(filters[i])};
        NSData *next = ImageIOStill(image, type, @{(__bridge NSString *)kCGImagePropertyPNGDictionary: png});
        if (next && (!best || next.length < best.length)) best = next;
      }
    }
    if (best) best = RecompressPNG(best, image);
  }
  return best ?: ShatterFail(error, @"failed", @"ImageIO could not encode this picture.");
}

static NSData *AtSize(CGImageRef image, size_t side, NSDictionary *options, double quality, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  double scale = MIN(1.0, side / (double)MAX(w, h));
  BOOL keep = [options[@"keep"] boolValue];
  NSString *format = options[@"format"];
  CGImageRef pixels = Normalize(image, MAX(1, lround(w * scale)), MAX(1, lround(h * scale)),
                                [format isEqual:@"jpeg"], keep, error);
  if (!pixels) return nil;
  NSData *data = EncodePicture(pixels, format, quality, [options[@"lossless"] boolValue],
                               keep, [options[@"optimize_png"] boolValue], error);
  CGImageRelease(pixels);
  return data;
}

static NSDictionary *WritePixels(CGImageRef image, NSDictionary *input, NSDictionary *options, ShatterError error) {
  if (!image) return ShatterFail(error, @"failed", @"Could not read the picture pixels.");
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  size_t longest = MAX(w, h), side = longest;
  NSString *format = options[@"format"];
  BOOL lossless = [options[@"lossless"] boolValue] || [@[@"png", @"tiff"] containsObject:format];
  BOOL qualityControl = !lossless && [@[@"jpeg", @"heic", @"avif", @"webp"] containsObject:format];
  if ([format isEqual:@"webp"] && side > WEBP_MAX_DIMENSION)
    return ShatterFail(error, @"refused", @"Choose a WebP picture up to 16383 pixels per side.");
  NSUInteger budget = [options[@"max_bytes"] unsignedIntegerValue];
  double quality = [options[@"quality"] doubleValue], chosen = quality;
  NSData *bytes = AtSize(image, side, options, quality, error);
  if (!bytes) return nil;
  if (budget && bytes.length > budget) {
    NSUInteger minimumSide = [@[@"heic", @"avif"] containsObject:format] ? MIN(longest, 16) : 1;
    double lowest = qualityControl ? 0 : quality;
    bytes = qualityControl ? AtSize(image, side, options, lowest, error) : bytes;
    if (!bytes) return nil;
    if (bytes.length > budget) {
      NSUInteger low = minimumSide, high = side - 1;
      NSData *fitting = nil;
      for (int attempt = 0; low <= high && attempt < 10; attempt++) {
        @autoreleasepool {
          NSUInteger trial = attempt == 0 ? low : low + (high - low) / 2;
          NSData *candidate = AtSize(image, trial, options, lowest, error);
          if (!candidate) return nil;
          if (candidate.length <= budget) {
            fitting = candidate;
            side = trial;
            low = trial + 1;
          } else {
            if (attempt == 0) break;
            high = trial - 1;
          }
        }
      }
      if (!fitting) return ShatterFail(error, @"refused", @"The picture cannot fit. Increase the byte limit.");
      bytes = fitting;
    }
    chosen = lowest;
    if (qualityControl) {
      int low = 1, high = (int)floor(quality * 100);
      while (low <= high) {
        @autoreleasepool {
          int trial = low + (high - low) / 2;
          NSData *candidate = AtSize(image, side, options, trial / 100.0, error);
          if (!candidate) return nil;
          if (candidate.length <= budget) {
            bytes = candidate;
            chosen = trial / 100.0;
            low = trial + 1;
          } else high = trial - 1;
        }
      }
    }
  }
  NSString *out = options[@"path"];
  NSDataWritingOptions mode = [input[@"exclusive"] boolValue] ? NSDataWritingWithoutOverwriting : NSDataWritingAtomic;
  if (!ShatterWriteImage(bytes, out, mode, error)) return nil;
  double scale = side / (double)longest;
  NSMutableDictionary *result = [@{@"changed": @YES, @"path": out, @"out": out, @"format": format,
                                    @"w": @(MAX(1, lround(w * scale))), @"h": @(MAX(1, lround(h * scale))),
                                    @"bytes": @(bytes.length), @"lossless": lossless ? @YES : @NO} mutableCopy];
  if (qualityControl) result[@"quality"] = @(chosen * 100);
  if ([format isEqual:@"png"]) result[@"optimize_png"] = options[@"optimize_png"];
  if (budget) result[@"max_bytes"] = @(budget);
  return result;
}

static NSData *AnimationData(NSString *format, NSDictionary *options, size_t w, size_t h, NSArray<NSNumber *> *stamps,
                             NSInteger loops, ShatterAnimationFrame frameAt, NSDate *until, ShatterError error) {
  NSUInteger count = stamps.count - 1;
  BOOL webp = [format isEqual:@"webp"];
  WebPAnimEncoder *encoder = NULL;
  WebPConfig config;
  CGImageDestinationRef dest = NULL;
  NSMutableData *data = nil;
  if (webp) {
    WebPAnimEncoderOptions animation;
    if (WebPConfigInit(&config) && WebPAnimEncoderOptionsInit(&animation)) {
      config.lossless = [options[@"lossless"] boolValue];
      config.quality = config.lossless ? 75 : [options[@"quality"] doubleValue] * 100;
      config.use_sharp_yuv = 1;
      animation.anim_params.loop_count = (int)MIN(65535, loops);
      animation.allow_mixed = 0;
      encoder = WebPAnimEncoderNew((int)w, (int)h, &animation);
    }
  } else {
    data = [NSMutableData data];
    dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)UTTypePNG.identifier, count, NULL);
    if (dest) {
      NSDictionary *properties = @{(__bridge NSString *)kCGImagePropertyPNGDictionary:
                                      @{(__bridge NSString *)kCGImagePropertyAPNGLoopCount: @(loops)}};
      CGImageDestinationSetProperties(dest, (__bridge CFDictionaryRef)properties);
    }
  }
  BOOL ok = encoder || dest;
  for (NSUInteger i = 0; ok && i < count; i++) {
    @autoreleasepool {
      if (until.timeIntervalSinceNow <= 0) {
        ShatterFail(error, @"timeout", @"Try a shorter clip or a smaller picture.");
        ok = NO;
        break;
      }
      CGImageRef frame = frameAt(i, count, w, h, error);
      if (!frame) { ok = NO; break; }
      CGImageRef pixels = Normalize(frame, w, h, NO, NO, error);
      CGImageRelease(frame);
      if (!pixels) { ok = NO; break; }
      if (webp) {
        WebPPicture picture;
        ok = WebPPictureInit(&picture);
        if (ok) {
          picture.use_argb = 1;
          ok = ImportWebP(pixels, &picture) && WebPAnimEncoderAdd(encoder, &picture, stamps[i].intValue, &config);
          WebPPictureFree(&picture);
        }
      } else {
        double duration = (stamps[i + 1].intValue - stamps[i].intValue) / 1000.0;
        NSDictionary *png = @{(__bridge NSString *)kCGImagePropertyAPNGUnclampedDelayTime: @(duration),
                              (__bridge NSString *)kCGImagePropertyAPNGDelayTime: @(duration)};
        CGImageDestinationAddImage(dest, pixels, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImagePropertyPNGDictionary: png});
      }
      CGImageRelease(pixels);
    }
  }
  if (encoder) {
    WebPData output = {0};
    ok = ok && WebPAnimEncoderAdd(encoder, NULL, stamps.lastObject.intValue, NULL) && WebPAnimEncoderAssemble(encoder, &output);
    if (ok) data = [NSMutableData dataWithBytes:output.bytes length:output.size];
    WebPDataClear(&output);
    WebPAnimEncoderDelete(encoder);
  }
  if (dest) {
    ok = ok && CGImageDestinationFinalize(dest);
    CFRelease(dest);
  }
  if (ok) return data;
  if (!*error) ShatterFail(error, @"failed", @"Could not encode the animation.");
  return nil;
}

static NSArray<NSNumber *> *ResampleTimes(NSArray<NSNumber *> *times, NSUInteger count) {
  NSUInteger original = times.count - 1;
  if (original == count) return times;
  NSMutableArray *result = [NSMutableArray arrayWithCapacity:count + 1];
  for (NSUInteger i = 0; i <= count; i++) [result addObject:times[i * original / count]];
  return result;
}

NSDictionary *ShatterWriteAnimation(NSDictionary *input, NSDictionary *options, size_t w, size_t h,
                                   NSArray<NSNumber *> *times, NSInteger loops, ShatterAnimationFrame frameAt, ShatterError error) {
  NSString *format = options[@"format"];
  if (![format isEqual:@"webp"] && ![format isEqual:@"apng"])
    return ShatterFail(error, @"usage", @"Choose WebP or animated PNG.");
  if (!w || !h || w > 8192 || h > 8192 || w * h > 12000000 || times.count < 3 || times.count > 1801)
    return ShatterFail(error, @"refused", @"Use a shorter clip or smaller frames.");
  NSUInteger budget = [options[@"max_bytes"] unsignedIntegerValue];
  NSUInteger count = times.count - 1;
  size_t originalW = w, originalH = h;
  BOOL lossyWebP = [format isEqual:@"webp"] && ![options[@"lossless"] boolValue];
  double quality = [options[@"quality"] doubleValue];
  double trialQuality = quality;
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
  for (int attempt = 0; attempt < 24; attempt++) {
    @autoreleasepool {
      if (w * h * count > 240000000) {
        if (!budget) return ShatterFail(error, @"refused", @"Use a shorter clip, fewer frames or a smaller width.");
      } else {
        NSMutableDictionary *encoding = [options mutableCopy];
        encoding[@"quality"] = @(trialQuality);
        NSArray *stamps = ResampleTimes(times, count);
        NSData *data = AnimationData(format, encoding, w, h, stamps, loops, frameAt, until, error);
        if (!data) return nil;
        if (!budget || data.length <= budget) {
          NSString *out = options[@"path"];
          NSDataWritingOptions mode = [input[@"exclusive"] boolValue] ? NSDataWritingWithoutOverwriting : NSDataWritingAtomic;
          if (!ShatterWriteImage(data, out, mode, error)) return nil;
          CGImageSourceRef check = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
          size_t frames = check ? CGImageSourceGetCount(check) : count;
          if (check) CFRelease(check);
          NSMutableDictionary *result = [@{@"changed": @YES, @"path": out, @"out": out, @"format": format,
                                            @"w": @(w), @"h": @(h), @"bytes": @(data.length), @"frames": @(frames),
                                            @"duration": @(times.lastObject.doubleValue / 1000.0), @"lossless": !lossyWebP ? @YES : @NO} mutableCopy];
          if (lossyWebP) result[@"quality"] = @(trialQuality * 100);
          if (budget) result[@"max_bytes"] = @(budget);
          return result;
        }
      }
      if (lossyWebP && trialQuality > 0.30) trialQuality = MAX(0.30, trialQuality - 0.2);
      else if (MAX(w, h) > 320 || (count == 2 && MAX(w, h) > 1)) {
        size_t side = MAX(w, h) * 3 / 4;
        double scale = MAX(1, side) / (double)MAX(originalW, originalH);
        w = MAX(1, lround(originalW * scale));
        h = MAX(1, lround(originalH * scale));
        trialQuality = quality;
      } else if (count > 2) count = MAX(2, count * 2 / 3);
      else break;
    }
  }
  return ShatterFail(error, @"refused", @"The animation cannot fit. Increase the byte limit or trim the clip.");
}

static NSString *AnimationDictionary(NSString *type) {
  if ([type isEqual:UTTypePNG.identifier]) return (__bridge NSString *)kCGImagePropertyPNGDictionary;
  if ([type isEqual:UTTypeGIF.identifier]) return (__bridge NSString *)kCGImagePropertyGIFDictionary;
  if ([type isEqual:UTTypeWebP.identifier]) return (__bridge NSString *)kCGImagePropertyWebPDictionary;
  return nil;
}

static NSDictionary *WriteAnimation(CGImageSourceRef source, NSDictionary *input, NSDictionary *options,
                                    NSUInteger count, NSString *key, ShatterError error) {
  NSDictionary *info = PictureInfo(source, error);
  if (!info || !ShatterPictureFits(source, error)) return nil;
  size_t w = [info[@"w"] unsignedIntegerValue], h = [info[@"h"] unsignedIntegerValue];
  NSInteger limit = [options[@"max"] integerValue];
  if (limit && MAX(w, h) > limit) {
    double scale = limit / (double)MAX(w, h);
    w = MAX(1, lround(w * scale));
    h = MAX(1, lround(h * scale));
  }
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyProperties(source, NULL));
  NSInteger loops = key ? [properties[key][@"LoopCount"] integerValue] : 0;
  if (count > 1800) return ShatterFail(error, @"refused", @"Use an animation with up to 1800 frames.");
  NSMutableArray *times = [NSMutableArray arrayWithObject:@0];
  int end = 0;
  for (NSUInteger i = 0; i < MAX(2, count); i++) {
    @autoreleasepool {
      NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, MIN(i, count - 1), NULL));
      if ([props[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue] *
          [props[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue] > 134217728)
        return ShatterFail(error, @"refused", @"Choose animation frames up to 128 megapixels.");
      NSDictionary *timing = key ? props[key] : nil;
      double seconds = [timing[@"UnclampedDelayTime"] ?: timing[@"DelayTime"] ?: @0.1 doubleValue];
      end += (isfinite(seconds) && seconds > 0) ? (int)lround(MIN(60, MAX(0.001, seconds)) * 1000) : 100;
      [times addObject:@(end)];
    }
  }
  return ShatterWriteAnimation(input, options, w, h, times, MAX(0, loops),
      ^CGImageRef(NSUInteger i, NSUInteger samples, size_t width, size_t height, ShatterError failure) {
        if (count == 1) return Decode(source, (NSInteger)MAX(width, height), failure);
        NSDictionary *thumb = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                                (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                                (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(MAX(width, height))};
        CGImageRef frame = CGImageSourceCreateThumbnailAtIndex(source, i * count / samples, (__bridge CFDictionaryRef)thumb);
        if (!frame) ShatterFail(failure, @"failed", @"ImageIO could not read an animation frame.");
        return frame;
      }, error);
}

NSDictionary *ShatterWritePicture(CGImageRef image, NSDictionary *input, ShatterError error) {
  NSDictionary *options = ShatterPictureOptions(input, NO, error);
  if (!options) return nil;
  if ([options[@"format"] isEqual:@"apng"]) {
    if (!image) return ShatterFail(error, @"failed", @"Could not read the picture pixels.");
    return ShatterWriteAnimation(input, options, CGImageGetWidth(image), CGImageGetHeight(image), @[@0, @100, @200], 0,
        ^CGImageRef(NSUInteger i, NSUInteger count, size_t w, size_t h, ShatterError failure) {
          return CGImageRetain(image);
        }, error);
  }
  return WritePixels(image, input, options, error);
}

static NSDictionary *WritePicture(CGImageSourceRef source, NSDictionary *input, BOOL thumb, ShatterError error) {
  NSDictionary *options = ShatterPictureOptions(input, thumb, error);
  if (!options) return nil;
  if ([input[@"dry"] boolValue]) {
    if (!PictureInfo(source, error)) return nil;
    return @{@"dry": @YES, @"changed": @NO, @"format": options[@"format"], @"path": options[@"path"]};
  }
  NSString *format = options[@"format"];
  NSString *key = AnimationDictionary((__bridge NSString *)CGImageSourceGetType(source));
  NSUInteger count = CGImageSourceGetCount(source);
  if (!thumb && count && ([format isEqual:@"apng"] || ([format isEqual:@"webp"] && key && count > 1))) {
    return WriteAnimation(source, input, options, key ? count : 1, key, error);
  }
  CGImageRef pixels = Decode(source, [options[@"max"] integerValue], error);
  if (!pixels) return nil;
  NSDictionary *result = WritePixels(pixels, input, options, error);
  CGImageRelease(pixels);
  return result;
}

static NSDictionary *Convert(NSDictionary *input, BOOL thumb, ShatterError error) {
  NSString *path = InputPath(input);
  NSString *out = input[@"out"];
  if ([path.stringByResolvingSymlinksInPath isEqual:out.stringByResolvingSymlinksInPath]) {
    return ShatterFail(error, @"conflict", @"Choose an output path different from the original.");
  }
  CGImageSourceRef source = OpenPicture(path, error);
  if (!source) return nil;
  NSDictionary *result = WritePicture(source, input, thumb, error);
  CFRelease(source);
  return result;
}

static NSPasteboard *Board(NSDictionary *input) {
  NSString *name = input[@"pasteboard"];
  if (name.length && ![name isEqual:NSPasteboardNameGeneral]) return [NSPasteboard pasteboardWithName:name];
  if (!shatter_resident() || [NSProcessInfo.processInfo.environment[@"SHATTER_DEV"] isEqual:@"1"]) {
    return [NSPasteboard pasteboardWithName:[NSString stringWithFormat:@"si.wlkr.shatter.dev.%d", getpid()]];
  }
  return NSPasteboard.generalPasteboard;
}

static NSURL *ClipboardFolder(NSString *root, NSPasteboard *board) {
  NSData *name = [board.name dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(name.bytes, (CC_LONG)name.length, digest);
  NSMutableString *key = [NSMutableString stringWithCapacity:sizeof digest * 2];
  for (size_t i = 0; i < sizeof digest; i++) [key appendFormat:@"%02x", digest[i]];
  return [[NSURL fileURLWithPath:root isDirectory:YES] URLByAppendingPathComponent:key isDirectory:YES];
}

static NSDictionary *WriteClipboard(NSPasteboardItem *item, NSData *png, NSDictionary *input, ShatterError error) {
  NSPasteboard *board = Board(input);
  NSString *root = input[@"file_cache"];
  NSURL *folder = root.length ? ClipboardFolder(root, board) : nil;
  NSFileManager *files = NSFileManager.defaultManager;
  @synchronized (NSPasteboard.class) {
    if (input[@"if_change"] && board.changeCount != [input[@"if_change"] integerValue]) return @{@"changed": @NO};
    NSURL *file = nil;
    if (folder && png) {
      NSError *cause = nil;
      if (![files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&cause])
        { *error = cause; return nil; }
      NSString *name = [NSString stringWithFormat:@"Shatter-%@.png", NSUUID.UUID.UUIDString];
      file = [folder URLByAppendingPathComponent:name isDirectory:NO];
      if (![png writeToURL:file options:NSDataWritingAtomic error:&cause]) { *error = cause; return nil; }
      if (![item setString:file.absoluteString forType:NSPasteboardTypeFileURL]) {
        [files removeItemAtURL:file error:nil];
        return ShatterFail(error, @"failed", @"Could not attach the picture as a file.");
      }
    }
    [board clearContents];
    if (![board writeObjects:@[item]]) {
      if (file) [files removeItemAtURL:file error:nil];
      return ShatterFail(error, @"busy", @"The clipboard changed. Try copying again.");
    }
    if (folder) {
      for (NSURL *old in [files contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:nil]) {
        NSString *base = old.lastPathComponent.stringByDeletingPathExtension;
        if (![base hasPrefix:@"Shatter-"] || ![old.pathExtension isEqual:@"png"] || [old isEqual:file]) continue;
        if ([[NSUUID alloc] initWithUUIDString:[base substringFromIndex:8]]) unlink(old.fileSystemRepresentation);
      }
    }
    return @{@"changed": @YES, @"kind": png ? @"image" : @"text", @"change": @(board.changeCount)};
  }
}

static NSDictionary *Copy(NSDictionary *input, ShatterError error) {
  if (input[@"if_change"] && Board(input).changeCount != [input[@"if_change"] integerValue]) return @{@"changed": @NO};
  NSPasteboardItem *item = [NSPasteboardItem new];
  NSString *text = input[@"text"];
  NSString *path = InputPath(input);
  NSData *data = nil;
  if (text) {
    if (![item setString:text forType:NSPasteboardTypeString]) return nil;
  } else {
    CGImageSourceRef source = OpenPicture(path, error);
    if (!source) return nil;
    CGImageRef pixels = Decode(source, 0, error);
    CFRelease(source);
    if (!pixels) return nil;
    CGImageRef clean = Normalize(pixels, CGImageGetWidth(pixels), CGImageGetHeight(pixels), NO, NO, error);
    if (clean) {
      data = EncodePicture(clean, @"png", 1, NO, NO, NO, error);
      CGImageRelease(clean);
    }
    CGImageRelease(pixels);
    if (!data || ![item setData:data forType:NSPasteboardTypePNG]) return nil;
  }
  return WriteClipboard(item, data, input, error);
}

static NSDictionary *Paste(NSDictionary *input, ShatterError error) {
  NSPasteboard *board = Board(input);
  NSString *type = [board availableTypeFromArray:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF, UTTypeJPEG.identifier, UTTypeHEIC.identifier, UTTypeGIF.identifier, UTTypeWebP.identifier]];
  if (type && ![input[@"kind"] isEqual:@"text"]) {
    NSData *bytes = [board dataForType:type];
    CGImageSourceRef source = bytes ? CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL) : NULL;
    if (!source) return ShatterFail(error, @"failed", @"The picture on the clipboard could not be read.");
    NSMutableDictionary *answer = [(input[@"out"] ? WritePicture(source, input, NO, error) : PictureInfo(source, error)) mutableCopy];
    CFRelease(source);
    answer[@"kind"] = @"image";
    return answer;
  }
  NSString *text = [board stringForType:NSPasteboardTypeString];
  if (text && !input[@"out"] && ![input[@"kind"] isEqual:@"image"]) {
    NSNumber *limit = input[@"max_text_bytes"];
    if ([limit isKindOfClass:NSNumber.class] && [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > limit.unsignedIntegerValue) {
      return ShatterFail(error, @"usage", @"Choose shorter clipboard text.");
    }
    return @{@"text": text, @"kind": @"text"};
  }
  return ShatterFail(error, @"not-found", @"The clipboard has no matching picture or text.");
}

static NSData *MetadataSource(NSString *path, ShatterError error) {
  if (!ShatterPath(path) || !path.isAbsolutePath) {
    return ShatterFail(error, @"usage", @"Give an absolute picture path.");
  }
  int fd = open(path.fileSystemRepresentation, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
  if (fd < 0) {
    if (errno == ENOENT) return ShatterFail(error, @"not-found", @"The picture was not found.");
    if (errno == EACCES || errno == EPERM) return ShatterFail(error, @"permission", @"Check access to the picture.");
    return ShatterFail(error, @"refused", @"Choose a readable regular picture file.");
  }
  NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
  struct stat before, after;
  if (fstat(fd, &before) || !S_ISREG(before.st_mode)) {
    return ShatterFail(error, @"refused", @"Choose a regular picture file.");
  }
  if (before.st_size > 128 * 1024 * 1024) {
    return ShatterFail(error, @"refused", @"Choose a picture file up to 128 MiB.");
  }
  NSError *cause = nil;
  NSData *source = [file readDataUpToLength:(NSUInteger)before.st_size + 1 error:&cause];
  if (!source || fstat(fd, &after)) return ShatterFail(error, @"failed", @"Could not read the picture file.");
  if (source.length != (NSUInteger)before.st_size || before.st_size != after.st_size ||
      before.st_mtimespec.tv_sec != after.st_mtimespec.tv_sec || before.st_mtimespec.tv_nsec != after.st_mtimespec.tv_nsec) {
    return ShatterFail(error, @"conflict", @"The picture changed while Shatter was reading it.");
  }
  return source;
}

static BOOL StandardProfile(NSData *data) {
  static NSArray<NSData *> *profiles;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSMutableArray *known = [NSMutableArray array];
    NSString *folder = @"/System/Library/ColorSync/Profiles";
    for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]) {
      if (![name.pathExtension.lowercaseString isEqual:@"icc"]) continue;
      NSData *profile = [NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:name]];
      if (profile.length) [known addObject:profile];
    }
    profiles = [known copy];
  });
  return [profiles containsObject:data];
}

static NSData *OrientationTag(uint8_t orientation) {
  uint8_t tag[] = {'I','I',42,0, 8,0,0,0, 1,0, 0x12,1, 3,0, 1,0,0,0, orientation,0,0,0, 0,0,0,0};
  return [NSData dataWithBytes:tag length:sizeof(tag)];
}

static void AppendChunk(NSMutableData *data, const char *type, NSData *payload) {
  uint32_t length = htonl((uint32_t)payload.length);
  uint32_t check = htonl((uint32_t)crc32(crc32(0, (const Bytef *)type, 4), payload.bytes, (uInt)payload.length));
  [data appendBytes:&length length:4];
  [data appendBytes:type length:4];
  [data appendData:payload];
  [data appendBytes:&check length:4];
}

static BOOL AppendProfile(NSMutableData *output, const uint8_t *bytes, NSUInteger length) {
  const uint8_t *end = memchr(bytes, 0, MIN(length, 80));
  if (!end || end == bytes || bytes + length - end < 3 || end[1] != 0) return NO;
  NSMutableData *profile = [NSMutableData dataWithLength:1024 * 1024];
  uLongf size = profile.length;
  uLong count = bytes + length - end - 2;
  if (uncompress(profile.mutableBytes, &size, end + 2, count) != Z_OK) return NO;
  profile.length = size;
  if (!StandardProfile(profile)) return NO;
  uLongf capacity = compressBound(size);
  NSMutableData *chunk = [NSMutableData dataWithLength:5 + capacity];
  uint8_t *out = chunk.mutableBytes;
  memcpy(out, "ICC", 3);
  if (compress(out + 5, &capacity, profile.bytes, size) != Z_OK) return NO;
  chunk.length = 5 + capacity;
  AppendChunk(output, "iCCP", chunk);
  return YES;
}

static NSData *StripPNG(NSData *source, NSUInteger orientation, ShatterError error) {
  const uint8_t *bytes = source.bytes;
  const char *keep[] = {"IHDR", "PLTE", "IDAT", "IEND", "tRNS", "sBIT", "sRGB", "gAMA", "cHRM",
    "iCCP", "bKGD", "cICP", "mDCv", "cLLi", "sTER", "acTL", "fcTL", "fdAT"};
  if (source.length < 8 || memcmp(bytes, "\x89PNG\r\n\x1a\n", 8)) {
    return ShatterFail(error, @"usage", @"Choose a valid PNG file.");
  }
  NSMutableData *output = [NSMutableData data];
  [output appendBytes:bytes length:8];
  BOOL imageData = NO, profile = NO;
  for (NSUInteger pos = 8; source.length - pos >= 12;) {
    uint32_t length = OSReadBigInt32(bytes, pos);
    if (length > source.length - pos - 12) break;
    const uint8_t *tag = bytes + pos + 4;
    BOOL copy = NO;
    for (NSUInteger i = 0; i < sizeof(keep) / sizeof(keep[0]); i++) {
      if (!memcmp(tag, keep[i], 4)) { copy = YES; break; }
    }
    if (!copy && !(tag[0] & 0x20)) return ShatterFail(error, @"refused", @"The PNG has an unknown critical chunk.");
    if (!imageData && !memcmp(tag, "IDAT", 4)) {
      if (orientation > 1 && orientation <= 8) AppendChunk(output, "eXIf", OrientationTag((uint8_t)orientation));
      imageData = YES;
    }
    if (copy) {
      if (crc32(0, tag, length + 4) != OSReadBigInt32(tag, length + 4)) {
        return ShatterFail(error, @"failed", @"The PNG has a damaged image chunk.");
      }
      if (!memcmp(tag, "iCCP", 4)) {
        if (profile || !AppendProfile(output, tag + 4, length)) {
          return ShatterFail(error, @"refused", @"This color profile can hold private tags. Use shatter image convert FILE --out NEW.png for a clean copy in standard colors.");
        }
        profile = YES;
      } else {
        [output appendBytes:bytes + pos length:(NSUInteger)length + 12];
      }
    }
    if (!memcmp(tag, "IEND", 4)) {
      if (imageData && length == 0) return output;
      break;
    }
    pos += (NSUInteger)length + 12;
  }
  return ShatterFail(error, @"failed", @"The PNG did not end with a complete picture.");
}

static NSData *StripJPEG(NSData *source, NSUInteger orientation, ShatterError error) {
  const uint8_t *bytes = source.bytes;
  NSUInteger size = source.length;
  if (size < 4 || bytes[0] != 0xff || bytes[1] != 0xd8) return ShatterFail(error, @"usage", @"Choose a valid JPEG.");
  NSMutableData *output = [NSMutableData dataWithBytes:bytes length:2];
  BOOL jfif = size >= 20 && bytes[2] == 0xff && bytes[3] == 0xe0 && !memcmp(bytes + 6, "JFIF\0", 5);
  if (jfif) [output appendBytes:"\xff\xe0\0\x10" "JFIF\0\1\1\0\0\1\0\1\0\0" length:18];
  if (orientation > 1 && orientation <= 8) {
    [output appendBytes:"\xff\xe1\x00\x22" "Exif\0\0" length:10];
    [output appendData:OrientationTag((uint8_t)orientation)];
  }
  BOOL scan = NO, profile = NO;
  for (NSUInteger pos = 2; pos < size;) {
    if (bytes[pos] != 0xff) break;
    while (pos < size && bytes[pos] == 0xff) pos++;
    if (pos == size) break;
    uint8_t marker = bytes[pos++];
    if (marker == 0xd9 && scan) {
      [output appendBytes:"\xff\xd9" length:2];
      return output;
    }
    if (size - pos < 2) break;
    NSUInteger length = OSReadBigInt16(bytes, pos);
    if (length < 2 || length > size - pos) break;
    const uint8_t *payload = bytes + pos + 2;
    if (marker == 0xe2 && length >= 16 && !memcmp(payload, "ICC_PROFILE\0", 12)) {
      if (profile || payload[12] != 1 || payload[13] != 1 ||
          !StandardProfile([NSData dataWithBytes:payload + 14 length:length - 16])) {
        return ShatterFail(error, @"refused", @"This color profile can hold private tags. Use shatter image convert FILE --out NEW.png for a clean copy in standard colors.");
      }
      profile = YES;
      [output appendBytes:bytes + pos - 2 length:length + 2];
    } else if (marker == 0xee && length >= 14 && !memcmp(payload, "Adobe", 5)) {
      [output appendBytes:"\xff\xee\0\x0e" "Adobe\0\x64\0\0\0\0" length:15];
      [output appendBytes:payload + 11 length:1];
    } else if (marker != 0xfe && !(marker >= 0xe0 && marker <= 0xef)) {
      if (marker < 0xc0 || marker > 0xdf || (marker >= 0xd0 && marker <= 0xd9)) break;
      [output appendBytes:bytes + pos - 2 length:length + 2];
    }
    pos += length;
    if (marker != 0xda) continue;
    scan = YES;
    NSUInteger start = pos;
    while (pos + 1 < size) {
      if (bytes[pos] != 0xff) { pos++; continue; }
      uint8_t next = bytes[pos + 1];
      if (next == 0 || (next >= 0xd0 && next <= 0xd7)) pos += 2;
      else if (next == 0xff) pos++;
      else break;
    }
    [output appendBytes:bytes + start length:pos - start];
  }
  return ShatterFail(error, @"failed", @"The JPEG did not end with a complete picture.");
}

static NSDictionary *StripMetadata(NSDictionary *input, ShatterError error) {
  NSString *out = input[@"out"];
  if (!ShatterPath(out) || !out.isAbsolutePath) return ShatterFail(error, @"usage", @"Give a new output path.");
  if (input[@"dry"] && CFGetTypeID((__bridge CFTypeRef)input[@"dry"]) != CFBooleanGetTypeID()) {
    return ShatterFail(error, @"usage", @"Set dry to true or false.");
  }
  BOOL directory = NO;
  if (![NSFileManager.defaultManager fileExistsAtPath:out.stringByDeletingLastPathComponent isDirectory:&directory] || !directory) {
    return ShatterFail(error, @"not-found", @"Choose an existing output folder.");
  }
  NSData *inputData = MetadataSource(InputPath(input), error);
  if (!inputData) return nil;
  CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)inputData, NULL);
  if (!source) return ShatterFail(error, @"usage", @"Choose a readable PNG or JPEG picture.");
  NSString *type = (__bridge NSString *)CGImageSourceGetType(source);
  BOOL png = [type isEqual:UTTypePNG.identifier], jpeg = [type isEqual:UTTypeJPEG.identifier];
  NSString *format = Format(out.pathExtension);
  NSData *output = nil;
  if ((!png && !jpeg) || (jpeg && CGImageSourceGetCount(source) != 1)) {
    ShatterFail(error, @"refused", @"Lossless tag removal accepts PNG and single-picture JPEG.");
  } else if (!(png ? [format isEqual:@"png"] : [format isEqual:@"jpeg"])) {
    ShatterFail(error, @"usage", @"Match the output extension to the picture format.");
  } else if (CGImageSourceGetStatus(source) != kCGImageStatusComplete) {
    ShatterFail(error, @"failed", @"Choose a complete picture file.");
  } else {
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    NSUInteger orientation = [props[(__bridge NSString *)kCGImagePropertyOrientation] unsignedIntegerValue];
    output = png ? StripPNG(inputData, orientation, error) : StripJPEG(inputData, orientation, error);
  }
  CFRelease(source);
  if (!output) return nil;
  if ([input[@"dry"] boolValue]) return @{@"format":format, @"changed":@NO, @"dry":@YES};
  if (!ShatterWriteImage(output, out, NSDataWritingWithoutOverwriting, error)) return nil;
  return @{@"format":format, @"changed":@YES, @"out":out, @"bytes":@(output.length)};
}

static NSDictionary *NameOffset(NSDictionary *input, ShatterError error) {
  NSString *name = input[@"zone"];
  NSNumber *seconds = input[@"seconds"];
  if (!ShatterPath(name) || ![seconds isKindOfClass:NSNumber.class])
    return ShatterFail(error, @"usage", @"Give an IANA time zone such as America/Chicago or UTC.");
  NSTimeZone *zone = [NSTimeZone timeZoneWithName:name];
  if (!zone) return ShatterFail(error, @"usage", @"Give an IANA time zone such as America/Chicago or UTC.");
  NSDate *date = [NSDate dateWithTimeIntervalSince1970:seconds.doubleValue];
  return @{@"seconds": @([zone secondsFromGMTForDate:date])};
}

static BOOL RelativeComponent(NSString *part) {
  return ShatterPath(part) && [part lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 255 &&
      ![part isEqual:@"."] && ![part isEqual:@".."] && ![part containsString:@"/"];
}

static NSDictionary *NameFolder(NSDictionary *input, ShatterError error) {
  NSString *root = input[@"root"], *relative = input[@"relative"], *name = input[@"name"], *source = input[@"source"];
  if (!ShatterPath(root) || ![root hasPrefix:@"/"] || !ShatterPath(relative) || !RelativeComponent(name))
    return ShatterFail(error, @"usage", @"Give a save folder, a relative subfolder and a filename.");
  NSArray<NSString *> *parts = [[root pathComponents] arrayByAddingObjectsFromArray:[relative componentsSeparatedByString:@"/"]];
  for (NSUInteger i = 1; i < parts.count; i++) {
    if (!RelativeComponent(parts[i])) return ShatterFail(error, @"usage", @"Choose a relative subfolder inside the save folder.");
  }
  BOOL write = ShatterPath(source);
  int dir = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
  if (dir < 0) return ShatterFail(error, @"failed", @"Could not open the save folder.");
  for (NSUInteger i = 1; i < parts.count; i++) {
    const char *part = parts[i].fileSystemRepresentation;
    int next = openat(dir, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (next < 0 && errno == ENOENT && write) {
      if (mkdirat(dir, part, 0700) == 0 || errno == EEXIST)
        next = openat(dir, part, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    }
    int cause = errno;
    close(dir);
    if (next < 0) {
      if (!write && cause == ENOENT) return @{};
      if (cause == ELOOP || cause == ENOTDIR)
        return ShatterFail(error, @"refused", @"The subfolder must use real directories inside the save folder.");
      return ShatterFail(error, @"failed", @"Could not open or create the save subfolder.");
    }
    dir = next;
  }
  if (!write) {
    close(dir);
    return @{};
  }
  int original = open(source.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
  NSString *temporary = [@".shatter-" stringByAppendingString:NSUUID.UUID.UUIDString];
  int output = -1;
  struct stat info;
  if (original >= 0 && fstat(original, &info) == 0 && S_ISREG(info.st_mode))
    output = openat(dir, temporary.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
  BOOL copied = output >= 0 && fcopyfile(original, output, NULL, COPYFILE_DATA) == 0;
  if (original >= 0) close(original);
  if (output >= 0 && close(output) != 0) copied = NO;
  BOOL published = copied && renameatx_np(dir, temporary.fileSystemRepresentation, dir, name.fileSystemRepresentation, RENAME_EXCL) == 0;
  int cause = errno;
  if (!published && output >= 0) unlinkat(dir, temporary.fileSystemRepresentation, 0);
  close(dir);
  if (published) return @{@"changed": @YES};
  if (copied && cause == EEXIST) return ShatterFail(error, @"conflict", @"Choose a new filename.");
  return ShatterFail(error, @"failed", @"Could not write the picture in the save subfolder.");
}

void ShatterOpenImage(void) {
  ShatterOpenAnimation();
  ShatterRegister(@"name.offset", ^NSDictionary *(NSDictionary *input, ShatterError error) { return NameOffset(input, error); });
  ShatterRegister(@"name.folder", ^NSDictionary *(NSDictionary *input, ShatterError error) { return NameFolder(input, error); });
  ShatterRegister(@"image.options", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return ShatterPictureOptions(input, NO, error);
  });
  ShatterRegister(@"image.formats", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSMutableArray *formats = [NSMutableArray array];
    for (NSString *format in @[@"png", @"jpeg", @"heic", @"tiff", @"gif", @"avif", @"webp", @"apng"]) {
      if (CanWrite(format)) [formats addObject:format];
    }
    return @{@"formats": formats};
  });
  ShatterRegister(@"image.info", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    CGImageSourceRef source = OpenPicture(InputPath(input), error);
    if (!source) return nil;
    NSMutableDictionary *answer = [PictureInfo(source, error) mutableCopy];
    CFRelease(source);
    answer[@"path"] = InputPath(input);
    return answer;
  });
  ShatterRegister(@"image.convert", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Convert(input, NO, error);
  });
  ShatterRegister(@"file.metadata.strip", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return StripMetadata(input, error);
  });
  ShatterRegister(@"image.thumb", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Convert(input, YES, error);
  });
  ShatterRegister(@"clipboard.read", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Paste(input, error);
  });
  ShatterRegister(@"clipboard.write", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Copy(input, error);
  });
}
