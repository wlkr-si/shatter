#import "bridge.h"
#import <CommonCrypto/CommonDigest.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <net/if_dl.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static CGImageRef Pixels(NSString *path, NSError **error) {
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
    image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    if (!image) *error = ShatterRefusal(@"failed", @"ImageIO could not decode this picture.");
  }
  CFRelease(source);
  return image;
}

static CGContextRef Canvas(size_t w, size_t h, NSError **error) {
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

static BOOL WritePNG(CGImageRef image, NSString *out, NSError **error) {
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, CFSTR("public.png"), 1, NULL);
  if (image && dest) CGImageDestinationAddImage(dest, image, NULL);
  BOOL ok = image && dest && CGImageDestinationFinalize(dest);
  if (dest) CFRelease(dest);
  if (!ok) {
    *error = ShatterRefusal(@"failed", @"Could not encode the PNG.");
    return NO;
  }
  if ([data writeToFile:out options:NSDataWritingWithoutOverwriting error:error]) return YES;
  if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new file.");
  return NO;
}

static NSDictionary *SaveCanvas(CGContextRef c, NSString *out, NSError **error) {
  CGImageRef image = CGBitmapContextCreateImage(c);
  CGContextRelease(c);
  BOOL ok = WritePNG(image, out, error);
  NSDictionary *result = ok ? @{@"changed": @YES, @"out": out, @"w": @(CGImageGetWidth(image)), @"h": @(CGImageGetHeight(image))} : nil;
  CGImageRelease(image);
  return result;
}

static NSDictionary *Combine(NSDictionary *input, NSError **error) {
  size_t w = [input[@"w"] unsignedIntegerValue], h = [input[@"h"] unsignedIntegerValue];
  CGContextRef c = Canvas(w, h, error);
  if (!c) return nil;
  for (NSDictionary *item in input[@"tiles"]) {
    CGImageRef image = Pixels(item[@"path"], error);
    if (!image) { CGContextRelease(c); return nil; }
    CGFloat x = [item[@"x"] doubleValue], y = [item[@"y"] doubleValue];
    CGContextDrawImage(c, CGRectMake(x, h-y-CGImageGetHeight(image), CGImageGetWidth(image), CGImageGetHeight(image)), image);
    CGImageRelease(image);
  }
  return SaveCanvas(c, input[@"out"], error);
}

static NSDictionary *Split(NSDictionary *input, NSError **error) {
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

static NSDictionary *Compare(NSDictionary *input, NSError **error) {
  CGImageRef a = Pixels(input[@"left"], error);
  if (!a) return nil;
  CGImageRef b = Pixels(input[@"right"], error);
  if (!b) { CGImageRelease(a); return nil; }
  size_t aw = CGImageGetWidth(a), ah = CGImageGetHeight(a), bw = CGImageGetWidth(b), bh = CGImageGetHeight(b);
  size_t w = MAX(aw,bw), h = MAX(ah,bh);
  CGContextRef left = Canvas(w,h,error), right = left ? Canvas(w,h,error) : NULL;
  if (right) {
    CGContextDrawImage(left, CGRectMake(0,h-ah,aw,ah), a);
    CGContextDrawImage(right, CGRectMake(0,h-bh,bw,bh), b);
  }
  CGImageRelease(a);
  CGImageRelease(b);
  if (!right) { if (left) CGContextRelease(left); return nil; }
  uint8_t *p = CGBitmapContextGetData(left), *q = CGBitmapContextGetData(right);
  size_t changed = 0, count = 0;
  int tolerance = [input[@"tolerance"] intValue];
  for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++, p += 4, q += 4) {
    BOOL inA = x < aw && y < ah, inB = x < bw && y < bh;
    BOOL diff = inA != inB;
    for (int k = 0; k < 4; k++) if (abs(p[k]-q[k]) > tolerance) diff = YES;
    if (inA || inB) count++;
    if (diff) changed++;
    p[0] = diff ? 255 : 0;
    p[1] = diff ? 46 : 0;
    p[2] = diff ? 90 : 0;
    p[3] = diff ? 255 : 0;
  }
  CGContextRelease(right);
  NSMutableDictionary *result = [@{@"changed": @NO, @"different": @(changed), @"pixels": @(count),
                                    @"equal": @((BOOL)(changed == 0)), @"similarity": @(1.0 - (double)changed/count),
                                    @"w": @(w), @"h": @(h)} mutableCopy];
  if (input[@"out"]) {
    NSDictionary *saved = SaveCanvas(left, input[@"out"], error);
    if (!saved) return nil;
    [result addEntriesFromDictionary:saved];
  } else CGContextRelease(left);
  return result;
}

static NSDictionary *Digest(NSString *path, NSError **error) {
  NSInputStream *stream = [NSInputStream inputStreamWithFileAtPath:path];
  [stream open];
  CC_SHA256_CTX ctx;
  CC_SHA256_Init(&ctx);
  uint8_t block[32768], digest[CC_SHA256_DIGEST_LENGTH];
  NSInteger n;
  uint64_t bytes = 0;
  while ((n = [stream read:block maxLength:sizeof(block)]) > 0) {
    CC_SHA256_Update(&ctx, block, (CC_LONG)n);
    bytes += n;
  }
  [stream close];
  if (n < 0 || !stream) {
    *error = ShatterRefusal(@"failed", @"Could not read the file to the end.");
    return nil;
  }
  CC_SHA256_Final(digest, &ctx);
  NSMutableString *hex = [NSMutableString string];
  for (size_t i = 0; i < sizeof(digest); i++) [hex appendFormat:@"%02x", digest[i]];
  return @{@"sha256": hex, @"bytes": @(bytes)};
}

static NSDictionary *Colour(NSDictionary *input, NSError **error) {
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
      *error = ShatterRefusal(@"usage", @"Give a colour like #12AB34 or #12AB34FF.");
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
  CGFloat light = value * (1-sat/2);
  CGFloat saturation = light <= 0 || light >= 1 ? 0 : (value-light)/MIN(light,1-light);
  NSString *hex = [NSString stringWithFormat:@"#%02lX%02lX%02lX", lround(r*255), lround(g*255), lround(b*255)];
  if (a < 1) hex = [hex stringByAppendingFormat:@"%02lX", lround(a*255)];
  return @{@"hex": hex, @"rgb": @[@(lround(r*255)), @(lround(g*255)), @(lround(b*255))], @"alpha": @(a),
           @"hsl": @[@(hue*360), @(saturation*100), @(light*100)], @"hsv": @[@(hue*360), @(sat*100), @(value*100)]};
}

static NSDictionary *Counters(NSError **error) {
  struct ifaddrs *addresses;
  if (getifaddrs(&addresses)) {
    *error = ShatterRefusal(@"failed", @"Could not read network counters.");
    return nil;
  }
  NSMutableArray *items = [NSMutableArray array];
  for (struct ifaddrs *it = addresses; it; it = it->ifa_next) {
    if (!it->ifa_addr || it->ifa_addr->sa_family != AF_LINK || !it->ifa_data || !(it->ifa_flags & IFF_UP)) continue;
    struct if_data *stats = it->ifa_data;
    [items addObject:@{@"interface": @(it->ifa_name), @"received": @(stats->ifi_ibytes), @"sent": @(stats->ifi_obytes)}];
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


void ShatterOpenTools(void) {
  ShatterRegister(@"file.hash", ^NSDictionary *(NSDictionary *input, NSError **error) { return Digest(input[@"path"], error); });
  ShatterRegister(@"color.convert", ^NSDictionary *(NSDictionary *input, NSError **error) { return Colour(input, error); });
  ShatterRegister(@"network", ^NSDictionary *(NSDictionary *input, NSError **error) { return Counters(error); });
  ShatterRegister(@"file.metadata", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *path = input[@"path"];
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:path error:error];
    if (!attrs) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    NSDictionary *info = source ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL)) : nil;
    if (source) CFRelease(source);
    return @{@"bytes": @(attrs.fileSize), @"modified": @(attrs.fileModificationDate.timeIntervalSince1970),
             @"created": @(attrs.fileCreationDate.timeIntervalSince1970), @"image": Printable(info ?: @{})};
  });
  ShatterRegisterMain(@"clipboard.view", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *name = input[@"pasteboard"];
    NSPasteboard *board;
    if (name.length && ![name isEqual:NSPasteboardNameGeneral]) board = [NSPasteboard pasteboardWithName:name];
    else if (!shatter_resident() || [NSProcessInfo.processInfo.environment[@"SHATTER_DEV"] isEqual:@"1"])
      board = [NSPasteboard pasteboardWithName:[NSString stringWithFormat:@"si.wlkr.shatter.dev.%d", getpid()]];
    else board = NSPasteboard.generalPasteboard;
    return @{@"change": @(board.changeCount), @"types": board.types ?: @[]};
  });
  ShatterRegister(@"image.combine", ^NSDictionary *(NSDictionary *input, NSError **error) { return Combine(input, error); });
  ShatterRegister(@"image.split", ^NSDictionary *(NSDictionary *input, NSError **error) { return Split(input, error); });
  ShatterRegister(@"image.compare", ^NSDictionary *(NSDictionary *input, NSError **error) { return Compare(input, error); });
}
