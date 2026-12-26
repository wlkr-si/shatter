#import "bridge.h"
#import <Accelerate/Accelerate.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

enum { Columns = 64, Gutter = 40 };

typedef struct {
  int w, h;
  const uint32_t *pixels;
} Frame;

static CGContextRef Bitmap(int w, int h) {
  CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef context = CGBitmapContextCreate(NULL, w, h, 8, 4 * w, rgb, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(rgb);
  return context;
}

static CGContextRef ReadFrame(NSString *path, int w, int h, NSError **error) {
  if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath || [path containsString:@"\0"]) {
    *error = ShatterRefusal(@"usage", @"Give absolute paths to the frames.");
    return NULL;
  }
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!source) {
    *error = ShatterRefusal(@"refused", @"Choose readable pictures for all the frames.");
    return NULL;
  }
  NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  NSInteger width = [info[(__bridge NSString *)kCGImagePropertyPixelWidth] integerValue];
  NSInteger height = [info[(__bridge NSString *)kCGImagePropertyPixelHeight] integerValue];
  if (width < 32 || height < 32 || height > 8192 || width > 16384 || width * height > 16777216 ||
      (w && (width != w || height != h)) || [info[(__bridge NSString *)kCGImagePropertyOrientation] intValue] > 1) {
    CFRelease(source);
    *error = ShatterRefusal(@"refused", @"Use upright frames of the same size, 32 pixels or larger, up to 16 megapixels and 8192 rows.");
    return NULL;
  }
  CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
  CFRelease(source);
  CGContextRef context = image ? Bitmap((int)width, (int)height) : NULL;
  if (context) CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
  else *error = ShatterRefusal(@"failed", @"Could not read a scroll frame.");
  CGImageRelease(image);
  return context;
}

static NSData *Signature(Frame f) {
  NSMutableData *data = [NSMutableData dataWithLength:f.h * Columns * sizeof(float)];
  float *row = data.mutableBytes;
  int width = f.w - MIN(Gutter, f.w / 12);
  for (int y = 0; y < f.h; y++, row += Columns) {
    const uint8_t *p = (const uint8_t *)(f.pixels + y * f.w);
    for (int i = 0; i < Columns; i++) {
      int start = i * width / Columns, end = MAX(start + 1, (i + 1) * width / Columns);
      int sum = 0;
      for (int x = start; x < end; x++) sum += 3 * p[x*4] + 5 * p[x*4+1] + 2 * p[x*4+2] + p[x*4+3];
      row[i] = (float)sum / (10 * (end - start));
    }
  }
  return data;
}

static BOOL Different(const float *a, const float *b) {
  for (int x = 0; x < Columns; x++) if (fabsf(a[x] - b[x]) > 2) return YES;
  return NO;
}

static int FixedEdge(const float *rows, int h, int count, BOOL bottom) {
  if (count < 2 || count >= h / 3) return 0;
  int detail = 0;
  for (int n = count; n > 0; n--) {
    const float *row = rows + (bottom ? h - n : n) * Columns;
    int edge = 0;
    for (int x = 0; x < Columns; x++) if (fabsf(row[x] - row[x-Columns]) > 4) edge++;
    if (edge > Columns / 2) return n;
    if (edge) detail++;
  }
  return detail >= 3 ? count : 0;
}

static int ScrollBar(Frame a, Frame b) {
  int limit = MIN(Gutter, a.w / 12);
  int first = -1, last = -1;
  for (int i = 0; i < limit; i++) {
    int x = a.w - 1 - i, run = 0, longest = 0, transitions = 0;
    for (int y = 1; y < a.h; y++) {
      int at = y * a.w + x;
      BOOL flat = a.pixels[at] == a.pixels[at-a.w] && b.pixels[at] == b.pixels[at-a.w];
      transitions += !flat;
      run = flat && a.pixels[at] != b.pixels[at] ? run + 1 : 0;
      longest = MAX(longest, run);
    }
    if (transitions <= 24 && longest >= 4) {
      if (first < 0) first = i;
      last = i;
    } else if (last >= 0) break;
  }
  if (first < 0 || first > 12 || last - first < 1 || last == limit - 1) return 0;
  int trim = last + 1;
  for (int i = 0; i < first && trim < limit; i++) {
    int same = 0;
    for (int y = 0; y < a.h; y++) {
      int x = (y + 1) * a.w - 1;
      same += a.pixels[x - trim] == a.pixels[x];
    }
    if (same < a.h * 0.8) break;
    trim++;
  }
  return trim;
}

static NSData *Gradients(NSData *signature, int top, int rows) {
  const float *first = (const float *)signature.bytes + top * Columns;
  NSMutableData *values = [NSMutableData dataWithLength:rows * Columns * sizeof(float)];
  vDSP_vsub(first, 1, first + Columns, 1, values.mutableBytes, 1, rows * Columns);
  return values;
}

static NSArray *Matches(NSData *one, NSData *two, int rows) {
  const float *a = one.bytes, *b = two.bytes;
  NSMutableData *energy = [NSMutableData dataWithLength:2 * (rows + 1) * sizeof(double)];
  double *energyA = energy.mutableBytes, *energyB = energyA + rows + 1;
  energyA[0] = energyB[0] = 0;
  for (int y = 0; y < rows; y++) {
    float ea, eb;
    vDSP_svesq(a + y * Columns, 1, &ea, Columns);
    vDSP_svesq(b + y * Columns, 1, &eb, Columns);
    energyA[y+1] = energyA[y] + ea;
    energyB[y+1] = energyB[y] + eb;
  }
  NSMutableArray *matches = [NSMutableArray array];
  int range = rows - MAX(12, rows / 7);
  for (int dy = -range; dy <= range; dy++) {
    int startA = MAX(dy, 0), startB = MAX(-dy, 0), overlap = rows - abs(dy);
    double energy = energyA[startA + overlap] - energyA[startA] + energyB[startB + overlap] - energyB[startB];
    if (energy < 100) continue;
    float distance;
    vDSP_distancesq(a + startA * Columns, 1, b + startB * Columns, 1, &distance, overlap * Columns);
    double error = distance / energy;
    if (error < 0.30) [matches addObject:@{@"dy": @(dy), @"error": @(error)}];
  }
  [matches sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"error" ascending:YES]]];
  if (matches.count > 128) [matches removeObjectsInRange:NSMakeRange(128, matches.count - 128)];
  return matches;
}

static NSDictionary *Measure(NSArray *files, NSError **error) {
  NSMutableArray<NSData *> *strips = [NSMutableArray array];
  int w = 0, h = 0, top = 0, bottom = 0, right = 0;
  CGContextRef first = NULL;
  for (NSString *path in files) {
    CGContextRef context = ReadFrame(path, w, h, error);
    if (!context) {
      if (first) CGContextRelease(first);
      return nil;
    }
    if (!first) {
      first = CGContextRetain(context);
      w = (int)CGBitmapContextGetWidth(context);
      h = (int)CGBitmapContextGetHeight(context);
      if ((uint64_t)files.count * h * h > 500000000 || (uint64_t)files.count * w * h > 536870912) {
        CGContextRelease(first);
        CGContextRelease(context);
        *error = ShatterRefusal(@"refused", @"Use fewer frames or a smaller scroll area.");
        return nil;
      }
      top = bottom = h / 3;
    }
    Frame current = {w, h, CGBitmapContextGetData(context)};
    NSData *strip = Signature(current);
    if (strips.count) {
      const float *a = strips.firstObject.bytes, *b = strip.bytes;
      for (int y = 0; y < top; y++) if (Different(a + y*Columns, b + y*Columns)) top = y;
      for (int n = 0; n < bottom; n++) {
        int i = (h - 1 - n) * Columns;
        if (Different(a + i, b + i)) bottom = n;
      }
      int bar = ScrollBar((Frame){w, h, CGBitmapContextGetData(first)}, current);
      right = MAX(right, bar);
    }
    [strips addObject:strip];
    CGContextRelease(context);
  }
  CGContextRelease(first);
  top = FixedEdge(strips.firstObject.bytes, h, top, NO);
  bottom = FixedEdge(strips.firstObject.bytes, h, bottom, YES);
  int rows = h - top - bottom - 1;
  NSMutableArray *pairs = [NSMutableArray array];
  NSData *previous = nil, *lastStrip = nil;
  for (NSData *strip in strips) {
    @autoreleasepool {
      NSData *current = Gradients(strip, top, rows);
      if (previous) [pairs addObject:[lastStrip isEqualToData:strip] ? @[@{@"dy": @0, @"error": @0}] : Matches(previous, current, rows)];
      lastStrip = strip;
      previous = current;
    }
  }
  return @{@"w": @(w), @"h": @(h), @"top": @(top), @"bottom": @(bottom), @"right": @(right), @"pairs": pairs};
}

static NSDictionary *Join(NSDictionary *input, NSError **error) {
  NSArray *files = input[@"files"], *offsets = input[@"offsets"];
  NSString *out = input[@"out"];
  NSInteger w = [input[@"w"] integerValue], h = [input[@"h"] integerValue];
  NSInteger top = [input[@"top"] integerValue], bottom = [input[@"bottom"] integerValue], right = [input[@"right"] integerValue];
  if (![offsets isKindOfClass:NSArray.class] || offsets.count != files.count || !out.isAbsolutePath ||
      w < 32 || w > 16384 || h < 32 || h > 8192 || top < 0 || bottom < 0 || top >= h || bottom >= h ||
      top + bottom >= h || right < 0 || right >= w) {
    *error = ShatterRefusal(@"usage", @"Give the measured dimensions, offsets and a PNG destination.");
    return nil;
  }
  NSInteger height = h - top - bottom, width = w - right;
  if ([offsets.firstObject integerValue] != 0) {
    *error = ShatterRefusal(@"usage", @"Start the offsets at zero.");
    return nil;
  }
  NSInteger low = 0, high = 0;
  for (NSNumber *offset in offsets) {
    NSInteger y = offset.integerValue;
    if (y < -131072 || y > 131072 || y > high + height || y < low - height) {
      *error = ShatterRefusal(@"refused", @"Choose a shorter series of overlapping pictures.");
      return nil;
    }
    low = MIN(low, y);
    high = MAX(high, y);
  }
  NSInteger total = high - low + height;
  if (width * total > 134217728) {
    *error = ShatterRefusal(@"refused", @"Choose a smaller area or a shorter page.");
    return nil;
  }
  CGContextRef canvas = Bitmap((int)width, (int)total);
  if (!canvas) {
    *error = ShatterRefusal(@"failed", @"Could not allocate the scroll picture.");
    return nil;
  }
  uint32_t *output = CGBitmapContextGetData(canvas);
  NSInteger start = 0, end = 0;
  for (NSUInteger i = 0; i < files.count; i++) {
    NSInteger y = [offsets[i] integerValue];
    if (y >= start && y + height <= end) continue;
    CGContextRef context = ReadFrame(files[i], (int)w, (int)h, error);
    if (!context) {
      CGContextRelease(canvas);
      return nil;
    }
    const uint32_t *pixels = CGBitmapContextGetData(context);
    NSInteger from = y < start ? y : (end + y) / 2;
    NSInteger to = y < start ? (start + y + height) / 2 : y + height;
    for (NSInteger r = from; r < to; r++)
      memcpy(output + (r-low) * width, pixels + (top+r-y) * w, width * sizeof(uint32_t));
    start = MIN(start, y);
    end = MAX(end, y + height);
    CGContextRelease(context);
  }
  CGImageRef image = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)UTTypePNG.identifier, 1, NULL);
  if (dest && image) CGImageDestinationAddImage(dest, image, NULL);
  BOOL ok = dest && image && CGImageDestinationFinalize(dest);
  if (dest) CFRelease(dest);
  CGImageRelease(image);
  if (!ok) {
    *error = ShatterRefusal(@"failed", @"Could not encode the joined picture.");
    return nil;
  }
  if (![data writeToFile:out options:NSDataWritingWithoutOverwriting error:error]) {
    if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
    return nil;
  }
  return @{@"w": @(width), @"h": @(total), @"changed": @YES};
}

void ShatterOpenStitch(void) {
  ShatterRegister(@"stitch", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSArray *files = input[@"files"];
    if (![files isKindOfClass:NSArray.class] || !files.count || files.count > 256) {
      *error = ShatterRefusal(@"usage", @"Give up to 256 frames in scroll order.");
      return nil;
    }
    return input[@"offsets"] ? Join(input, error) : Measure(files, error);
  });
}
