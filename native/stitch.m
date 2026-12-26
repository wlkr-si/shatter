#import "image.h"
#import <Accelerate/Accelerate.h>
#import <ApplicationServices/ApplicationServices.h>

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

static CGContextRef ReadFrame(NSString *path, int w, int h, ShatterError error) {
  if (!ShatterPath(path) || !path.isAbsolutePath) {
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
  int detail = 0, boundary = 0;
  float strength = 0;
  for (int n = count >= 6 ? count + 4 : count; n > 0; n--) {
    const float *row = rows + (bottom ? h - n : n) * Columns;
    int edge = 0;
    float contrast = 0;
    for (int x = 0; x < Columns; x++) {
      float difference = fabsf(row[x] - row[x-Columns]);
      if (difference > 4) edge++;
      contrast += difference;
    }
    if (edge > Columns / 2 && contrast > strength && (!boundary || boundary - n < 4)) {
      strength = contrast;
      boundary = n;
    }
    if (edge && n <= count) detail++;
  }
  if (boundary) return boundary;
  return detail >= 3 ? count : 0;
}

static NSData *Margin(Frame f) {
  int w = MIN(Gutter, f.w / 12);
  NSMutableData *data = [NSMutableData dataWithLength:f.h * w * sizeof(uint32_t)];
  uint32_t *columns = data.mutableBytes;
  for (int y = 0; y < f.h; y++)
    memcpy(columns + y*w, f.pixels + (y+1)*f.w - w, w * sizeof(uint32_t));
  return data;
}

static BOOL Contrast(uint32_t a, uint32_t b) {
  for (int shift = 0; shift < 32; shift += 8) {
    if (abs((int)((a >> shift) & 255) - (int)((b >> shift) & 255)) > 8) return YES;
  }
  return NO;
}

static int ScrollBar(NSData *one, NSData *two, int h, int top, int bottom, int dy) {
  const uint32_t *a = one.bytes, *b = two.bytes;
  int w = (int)(one.length / sizeof(uint32_t)) / h;
  int first = -1, last = -1;
  for (int x = w-1; x >= 0; x--) {
    int run = 0, longest = 0, transitions = 0, residual = 0, streak = 0;
    for (int y = top+1; y < h-bottom; y++) {
      int at = y*w + x;
      BOOL flat = !Contrast(a[at], a[at-w]) && !Contrast(b[at], b[at-w]);
      transitions += !flat;
      run = flat && Contrast(a[at], b[at]) ? run + 1 : 0;
      longest = MAX(longest, run);
      streak = y + dy >= top && y + dy < h-bottom && Contrast(a[at + dy*w], b[at]) ? streak + 1 : 0;
      residual = MAX(residual, streak);
    }
    if (transitions <= 24 && longest >= 4 && residual >= 6) {
      if (first < 0) first = x;
      last = x;
    } else if (last >= 0) break;
  }
  int gap = w - first - 1;
  if (first < 0 || gap > 12 || first - last < 1 || last == 0) return 0;
  for (int i = 0; i < gap && last > 0; i++) {
    int same = 0;
    for (int y = 0; y < h; y++) same += a[y*w+last-1] == a[(y+1)*w-1];
    if (same < h * 0.8) break;
    last--;
  }
  return w - last;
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

static NSDictionary *Measure(NSArray *files, int ignored, ShatterError error) {
  NSMutableArray<NSData *> *strips = [NSMutableArray array];
  int w = 0, h = 0, top = 0, bottom = 0, right = 0;
  NSMutableArray<NSData *> *margins = [NSMutableArray array];
  for (NSString *path in files) {
    CGContextRef context = ReadFrame(path, w, h, error);
    if (!context) return nil;
    if (!w) {
      w = (int)CGBitmapContextGetWidth(context);
      h = (int)CGBitmapContextGetHeight(context);
      if ((uint64_t)files.count * h * h > 500000000 || (uint64_t)files.count * w * h > 536870912) {
        CGContextRelease(context);
        return ShatterFail(error, @"refused", @"Use fewer frames or a smaller scroll area.");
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
    }
    [margins addObject:Margin(current)];
    [strips addObject:strip];
    CGContextRelease(context);
  }
  top = FixedEdge(strips.firstObject.bytes, h, top, NO);
  bottom = MAX(ignored, FixedEdge(strips.firstObject.bytes, h, bottom, YES));
  if (ignored && h - top - bottom < 32) return ShatterFail(error, @"usage", @"Leave at least 32 rows after ignoring the bottom edge.");
  int inset = h >= 96 ? 3 : 0;
  int rows = h - top - bottom - 1 - inset*2;
  NSMutableArray *pairs = [NSMutableArray array];
  NSData *previous = nil, *lastStrip = nil;
  for (NSData *strip in strips) {
    @autoreleasepool {
      NSData *current = Gradients(strip, top + inset, rows);
      if (previous) {
        NSArray *matches = [lastStrip isEqualToData:strip] ? @[@{@"dy": @0, @"error": @0}] : Matches(previous, current, rows);
        int dy = [matches.firstObject[@"dy"] intValue];
        int bar = ScrollBar(margins[pairs.count], margins[pairs.count+1], h, top, bottom, dy);
        right = MAX(right, bar);
        [pairs addObject:matches];
      }
      lastStrip = strip;
      previous = current;
    }
  }
  return @{@"w": @(w), @"h": @(h), @"top": @(top), @"bottom": @(bottom), @"right": @(right), @"pairs": pairs};
}

static NSDictionary *Join(NSDictionary *input, ShatterError error) {
  NSArray *files = input[@"files"], *offsets = input[@"offsets"];
  NSString *out = input[@"out"];
  NSInteger w = [input[@"w"] integerValue], h = [input[@"h"] integerValue];
  NSInteger top = [input[@"top"] integerValue], bottom = [input[@"bottom"] integerValue], right = [input[@"right"] integerValue];
  if (![offsets isKindOfClass:NSArray.class] || offsets.count != files.count || !out.isAbsolutePath ||
      w < 32 || w > 16384 || h < 32 || h > 8192 || top < 0 || bottom < 0 || top >= h || bottom >= h ||
      top + bottom >= h || right < 0 || right >= w) {
    return ShatterFail(error, @"usage", @"Give the measured dimensions, offsets and a PNG destination.");
  }
  NSInteger height = h - top - bottom, width = w - right;
  if ([offsets.firstObject integerValue] != 0) return ShatterFail(error, @"usage", @"Start the offsets at zero.");
  NSInteger low = 0, high = 0;
  for (NSNumber *offset in offsets) {
    NSInteger y = offset.integerValue;
    if (y < -131072 || y > 131072 || y > high + height || y < low - height) {
      return ShatterFail(error, @"refused", @"Choose a shorter series of overlapping pictures.");
    }
    low = MIN(low, y);
    high = MAX(high, y);
  }
  NSInteger total = high - low + height;
  if (width * total > 134217728) return ShatterFail(error, @"refused", @"Choose a smaller area or a shorter page.");
  CGContextRef canvas = Bitmap((int)width, (int)total);
  if (!canvas) return ShatterFail(error, @"failed", @"Could not allocate the scroll picture.");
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
  NSData *data = ShatterEncodeImage(image, UTTypePNG, nil);
  CGImageRelease(image);
  if (!data) return ShatterFail(error, @"failed", @"Could not encode the joined picture.");
  if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
  return @{@"w": @(width), @"h": @(total), @"changed": @YES};
}

static NSNumber *activeSession;

static BOOL CanScroll(void) {
  return AXIsProcessTrusted() && CGPreflightPostEventAccess();
}

static BOOL Advance(NSDictionary *frame, ShatterError error) {
  if (!CanScroll()) {
    *error = ShatterRefusal(@"permission", @"Automatic scrolling needs existing Accessibility access. Scroll by hand instead.");
    return NO;
  }
  pid_t pid = [frame[@"pid"] intValue];
  CGWindowID target = [frame[@"window"] unsignedIntValue];
  NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
  if (pid > 0 && target && NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == pid) {
    for (NSDictionary *window in windows) {
      if ([window[(__bridge NSString *)kCGWindowLayer] integerValue] != 0) continue;
      if ([window[(__bridge NSString *)kCGWindowNumber] unsignedIntValue] != target ||
          [window[(__bridge NSString *)kCGWindowOwnerPID] intValue] != pid) break;
      CGRect bounds;
      if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[(__bridge NSString *)kCGWindowBounds], &bounds)) break;
      int amount = frame[@"amount"] ? [frame[@"amount"] intValue] : (int)floor(bounds.size.height * 0.4);
      if (amount >= bounds.size.height) {
        *error = ShatterRefusal(@"usage", @"Choose a scroll amount smaller than the window.");
        return NO;
      }
      if (amount <= 0) break;
      CGEventRef wheel = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 1, -amount);
      if (!wheel) break;
      CGEventSetLocation(wheel, CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)));
      CGEventPostToPid(pid, wheel);
      CFRelease(wheel);
      return YES;
    }
  }
  *error = ShatterRefusal(@"refused", @"Keep the chosen window in front for automatic scrolling.");
  return NO;
}

static void RegisterScrolling(void) {
  NSObject *gate = [NSObject new];
  ShatterRegister(@"scroll.state", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @synchronized (gate) {
      if ([input[@"auto"] boolValue]) return @{@"active": @((BOOL)(activeSession != nil)), @"available": @(CanScroll())};
      return @{@"active": @((BOOL)(activeSession != nil))};
    }
  });
  ShatterRegister(@"scroll.start", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSNumber *session = input[@"session"];
    if (!shatter_resident() || ![session isKindOfClass:NSNumber.class] || !session.unsignedLongLongValue) {
      return ShatterFail(error, @"refused", @"Use scroll start in the signed resident.");
    }
    @synchronized (gate) {
      if (activeSession && ![activeSession isEqual:session]) {
        return ShatterFail(error, @"busy", @"Finish the current scroll capture first.");
      }
      if (input[@"advance"] && !Advance(input[@"advance"], error)) return nil;
      if (!activeSession) ShatterAfter(DISPATCH_TIME_NOW, ^{ ShatterTrayScroll(session); });
      activeSession = session;
    }
    int delay = input[@"delay_ms"] ? [input[@"delay_ms"] intValue] : (input[@"advance"] ? 480 : 120);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_MSEC), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      @synchronized (gate) {
        if ([activeSession isEqual:session]) ShatterEmit(@"scroll.tick", @{@"session": session});
      }
    });
    return @{@"active": @YES};
  });
  ShatterRegister(@"scroll.expire", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSNumber *session = input[@"session"];
    int64_t delay = [input[@"delay_ms"] longLongValue];
    if (![session isKindOfClass:NSNumber.class] || delay < 1 || delay > 86400001) {
      return ShatterFail(error, @"usage", @"Give a scroll session and a delay of up to one day.");
    }
    dispatch_after(dispatch_walltime(NULL, delay * NSEC_PER_MSEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
      ShatterEmit(@"scroll.expire", @{@"session": session});
    });
    return @{};
  });
  ShatterRegister(@"scroll.stop", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    @synchronized (gate) {
      if ([activeSession isEqual:input[@"session"]]) {
        activeSession = nil;
        ShatterAfter(DISPATCH_TIME_NOW, ^{ ShatterTrayScroll(nil); });
      }
      return @{@"active": @((BOOL)(activeSession != nil))};
    }
  });
}

void ShatterOpenStitch(void) {
  RegisterScrolling();
  ShatterRegister(@"stitch", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSArray *files = input[@"files"];
    if (![files isKindOfClass:NSArray.class] || !files.count || files.count > 256) {
      return ShatterFail(error, @"usage", @"Give up to 256 frames in scroll order.");
    }
    return input[@"offsets"] ? Join(input, error) : Measure(files, [input[@"ignore_bottom"] intValue], error);
  });
}
