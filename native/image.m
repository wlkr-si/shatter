#import "image.h"
#import <Accelerate/Accelerate.h>
#import <CommonCrypto/CommonDigest.h>
#import "src/webp/encode.h"
#import "src/webp/mux.h"
#import <zlib.h>
#import <copyfile.h>
#import <dirent.h>
#import <fcntl.h>
#import <limits.h>
#import <signal.h>
#import <stdatomic.h>
#import <libproc.h>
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
           @"bmp": UTTypeBMP.identifier, @"tiff": UTTypeTIFF.identifier, @"gif": UTTypeGIF.identifier, @"webp": UTTypeWebP.identifier,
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
  return type && ([@[@"bmp", @"webp"] containsObject:format] || [Writers() containsObject:type]);
}

static BOOL IntegerOption(id value, NSInteger low, NSInteger high) {
  if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return NO;
  double n = [value doubleValue];
  return isfinite(n) && n >= low && n <= high && n == floor(n);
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
  NSMutableDictionary *options = [@{@"path": out, @"format": format, @"quality": @(quality), @"max": @(limit),
      @"keep": @(keep), @"lossless": lossless, @"optimize_png": optimize, @"max_bytes": budget ?: @0} mutableCopy];
  NSDictionary *limits = @{@"png_colors": @[@2, @256], @"png_level": @[@0, @9], @"jpeg_above_bytes": @[@1, @2147483647]};
  for (NSString *key in limits) {
    id value = input[key];
    if (!value) continue;
    if (![format isEqual:@"png"] || !IntegerOption(value, [limits[key][0] integerValue], [limits[key][1] integerValue]))
      return ShatterFail(error, @"usage", @"PNG options take 2–256 colors, compression level 0–9 and a positive JPEG threshold in bytes.");
    options[key] = value;
  }
  id filter = input[@"png_filter"];
  if (filter) {
    NSArray *filters = @[@"none", @"sub", @"up", @"average", @"paeth"];
    NSUInteger choice = [filters indexOfObject:filter];
    if (![format isEqual:@"png"] || choice == NSNotFound)
      return ShatterFail(error, @"usage", @"Choose a PNG filter of none, sub, up, average or paeth.");
    options[@"png_filter"] = filter;
    options[@"filter_id"] = @(choice);
  }
  id dither = input[@"dither"];
  if (dither) {
    if (!options[@"png_colors"] || CFGetTypeID((__bridge CFTypeRef)dither) != CFBooleanGetTypeID())
      return ShatterFail(error, @"usage", @"Use true or false for dither with a PNG palette.");
    options[@"dither"] = dither;
  }
  id chroma = input[@"jpeg_chroma"];
  if (chroma) {
    if ((!options[@"jpeg_above_bytes"] && ![format isEqual:@"jpeg"]) || ![@[@"4:4:4", @"4:2:2", @"4:2:0"] containsObject:chroma])
      return ShatterFail(error, @"usage", @"Choose JPEG chroma 4:4:4, 4:2:2 or 4:2:0.");
    options[@"jpeg_chroma"] = chroma;
    if (ShatterPath(input[@"jpeg_encoder"])) options[@"jpeg_encoder"] = input[@"jpeg_encoder"];
  }
  id depth = input[@"bmp_depth"];
  if (depth) {
    if (![format isEqual:@"bmp"] || !IntegerOption(depth, 1, 32) || ![@[@1, @4, @8, @16, @24, @32] containsObject:depth])
      return ShatterFail(error, @"usage", @"Choose a BMP depth of 1, 4, 8, 16, 24 or 32.");
    options[@"bmp_depth"] = depth;
  }
  return options;
}

NSData *ShatterReadMedia(NSString *path, NSUInteger megabytes, ShatterError error) {
  if (!ShatterPath(path) || !path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute file path.");
  int fd = open(path.fileSystemRepresentation, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
  if (fd < 0) {
    if (errno == ENOENT) return ShatterFail(error, @"not-found", @"The file was not found.");
    if (errno == EACCES || errno == EPERM) return ShatterFail(error, @"permission", @"Check access to the file.");
    return ShatterFail(error, @"refused", @"Choose a readable regular file.");
  }
  NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
  struct stat before, after;
  if (fstat(fd, &before) || !S_ISREG(before.st_mode) || before.st_size <= 0)
    return ShatterFail(error, @"refused", @"Choose a nonempty regular file.");
  if ((uint64_t)before.st_size > megabytes * 1048576)
    return ShatterFail(error, @"refused", [NSString stringWithFormat:@"Choose a file up to %lu MiB.", (unsigned long)megabytes]);
  NSData *source = [file readDataUpToLength:(NSUInteger)before.st_size + 1 error:nil];
  if (!source || fstat(file.fileDescriptor, &after)) return ShatterFail(error, @"failed", @"Could not read the file.");
  if (source.length != (NSUInteger)before.st_size || before.st_size != after.st_size ||
      before.st_mtimespec.tv_sec != after.st_mtimespec.tv_sec || before.st_mtimespec.tv_nsec != after.st_mtimespec.tv_nsec)
    return ShatterFail(error, @"conflict", @"The file changed while Shatter was reading it.");
  return source;
}

static NSString *AnimationDictionary(NSString *type);

BOOL ShatterPictureFits(CGImageSourceRef source, ShatterError error) {
  size_t count = source ? CGImageSourceGetCount(source) : 0;
  if (!count || CGImageSourceGetStatus(source) != kCGImageStatusComplete) {
    ShatterFail(error, @"refused", @"Choose a complete, readable picture.");
    return NO;
  }
  if (count > 20000) {
    ShatterFail(error, @"refused", @"Choose a picture with at most 20,000 frames.");
    return NO;
  }
  NSString *animation = count > 1 ? AnimationDictionary((__bridge NSString *)CGImageSourceGetType(source)) : nil;
  uint64_t remaining = 2147483648ULL;
  double elapsed = 0;
  for (size_t i = 0; i < count; i++) @autoreleasepool {
    NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
    uint64_t w = [info[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedLongLongValue];
    uint64_t h = [info[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedLongLongValue];
    if (!w || !h || w > 131072 || h > 131072 || w * h > 134217728) {
      ShatterFail(error, @"refused", @"Choose a readable picture up to 128 megapixels and 131072 pixels per side.");
      return NO;
    }
    if (animation ? w * h > 32000000 : w * h > remaining) {
      ShatterFail(error, @"refused", @"Use fewer or smaller frames. An animation frame can have up to 32 million pixels.");
      return NO;
    }
    if (!animation) remaining -= w * h;
    else {
      NSDictionary *timing = info[animation];
      double delay = [timing[@"UnclampedDelayTime"] doubleValue];
      if (!(delay > 0)) delay = [timing[@"DelayTime"] doubleValue];
      elapsed += delay > 0 ? delay : .1;
      if (!isfinite(delay) || elapsed > 3600.000001) {
        ShatterFail(error, @"refused", @"Choose an animation lasting at most one hour.");
        return NO;
      }
    }
  }
  return YES;
}

static BOOL CompleteGIF(const uint8_t *p, NSUInteger n) {
  if (n < 14) return NO;
  if (p[n-1] == 0x3b) return YES;
  NSUInteger pos = 13 + ((p[10] & 128) ? 6 << (p[10] & 7) : 0);
  while (pos < n) {
    uint8_t tag = p[pos++];
    if (tag == 0x3b) return YES;
    if (tag == 0x2c) {
      if (n - pos < 10) return NO;
      pos += 10 + ((p[pos+8] & 128) ? 6 << (p[pos+8] & 7) : 0);
    } else if (tag == 0x21) pos++;
    else return NO;
    while (pos < n && p[pos]) pos += p[pos] + 1;
    pos++;
  }
  return NO;
}

static BOOL CompletePicture(NSData *data, NSString *type) {
  const uint8_t *p = data.bytes;
  NSUInteger n = data.length;
  if ([type isEqual:UTTypePNG.identifier]) {
    for (NSUInteger i = 8; i + 12 <= n;) {
      uint32_t size = OSReadBigInt32(p, i);
      if (size > n - i - 12) return NO;
      if (!memcmp(p + i + 4, "IEND", 4)) return !size;
      i += 12ULL + size;
    }
    return NO;
  }
  if ([type isEqual:UTTypeJPEG.identifier]) {
    for (NSUInteger i = n; i > 1; i--) if (p[i-1] == 0xd9 && p[i-2] == 0xff) return YES;
    return NO;
  }
  if ([type isEqual:UTTypeGIF.identifier]) return CompleteGIF(p, n);
  if ([type isEqual:UTTypeWebP.identifier]) return n >= 12 && OSReadLittleInt32(p, 4) <= n - 8;
  return YES;
}

CGImageSourceRef ShatterOpenPicture(NSString *path, NSData **bytes, ShatterError error) {
  NSData *data = ShatterReadMedia(path, 512, error);
  if (!data) return NULL;
  CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
  if (!ShatterPictureFits(source, error)) {
    if (source) CFRelease(source);
    return NULL;
  }
  if (!CompletePicture(data, (__bridge NSString *)CGImageSourceGetType(source))) {
    CFRelease(source);
    ShatterFail(error, @"refused", @"The picture is incomplete. Choose a complete file.");
    return NULL;
  }
  if (bytes) *bytes = data;
  return source;
}

CIImage *ShatterReadImage(NSString *path, NSString *code, NSString *message, ShatterError error) {
  CGImageSourceRef source = ShatterOpenPicture(path, NULL, error);
  if (!source) return nil;
  NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  int orientation = [info[(__bridge NSString *)kCGImagePropertyOrientation] intValue];
  CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
  CFRelease(source);
  if (!image) return ShatterFail(error, code, message);
  CIImage *pixels = ShatterOrientedImage(image, orientation);
  CGImageRelease(image);
  return pixels;
}

CIImage *ShatterOrientedImage(CGImageRef image, int orientation) {
  CIImage *pixels = [CIImage imageWithCGImage:image];
  return orientation >= 2 && orientation <= 8 ? [pixels imageByApplyingOrientation:orientation] : pixels;
}

BOOL ShatterPublish(int from, const char *source, int to, const char *name) {
  if (!renameatx_np(from, source, to, name, RENAME_EXCL)) return YES;
  if (errno != ENOTSUP && errno != EINVAL) return NO;
  struct stat info;
  if (fstatat(from, source, &info, AT_SYMLINK_NOFOLLOW)) return NO;
  if (S_ISDIR(info.st_mode)) {
    if (!fstatat(to, name, &info, AT_SYMLINK_NOFOLLOW)) { errno = EEXIST; return NO; }
    return !renameat(from, source, to, name);
  }
  int in = openat(from, source, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
  if (in < 0) return NO;
  int out = openat(to, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
  BOOL copied = out >= 0 && !fcopyfile(in, out, NULL, COPYFILE_DATA);
  int cause = errno;
  close(in);
  if (out >= 0 && close(out)) copied = NO;
  if (copied) unlinkat(from, source, 0);
  else if (out >= 0) unlinkat(to, name, 0);
  errno = cause;
  return copied;
}

BOOL ShatterWriteImage(NSData *data, NSString *path, NSDataWritingOptions mode, ShatterError error) {
  return ShatterWriteImageForRequest(data, path, mode, nil, error);
}

BOOL ShatterWriteImageForRequest(NSData *data, NSString *path, NSDataWritingOptions mode, NSDictionary *input, ShatterError error) {
  if (ShatterFilmClientGone(input)) {
    ShatterFail(error, @"refused", @"The picture request was canceled.");
    return NO;
  }
  if (!data.length || data.length > 512 * 1048576) {
    ShatterFail(error, @"refused", @"Choose a smaller output. The file must contain data and fit in 512 MiB.");
    return NO;
  }
  BOOL exclusive = (mode & NSDataWritingWithoutOverwriting) != 0;
  if (!exclusive && [input[@"client"] ?: @(-1) intValue] < 0) {
    NSError *cause = nil;
    if ([data writeToFile:path options:NSDataWritingAtomic error:&cause]) return YES;
    *error = cause;
    return NO;
  }
  NSString *stage = [path.stringByDeletingLastPathComponent stringByAppendingPathComponent:
      [@".shatter-" stringByAppendingString:NSUUID.UUID.UUIDString]];
  int fd = open(stage.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
  if (fd < 0) {
    ShatterFail(error, @"failed", @"Could not stage the file. Check the output folder.");
    return NO;
  }
  NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
  BOOL published = NO;
  @try {
    if (![file writeData:data error:nil] || ![file closeAndReturnError:nil]) {
      ShatterFail(error, @"failed", @"Could not finish the file. Check free disk space.");
      return NO;
    }
    if (ShatterFilmClientGone(input)) {
      ShatterFail(error, @"refused", @"The picture request was canceled.");
      return NO;
    }
    published = exclusive ? ShatterPublish(AT_FDCWD, stage.fileSystemRepresentation, AT_FDCWD, path.fileSystemRepresentation)
                          : rename(stage.fileSystemRepresentation, path.fileSystemRepresentation) == 0;
    if (published) return YES;
    if (errno == EEXIST) ShatterFail(error, @"conflict", @"Choose a new output path.");
    else ShatterFail(error, @"failed", @"Could not save the file. Check the output folder.");
    return NO;
  } @finally {
    if (!published) unlink(stage.fileSystemRepresentation);
  }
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
  if (!info) return NULL;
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

static BOOL CopyPixels(CGImageRef image, CGColorSpaceRef space, void *pixels, size_t stride, CGBitmapInfo layout) {
  vImage_CGImageFormat format = {.bitsPerComponent = 8, .bitsPerPixel = 32, .colorSpace = space,
    .bitmapInfo = layout};
  vImage_Buffer buffer = {pixels, CGImageGetHeight(image), CGImageGetWidth(image), stride};
  return vImageBuffer_InitWithCGImage(&buffer, &format, NULL, image, kvImageNoAllocate) == kvImageNoError;
}

BOOL ShatterRGBA(CGImageRef image, CGColorSpaceRef space, void *pixels, size_t stride) {
  return CopyPixels(image, space, pixels, stride, kCGBitmapByteOrder32Big | (CGBitmapInfo)kCGImageAlphaLast);
}

static BOOL ImportWebP(CGImageRef image, WebPPicture *picture) {
  picture->width = (int)CGImageGetWidth(image);
  picture->height = (int)CGImageGetHeight(image);
  if (!WebPPictureAlloc(picture)) return NO;
  return CopyPixels(image, CGImageGetColorSpace(image), picture->argb, picture->argb_stride * sizeof(uint32_t),
                    kCGBitmapByteOrder32Host | (CGBitmapInfo)kCGImageAlphaFirst);
}

static NSData *WebPStill(CGImageRef image, double quality, BOOL lossless, BOOL keep, ShatterError error) {
  WebPConfig config;
  WebPPicture picture;
  if (!WebPConfigInit(&config) || !WebPPictureInit(&picture)) {
    return ShatterFail(error, @"failed", @"Could not initialize the WebP encoder.");
  }
  config.lossless = lossless;
  config.exact = lossless;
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

typedef struct {
  uint64_t sum[4];
  uint32_t count;
  uint16_t bin;
  uint8_t rgba[4];
} PaletteColor;

typedef struct {
  size_t first, count;
  unsigned axis, range;
} PaletteBox;

static size_t ColorBin(const uint8_t *p) {
  return ((p[0] >> 4) << 11) | ((p[1] >> 4) << 7) | ((p[2] >> 4) << 3) | (p[3] >> 5);
}

static PaletteBox DescribeBox(PaletteColor *colors, size_t first, size_t count) {
  PaletteBox box = {first, count, 0, 0};
  for (unsigned c = 0; c < 4; c++) {
    unsigned low = 255, high = 0;
    for (size_t i = first; i < first + count; i++) {
      low = MIN(low, colors[i].rgba[c]);
      high = MAX(high, colors[i].rgba[c]);
    }
    if (high - low > box.range) {
      box.axis = c;
      box.range = high - low;
    }
  }
  return box;
}

static int CompareColor(void *context, const void *left, const void *right) {
  unsigned axis = *(unsigned *)context;
  const PaletteColor *a = left, *b = right;
  int difference = (int)a->rgba[axis] - b->rgba[axis];
  return difference ? difference : (int)a->bin - b->bin;
}

static unsigned ClosestColor(const uint8_t *pixel, const uint8_t (*colors)[4], unsigned count) {
  unsigned distance = UINT_MAX, best = 0;
  for (unsigned i = 0; i < count; i++) {
    unsigned next = 0;
    for (unsigned c = 0; c < 4; c++) {
      int delta = (int)pixel[c] - colors[i][c];
      next += delta * delta * (c == 3 ? 2 : 1);
    }
    if (next < distance) { best = i; distance = next; }
  }
  return best;
}

NSData *ShatterIndexedPixels(CGImageRef image, unsigned limit, BOOL dither,
                              NSMutableData *palette, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image), count = w * h;
  if (count > 67108864) return ShatterFail(error, @"refused", @"Choose a palette picture up to 64 megapixels.");
  NSMutableData *pixels = [NSMutableData dataWithLength:count * 4];
  BOOL p3 = ShatterDisplayP3(CGImageGetColorSpace(image));
  CGColorSpaceRef space = CGColorSpaceCreateWithName(p3 ? kCGColorSpaceDisplayP3 : kCGColorSpaceSRGB);
  BOOL ready = ShatterRGBA(image, space, pixels.mutableBytes, w * 4);
  CGColorSpaceRelease(space);
  if (!ready) return ShatterFail(error, @"failed", @"Could not prepare the palette picture.");
  uint8_t (*rgba)[4] = pixels.mutableBytes;
  NSMutableData *indexes = [NSMutableData dataWithLength:count];
  uint8_t *indices = indexes.mutableBytes;
  uint32_t keys[1024] = {0};
  uint16_t slots[1024] = {0};
  uint8_t colors[256][4];
  unsigned used = 0;
  BOOL exact = YES;
  for (size_t i = 0; i < count; i++) {
    uint8_t *pixel = rgba[i];
    if (!exact) continue;
    uint32_t key;
    memcpy(&key, pixel, sizeof key);
    unsigned slot = (key * 2654435761U) >> 22;
    while (slots[slot] && keys[slot] != key) slot = (slot + 1) & 1023;
    if (!slots[slot]) {
      if (used == limit) { exact = NO; continue; }
      keys[slot] = key;
      memcpy(colors[used], pixel, 4);
      slots[slot] = ++used;
    }
    indices[i] = slots[slot] - 1;
  }
  if (!exact) {
    const size_t bins = 32768;
    NSMutableData *histogram = [NSMutableData dataWithLength:bins * sizeof(PaletteColor)];
    PaletteColor *entries = histogram.mutableBytes;
    for (size_t i = 0; i < count; i++) {
      PaletteColor *entry = &entries[ColorBin(rgba[i])];
      entry->count++;
      for (unsigned c = 0; c < 4; c++) entry->sum[c] += rgba[i][c];
    }
    size_t active = 0;
    for (size_t i = 0; i < bins; i++) {
      if (!entries[i].count) continue;
      entries[i].bin = i;
      for (unsigned c = 0; c < 4; c++) entries[i].rgba[c] = entries[i].sum[c] / entries[i].count;
      entries[active++] = entries[i];
    }
    PaletteBox boxes[256] = {DescribeBox(entries, 0, active)};
    used = 1;
    while (used < limit) {
      unsigned largest = 0, range = 0;
      for (unsigned i = 0; i < used; i++) {
        if (boxes[i].count > 1 && boxes[i].range > range) { largest = i; range = boxes[i].range; }
      }
      if (!range) break;
      PaletteBox box = boxes[largest];
      PaletteColor *begin = entries + box.first;
      qsort_r(begin, box.count, sizeof *begin, &box.axis, CompareColor);
      uint64_t total = 0, before = begin[0].count;
      for (size_t i = 0; i < box.count; i++) total += begin[i].count;
      size_t split = 1;
      while (split + 1 < box.count && before < total / 2) before += begin[split++].count;
      boxes[largest] = DescribeBox(entries, box.first, split);
      boxes[used++] = DescribeBox(entries, box.first + split, box.count - split);
    }
    for (unsigned i = 0; i < used; i++) {
      PaletteBox box = boxes[i];
      uint64_t weight = 0, totals[4] = {0};
      for (size_t j = box.first; j < box.first + box.count; j++) {
        weight += entries[j].count;
        for (unsigned c = 0; c < 4; c++) totals[c] += entries[j].sum[c];
      }
      for (unsigned c = 0; c < 4; c++) colors[i][c] = (totals[c] + weight / 2) / weight;
    }
    uint16_t lookup[32768] = {0};
    const int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
    for (size_t i = 0; i < count; i++) {
      uint8_t p[4];
      memcpy(p, rgba[i], 4);
      if (dither && p[3]) {
        int shift = (bayer[(i / w % 4) * 4 + i % w % 4] * 2 - 15) * 2;
        for (unsigned c = 0; c < 3; c++) p[c] = MIN(255, MAX(0, (int)p[c] + shift));
      }
      size_t bin = ColorBin(p);
      if (!lookup[bin]) {
        uint8_t center[4] = { (p[0] & 240) + 8, (p[1] & 240) + 8, (p[2] & 240) + 8, (p[3] & 224) + 16 };
        lookup[bin] = ClosestColor(center, colors, used) + 1;
      }
      indices[i] = lookup[bin] - 1;
    }
  }
  [palette appendBytes:colors length:used * 4];
  return indexes;
}

static void AppendChunk(NSMutableData *data, const char *type, NSData *payload);

static BOOL AppendPNGProfile(NSMutableData *output, NSData *profile) {
  uLong size = profile.length;
  if (!size) return NO;
  uLongf capacity = compressBound(size);
  NSMutableData *chunk = [NSMutableData dataWithLength:5 + capacity];
  uint8_t *out = chunk.mutableBytes;
  memcpy(out, "ICC", 3);
  if (compress(out + 5, &capacity, profile.bytes, size) != Z_OK) return NO;
  chunk.length = 5 + capacity;
  AppendChunk(output, "iCCP", chunk);
  return YES;
}

static unsigned PNGPredict(unsigned a, unsigned b, unsigned c, unsigned filter) {
  switch (filter) {
    case 1: return a;
    case 2: return b;
    case 3: return (a + b) / 2;
    case 4: {
      int p = (int)a + (int)b - (int)c;
      int pa = abs(p - (int)a), pb = abs(p - (int)b), pc = abs(p - (int)c);
      return pa <= pb && pa <= pc ? a : (pb <= pc ? b : c);
    }
    default: return 0;
  }
}

static NSData *PalettePNG(CGImageRef image, NSDictionary *options, ShatterError error) {
  NSMutableData *palette = [NSMutableData data];
  unsigned limit = [options[@"png_colors"] unsignedIntValue];
  NSData *indices = ShatterIndexedPixels(image, limit, [options[@"dither"] boolValue], palette, error);
  if (!indices) return nil;
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  NSMutableData *raw = [NSMutableData dataWithLength:(w + 1) * h];
  const uint8_t *pixels = indices.bytes;
  uint8_t *rows = raw.mutableBytes;
  unsigned filter = [options[@"filter_id"] unsignedIntValue];
  for (size_t y = 0; y < h; y++) {
    uint8_t *row = rows + y * (w + 1);
    row[0] = filter;
    for (size_t x = 0; x < w; x++) {
      size_t i = y * w + x;
      row[x + 1] = pixels[i] - PNGPredict(x ? pixels[i - 1] : 0, y ? pixels[i - w] : 0,
                                          x && y ? pixels[i - w - 1] : 0, filter);
    }
  }
  uLongf size = compressBound(raw.length);
  NSMutableData *compressed = [NSMutableData dataWithLength:size];
  int level = options[@"png_level"] ? [options[@"png_level"] intValue] : Z_DEFAULT_COMPRESSION;
  if (compress2(compressed.mutableBytes, &size, raw.bytes, raw.length, level) != Z_OK)
    return ShatterFail(error, @"failed", @"Could not compress the palette PNG.");
  compressed.length = size;
  NSMutableData *png = [NSMutableData dataWithBytes:"\x89PNG\r\n\x1a\n" length:8];
  uint8_t header[13] = {0};
  OSWriteBigInt32(header, 0, (uint32_t)w);
  OSWriteBigInt32(header, 4, (uint32_t)h);
  header[8] = 8;
  header[9] = 3;
  NSMutableData *rgb = [NSMutableData data], *alpha = [NSMutableData data];
  const uint8_t (*colors)[4] = palette.bytes;
  BOOL translucent = NO;
  for (size_t i = 0; i < palette.length / 4; i++) {
    [rgb appendBytes:colors[i] length:3];
    [alpha appendBytes:colors[i] + 3 length:1];
    translucent |= colors[i][3] < 255;
  }
  uint8_t intent = 0;
  AppendChunk(png, "IHDR", [NSData dataWithBytes:header length:sizeof header]);
  if (ShatterDisplayP3(CGImageGetColorSpace(image))) {
    NSData *icc = CFBridgingRelease(CGColorSpaceCopyICCData(CGImageGetColorSpace(image)));
    if (!AppendPNGProfile(png, icc)) return ShatterFail(error, @"failed", @"Could not write the PNG color profile.");
  } else AppendChunk(png, "sRGB", [NSData dataWithBytes:&intent length:1]);
  AppendChunk(png, "PLTE", rgb);
  if (translucent) AppendChunk(png, "tRNS", alpha);
  AppendChunk(png, "IDAT", compressed);
  AppendChunk(png, "IEND", [NSData data]);
  return png;
}

static NSData *Bitmap(CGImageRef image, unsigned depth, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image), stride = ((w * depth + 31) / 32) * 4;
  unsigned capacity = depth <= 8 ? 1U << depth : 0;
  size_t offset = depth == 32 ? 122 : 54 + capacity * 4;
  NSMutableData *data = [NSMutableData dataWithLength:offset + stride * h];
  uint8_t *header = data.mutableBytes;
  header[0] = 'B';
  header[1] = 'M';
  OSWriteLittleInt32(header, 2, (uint32_t)data.length);
  OSWriteLittleInt32(header, 10, (uint32_t)offset);
  OSWriteLittleInt32(header, 14, depth == 32 ? 108 : 40);
  OSWriteLittleInt32(header, 18, (uint32_t)w);
  OSWriteLittleInt32(header, 22, (uint32_t)h);
  OSWriteLittleInt16(header, 26, 1);
  OSWriteLittleInt16(header, 28, depth);
  OSWriteLittleInt32(header, 34, (uint32_t)(stride * h));
  OSWriteLittleInt32(header, 46, capacity);
  if (capacity) {
    NSMutableData *palette = [NSMutableData data];
    NSData *indexed = ShatterIndexedPixels(image, capacity, NO, palette, error);
    if (!indexed) return nil;
    const uint8_t (*colors)[4] = palette.bytes;
    for (size_t i = 0; i < palette.length / 4; i++) {
      uint8_t *out = header + 54 + i * 4;
      out[0] = colors[i][2]; out[1] = colors[i][1]; out[2] = colors[i][0];
    }
    const uint8_t *pixels = indexed.bytes;
    for (size_t y = 0; y < h; y++) {
      uint8_t *row = header + offset + (h - 1 - y) * stride;
      for (size_t x = 0; x < w; x++) row[x * depth / 8] |= pixels[y * w + x] << (8 - depth - x * depth % 8);
    }
    return data;
  }
  NSMutableData *rgba = [NSMutableData dataWithLength:w * h * 4];
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  BOOL ready = ShatterRGBA(image, space, rgba.mutableBytes, w * 4);
  CGColorSpaceRelease(space);
  if (!ready) return ShatterFail(error, @"failed", @"Could not prepare the bitmap.");
  if (depth == 32) {
    OSWriteLittleInt32(header, 30, 3);
    OSWriteLittleInt32(header, 54, 0x00ff0000);
    OSWriteLittleInt32(header, 58, 0x0000ff00);
    OSWriteLittleInt32(header, 62, 0x000000ff);
    OSWriteLittleInt32(header, 66, 0xff000000);
    OSWriteLittleInt32(header, 70, 0x73524742);
  }
  const uint8_t (*pixels)[4] = rgba.bytes;
  for (size_t y = 0; y < h; y++) {
    uint8_t *row = header + offset + (h - 1 - y) * stride;
    for (size_t x = 0; x < w; x++) {
      const uint8_t *p = pixels[y * w + x];
      uint8_t *out = row + x * (depth / 8);
      if (depth == 16) {
        OSWriteLittleInt16(out, 0, ((p[0] >> 3) << 10) | ((p[1] >> 3) << 5) | (p[2] >> 3));
      } else {
        out[0] = p[2]; out[1] = p[1]; out[2] = p[0];
        if (depth == 32) out[3] = p[3];
      }
    }
  }
  return data;
}

static NSData *SampledJPEG(CGImageRef image, double quality, NSDictionary *options, ShatterError error) {
  NSString *program = options[@"jpeg_encoder"];
  NSFileManager *files = NSFileManager.defaultManager;
  if (!program.isAbsolutePath || ![program.lastPathComponent isEqual:@"ffmpeg"] || ![files isExecutableFileAtPath:program])
    return ShatterFail(error, @"not-found", @"JPEG chroma selection needs an installed ffmpeg. Check ffmpeg_path.");
  NSData *png = ImageIOStill(image, UTTypePNG.identifier, nil);
  if (!png) return ShatterFail(error, @"failed", @"Could not prepare pixels for ffmpeg.");
  NSString *template = [NSTemporaryDirectory() stringByAppendingPathComponent:@"shatter-jpeg.XXXXXX"];
  char *folder = strdup(template.fileSystemRepresentation);
  if (!folder) return ShatterFail(error, @"failed", @"Could not prepare a JPEG work folder.");
  NSString *dir = mkdtemp(folder) ? [files stringWithFileSystemRepresentation:folder length:strlen(folder)] : nil;
  free(folder);
  if (!dir) return ShatterFail(error, @"failed", @"Could not prepare a JPEG work folder.");
  @try {
    NSString *inPath = [dir stringByAppendingPathComponent:@"input.png"];
    NSString *outPath = [dir stringByAppendingPathComponent:@"output.jpg"];
    if (!ShatterWriteImage(png, inPath, NSDataWritingWithoutOverwriting, error)) return nil;
    NSString *sampling = [options[@"jpeg_chroma"] stringByReplacingOccurrencesOfString:@":" withString:@""];
    int scale = 2 + lround((1.0 - quality) * 29);
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:program];
    task.arguments = @[@"-nostdin", @"-v", @"error", @"-n", @"-threads", @"1", @"-filter_threads", @"1",
                       @"-protocol_whitelist", @"file", @"-f", @"png_pipe", @"-i", inPath, @"-map_metadata", @"-1", @"-frames:v", @"1", @"-c:v", @"mjpeg",
                       @"-threads", @"1", @"-pix_fmt", [NSString stringWithFormat:@"yuvj%@p", sampling],
                       @"-q:v", [NSString stringWithFormat:@"%d", scale], @"-update", @"1", outPath];
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    task.terminationHandler = ^(NSTask *finished) { dispatch_semaphore_signal(done); };
    if (![task launchAndReturnError:nil]) return ShatterFail(error, @"failed", @"Could not start ffmpeg.");
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC))) {
      if (task.running) kill(task.processIdentifier, SIGKILL);
      [task waitUntilExit];
      return ShatterFail(error, @"timeout", @"ffmpeg exceeded the JPEG encoding time limit.");
    }
    NSData *jpeg = task.terminationStatus == 0 ? [NSData dataWithContentsOfFile:outPath] : nil;
    if (jpeg.length < 2 || memcmp(jpeg.bytes, "\xff\xd8", 2))
      return ShatterFail(error, @"failed", @"ffmpeg could not write the requested JPEG chroma.");
    if (!ShatterDisplayP3(CGImageGetColorSpace(image))) return jpeg;
    NSData *icc = CFBridgingRelease(CGColorSpaceCopyICCData(CGImageGetColorSpace(image)));
    if (!icc.length || icc.length > 65519) return ShatterFail(error, @"failed", @"Could not write the JPEG color profile.");
    uint8_t marker[] = {0xff, 0xd8, 0xff, 0xe2, 0, 0};
    OSWriteBigInt16(marker, 4, (uint16_t)(icc.length + 16));
    NSMutableData *tagged = [NSMutableData dataWithBytes:marker length:sizeof marker];
    [tagged appendBytes:"ICC_PROFILE\0\1\1" length:14];
    [tagged appendData:icc];
    [tagged appendBytes:(const uint8_t *)jpeg.bytes + 2 length:jpeg.length - 2];
    return tagged;
  } @finally {
    [files removeItemAtPath:dir error:nil];
  }
}

static NSData *RecompressPNG(NSData *data, CGImageRef image, int level, BOOL smallerOnly) {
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
  if (compress2(compressed.mutableBytes, &compressedSize, raw.bytes, rawSize, level) != Z_OK ||
      (smallerOnly && compressedSize + 12 >= end - start)) return data;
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

static NSData *EncodePicture(CGImageRef image, NSDictionary *settings, double quality, ShatterError error) {
  NSString *format = settings[@"format"];
  NSString *type = PictureTypes()[format];
  BOOL lossless = [settings[@"lossless"] boolValue], keep = [settings[@"keep"] boolValue];
  if ([format isEqual:@"webp"] && (lossless || ![Writers() containsObject:type]))
    return WebPStill(image, quality, lossless, keep, error);
  if ([format isEqual:@"bmp"]) return Bitmap(image, settings[@"bmp_depth"] ? [settings[@"bmp_depth"] unsignedIntValue] : 24, error);
  if ([format isEqual:@"jpeg"] && settings[@"jpeg_chroma"]) return SampledJPEG(image, quality, settings, error);
  if ([format isEqual:@"png"] && settings[@"png_colors"]) return PalettePNG(image, settings, error);
  NSDictionary *options = @{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality: @(quality)};
  if ([format isEqual:@"tiff"]) {
    options = @{(__bridge NSString *)kCGImagePropertyTIFFDictionary:
                    @{(__bridge NSString *)kCGImagePropertyTIFFCompression: @5}};
  }
  const long filters[] = {IMAGEIO_PNG_FILTER_NONE, IMAGEIO_PNG_FILTER_SUB, IMAGEIO_PNG_FILTER_UP,
                          IMAGEIO_PNG_FILTER_AVG, IMAGEIO_PNG_FILTER_PAETH};
  if (settings[@"filter_id"]) {
    NSNumber *filter = @(filters[[settings[@"filter_id"] unsignedIntValue]]);
    options = @{(__bridge NSString *)kCGImagePropertyPNGDictionary:
                    @{(__bridge NSString *)kCGImagePropertyPNGCompressionFilter: filter}};
  }
  NSData *best = ImageIOStill(image, type, options);
  BOOL optimize = [format isEqual:@"png"] && [settings[@"optimize_png"] boolValue];
  if (optimize && !settings[@"filter_id"]) {
    for (size_t i = 0; i < sizeof filters / sizeof *filters; i++) {
      @autoreleasepool {
        NSDictionary *png = @{(__bridge NSString *)kCGImagePropertyPNGCompressionFilter: @(filters[i])};
        NSData *next = ImageIOStill(image, type, @{(__bridge NSString *)kCGImagePropertyPNGDictionary: png});
        if (next && (!best || next.length < best.length)) best = next;
      }
    }
  }
  if (best && settings[@"png_level"]) best = RecompressPNG(best, image, [settings[@"png_level"] intValue], NO);
  else if (best && optimize) best = RecompressPNG(best, image, Z_BEST_COMPRESSION, YES);
  return best ?: ShatterFail(error, @"failed", @"ImageIO could not encode this picture.");
}

static NSData *AtSize(CGImageRef image, size_t side, NSDictionary *options, double quality, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  double scale = MIN(1.0, side / (double)MAX(w, h));
  BOOL keep = [options[@"keep"] boolValue];
  NSString *format = options[@"format"];
  CGColorSpaceRef space = CGImageGetColorSpace(image);
  BOOL rgb = space && CGColorSpaceGetModel(space) == kCGColorSpaceModelRGB;
  BOOL rgbaBitmap = [format isEqual:@"bmp"] && [options[@"bmp_depth"] intValue] == 32;
  if (scale == 1 && rgb && CGImageGetBitsPerComponent(image) == 8 &&
      (keep || [(__bridge NSString *)CGColorSpaceGetName(space) isEqual:(__bridge NSString *)kCGColorSpaceSRGB]) &&
      (rgbaBitmap || [format isEqual:@"png"] || [format isEqual:@"tiff"] || [options[@"lossless"] boolValue]))
    return EncodePicture(image, options, quality, error);
  CGImageRef pixels = Normalize(image, MAX(1, lround(w * scale)), MAX(1, lround(h * scale)),
                                [@[@"jpeg", @"bmp"] containsObject:format] && !rgbaBitmap, keep, error);
  if (!pixels) return nil;
  NSData *data = EncodePicture(pixels, options, quality, error);
  CGImageRelease(pixels);
  return data;
}

static NSData *StripPNG(NSData *source, NSUInteger orientation, ShatterError error);

static NSDictionary *WritePixels(CGImageRef image, NSDictionary *input, NSDictionary *options, ShatterError error) {
  if (!image) return ShatterFail(error, @"failed", @"Could not read the picture pixels.");
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  if (!w || !h || w > 131072 || h > 131072 || w * h > 134217728)
    return ShatterFail(error, @"refused", @"Choose an output up to 128 megapixels and 131072 pixels per side.");
  size_t longest = MAX(w, h), side = longest;
  NSString *format = options[@"format"];
  if (ShatterDisplayP3(CGImageGetColorSpace(image)) &&
      ([@[@"png", @"tiff", @"jpeg", @"heic", @"avif"] containsObject:format] || [options[@"lossless"] boolValue])) {
    NSMutableDictionary *profiled = [options mutableCopy];
    profiled[@"keep"] = @YES;
    options = profiled;
  }
  CGImageAlphaInfo alpha = CGImageGetAlphaInfo(image);
  BOOL opaque = alpha == kCGImageAlphaNone || alpha == kCGImageAlphaNoneSkipFirst || alpha == kCGImageAlphaNoneSkipLast;
  BOOL lossless = [options[@"lossless"] boolValue] || ([format isEqual:@"png"] && !options[@"png_colors"]) || [format isEqual:@"tiff"] ||
      ([format isEqual:@"bmp"] && ([options[@"bmp_depth"] intValue] == 32 ||
        (opaque && (!options[@"bmp_depth"] || [options[@"bmp_depth"] intValue] == 24))));
  BOOL qualityControl = !lossless && [@[@"jpeg", @"heic", @"avif", @"webp"] containsObject:format];
  if ([format isEqual:@"webp"] && side > WEBP_MAX_DIMENSION)
    return ShatterFail(error, @"refused", @"Choose a WebP picture up to 16383 pixels per side.");
  NSUInteger budget = [options[@"max_bytes"] unsignedIntegerValue];
  if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The picture request was canceled.");
  double quality = [options[@"quality"] doubleValue], chosen = quality;
  NSData *bytes = AtSize(image, side, options, quality, error);
  if (!bytes) return nil;
  NSUInteger threshold = [options[@"jpeg_above_bytes"] unsignedIntegerValue];
  if (threshold && bytes.length > threshold) {
    NSMutableDictionary *fallback = [options mutableCopy];
    fallback[@"format"] = @"jpeg";
    for (NSString *key in @[@"png_colors", @"png_level", @"png_filter", @"filter_id", @"dither", @"jpeg_above_bytes"])
      [fallback removeObjectForKey:key];
    return WritePixels(image, input, fallback, error);
  }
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
          if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The picture request was canceled.");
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
          if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The picture request was canceled.");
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
  if ([input[@"strip_metadata"] boolValue] && [format isEqual:@"png"]) {
    bytes = StripPNG(bytes, 1, error);
    if (!bytes) return nil;
  }
  NSDataWritingOptions mode = [input[@"exclusive"] boolValue] ? NSDataWritingWithoutOverwriting : NSDataWritingAtomic;
  if (!ShatterWriteImageForRequest(bytes, out, mode, input, error)) return nil;
  double scale = side / (double)longest;
  NSMutableDictionary *result = [@{@"changed": @YES, @"path": out, @"out": out, @"format": format,
                                    @"w": @(MAX(1, lround(w * scale))), @"h": @(MAX(1, lround(h * scale))),
                                    @"bytes": @(bytes.length), @"lossless": lossless ? @YES : @NO} mutableCopy];
  if (qualityControl) result[@"quality"] = @(chosen * 100);
  if ([format isEqual:@"png"]) result[@"optimize_png"] = options[@"optimize_png"];
  for (NSString *key in @[@"png_colors", @"png_level", @"png_filter", @"dither", @"bmp_depth"])
    if (options[key]) result[key] = options[key];
  if ([format isEqual:@"jpeg"] && options[@"jpeg_chroma"]) result[@"jpeg_chroma"] = options[@"jpeg_chroma"];
  if (budget) result[@"max_bytes"] = @(budget);
  return result;
}

static NSData *AnimationData(NSDictionary *input, NSString *format, NSDictionary *options, size_t w, size_t h, NSArray<NSNumber *> *stamps,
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
      if (ShatterFilmClientGone(input)) {
        ShatterFail(error, @"refused", @"The animation export was canceled.");
        ok = NO;
        break;
      }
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
  if (times.firstObject.doubleValue != 0 || times.lastObject.doubleValue > 3600000)
    return ShatterFail(error, @"refused", @"Choose an animation lasting at most one hour.");
  for (NSUInteger i = 1; i < times.count; i++) {
    if (!IntegerOption(times[i], 1, 3600000) || times[i].integerValue <= times[i-1].integerValue)
      return ShatterFail(error, @"refused", @"Choose frames with increasing times.");
  }
  NSUInteger count = times.count - 1;
  if (!budget && w * h * count > 240000000)
    return ShatterFail(error, @"refused", @"Use a shorter clip, fewer frames or a smaller width.");
  if ([input[@"dry"] boolValue])
    return @{@"dry": @YES, @"changed": @NO, @"format": format, @"path": options[@"path"]};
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
        NSData *data = AnimationData(input, format, encoding, w, h, stamps, loops, frameAt, until, error);
        if (!data) return nil;
        if (!budget || data.length <= budget) {
          NSString *out = options[@"path"];
          NSDataWritingOptions mode = [input[@"exclusive"] boolValue] ? NSDataWritingWithoutOverwriting : NSDataWritingAtomic;
          CGImageSourceRef check = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
          BOOL complete = ShatterPictureFits(check, error);
          size_t frames = complete ? CGImageSourceGetCount(check) : 0;
          if (check) CFRelease(check);
          if (!complete || !ShatterWriteImageForRequest(data, out, mode, input, error)) return nil;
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
  if (!info) return nil;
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
  NSString *format = options[@"format"];
  NSString *key = AnimationDictionary((__bridge NSString *)CGImageSourceGetType(source));
  NSUInteger count = CGImageSourceGetCount(source);
  if (!thumb && count && ([format isEqual:@"apng"] || ([format isEqual:@"webp"] && key && count > 1))) {
    return WriteAnimation(source, input, options, key ? count : 1, key, error);
  }
  if ([input[@"dry"] boolValue])
    return @{@"dry": @YES, @"changed": @NO, @"format": format, @"path": options[@"path"]};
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
  CGImageSourceRef source = ShatterOpenPicture(path, NULL, error);
  if (!source) return nil;
  NSDictionary *result = WritePicture(source, input, thumb, error);
  CFRelease(source);
  return result;
}

static NSObject *BoardGate(void) {
  static NSObject *gate;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ gate = [NSObject new]; });
  return gate;
}

static atomic_bool slowOwner;
static BOOL boardHeld;
static NSMutableArray *boardReaders, *boardWriters;

static BOOL TakeBoard(BOOL writer, dispatch_time_t deadline) {
  dispatch_semaphore_t turn = dispatch_semaphore_create(0);
  NSMutableArray *line;
  @synchronized (BoardGate()) {
    if (!boardHeld) {
      boardHeld = YES;
      return YES;
    }
    if (!boardReaders) {
      boardReaders = [NSMutableArray array];
      boardWriters = [NSMutableArray array];
    }
    line = writer ? boardWriters : boardReaders;
    [line addObject:turn];
  }
  if (!dispatch_semaphore_wait(turn, deadline)) return YES;
  @synchronized (BoardGate()) {
    if ([line indexOfObjectIdenticalTo:turn] == NSNotFound) return YES;
    [line removeObjectIdenticalTo:turn];
    return NO;
  }
}

static void ReleaseBoard(BOOL writer) {
  @synchronized (BoardGate()) {
    NSMutableArray *line = writer ? boardReaders : boardWriters;
    if (!line.count) line = writer ? boardWriters : boardReaders;
    if (line.count) {
      dispatch_semaphore_t turn = line.firstObject;
      [line removeObjectAtIndex:0];
      dispatch_semaphore_signal(turn);
    } else {
      boardHeld = NO;
    }
  }
}

BOOL ShatterBoardEvent(dispatch_block_t work) {
  if (!TakeBoard(NO, dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC))) return NO;
  @try {
    return ShatterCallback(work);
  } @finally {
    ReleaseBoard(NO);
  }
}

NSDictionary *ShatterBoardAccess(BOOL read, ShatterError error, NSDictionary *(^work)(ShatterError)) {
  dispatch_time_t until = dispatch_time(DISPATCH_TIME_NOW, (read ? 750 : 150) * NSEC_PER_MSEC);
  if (!TakeBoard(!read, until)) return ShatterFail(error, @"busy", @"Waiting for the clipboard owner.");
  if (!read) {
    @try {
      return work(error);
    } @finally {
      ReleaseBoard(YES);
    }
  }
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block NSDictionary *reply = nil;
  __block NSError *failure = nil;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      if (!ShatterCallback(^{ reply = work(&failure); }))
        failure = ShatterRefusal(@"conflict", @"The clipboard is no longer available.");
    }
    atomic_store(&slowOwner, false);
    ReleaseBoard(NO);
    dispatch_semaphore_signal(done);
  });
  if (dispatch_semaphore_wait(done, until))
    return ShatterFail(error, @"timeout", @"The clipboard owner did not answer.");
  *error = failure;
  return reply;
}

static NSString *BoardName(NSDictionary *input) {
  NSString *name = input[@"pasteboard"];
  if (name.length && ![name isEqual:NSPasteboardNameGeneral]) return name;
  if (!shatter_resident() || shatter_development()) {
    return [NSString stringWithFormat:@"si.wlkr.shatter.dev.%d", getpid()];
  }
  return NSPasteboardNameGeneral;
}

NSPasteboard *ShatterBoard(NSDictionary *input) {
  NSString *name = BoardName(input);
  return [name isEqual:NSPasteboardNameGeneral] ? NSPasteboard.generalPasteboard : [NSPasteboard pasteboardWithName:name];
}

static BOOL PrivateTypes(NSArray<NSPasteboardType> *types) {
  for (NSString *type in types) {
    NSString *name = type.lowercaseString;
    if ([name isEqual:@"org.nspasteboard.concealedtype"] || [name isEqual:@"org.nspasteboard.transienttype"] ||
        [name isEqual:@"de.petermaurer.transientpasteboardtype"] || [name isEqual:@"com.agilebits.onepassword"]) return YES;
  }
  return NO;
}

BOOL ShatterPrivateBoard(NSPasteboard *board, NSArray<NSPasteboardItem *> *items) {
  if (PrivateTypes(board.types)) return YES;
  for (NSPasteboardItem *item in items) if (PrivateTypes(item.types)) return YES;
  return NO;
}

static NSURL *ClipboardFolder(NSString *root, NSString *board) {
  NSData *name = [board dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(name.bytes, (CC_LONG)name.length, digest);
  NSMutableString *key = [NSMutableString stringWithCapacity:sizeof digest * 2];
  for (size_t i = 0; i < sizeof digest; i++) [key appendFormat:@"%02x", digest[i]];
  return [[NSURL fileURLWithPath:root isDirectory:YES] URLByAppendingPathComponent:key isDirectory:YES];
}

static NSString *PredictionType(NSString *marker, NSInteger change) {
  return [NSString stringWithFormat:@"si.wlkr.shatter.prediction.%@.%ld", marker, (long)change];
}

static NSDictionary *RetractPrediction(NSDictionary *input, ShatterError error) {
  NSString *marker = input[@"marker"];
  NSString *text = input[@"text"];
  NSString *name = input[@"pasteboard"];
  if (![marker isKindOfClass:NSString.class] || ![[NSUUID alloc] initWithUUIDString:marker] ||
      ![text isKindOfClass:NSString.class] || !text.length || ![name isKindOfClass:NSString.class] || !name.length)
    return ShatterFail(error, @"usage", @"Invalid predicted link receipt.");
  NSPasteboard *board = ShatterBoard(input);
  NSInteger change = board.changeCount;
  if (![board.types containsObject:PredictionType(marker, change)] || board.changeCount != change)
    return @{@"changed": @NO};
  [board clearContents];
  return @{@"changed": @YES};
}

static NSDictionary *PublishClipboard(NSDictionary *plan, NSNumber *initial, ShatterError error) {
  NSString *name = plan[@"pasteboard"];
  NSPasteboard *board = [name isEqual:NSPasteboardNameGeneral] ? NSPasteboard.generalPasteboard : [NSPasteboard pasteboardWithName:name];
  BOOL clear = [plan[@"clear"] boolValue];
  NSPasteboardItem *item = [NSPasteboardItem new];
  NSData *png = plan[@"png"];
  BOOL ready = clear || (png ? [item setData:png forType:NSPasteboardTypePNG] : [item setString:plan[@"text"] forType:NSPasteboardTypeString]);
  if (!ready || (plan[@"url"] && ![item setString:plan[@"url"] forType:NSPasteboardTypeFileURL]))
    return ShatterFail(error, @"failed", @"Could not prepare the clipboard item.");
  NSInteger current = board.changeCount;
  if (initial && clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) >= [plan[@"deadline"] unsignedLongLongValue])
    return ShatterFail(error, @"timeout", @"The clipboard writer expired before copying.");
  if ((initial && initial.integerValue != current) || (clear && ![plan[@"change"] isEqual:@(current)]))
    return ShatterFail(error, @"conflict", @"The clipboard changed. The newer copy was kept.");
  if (plan[@"if_change"] && current != [plan[@"if_change"] integerValue]) return @{@"changed":@NO};
  NSInteger change = [board clearContents];
  if (clear) return @{@"changed":@YES, @"change":@(change)};
  NSString *marker = plan[@"prediction_marker"];
  if (marker && ![item setString:@"1" forType:PredictionType(marker, change)])
    return ShatterFail(error, @"failed", @"Could not mark the predicted link.");
  if (![board writeObjects:@[item]]) return ShatterFail(error, @"busy", @"The clipboard changed. Try copying again.");
  return @{@"changed":@YES, @"kind":png ? @"image" : @"text", @"change":@(change)};
}

static const NSUInteger BoardLimit = 64 * 1024 * 1024;

uint8_t shatter_board_writer(void) {
  @autoreleasepool {
    pid_t parent = getppid();
    char resident[PROC_PIDPATHINFO_MAXSIZE], self[PROC_PIDPATHINFO_MAXSIZE];
    struct stat in, out;
    if (parent <= 1 || proc_pidpath(parent, resident, sizeof resident) <= 0 ||
        proc_pidpath(getpid(), self, sizeof self) <= 0 || strcmp(resident, self) != 0 ||
        fstat(STDIN_FILENO, &in) || fstat(STDOUT_FILENO, &out) || !S_ISFIFO(in.st_mode) || !S_ISFIFO(out.st_mode)) return 1;
    alarm(3);
    NSString *name = NSProcessInfo.processInfo.environment[@"SHATTER_WRITE_BOARD"];
    if (!name.length || (shatter_development() && [name isEqual:NSPasteboardNameGeneral])) return 1;
    NSPasteboard *board = [name isEqual:NSPasteboardNameGeneral] ? NSPasteboard.generalPasteboard : [NSPasteboard pasteboardWithName:name];
    NSNumber *initial = @(board.changeCount);
    NSMutableData *bytes = [NSMutableData data];
    while (bytes.length <= BoardLimit) {
      @autoreleasepool {
        NSData *part = [NSFileHandle.fileHandleWithStandardInput readDataOfLength:65536];
        if (!part.length) break;
        [bytes appendData:part];
      }
    }
    if (bytes.length > BoardLimit) return 1;
    NSDictionary *plan = [NSPropertyListSerialization propertyListWithData:bytes options:NSPropertyListImmutable format:nil error:nil];
    if (![plan isKindOfClass:NSDictionary.class] || ![plan[@"pasteboard"] isEqual:name] ||
        ![plan[@"parent"] isEqual:@(parent)] || getppid() != parent) return 1;
    NSError *error = nil;
    NSDictionary *answer = PublishClipboard(plan, initial, &error);
    if (!answer) answer = @{@"code":error.domain ?: @"failed", @"error":error.localizedDescription ?: @"Could not copy."};
    NSData *reply = [NSJSONSerialization dataWithJSONObject:answer options:0 error:nil];
    if (!reply.length || reply.length > 4096 || ![NSFileHandle.fileHandleWithStandardOutput writeData:reply error:nil]) return 1;
    return 0;
  }
}

static NSDictionary *UnconfirmedClipboard(void) {
  return @{@"code":@"timeout", @"unconfirmed":@YES, @"error":@"The clipboard writer did not confirm the change. Check before trying again."};
}

static NSDictionary *IsolatedWrite(NSMutableDictionary *plan, ShatterError error) {
  dispatch_time_t limit = dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC);
  plan[@"deadline"] = @(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) + 1500 * NSEC_PER_MSEC);
  char exe[PROC_PIDPATHINFO_MAXSIZE];
  if (proc_pidpath(getpid(), exe, sizeof exe) <= 0) return ShatterFail(error, @"failed", @"Could not start the clipboard writer.");
  NSData *data = [NSPropertyListSerialization dataWithPropertyList:plan format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
  if (!data || data.length > BoardLimit) return ShatterFail(error, @"busy", @"The clipboard is busy. Try copying again.");
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@(exe)];
  task.arguments = @[@"--pasteboard-writer"];
  NSString *home = NSProcessInfo.processInfo.environment[@"SHATTER_HOME"];
  task.environment = @{@"SHATTER_HOME":home ?: @"", @"BLOOD_THREADS":@"1", @"SHATTER_WRITE_BOARD":plan[@"pasteboard"]};
  NSPipe *input = NSPipe.pipe, *output = NSPipe.pipe;
  task.standardInput = input;
  task.standardOutput = output;
  task.standardError = NSFileHandle.fileHandleWithNullDevice;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  task.terminationHandler = ^(NSTask *finished) { dispatch_semaphore_signal(done); };
  if (![task launchAndReturnError:nil]) return ShatterFail(error, @"failed", @"Could not start the clipboard writer.");
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      [input.fileHandleForWriting writeData:data error:nil];
      [input.fileHandleForWriting closeAndReturnError:nil];
    }
  });
  if (dispatch_semaphore_wait(done, limit)) {
    if (task.running) kill(task.processIdentifier, SIGKILL);
    [task waitUntilExit];
    return UnconfirmedClipboard();
  }
  NSData *bytes = [output.fileHandleForReading readDataOfLength:4096];
  NSDictionary *reply = bytes.length ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
  if (task.terminationStatus || ![reply isKindOfClass:NSDictionary.class])
    return UnconfirmedClipboard();
  if (reply[@"error"]) return ShatterFail(error, reply[@"code"], reply[@"error"]);
  return reply;
}

static NSDictionary *CommitClipboard(NSMutableDictionary *plan, NSString *root, ShatterError error) {
  NSData *png = plan[@"png"];
  NSURL *folder = root.length ? ClipboardFolder(root, plan[@"pasteboard"]) : nil;
  NSFileManager *files = NSFileManager.defaultManager;
  NSURL *file = nil;
  if (folder && png) {
    NSError *cause = nil;
    if (![files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&cause])
      { *error = cause; return nil; }
    NSString *name = [NSString stringWithFormat:@"Shatter-%@.png", NSUUID.UUID.UUIDString];
    file = [folder URLByAppendingPathComponent:name isDirectory:NO];
    if (![png writeToURL:file options:NSDataWritingAtomic error:&cause]) { *error = cause; return nil; }
    plan[@"url"] = file.absoluteString;
  }
  NSDictionary *reply = nil;
  @try {
    dispatch_time_t deadline = atomic_load(&slowOwner) ? DISPATCH_TIME_NOW : dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC);
    if (!TakeBoard(YES, deadline)) {
      atomic_store(&slowOwner, true);
      reply = IsolatedWrite(plan, error);
    } else {
      @try {
        reply = PublishClipboard(plan, nil, error);
      } @finally {
        atomic_store(&slowOwner, false);
        ReleaseBoard(YES);
      }
    }
  } @finally {
    if (file && ![reply[@"changed"] boolValue] && ![reply[@"unconfirmed"] boolValue]) [files removeItemAtURL:file error:nil];
  }
  if (folder && [reply[@"changed"] boolValue]) {
    for (NSURL *old in [files contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:nil]) {
      NSString *base = old.lastPathComponent.stringByDeletingPathExtension;
      if (![base hasPrefix:@"Shatter-"] || ![old.pathExtension isEqual:@"png"] || [old isEqual:file]) continue;
      if ([[NSUUID alloc] initWithUUIDString:[base substringFromIndex:8]]) unlink(old.fileSystemRepresentation);
    }
  }
  return reply;
}

NSDictionary *ShatterWriteBoard(NSDictionary *input, NSData *png, BOOL clear, ShatterError error) {
  static dispatch_semaphore_t writer;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ writer = dispatch_semaphore_create(1); });
  NSMutableDictionary *plan = [@{@"pasteboard":BoardName(input), @"parent":@(getpid())} mutableCopy];
  if (clear) {
    plan[@"clear"] = @YES;
    plan[@"change"] = input[@"change"];
  } else {
    if (png) plan[@"png"] = png;
    else plan[@"text"] = input[@"text"];
    if ([input[@"prediction_marker"] isKindOfClass:NSString.class]) plan[@"prediction_marker"] = input[@"prediction_marker"];
    if (input[@"if_change"]) plan[@"if_change"] = input[@"if_change"];
  }
  if (dispatch_semaphore_wait(writer, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)))
    return ShatterFail(error, @"busy", @"The clipboard is busy. Try copying again.");
  @try {
    return CommitClipboard(plan, clear ? nil : input[@"file_cache"], error);
  } @finally {
    dispatch_semaphore_signal(writer);
  }
}

static NSDictionary *Copy(NSDictionary *input, ShatterError error) {
  NSString *text = input[@"text"];
  NSString *path = InputPath(input);
  NSData *data = nil;
  if (!text) {
    CGImageSourceRef source = ShatterOpenPicture(path, NULL, error);
    if (!source) return nil;
    CGImageRef pixels = Decode(source, 0, error);
    CFRelease(source);
    if (!pixels) return nil;
    CGImageRef clean = Normalize(pixels, CGImageGetWidth(pixels), CGImageGetHeight(pixels), NO, NO, error);
    if (clean) {
      data = EncodePicture(clean, @{@"format": @"png"}, 1, error);
      CGImageRelease(clean);
    }
    CGImageRelease(pixels);
    if (!data) return nil;
  }
  return ShatterWriteBoard(input, data, NO, error);
}

static NSDictionary *ReadClipboard(NSDictionary *input, ShatterError error) {
  NSPasteboard *board = ShatterBoard(input);
  NSInteger change = board.changeCount;
  if (ShatterPrivateBoard(board, board.pasteboardItems)) return ShatterFail(error, @"refused", @"This clipboard is private.");
  if (change != board.changeCount) return ShatterFail(error, @"conflict", @"The clipboard changed. Read it again.");
  NSString *type = [board availableTypeFromArray:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF, UTTypeJPEG.identifier, UTTypeHEIC.identifier, UTTypeGIF.identifier, UTTypeWebP.identifier]];
  if (type && ![input[@"kind"] isEqual:@"text"]) {
    NSData *bytes = [board dataForType:type];
    if (change != board.changeCount) return ShatterFail(error, @"conflict", @"The clipboard changed. Read it again.");
    if (!bytes) return ShatterFail(error, @"failed", @"The picture on the clipboard could not be read.");
    return @{@"bytes":[bytes copy]};
  }
  NSString *text = [board stringForType:NSPasteboardTypeString];
  if (change != board.changeCount) return ShatterFail(error, @"conflict", @"The clipboard changed. Read it again.");
  if (text && !input[@"out"] && ![input[@"kind"] isEqual:@"image"]) {
    NSNumber *limit = input[@"max_text_bytes"];
    if ([limit isKindOfClass:NSNumber.class] && [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > limit.unsignedIntegerValue) {
      return ShatterFail(error, @"usage", @"Choose shorter clipboard text.");
    }
    return @{@"text": text, @"kind": @"text"};
  }
  return ShatterFail(error, @"not-found", @"The clipboard has no matching picture or text.");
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
  return AppendPNGProfile(output, profile);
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
  NSData *inputData = ShatterReadMedia(InputPath(input), 128, error);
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
  } else if (!ShatterPictureFits(source, error)) {
    CFRelease(source);
    return nil;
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
  BOOL published = copied && ShatterPublish(dir, temporary.fileSystemRepresentation, dir, name.fileSystemRepresentation);
  int cause = errno;
  if (!published && output >= 0) unlinkat(dir, temporary.fileSystemRepresentation, 0);
  close(dir);
  if (published) return @{@"changed": @YES};
  if (copied && cause == EEXIST) return ShatterFail(error, @"conflict", @"Choose a new filename.");
  return ShatterFail(error, @"failed", @"Could not write the picture in the save subfolder.");
}

typedef struct {
  uint64_t bytes;
  NSUInteger nodes, skipped;
  BOOL dry;
} ArchiveScan;

static BOOL CopyArchiveBytes(int source, int target, off_t size) {
  uint8_t buffer[65536];
  for (off_t left = size; left > 0;) {
    ssize_t got = read(source, buffer, (size_t)MIN(left, (off_t)sizeof buffer));
    if (got < 0 && errno == EINTR) continue;
    if (got <= 0) return NO;
    for (ssize_t at = 0; at < got;) {
      ssize_t sent = write(target, buffer + at, (size_t)(got - at));
      if (sent < 0 && errno == EINTR) continue;
      if (sent <= 0) return NO;
      at += sent;
    }
    left -= got;
  }
  return YES;
}

static BOOL StageArchiveEntry(int base, int dest, const char *name, NSUInteger depth, ArchiveScan *scan, ShatterError error);

static BOOL StageArchiveChildren(int source, int dest, NSUInteger depth, ArchiveScan *scan, ShatterError error) {
  int duplicate = fcntl(source, F_DUPFD_CLOEXEC, 0);
  DIR *dir = duplicate < 0 ? NULL : fdopendir(duplicate);
  if (!dir) {
    if (duplicate >= 0) close(duplicate);
    ShatterFail(error, @"failed", @"Could not read an archive source folder.");
    return NO;
  }
  BOOL ok = YES;
  for (;;) {
    errno = 0;
    struct dirent *entry = readdir(dir);
    if (!entry) {
      if (errno) { ShatterFail(error, @"failed", @"Could not finish reading a source folder."); ok = NO; }
      break;
    }
    if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, "..")) continue;
    if (!StageArchiveEntry(source, dest, entry->d_name, depth + 1, scan, error)) { ok = NO; break; }
  }
  closedir(dir);
  return ok;
}

static BOOL StageArchiveEntry(int base, int dest, const char *name, NSUInteger depth, ArchiveScan *scan, ShatterError error) {
  if (++scan->nodes > 4096 || depth > 32) {
    ShatterFail(error, @"refused", @"Choose at most 4096 archive entries through 32 levels of folders.");
    return NO;
  }
  struct stat info;
  if (fstatat(base, name, &info, AT_SYMLINK_NOFOLLOW) != 0) {
    ShatterFail(error, @"not-found", @"An archive input could not be read.");
    return NO;
  }
  if (!S_ISREG(info.st_mode) && !S_ISDIR(info.st_mode)) {
    if (depth > 0) { scan->skipped++; return YES; }
    ShatterFail(error, @"refused", @"Choose a regular file or folder without a symbolic link.");
    return NO;
  }
  BOOL directory = S_ISDIR(info.st_mode);
  int flags = O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | (directory ? O_DIRECTORY : 0);
  int source = openat(base, name, flags);
  struct stat actual;
  if (source < 0 || fstat(source, &actual) || info.st_dev != actual.st_dev || info.st_ino != actual.st_ino ||
      (directory ? !S_ISDIR(actual.st_mode) : !S_ISREG(actual.st_mode))) {
    if (source >= 0) close(source);
    ShatterFail(error, @"refused", @"An archive input changed while opening it.");
    return NO;
  }
  BOOL success = NO;
  int target = -1;
  if (directory) {
    if (!scan->dry && mkdirat(dest, name, 0700) == 0)
      target = openat(dest, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (scan->dry || target >= 0) success = StageArchiveChildren(source, target, depth, scan, error);
  } else {
    if (actual.st_size < 0 || (uint64_t)actual.st_size > 2147483648ULL - scan->bytes) {
      close(source);
      ShatterFail(error, @"refused", @"Choose at most 2 GiB of archive inputs.");
      return NO;
    }
    scan->bytes += actual.st_size;
    if (scan->dry) success = YES;
    else {
      target = openat(dest, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
      if (target >= 0) success = CopyArchiveBytes(source, target, actual.st_size);
      struct stat after;
      if (success && (fstat(source, &after) || actual.st_size != after.st_size ||
          actual.st_mtimespec.tv_sec != after.st_mtimespec.tv_sec || actual.st_mtimespec.tv_nsec != after.st_mtimespec.tv_nsec)) {
        success = NO;
        ShatterFail(error, @"conflict", @"An archive input changed while copying it.");
      }
    }
  }
  if (target >= 0) {
    struct timespec dates[] = {actual.st_atimespec, actual.st_mtimespec};
    if (success && futimens(target, dates) != 0) success = NO;
    if (close(target) != 0) success = NO;
  }
  close(source);
  if (!success && !*error) ShatterFail(error, @"failed", @"Could not stage the archive inputs.");
  return success;
}

static NSDictionary *StageArchive(NSDictionary *input, ShatterError error) {
  NSArray *sources = input[@"sources"];
  NSString *folder = input[@"folder"];
  BOOL dry = [input[@"dry"] boolValue];
  if (![sources isKindOfClass:NSArray.class] || !sources.count || sources.count > 128 ||
      (!dry && (!ShatterPath(folder) || ![folder hasPrefix:@"/"])))
    return ShatterFail(error, @"usage", @"Give 1 to 128 archive inputs and a private staging folder.");
  int dest = dry ? -1 : open(folder.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
  if (!dry && dest < 0) return ShatterFail(error, @"failed", @"Could not open the archive staging folder.");
  ArchiveScan scan = {0, 0, 0, dry};
  BOOL success = YES;
  for (NSString *path in sources) {
    if (!ShatterPath(path) || ![path hasPrefix:@"/"] || path.length < 2) { success = NO; break; }
    NSArray<NSString *> *parts = path.pathComponents;
    int fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    for (NSUInteger i = 1; fd >= 0 && i + 1 < parts.count; i++) {
      NSString *part = parts[i];
      int next = RelativeComponent(part) ? openat(fd, part.fileSystemRepresentation,
          O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) : -1;
      close(fd);
      fd = next;
    }
    NSString *name = parts.lastObject;
    success = fd >= 0 && RelativeComponent(name) && StageArchiveEntry(fd, dest, name.fileSystemRepresentation, 0, &scan, error);
    if (fd >= 0) close(fd);
    if (!success) break;
  }
  if (dest >= 0) close(dest);
  if (success) return @{@"entries": @(scan.nodes - scan.skipped), @"skipped": @(scan.skipped), @"input_bytes": @(scan.bytes)};
  if (!*error) ShatterFail(error, @"refused", @"Archive source folders must have no symbolic links in their paths.");
  return nil;
}

void ShatterOpenImage(void) {
  ShatterOpenAnimation();
  ShatterRegister(@"archive.stage", ^NSDictionary *(NSDictionary *input, ShatterError error) { return StageArchive(input, error); });
  ShatterRegister(@"name.offset", ^NSDictionary *(NSDictionary *input, ShatterError error) { return NameOffset(input, error); });
  ShatterRegister(@"name.folder", ^NSDictionary *(NSDictionary *input, ShatterError error) { return NameFolder(input, error); });
  ShatterRegister(@"image.options", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return ShatterPictureOptions(input, NO, error);
  });
  ShatterRegister(@"image.formats", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSMutableArray *formats = [NSMutableArray array];
    for (NSString *format in @[@"png", @"jpeg", @"heic", @"tiff", @"gif", @"avif", @"webp", @"apng", @"bmp"]) {
      if (CanWrite(format)) [formats addObject:format];
    }
    NSDictionary *options = @{
      @"png": @{@"colors": @[@2, @256], @"dither": @YES, @"level": @[@0, @9],
                @"filters": @[@"none", @"sub", @"up", @"average", @"paeth"]},
      @"jpeg": @{@"chroma": @[@"4:4:4", @"4:2:2", @"4:2:0"], @"chroma_encoder": @"ffmpeg"},
      @"bmp": @{@"depths": @[@1, @4, @8, @16, @24, @32]}
    };
    return @{@"formats": formats, @"options": options};
  });
  ShatterRegister(@"image.info", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    CGImageSourceRef source = ShatterOpenPicture(InputPath(input), NULL, error);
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
    NSDictionary *reply = ShatterBoardAccess(YES, error, ^NSDictionary *(ShatterError failure) {
      return ReadClipboard(input, failure);
    });
    NSData *bytes = reply[@"bytes"];
    if (!bytes) return reply;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL);
    if (!source) return ShatterFail(error, @"failed", @"The picture on the clipboard could not be read.");
    NSMutableDictionary *answer = [(input[@"out"] ? WritePicture(source, input, NO, error) : PictureInfo(source, error)) mutableCopy];
    CFRelease(source);
    answer[@"kind"] = @"image";
    return answer;
  });
  ShatterRegister(@"clipboard.reserve", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"pasteboard": BoardName(input), @"marker": NSUUID.UUID.UUIDString};
  });
  ShatterRegister(@"clipboard.retract", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return ShatterBoardAccess(NO, error, ^NSDictionary *(ShatterError failure) {
      return RetractPrediction(input, failure);
    });
  });
  ShatterRegister(@"clipboard.write", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Copy(input, error);
  });
}
