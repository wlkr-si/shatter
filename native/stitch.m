#import "drawing.h"
#import "motion.h"
#import <Accelerate/Accelerate.h>
#import <CoreText/CoreText.h>
#import <ApplicationServices/ApplicationServices.h>
#import <zlib.h>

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
  CGImageSourceRef source = ShatterOpenPicture(path, NULL, error);
  if (!source) return NULL;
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

static NSMutableData *Signature(Frame f, uint32_t *checks) {
  NSMutableData *data = [NSMutableData dataWithLength:f.h * Columns * sizeof(float)];
  float *row = data.mutableBytes;
  for (int y = 0; y < f.h; y++, row += Columns) {
    const uint8_t *p = (const uint8_t *)(f.pixels + y * f.w);
    checks[y] = (uint32_t)crc32(0,p,f.w*sizeof(uint32_t));
    for (int i = 0; i < Columns; i++) {
      int start = i * f.w / Columns, end = MAX(start + 1, (i + 1) * f.w / Columns);
      int sum = 0;
      for (int x = start; x < end; x++) sum += 3 * p[x*4] + 5 * p[x*4+1] + 2 * p[x*4+2] + p[x*4+3];
      row[i] = (float)sum / (10 * (end - start));
    }
  }
  return data;
}

static BOOL Different(const float *a, const float *b, float threshold, int tolerance) {
  for (int x = 0; x < Columns; x++) if (fabsf(a[x] - b[x]) > threshold && --tolerance < 0) return YES;
  return NO;
}

static int StableRows(NSArray<NSMutableData *> *strips, int h, BOOL bottom, int start, int end, int tolerance) {
  const float *rows = strips.firstObject.bytes;
  for (NSUInteger i = 1; i < strips.count; i++) {
    const float *next = strips[i].bytes;
    for (int n = start; n < end; n++) {
      int at = (bottom ? h-1-n : n) * Columns;
      if (Different(rows+at, next+at, 2, tolerance)) {
        end = n;
        break;
      }
    }
  }
  return MAX(start, end);
}

static int FixedEdge(NSArray<NSMutableData *> *strips, int h, BOOL bottom) {
  const float *rows = strips.firstObject.bytes;
  int count = StableRows(strips, h, bottom, 0, h/3, 5);
  int exact = StableRows(strips, h, bottom, 0, count, 0);
  if (count == h/3) count = exact;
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
    if (edge && n <= exact) detail++;
  }
  if (boundary > exact) return StableRows(strips, h, bottom, boundary, count, 0);
  return boundary || detail >= 3 ? exact : 0;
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

static int SameSide(Frame current, const uint32_t *first, int limit, int ignored, BOOL right, int inset) {
  for (int y = 0; y < current.h - ignored && limit; y++) {
    int start = y * current.w + (right ? current.w-1 : 0);
    for (int x = inset; x < limit; x++) {
      int i = right ? start-x : start+x;
      if (current.pixels[i] != first[i]) {
        limit = x;
        break;
      }
    }
  }
  return limit;
}

static int Sidebar(Frame first, int limit, int top, int bottom, BOOL right) {
  if (limit < 8 || limit >= first.w / 2) return 0;
  int detail = 0, firstRow = first.h, lastRow = 0;
  for (int x = 1; x <= limit; x++) {
    int i = right ? first.w-x : x;
    int edge = 0;
    for (int y = top; y < first.h-bottom; y++) {
      const uint32_t *row = first.pixels + y * first.w;
      edge += Contrast(row[i], row[i-1]);
      if (x < limit && y > top && Contrast(row[i], row[i-first.w])) {
        detail++;
        firstRow = MIN(y, firstRow);
        lastRow = MAX(y, lastRow);
      }
    }
    if (detail >= 12 && edge * 4 >= (first.h-top-bottom) * 3) return x;
  }
  return detail >= 12 && lastRow-firstRow >= (first.h-top-bottom)/4 && limit >= first.w/10 ? limit : 0;
}

static int FixedWidth(Frame frame, int top, int bottom, int x, int count, NSArray *pairs) {
  if (!count) return 0;
  for (NSArray *pair in pairs) {
    int step = abs([pair.firstObject[@"dy"] intValue]);
    if (!step) continue;
    for (int y = top; y < frame.h-bottom-step; y++) {
      const uint32_t *row = frame.pixels + y*frame.w + x;
      if (memcmp(row, row + step*frame.w, count*sizeof(uint32_t))) return count;
    }
  }
  return 0;
}

static void DrawSidebar(Frame frame, int top, int height, uint32_t *output, int width, int rows, int x, int count, int begin, int end) {
  if (!count) return;
  const uint32_t *fill = NULL;
  int fewest = count;
  for (int y = height-1; y >= 0; y--) {
    const uint32_t *row = frame.pixels + (top+y) * frame.w + x;
    int changes = 0;
    for (int i = 1; i < count && changes < fewest; i++) changes += row[i] != row[i-1];
    if (changes < fewest) {
      fewest = changes;
      fill = row;
    }
    if (!fewest) break;
  }
  for (int y = MAX(0,begin-top); y < MIN(rows,end-top); y++) {
    const uint32_t *row = y < height ? frame.pixels + (top+y) * frame.w + x : fill;
    memcpy(output + (top+y-begin) * width + x, row, count * sizeof(uint32_t));
  }
}

static int ScrollBar(NSData *one, NSData *two, int h, int top, int bottom, int dy, NSRange left, NSRange right) {
  if (one == two) return 0;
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
      BOOL clear = y+dy >= top && y+dy < h-bottom && !NSLocationInRange(y+dy,left) && !NSLocationInRange(y,right);
      streak = clear && Contrast(a[at + dy*w], b[at]) ? streak + 1 : 0;
      residual = MAX(residual, streak);
    }
    if (transitions <= 24 && longest >= 4 && residual >= 6) {
      if (first < 0) first = x;
      last = x;
    } else if (last >= 0) break;
  }
  int gap = w - first - 1;
  if (gap > 12 || first <= last || last == 0) return 0;
  while (last > 0) {
    int moving = 0;
    for (int y = top; y < h-bottom && moving < 4; y++) {
      int i = y*w + first, j = y*w + last-1;
      moving = a[i] == a[j] && b[i] == b[j] && Contrast(a[i], b[i]) ? moving+1 : 0;
    }
    if (moving < 4) break;
    last--;
  }
  if (!last) return 0;
  for (int i = 0; i < gap && last > 0; i++) {
    int same = 0;
    for (int y = 0; y < h; y++) same += a[y*w+last-1] == a[(y+1)*w-1];
    if (same < h * 0.8) break;
    last--;
  }
  return w - last;
}

static NSData *Gradients(NSMutableData *signature, int top, int rows, int w, int leading, int trailing) {
  float *data = (float *)signature.mutableBytes + top * Columns;
  if (leading || trailing) {
    int left = (leading * Columns + w-1) / w, rightEdge = (w-trailing) * Columns / w;
    for (int y = 0; y <= rows; y++) {
      memset(data + y*Columns, 0, left * sizeof(float));
      memset(data + y*Columns + rightEdge, 0, (Columns-rightEdge) * sizeof(float));
    }
  }
  NSMutableData *values = [NSMutableData dataWithLength:rows * Columns * sizeof(float)];
  vDSP_vsub(data, 1, data + Columns, 1, values.mutableBytes, 1, rows * Columns);
  return values;
}

static BOOL SharedDetail(const float *a, const float *b, int overlap) {
  int detail = 0, run = 0;
  BOOL close = YES;
  for (int y = 0; y < overlap; y++, a += Columns, b += Columns) {
    if (Different(a, b, .25, 0)) {
      if (close && Different(a, b, 6, 0)) close = NO;
      detail = run = 0;
      continue;
    }
    if (run && Different(a, a-Columns, 2, 0)) detail++;
    if (++run >= overlap/7 && detail >= 4) return YES;
  }
  return close;
}

static int DistinctShift(NSData *one, NSData *two, int top, int rows) {
  const float *a = (const float *)one.bytes + top*Columns;
  const float *b = (const float *)two.bytes + top*Columns;
  NSMutableDictionary<NSData *, NSNumber *> *positions = [NSMutableDictionary dictionary];
  for (int y = 1; y < rows; y++) {
    const float *row = a+y*Columns;
    if (!Different(row, row-Columns, 2, 1)) continue;
    NSData *key = [NSData dataWithBytes:row length:Columns*sizeof(float)];
    positions[key] = positions[key] ? @(-1) : @(y);
  }
  NSMutableData *counts = [NSMutableData dataWithLength:2*rows*sizeof(int)];
  int *votes = (int *)counts.mutableBytes + rows;
  int best = 0, next = 0;
  for (int y = 1; y < rows; y++) {
    const float *row = b+y*Columns;
    if (!Different(row, row-Columns, 2, 1)) continue;
    NSNumber *at = positions[[NSData dataWithBytesNoCopy:(void *)row length:Columns*sizeof(float) freeWhenDone:NO]];
    if (at.intValue > 0) votes[at.intValue-y]++;
  }
  for (int dy = 1-rows; dy < rows; dy++) {
    if (votes[dy] > votes[best]) { next = votes[best]; best = dy; }
    else if (dy != best) next = MAX(next, votes[dy]);
  }
  int overlap = rows - abs(best);
  return votes[best] >= MAX(12, 2*next+1) && overlap >= MAX(32, rows/7) ? best : 0;
}

static NSArray *UnchangedRows(NSData *one, NSData *two, int top, int rows) {
  int best = DistinctShift(one, two, top, rows);
  if (!best) return nil;
  int overlap = rows - abs(best);
  const float *a = (const float *)one.bytes + (top+MAX(best,0))*Columns;
  const float *b = (const float *)two.bytes + (top+MAX(-best,0))*Columns;
  int bands = 0, changed = 0, run = 0, longest = 0;
  for (int y = 0; y < overlap; y++, a += Columns, b += Columns) {
    int differences = 0;
    for (int x = 0; x < Columns; x++) differences += fabsf(a[x]-b[x]) > .25;
    if (!differences) {
      longest = MAX(longest, ++run);
      continue;
    }
    if (differences < Columns/10) return nil;
    if (run || y == 0) bands++;
    run = 0;
    changed++;
  }
  if (!changed || bands > 2 || changed*4 > overlap*3 || longest < overlap/5) return nil;
  return @[@{@"dy":@(best), @"error":@0, @"masked":@YES}];
}

static NSArray *Matches(NSData *one, NSData *two, int rows, NSData *first, NSData *second, int top) {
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
    if (error >= 0.30) continue;
    const float *left = (const float *)first.bytes + (top+startA)*Columns;
    const float *right = (const float *)second.bytes + (top+startB)*Columns;
    if (error == 0 ? !Different(left, right, 2, 0) : SharedDetail(left, right, overlap)) [matches addObject:@{@"dy": @(dy), @"error": @(error)}];
  }
  [matches sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"error" ascending:YES]]];
  if (matches.count > 128) [matches removeObjectsInRange:NSMakeRange(128, matches.count - 128)];
  return matches;
}

static NSDictionary *BetweenFrames(NSData *before, NSData *middle, NSData *after, int rows, int step) {
  int span = abs(step), size = rows * Columns;
  if (!span) return nil;
  const float *start = step > 0 ? before.bytes : after.bytes;
  const float *end = step > 0 ? after.bytes : before.bytes;
  const float *sample = middle.bytes;
  float energy;
  vDSP_svesq(sample, 1, &energy, size);
  if (energy < 100) return nil;
  NSMutableData *page = [NSMutableData dataWithLength:(size + span*Columns) * sizeof(float)];
  float *p = page.mutableBytes;
  memcpy(p, start, span*Columns * sizeof(float));
  memcpy(p + span*Columns, end, size * sizeof(float));
  NSMutableData *buffers = [NSMutableData dataWithLength:2 * size * sizeof(float)];
  float *slope = buffers.mutableBytes, *diff = slope + size;
  NSDictionary *match = nil;
  for (int y = 0; y < span; y++, p += Columns) {
    float square, dot, residual;
    vDSP_vsub(p, 1, p+Columns, 1, slope, 1, size);
    vDSP_vsub(p, 1, sample, 1, diff, 1, size);
    vDSP_svesq(slope, 1, &square, size);
    vDSP_dotpr(slope, 1, diff, 1, &dot, size);
    if (square < 100 || dot <= square*.05 || dot >= square*.95) continue;
    float scale = -dot/square;
    vDSP_vsma(slope, 1, &scale, diff, 1, diff, 1, size);
    vDSP_svesq(diff, 1, &residual, size);
    if (residual > energy*.001) continue;
    if (match) return nil;
    match = @{@"dy": @(y+MIN(step,0)), @"error": @(residual/energy), @"between": @YES, @"mix": @(-scale)};
  }
  return match;
}

static BOOL CheckIntermediate(NSArray *files, NSUInteger middle, int w, int h, int top, int bottom,
                              int leading, int trailing, int span, NSDictionary *match, ShatterError error) {
  CGContextRef before = ReadFrame(files[middle-1], w, h, error);
  CGContextRef sample = before ? ReadFrame(files[middle], w, h, error) : NULL;
  CGContextRef after = sample ? ReadFrame(files[middle+1], w, h, error) : NULL;
  BOOL valid = after != NULL;
  if (valid && !span && !match) {
    valid = !memcmp(CGBitmapContextGetData(before), CGBitmapContextGetData(after), w*h*sizeof(uint32_t));
  } else if (valid && match[@"crossfade"]) {
    const uint8_t *a = CGBitmapContextGetData(before), *b = CGBitmapContextGetData(after), *m = CGBitmapContextGetData(sample);
    for (int y = top; y < h-bottom && valid; y++) {
      for (int x = (y*w+leading)*4; x < ((y+1)*w-trailing)*4; x++) {
        if (abs(2*m[x]-a[x]-b[x]) > 1) { valid = NO; break; }
      }
    }
  } else if (valid && !match) {
    const uint32_t *a = CGBitmapContextGetData(before), *b = CGBitmapContextGetData(sample), *c = CGBitmapContextGetData(after);
    int end = h-bottom;
    uint32_t fill = b[(span > 0 ? end-span : top)*w+leading];
    size_t bytes = (w-leading-trailing)*sizeof(uint32_t);
    for (int y = top; y < end && valid; y++) {
      const uint32_t *row = b+y*w+leading;
      if (memcmp(a+y*w+leading, c+y*w+leading, bytes)) valid = NO;
      else if (y+span >= top && y+span < end) valid = !memcmp(row, a+(y+span)*w+leading, bytes);
      else for (int x = 0; x < w-leading-trailing; x++) {
        if (row[x] != fill) { valid = NO; break; }
      }
    }
  } else if (valid) {
    const uint8_t *a = CGBitmapContextGetData(span > 0 ? before : after);
    const uint8_t *b = CGBitmapContextGetData(span > 0 ? after : before);
    const uint8_t *m = CGBitmapContextGetData(sample);
    int step = abs(span);
    int at = [match[@"dy"] intValue] - MIN(0, span);
    float mix = [match[@"mix"] floatValue];
    for (int y = 0; y < h-top-bottom && valid; y++) {
      int row = at+y;
      const uint8_t *p = row < step ? a+(top+row)*w*4 : b+(top+row-step)*w*4;
      row++;
      const uint8_t *q = row < step ? a+(top+row)*w*4 : b+(top+row-step)*w*4;
      const uint8_t *r = m+(top+y)*w*4;
      for (int x = leading*4; x < (w-trailing)*4; x++) {
        if (fabsf(r[x] - (p[x] + mix*(q[x]-p[x]))) > 3) { valid = NO; break; }
      }
    }
  }
  if (before) CGContextRelease(before);
  if (sample) CGContextRelease(sample);
  if (after) CGContextRelease(after);
  return valid;
}

static NSRange PinnedPatch(NSData *first, NSData *second, int top, int end, int dy, int inset) {
  const float *a = first.bytes, *b = second.bytes;
  NSRange fixed = NSMakeRange(0,0);
  for (int side = 0; side < 2; side++) {
    const float *here = side ? b : a, *away = side ? a : b;
    int shift = side ? dy : -dy;
    int start = top+MAX(0,-shift), limit = end-MAX(0,shift);
    int begin = start, stable = 0, edges = 0;
    for (int y = start; y <= limit; y++) {
      if (y == limit || !Different(here+y*Columns,away+(y+shift)*Columns,.25,0)) {
        int length = y-begin;
        if (length > fixed.length && length >= 8 && length <= (end-top)/2 && stable >= 16 && edges >= 6)
          fixed = NSMakeRange(begin,length);
        begin = y+1;
        stable = edges = 0;
        continue;
      }
      if (y <= top+inset || y+1 >= end-inset) continue;
      BOOL edge = NO;
      for (int x = 0; x < Columns; x++) {
        int at = y*Columns+x;
        if (fabsf(a[at]-b[at]) > .25 || fabsf(here[at]-away[at+shift*Columns]) <= 8) continue;
        stable++;
        for (int k = -Columns; k <= Columns; k += Columns*2) {
          float da = a[at]-a[at+k], db = b[at]-b[at+k];
          if (fabsf(da) > 6 && fabsf(db) > 6 && da*db > 0) edge = YES;
        }
      }
      edges += edge;
    }
  }
  int firstEdge[2] = {-1, -1};
  for (int y = top+inset+1; y < end-inset; y++) {
    int run[2] = {0, 0};
    for (int x = 0; x < Columns; x++) {
      int at = y*Columns+x;
      float da = a[at] - a[at-Columns], db = b[at] - b[at-Columns];
      BOOL edge = fabsf(da) > 6 && fabsf(db) > 6 && da*db > 0;
      for (int side = 0; side < 2; side++) {
        int shift = side ? dy : -dy;
        const float *here = side ? b : a, *away = side ? a : b;
        BOOL moves = edge && y+shift > top && y+shift < end &&
          (fabsf(here[at]-away[at+shift*Columns]) > 8 ||
           fabsf(here[at-Columns]-away[at+(shift-1)*Columns]) > 8);
        run[side] = moves ? run[side]+1 : 0;
        if (run[side] < Columns/8) continue;
        if (firstEdge[side] < 0) firstEdge[side] = y;
        if (y - firstEdge[side] < 8) continue;
        int begin = firstEdge[side], stop = y;
        while (begin > top && begin+shift > top &&
               Different(here+(begin-1)*Columns, away+(begin+shift-1)*Columns, 2, 1)) begin--;
        while (stop < end && stop+shift < end &&
               Different(here+stop*Columns, away+(stop+shift)*Columns, 2, 1)) stop++;
        if (stop+shift == end) stop = end;
        return NSMakeRange(begin, stop-begin);
      }
    }
  }
  return fixed;
}

static BOOL SamePatch(NSData *one, NSData *two, NSRange range) {
  const float *a = one.bytes, *b = two.bytes;
  int begin = (int)range.location, end = (int)NSMaxRange(range), active = 0;
  for (int x = 0; x < Columns; x++) {
    int same = 0, edges = 0;
    for (int y = begin; y < end; y++) {
      int at = y*Columns+x;
      if (fabsf(a[at]-b[at]) > .25) continue;
      same++;
      if (y > 0 && fabsf(a[at-Columns]-b[at-Columns]) <= .25 && fabsf(a[at]-a[at-Columns]) > 5) edges++;
    }
    if (same*4 >= (end-begin)*3 && edges >= 2 && ++active >= 3) return YES;
  }
  return NO;
}

static BOOL ClearMatch(NSData *one, NSData *two, int top, int end, NSRange first, NSRange second, int dy) {
  const float *a = one.bytes, *b = two.bytes;
  int detail = 0, clear = 0;
  for (int y = top+MAX(0,-dy); y < end-MAX(0,dy); y++) {
    if (NSLocationInRange(y+dy,first) || NSLocationInRange(y,second)) continue;
    const float *row = b+y*Columns;
    if (Different(a+(y+dy)*Columns,row,.25,0)) return NO;
    if (y > top && Different(row,row-Columns,2,1)) detail++;
    clear++;
  }
  return clear >= MAX(12,(end-top)/12) && detail >= 8;
}

static NSArray *ClearMatches(NSData *one, NSData *two, int top, int end, NSRange first, NSRange second) {
  NSMutableArray *matches = [NSMutableArray array];
  int range = end-top-MAX(12,(end-top)/12);
  for (int dy = -range; dy <= range; dy++) {
    if (ClearMatch(one,two,top,end,first,second,dy)) {
      [matches addObject:@{@"dy":@(dy), @"error":@0}];
      if (matches.count == 128) break;
    }
  }
  return matches;
}

typedef struct { int low, high; float color; } FlatPatch;

static BOOL FlatRow(const float *row, FlatPatch flat) {
  int close = 0, span = flat.high-flat.low;
  for (int x = flat.low; x < flat.high; x++) close += fabsf(row[x]-flat.color) <= .25;
  return close*3 >= span*2 &&
         (fabsf(row[flat.low-2]-flat.color) > 2 || fabsf(row[flat.high+1]-flat.color) > 2);
}

typedef struct { int count, spread; } Detail;

static Detail PictureDetail(const float *rows, int start, int end, FlatPatch flat) {
  int changes = 0, first = end, last = start;
  for (int y = start; y < end; y++) {
    const float *row = rows+y*Columns;
    int edges = 0;
    for (int x = flat.low; x < flat.high; x++) {
      edges += x > flat.low && fabsf(row[x]-row[x-1]) > 4;
      if (y > start) edges += fabsf(row[x]-row[x-Columns]) > 4;
    }
    if (edges >= 3) { first = MIN(first,y); last = y; }
    changes += edges;
  }
  return (Detail){changes,MAX(0,last-first+1)};
}

static BOOL KnownPatch(NSData *learned, FlatPatch patch) {
  const FlatPatch *known = learned.bytes;
  for (NSUInteger i = 0; i < learned.length/sizeof(patch); i++) {
    if (known[i].low == patch.low && known[i].high == patch.high && fabsf(known[i].color-patch.color) <= .25) return YES;
  }
  return NO;
}

static void LearnFlatPatches(NSData *first, NSData *second, int top, int end, int dy, NSMutableData *learned) {
  const float *a = first.bytes, *b = second.bytes;
  int begin = top+MAX(0,dy), limit = end+MIN(0,dy);
  for (int y = begin; y < limit; y += 3) {
    const float *row = a+y*Columns;
    for (int x = 0; x < Columns;) {
      int low = x++;
      while (x < Columns && fabsf(row[x]-row[low]) <= .25) x++;
      if (low < 2 || x >= Columns-1 || x-low < Columns/3) continue;
      FlatPatch patch = {low,x,row[low]};
      if (learned.length >= 32*sizeof(patch)) return;
      if (KnownPatch(learned, patch)) continue;
      int firstRow = y, lastRow = y+1;
      while (firstRow > begin && FlatRow(a+(firstRow-1)*Columns,patch)) firstRow--;
      while (lastRow < limit && FlatRow(a+lastRow*Columns,patch)) lastRow++;
      if (lastRow-firstRow < MAX(16,(end-top)/10) || firstRow == begin || lastRow == limit) continue;
      for (int edge = firstRow; edge < lastRow; edge += lastRow-firstRow-1) {
        const float *boundary = a+edge*Columns;
        while (patch.low && fabsf(boundary[patch.low-1]-patch.color) <= .25) patch.low--;
        while (patch.high < Columns && fabsf(boundary[patch.high]-patch.color) <= .25) patch.high++;
      }
      if (patch.low < 2 || patch.high >= Columns-1 ||
          fabsf(a[(firstRow-1)*Columns+patch.low+1]-patch.color) <= 3 ||
          fabsf(a[(firstRow-1)*Columns+patch.high-2]-patch.color) <= 3 ||
          fabsf(a[lastRow*Columns+patch.low+1]-patch.color) <= 3 ||
          fabsf(a[lastRow*Columns+patch.high-2]-patch.color) <= 3) continue;
      int changed = 0;
      for (int r = firstRow; r < lastRow; r++) {
        const float *other = b+(r-dy)*Columns;
        int different = 0;
        for (int j = patch.low; j < patch.high; j++) different += fabsf(other[j]-patch.color) > 6;
        changed += different*2 >= patch.high-patch.low;
      }
      if (changed*2 < lastRow-firstRow) continue;
      Detail detail = PictureDetail(a,firstRow,lastRow,patch);
      int other = PictureDetail(b,firstRow-dy,lastRow-dy,patch).count;
      int height = lastRow-firstRow;
      if (other < 64 || other < 5*detail.count || detail.count*24 > height*(patch.high-patch.low) || detail.spread*3 > height) continue;
      if (!KnownPatch(learned, patch)) [learned appendBytes:&patch length:sizeof(patch)];
    }
  }
}

static BOOL ProvenShift(NSArray *pair) {
  NSDictionary *best = pair.firstObject;
  double distance = [best[@"error"] doubleValue];
  return best && distance <= .18 &&
         (pair.count == 1 || [pair[1][@"error"] doubleValue] > distance*1.15);
}

static void ChooseMovingPictures(NSArray<NSData *> *strips, NSArray *pairs, NSIndexSet *moving,
                                NSMutableArray<NSMutableIndexSet *> *masks, int top, int end) {
  int offsets[256] = {0}, bias = 256*8192;
  int *positions = offsets;
  NSMutableIndexSet *changed = [NSMutableIndexSet indexSet];
  NSUInteger start = 0;
  for (NSUInteger i = 0; i <= pairs.count; i++) {
    NSArray *pair = i < pairs.count ? pairs[i] : @[];
    if (!ProvenShift(pair)) {
      [changed enumerateRangesUsingBlock:^(NSRange band, BOOL *stop) {
        int first = (int)band.location-bias, last = first+(int)band.length;
        if (band.length < 12) return;
        NSUInteger winner = NSNotFound;
        NSUInteger best = 0;
        for (NSUInteger j = start; j <= i; j++) {
          if (j && [[pairs[j-1] firstObject][@"between"] boolValue]) continue;
          NSRange local = NSMakeRange(MAX(0,first-positions[j]),band.length);
          if (first < positions[j]+top || last > positions[j]+end || [masks[j] intersectsIndexesInRange:local]) continue;
          const float *a = strips[j].bytes;
          NSUInteger score = 0;
          for (NSUInteger k = start; k <= i; k++) {
            const float *b = strips[k].bytes;
            for (int y = MAX(first,positions[k]+top); y < MIN(last,positions[k]+end); y += 3) {
              if (![masks[k] containsIndex:y-positions[k]] &&
                  !Different(a+(y-positions[j])*Columns,b+(y-positions[k])*Columns,2,2)) score++;
            }
          }
          if (winner == NSNotFound || score >= best) { winner = j; best = score; }
        }
        if (winner == NSNotFound) return;
        const float *source = strips[winner].bytes;
        for (NSUInteger j = start; j <= i; j++) {
          if (j == winner) continue;
          const float *other = strips[j].bytes;
          int begin = MAX(first,positions[j]+top), finish = MIN(last,positions[j]+end);
          for (int y = begin; y < finish; y++) {
            if (Different(source+(y-positions[winner])*Columns,other+(y-positions[j])*Columns,2,2)) {
              [masks[j] addIndexesInRange:NSMakeRange(begin-positions[j],finish-begin)];
              break;
            }
          }
        }
      }];
      [changed removeAllIndexes];
      start = i+1;
      continue;
    }
    NSDictionary *best = pair.firstObject;
    int dy = [best[@"dy"] intValue];
    positions[i+1] = positions[i]+dy;
    if (![moving containsIndex:i]) continue;
    const float *a = strips[i].bytes, *b = strips[i+1].bytes;
    int first = -1, last = -1;
    for (int y = top+MAX(0,-dy); y < end-MAX(0,dy); y++) {
      if (!Different(a+(y+dy)*Columns,b+y*Columns,3,Columns/8)) continue;
      if (last >= 0 && y-last > 8) {
        [changed addIndexesInRange:NSMakeRange(bias+positions[i+1]+first,last-first+1)];
        first = -1;
      }
      if (first < 0) first = y;
      last = y;
    }
    if (last >= 0) [changed addIndexesInRange:NSMakeRange(bias+positions[i+1]+first,last-first+1)];
  }
}

static NSArray *CoveredRows(NSArray<NSData *> *strips, NSArray *pairs, NSRange *patches, int top, int end) {
  NSMutableData *learned = [NSMutableData data];
  NSMutableIndexSet *moving = [NSMutableIndexSet indexSet];
  for (NSUInteger i = 0; i < pairs.count; i++) {
    NSArray *pair = pairs[i];
    NSDictionary *best = pair.firstObject;
    double distance = [best[@"error"] doubleValue];
    if (!ProvenShift(pair) || patches[i].length || patches[i+1].length || [best[@"between"] boolValue] ||
        (i && [[pairs[i-1] firstObject][@"between"] boolValue]) ||
        (!distance && ![best[@"masked"] boolValue])) continue;
    [moving addIndex:i];
    int dy = [best[@"dy"] intValue];
    LearnFlatPatches(strips[i],strips[i+1],top,end,dy,learned);
    LearnFlatPatches(strips[i+1],strips[i],top,end,-dy,learned);
  }
  NSMutableArray *covered = [NSMutableArray arrayWithCapacity:strips.count];
  const FlatPatch *flat = learned.bytes;
  NSMutableArray *masks = [NSMutableArray arrayWithCapacity:strips.count];
  for (NSUInteger i = 0; i < strips.count; i++) {
    NSMutableIndexSet *rows = [NSMutableIndexSet indexSetWithIndexesInRange:patches[i]];
    const float *strip = strips[i].bytes;
    for (NSUInteger n = 0; n < learned.length/sizeof(*flat); n++) {
      int begin = -1, last = -1, spacing = MAX(4,(end-top)/70);
      for (int y = top; y <= end; y++) {
        BOOL matches = y < end && FlatRow(strip+y*Columns,flat[n]);
        if (begin >= 0 && (y == end || (matches && y-last > spacing))) {
          if (last-begin+1 >= 12 || (last-begin+1 >= 4 && (begin == top || last == end-1)))
            [rows addIndexesInRange:NSMakeRange(begin,last-begin+1)];
          begin = -1;
        }
        if (matches) {
          if (begin < 0) begin = y;
          last = y;
        }
      }
    }
    [masks addObject:rows];
  }
  if (moving.count) ChooseMovingPictures(strips,pairs,moving,masks,top,end);
  for (NSIndexSet *rows in masks) {
    NSMutableArray *bands = [NSMutableArray array];
    [rows enumerateRangesUsingBlock:^(NSRange band, BOOL *stop) {
      [bands addObject:@(band.location)];
      [bands addObject:@(NSMaxRange(band))];
    }];
    [covered addObject:bands];
  }
  return covered;
}

static BOOL OnlyBlankOutside(NSData *one, NSData *two, NSData *three, int top, int end, int dy) {
  const float *a = one.bytes, *b = two.bytes, *c = three.bytes;
  int extra = dy > 0 ? end-dy : top;
  const float *flat = b + extra*Columns;
  for (int x = 1; x < Columns; x++) if (fabsf(flat[x]-flat[0]) > .25) return NO;
  for (int y = top; y < end; y++) {
    const float *row = b+y*Columns;
    if (Different(a+y*Columns, c+y*Columns, .25, 0)) return NO;
    if (y+dy < top || y+dy >= end) {
      if (Different(row, flat, .25, 0)) return NO;
    } else if (Different(row, a+(y+dy)*Columns, .25, 0)) return NO;
  }
  return YES;
}

static BOOL FixedSideStrip(NSArray<NSData *> *strips, int top, int end, int x) {
  const float *reference = strips.firstObject.bytes;
  int detail = 0;
  for (int y = top+1; y < end; y++) {
    int at = y*Columns+x;
    for (int i = 0; i < Columns/8; i++)
      detail += fabsf(reference[at+i]-reference[at+i-Columns]) > 2;
    for (NSData *strip in strips) {
      const float *row = (const float *)strip.bytes+at;
      for (int i = 0; i < Columns/8; i++) if (fabsf(row[i]-reference[at+i]) > .25) return NO;
    }
  }
  return detail >= 12;
}

typedef struct {
  const float *value;
  int y;
  int frame;
} MeasuredRow;

static NSDictionary *SharedRows(NSData *one, NSData *two, int top, int rows, int first, int columns, int shift) {
  if (columns < 1 || rows <= 0 || abs(shift) >= rows) return @{};
  const float *a = (const float *)one.bytes + top*Columns + first;
  const float *b = (const float *)two.bytes + top*Columns + first;
  NSMutableData *memory = [NSMutableData dataWithLength:2*rows*(sizeof(MeasuredRow)+sizeof(int))];
  MeasuredRow *table = memory.mutableBytes;
  int *votes = (int *)(table+2*rows) + rows;
  for (int y = 0; y < rows; y++) {
    table[y] = (MeasuredRow){a+y*Columns, y, 0};
    table[y+rows] = (MeasuredRow){b+y*Columns, y, 1};
  }
  size_t bytes = columns*sizeof(float);
  qsort_b(table, 2*rows, sizeof *table, ^int(const void *l, const void *r) {
    return memcmp(((const MeasuredRow *)l)->value, ((const MeasuredRow *)r)->value, bytes);
  });
  int unique = 0;
  for (int i = 0, j; i < 2*rows; i = j) {
    for (j = i+1; j < 2*rows && !memcmp(table[i].value,table[j].value,bytes); j++) {}
    if (j == i+1 && !table[i].frame && table[i].y >= shift && table[i].y < rows+shift) unique++;
    if (j != i+2 || table[i].frame == table[i+1].frame) continue;
    int dy = table[i].frame ? table[i+1].y-table[i].y : table[i].y-table[i+1].y;
    votes[dy]++;
  }
  int exact = 0, evidence = 0, runner = 0;
  for (int dy = 1-rows; dy < rows; dy++) {
    if (!votes[dy]) continue;
    int n = rows-abs(dy), left = MAX(0,dy), right = MAX(0,-dy), y = 0;
    while (y < n && !memcmp(a+(left+y)*Columns,b+(right+y)*Columns,bytes)) y++;
    if (y != n) continue;
    if (votes[dy] > evidence) { runner = evidence; evidence = votes[dy]; exact = dy; }
    else runner = MAX(runner,votes[dy]);
  }
  int start = rows, end = -1, left = columns, right = -1, changes = 0;
  int overlap = rows-abs(shift);
  for (int y = 0; y < overlap; y++) {
    const float *u = a+(y+MAX(0,shift))*Columns, *v = b+(y+MAX(0,-shift))*Columns;
    if (!memcmp(u,v,bytes)) continue;
    for (int x = 0; x < columns; x++) {
      if (fabsf(u[x]-v[x]) <= 2) continue;
      left = MIN(left,x);
      right = MAX(right,x);
      start = MIN(start,y);
      if (end != y) changes++;
      end = y;
    }
  }
  return @{@"shift":@(exact), @"distinct":@(evidence), @"runner":@(runner), @"columns":@(MAX(0,right-left+1)),
           @"unique":@(unique), @"agreed":@(votes[shift]), @"changed":@(changes), @"span":@(MAX(0,end-start+1))};
}

static BOOL SameOverlap(NSArray *files, NSUInteger index, Frame first, int top, int bottom, int left, int right, int shift, ShatterError error) {
  int w = first.w, h = first.h, rows = h-top-bottom-abs(shift);
  if (rows <= 0 || w <= left+right) return NO;
  CGContextRef before = index ? ReadFrame(files[index],w,h,error) : NULL;
  if (index && !before) return NO;
  CGContextRef after = ReadFrame(files[index+1],w,h,error);
  BOOL same = NO;
  if (after) {
    const uint32_t *a = before ? CGBitmapContextGetData(before) : first.pixels;
    const uint32_t *b = CGBitmapContextGetData(after);
    a += (top + MAX(0,shift))*w + left;
    b += (top + MAX(0,-shift))*w + left;
    int y = 0;
    while (y < rows && !memcmp(a+y*w,b+y*w,(w-left-right)*sizeof(uint32_t))) y++;
    same = y == rows;
    CGContextRelease(after);
  }
  if (before) CGContextRelease(before);
  return same;
}

static NSDictionary *Measure(NSDictionary *input, NSArray *files, int ignored, ShatterError error) {
  NSMutableArray<NSMutableData *> *strips = [NSMutableArray array];
  int w = 0, h = 0, top = 0, bottom = 0, right = 0, leading = 0, trailing = 0;
  NSData *reference = nil;
  NSMutableData *checks = nil;
  NSMutableArray<NSData *> *margins = [NSMutableArray array];
  for (NSString *path in files) @autoreleasepool {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The scroll join was canceled.");
    CGContextRef context = ReadFrame(path, w, h, error);
    if (!context) return nil;
    if (!w) {
      w = (int)CGBitmapContextGetWidth(context);
      h = (int)CGBitmapContextGetHeight(context);
      if ((uint64_t)files.count * h * h > 500000000 || (uint64_t)files.count * w * h > 536870912) {
        CGContextRelease(context);
        return ShatterFail(error, @"refused", @"Use fewer frames or a smaller scroll area.");
      }
      leading = trailing = w / 2;
      checks = [NSMutableData dataWithLength:files.count*h*sizeof(uint32_t)];
      reference = [NSData dataWithBytes:CGBitmapContextGetData(context) length:w*h*sizeof(uint32_t)];
    }
    Frame current = {w, h, CGBitmapContextGetData(context)};
    NSMutableData *strip = Signature(current, (uint32_t *)checks.mutableBytes + strips.count*h);
    NSData *margin = Margin(current);
    if (strips.count) {
      NSData *firstMargin = margins.firstObject;
      if ([margin isEqualToData:firstMargin]) margin = firstMargin;
      leading = SameSide(current, reference.bytes, leading, ignored, NO, 0);
      int bar = ScrollBar(firstMargin, margin, h, 0, ignored, 0, NSMakeRange(0,0), NSMakeRange(0,0));
      trailing = SameSide(current, reference.bytes, trailing, ignored, YES, bar);
    }
    [margins addObject:margin];
    [strips addObject:strip];
    CGContextRelease(context);
  }
  top = FixedEdge(strips, h, NO);
  NSArray *later = strips.count >= 4 ? [strips subarrayWithRange:NSMakeRange(1, strips.count-1)] : nil;
  int laterTop = top && later ? FixedEdge(later, h, NO) : 0;
  BOOL changingTop = laterTop > top;
  if (changingTop) top = laterTop;
  bottom = MAX(ignored, FixedEdge(strips, h, YES));
  if (ignored && h - top - bottom < 32) return ShatterFail(error, @"usage", @"Leave at least 32 rows after ignoring the bottom edge.");
  Frame first = {w, h, reference.bytes};
  leading = Sidebar(first, leading, top, bottom, NO);
  trailing = Sidebar(first, trailing, top, bottom, YES);
  BOOL changingSidebar = changingTop &&
      ((!leading && FixedSideStrip(later, top, h-bottom, 0)) ||
       (!trailing && FixedSideStrip(later, top, h-bottom, Columns-Columns/8)));
  if (changingSidebar) {
    CGContextRef stable = ReadFrame(files[1], w, h, error);
    if (!stable) return nil;
    Frame sample = {w, h, CGBitmapContextGetData(stable)};
    int left = w/2, rightEdge = w/2;
    for (NSUInteger i = 2; i < files.count; i++) @autoreleasepool {
      if (ShatterFilmClientGone(input)) {
        CGContextRelease(stable);
        return ShatterFail(error, @"refused", @"The scroll join was canceled.");
      }
      CGContextRef view = ReadFrame(files[i], w, h, error);
      if (!view) { CGContextRelease(stable); return nil; }
      Frame frame = {w, h, CGBitmapContextGetData(view)};
      left = SameSide(frame, sample.pixels, left, ignored, NO, 0);
      rightEdge = SameSide(frame, sample.pixels, rightEdge, ignored, YES, 0);
      CGContextRelease(view);
    }
    int expanded = 0;
    for (int y = top+1; y < h/3; y++) {
      const float *row = (const float *)strips.firstObject.bytes + y*Columns;
      if (Different(row, row-Columns, 4, Columns/2)) expanded = y;
      else if (expanded) break;
    }
    for (int side = 0; side < 2 && expanded > top; side++) {
      int width = Sidebar(sample, side ? rightEdge : left, top, bottom, side);
      int x = side ? w-width : 0;
      for (int y = expanded; y < h-bottom && width; y++) {
        if (memcmp(first.pixels+y*w+x, sample.pixels+(y-expanded+top)*w+x, width*sizeof(uint32_t))) width = 0;
      }
      if (width) {
        if (side) trailing = width;
        else leading = width;
      }
    }
    CGContextRelease(stable);
    changingSidebar = (!leading && FixedSideStrip(later, top, h-bottom, 0)) ||
                      (!trailing && FixedSideStrip(later, top, h-bottom, Columns-Columns/8));
  }
  int inset = h >= 96 ? 3 : 0;
  int rows = h - top - bottom - 1 - inset*2;
  NSMutableArray<NSArray<NSDictionary *> *> *pairs = [NSMutableArray array];
  NSData *earlier = nil, *previous = nil;
  for (NSMutableData *strip in strips) @autoreleasepool {
    NSData *current = Gradients(strip, top + inset, rows, w, leading, trailing);
    if (previous) {
      if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The scroll join was canceled.");
      NSArray *matches = Matches(previous, current, rows, strips[pairs.count], strip, top + inset);
      if (!matches.count || [matches[0][@"error"] doubleValue] > .005) {
        NSArray *steady = UnchangedRows(strips[pairs.count], strip, top+inset, rows);
        if (steady) matches = steady;
      }
      NSUInteger i = pairs.count;
      BOOL repeated = !matches.count && i >= 2 && pairs.lastObject.count && [pairs.lastObject.firstObject[@"error"] doubleValue] == 0 &&
                      [strips[i] isEqual:strips[i-2]];
      if (earlier && !matches.count && (!pairs.lastObject.count || repeated)) {
        NSArray *outer = Matches(earlier, current, rows, strips[i-1], strip, top+inset);
        if (ProvenShift(outer) && [outer[0][@"error"] doubleValue] == 0) {
          if (repeated) {
            if (CheckIntermediate(files, i-1, w, h, top, bottom, leading, trailing, 0, nil, error)) {
              pairs[i-1] = @[@{@"dy":@0, @"error":@0, @"between":@YES}];
              matches = outer;
            }
          } else {
            int step = [outer[0][@"dy"] intValue];
            NSDictionary *middle = BetweenFrames(earlier, previous, current, rows, step);
            if (!middle && step) middle = @{@"dy":@(step/2), @"error":@0, @"between":@YES, @"crossfade":@YES};
            if (middle && CheckIntermediate(files, i, w, h, top, bottom, leading, trailing, step, middle, error)) {
              pairs[i-1] = @[middle];
              matches = @[@{@"dy": @(step - [middle[@"dy"] intValue]), @"error": @0}];
            }
          }
        }
      }
      [pairs addObject:matches];
    }
    earlier = previous;
    previous = current;
  }
  int direction = 0;
  for (NSArray *pair in pairs) {
    int dy = [pair.firstObject[@"dy"] intValue];
    if ([pair.firstObject[@"error"] doubleValue] <= .005) direction += (dy > 0) - (dy < 0);
  }
  NSRange patches[256] = {0};
  for (NSUInteger i = 0; i < pairs.count; i++) @autoreleasepool {
    NSArray *pair = pairs[i];
    NSDictionary *best = pair.firstObject;
    int dy = [best[@"dy"] intValue];
    double distance = [best[@"error"] doubleValue];
    if (!dy || !ProvenShift(pair)) continue;
    if (((direction >= 2 && dy < 0) || (direction <= -2 && dy > 0)) && distance > .005) {
      pairs[i] = @[];
      continue;
    }
    NSDictionary *next = i+1 < pairs.count ? pairs[i+1].firstObject : nil;
    if (![best[@"between"] boolValue] && [next[@"dy"] intValue] == -dy && [next[@"error"] doubleValue] == 0 &&
        distance == 0 && ![best[@"masked"] boolValue] && OnlyBlankOutside(strips[i], strips[i+1], strips[i+2], top, h-bottom, dy) &&
        CheckIntermediate(files, i+1, w, h, top, bottom, leading, trailing, dy, nil, error)) {
      pairs[i] = @[@{@"dy":@(dy), @"error":@0, @"between":@YES}];
      continue;
    }
    NSUInteger first = i;
    if (i && [pairs[i-1].firstObject[@"between"] boolValue]) { first--; dy += [pairs[first][0][@"dy"] intValue]; }
    if (!dy || [best[@"between"] boolValue]) continue;
    if (!distance && ![best[@"masked"] boolValue]) continue;
    NSRange patch = PinnedPatch(strips[first], strips[i+1], top, h-bottom, dy, inset);
    if (!patch.length) continue;
    NSRange prior = patches[first];
    if (prior.length && !NSIntersectionRange(prior,patch).length) {
      if (SamePatch(strips[first],strips[i+1],prior)) patch = prior;
      else if ((int)patch.location+dy == prior.location && patch.length == prior.length) continue;
    }
    patches[first] = prior.length ? NSUnionRange(prior, patch) : patch;
    patches[i+1] = patch;
  }
  for (NSUInteger i = 0; i < files.count; i++) {
    NSRange band = patches[i];
    for (NSUInteger j = 0; j < files.count; j++) {
      NSRange other = patches[j];
      if (!other.length) continue;
      if ((!band.length || NSIntersectionRange(band,other).length) && SamePatch(strips[j],strips[i],other))
        band = band.length ? NSUnionRange(band,other) : other;
    }
    patches[i] = band;
  }
  for (NSUInteger i = 0; i < pairs.count; i++) {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The scroll join was canceled.");
    NSArray *pair = pairs[i];
    if ((patches[i].length || patches[i+1].length) && (pair.count != 1 || [pair[0][@"error"] doubleValue] != 0)) {
      NSArray *clear = ClearMatches(strips[i],strips[i+1],top+inset,h-bottom-inset,patches[i],patches[i+1]);
      if (clear.count) pairs[i] = pair = clear;
    }
    NSDictionary *best = pair.firstObject;
    if (!ProvenShift(pair) || [best[@"between"] boolValue]) continue;
    int dy = [best[@"dy"] intValue];
    NSUInteger prior = i;
    if (i && [pairs[i-1].firstObject[@"between"] boolValue]) { prior--; dy += [pairs[prior][0][@"dy"] intValue]; }
    if (dy) {
      int bar = ScrollBar(margins[prior],margins[i+1],h,top,bottom,dy,patches[prior],patches[i+1]);
      right = MAX(right,bar);
    }
  }
  NSArray *covered = CoveredRows(strips,pairs,patches,top,h-bottom);
  if (changingSidebar) pairs[0] = @[];
  for (NSUInteger i = 0; i < pairs.count; i++) {
    if (ProvenShift(pairs[i]) || (changingSidebar && !i)) continue;
    NSArray *a = covered[i], *b = covered[i+1];
    if (a.count <= 2 && b.count <= 2 && (a.count || b.count)) {
      NSRange first = a.count ? NSMakeRange([a[0] integerValue],[a[1] integerValue]-[a[0] integerValue]) : NSMakeRange(0,0);
      NSRange second = b.count ? NSMakeRange([b[0] integerValue],[b[1] integerValue]-[b[0] integerValue]) : NSMakeRange(0,0);
      NSArray *clear = ClearMatches(strips[i],strips[i+1],top+inset,h-bottom-inset,first,second);
      if (clear.count) pairs[i] = clear;
    }
  }
  NSMutableArray *details = [NSMutableArray array];
  NSMutableArray *different = [NSMutableArray array];
  for (NSUInteger i = 0; i < pairs.count; i++) @autoreleasepool {
    NSDictionary *best = pairs[i].firstObject;
    if ((changingSidebar && !i) || [covered[i] count] ||
        [covered[i+1] count] || [best[@"between"] boolValue] || [best[@"masked"] boolValue]) continue;
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The scroll join was canceled.");
    if (best && ![best[@"error"] doubleValue]) {
      if (i && [pairs[i-1].firstObject[@"between"] boolValue]) continue;
      int dy = [best[@"dy"] intValue], overlap = h-top-bottom-2*inset-abs(dy);
      const uint32_t *a = (const uint32_t *)checks.bytes + i*h + top + inset, *b = a+h;
      if (overlap <= 0 || !memcmp(a+MAX(0,dy),b+MAX(0,-dy),overlap*sizeof(uint32_t))) continue;
      if ((leading || trailing || right) && SameOverlap(files,i,first,top+inset,bottom+inset,leading,MAX(right,trailing),dy,error)) continue;
      if (*error) return nil;
      [different addObject:@(i)];
      continue;
    }
    int bar = ScrollBar(margins[i],margins[i+1],h,top,bottom,0,patches[i],patches[i+1]);
    int left = (leading*Columns+w-1)/w, stop = (w-MAX(MAX(right,bar),trailing))*Columns/w;
    NSDictionary *rows = SharedRows(strips[i],strips[i+1],top,h-top-bottom,left,stop-left,[best[@"dy"] intValue]);
    if (!rows.count) continue;
    int shift = [rows[@"shift"] intValue];
    BOOL same = NO;
    if (shift) {
      bar = ScrollBar(margins[i],margins[i+1],h,top,bottom,shift,patches[i],patches[i+1]);
      same = SameOverlap(files,i,first,top,bottom,leading,MAX(bar,trailing),shift,error);
      if (*error) return nil;
    }
    [details addObject:@{@"index":@(i), @"bar":@(bar), @"rows":rows, @"same":@(same)}];
  }
  leading = FixedWidth(first, top, bottom, 0, leading, pairs);
  trailing = FixedWidth(first, top, bottom, w-trailing, MAX(0, trailing-right), pairs);
  return @{@"w": @(w), @"h": @(h), @"top": @(top), @"bottom": @(bottom), @"right": @(right), @"ignored": @(ignored),
           @"left_sidebar": @(leading), @"right_sidebar": @(trailing), @"pairs": pairs, @"covered":covered, @"details":details,
           @"different":different};
}

static void DrawGap(CGContextRef canvas, int y, int width, int total, NSString *label) {
  CGFloat middle = total-y-18;
  CGContextSetRGBFillColor(canvas, .09, .09, .09, 1);
  CGContextFillRect(canvas, CGRectMake(0,total-y-36,width,36));
  CTFontRef font = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, 13, NULL);
  CGColorRef ink = CGColorCreateGenericRGB(1, .79, .4, 1);
  NSDictionary *attrs = @{(__bridge NSString *)kCTFontAttributeName:(__bridge id)font,
                          (__bridge NSString *)kCTForegroundColorAttributeName:(__bridge id)ink};
  for (NSString *text in @[label, @"Gap"]) {
    NSAttributedString *string = [[NSAttributedString alloc] initWithString:text attributes:attrs];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)string);
    CGFloat size = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
    if (size <= width-4) {
      CGContextSetTextPosition(canvas, floor((width-size)/2), middle-5);
      CTLineDraw(line, canvas);
      CFRelease(line);
      break;
    }
    CFRelease(line);
  }
  CGColorRelease(ink);
  CFRelease(font);
}

static BOOL ApplyCovers(CGContextRef canvas, NSArray *files, NSDictionary *input, int w, int h, ShatterError error) {
  NSInteger width = CGBitmapContextGetWidth(canvas), height = CGBitmapContextGetHeight(canvas);
  uint32_t *output = CGBitmapContextGetData(canvas);
  CGContextRef source = NULL;
  NSInteger last = -1;
  CGContextSetShouldAntialias(canvas, false);
  for (NSDictionary *cover in input[@"covers"]) {
    NSInteger index = [cover[@"frame"] integerValue], offset = [cover[@"offset"] integerValue];
    CGRect box = ShatterRect(cover[@"box"]);
    if (index < 0 || index >= (NSInteger)files.count || offset < 0 || offset > height ||
        !CGRectContainsRect(CGRectMake(0, 0, width, MIN(h, height-offset)), box)) {
      CGContextRelease(source);
      *error = ShatterRefusal(@"refused", @"A cover would fall outside the joined picture.");
      return NO;
    }
    NSString *color = cover[@"color"];
    if (color.length) {
      CGContextSetFillColorWithColor(canvas, ShatterColor(color).CGColor);
      CGContextFillRect(canvas, CGRectMake(box.origin.x, height-offset-CGRectGetMaxY(box), box.size.width, box.size.height));
      continue;
    }
    if (index != last) {
      CGContextRelease(source);
      source = ReadFrame(files[index], w, h, error);
      if (!source) return NO;
      last = index;
    }
    const uint32_t *pixels = CGBitmapContextGetData(source);
    NSInteger x = box.origin.x;
    for (NSInteger y = box.origin.y; y < CGRectGetMaxY(box); y++)
      memcpy(output+(y+offset)*width+x, pixels+y*w+x, (size_t)box.size.width*sizeof(uint32_t));
  }
  CGContextRelease(source);
  return YES;
}

static NSDictionary *Join(NSDictionary *input, ShatterError error) {
  NSArray *files = input[@"files"], *offsets = input[@"offsets"];
  NSString *out = input[@"out"];
  NSInteger w = [input[@"w"] integerValue], h = [input[@"h"] integerValue];
  NSInteger top = [input[@"top"] integerValue], bottom = [input[@"bottom"] integerValue], right = [input[@"right"] integerValue];
  NSInteger ignored = [input[@"ignored"] integerValue];
  NSInteger leading = [input[@"left_sidebar"] integerValue], trailing = [input[@"right_sidebar"] integerValue];
  if (![offsets isKindOfClass:NSArray.class] || offsets.count != files.count || !out.isAbsolutePath ||
      w < 32 || w > 16384 || h < 32 || h > 8192 || top < 0 || bottom < 0 || top >= h || bottom >= h ||
      top + bottom >= h || ignored < 0 || ignored > bottom || right < 0 || right >= w ||
      leading < 0 || trailing < 0 || leading > w/2 || trailing > w/2 || leading + trailing >= w - right) {
    return ShatterFail(error, @"usage", @"Give the measured dimensions, offsets and a PNG destination.");
  }
  NSInteger height = h - top - bottom, width = w - right;
  if ([offsets.firstObject integerValue] != 0) return ShatterFail(error, @"usage", @"Start the offsets at zero.");
  NSArray *states = input[@"frame_states"];
  if (states && (![states isKindOfClass:NSArray.class] || states.count != files.count))
    return ShatterFail(error, @"usage", @"Give one state per scroll frame.");
  NSArray *bands = input[@"covered"];
  NSArray *parts = input[@"stretches"] ?: @[@{@"start":@0, @"count":@(files.count)}];
  if ((bands && (![bands isKindOfClass:NSArray.class] || bands.count != files.count)) ||
      ![parts isKindOfClass:NSArray.class] || !parts.count || parts.count > 768)
    return ShatterFail(error, @"usage", @"Give the measured stretches of the page.");
  BOOL gaps = [input[@"partial"] isEqual:@"gaps"];
  NSInteger total = 36*(parts.count-1);
  typedef struct { NSInteger start, stop, low, high, begin, end; } Stretch;
  NSMutableData *storage = [NSMutableData dataWithLength:parts.count*sizeof(Stretch)];
  Stretch *spans = storage.mutableBytes;
  for (NSUInteger n = 0; n < parts.count; n++) {
    NSDictionary *part = parts[n];
    NSInteger start = [part[@"start"] integerValue], count = [part[@"count"] integerValue];
    if (start < 0 || start >= (NSInteger)files.count || count < 1 || count > (NSInteger)files.count-start)
      return ShatterFail(error, @"usage", @"Choose consecutive frames from the page.");
    NSInteger low = 0, high = 0;
    for (NSInteger i = start; i < start+count; i++) {
      if ([states[i] isEqual:@"skipped"]) continue;
      NSInteger y = [offsets[i] integerValue];
      if (y < -131072 || y > 131072 || y > high+height || y < low-height)
        return ShatterFail(error, @"refused", @"Choose a shorter series of overlapping pictures.");
      low = MIN(low, y);
      high = MAX(high, y);
    }
    NSInteger begin = [part[@"begin"] integerValue], end = part[@"end"] ? [part[@"end"] integerValue] : high-low+h-ignored;
    if (begin < 0 || end <= begin || end > high-low+h-ignored)
      return ShatterFail(error, @"usage", @"Choose rows within the joined picture.");
    spans[n] = (Stretch){start,start+count,low,high,begin,end};
    if (gaps && [part[@"gap_above"] integerValue] > 0) total += 36;
    if (gaps && [part[@"gap_below"] integerValue] > 0) total += 36;
    total += end-begin;
  }
  if (total > 131072 || width * total > 134217728 || (uint64_t)files.count * w * h > 536870912)
    return ShatterFail(error, @"refused", @"Choose a smaller area or a shorter page.");
  CGContextRef canvas = Bitmap((int)width, (int)total);
  if (!canvas) return ShatterFail(error, @"failed", @"Could not allocate the scroll picture.");
  NSInteger base = 0;
  for (NSUInteger n = 0; n < parts.count; n++) {
    Stretch span = spans[n];
    if (n) {
      NSString *label = span.start == spans[n-1].start ?
        [NSString stringWithFormat:@"Covered rows %ld–%ld",spans[n-1].end+1,span.begin] :
        [NSString stringWithFormat:@"Gap between frames %@ and %@",parts[n-1][@"last"],parts[n][@"first"]];
      DrawGap(canvas, (int)base, (int)width, (int)total, label);
      base += 36;
    }
    if (gaps && [parts[n][@"gap_above"] integerValue] > 0) {
      DrawGap(canvas, (int)base, (int)width, (int)total, [NSString stringWithFormat:@"Covered rows 1–%ld",span.begin]);
      base += 36;
    }
    uint32_t *output = (uint32_t *)CGBitmapContextGetData(canvas) + base*width;
    NSInteger begin = span.begin, end = span.end, low = span.low, high = span.high;
    for (NSInteger i = span.start; i < span.stop; i++) @autoreleasepool {
      if (ShatterFilmClientGone(input)) {
        CGContextRelease(canvas);
        return ShatterFail(error, @"refused", @"The scroll join was canceled.");
      }
      if ([states[i] isEqual:@"skipped"]) continue;
      NSInteger y = [offsets[i] integerValue];
      if ((y-low >= end || y-low+h <= begin) && !(y == low && (leading || trailing))) continue;
      CGContextRef context = ReadFrame(files[i], (int)w, (int)h, error);
      if (!context) { CGContextRelease(canvas); return nil; }
      const uint32_t *pixels = CGBitmapContextGetData(context);
      if (y == low) {
        Frame source = {(int)w, (int)h, pixels};
        int bodyRows = (int)(height + high - low);
        DrawSidebar(source, top, height, output, width, bodyRows, 0, leading, begin, end);
        DrawSidebar(source, top, height, output, width, bodyRows, width-trailing, trailing, begin, end);
        for (NSInteger r = begin; r < MIN(top,end); r++)
          memcpy(output + (r-begin) * width, pixels + r * w, width * sizeof(uint32_t));
      }
      if (y == high) {
        for (NSInteger r = h-bottom; r < h-ignored; r++) {
          NSInteger at = r+high-low;
          if (at >= begin && at < end) memcpy(output+(at-begin)*width, pixels+r*w, width*sizeof(uint32_t));
        }
      }
      NSArray *band = bands[i];
      NSUInteger masked = 0;
      for (NSInteger r = MAX(top,begin-y+low); r < MIN(h-bottom,end-y+low); r++) {
        while (masked+1 < band.count && r >= [band[masked+1] integerValue]) masked += 2;
        if (masked+1 < band.count && r >= [band[masked] integerValue]) continue;
        memcpy(output+(r+y-low-begin)*width+leading, pixels+r*w+leading, (width-leading-trailing)*sizeof(uint32_t));
      }
      CGContextRelease(context);
    }
    base += end-begin;
    if (gaps && [parts[n][@"gap_below"] integerValue] > 0) {
      DrawGap(canvas, (int)base, (int)width, (int)total, [NSString stringWithFormat:@"Covered rows %ld–%ld",end+1,high-low+h-ignored]);
      base += 36;
    }
  }
  if (input[@"covers"] && !ApplyCovers(canvas, files, input, (int)w, (int)h, error)) {
    CGContextRelease(canvas);
    return nil;
  }
  CGImageRef image = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  NSData *data = ShatterEncodeImage(image, UTTypePNG, nil);
  CGImageRelease(image);
  if (!data) return ShatterFail(error, @"failed", @"Could not encode the joined picture.");
  if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"The scroll join was canceled.");
  if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
  return @{@"w": @(width), @"h": @(total), @"changed": @YES};
}

enum { PreviewWidth = 306, PreviewHeight = 380, PreviewHeader = 54, PreviewFooter = 48, RepairWidth = 476, RepairHeight = 472 };

static NSRect RepairViewport(BOOL align) { return NSMakeRect(12,55,RepairWidth-24,align ? 291 : 359); }

static NSRect PreviewViewport(BOOL done) {
  return NSMakeRect(12, PreviewHeader, PreviewWidth-24, PreviewHeight-PreviewHeader-(done ? 12 : PreviewFooter));
}

static NSImage *ScrollThumbnail(NSString *path, int limit) {
  if (!ShatterPath(path) || !path.isAbsolutePath) return nil;
  NSError *cause = nil;
  CGImageSourceRef source = ShatterOpenPicture(path, NULL, &cause);
  if (!source) return nil;
  NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(limit)};
  CGImageRef thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
  CFRelease(source);
  if (!thumbnail) return nil;
  NSImage *image = [[NSImage alloc] initWithCGImage:thumbnail size:NSZeroSize];
  CGImageRelease(thumbnail);
  return image;
}

static NSColor *FrameColor(NSString *state) {
  if ([state isEqual:@"joined"]) return [NSColor colorWithSRGBRed:.2 green:.95 blue:.51 alpha:1];
  if ([state isEqual:@"guessed"]) return [NSColor colorWithSRGBRed:1 green:.77 blue:.35 alpha:1];
  if ([state isEqual:@"failed"] || [state isEqual:@"gap"]) return [NSColor colorWithSRGBRed:1 green:.58 blue:.54 alpha:1];
  return [NSColor colorWithWhite:.68 alpha:1];
}

@interface ShatterScrollPreview : NSView <NSTextFieldDelegate>
@property(copy) NSDictionary *model;
@property NSDictionary<NSString *, NSImage *> *pictures;
@property NSArray<NSNumber *> *positions;
@property NSArray<NSNumber *> *markers;
@property CGFloat imageHeight;
@property CGFloat pictureWidth;
@property CGFloat pan;
@property CGFloat maxPan;
@property CGFloat dragY;
@property BOOL follow;
@property NSTextField *stepField;
@property BOOL invalidStep;
@property NSMutableArray<NSNumber *> *steps;
@property NSDictionary<NSString *, NSImage *> *detail;
@property NSUInteger pair;
@property NSInteger dragStep;
@property CGFloat anchor;
@property BOOL dragging;
@property NSArray<NSButton *> *buttons;
- (void)update:(NSDictionary *)input;
- (NSDictionary *)status;
- (BOOL)panBy:(CGFloat)points dry:(BOOL)dry;
@end

@implementation ShatterScrollPreview
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (instancetype)initWithFrame:(NSRect)frame {
  self = [super initWithFrame:frame];
  if (self) {
    self.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.follow = YES;
    self.accessibilityLabel = @"Scroll preview";
    NSMutableArray *buttons = [NSMutableArray array];
    NSArray *titles = @[@"Stop", @"Retry", @"Discard", @"Save longest", @"Save with gaps", @"Save separately",
                        @"‹", @"›", @"↑", @"↓", @"Back"];
    NSArray *keys = @[@"stop", @"retry", @"discard", @"longest", @"gaps", @"separate", @"left", @"right", @"up", @"down", @"back"];
    NSArray *names = @[@"Previous guess (←)", @"Next guess (→)", @"Move up one pixel (↑)", @"Move down one pixel (↓)"];
    NSRect frames[] = {NSMakeRect(218,344,76,24), NSMakeRect(366,372,96,26), NSMakeRect(382,14,80,26),
                       NSMakeRect(12,431,140,28), NSMakeRect(164,431,148,28), NSMakeRect(324,431,140,28),
                       NSMakeRect(12,372,32,26), NSMakeRect(110,372,32,26), NSMakeRect(152,372,32,26), NSMakeRect(257,372,32,26), NSMakeRect(296,372,66,26)};
    for (NSUInteger index = 0; index < titles.count; index++) {
      NSButton *button = [NSButton buttonWithTitle:titles[index] target:self action:@selector(press:)];
      button.frame = frames[index];
      button.identifier = keys[index];
      button.accessibilityIdentifier = keys[index];
      button.bezelStyle = NSBezelStyleRounded;
      button.hidden = YES;
      if (index >= 6 && index <= 9) {
        button.accessibilityLabel = names[index-6];
        button.toolTip = names[index-6];
        button.font = [NSFont systemFontOfSize:16 weight:NSFontWeightMedium];
      }
      [self addSubview:button];
      [buttons addObject:button];
    }
    self.buttons = buttons;
    self.stepField = [NSTextField textFieldWithString:@""];
    self.stepField.delegate = self;
    self.stepField.accessibilityLabel = @"Step in pixels";
    self.stepField.accessibilityIdentifier = @"step";
    self.stepField.frame = NSMakeRect(188,373,65,23);
    self.stepField.alignment = NSTextAlignmentCenter;
    self.stepField.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightMedium];
    self.stepField.target = self;
    self.stepField.action = @selector(press:);
    self.stepField.hidden = YES;
    [self addSubview:self.stepField];
  }
  return self;
}
- (BOOL)repairing { return [self.model[@"state"] isEqual:@"failed"] && [self.model[@"missing"] count]; }
- (BOOL)aligning { return self.repairing && self.steps.count; }
- (BOOL)acceptsFirstResponder { return self.aligning; }
- (BOOL)needsPanelToBecomeKey { return self.aligning; }
- (NSArray *)choices { return self.model[@"suggestions"][self.pair]; }
- (NSInteger)step { return self.steps[self.pair].integerValue; }
- (CGFloat)scale {
  CGFloat w = MAX(1,[self.model[@"w"] doubleValue]);
  return MIN(1.25,(RepairWidth-80)/w);
}
- (NSUInteger)coveredFrame {
  NSArray *bands = self.model[@"covered"];
  for (NSUInteger frame = bands.count; frame; frame--)
    if ([bands[frame-1] count]) return frame;
  return 0;
}
- (void)prepareDetail {
  NSArray *paths = self.model[@"paths"];
  NSArray *frames = self.aligning ? self.model[@"failed_pairs"][self.pair] : @[@(self.coveredFrame)];
  NSMutableDictionary *images = [NSMutableDictionary dictionary];
  for (NSNumber *frame in frames) {
    if (!frame.unsignedIntegerValue || frame.unsignedIntegerValue > paths.count) continue;
    NSString *path = paths[frame.unsignedIntegerValue-1];
    NSImage *image = self.detail[path] ?: ScrollThumbnail(path,1920);
    if (image) images[path] = image;
  }
  self.detail = images;
}
- (void)adjustPan {
  CGFloat offset = self.pan-self.maxPan/2;
  CGFloat extent = ([self.model[@"usable_height"] doubleValue]+labs(self.step))*self.scale;
  self.maxPan = MAX(0,extent-NSHeight(RepairViewport(YES)));
  self.pan = MIN(self.maxPan,MAX(0,self.maxPan/2+offset));
}
- (void)showPair {
  [self prepareDetail];
  self.invalidStep = NO;
  self.stepField.stringValue = self.steps[self.pair].stringValue;
  self.buttons[1].title = self.pair+1 == self.steps.count ? @"Retry" : @"Next pair";
  self.buttons[10].enabled = self.pair > 0;
  self.buttons[6].enabled = self.buttons[7].enabled = self.choices.count > 1;
  [self adjustPan];
  self.pan = self.maxPan/2;
  self.needsDisplay = YES;
}
- (void)setDistance:(NSInteger)step {
  NSInteger limit = [self.model[@"usable_height"] integerValue]-1;
  self.steps[self.pair] = @(MAX(-limit,MIN(limit,step)));
  [self adjustPan];
  self.invalidStep = NO;
  self.stepField.stringValue = self.steps[self.pair].stringValue;
  self.needsDisplay = YES;
}
- (NSDictionary *)adjust:(NSString *)key pixels:(NSInteger)pixels dry:(BOOL)dry error:(ShatterError)error {
  if (!self.aligning) return ShatterFail(error, @"not-found", @"There is no pair to align.");
  BOOL changed = NO;
  if ([key isEqual:@"return"] || [key isEqual:@"back"]) {
    BOOL forward = [key isEqual:@"return"];
    if (forward && self.invalidStep) return ShatterFail(error, @"usage", @"Enter a distance within the frame.");
    if (forward && self.pair+1 == self.steps.count) return @{@"steps":self.steps.copy};
    if (!dry && (forward || self.pair > 0)) {
      self.pair = forward ? self.pair+1 : self.pair-1;
      [self showPair];
      changed = YES;
    }
  } else if (!dry) {
    NSInteger prior = self.step;
    if ([key isEqual:@"left"] || [key isEqual:@"right"]) {
      NSUInteger count = self.choices.count;
      if (count > 1) {
        NSUInteger index = [self.choices indexOfObject:@(prior)];
        if (index == NSNotFound) index = 0;
        else index = (index+([key isEqual:@"left"] ? count-1 : 1))%count;
        [self setDistance:[self.choices[index] integerValue]];
        [self showPair];
      }
    } else [self setDistance:prior+([key isEqual:@"drag"] ? pixels : [key isEqual:@"up"] ? -1 : 1)];
    changed = prior != self.step;
  }
  NSMutableDictionary *reply = [self.status mutableCopy];
  reply[@"changed"] = @(changed);
  reply[@"dry"] = @(dry);
  return reply;
}
- (void)handleKey:(NSString *)key {
  NSError *error = nil;
  NSDictionary *reply = [self adjust:key pixels:0 dry:NO error:&error];
  if (reply[@"steps"]) ShatterEmit(@"scroll.control", @{@"action":@"retry", @"session":self.model[@"session"], @"steps":reply[@"steps"]});
  if (error) {
    [self.window makeFirstResponder:self.stepField];
    [self.stepField selectText:nil];
  } else [self.window makeFirstResponder:self];
}
- (void)keyDown:(NSEvent *)event {
  NSString *key = @{@123:@"left", @124:@"right", @125:@"down", @126:@"up", @36:@"return", @76:@"return", @51:@"back"}[@(event.keyCode)];
  if (self.aligning && key) [self handleKey:key];
  else [super keyDown:event];
}
- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
  if (command != @selector(moveUp:) && command != @selector(moveDown:)) return NO;
  [self handleKey:command == @selector(moveUp:) ? @"up" : @"down"];
  return YES;
}
- (void)press:(NSControl *)sender {
  NSString *action = [sender isKindOfClass:NSButton.class] ? sender.identifier : @"retry";
  if ([@[@"longest",@"gaps",@"separate"] containsObject:action]) {
    ShatterEmit(@"scroll.control", @{@"session":self.model[@"session"], @"action":@"retry", @"partial":action});
  } else if ([action isEqual:@"stop"] || [action isEqual:@"discard"]) {
    ShatterEmit(@"scroll.control", @{@"session":self.model[@"session"], @"action":action});
  } else [self handleKey:[action isEqual:@"retry"] ? @"return" : action];
}
- (void)controlTextDidChange:(NSNotification *)notification {
  NSScanner *scanner = [NSScanner scannerWithString:self.stepField.stringValue];
  NSInteger step, limit = [self.model[@"usable_height"] integerValue];
  self.invalidStep = ![scanner scanInteger:&step] || !scanner.isAtEnd || step <= -limit || step >= limit;
  if (!self.invalidStep && self.aligning) {
    self.steps[self.pair] = @(step);
    [self adjustPan];
  }
  self.needsDisplay = YES;
}
- (void)update:(NSDictionary *)input {
  BOOL failed = [input[@"state"] isEqual:@"failed"];
  BOOL firstFailure = failed && ![self.model[@"state"] isEqual:@"failed"];
  self.model = input;
  NSArray<NSNumber *> *deltas = input[@"deltas"];
  NSArray<NSString *> *paths = input[@"paths"];
  BOOL done = [input[@"state"] isEqual:@"done"];
  NSRect viewport = PreviewViewport(done);
  CGFloat w = [input[@"w"] doubleValue], h = [input[@"h"] doubleValue];
  CGFloat scale = w ? MIN(1, (viewport.size.width - 44) / w) : 1;
  self.pictureWidth = MIN(w * scale, viewport.size.width - 44);
  self.imageHeight = h * scale;
  NSMutableArray *positions = [NSMutableArray array], *markers = [NSMutableArray array];
  CGFloat offset = 0, low = 0, high = 0;
  for (NSNumber *delta in deltas) {
    offset += delta.doubleValue * scale;
    low = MIN(low, offset);
    high = MAX(high, offset);
    [positions addObject:@(offset)];
  }
  CGFloat last = -26;
  for (NSUInteger i = 0; i < positions.count; i++) {
    CGFloat y = [positions[i] doubleValue] - low;
    positions[i] = @(y);
    last = MAX(y + 4, last + 20);
    [markers addObject:@(last)];
  }
  self.positions = positions;
  self.markers = markers;
  self.maxPan = MAX(0, MAX(high - low + self.imageHeight, last + 18) - viewport.size.height);
  if (done) self.maxPan = MAX(0, [input[@"states"] count]*28.0+12-NSHeight(viewport));
  if (firstFailure && self.follow) {
    NSArray *states = input[@"states"];
    NSUInteger first = [states indexOfObject:@"failed"];
    if (first == NSNotFound) first = [states indexOfObject:@"guessed"];
    if (first < markers.count) {
      self.follow = NO;
      self.pan = MAX(0, [markers[first] doubleValue] - viewport.size.height/2);
    }
  }
  self.pan = self.follow ? self.maxPan : MIN(self.pan, self.maxPan);
  NSMutableDictionary *pictures = [NSMutableDictionary dictionary];
  for (NSString *path in paths) {
    NSImage *image = self.pictures[path] ?: ScrollThumbnail(path,320);
    if (image) pictures[path] = image;
  }
  self.pictures = pictures;
  self.invalidStep = NO;
  self.toolTip = failed ? input[@"reason"] : nil;
  self.accessibilityHelp = self.toolTip;
  self.buttons[0].hidden = ![input[@"state"] isEqual:@"watching"];
  self.detail = nil;
  self.steps = [NSMutableArray array];
  self.pair = 0;
  self.dragging = NO;
  if (self.repairing) {
    for (NSArray *choices in input[@"suggestions"]) [self.steps addObject:choices.firstObject ?: @0];
  }
  self.buttons[1].hidden = !self.aligning;
  self.buttons[4].enabled = ![input[@"gaps_blocked"] boolValue];
  self.buttons[2].hidden = !failed;
  self.buttons[2].frame = self.repairing ? NSMakeRect(382,14,80,26) : NSMakeRect(218,344,76,24);
  for (NSUInteger i = 3; i < self.buttons.count; i++) self.buttons[i].hidden = i < 6 ? !self.repairing : !self.aligning;
  self.stepField.hidden = !self.aligning;
  if (self.aligning) [self showPair];
  else if (self.repairing) {
    [self prepareDetail];
    CGFloat viewport = NSHeight(RepairViewport(NO));
    self.maxPan = MAX(0,[input[@"usable_height"] doubleValue]*self.scale-viewport);
    NSUInteger frame = self.coveredFrame;
    if (frame) {
      NSArray *band = input[@"covered"][frame-1];
      CGFloat center = ([band[band.count-2] doubleValue]+[band.lastObject doubleValue])/2-[input[@"usable_top"] doubleValue];
      self.pan = MIN(self.maxPan,MAX(0,center*self.scale-viewport/2));
    }
  }
  self.needsDisplay = YES;
}
- (void)label:(NSString *)text x:(CGFloat)x y:(CGFloat)y size:(CGFloat)size color:(NSColor *)ink {
  [text drawAtPoint:NSMakePoint(x,y) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:size weight:NSFontWeightMedium],
                                                      NSForegroundColorAttributeName:ink}];
}
- (void)drawRepair {
  NSArray *paths = self.model[@"paths"];
  NSArray *numbers = self.aligning ? self.model[@"failed_pairs"][self.pair] : nil;
  NSString *title = self.aligning ? [NSString stringWithFormat:@"Align frames %@ and %@",numbers[0],numbers[1]] : @"Part of the page is covered";
  [self label:title x:14 y:10 size:15 color:NSColor.whiteColor];
  NSString *detail = self.aligning ? [NSString stringWithFormat:@"Pair %lu of %lu   ·   Estimated distance",self.pair+1,self.steps.count] : self.model[@"missing"][0];
  if (!self.aligning && [self.model[@"missing"] count] > 1)
    detail = [NSString stringWithFormat:@"%lu gaps   ·   %@", [self.model[@"missing"] count], self.model[@"missing"][0]];
  if (self.invalidStep) detail = [NSString stringWithFormat:@"Enter less than %@ px in either direction",self.model[@"usable_height"]];
  if ([detail sizeWithAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightMedium]}].width > 360)
    detail = [detail stringByReplacingOccurrencesOfString:@" covered in frames " withString:@" · Frames "];
  [self label:detail x:14 y:31 size:12 color:self.invalidStep || !self.aligning ? FrameColor(@"failed") : FrameColor(@"guessed")];
  NSRect viewport = RepairViewport(self.aligning);
  [NSGraphicsContext saveGraphicsState];
  NSBezierPath *clip = [NSBezierPath bezierPathWithRoundedRect:viewport xRadius:6 yRadius:6];
  [[NSColor colorWithWhite:.12 alpha:1] setFill];
  [clip fill];
  [clip addClip];
  CGFloat scale = self.scale, w = [self.model[@"w"] doubleValue]*scale, h = [self.model[@"h"] doubleValue]*scale;
  CGFloat usable = [self.model[@"usable_height"] doubleValue]*scale;
  CGFloat dy = self.aligning ? self.step*scale : 0;
  CGFloat origin = NSMidY(viewport) - (usable+dy)/2 + self.maxPan/2-self.pan;
  if (self.dragging) origin = self.anchor;
  NSRect first = NSMakeRect(NSMidX(viewport)-w/2,origin,w,usable);
  for (NSUInteger i = 0; i < (self.aligning ? 2 : 1); i++) {
    NSUInteger frame = self.aligning ? [numbers[i] unsignedIntegerValue] : self.coveredFrame;
    if (!frame || frame > paths.count) continue;
    NSString *path = paths[frame-1];
    NSImage *image = self.detail[path] ?: self.pictures[path];
    NSRect body = NSOffsetRect(first,0,i ? dy : 0);
    NSRect picture = NSMakeRect(NSMinX(body), NSMinY(body)-[self.model[@"usable_top"] doubleValue]*scale, w, h);
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(body);
    if (!image) { [[NSColor colorWithWhite:.18 alpha:1] setFill]; NSRectFill(body); }
    else {
      if (i) {
        NSRect unshared = dy >= 0 ? NSMakeRect(NSMinX(body),NSMaxY(first),w,dy) : NSMakeRect(NSMinX(body),NSMinY(body),w,-dy);
        [NSGraphicsContext saveGraphicsState];
        NSRectClip(unshared);
        [image drawInRect:picture fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        [NSGraphicsContext restoreGraphicsState];
        NSRectClip(first);
      }
      [image drawInRect:picture fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:i ? .5 : 1 respectFlipped:YES hints:nil];
    }
    [NSGraphicsContext restoreGraphicsState];
    if (self.aligning) {
      NSColor *ink = FrameColor(i ? @"guessed" : @"joined");
      CGFloat x = i ? NSMaxX(body) : NSMinX(body)-3;
      [ink setFill];
      NSRectFill(NSMakeRect(x,NSMinY(body),3,NSHeight(body)));
      NSString *label = [numbers[i] stringValue];
      CGFloat pos = i ? x+7 : x-8-label.length*7;
      [self label:label x:pos y:MAX(NSMinY(body),NSMinY(viewport))+5 size:12 color:ink];
    }
  }
  [NSGraphicsContext restoreGraphicsState];
  if (self.aligning) {
    NSUInteger index = [self.choices indexOfObject:@(self.step)];
    NSString *count = index == NSNotFound ? @"Custom" : [NSString stringWithFormat:@"%lu of %lu",index+1,self.choices.count];
    [self label:count x:index == NSNotFound ? 54 : 60 y:377 size:12 color:NSColor.whiteColor];
    [self label:@"Guess" x:60 y:354 size:11 color:NSColor.lightGrayColor];
    [self label:@"Pixels" x:207 y:354 size:11 color:NSColor.lightGrayColor];
  }
}
- (void)drawRect:(NSRect)dirty {
  [[NSColor colorWithWhite:.045 alpha:1] setFill];
  [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:8 yRadius:8] fill];
  [[NSColor colorWithWhite:SHContrast() ? 1 : .38 alpha:1] setStroke];
  [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,.5,.5) xRadius:8 yRadius:8] stroke];
  if (self.repairing) { [self drawRepair]; return; }
  NSString *state = self.model[@"state"];
  BOOL failed = [state isEqual:@"failed"], done = [state isEqual:@"done"];
  NSString *title = failed ? @"Join needs repair" : done ? @"Page saved" :
                    [state isEqual:@"joining"] ? @"Joining frames" : @"Scrolling capture";
  if (done && [self.model[@"partial"] isEqual:@"separate"]) title = @"Separate captures saved";
  else if (done && [self.model[@"partial"] length]) title = @"Partial capture saved";
  else if (done && [self.model[@"states"] containsObject:@"guessed"]) title = @"Estimated join saved";
  [title drawAtPoint:NSMakePoint(12, 9) withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:14 weight:NSFontWeightMedium],
                                                       NSForegroundColorAttributeName:failed ? FrameColor(@"failed") : NSColor.whiteColor}];
  NSArray *states = self.model[@"states"];
  NSString *count = [NSString stringWithFormat:@"%lu %@", states.count, states.count == 1 ? @"frame" : @"frames"];
  NSParagraphStyle *style = [NSParagraphStyle defaultParagraphStyle];
  NSMutableParagraphStyle *line = [style mutableCopy];
  line.lineBreakMode = NSLineBreakByTruncatingTail;
  NSString *subtitle = !states.count ? @"Waiting for the first frame" : count;
  if (failed && [self.model[@"reason"] length]) {
    subtitle = [[self.model[@"reason"] componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
  }
  if (done && [self.model[@"missing"] count]) subtitle = self.model[@"missing"][0];
  if (done && [self.model[@"partial"] isEqual:@"longest"]) subtitle = [self.model[@"missing"] lastObject];
  [subtitle drawInRect:NSMakeRect(12, 29, PreviewWidth-24, 19) withAttributes:@{
    NSFontAttributeName:[NSFont systemFontOfSize:12], NSForegroundColorAttributeName:[NSColor colorWithWhite:.8 alpha:1],
    NSParagraphStyleAttributeName:line}];
  NSRect viewport = PreviewViewport(done);
  [[NSColor colorWithWhite:.10 alpha:1] setFill];
  NSBezierPath *edge = [NSBezierPath bezierPathWithRoundedRect:viewport xRadius:6 yRadius:6];
  [edge fill];
  [NSGraphicsContext saveGraphicsState];
  [edge addClip];
  if (done) {
    NSDictionary *names = @{@"joined":@"Joined", @"guessed":@"Estimated", @"skipped":@"Skipped", @"failed":@"Failed", @"gap":@"Gap above", @"omitted":@"Left out"};
    NSDictionary *labelStyle = @{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium],
                                  NSForegroundColorAttributeName:NSColor.whiteColor};
    for (NSUInteger i = 0; i < states.count; i++) {
      CGFloat y = NSMinY(viewport)+12+i*28-self.pan;
      if (y < NSMinY(viewport) || y+16 > NSMaxY(viewport)) continue;
      NSString *label = [NSString stringWithFormat:@"Frame %lu",i+1];
      [label drawAtPoint:NSMakePoint(NSMinX(viewport)+12,y) withAttributes:labelStyle];
      NSString *result = names[states[i]] ?: @"Pending";
      NSDictionary *attributes = @{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightMedium],
                                    NSForegroundColorAttributeName:FrameColor(states[i])};
      [result drawAtPoint:NSMakePoint(NSMaxX(viewport)-12-ceil([result sizeWithAttributes:attributes].width),y) withAttributes:attributes];
    }
    [NSGraphicsContext restoreGraphicsState];
    return;
  }
  NSArray *paths = self.model[@"paths"];
  CGFloat x = NSMinX(viewport) + (viewport.size.width - 40 - self.pictureWidth) / 2;
  for (NSUInteger i = 0; i < self.positions.count; i++) {
    NSRect area = NSMakeRect(x, NSMinY(viewport) + [self.positions[i] doubleValue] - self.pan,
                             self.pictureWidth, self.imageHeight);
    if (!NSIntersectsRect(area, viewport) || i >= paths.count) continue;
    NSImage *image = self.pictures[paths[i]];
    if (image) [image drawInRect:area fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
                       fraction:1 respectFlipped:YES hints:nil];
    else {
      [[NSColor colorWithWhite:.15 alpha:1] setFill];
      NSRectFill(area);
    }
  }
  for (NSUInteger i = 0; i < states.count && i < self.markers.count; i++) {
    CGFloat y = NSMinY(viewport) + [self.markers[i] doubleValue] - self.pan;
    if (y < NSMinY(viewport) || y+16 > NSMaxY(viewport)) continue;
    NSColor *color = FrameColor(states[i]);
    NSString *mark = @{@"joined":@"✓", @"guessed":@"~", @"failed":@"×"}[states[i]] ?: @"–";
    [mark drawAtPoint:NSMakePoint(NSMaxX(viewport)-39,y-1)
      withAttributes:@{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold],
                       NSForegroundColorAttributeName:color}];
    [[NSString stringWithFormat:@"%lu", i+1] drawAtPoint:NSMakePoint(NSMaxX(viewport)-25,y)
      withAttributes:@{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightMedium],
                       NSForegroundColorAttributeName:color}];
  }
  [NSGraphicsContext restoreGraphicsState];
}
- (BOOL)panBy:(CGFloat)points dry:(BOOL)dry {
  CGFloat next = MAX(0, MIN(self.maxPan, self.pan + points));
  if (dry || next == self.pan) return NO;
  self.follow = next == self.maxPan;
  self.pan = next;
  self.needsDisplay = YES;
  return YES;
}
- (void)mouseDown:(NSEvent *)event {
  self.dragY = event.locationInWindow.y;
  self.dragging = self.aligning && NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], RepairViewport(self.aligning));
  if (self.dragging) {
    [self.window makeFirstResponder:self];
    self.dragStep = self.step;
    self.anchor = NSMidY(RepairViewport(self.aligning)) - ([self.model[@"usable_height"] doubleValue]+self.step)*self.scale/2 + self.maxPan/2-self.pan;
  }
}
- (void)mouseDragged:(NSEvent *)event {
  if (self.dragging) [self setDistance:self.dragStep+lround((self.dragY-event.locationInWindow.y)/self.scale)];
  else {
    [self panBy:event.locationInWindow.y - self.dragY dry:NO];
    self.dragY = event.locationInWindow.y;
  }
}
- (void)mouseUp:(NSEvent *)event {
  if (!self.dragging) return;
  self.dragging = NO;
  [self showPair];
}
- (void)scrollWheel:(NSEvent *)event {
  [self panBy:-event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16) dry:NO];
}
- (NSDictionary *)status {
  NSMutableArray *controls = [NSMutableArray arrayWithObject:@"pan"];
  if (!self.stepField.hidden) [controls addObject:@"step"];
  NSMutableArray *disabled = [NSMutableArray array];
  for (NSButton *button in self.buttons) if (!button.hidden) {
    [controls addObject:button.identifier];
    if (!button.enabled) [disabled addObject:button.identifier];
  }
  NSMutableDictionary *reply = [@{@"points":@(self.pan), @"max_points":@(self.maxPan), @"controls":controls, @"disabled":disabled,
    @"visible":@(self.window.visible), @"frame_states":self.model[@"states"] ?: @[]} mutableCopy];
  if (self.repairing) reply[@"missing"] = self.model[@"missing"];
  if (self.aligning) {
    [controls addObject:@"drag"];
    reply[@"pair"] = self.model[@"failed_pairs"][self.pair];
    reply[@"pair_index"] = @(self.pair+1);
    reply[@"pair_count"] = @(self.steps.count);
    reply[@"step"] = @(self.step);
    reply[@"suggestions"] = self.choices;
    reply[@"return"] = self.pair+1 == self.steps.count ? @"retry" : @"next";
  }
  return reply;
}
@end

@interface ShatterScrollPanel : NSPanel
@end
@implementation ShatterScrollPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

static ShatterScrollPreview *scrollPreview;
static ShatterScrollPanel *scrollPanel;

static void ClearScrollPreview(void) {
  [scrollPanel orderOut:nil];
  scrollPanel = nil;
  scrollPreview = nil;
}

static NSDictionary *DrawScrollShot(NSDictionary *input, ShatterError error) {
  NSString *out = input[@"out"];
  if (!ShatterPath(out) || !out.isAbsolutePath) return ShatterFail(error, @"usage", @"Give a new PNG output path.");
  NSMutableDictionary *reply = [scrollPreview.status mutableCopy];
  BOOL dry = [input[@"dry"] boolValue];
  NSRect pixels = [scrollPreview convertRectToBacking:scrollPreview.bounds];
  reply[@"w"] = @(pixels.size.width);
  reply[@"h"] = @(pixels.size.height);
  if (!dry) {
    ShatterScrollPreview *view = scrollPreview;
    __attribute__((objc_precise_lifetime)) NSPanel *offscreen = nil;
    if (![scrollPreview.model[@"sample"] boolValue]) {
      NSMutableDictionary *model = [scrollPreview.model mutableCopy];
      NSMutableArray *placeholders = [NSMutableArray array];
      for (NSUInteger i = 0; i < [model[@"paths"] count]; i++) [placeholders addObject:@""];
      model[@"paths"] = placeholders;
      view = [[ShatterScrollPreview alloc] initWithFrame:scrollPreview.bounds];
      [view update:model];
      if (view.aligning) {
        view.pair = scrollPreview.pair;
        view.steps = scrollPreview.steps.mutableCopy;
        [view showPair];
      }
      view.pan = scrollPreview.pan;
      offscreen = [[NSPanel alloc] initWithContentRect:view.bounds styleMask:NSWindowStyleMaskBorderless
                                              backing:NSBackingStoreBuffered defer:YES];
      offscreen.contentView = view;
    }
    NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    if (!bitmap) return ShatterFail(error, @"failed", @"Could not draw the scroll preview.");
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
    NSData *png = ShatterEncodeImage(bitmap.CGImage, UTTypePNG, nil);
    if (!png) return ShatterFail(error, @"failed", @"Could not encode the scroll preview.");
    if (!ShatterWriteImage(png, out, NSDataWritingWithoutOverwriting, error)) return nil;
    reply[@"path"] = out;
    reply[@"w"] = @(bitmap.pixelsWide);
    reply[@"h"] = @(bitmap.pixelsHigh);
  }
  reply[@"changed"] = dry ? @NO : @YES;
  reply[@"dry"] = @(dry);
  return reply;
}

static void RegisterScrollPreview(void) {
  ShatterRegisterMain(@"scroll.preview", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![input[@"paths"] isKindOfClass:NSArray.class] || ![input[@"states"] isKindOfClass:NSArray.class] ||
        ![input[@"deltas"] isKindOfClass:NSArray.class] || [input[@"states"] count] > 256 || [input[@"paths"] count] > 256 ||
        [input[@"deltas"] count] > 256 || ![input[@"session"] isKindOfClass:NSNumber.class]) {
      return ShatterFail(error, @"usage", @"Give a scroll session and up to 256 frame states.");
    }
    BOOL repair = [input[@"state"] isEqual:@"failed"] && [input[@"missing"] count];
    NSRect frame = NSMakeRect(0, 0, repair ? RepairWidth : PreviewWidth, repair ? RepairHeight : PreviewHeight);
    if (![scrollPreview.model[@"session"] isEqual:input[@"session"]]) ClearScrollPreview();
    if (!scrollPreview) {
      scrollPreview = [[ShatterScrollPreview alloc] initWithFrame:frame];
      NSRect visible = (NSScreen.mainScreen ?: NSScreen.screens.firstObject).visibleFrame;
      frame.origin = NSMakePoint(NSMaxX(visible)-NSWidth(frame)-16, NSMaxY(visible)-NSHeight(frame)-16);
      if (NSApp && shatter_resident()) {
        scrollPanel = [[ShatterScrollPanel alloc] initWithContentRect:frame
             styleMask:NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:YES];
        scrollPanel.contentView = scrollPreview;
        scrollPanel.opaque = NO;
        scrollPanel.backgroundColor = NSColor.clearColor;
        scrollPanel.hasShadow = YES;
        scrollPanel.hidesOnDeactivate = NO;
        scrollPanel.allowsToolTipsWhenApplicationIsInactive = YES;
        scrollPanel.becomesKeyOnlyIfNeeded = YES;
        scrollPanel.level = NSFloatingWindowLevel;
      }
    }
    if (!NSEqualSizes(scrollPreview.bounds.size,frame.size)) {
      NSRect current = scrollPanel.frame;
      frame.origin = NSMakePoint(NSMaxX(current)-NSWidth(frame),NSMaxY(current)-NSHeight(frame));
      [scrollPanel setFrame:frame display:NO];
      [scrollPreview setFrameSize:frame.size];
    }
    [scrollPreview update:input];
    if ([input[@"visible"] boolValue] && !ShatterLiveRestriction()) {
      if (!scrollPanel.visible) [scrollPanel orderFrontRegardless];
    } else if (scrollPanel.visible) [scrollPanel orderOut:nil];
    return scrollPreview.status;
  });
  ShatterRegisterMain(@"scroll.preview.clear", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (!scrollPreview || [scrollPreview.model[@"session"] isEqual:input[@"session"]]) ClearScrollPreview();
    return @{};
  });
  for (NSString *operation in @[@"state", @"pan", @"shot", @"key"]) {
    ShatterRegisterMain([@"scroll.preview." stringByAppendingString:operation], ^NSDictionary *(NSDictionary *input, ShatterError error) {
      if (!scrollPreview || ![scrollPreview.model[@"session"] isEqual:input[@"session"]]) {
        return ShatterFail(error, @"not-found", @"There is no preview for that scroll capture.");
      }
      if ([operation isEqual:@"shot"]) return DrawScrollShot(input, error);
      if ([operation isEqual:@"state"]) return scrollPreview.status;
      BOOL dry = [input[@"dry"] boolValue];
      if ([operation isEqual:@"key"]) return [scrollPreview adjust:input[@"key"] pixels:[input[@"pixels"] integerValue] dry:dry error:error];
      BOOL changed = [scrollPreview panBy:[input[@"points"] doubleValue] dry:dry];
      NSMutableDictionary *reply = [scrollPreview.status mutableCopy];
      reply[@"changed"] = @(changed);
      reply[@"dry"] = @(dry);
      return reply;
    });
  }
}

static NSNumber *activeSession;

static BOOL CanScroll(void) {
  return AXIsProcessTrusted() && CGPreflightPostEventAccess();
}

static uint64_t ScrollInputCount(void) {
  const CGEventType events[] = {kCGEventMouseMoved, kCGEventScrollWheel, kCGEventKeyDown, kCGEventFlagsChanged,
      kCGEventLeftMouseDown, kCGEventRightMouseDown, kCGEventOtherMouseDown, kCGEventLeftMouseDragged,
      kCGEventRightMouseDragged, kCGEventOtherMouseDragged, kCGEventTabletPointer};
  uint64_t count = 0;
  for (NSUInteger i = 0; i < sizeof(events) / sizeof(events[0]); i++)
    count += CGEventSourceCounterForEventType(kCGEventSourceStateHIDSystemState, events[i]);
  return count;
}

static BOOL ScrollUninterrupted(NSDictionary *target) {
  pid_t front = [target[@"front_pid"] intValue];
  return front > 0 && front == NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier &&
         [target[@"input_count"] isEqual:@(ScrollInputCount())];
}

static BOOL FrontWindow(NSDictionary *target, CGRect *bounds) {
  pid_t pid = [target[@"pid"] ?: target[@"front_pid"] intValue];
  CGWindowID windowID = [target[@"window"] unsignedIntValue];
  if (pid <= 0 || !windowID || NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier != pid) return NO;
  NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
  for (NSDictionary *window in windows) {
    if ([window[(__bridge NSString *)kCGWindowLayer] integerValue] != 0) continue;
    return [window[(__bridge NSString *)kCGWindowNumber] unsignedIntValue] == windowID &&
           [window[(__bridge NSString *)kCGWindowOwnerPID] intValue] == pid &&
           CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[(__bridge NSString *)kCGWindowBounds], bounds);
  }
  return NO;
}

static NSString *GoToTop(NSDictionary *target) {
  if (ShatterLiveRestriction() || !shatter_resident() || !AXIsProcessTrusted()) return @"access-unavailable";
  if (!CGPreflightScreenCaptureAccess()) return @"screen-unavailable";
  if (!ScrollUninterrupted(target)) return @"target-unavailable";
  CGRect bounds;
  if ([target[@"kind"] isEqual:@"window"]) {
    if (!FrontWindow(target, &bounds)) return @"target-unavailable";
  } else {
    bounds = CGRectMake([target[@"x"] doubleValue], [target[@"y"] doubleValue],
                        [target[@"w"] doubleValue], [target[@"h"] doubleValue]);
    if (CGRectIsEmpty(bounds)) return @"target-unavailable";
  }
  pid_t front = [target[@"front_pid"] intValue];
  if (front <= 0 || front == NSProcessInfo.processInfo.processIdentifier) return @"target-unavailable";
  AXUIElementRef system = AXUIElementCreateSystemWide(), element = NULL;
  AXUIElementSetMessagingTimeout(system, 0.15);
  AXUIElementCopyElementAtPosition(system, CGRectGetMidX(bounds), CGRectGetMidY(bounds), &element);
  CFRelease(system);
  NSString *status = @"target-unavailable";
  for (int depth = 0; element && depth < 12 && ScrollUninterrupted(target); depth++) {
    pid_t pid = 0;
    if (AXUIElementGetPid(element, &pid) != kAXErrorSuccess || pid != front) break;
    CFTypeRef bar = NULL;
    if (AXUIElementCopyAttributeValue(element, kAXVerticalScrollBarAttribute, &bar) == kAXErrorSuccess &&
        bar && CFGetTypeID(bar) == AXUIElementGetTypeID()) {
      CFTypeRef minimum = NULL;
      CGRect current;
      if (AXUIElementGetPid(bar, &pid) == kAXErrorSuccess && pid == front &&
          AXUIElementCopyAttributeValue(bar, kAXMinValueAttribute, &minimum) == kAXErrorSuccess && minimum &&
          CFGetTypeID(minimum) == CFNumberGetTypeID() &&
          (!target[@"window"] || (FrontWindow(target, &current) && CGRectEqualToRect(current, bounds))) &&
          AXIsProcessTrusted() && ScrollUninterrupted(target) &&
          AXUIElementSetAttributeValue(bar, kAXValueAttribute, minimum) == kAXErrorSuccess) status = @"moved";
      if (minimum) CFRelease(minimum);
    }
    if (bar) CFRelease(bar);
    if ([status isEqual:@"moved"]) break;
    CFTypeRef parent = NULL;
    AXUIElementCopyAttributeValue(element, kAXParentAttribute, &parent);
    CFRelease(element);
    element = NULL;
    if (parent && CFGetTypeID(parent) == AXUIElementGetTypeID()) element = parent;
    else if (parent) CFRelease(parent);
  }
  if (element) CFRelease(element);
  return status;
}

static BOOL Advance(NSDictionary *frame, ShatterError error) {
  if (ShatterLiveRestriction()) {
    *error = ShatterLiveRestriction();
    return NO;
  }
  if (!CanScroll()) {
    *error = ShatterRefusal(@"permission", @"Automatic scrolling needs existing Accessibility access. Scroll by hand instead.");
    return NO;
  }
  CGRect bounds;
  if (FrontWindow(frame, &bounds)) {
    int amount = frame[@"amount"] ? [frame[@"amount"] intValue] : (int)floor(bounds.size.height * 0.4);
    if (amount >= bounds.size.height) {
      *error = ShatterRefusal(@"usage", @"Choose a scroll amount smaller than the window.");
      return NO;
    }
    CGEventRef wheel = amount > 0 ? CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 1, -amount) : NULL;
    if (wheel) {
      CGEventSetLocation(wheel, CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)));
      if (!ScrollUninterrupted(frame)) {
        CFRelease(wheel);
        *error = ShatterRefusal(@"refused", @"Automatic scrolling stopped when the focus or input changed.");
        return NO;
      }
      CGEventPostToPid([frame[@"pid"] intValue], wheel);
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
      if ([input[@"auto"] boolValue] || [input[@"top"] boolValue]) {
        return @{@"active": activeSession ? @YES : @NO, @"available": [input[@"auto"] boolValue] && CanScroll() ? @YES : @NO,
                 @"front_pid": @(NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier),
                 @"input_count": @(ScrollInputCount())};
      }
      return @{@"active": @((BOOL)(activeSession != nil))};
    }
  });
  ShatterRegister(@"scroll.top", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"top": GoToTop(input)};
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
  RegisterScrollPreview();
  ShatterRegister(@"stitch", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSArray *files = input[@"files"];
    if (![files isKindOfClass:NSArray.class] || !files.count || files.count > 256) {
      return ShatterFail(error, @"usage", @"Give up to 256 frames in scroll order.");
    }
    NSInteger ignored = [input[@"ignore_bottom"] integerValue];
    if (ignored < 0 || ignored > 8192) return ShatterFail(error, @"usage", @"Ignore at most 8192 rows.");
    return input[@"offsets"] ? Join(input, error) : Measure(input, files, (int)ignored, error);
  });
}
