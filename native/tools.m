#import "bridge.h"
#import "image.h"
#import <CommonCrypto/CommonDigest.h>
#import <fcntl.h>
#import <libkern/OSByteOrder.h>
#import <sys/stat.h>
#import <sys/attr.h>
#import <sys/xattr.h>
#import <unistd.h>
#import <zlib.h>
#import <ifaddrs.h>
#import <dns_sd.h>
#import <netdb.h>
#import <netinet/ip_icmp.h>
#import <netinet/icmp6.h>
#import <poll.h>
#import <SystemConfiguration/SystemConfiguration.h>
#import <net/if.h>
#import <net/if_mib.h>
#import <sys/sysctl.h>
#import <net/if_dl.h>
#import <Vision/Vision.h>
#import <QuartzCore/CADisplayLink.h>
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static CGImageRef Pixels(NSString *path, ShatterError error) {
  if (!ShatterPath(path) || !path.isAbsolutePath) {
    ShatterFail(error, @"usage", @"Give an absolute picture path.");
    return NULL;
  }
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!source) {
    *error = ShatterRefusal(@"failed", @"ImageIO could not read this picture.");
    return NULL;
  }
  NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  double w = [info[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
  double h = [info[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
  CGImageRef image = NULL;
  if (w < 1 || h < 1 || w * h > 67108864) {
    *error = ShatterRefusal(@"refused", @"Choose a readable picture up to 64 megapixels.");
  } else {
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                              (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                              (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(MAX(w,h))};
    NSInteger orientation = [info[(__bridge NSString *)kCGImagePropertyOrientation] integerValue];
    image = orientation <= 1 ? CGImageSourceCreateImageAtIndex(source, 0, NULL)
                             : CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    if (!image) *error = ShatterRefusal(@"failed", @"ImageIO could not decode this picture.");
  }
  CFRelease(source);
  return image;
}

static CGContextRef Canvas(size_t w, size_t h, ShatterError error) {
  if (!w || !h || w > 67108864 / h) {
    *error = ShatterRefusal(@"refused", @"Choose a canvas up to 64 megapixels.");
    return NULL;
  }
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef c = CGBitmapContextCreate(NULL, w, h, 8, 4*w, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
  CGColorSpaceRelease(space);
  if (!c) *error = ShatterRefusal(@"failed", @"Could not allocate the picture.");
  return c;
}

static BOOL WritePNG(CGImageRef image, NSString *out, ShatterError error) {
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, CFSTR("public.png"), 1, NULL);
  if (image && dest) CGImageDestinationAddImage(dest, image, NULL);
  BOOL ok = image && dest && CGImageDestinationFinalize(dest);
  if (dest) CFRelease(dest);
  if (!ok) {
    *error = ShatterRefusal(@"failed", @"Could not encode the PNG.");
    return NO;
  }
  NSError *cause = nil;
  if ([data writeToFile:out options:NSDataWritingWithoutOverwriting error:&cause]) return YES;
  *error = cause;
  if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new file.");
  return NO;
}

static NSDictionary *SaveCanvas(CGContextRef c, NSString *out, ShatterError error) {
  CGImageRef image = CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  BOOL ok = WritePNG(image, out, error);
  NSDictionary *result = ok ? @{@"changed": @YES, @"out": out, @"w": @(CGImageGetWidth(image)), @"h": @(CGImageGetHeight(image))} : nil;
  CGImageRelease(image);
  return result;
}

static NSDictionary *Sprite(NSDictionary *input, size_t w, size_t h, ShatterError error) {
  if (!w || !h || w > 67108864 / h) return ShatterFail(error, @"refused", @"Choose a sprite sheet up to 64 megapixels.");
  NSMutableData *data = [NSMutableData dataWithLength:w * h * 4];
  uint8_t *pixels = data.mutableBytes;
  CGColorSpaceRef space = CGColorSpaceCreateWithName([input[@"p3"] boolValue] ? kCGColorSpaceDisplayP3 : kCGColorSpaceSRGB);
  for (NSDictionary *item in input[@"tiles"]) @autoreleasepool {
    CGImageRef image = Pixels(item[@"path"], error);
    if (!image) { CGColorSpaceRelease(space); return nil; }
    size_t x = [item[@"x"] unsignedIntegerValue], y = [item[@"y"] unsignedIntegerValue];
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    BOOL fits = x < w && y < h && width <= w - x && height <= h - y &&
      width == [item[@"w"] unsignedIntegerValue] && height == [item[@"h"] unsignedIntegerValue];
    BOOL ready = fits && ShatterRGBA(image, space, pixels + 4 * (y * w + x), w * 4);
    CGImageRelease(image);
    if (!ready) {
      CGColorSpaceRelease(space);
      return ShatterFail(error, fits ? @"failed" : @"conflict", fits ? @"Could not decode a sprite frame." : @"A frame changed size.");
    }
  }
  CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
  CGImageRef sheet = CGImageCreate(w, h, 8, 32, w * 4, space, kCGBitmapByteOrder32Big | (CGBitmapInfo)kCGImageAlphaLast,
                                   provider, NULL, false, kCGRenderingIntentDefault);
  CGDataProviderRelease(provider);
  CGColorSpaceRelease(space);
  BOOL ok = WritePNG(sheet, input[@"out"], error);
  CGImageRelease(sheet);
  return ok ? @{@"changed":@YES} : nil;
}

static NSDictionary *Combine(NSDictionary *input, ShatterError error) {
  size_t w = [input[@"w"] unsignedIntegerValue], h = [input[@"h"] unsignedIntegerValue];
  if ([input[@"sprite"] boolValue]) return Sprite(input, w, h, error);
  CGContextRef c = Canvas(w, h, error);
  if (!c) return nil;
  NSString *fill = input[@"fill"];
  if (fill) {
    unsigned int rgba = 0;
    [[NSScanner scannerWithString:[fill substringFromIndex:1]] scanHexInt:&rgba];
    if (fill.length == 7) rgba = (rgba << 8) | 255;
    CGContextSetRGBFillColor(c, (rgba >> 24) / 255., ((rgba >> 16) & 255) / 255., ((rgba >> 8) & 255) / 255., (rgba & 255) / 255.);
    CGContextFillRect(c, CGRectMake(0, 0, w, h));
  }
  for (NSDictionary *item in input[@"tiles"]) @autoreleasepool {
    CGImageRef image = Pixels(item[@"path"], error);
    if (!image) { CGContextRelease(c); return nil; }
    CGFloat x = [item[@"x"] doubleValue], y = [item[@"y"] doubleValue];
    CGFloat width = item[@"w"] ? [item[@"w"] doubleValue] : CGImageGetWidth(image);
    CGFloat height = item[@"h"] ? [item[@"h"] doubleValue] : CGImageGetHeight(image);
    if (item[@"w"]) CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    CGContextDrawImage(c, CGRectMake(x, h-y-height, width, height), image);
    CGImageRelease(image);
  }
  if (input[@"format"]) {
    CGImageRef image = CGBitmapContextCreateImage(c);
    CGContextRelease(c);
    if (!image) return ShatterFail(error, @"failed", @"Could not draw the resized picture.");
    NSDictionary *result = ShatterWritePicture(image, input, error);
    CGImageRelease(image);
    return result;
  }
  return SaveCanvas(c, input[@"out"], error);
}

static NSDictionary *Split(NSDictionary *input, ShatterError error) {
  CGImageRef image = Pixels(input[@"path"], error);
  if (!image) return nil;
  for (NSDictionary *item in input[@"tiles"]) @autoreleasepool {
    CGRect box = CGRectMake([item[@"x"] doubleValue], [item[@"y"] doubleValue], [item[@"w"] doubleValue], [item[@"h"] doubleValue]);
    CGImageRef tile = CGImageCreateWithImageInRect(image, box);
    BOOL ok = WritePNG(tile, item[@"out"], error);
    CGImageRelease(tile);
    if (!ok) { CGImageRelease(image); return nil; }
  }
  CGImageRelease(image);
  return @{@"changed": @YES, @"items": input[@"tiles"]};
}

static BOOL ExtendedComparison(CGImageRef a, CGImageRef b) {
  CGColorSpaceRef left = CGImageGetColorSpace(a), right = CGImageGetColorSpace(b);
  if (left && CGColorSpaceGetModel(left) == kCGColorSpaceModelIndexed) left = CGColorSpaceGetBaseColorSpace(left);
  if (right && CGColorSpaceGetModel(right) == kCGColorSpaceModelIndexed) right = CGColorSpaceGetBaseColorSpace(right);
  return CGImageGetBitsPerComponent(a) > 8 || CGImageGetBitsPerComponent(b) > 8 ||
    (left && (CGColorSpaceIsWideGamutRGB(left) || CGColorSpaceUsesExtendedRange(left))) ||
    (right && (CGColorSpaceIsWideGamutRGB(right) || CGColorSpaceUsesExtendedRange(right))) ||
    (left && right && !CFEqual(left, right));
}

static CGContextRef ComparisonStrip(size_t w, size_t rows) {
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceExtendedSRGB);
  CGContextRef strip = CGBitmapContextCreate(NULL, w, rows, 32, w * 4 * sizeof(float), space,
    kCGImageAlphaPremultipliedLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Host);
  CGColorSpaceRelease(space);
  return strip;
}

static void DrawComparisonStrip(CGContextRef strip, CGImageRef image, size_t row) {
  size_t height = CGBitmapContextGetHeight(strip);
  CGContextClearRect(strip, CGRectMake(0, 0, CGBitmapContextGetWidth(strip), height));
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGContextDrawImage(strip, CGRectMake(0, (CGFloat)height + row - h, w, h), image);
}

static NSDictionary *Compare(NSDictionary *input, ShatterError error) {
  NSDictionary *areas = input[@"areas"];
  if (areas && (![areas isKindOfClass:NSDictionary.class] || areas.count > 32))
    return ShatterFail(error, @"usage", @"Give up to 32 named areas.");
  NSArray *names = areas.allKeys;
  size_t areaCount = names.count;
  CGImageRef a = Pixels(input[@"left"], error);
  if (!a) return nil;
  CGImageRef b = Pixels(input[@"right"], error);
  if (!b) { CGImageRelease(a); return nil; }
  size_t aw = CGImageGetWidth(a), ah = CGImageGetHeight(a), bw = CGImageGetWidth(b), bh = CGImageGetHeight(b);
  size_t w = MAX(aw,bw), h = MAX(ah,bh);
  BOOL check = [input[@"check"] boolValue];
  BOOL onlyAreas = areaCount && [input[@"only_areas"] boolValue];
  if (check || onlyAreas) {
    for (NSString *name in names) {
      NSDictionary *box = areas[name];
      if ([box[@"x"] unsignedIntegerValue] >= w || [box[@"y"] unsignedIntegerValue] >= h) {
        CGImageRelease(a);
        CGImageRelease(b);
        return ShatterFail(error, @"usage", @"Each named area needs to intersect the picture.");
      }
    }
  }
  BOOL extended = check && ExtendedComparison(a, b);
  CGContextRef left = Canvas(w,h,error), right = left ? Canvas(w,h,error) : NULL;
  if (right) CGContextDrawImage(left, CGRectMake(0,h-ah,aw,ah), a);
  if (right) CGContextDrawImage(right, CGRectMake(0,h-bh,bw,bh), b);
  if (!right || !extended) { CGImageRelease(a); CGImageRelease(b); }
  if (!right) { if (left) CGContextRelease(left); return nil; }
  size_t stripRows = MIN(h, MAX(1, 262144 / w));
  CGContextRef stripA = extended ? ComparisonStrip(w, stripRows) : NULL;
  CGContextRef stripB = stripA ? ComparisonStrip(w, stripRows) : NULL;
  if (extended && !stripB) {
    if (stripA) CGContextRelease(stripA);
    CGImageRelease(a);
    CGImageRelease(b);
    CGContextRelease(left);
    CGContextRelease(right);
    return ShatterFail(error, @"failed", @"Could not allocate the color comparison.");
  }
  const float *wideA = stripA ? CGBitmapContextGetData(stripA) : NULL;
  const float *wideB = stripB ? CGBitmapContextGetData(stripB) : NULL;
  uint8_t *p = CGBitmapContextGetData(left), *q = CGBitmapContextGetData(right);
  size_t changed = 0, count = 0;
  int tolerance = [input[@"tolerance"] intValue];
  BOOL overlay = [input[@"view"] isEqual:@"overlay"];
  BOOL reveal = [input[@"view"] isEqual:@"reveal"];
  BOOL monochrome = [input[@"view"] isEqual:@"mask"];
  size_t divider = w * [input[@"divider"] unsignedIntegerValue] / 100;
  typedef struct { size_t x, y, right, bottom; } Extent;
  Extent regions[32];
  size_t differences[32] = {0};
  for (size_t i = 0; i < areaCount; i++) {
    NSDictionary *box = areas[names[i]];
    size_t x = MIN(w, [box[@"x"] unsignedIntegerValue]), y = MIN(h, [box[@"y"] unsignedIntegerValue]);
    regions[i] = (Extent){x, y, x + MIN(w-x, [box[@"w"] unsignedIntegerValue]), y + MIN(h-y, [box[@"h"] unsignedIntegerValue])};
  }
  NSMutableData *mask = (onlyAreas || [input[@"skip"] count]) ? [NSMutableData dataWithLength:w*h] : nil;
  uint8_t *excluded = mask.mutableBytes;
  if (onlyAreas) {
    memset(excluded, 1, w*h);
    for (size_t i = 0; i < areaCount; i++) {
      Extent r = regions[i];
      for (size_t y = r.y; y < r.bottom; y++) memset(excluded + y*w+r.x, 0, r.right-r.x);
    }
  }
  for (NSDictionary *box in input[@"skip"]) {
    size_t x = MIN(w, [box[@"x"] unsignedIntegerValue]), y = MIN(h, [box[@"y"] unsignedIntegerValue]);
    size_t width = MIN(w-x, [box[@"w"] unsignedIntegerValue]), height = MIN(h-y, [box[@"h"] unsignedIntegerValue]);
    for (size_t row = y; row < y+height; row++) memset(excluded + row*w+x, 1, width);
  }
  size_t step = MAX(12, (MAX(w,h)+95)/96);
  size_t cols = (w+step-1)/step;
  NSMutableData *cells = [NSMutableData dataWithLength:sizeof(Extent)*cols*((h+step-1)/step)];
  Extent *bounds = cells.mutableBytes;
  BOOL draw = input[@"out"] != nil;
  BOOL wholeRows = !draw && !excluded && !extended && aw == bw && ah == bh && tolerance >= 0;
  for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++, p += 4, q += 4) {
    if (extended && !x && !(y % stripRows)) {
      DrawComparisonStrip(stripA, a, y);
      DrawComparisonStrip(stripB, b, y);
    }
    if (!x && wholeRows && !memcmp(p, q, w * 4)) {
      count += w;
      p += w * 4;
      q += w * 4;
      break;
    }
    BOOL inA = x < aw && y < ah, inB = x < bw && y < bh;
    BOOL diff = NO;
    if ((inA || inB) && (!excluded || !excluded[y*w+x])) {
      count++;
      if (extended && inA && inB) {
        size_t offset = ((y % stripRows) * w + x) * 4;
        float limit = tolerance / 255.0f + 0.000001f;
        for (size_t k = offset; k < offset + 4; k++) {
          float delta = fabsf(wideA[k] - wideB[k]);
          if (!isfinite(delta) || delta > limit) { diff = YES; break; }
        }
      } else if (!tolerance) diff = inA != inB || memcmp(p, q, 4) != 0;
      else {
        diff = inA != inB;
        for (int k = 0; k < 4; k++) if (abs(p[k]-q[k]) > tolerance) diff = YES;
      }
    }
    if (diff) {
      changed++;
      for (size_t i = 0; i < areaCount; i++) {
        Extent r = regions[i];
        if (x >= r.x && x < r.right && y >= r.y && y < r.bottom) differences[i]++;
      }
      Extent *cell = &bounds[(y/step)*cols+x/step];
      if (!cell->right) *cell = (Extent){x,y,x+1,y+1};
      else {
        cell->x = MIN(cell->x,x);
        cell->right = MAX(cell->right,x+1);
        cell->bottom = y+1;
      }
    }
    if (!draw) continue;
    if (reveal) {
      if (x >= divider) memcpy(p, q, 4);
    } else if (monochrome) {
      p[0] = p[1] = p[2] = diff ? 255 : 0;
      p[3] = 255;
    } else if (overlay) {
      for (int k = 0; k < 4; k++) p[k] = (p[k]+q[k]+1)/2;
    } else {
      p[0] = diff ? 255 : 0;
      p[1] = diff ? 46 : 0;
      p[2] = diff ? 90 : 0;
      p[3] = diff ? 255 : 0;
    }
  }
  if (extended) {
    CGContextRelease(stripA);
    CGContextRelease(stripB);
    CGImageRelease(a);
    CGImageRelease(b);
  }
  CGContextRelease(right);
  NSMutableArray *tiles = [NSMutableArray array];
  for (size_t i = 0; i < cells.length/sizeof(Extent); i++) {
    Extent cell = bounds[i];
    if (cell.right) [tiles addObject:@{@"x": @(cell.x), @"y": @(cell.y), @"w": @(cell.right-cell.x), @"h": @(cell.bottom-cell.y)}];
  }
  NSMutableDictionary *result = [@{@"changed": @NO, @"different": @(changed), @"matching": @(count - changed), @"pixels": @(count), @"tiles": tiles,
                                    @"equal": @((BOOL)(changed == 0)), @"similarity": @(count ? 1.0 - (double)changed/count : 1.0),
                                    @"w": @(w), @"h": @(h)} mutableCopy];
  if (check && (aw != bw || ah != bh)) {
    result[@"left_size"] = @[@(aw), @(ah)];
    result[@"right_size"] = @[@(bw), @(bh)];
  }
  if (areaCount) {
    NSMutableDictionary *hits = [NSMutableDictionary dictionary];
    for (size_t i = 0; i < areaCount; i++) if (differences[i]) hits[names[i]] = @(differences[i]);
    result[@"areas"] = hits;
  }
  if (input[@"out"]) {
    NSDictionary *saved = SaveCanvas(left, input[@"out"], error);
    if (!saved) return nil;
    [result addEntriesFromDictionary:saved];
  } else CGContextRelease(left);
  return result;
}

static NSString *Instant(struct timespec t) {
  return [NSString stringWithFormat:@"%lld.%09ld", (long long)t.tv_sec, t.tv_nsec];
}

static NSString *Identity(struct stat info) {
  return [NSString stringWithFormat:@"%d-%llu", info.st_dev, info.st_ino];
}

static BOOL Matches(NSString *path, NSDictionary *receipt, BOOL exact) {
  struct stat info;
  NSDictionary *stamp = receipt[@"stamp"];
  return lstat(path.fileSystemRepresentation, &info) == 0 && S_ISREG(info.st_mode) && info.st_nlink == 1 &&
    [Identity(info) isEqual:stamp[@"identity"]] && [@(info.st_size) isEqual:stamp[@"bytes"]] &&
    [Instant(info.st_mtimespec) isEqual:stamp[@"modified"]] &&
    (!exact || [Instant(info.st_ctimespec) isEqual:receipt[@"ctime"]]);
}

static BOOL Preserve(int source, int target) {
  struct stat info;
  if (fstat(source, &info) || !S_ISREG(info.st_mode) || fchmod(target, info.st_mode & 0777)) return NO;
  const char *key = "com.apple.metadata:_kMDItemUserTags";
  ssize_t count = fgetxattr(source, key, NULL, 0, 0, 0);
  if (count < 0 && errno != ENOATTR && errno != ENOTSUP) return NO;
  if (count > 0) {
    NSMutableData *tags = [NSMutableData dataWithLength:count];
    if (fgetxattr(source, key, tags.mutableBytes, count, 0, 0) != count ||
        fsetxattr(target, key, tags.bytes, count, 0, 0)) return NO;
  }
  struct attrlist attrs = { .bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_CRTIME | ATTR_CMN_MODTIME };
  struct timespec times[] = {info.st_birthtimespec, info.st_mtimespec};
  return fsetattrlist(target, &attrs, times, sizeof(times), 0) == 0 && fsync(target) == 0;
}

static NSDictionary *Exchange(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"], *stage = input[@"stage"];
  NSDictionary *before = input[@"before"], *after = input[@"after"];
  if (!Matches(stage, after, YES) || !Matches(path, before, YES) ||
      renamex_np(stage.fileSystemRepresentation, path.fileSystemRepresentation, RENAME_SWAP)) {
    *error = ShatterRefusal(@"conflict", @"The saved copy could not be replaced.");
    return nil;
  }
  if (!Matches(stage, before, NO)) {
    if (Matches(path, after, NO)) renamex_np(stage.fileSystemRepresentation, path.fileSystemRepresentation, RENAME_SWAP);
    *error = ShatterRefusal(@"conflict", @"The saved copy changed.");
    return nil;
  }
  unlink(stage.fileSystemRepresentation);
  return @{@"changed":@YES};
}

typedef NS_ENUM(uint8_t, ChecksumKind) { ChecksumCRC32, ChecksumMD5, ChecksumSHA1, ChecksumSHA256, ChecksumSHA384, ChecksumSHA512 };

typedef union {
  uint32_t crc;
  CC_MD5_CTX md5;
  CC_SHA1_CTX sha1;
  CC_SHA256_CTX sha256;
  CC_SHA512_CTX sha512;
} ChecksumContext;

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static void ChecksumStart(ChecksumContext *ctx, ChecksumKind kind) {
  switch (kind) {
    case ChecksumCRC32: ctx->crc = (uint32_t)crc32(0, NULL, 0); break;
    case ChecksumMD5: CC_MD5_Init(&ctx->md5); break;
    case ChecksumSHA1: CC_SHA1_Init(&ctx->sha1); break;
    case ChecksumSHA256: CC_SHA256_Init(&ctx->sha256); break;
    case ChecksumSHA384: CC_SHA384_Init(&ctx->sha512); break;
    case ChecksumSHA512: CC_SHA512_Init(&ctx->sha512); break;
  }
}

static void ChecksumAdd(ChecksumContext *ctx, ChecksumKind kind, const uint8_t *bytes, CC_LONG count) {
  switch (kind) {
    case ChecksumCRC32: ctx->crc = (uint32_t)crc32(ctx->crc, bytes, count); break;
    case ChecksumMD5: CC_MD5_Update(&ctx->md5, bytes, count); break;
    case ChecksumSHA1: CC_SHA1_Update(&ctx->sha1, bytes, count); break;
    case ChecksumSHA256: CC_SHA256_Update(&ctx->sha256, bytes, count); break;
    case ChecksumSHA384: CC_SHA384_Update(&ctx->sha512, bytes, count); break;
    case ChecksumSHA512: CC_SHA512_Update(&ctx->sha512, bytes, count); break;
  }
}

static NSString *ChecksumFinish(ChecksumContext *ctx, ChecksumKind kind) {
  uint8_t bytes[CC_SHA512_DIGEST_LENGTH];
  NSUInteger length = 0;
  switch (kind) {
    case ChecksumCRC32: OSWriteBigInt32(bytes, 0, ctx->crc); length = 4; break;
    case ChecksumMD5: CC_MD5_Final(bytes, &ctx->md5); length = CC_MD5_DIGEST_LENGTH; break;
    case ChecksumSHA1: CC_SHA1_Final(bytes, &ctx->sha1); length = CC_SHA1_DIGEST_LENGTH; break;
    case ChecksumSHA256: CC_SHA256_Final(bytes, &ctx->sha256); length = CC_SHA256_DIGEST_LENGTH; break;
    case ChecksumSHA384: CC_SHA384_Final(bytes, &ctx->sha512); length = CC_SHA384_DIGEST_LENGTH; break;
    case ChecksumSHA512: CC_SHA512_Final(bytes, &ctx->sha512); length = CC_SHA512_DIGEST_LENGTH; break;
  }
  const char digits[] = "0123456789abcdef";
  char hex[CC_SHA512_DIGEST_LENGTH * 2 + 1];
  for (NSUInteger i = 0; i < length; i++) {
    hex[2 * i] = digits[bytes[i] >> 4];
    hex[2 * i + 1] = digits[bytes[i] & 15];
  }
  hex[2 * length] = '\0';
  return @(hex);
}
#pragma clang diagnostic pop

@interface ShatterHashJob : NSObject
@property NSUInteger file;
@property NSUInteger files;
@property uint64_t bytes;
@property uint64_t total;
@property BOOL cancelled;
@end
@implementation ShatterHashJob
@end

static NSLock *HashLock;
static NSMutableDictionary<NSString *, ShatterHashJob *> *HashJobs;
extern BOOL ShatterFilmClientGone(NSDictionary *input);

static BOOL HashCheckpoint(ShatterHashJob *job, NSDictionary *input, NSUInteger file, uint64_t bytes, uint64_t total) {
  if (job) {
    [HashLock lock];
    job.file = file;
    job.bytes = bytes;
    job.total = total;
    BOOL cancelled = job.cancelled;
    [HashLock unlock];
    if (cancelled) return NO;
  }
  return !ShatterFilmClientGone(input);
}

static NSDictionary *HashControl(NSDictionary *input, BOOL cancel, ShatterError error) {
  NSString *name = input[@"job"];
  if (![name isKindOfClass:NSString.class] || !name.length) return ShatterFail(error, @"usage", @"Give the hash job ID.");
  if (input[@"dry"] && CFGetTypeID((__bridge CFTypeRef)input[@"dry"]) != CFBooleanGetTypeID()) {
    return ShatterFail(error, @"usage", @"Set dry to true or false.");
  }
  BOOL dry = [input[@"dry"] boolValue];
  [HashLock lock];
  ShatterHashJob *job = HashJobs[name];
  BOOL changed = cancel && job && !job.cancelled && !dry;
  if (changed) job.cancelled = YES;
  NSDictionary *status = job ? @{@"job":name, @"state":job.cancelled ? @"cancelling" : @"running",
    @"file":@(job.file), @"files":@(job.files), @"bytes":@(job.bytes), @"total":@(job.total)} : @{@"job":name, @"state":@"idle"};
  [HashLock unlock];
  if (!cancel) return status;
  NSMutableDictionary *reply = [status mutableCopy];
  reply[@"changed"] = @(changed);
  if (dry) reply[@"dry"] = @YES;
  return reply;
}

static NSDictionary *Digest(NSDictionary *input, ChecksumKind kind, NSString *algorithm, BOOL stamp,
                            ShatterHashJob *job, NSUInteger file, ShatterError error) {
  NSString *path = input[file == 2 ? @"right" : @"path"];
  if (!ShatterPath(path) || !path.isAbsolutePath) {
    *error = ShatterRefusal(@"usage", @"Give an absolute file path.");
    return nil;
  }
  int fd = open(path.fileSystemRepresentation, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    if (errno == ENOENT) *error = ShatterRefusal(@"not-found", @"The file was not found.");
    else if (errno == EACCES || errno == EPERM) *error = ShatterRefusal(@"permission", @"Check access to the file.");
    else if (errno == ELOOP) *error = ShatterRefusal(@"usage", @"Choose a regular file.");
    else *error = ShatterRefusal(@"failed", @"Could not open the file.");
    return nil;
  }
  struct stat before, after;
  if (fstat(fd, &before) != 0 || !S_ISREG(before.st_mode)) {
    close(fd);
    *error = ShatterRefusal(@"usage", @"Choose a regular file.");
    return nil;
  }
  ChecksumContext ctx;
  ChecksumStart(&ctx, kind);
  uint8_t block[32768];
  uint64_t bytes = 0, length = before.st_size, next = 0;
  while (bytes < length) {
    if (bytes >= next) {
      if (!HashCheckpoint(job, input, file, bytes, length)) {
        close(fd);
        return ShatterFail(error, @"refused", @"The hash was canceled.");
      }
      next = bytes + 1024 * 1024;
    }
    ssize_t n = read(fd, block, MIN(sizeof(block), length - bytes));
    if (n < 0 && errno == EINTR) continue;
    if (n < 0) {
      close(fd);
      return ShatterFail(error, @"failed", @"Could not read the file to the end.");
    }
    if (n == 0) break;
    ChecksumAdd(&ctx, kind, block, (CC_LONG)n);
    bytes += n;
  }
  int status = fstat(fd, &after);
  close(fd);
  if (status != 0) {
    *error = ShatterRefusal(@"failed", @"Could not check the file after reading it.");
    return nil;
  }
  if (bytes != length || after.st_size != before.st_size ||
      after.st_mtimespec.tv_sec != before.st_mtimespec.tv_sec ||
      after.st_mtimespec.tv_nsec != before.st_mtimespec.tv_nsec) {
    *error = ShatterRefusal(@"conflict", @"The file changed while Shatter was hashing it.");
    return nil;
  }
  if (!HashCheckpoint(job, input, file, bytes, length)) return ShatterFail(error, @"refused", @"The hash was canceled.");
  NSString *hex = ChecksumFinish(&ctx, kind);
  if (stamp) {
    if (before.st_nlink != 1 || ![Instant(before.st_ctimespec) isEqual:Instant(after.st_ctimespec)]) {
      *error = ShatterRefusal(@"conflict", @"The saved copy changed or has another link.");
      return nil;
    }
    return @{@"stamp":@{@"sha256":hex, @"bytes":@(bytes), @"modified":Instant(after.st_mtimespec),
                        @"identity":Identity(after)}, @"ctime":Instant(after.st_ctimespec)};
  }
  return @{algorithm: hex, @"bytes": @(bytes)};
}

static NSDictionary *HashFiles(NSDictionary *input, ShatterError error) {
  NSString *algorithm = input[@"algorithm"] ?: @"sha256";
  if (![algorithm isKindOfClass:NSString.class] || (input[@"right"] && !ShatterPath(input[@"right"])) ||
      (input[@"client"] && ![input[@"client"] isKindOfClass:NSNumber.class])) {
    return ShatterFail(error, @"usage", @"Check the hash algorithm, comparison file and client.");
  }
  NSNumber *selected = [algorithm isEqual:@"sha256"] ? @(ChecksumSHA256) :
    @{@"crc32":@(ChecksumCRC32), @"md5":@(ChecksumMD5), @"sha1":@(ChecksumSHA1),
      @"sha384":@(ChecksumSHA384), @"sha512":@(ChecksumSHA512)}[algorithm];
  if (!selected) return ShatterFail(error, @"usage", @"Choose a checksum algorithm from describe hash.");
  ChecksumKind kind = selected.unsignedCharValue;
  NSString *name = input[@"job"];
  if (name && (![name isKindOfClass:NSString.class] || !name.length || name.length > 80)) {
    return ShatterFail(error, @"usage", @"Give a hash job ID up to 80 characters.");
  }
  BOOL compare = [input[@"right"] isKindOfClass:NSString.class];
  ShatterHashJob *job = nil;
  if (name) {
    [HashLock lock];
    if (HashJobs[name]) {
      [HashLock unlock];
      return ShatterFail(error, @"busy", @"That hash job is already running.");
    }
    job = [ShatterHashJob new];
    job.file = 1;
    job.files = compare ? 2 : 1;
    HashJobs[name] = job;
    [HashLock unlock];
  }
  NSDictionary *result = nil;
  BOOL cancelled = NO;
  @try {
    NSDictionary *left = Digest(input, kind, algorithm, NO, job, 1, error);
    if (!compare) result = left;
    else if (left) {
      NSDictionary *right = Digest(input, kind, algorithm, NO, job, 2, error);
      if (right) {
        NSMutableDictionary *both = [left mutableCopy];
        both[@"right"] = right;
        result = both;
      }
    }
  } @finally {
    if (job) {
      [HashLock lock];
      cancelled = job.cancelled;
      [HashJobs removeObjectForKey:name];
      [HashLock unlock];
    }
  }
  return cancelled ? ShatterFail(error, @"refused", @"The hash was canceled.") : result;
}

static NSDictionary *Colour(NSDictionary *input, ShatterError error) {
  CGFloat r, g, b, a = 1;
  if (input[@"path"]) {
    CGImageRef image = Pixels(input[@"path"], error);
    if (!image) return nil;
    NSUInteger x = [input[@"x"] unsignedIntegerValue], y = [input[@"y"] unsignedIntegerValue];
    if (x >= CGImageGetWidth(image) || y >= CGImageGetHeight(image)) {
      CGImageRelease(image);
      *error = ShatterRefusal(@"usage", @"Choose a pixel inside the picture.");
      return nil;
    }
    CGImageRef sample = CGImageCreateWithImageInRect(image, CGRectMake(x,y,1,1));
    CGImageRelease(image);
    CGContextRef c = Canvas(1,1,error);
    if (!sample || !c) { CGImageRelease(sample); CGContextRelease(c); return nil; }
    CGContextDrawImage(c, CGRectMake(0,0,1,1), sample);
    CGImageRelease(sample);
    uint8_t *p = CGBitmapContextGetData(c);
    a = p[3] / 255.;
    r = p[0] / (double)MAX(p[3],1);
    g = p[1] / (double)MAX(p[3],1);
    b = p[2] / (double)MAX(p[3],1);
    CGContextRelease(c);
  } else if (input[@"hex"]) {
    NSString *s = input[@"hex"];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    NSCharacterSet *other = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if ((s.length != 6 && s.length != 8) || [s rangeOfCharacterFromSet:other].location != NSNotFound) {
      *error = ShatterRefusal(@"usage", @"Give a color like #12AB34 or #12AB34FF.");
      return nil;
    }
    uint32_t n = (uint32_t)strtoul(s.UTF8String, NULL, 16);
    if (s.length == 8) { a = (n & 255)/255.; n >>= 8; }
    r = (n >> 16)/255.;
    g = ((n >> 8) & 255)/255.;
    b = (n & 255)/255.;
  } else {
    r = [input[@"r"] doubleValue]/255.;
    g = [input[@"g"] doubleValue]/255.;
    b = [input[@"b"] doubleValue]/255.;
  }
  NSColor *color = [NSColor colorWithSRGBRed:r green:g blue:b alpha:a];
  CGFloat hue, sat, value;
  [color getHue:&hue saturation:&sat brightness:&value alpha:NULL];
  if (hue >= 1) hue = 0;
  CGFloat light = value * (1-sat/2);
  CGFloat saturation = light <= 0 || light >= 1 ? 0 : (value-light)/MIN(light,1-light);
  NSString *hex = [NSString stringWithFormat:@"#%02lX%02lX%02lX", lround(r*255), lround(g*255), lround(b*255)];
  if (a < 1) hex = [hex stringByAppendingFormat:@"%02lX", lround(a*255)];
  NSUInteger decimal = (lround(r * 255) << 16) | (lround(g * 255) << 8) | lround(b * 255);
  CGFloat peak = MAX(r, MAX(g, b));
  CGFloat factor = peak > 0 ? 100 / peak : 0;
  NSArray *cmyk = @[@((peak-r)*factor), @((peak-g)*factor), @((peak-b)*factor), @((1-peak)*100)];
  return @{@"decimal": @(decimal), @"cmyk": cmyk, @"hex": hex, @"rgb": @[@(lround(r*255)), @(lround(g*255)), @(lround(b*255))], @"alpha": @(a),
           @"hsl": @[@(hue*360), @(saturation*100), @(light*100)], @"hsv": @[@(hue*360), @(sat*100), @(value*100)]};
}

static NSDictionary *Counters(ShatterError error) {
  struct ifaddrs *addresses;
  if (getifaddrs(&addresses)) {
    *error = ShatterRefusal(@"failed", @"Could not read network counters.");
    return nil;
  }
  NSMutableArray *items = [NSMutableArray array];
  for (struct ifaddrs *it = addresses; it; it = it->ifa_next) {
    if (!it->ifa_addr || it->ifa_addr->sa_family != AF_LINK || !it->ifa_data || !(it->ifa_flags & IFF_UP)) continue;
    int index = ((struct sockaddr_dl *)it->ifa_addr)->sdl_index;
    int mib[] = {CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, index, IFDATA_GENERAL};
    struct ifmibdata stats;
    size_t size = sizeof(stats);
    if (sysctl(mib, 6, &stats, &size, NULL, 0)) continue;
    [items addObject:@{@"interface": @(it->ifa_name), @"received": @(stats.ifmd_data.ifi_ibytes), @"sent": @(stats.ifmd_data.ifi_obytes)}];
  }
  freeifaddrs(addresses);
  return @{@"interfaces": items};
}

static id Printable(id value) {
  if ([value isKindOfClass:NSDictionary.class]) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (id key in value) d[[key description]] = Printable(value[key]);
    return d;
  }
  if ([value isKindOfClass:NSArray.class]) {
    NSMutableArray *a = [NSMutableArray array];
    for (id v in value) [a addObject:Printable(v)];
    return a;
  }
  if ([value isKindOfClass:NSData.class]) return @{@"bytes": @([value length])};
  if ([value isKindOfClass:NSNumber.class] && isfinite([value doubleValue])) return value;
  return [value description];
}


static _Atomic uint64_t stoppedWatch;
static NSLock *probeLock;

static uint64_t NetworkNow(void) {
  return clock_gettime_nsec_np(CLOCK_MONOTONIC);
}

static BOOL ProbeReady(int fd, short events, uint64_t session, uint64_t deadline) {
  struct pollfd p = { .fd = fd, .events = events };
  while (fd >= 0 && session > stoppedWatch) {
    uint64_t now = NetworkNow();
    if (now >= deadline) break;
    int result = poll(&p, 1, (int)MIN(25, (deadline - now + 999999) / 1000000));
    if (result > 0) return (p.revents & events) && session > stoppedWatch && NetworkNow() < deadline;
    if (result < 0 && errno != EINTR) break;
  }
  return NO;
}

static void ResolvedHost(DNSServiceRef service, DNSServiceFlags flags, uint32_t interface, DNSServiceErrorType error,
                         const char *name, const struct sockaddr *address, uint32_t ttl, void *context) {
  struct sockaddr_storage *result = context;
  if (!error && (flags & kDNSServiceFlagsAdd) && !result->ss_family && address &&
      (address->sa_family == AF_INET || address->sa_family == AF_INET6))
    memcpy(result, address, address->sa_len);
}

static BOOL ResolveHost(NSString *host, struct sockaddr_storage *address, uint64_t session, uint64_t deadline) {
  struct addrinfo hints = { .ai_flags = AI_NUMERICHOST, .ai_socktype = SOCK_STREAM }, *literal = NULL;
  if (!getaddrinfo(host.UTF8String, NULL, &hints, &literal)) {
    memcpy(address, literal->ai_addr, literal->ai_addrlen);
    freeaddrinfo(literal);
    return YES;
  }
  DNSServiceRef lookup = NULL;
  if (DNSServiceGetAddrInfo(&lookup, 0, 0, 0, host.UTF8String, ResolvedHost, address)) return NO;
  while (!address->ss_family && ProbeReady(DNSServiceRefSockFD(lookup), POLLIN, session, deadline)) {
    if (DNSServiceProcessResult(lookup)) break;
  }
  DNSServiceRefDeallocate(lookup);
  return address->ss_family != 0;
}

static NSNumber *EchoTime(int fd, BOOL v6, uint64_t session, uint64_t deadline) {
  uint8_t echo[64];
  arc4random_buf(echo, sizeof echo);
  echo[0] = v6 ? ICMP6_ECHO_REQUEST : ICMP_ECHO;
  echo[1] = echo[2] = echo[3] = 0;
  if (!v6) {
    uint32_t sum = 0;
    for (size_t i = 0; i < sizeof echo; i += 2) sum += (echo[i] << 8) | echo[i+1];
    while (sum >> 16) sum = (sum & 65535) + (sum >> 16);
    echo[2] = ~sum >> 8;
    echo[3] = ~sum;
  }
  uint64_t start = NetworkNow();
  if (send(fd, echo, sizeof echo, 0) != sizeof echo) return nil;
  while (ProbeReady(fd, POLLIN, session, deadline)) {
    uint8_t packet[256];
    ssize_t size = recv(fd, packet, sizeof packet, 0);
    uint64_t end = NetworkNow();
    if (size < 0) break;
    size_t header = !v6 && size >= 20 && packet[0] >> 4 == 4 ? (packet[0] & 15) * 4 : 0;
    if (size == header + sizeof echo && packet[header] == (v6 ? ICMP6_ECHO_REPLY : ICMP_ECHOREPLY) &&
        !memcmp(packet + header + 6, echo + 6, sizeof echo - 6)) return @((end - start) / 1e6);
  }
  return nil;
}

static NSNumber *ProbeHost(NSDictionary *input) {
  uint64_t session = [input[@"session"] unsignedLongLongValue], deadline = [input[@"deadline"] unsignedLongLongValue];
  uint16_t port = [input[@"port"] unsignedShortValue];
  struct sockaddr_storage address = {0};
  if (session <= stoppedWatch || NetworkNow() >= deadline || !ResolveHost(input[@"host"], &address, session, deadline)) return nil;
  BOOL v6 = address.ss_family == AF_INET6;
  if (v6) ((struct sockaddr_in6 *)&address)->sin6_port = htons(port);
  else ((struct sockaddr_in *)&address)->sin_port = htons(port);
  int fd = socket(address.ss_family, port ? SOCK_STREAM : SOCK_DGRAM, port ? IPPROTO_TCP : v6 ? IPPROTO_ICMPV6 : IPPROTO_ICMP);
  if (fd < 0) return nil;
  @try {
    if (fcntl(fd, F_SETFD, FD_CLOEXEC) || fcntl(fd, F_SETFL, O_NONBLOCK) || session <= stoppedWatch) return nil;
    uint64_t start = NetworkNow();
    if (start >= deadline) return nil;
    if (connect(fd, (struct sockaddr *)&address, address.ss_len)) {
      if (errno != EINPROGRESS || !ProbeReady(fd, POLLOUT, session, deadline)) return nil;
      int error = 0;
      socklen_t length = sizeof error;
      if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &length) || error) return nil;
    }
    if (!port) return EchoTime(fd, v6, session, deadline);
    return @((NetworkNow() - start) / 1e6);
  } @finally {
    close(fd);
  }
}

static NSString *RouterAddress(void) {
  for (NSString *key in @[@"State:/Network/Global/IPv4", @"State:/Network/Global/IPv6"]) {
    NSDictionary *state = CFBridgingRelease(SCDynamicStoreCopyValue(NULL, (__bridge CFStringRef)key));
    NSString *router = state[@"Router"];
    if (!router.length) continue;
    if ([router.lowercaseString hasPrefix:@"fe80:"] && ![router containsString:@"%"] && state[@"PrimaryInterface"])
      return [router stringByAppendingFormat:@"%%%@", state[@"PrimaryInterface"]];
    return router;
  }
  return @"";
}

static NSPanel *patternPanel, *haloPanel;
static NSTimer *haloTick;
static void StopPattern(NSPanel *panel);

static NSPanel *OverlayPanel(NSRect frame) {
  NSPanel *panel = [[NSPanel alloc] initWithContentRect:frame styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
  panel.level = NSStatusWindowLevel;
  panel.hidesOnDeactivate = NO;
  panel.ignoresMouseEvents = YES;
  panel.hasShadow = NO;
  panel.opaque = NO;
  panel.backgroundColor = NSColor.clearColor;
  panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
  return panel;
}

static void Dismiss(NSPanel *panel) {
  if (!panel) return;
  if (panel == haloPanel) {
    [haloTick invalidate];
    haloTick = nil;
    haloPanel = nil;
  }
  if (panel == patternPanel) {
    StopPattern(panel);
    patternPanel = nil;
  }
  [panel close];
}

static void Expire(NSPanel *panel, NSInteger seconds) {
  __weak NSPanel *scheduled = panel;
  ShatterAfter(dispatch_time(DISPATCH_TIME_NOW, seconds * NSEC_PER_SEC), ^{
    NSPanel *current = scheduled;
    if (current && (current == patternPanel || current == haloPanel)) Dismiss(current);
  });
}

static uint32_t PatternColor(NSString *hex, uint32_t fallback) {
  unsigned int rgb = 0;
  if (![hex isKindOfClass:NSString.class] || hex.length != 7 || ![[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&rgb])
    return fallback;
  return (rgb << 8) | 255;
}

static void TestPattern(CGContextRef canvas, NSDictionary *input, size_t w, size_t h) {
  NSString *pattern = input[@"pattern"];
  BOOL gradient = [pattern isEqual:@"gradient"], lines = [pattern isEqual:@"lines"];
  BOOL checker = [pattern isEqual:@"checker"];
  BOOL vertical = [input[@"direction"] isEqual:@"vertical"], diagonal = [input[@"direction"] isEqual:@"diagonal"];
  size_t cell = MAX(1, [input[@"cell"] unsignedIntegerValue]);
  uint32_t a = PatternColor(input[@"color"], 0x000000ff);
  uint32_t b = PatternColor(input[@"other"], 0xffffffff);
  if ([pattern isEqual:@"gray"]) a = [(input[@"gray"] ?: @128) unsignedIntValue] * 0x01010100u | 255;
  uint32_t *pixels = CGBitmapContextGetData(canvas);
  size_t length = MAX(1, diagonal ? w+h-2 : vertical ? h-1 : w-1);
  for (size_t y = 0; y < h; y++) {
    for (size_t x = 0; x < w; x++) {
      uint32_t value = a;
      if (gradient) {
        size_t at = diagonal ? x+y : vertical ? y : x;
        value = 255;
        for (int bit = 8; bit <= 24; bit += 8) {
          size_t sum = ((a >> bit) & 255) * (length-at) + ((b >> bit) & 255) * at;
          value |= (uint32_t)((sum + length/2) / length) << bit;
        }
      } else if (lines) {
        value = ((vertical ? x : y) / cell) % 2 ? b : a;
      } else if (checker) {
        value = ((x / cell + y / cell) % 2) ? b : a;
      }
      pixels[y*w+x] = CFSwapInt32HostToBig(value);
    }
  }
}

static CGFloat HaloAlpha(NSDictionary *input, double idle) {
  if (!input[@"fade_after"] && !input[@"fade_ms"]) return 1;
  double after = [input[@"fade_after"] ?: @1000 doubleValue];
  return 1 - MIN(1,MAX(0,idle-after)/[input[@"fade_ms"] ?: @300 doubleValue]);
}

static CGFloat HaloRipple(NSDictionary *input, double elapsed) {
  if (!input[@"ripple"]) return 1;
  return MIN(1,elapsed/[input[@"ripple_ms"] ?: @350 doubleValue]);
}

static void Halo(CGContextRef c, NSDictionary *input, NSString *button, BOOL held, CGFloat phase) {
  CGFloat radius = [input[@"radius"] ?: @28 doubleValue], extra = [input[@"ripple"] doubleValue];
  CGRect circle = CGRectMake(4+extra,4+extra,radius*2,radius*2);
  CGContextSetRGBFillColor(c, 1,.78,0,.35);
  CGContextFillEllipseInRect(c,circle);
  uint32_t rgb = PatternColor(input[[button stringByAppendingString:@"_color"]],0xff2400ff);
  CGFloat r = (rgb>>24)/255., g = ((rgb>>16)&255)/255., b = ((rgb>>8)&255)/255.;
  if (held) CGContextSetRGBStrokeColor(c,r,g,b,1);
  else CGContextSetRGBStrokeColor(c,1,.74,0,1);
  CGContextSetLineWidth(c,held ? 6 : 2);
  CGContextStrokeEllipseInRect(c,circle);
  if (extra && phase < 1) {
    CGFloat intensity = [input[@"intensity"] ?: @80 doubleValue]/100.;
    CGContextSetRGBStrokeColor(c,r,g,b,intensity*(1-phase));
    CGContextSetLineWidth(c,3);
    CGContextStrokeEllipseInRect(c,CGRectInset(circle,-extra*phase,-extra*phase));
  }
}

static void PaintMotion(CGContextRef c, CGFloat w, CGFloat h, double offset) {
  CGFloat bar = MAX(2, floor(w / 12));
  CGFloat x = floor(fmod(offset, w + bar)) - bar / 2;
  CGContextSetRGBFillColor(c, 0, 0, 0, 1);
  CGContextFillRect(c, CGRectMake(0,0,w,h));
  CGContextSetRGBFillColor(c, 1, 1, 1, 1);
  CGContextFillRect(c, CGRectMake(x,0,bar,h));
}

static void PaintPattern(CGContextRef c, NSDictionary *input, size_t w, size_t h) {
  NSString *pattern = input[@"pattern"];
  if ([pattern isEqual:@"motion"]) {
    PaintMotion(c, w, h, [input[@"at_ms"] doubleValue] * [input[@"speed"] ?: @240 doubleValue] / 1000);
    return;
  }
  if ([pattern isEqual:@"grid"]) {
    CGContextSetRGBFillColor(c, 0,0,0,1);
    CGContextFillRect(c, CGRectMake(0,0,w,h));
    CGContextSetRGBFillColor(c, 1,1,1,1);
    size_t step = MAX(1, [(input[@"cell"] ?: @32) unsignedIntegerValue]);
    for (size_t x = 0; x < w; x += step) CGContextFillRect(c, CGRectMake(x,0,1,h));
    for (size_t y = 0; y < h; y += step) CGContextFillRect(c, CGRectMake(0,y,w,1));
  } else if ([@[@"gradient", @"solid", @"gray", @"lines", @"checker"] containsObject:pattern]) {
    TestPattern(c, input, w, h);
  } else {
    NSArray *bars = @[@"white",@"yellow",@"magenta",@"red",@"cyan",@"green",@"blue",@"black"];
    NSArray *colors = [pattern isEqual:@"bars"] ? bars : @[pattern];
    for (NSUInteger i = 0; i < colors.count; i++) {
      NSUInteger value = 7 - [bars indexOfObject:colors[i]];
      CGContextSetRGBFillColor(c, !!(value & 4), !!(value & 2), !!(value & 1), 1);
      size_t x = i*w/colors.count;
      CGContextFillRect(c, CGRectMake(x,0,(i+1)*w/colors.count-x,h));
    }
  }
}

@interface ShatterPatternPanel : NSPanel
@end

@implementation ShatterPatternPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)sendEvent:(NSEvent *)event {
  if (event.type == NSEventTypeKeyDown && event.keyCode == 53 && self == patternPanel) Dismiss(self);
  else [super sendEvent:event];
}
- (void)resignKeyWindow {
  [super resignKeyWindow];
  if (self == patternPanel) Dismiss(self);
}
@end

@interface ShatterPatternView : NSView
@property NSMutableDictionary *plan;
@property NSImage *still;
@property CADisplayLink *tick API_AVAILABLE(macos(14.0));
@property NSTimer *fallback;
@property double clockBase;
@property double position;
@property NSInteger speed;
@property BOOL controls;
- (void)refresh;
- (BOOL)press:(NSString *)key;
- (NSDictionary *)state;
@end

@implementation ShatterPatternView
- (BOOL)acceptsFirstResponder { return YES; }

- (void)stopDrawing {
  if (@available(macOS 14.0, *)) {
    [self.tick invalidate];
    self.tick = nil;
  }
  [self.fallback invalidate];
  self.fallback = nil;
}

- (void)viewWillMoveToWindow:(NSWindow *)next {
  if (!next) [self stopDrawing];
  [super viewWillMoveToWindow:next];
}

- (void)drawFrame:(id)sender {
  self.needsDisplay = YES;
}

- (double)offset {
  return self.position + (NSProcessInfo.processInfo.systemUptime - self.clockBase) * self.speed;
}

- (void)adjust:(NSInteger)delta {
  self.position = [self offset];
  self.clockBase = NSProcessInfo.processInfo.systemUptime;
  self.speed = MIN(2400, MAX(0, self.speed + delta));
  [self refresh];
}

- (void)refresh {
  [self stopDrawing];
  if ([self.plan[@"pattern"] isEqual:@"motion"]) {
    self.still = nil;
    if (self.speed) {
      NSInteger rate = self.window.screen.maximumFramesPerSecond ?: 60;
      if (@available(macOS 14.0, *)) {
        self.tick = [self displayLinkWithTarget:self selector:@selector(drawFrame:)];
        self.tick.preferredFrameRateRange = CAFrameRateRangeMake(MIN(60,rate), rate, rate);
        [self.tick addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
      } else {
        self.fallback = [NSTimer timerWithTimeInterval:1.0/rate target:self selector:@selector(drawFrame:) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:self.fallback forMode:NSRunLoopCommonModes];
      }
    }
  } else {
    CGFloat scale = self.window.backingScaleFactor ?: 1;
    size_t w = lround(self.bounds.size.width * scale), h = lround(self.bounds.size.height * scale);
    NSError *error = nil;
    CGContextRef canvas = Canvas(w,h,&error);
    if (canvas) {
      PaintPattern(canvas,self.plan,w,h);
      CGImageRef image = CGBitmapContextCreateImage(canvas);
      if (image) {
        self.still = [[NSImage alloc] initWithCGImage:image size:self.bounds.size];
        CGImageRelease(image);
      }
      CGContextRelease(canvas);
    }
  }
  self.needsDisplay = YES;
}

- (BOOL)press:(NSString *)key {
  if ([key isEqual:@"escape"]) {
    Dismiss(patternPanel);
    return YES;
  }
  if ([key isEqual:@"space"]) {
    self.controls = !self.controls;
    self.needsDisplay = YES;
    return YES;
  }
  if ([key isEqual:@"up"] || [key isEqual:@"down"]) {
    if (![self.plan[@"pattern"] isEqual:@"motion"]) return NO;
    [self adjust:[key isEqual:@"up"] ? 60 : -60];
    return YES;
  }
  if (![key isEqual:@"left"] && ![key isEqual:@"right"]) return NO;
  NSArray *patterns = @[@"bars",@"grid",@"checker",@"gradient",@"gray",@"motion",@"red",@"green",@"blue",@"white",@"black",@"magenta",@"cyan",@"yellow",@"solid",@"lines"];
  NSUInteger at = [patterns indexOfObject:self.plan[@"pattern"]];
  if (at == NSNotFound) at = 0;
  self.plan[@"pattern"] = patterns[(at + ([key isEqual:@"right"] ? 1 : patterns.count-1)) % patterns.count];
  self.position = 0;
  self.clockBase = NSProcessInfo.processInfo.systemUptime;
  [self refresh];
  return YES;
}

- (void)keyDown:(NSEvent *)event {
  NSString *key = @{@53:@"escape", @49:@"space", @123:@"left", @124:@"right", @125:@"down", @126:@"up"}[@(event.keyCode)];
  if (![self press:key]) [super keyDown:event];
}

- (void)scrollWheel:(NSEvent *)event {
  if ([self.plan[@"pattern"] isEqual:@"motion"] && event.momentumPhase == NSEventPhaseNone && event.scrollingDeltaY) {
    [self adjust:event.scrollingDeltaY > 0 ? 60 : -60];
  }
}

- (NSDictionary *)state {
  return @{@"visible":@YES, @"pattern":self.plan[@"pattern"], @"speed":@(self.speed),
           @"controls":self.controls ? @YES : @NO};
}

- (void)drawRect:(NSRect)dirty {
  CGContextRef canvas = NSGraphicsContext.currentContext.CGContext;
  if (self.still) [self.still drawInRect:self.bounds];
  else {
    CGFloat scale = self.window.backingScaleFactor ?: 1;
    CGContextSaveGState(canvas);
    CGContextScaleCTM(canvas, 1/scale, 1/scale);
    PaintMotion(canvas, self.bounds.size.width * scale, self.bounds.size.height * scale, [self offset]);
    CGContextRestoreGState(canvas);
  }
  if (!self.controls) return;
  NSString *name = [self.plan[@"pattern"] capitalizedString];
  if ([self.plan[@"pattern"] isEqual:@"motion"]) name = [name stringByAppendingFormat:@"   %ld px/s", self.speed];
  NSDictionary *style = @{NSFontAttributeName:[NSFont systemFontOfSize:14 weight:NSFontWeightMedium],
                          NSForegroundColorAttributeName:NSColor.whiteColor};
  NSSize size = [name sizeWithAttributes:style];
  NSRect plate = NSMakeRect(24,24,size.width+24,size.height+16);
  [[NSColor colorWithWhite:0 alpha:.84] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:plate xRadius:6 yRadius:6] fill];
  [name drawAtPoint:NSMakePoint(36,32) withAttributes:style];
}
@end

static void StopPattern(NSPanel *panel) {
  ShatterPatternView *view = (ShatterPatternView *)panel.contentView;
  [view stopDrawing];
}

static NSDictionary *DisplayTool(NSDictionary *input, ShatterError error) {
  BOOL halo = [input[@"ask"] isEqual:@"highlight"];
  NSPanel *current = halo ? haloPanel : patternPanel;
  if ([input[@"action"] isEqual:@"status"]) {
    if (!halo && current) return [(ShatterPatternView *)current.contentView state];
    return @{@"visible":current ? @YES : @NO};
  }
  if (!halo && [input[@"action"] isEqual:@"press"]) {
    if (!current) return ShatterFail(error, @"not-running", @"Show a test pattern first.");
    ShatterPatternView *view = (ShatterPatternView *)current.contentView;
    if (![view press:input[@"key"]]) return ShatterFail(error, @"usage", @"Choose an arrow, Space or Escape. Speed applies to Motion.");
    return @{@"changed":@YES, @"state":patternPanel ? view.state : @{@"visible":@NO}};
  }
  if ([input[@"action"] isEqual:@"stop"]) {
    Dismiss(current);
    return @{@"visible": @NO, @"changed": @((BOOL)(current != nil))};
  }
  BOOL front = [input[@"front"] boolValue];
  if (front && current) {
    *error = ShatterRefusal(@"busy", @"Stop the current display tool first.");
    return nil;
  }
  NSScreen *screen = NSScreen.screens.firstObject;
  NSNumber *display = input[@"display"];
  if (display) {
    screen = nil;
    for (NSScreen *s in NSScreen.screens) if ([s.deviceDescription[@"NSScreenNumber"] isEqual:display]) screen = s;
  }
  if (front && !halo && (!shatter_resident() || shatter_development())) {
    return ShatterFail(error, @"refused", @"Use a file in development or the installed Shatter app to show a test pattern.");
  }
  BOOL fixed = !halo && input[@"width"] && input[@"height"] && !front;
  if (!screen && !fixed && (!halo || front)) {
    *error = ShatterRefusal(@"not-found", @"Choose a display from displays.");
    return nil;
  }
  size_t side = halo ? 2 * (4 + [input[@"radius"] ?: @28 unsignedIntegerValue] + [input[@"ripple"] unsignedIntegerValue]) : 0;
  if (front && !halo && !input[@"out"]) {
    ShatterPatternPanel *panel = [[ShatterPatternPanel alloc] initWithContentRect:screen.frame
          styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    panel.level = NSStatusWindowLevel;
    panel.backgroundColor = NSColor.blackColor;
    panel.hasShadow = NO;
    ShatterPatternView *view = [[ShatterPatternView alloc] initWithFrame:panel.contentView.bounds];
    view.plan = [input mutableCopy];
    view.controls = [input[@"controls"] boolValue];
    view.speed = [input[@"speed"] ?: @240 integerValue];
    view.position = [input[@"at_ms"] doubleValue] * view.speed / 1000;
    view.clockBase = NSProcessInfo.processInfo.systemUptime;
    panel.contentView = view;
    view.plan[@"display"] = screen.deviceDescription[@"NSScreenNumber"];
    [view refresh];
    patternPanel = panel;
    [panel makeFirstResponder:view];
    [panel makeKeyAndOrderFront:nil];
    [NSApp activate];
    Expire(panel, [input[@"seconds"] integerValue]);
    NSMutableDictionary *result = [view.state mutableCopy];
    result[@"changed"] = @YES;
    return result;
  }
  size_t w = halo ? side : fixed ? [input[@"width"] unsignedIntegerValue] : lround(screen.frame.size.width * screen.backingScaleFactor);
  size_t h = halo ? side : fixed ? [input[@"height"] unsignedIntegerValue] : lround(screen.frame.size.height * screen.backingScaleFactor);
  CGContextRef c = Canvas(w,h,error);
  if (!c) return nil;
  if (halo) {
    BOOL held = input[@"button"] || [input[@"pressed"] boolValue];
    double elapsed = [input[@"at_ms"] doubleValue];
    CGContextSetAlpha(c,held ? 1 : HaloAlpha(input,elapsed));
    CGContextBeginTransparencyLayer(c,NULL);
    Halo(c,input,input[@"button"] ?: @"left",held,held ? HaloRipple(input,elapsed) : 1);
    CGContextEndTransparencyLayer(c);
  } else {
    PaintPattern(c, input, w, h);
  }
  CGImageRef image = CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  NSString *out = input[@"out"];
  if (!image) return ShatterFail(error, @"failed", @"Could not draw the display tool.");
  if (out && !WritePNG(image, out, error)) { CGImageRelease(image); return nil; }
  if (front && halo) {
    NSPanel *panel = OverlayPanel(NSMakeRect(0,0,side,side));
    NSImageView *view = [[NSImageView alloc] initWithFrame:panel.contentView.bounds];
    view.imageScaling = NSImageScaleAxesIndependently;
    panel.contentView = view;
    {
      haloPanel = panel;
      __block NSPoint last = NSZeroPoint;
      __block NSInteger previous = -1;
      __block double active = 0, click = -INFINITY;
      __block CGFloat drawn = -1;
      __block NSString *button = @"left";
      haloTick = [NSTimer scheduledTimerWithTimeInterval:1.0/60 repeats:YES block:^(NSTimer *timer) {
        if (!ShatterCallback(^{
          NSPoint p = NSEvent.mouseLocation;
          NSInteger buttons = NSEvent.pressedMouseButtons & 7;
          double now = NSProcessInfo.processInfo.systemUptime * 1000;
          if (!NSEqualPoints(last,p) || previous < 0) {
            [panel setFrameOrigin:NSMakePoint(p.x-side/2,p.y-side/2)];
            last = p;
            active = now;
          }
          if (buttons || previous != buttons) active = now;
          NSInteger down = buttons & ~MAX(0,previous);
          if (down) {
            button = down & 1 ? @"left" : down & 2 ? @"right" : @"middle";
            click = now;
          }
          panel.alphaValue = HaloAlpha(input,now-active);
          CGFloat phase = HaloRipple(input,now-click);
          if (previous == buttons && drawn == phase) return;
          previous = buttons;
          drawn = phase;
          NSString *color = button;
          view.image = [NSImage imageWithSize:NSMakeSize(side,side) flipped:NO drawingHandler:^BOOL(NSRect rect) {
            Halo(NSGraphicsContext.currentContext.CGContext,input,color,buttons != 0,phase);
            return YES;
          }];
        })) [timer invalidate];
      }];
      [haloTick fire];
    }
    [panel orderFrontRegardless];
    Expire(panel, [input[@"seconds"] integerValue]);
  }
  CGImageRelease(image);
  return @{@"changed": @YES, @"visible": (front || current ? @YES : @NO), @"w": @(w), @"h": @(h), @"out": out ?: @""};
}

static CGImageRef IconFrame(CGImageRef image, NSUInteger size, ShatterError error) {
  CGContextRef frame = Canvas(size, size, error);
  if (!frame) return NULL;
  CGFloat w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGFloat scale = size / MAX(w, h);
  CGContextSetInterpolationQuality(frame, kCGInterpolationHigh);
  CGContextDrawImage(frame, CGRectMake((size - w * scale) / 2, (size - h * scale) / 2, w * scale, h * scale), image);
  CGImageRef pixels = CGBitmapContextCreateImage(frame);
  CGContextRelease(frame);
  if (!pixels) ShatterFail(error, @"failed", @"Could not draw the icon frame.");
  return pixels;
}

static NSData *PaletteIconFrame(CGImageRef image, NSUInteger side, ShatterError error) {
  NSMutableData *palette = [NSMutableData data];
  NSData *indices = ShatterIndexedPixels(image, 256, NO, palette, error);
  if (!indices) return nil;
  size_t stride = (side + 3) & ~3UL, maskStride = ((side + 31) / 32) * 4;
  NSMutableData *data = [NSMutableData dataWithLength:40 + 1024 + (stride + maskStride) * side];
  uint8_t *dib = data.mutableBytes;
  OSWriteLittleInt32(dib, 0, 40);
  OSWriteLittleInt32(dib, 4, (uint32_t)side);
  OSWriteLittleInt32(dib, 8, (uint32_t)(2 * side));
  OSWriteLittleInt16(dib, 12, 1);
  OSWriteLittleInt16(dib, 14, 8);
  OSWriteLittleInt32(dib, 20, (uint32_t)((stride + maskStride) * side));
  const uint8_t (*colors)[4] = palette.bytes;
  for (size_t i = 0; i < palette.length / 4; i++) {
    uint8_t *entry = dib + 40 + 4 * i;
    if (colors[i][3] >= 128) {
      entry[0] = colors[i][2];
      entry[1] = colors[i][1];
      entry[2] = colors[i][0];
    }
  }
  const uint8_t *pixels = indices.bytes;
  for (size_t row = 0; row < side; row++) {
    const uint8_t *source = pixels + (side - row - 1) * side;
    uint8_t *output = dib + 40 + 1024 + row * stride;
    uint8_t *mask = dib + 40 + 1024 + stride * side + row * maskStride;
    memcpy(output, source, side);
    for (size_t x = 0; x < side; x++)
      if (colors[source[x]][3] < 128) mask[x / 8] |= 0x80 >> (x % 8);
  }
  return data;
}

static NSData *SizedICO(CGImageRef image, NSArray<NSNumber *> *sizes, BOOL indexed, ShatterError error) {
  NSMutableData *data = [NSMutableData dataWithLength:6 + 16 * sizes.count];
  OSWriteLittleInt16(data.mutableBytes, 2, 1);
  OSWriteLittleInt16(data.mutableBytes, 4, (uint16_t)sizes.count);
  for (NSUInteger i = 0; i < sizes.count; i++) {
    NSUInteger size = sizes[i].unsignedIntegerValue;
    CGImageRef frame = IconFrame(image, size, error);
    if (!frame) return nil;
    NSData *payload = indexed ? PaletteIconFrame(frame, size, error) : ShatterEncodeImage(frame, UTTypePNG, nil);
    CGImageRelease(frame);
    if (!payload) return ShatterFail(error, @"failed", @"Could not encode the icon frame.");
    uint8_t *entry = (uint8_t *)data.mutableBytes + 6 + 16 * i;
    entry[0] = entry[1] = (uint8_t)size;
    OSWriteLittleInt16(entry, 4, 1);
    OSWriteLittleInt16(entry, 6, indexed ? 8 : 32);
    OSWriteLittleInt32(entry, 8, (uint32_t)payload.length);
    OSWriteLittleInt32(entry, 12, (uint32_t)data.length);
    [data appendData:payload];
  }
  return data;
}

static NSDictionary *Icon(CGImageRef image, NSDictionary *input, ShatterError error) {
  NSString *out = input[@"out"];
  if (!ShatterPath(out) || !out.isAbsolutePath || ![@[@"ico", @"icns"] containsObject:out.pathExtension.lowercaseString]) {
    return ShatterFail(error, @"usage", @"Give an absolute ICO or ICNS destination.");
  }
  BOOL mac = [out.pathExtension.lowercaseString isEqual:@"icns"];
  id depth = input[@"depth"];
  BOOL indexed = [depth isEqual:@8] && !mac;
  if (depth && !indexed) return ShatterFail(error, @"usage", @"Use depth 8 with ICO output.");
  id requested = input[@"sizes"];
  NSArray<NSNumber *> *sizes = mac ? @[@16,@32,@128,@256,@512,@32,@64,@256,@512,@1024] : @[@16,@32,@48,@64,@128,@256];
  if (requested && requested != NSNull.null) {
    if (mac || ![requested isKindOfClass:NSArray.class] || ![requested count] || [requested count] > 16) {
      return ShatterFail(error, @"usage", @"Give 1 to 16 sizes for an ICO.");
    }
    for (id size in requested) {
      if (![size isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)size) == CFBooleanGetTypeID() ||
          [size doubleValue] != [size unsignedIntegerValue] || [size unsignedIntegerValue] < 1 || [size unsignedIntegerValue] > 256) {
        return ShatterFail(error, @"usage", @"Choose whole icon sizes from 1 to 256 pixels.");
      }
    }
    if ([NSSet setWithArray:requested].count != [requested count]) {
      return ShatterFail(error, @"usage", @"Choose distinct icon sizes.");
    }
    sizes = [requested sortedArrayUsingSelector:@selector(compare:)];
  }
  if (indexed || (requested && requested != NSNull.null)) {
    NSData *data = SizedICO(image, sizes, indexed, error);
    if (!data || !ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
    return @{@"out":out, @"changed":@YES, @"sizes":sizes, @"bytes":@(data.length), @"depth":indexed ? @8 : @32};
  }
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, mac ? CFSTR("com.apple.icns") : CFSTR("com.microsoft.ico"), sizes.count, NULL);
  if (!dest) { *error = ShatterRefusal(@"refused", @"This Mac has no writer for this icon type."); return nil; }
  for (NSUInteger i = 0; i < sizes.count; i++) {
    CGImageRef frame = IconFrame(image, sizes[i].unsignedIntegerValue, error);
    if (!frame) { CFRelease(dest); return nil; }
    NSNumber *resolution = i >= 5 ? @144 : @72;
    NSDictionary *dpi = mac ?
      @{(__bridge NSString *)kCGImagePropertyDPIWidth: resolution, (__bridge NSString *)kCGImagePropertyDPIHeight: resolution} : nil;
    CGImageDestinationAddImage(dest, frame, (__bridge CFDictionaryRef)dpi);
    CGImageRelease(frame);
  }
  BOOL ok = CGImageDestinationFinalize(dest);
  CFRelease(dest);
  if (!ok) { *error = ShatterRefusal(@"failed", @"ImageIO could not encode the icon."); return nil; }
  if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
  return @{@"out":out, @"changed":@YES, @"sizes":sizes, @"bytes":@(data.length)};
}

static NSDictionary *Isolate(CGImageRef image, NSString *out, ShatterError error) {
  VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
  VNGenerateForegroundInstanceMaskRequest *request = [VNGenerateForegroundInstanceMaskRequest new];
  NSError *cause = nil;
  if (![handler performRequests:@[request] error:&cause]) { *error = cause; return nil; }
  VNInstanceMaskObservation *mask = request.results.firstObject;
  if (!mask.allInstances.count) {
    *error = ShatterRefusal(@"not-found", @"Vision found no foreground subject.");
    return nil;
  }
  CVPixelBufferRef buffer = [mask generateMaskedImageOfInstances:mask.allInstances fromRequestHandler:handler croppedToInstancesExtent:NO error:&cause];
  if (!buffer) { *error = cause; return nil; }
  CIImage *result = [CIImage imageWithCVPixelBuffer:buffer];
  CGImageRef pixels = [[CIContext contextWithOptions:nil] createCGImage:result fromRect:result.extent];
  CVPixelBufferRelease(buffer);
  BOOL saved = WritePNG(pixels, out, error);
  CGImageRelease(pixels);
  return saved ? @{@"changed":@YES, @"out":out, @"subjects":@(mask.allInstances.count)} : nil;
}

static NSDictionary *CloneRegion(CGImageRef image, NSDictionary *input, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGRect box = CGRectMake([input[@"x"] doubleValue], [input[@"y"] doubleValue], [input[@"w"] doubleValue], [input[@"h"] doubleValue]);
  CGRect dest = CGRectMake([input[@"x2"] doubleValue], h-[input[@"y2"] doubleValue]-box.size.height, box.size.width, box.size.height);
  CGRect bounds = CGRectMake(0,0,w,h);
  if (CGRectIsEmpty(box) || !CGRectContainsRect(bounds,box) || !CGRectContainsRect(bounds,dest)) {
    *error = ShatterRefusal(@"usage", @"Keep both rectangles inside the picture.");
    return nil;
  }
  CGContextRef c = Canvas(w,h,error);
  if (!c) return nil;
  CGImageRef sample = CGImageCreateWithImageInRect(image, box);
  if (!sample) { CGContextRelease(c); return nil; }
  CGContextSetBlendMode(c,kCGBlendModeCopy);
  CGContextDrawImage(c,bounds,image);
  CGContextDrawImage(c,dest,sample);
  CGImageRelease(sample);
  return SaveCanvas(c,input[@"out"],error);
}

@interface ShatterDownload : NSObject <NSURLSessionDataDelegate>
@property(nonatomic) NSMutableData *data;
@property(nonatomic) dispatch_semaphore_t done;
@property(nonatomic) NSError *failure;
@end

@implementation ShatterDownload
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))complete {
  complete(nil);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
  if (self.data.length + data.length > 32 * 1024 * 1024) {
    self.failure = ShatterRefusal(@"refused", @"Choose a download of at most 32 MiB.");
    [task cancel];
  } else [self.data appendData:data];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
  NSInteger status = [(NSHTTPURLResponse *)task.response statusCode];
  if (error && !self.failure) self.failure = ShatterRefusal(error.code == NSURLErrorTimedOut ? @"timeout" : @"failed", @"Could not download the file.");
  if (!self.failure && (status != 200 || !self.data.length)) self.failure = ShatterRefusal(@"failed", @"Give a direct link to a nonempty file without redirects.");
  dispatch_semaphore_signal(self.done);
}
@end

static NSDictionary *Download(NSDictionary *input, ShatterError error) {
  NSURL *url = [NSURL URLWithString:input[@"url"]];
  if (!url.host.length || url.user || url.password || !([url.scheme.lowercaseString isEqual:@"https"] ||
      ([url.scheme.lowercaseString isEqual:@"http"] && [url.host isEqual:@"127.0.0.1"]))) {
    *error = ShatterRefusal(@"usage", @"Give a direct HTTPS link without credentials.");
    return nil;
  }
  NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
  config.HTTPCookieStorage = nil;
  config.HTTPShouldSetCookies = NO;
  config.URLCredentialStorage = nil;
  config.URLCache = nil;
  config.timeoutIntervalForResource = 30;
  ShatterDownload *download = [ShatterDownload new];
  download.data = [NSMutableData data];
  download.done = dispatch_semaphore_create(0);
  NSURLSession *session = [NSURLSession sessionWithConfiguration:config delegate:download delegateQueue:nil];
  [[session dataTaskWithURL:url] resume];
  if (dispatch_semaphore_wait(download.done, dispatch_time(DISPATCH_TIME_NOW, 31 * NSEC_PER_SEC))) {
    [session invalidateAndCancel];
    *error = ShatterRefusal(@"timeout", @"The download timed out.");
    return nil;
  }
  [session finishTasksAndInvalidate];
  if (download.failure) { *error = download.failure; return nil; }
  NSError *cause = nil;
  if (![download.data writeToFile:input[@"out"] options:NSDataWritingWithoutOverwriting error:&cause]) { *error = cause; return nil; }
  return @{@"bytes": @(download.data.length)};
}

static NSUInteger ClipboardLimit(NSUInteger count) {
  return MIN(count, 128);
}

static NSArray *ClipboardTypes(NSArray<NSPasteboardType> *types) {
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *type in types) {
    if (out.count == 32) break;
    if ([type lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 255) [out addObject:type];
  }
  return out;
}

static NSDictionary *ClipboardTool(NSDictionary *input, BOOL clear, ShatterError error) {
  NSPasteboard *board = ShatterBoard(input);
  NSInteger change = board.changeCount;
  BOOL matched = [input[@"change"] isEqual:@(change)];
  if (clear && input[@"change"] && !matched) {
    ShatterFail(error, @"conflict", @"The clipboard changed. Review it before clearing.");
    return nil;
  }
  NSString *type = ShatterPath(input[@"type"]) ? input[@"type"] : nil;
  if (!clear && !type && matched) return @{@"change":@(change), @"unchanged":@YES};
  NSArray *declared = board.types ?: @[];
  if (clear) return @{@"changed":@NO, @"dry":@YES, @"would_change":(declared.count ? @YES : @NO)};
  NSArray<NSPasteboardItem *> *items = board.pasteboardItems ?: @[];
  if (ShatterPrivateBoard(board, items)) {
    if (type) return ShatterFail(error, @"refused", @"This clipboard is private.");
    return @{@"change":@(change), @"private":@YES, @"items":@[], @"types":@[]};
  }
  if (change != board.changeCount) return ShatterFail(error, @"conflict", @"The clipboard changed. Read its formats again.");
  if (type) {
    NSUInteger at = [input[@"item"] unsignedIntegerValue];
    if ((input[@"change"] && !matched) || board.changeCount != change) {
      ShatterFail(error, @"conflict", @"The clipboard changed. Read its formats again.");
      return nil;
    }
    if (at >= items.count || ![items[at].types containsObject:type]) {
      ShatterFail(error, @"not-found", @"Choose a current item and format from clipboard view.");
      return nil;
    }
    NSData *data = [items[at] dataForType:type];
    if (board.changeCount != change) {
      ShatterFail(error, @"conflict", @"The clipboard changed. Read its formats again.");
      return nil;
    }
    if (!data) {
      ShatterFail(error, @"failed", @"The clipboard owner could not provide that format.");
      return nil;
    }
    NSUInteger size = MIN(data.length, 4096);
    BOOL text = [[UTType typeWithIdentifier:type] conformsToType:UTTypeText];
    NSString *preview = nil;
    if (text) {
      NSUInteger floor = size > 3 && size < data.length ? size - 3 : size;
      for (; size >= floor; size--) {
        preview = [[NSString alloc] initWithBytes:data.bytes length:size encoding:NSUTF8StringEncoding];
        if (preview || size == 0) break;
      }
    }
    if (!preview) {
      size = MIN(data.length, 128);
      const uint8_t *bytes = data.bytes;
      NSMutableString *hex = [NSMutableString stringWithCapacity:size * 3];
      for (NSUInteger i = 0; i < size; i++) [hex appendFormat:i ? @" %02X" : @"%02X", bytes[i]];
      preview = hex;
      text = NO;
    }
    return @{@"change":@(change), @"item":@(at), @"type":type, @"bytes":@(data.length),
             @"encoding":text ? @"text" : @"hex", @"preview":preview, @"truncated":(size < data.length ? @YES : @NO)};
  }
  NSMutableArray *formats = [NSMutableArray array];
  BOOL truncated = items.count > ClipboardLimit(items.count);
  for (NSUInteger i = 0; i < ClipboardLimit(items.count); i++) {
    NSArray *shown = ClipboardTypes(items[i].types);
    if (shown.count < items[i].types.count) truncated = YES;
    [formats addObject:@{@"item":@(i), @"types":shown}];
  }
  NSArray *shown = ClipboardTypes(declared);
  if (shown.count < declared.count) truncated = YES;
  if (change != board.changeCount) return ShatterFail(error, @"conflict", @"The clipboard changed. Read its formats again.");
  BOOL automatic = NO;
  if (@available(macOS 15.4, *)) automatic = board.accessBehavior == NSPasteboardAccessBehaviorAlwaysAllow;
  return @{@"change":@(change), @"automatic":@(automatic), @"items":formats, @"types":shown, @"truncated":truncated ? @YES : @NO};
}

static BOOL MetadataAddress(NSURL *url) {
  return url.host.length && [@[@"http", @"https"] containsObject:url.scheme.lowercaseString] && !url.user && !url.password;
}

static void MetadataLinks(id value, NSDataDetector *detector, NSMutableOrderedSet<NSString *> *links, NSUInteger depth) {
  if (links.count >= 128 || depth >= 16) return;
  if ([value isKindOfClass:NSDictionary.class]) {
    for (id leaf in [value allValues]) MetadataLinks(leaf, detector, links, depth + 1);
  } else if ([value isKindOfClass:NSArray.class]) {
    for (id leaf in value) MetadataLinks(leaf, detector, links, depth + 1);
  } else if ([value isKindOfClass:NSString.class] && [value length] <= 65536) {
    [detector enumerateMatchesInString:value options:0 range:NSMakeRange(0,[value length])
                            usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
      NSURL *url = match.URL;
      NSString *address = url.absoluteString;
      if (MetadataAddress(url) && address.length <= 8192 && [address canBeConvertedToEncoding:NSASCIIStringEncoding] &&
          [address isEqual:[NSURL URLWithString:address].absoluteString]) [links addObject:address];
      *stop = links.count >= 128;
    }];
  }
}

static NSDictionary *PictureLinks(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"];
  if (!ShatterPath(path) || !path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute picture path.");
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!source) {
    ShatterFail(error, @"failed", @"ImageIO could not read this picture.");
    return nil;
  }
  if (!ShatterPictureFits(source, error)) {
    CFRelease(source);
    return nil;
  }
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  CGImageMetadataRef metadata = CGImageSourceCopyMetadataAtIndex(source, 0, NULL);
  CFRelease(source);
  NSDataDetector *detector = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
  NSMutableOrderedSet *links = [NSMutableOrderedSet orderedSet];
  MetadataLinks(properties, detector, links, 0);
  if (metadata) {
    CGImageMetadataEnumerateTagsUsingBlock(metadata, NULL, (__bridge CFDictionaryRef)@{(__bridge NSString *)kCGImageMetadataEnumerateRecursively:@YES},
                                          ^bool(CFStringRef key, CGImageMetadataTagRef tag) {
      MetadataLinks(CFBridgingRelease(CGImageMetadataTagCopyValue(tag)), detector, links, 0);
      return links.count < 128;
    });
    CFRelease(metadata);
  }
  return @{@"links":[links.array sortedArrayUsingSelector:@selector(compare:)]};
}

void ShatterOpenTools(void) {
  [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil
    queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
      ShatterCallback(^{
        if (!patternPanel) return;
        ShatterPatternView *view = (ShatterPatternView *)patternPanel.contentView;
        for (NSScreen *screen in NSScreen.screens) {
          if ([screen.deviceDescription[@"NSScreenNumber"] isEqual:view.plan[@"display"]]) return;
        }
        Dismiss(patternPanel);
      });
    }];
  HashLock = [NSLock new];
  HashJobs = [NSMutableDictionary dictionary];
  ShatterRegister(@"file.download", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Download(input,error); });
  ShatterRegisterMain(@"link.open", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *address = input[@"url"];
    if (![address isKindOfClass:NSString.class] || address.length > 16384 ||
        [address rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound ||
        [address rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound ||
        [address containsString:@"\\"]) {
      return ShatterFail(error, @"refused", @"Choose an HTTP or HTTPS address.");
    }
    NSURL *url = [NSURL URLWithString:address];
    if (!url.host.length || ![@[@"https", @"http"] containsObject:url.scheme.lowercaseString] || url.user || url.password) {
      return ShatterFail(error, @"refused", @"Choose an HTTP or HTTPS address.");
    }
    if ([input[@"preview"] boolValue]) return @{@"url": url.absoluteString};
    if (!shatter_resident()) return ShatterFail(error, @"refused", @"Open the link from Shatter.");
    if (![NSWorkspace.sharedWorkspace openURL:url]) {
      *error = ShatterRefusal(@"failed", @"The browser could not open the link.");
      return nil;
    }
    return @{@"changed": @YES};
  });
  ShatterRegisterMain(@"display.tool", ^NSDictionary *(NSDictionary *input, ShatterError error) { return DisplayTool(input, error); });
  for (NSString *op in @[@"image.icon", @"image.cutout", @"image.clone"]) {
    ShatterRegister(op, ^NSDictionary *(NSDictionary *input, ShatterError error) {
      CGImageRef image = Pixels(input[@"path"], error);
      if (!image) return nil;
      NSDictionary *result;
      if ([op isEqual:@"image.icon"]) result = Icon(image, input, error);
      else if ([op isEqual:@"image.clone"]) result = CloneRegion(image, input, error);
      else result = Isolate(image, input[@"out"], error);
      CGImageRelease(image);
      return result;
    });
  }
  ShatterRegister(@"file.hash", ^NSDictionary *(NSDictionary *input, ShatterError error) { return HashFiles(input, error); });
  ShatterRegister(@"file.hash.status", ^NSDictionary *(NSDictionary *input, ShatterError error) { return HashControl(input, NO, error); });
  ShatterRegister(@"file.hash.cancel", ^NSDictionary *(NSDictionary *input, ShatterError error) { return HashControl(input, YES, error); });
  ShatterRegister(@"saved.stamp", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Digest(input, ChecksumSHA256, @"sha256", YES, nil, 1, error);
  });
  ShatterRegister(@"saved.preserve", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    int source = open([input[@"path"] fileSystemRepresentation], O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
    int target = open([input[@"stage"] fileSystemRepresentation], O_WRONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
    BOOL ok = source >= 0 && target >= 0 && Preserve(source, target);
    if (source >= 0) close(source);
    if (target >= 0) close(target);
    if (ok) return @{};
    *error = ShatterRefusal(@"failed", @"The dates or Finder tags could not be kept.");
    return nil;
  });
  ShatterRegister(@"saved.exchange", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Exchange(input, error); });
  ShatterRegister(@"saved.schedule", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
      ShatterEmit(@"saved.ready", input);
    });
    return @{};
  });
  ShatterRegister(@"color.convert", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Colour(input, error); });
  probeLock = [NSLock new];
  ShatterRegister(@"network.clock", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"now":@(NetworkNow())};
  });
  ShatterRegister(@"network.router", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"host":RouterAddress()};
  });
  ShatterRegister(@"network.cancel", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    uint64_t session = [input[@"session"] unsignedLongLongValue];
    @synchronized (probeLock) {
      if (session > stoppedWatch) stoppedWatch = session;
    }
    [probeLock lock];
    [probeLock unlock];
    return @{};
  });
  ShatterRegister(@"network.probe", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    [probeLock lock];
    @try {
      NSNumber *time = ProbeHost(input);
      return time ? @{@"latency_ms":time} : @{};
    } @finally {
      [probeLock unlock];
    }
  });
  ShatterRegister(@"network", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Counters(error); });
  ShatterRegister(@"file.metadata", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    NSError *cause = nil;
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:path error:&cause];
    if (!attrs) { *error = cause; return nil; }
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    NSDictionary *info = source ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL)) : nil;
    if (source) CFRelease(source);
    return @{@"bytes": @(attrs.fileSize), @"modified": @(attrs.fileModificationDate.timeIntervalSince1970),
             @"created": @(attrs.fileCreationDate.timeIntervalSince1970), @"image": Printable(info ?: @{})};
  });
  ShatterRegister(@"file.metadata.links", ^NSDictionary *(NSDictionary *input, ShatterError error) { return PictureLinks(input, error); });
  ShatterRegister(@"clipboard.view", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return ShatterBoardAccess(YES, error, ^NSDictionary *(ShatterError failure) {
      return ClipboardTool(input, NO, failure);
    });
  });
  ShatterRegister(@"clipboard.clear", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![input[@"dry"] boolValue]) return ShatterWriteBoard(input, nil, YES, error);
    return ShatterBoardAccess(YES, error, ^NSDictionary *(ShatterError failure) {
      return ClipboardTool(input, YES, failure);
    });
  });
  ShatterRegister(@"image.combine", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Combine(input, error); });
  ShatterRegister(@"image.split", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Split(input, error); });
  ShatterRegister(@"image.publish-folder", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *from = input[@"from"], *out = input[@"out"];
    if (![from isKindOfClass:NSString.class] || ![out isKindOfClass:NSString.class] ||
        !from.isAbsolutePath || !out.isAbsolutePath) {
      *error = ShatterRefusal(@"usage", @"Give absolute paths for the staged and final folders.");
      return nil;
    }
    if (ShatterPublish(AT_FDCWD, from.fileSystemRepresentation, AT_FDCWD, out.fileSystemRepresentation)) return @{@"changed": @YES};
    if (errno == EEXIST) *error = ShatterRefusal(@"conflict", @"Choose a new folder.");
    else *error = ShatterRefusal(@"failed", @"Could not publish the output folder.");
    return nil;
  });
  ShatterRegister(@"image.compare", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Compare(input, error); });
}
