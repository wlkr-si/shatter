#import "bridge.h"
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

void ShatterOpenTools(void) {
  ShatterRegister(@"image.combine", ^NSDictionary *(NSDictionary *input, NSError **error) { return Combine(input, error); });
  ShatterRegister(@"image.split", ^NSDictionary *(NSDictionary *input, NSError **error) { return Split(input, error); });
  ShatterRegister(@"image.compare", ^NSDictionary *(NSDictionary *input, NSError **error) { return Compare(input, error); });
}
