#import "drawing.h"
#import <CommonCrypto/CommonDigest.h>
#import <CoreText/CoreText.h>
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
  return ShatterWritePNG(image, out, @"Could not encode the PNG.", @"Choose a new file.", error);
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

static ShatterOp const Combine = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  size_t w = [input[@"w"] unsignedIntegerValue], h = [input[@"h"] unsignedIntegerValue];
  if ([input[@"sprite"] boolValue]) return Sprite(input, w, h, error);
  CGContextRef c = Canvas(w, h, error);
  if (!c) return nil;
  NSString *fill = input[@"fill"];
  if (fill) {
    unsigned rgba = ShatterHex(fill);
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
};

static ShatterOp const Split = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  CGImageRef image = Pixels(input[@"path"], error);
  if (!image) return nil;
  for (NSDictionary *item in input[@"tiles"]) @autoreleasepool {
    CGRect box = ShatterRect(item);
    CGImageRef tile = CGImageCreateWithImageInRect(image, box);
    BOOL ok = WritePNG(tile, item[@"out"], error);
    CGImageRelease(tile);
    if (!ok) { CGImageRelease(image); return nil; }
  }
  CGImageRelease(image);
  return @{@"changed": @YES, @"items": input[@"tiles"]};
};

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

typedef struct { size_t x, y, right, bottom, pixels; } Extent;

static Extent ClipArea(NSDictionary *box, size_t w, size_t h) {
  size_t x = MIN(w, [box[@"x"] unsignedIntegerValue]), y = MIN(h, [box[@"y"] unsignedIntegerValue]);
  return (Extent){x, y, x + MIN(w-x, [box[@"w"] unsignedIntegerValue]), y + MIN(h-y, [box[@"h"] unsignedIntegerValue]), 0};
}

static void MaskArea(uint8_t *mask, size_t w, Extent r, uint8_t value) {
  for (size_t y = r.y; y < r.bottom; y++) memset(mask + y*w+r.x, value, r.right-r.x);
}

typedef struct { uint64_t key; int x, y, u, v; } Feature;
typedef struct { int dx, dy, count; CGRect box; } Offset;

static NSDictionary *PixelBox(CGRect box) {
  return @{@"x":@(box.origin.x), @"y":@(box.origin.y), @"w":@(box.size.width), @"h":@(box.size.height)};
}

static void MatchFeatures(Feature *table, const uint32_t *pixels, size_t stride, int w, int h, const uint8_t *excluded, BOOL second) {
  if (w < 7 || h < 7) return;
  for (int y = 3; y < h-3; y++) {
    const uint32_t *p = pixels + y*stride + 3;
    for (int x = 3; x < w-3; x++, p++) {
      if ((p[-3] == *p && p[3] == *p) || (p[-3*(int)stride] == *p && p[3*stride] == *p)) continue;
      if (excluded && excluded[y*stride+x]) continue;
      uint64_t key = 1;
      for (int j = -3; j <= 3; j++) {
        const uint32_t *row = p + j*(int)stride;
        for (int i = -3; i <= 3; i++) key = (key ^ row[i]) * 1099511628211ULL;
      }
      key ^= *p;
      Feature *slot = &table[(key ^ (key >> 32)) & 65535];
      if (!second) {
        if (!slot->key || key < slot->key) *slot = (Feature){key, x, y, 0, 0};
        else if (key == slot->key) slot->x = 0;
      } else if (slot->key == key && slot->x) {
        slot->u = slot->u ? -1 : x;
        slot->v = y;
      }
    }
  }
}

static CGRect ExtendMotion(Offset move, const uint32_t *a, const uint32_t *b, int stride, int w, int h, const uint8_t *excluded) {
  BOOL vertical = move.dy != 0;
  int first = vertical ? CGRectGetMinX(move.box) : CGRectGetMinY(move.box);
  int last = vertical ? CGRectGetMaxX(move.box) : CGRectGetMaxY(move.box);
  int start = vertical ? CGRectGetMinY(move.box) : CGRectGetMinX(move.box);
  int end = vertical ? CGRectGetMaxY(move.box) : CGRectGetMaxX(move.box);
  int shift = move.dy*stride + move.dx;
  for (int step = -1; step <= 1; step += 2) {
    for (int i = step < 0 ? first-1 : last; i >= 0 && i < (vertical ? w : h); i += step) {
      BOOL different = NO;
      for (int j = start; j < end; j++) {
        int p = vertical ? j*stride+i : i*stride+j;
        if ((excluded && (excluded[p] || excluded[p+shift])) || a[p] != b[p+shift]) {
          different = NO;
          break;
        }
        if (a[p] != b[p] || a[p+shift] != b[p+shift]) different = YES;
      }
      if (!different) break;
      if (step < 0) first--; else last++;
    }
  }
  return vertical ? CGRectMake(first,start,last-first,end-start) : CGRectMake(start,first,end-start,last-first);
}

static Offset PictureOffset(const uint32_t *a, const uint32_t *b, size_t stride, int w, int h, const uint8_t *excluded) {
  NSMutableData *features = [NSMutableData dataWithLength:65536*sizeof(Feature)];
  NSMutableData *offsets = [NSMutableData dataWithLength:8192*sizeof(Offset)];
  Feature *table = features.mutableBytes;
  Offset *votes = offsets.mutableBytes;
  MatchFeatures(table, a, stride, w, h, excluded, NO);
  MatchFeatures(table, b, stride, w, h, excluded, YES);
  Offset best = {0};
  int stationary = 0;
  for (int i = 0; i < 65536; i++) {
    Feature f = table[i];
    if (f.u <= 0) continue;
    int dx = f.u-f.x, dy = f.v-f.y;
    if (!dx && !dy) { stationary++; continue; }
    Offset *vote = &votes[((uint32_t)dx * 2654435761u + (uint32_t)dy) & 8191];
    if (vote->count && (vote->dx != dx || vote->dy != dy)) continue;
    CGRect point = CGRectMake(f.x, f.y, 1, 1);
    vote->box = vote->count ? CGRectUnion(vote->box, point) : point;
    vote->dx = dx;
    vote->dy = dy;
    if (++vote->count > best.count) best = *vote;
  }
  if (best.count < 8 || (best.box.size.width < 16 && best.box.size.height < 16)) return (Offset){0};
  CGRect canvas = CGRectMake(0, 0, w, h);
  CGRect overlap = CGRectIntersection(canvas, CGRectOffset(canvas, -best.dx, -best.dy));
  BOOL wide = best.box.size.width > w*0.4;
  if (stationary < best.count/8 && (wide || best.box.size.height > h*0.4)) {
    best.box = overlap;
    return best;
  }
  if (!best.dy && best.box.size.width < best.box.size.height * 0.8) return (Offset){0};
  best.box = CGRectIntersection(CGRectInset(best.box, wide ? -20 : -6, -6), overlap);
  if (!best.dx || !best.dy) best.box = ExtendMotion(best,a,b,(int)stride,w,h,excluded);
  size_t fixed = 0, shifted = 0;
  int offset = best.dy*(int)stride+best.dx;
  for (int y = CGRectGetMinY(best.box); y < CGRectGetMaxY(best.box); y++) {
    for (int x = CGRectGetMinX(best.box); x < CGRectGetMaxX(best.box); x++) {
      int p = y*(int)stride+x;
      if (excluded && (excluded[p] || excluded[p+offset])) continue;
      fixed += a[p] != b[p];
      shifted += a[p] != b[p+offset];
    }
  }
  if (shifted*2 >= fixed) return (Offset){0};
  return best;
}

static int PixelDistance(uint32_t a, uint32_t b) {
  const uint8_t *p = (const uint8_t *)&a, *q = (const uint8_t *)&b;
  int d = 0;
  for (int i = 0; i < 4; i++) d = MAX(d, abs(p[i]-q[i]));
  return d;
}

static BOOL SoftEdge(const uint32_t *p, int stride, uint32_t target, int radius) {
  uint8_t low[4] = {255,255,255,255}, high[4] = {0};
  for (int y = -radius; y <= radius; y++) {
    for (int x = -radius; x <= radius; x++) {
      const uint8_t *v = (const uint8_t *)(p + y*stride + x);
      for (int i = 0; i < 4; i++) {
        low[i] = MIN(low[i],v[i]);
        high[i] = MAX(high[i],v[i]);
      }
    }
  }
  int contrast = 0;
  const uint8_t *t = (const uint8_t *)&target;
  for (int i = 0; i < 4; i++) {
    contrast = MAX(contrast,high[i]-low[i]);
    int slack = radius == 2 ? 80 : 12;
    if (t[i]+slack < low[i] || t[i] > high[i]+slack) return NO;
  }
  return contrast > 24;
}

static void IncludePixel(Extent *box, size_t x, size_t y) {
  if (!box->right) *box = (Extent){x,y,x+1,y+1,0};
  else {
    box->x = MIN(box->x,x);
    box->right = MAX(box->right,x+1);
    box->bottom = y+1;
  }
  box->pixels++;
}

static NSArray *ChangedTiles(NSData *cells, NSMutableArray *counts) {
  const Extent *bounds = cells.bytes;
  NSMutableArray *tiles = [NSMutableArray array];
  for (size_t i = 0; i < cells.length/sizeof(Extent); i++) {
    Extent r = bounds[i];
    if (!r.right) continue;
    [tiles addObject:PixelBox(CGRectMake(r.x,r.y,r.right-r.x,r.bottom-r.y))];
    if (counts) [counts addObject:@(r.pixels)];
  }
  return tiles;
}

static CGContextRef FitComparison(CGContextRef source, int width, int height, int w, int h, ShatterError error) {
  CGContextRef thumbnail = Canvas(w,h,error);
  if (!thumbnail) return NULL;
  CGImageRef canvas = CGBitmapContextCreateImage(source);
  CGImageRef image = canvas ? CGImageCreateWithImageInRect(canvas, CGRectMake(0,0,width,height)) : NULL;
  CGImageRelease(canvas);
  if (!image) {
    CGContextRelease(thumbnail);
    *error = ShatterRefusal(@"failed", @"Could not align the pictures.");
    return NULL;
  }
  CGContextSetInterpolationQuality(thumbnail, kCGInterpolationHigh);
  CGContextDrawImage(thumbnail, CGRectMake(0,0,w,h), image);
  CGImageRelease(image);
  return thumbnail;
}

static NSDictionary *AlignedPixels(CGContextRef left, CGContextRef right, int aw, int ah, int bw, int bh,
                                   const uint8_t *excluded, int tolerance, ShatterError error) {
  int stride = MAX(aw,bw), w = MIN(aw,bw), h = MIN(ah,bh);
  BOOL scaled = aw != bw && ah != bh && fabs((double)aw*bh-(double)bw*ah) <= MAX(stride,MAX(ah,bh));
  CGContextRef small = NULL;
  const uint32_t *a = CGBitmapContextGetData(left), *b = CGBitmapContextGetData(right);
  int sa = stride, sb = stride;
  if (scaled) {
    int y = 0;
    while (y < h && !memcmp(a+y*stride,b+y*stride,w*4)) y++;
    scaled = y < h;
  }
  if (scaled) {
    small = aw > bw ? FitComparison(left,aw,ah,w,h,error) : FitComparison(right,bw,bh,w,h,error);
    if (!small) return nil;
    if (aw > bw) { a = CGBitmapContextGetData(small); sa = w; }
    else { b = CGBitmapContextGetData(small); sb = w; }
  }
  Offset delta = scaled ? (Offset){0} : PictureOffset(a,b,stride,w,h,excluded);
  CGRect from = delta.box, to = CGRectOffset(from,delta.dx,delta.dy);
  BOOL entire = delta.count && from.size.width+abs(delta.dx) == w && from.size.height+abs(delta.dy) == h;
  BOOL cropped = delta.dy > 0 && CGRectGetMaxY(to) == h;
  uint32_t bgA = a[(int)from.origin.y*sa+(int)from.origin.x], bgB = b[(int)to.origin.y*sb+(int)to.origin.x];
  int step = MAX(8,(MAX(w,h)+127)/128), cols = (w+step-1)/step;
  NSMutableData *cells = [NSMutableData dataWithLength:sizeof(Extent)*cols*((h+step-1)/step)];
  Extent *bounds = cells.mutableBytes;
  size_t soft = 0, residual = 0;
  int radius = scaled ? 2 : 1, largest = 0;
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      BOOL moved = delta.count && CGRectContainsPoint(from, CGPointMake(x,y));
      BOOL arrived = delta.count && CGRectContainsPoint(to, CGPointMake(x,y));
      if (!moved && (entire || (cropped && arrived && y+delta.dy >= h))) continue;
      int u = moved ? x+delta.dx : x, v = moved ? y+delta.dy : y;
      if (excluded && (excluded[y*stride+x] || excluded[v*stride+u])) continue;
      const uint32_t *p = a+y*sa+x, *q = b+v*sb+u;
      if (arrived && !moved) q = &bgA;
      int exposed = !entire && moved && !arrived ? PixelDistance(b[y*sb+x],bgB) : 0;
      BOOL revealed = exposed > tolerance;
      if (!revealed && *p == *q) continue;
      int d = PixelDistance(*p,*q);
      if (!revealed && d <= tolerance) continue;
      if (!revealed && (!arrived || moved) && (scaled || d <= 12) && x >= radius && u >= radius && y >= radius && v >= radius &&
          x+radius < w && u+radius < w && y+radius < h && v+radius < h &&
          (scaled && d > 65 ? (SoftEdge(p,sa,*q,radius) && SoftEdge(q,sb,*p,radius))
                  : (SoftEdge(p,sa,*q,radius) || SoftEdge(q,sb,*p,radius)))) {
        soft++;
        continue;
      }
      IncludePixel(&bounds[(y/step)*cols+x/step], x, y);
      largest = MAX(largest,MAX(d,exposed));
      residual++;
    }
  }
  int brightness = 0;
  for (int i = 0; i < 3; i++) brightness += ((const uint8_t *)b)[i] - ((const uint8_t *)a)[i];
  if (small) CGContextRelease(small);
  NSMutableArray *counts = [NSMutableArray array];
  NSArray *tiles = ChangedTiles(cells,counts);
  return @{@"brightness":@(brightness), @"motion":PixelBox(from), @"dx":@(delta.dx), @"dy":@(delta.dy), @"scaled":@(scaled),
           @"smoothed":@(soft), @"residual":@(residual), @"largest":@(largest), @"tiles":tiles, @"tile_pixels":counts};
}

static void ComparisonTitle(CGContextRef c, NSString *title, CGFloat x, CGFloat y, CGFloat size, BOOL bright) {
  CTFontRef font = CTFontCreateUIFontForLanguage(kCTFontUIFontEmphasizedSystem, size, NULL);
  NSAttributedString *text = [[NSAttributedString alloc] initWithString:title attributes:@{
    (__bridge NSString *)kCTFontAttributeName:(__bridge id)font,
    (__bridge NSString *)kCTForegroundColorAttributeName:(__bridge id)CGColorGetConstantColor(bright ? kCGColorWhite : kCGColorBlack)
  }];
  CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text);
  CGContextSetTextPosition(c, x, y);
  CTLineDraw(line,c);
  CFRelease(line);
  CFRelease(font);
}

static void ChangeNumber(CGContextRef c, NSUInteger n, CGFloat x, CGFloat y, CGFloat unit) {
  CGContextSetRGBFillColor(c,0.2,0.95,0.51,1);
  CGContextFillEllipseInRect(c, CGRectMake(x-11*unit,y-11*unit,22*unit,22*unit));
  ComparisonTitle(c, @(n).stringValue, x-(n > 9 ? 7 : 3.5)*unit, y-4*unit, 12*unit, NO);
}

static NSDictionary *ComparisonReport(CGImageRef a, CGImageRef b, NSDictionary *report, NSString *out, ShatterError error) {
  NSArray *changes = report[@"changes"];
  CGFloat width = MAX(CGImageGetWidth(a),CGImageGetWidth(b)), height = MAX(CGImageGetHeight(a),CGImageGetHeight(b));
  CGFloat scale = MIN(1, MIN(2048/width,3000/height));
  CGFloat panel = MAX(440, ceil(width*scale)), picture = MAX(80, ceil(height*scale));
  CGFloat unit = MAX(1, panel/840), gap = ceil(24*unit);
  BOOL truncated = [report[@"truncated"] boolValue];
  CGFloat footer = gap + ceil((MAX(1,changes.count)+truncated)*32*unit);
  CGFloat w = panel*2+gap*3, h = ceil(picture+footer+gap*2);
  CGContextRef c = Canvas((size_t)w,(size_t)h,error);
  if (!c) return nil;
  CGContextSetRGBFillColor(c,0.05,0.05,0.05,1);
  CGContextFillRect(c,CGRectMake(0,0,w,h));
  for (int side = 0; side < 2; side++) {
    CGImageRef image = side ? b : a;
    CGFloat iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
    CGFloat ratio = MIN(panel/iw,picture/ih);
    CGFloat edge = gap+side*(panel+gap);
    CGRect frame = CGRectMake(edge+(panel-iw*ratio)/2,footer+(picture-ih*ratio)/2,iw*ratio,ih*ratio);
    ComparisonTitle(c,side ? @"After" : @"Before",edge,h-30*unit,17*unit,YES);
    CGContextDrawImage(c,frame,image);
    NSMutableArray<NSValue *> *badges = [NSMutableArray array];
    for (NSDictionary *item in changes) {
      CGRect box = ShatterRect(item[side ? @"right" : @"left"]);
      CGRect r = CGRectMake(frame.origin.x + box.origin.x*ratio, CGRectGetMaxY(frame)-CGRectGetMaxY(box)*ratio,
                            box.size.width*ratio, box.size.height*ratio);
      BOOL gapMarker = box.size.height == 0;
      r = CGRectInset(r,-4*unit,gapMarker ? 0 : -4*unit);
      CGContextSetRGBStrokeColor(c,0,0,0,0.85);
      if (gapMarker) {
        CGRect line = CGRectInset(r,0,-2*unit);
        CGContextSetRGBFillColor(c,0,0,0,0.85);
        CGContextFillRect(c,line);
        CGContextSetRGBFillColor(c,0.2,0.95,0.51,1);
        CGContextFillRect(c,CGRectInset(line,0,unit));
      } else {
        CGContextStrokeRectWithWidth(c,r,4*unit);
        CGContextSetRGBStrokeColor(c,0.2,0.95,0.51,1);
        CGContextStrokeRectWithWidth(c,r,2*unit);
      }
      CGPoint point = CGPointZero;
      for (int i = 0; i < 4; i++) {
        point.x = i < 2 ? MAX(edge-6*unit,r.origin.x-11*unit) : MIN(edge+panel+6*unit,CGRectGetMaxX(r)+11*unit);
        point.y = i % 2 ? CGRectGetMinY(r) : CGRectGetMaxY(r);
        BOOL clear = YES;
        for (NSValue *other in badges) {
          if (hypot(point.x-other.pointValue.x, point.y-other.pointValue.y) < 24*unit) { clear = NO; break; }
        }
        if (clear) break;
      }
      [badges addObject:[NSValue valueWithPoint:point]];
    }
    NSUInteger n = 0;
    for (NSValue *badge in badges) ChangeNumber(c,++n,badge.pointValue.x,badge.pointValue.y,unit);
  }
  NSUInteger n = 0;
  for (NSDictionary *item in changes) {
    CGFloat y = footer-gap-32*n*unit;
    ChangeNumber(c,++n,gap+11*unit,y,unit);
    ComparisonTitle(c,item[@"summary"],gap+32*unit,y-6*unit,16*unit,YES);
  }
  if (!n) ComparisonTitle(c, report[@"note"],gap,gap,16*unit,YES);
  if (truncated) ComparisonTitle(c, @"Showing the first 64 changes",gap,gap,16*unit,YES);
  return SaveCanvas(c,out,error);
}

static ShatterOp const Compare = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSDictionary *areas = input[@"areas"];
  if (areas && (![areas isKindOfClass:NSDictionary.class] || areas.count > 32))
    return ShatterFail(error, @"usage", @"Give up to 32 named areas.");
  NSArray *names = areas.allKeys;
  size_t areaCount = names.count;
  CGImageRef a = Pixels(input[@"left"], error);
  if (!a) return nil;
  CGImageRef b = Pixels(input[@"right"], error);
  if (!b) { CGImageRelease(a); return nil; }
  if (input[@"report"]) {
    NSDictionary *saved = ComparisonReport(a,b,input[@"report"],input[@"out"],error);
    CGImageRelease(a);
    CGImageRelease(b);
    return saved;
  }
  size_t aw = CGImageGetWidth(a), ah = CGImageGetHeight(a), bw = CGImageGetWidth(b), bh = CGImageGetHeight(b);
  size_t w = MAX(aw,bw), h = MAX(ah,bh);
  BOOL check = [input[@"check"] boolValue];
  BOOL onlyAreas = areaCount && [input[@"only_areas"] boolValue];
  BOOL explain = [input[@"explain"] boolValue];
  Extent regions[32];
  size_t differences[32] = {0};
  for (size_t i = 0; i < areaCount; i++) {
    regions[i] = ClipArea(areas[names[i]], w, h);
    if ((check || onlyAreas) && (regions[i].x == w || regions[i].y == h)) {
      CGImageRelease(a);
      CGImageRelease(b);
      return ShatterFail(error, @"usage", @"Each named area needs to intersect the picture.");
    }
  }
  BOOL extended = check && ExtendedComparison(a, b);
  CGContextRef left = Canvas(w,h,error), right = left ? Canvas(w,h,error) : NULL;
  if (right) {
    CGContextDrawImage(left, CGRectMake(0,h-ah,aw,ah), a);
    CGContextDrawImage(right, CGRectMake(0,h-bh,bw,bh), b);
  }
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
  NSMutableData *mask = (onlyAreas || [input[@"skip"] count]) ? [NSMutableData dataWithLength:w*h] : nil;
  uint8_t *excluded = mask.mutableBytes;
  if (onlyAreas) {
    memset(excluded, 1, w*h);
    for (size_t i = 0; i < areaCount; i++) MaskArea(excluded, w, regions[i], 0);
  }
  for (NSDictionary *box in input[@"skip"]) MaskArea(excluded, w, ClipArea(box,w,h), 1);
  size_t step = MAX(12, (MAX(w,h)+95)/96);
  size_t cols = (w+step-1)/step;
  NSMutableData *cells = explain ? nil : [NSMutableData dataWithLength:sizeof(Extent)*cols*((h+step-1)/step)];
  Extent *bounds = cells.mutableBytes;
  BOOL draw = input[@"out"] != nil;
  BOOL wholeRows = !draw && !excluded && !extended && aw == bw && ah == bh && tolerance >= 0;
  float limit = tolerance / 255.0f + 0.000001f;
  for (size_t y = 0; y < h; y++) {
    if (extended && !(y % stripRows)) {
      DrawComparisonStrip(stripA, a, y);
      DrawComparisonStrip(stripB, b, y);
    }
    if (wholeRows && !memcmp(p, q, w * 4)) {
      count += w;
      p += w * 4;
      q += w * 4;
      continue;
    }
    for (size_t x = 0; x < w; x++, p += 4, q += 4) {
      BOOL inA = x < aw && y < ah, inB = x < bw && y < bh;
      BOOL diff = NO;
      if ((inA || inB) && (!excluded || !excluded[y*w+x])) {
        count++;
        if (extended && inA && inB) {
          size_t offset = ((y % stripRows) * w + x) * 4;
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
        if (bounds) IncludePixel(&bounds[(y/step)*cols+x/step], x, y);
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
  }
  if (extended) {
    CGContextRelease(stripA);
    CGContextRelease(stripB);
    CGImageRelease(a);
    CGImageRelease(b);
  }
  NSDictionary *alignment = nil;
  if (explain && changed) {
    alignment = AlignedPixels(left,right,(int)aw,(int)ah,(int)bw,(int)bh,excluded,tolerance,error);
    if (!alignment) { CGContextRelease(left); CGContextRelease(right); return nil; }
  }
  CGContextRelease(right);
  NSMutableDictionary *result = [@{@"changed": @NO, @"different": @(changed), @"matching": @(count - changed), @"pixels": @(count),
                                    @"equal": @((BOOL)(changed == 0)), @"similarity": @(count ? 1.0 - (double)changed/count : 1.0),
                                    @"w": @(w), @"h": @(h)} mutableCopy];
  if (alignment) [result addEntriesFromDictionary:alignment];
  else result[@"tiles"] = ChangedTiles(cells,nil);
  if (explain || (check && (aw != bw || ah != bh))) {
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
};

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

static ShatterOp const Exchange = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"], *stage = input[@"stage"];
  NSDictionary *before = input[@"before"], *after = input[@"after"];
  if (!Matches(stage, after, YES) || !Matches(path, before, YES) ||
      renamex_np(stage.fileSystemRepresentation, path.fileSystemRepresentation, RENAME_SWAP)) {
    return ShatterFail(error, @"conflict", @"The saved copy could not be replaced.");
  }
  if (!Matches(stage, before, NO)) {
    if (Matches(path, after, NO)) renamex_np(stage.fileSystemRepresentation, path.fileSystemRepresentation, RENAME_SWAP);
    return ShatterFail(error, @"conflict", @"The saved copy changed.");
  }
  unlink(stage.fileSystemRepresentation);
  return @{@"changed":@YES};
};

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
  uint64_t budget = MIN([input[@"wait_ns"] unsignedLongLongValue], 300 * NSEC_PER_SEC);
  uint64_t deadline = budget ? clock_gettime_nsec_np(CLOCK_UPTIME_RAW) + budget : 0;
  NSString *path = input[file == 2 ? @"right" : @"path"];
  if (!ShatterPath(path) || !path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute file path.");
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
    return ShatterFail(error, @"usage", @"Choose a regular file.");
  }
  ChecksumContext ctx;
  ChecksumStart(&ctx, kind);
  uint8_t block[32768];
  uint64_t bytes = 0, length = before.st_size, next = 0;
  while (bytes < length) {
    if (bytes >= next) {
      if (deadline && clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= deadline) {
        close(fd);
        return ShatterFail(error, @"timeout", @"The file took too long to read.");
      }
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
  if (status != 0) return ShatterFail(error, @"failed", @"Could not check the file after reading it.");
  if (bytes != length || after.st_size != before.st_size ||
      after.st_mtimespec.tv_sec != before.st_mtimespec.tv_sec ||
      after.st_mtimespec.tv_nsec != before.st_mtimespec.tv_nsec) {
    return ShatterFail(error, @"conflict", @"The file changed while Shatter was hashing it.");
  }
  if (!HashCheckpoint(job, input, file, bytes, length)) return ShatterFail(error, @"refused", @"The hash was canceled.");
  NSString *hex = ChecksumFinish(&ctx, kind);
  if (stamp) {
    if (before.st_nlink != 1 || ![Instant(before.st_ctimespec) isEqual:Instant(after.st_ctimespec)]) {
      return ShatterFail(error, @"conflict", @"The saved copy changed or has another link.");
    }
    return @{@"stamp":@{@"sha256":hex, @"bytes":@(bytes), @"modified":Instant(after.st_mtimespec),
                        @"identity":Identity(after)}, @"ctime":Instant(after.st_ctimespec)};
  }
  return @{algorithm: hex, @"bytes": @(bytes)};
}

static ShatterOp const HashFiles = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *algorithm = input[@"algorithm"] ?: @"sha256";
  if (![algorithm isKindOfClass:NSString.class] || (input[@"right"] && !ShatterPath(input[@"right"])) ||
      (input[@"client"] && ![input[@"client"] isKindOfClass:NSNumber.class]) ||
      (input[@"wait_ns"] && ![input[@"wait_ns"] isKindOfClass:NSNumber.class])) {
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
};

static ShatterOp const Colour = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  CGFloat r, g, b, a = 1;
  if (input[@"path"]) {
    CGImageRef image = Pixels(input[@"path"], error);
    if (!image) return nil;
    NSUInteger x = [input[@"x"] unsignedIntegerValue], y = [input[@"y"] unsignedIntegerValue];
    if (x >= CGImageGetWidth(image) || y >= CGImageGetHeight(image)) {
      CGImageRelease(image);
      return ShatterFail(error, @"usage", @"Choose a pixel inside the picture.");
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
      return ShatterFail(error, @"usage", @"Give a color like #12AB34 or #12AB34FF.");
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
};

static NSDictionary *Counters(ShatterError error) {
  struct ifaddrs *addresses;
  if (getifaddrs(&addresses)) return ShatterFail(error, @"failed", @"Could not read network counters.");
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

static ShatterOp const DisplayTool = ^NSDictionary *(NSDictionary *input, ShatterError error) {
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
  if (front && current) return ShatterFail(error, @"busy", @"Stop the current display tool first.");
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
  if (!screen && !fixed && (!halo || front)) return ShatterFail(error, @"not-found", @"Choose a display from displays.");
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
};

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
  if (!mask.allInstances.count) return ShatterFail(error, @"not-found", @"Vision found no foreground subject.");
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
  CGRect box = ShatterRect(input);
  CGRect dest = CGRectMake([input[@"x2"] doubleValue], h-[input[@"y2"] doubleValue]-box.size.height, box.size.width, box.size.height);
  CGRect bounds = CGRectMake(0,0,w,h);
  if (CGRectIsEmpty(box) || !CGRectContainsRect(bounds,box) || !CGRectContainsRect(bounds,dest)) {
    return ShatterFail(error, @"usage", @"Keep both rectangles inside the picture.");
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

static ShatterOp const PictureLinks = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"];
  if (!ShatterPath(path) || !path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute picture path.");
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!source) {
    return ShatterFail(error, @"failed", @"ImageIO could not read this picture.");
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
};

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
      return ShatterFail(error, @"failed", @"The browser could not open the link.");
    }
    return @{@"changed": @YES};
  });
  ShatterRegisterMain(@"display.tool", DisplayTool);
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
  ShatterRegister(@"file.hash", HashFiles);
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
    return ShatterFail(error, @"failed", @"The dates or Finder tags could not be kept.");
  });
  ShatterRegister(@"saved.exchange", Exchange);
  ShatterRegister(@"saved.schedule", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
      ShatterEmit(@"saved.ready", input);
    });
    return @{};
  });
  ShatterRegister(@"color.convert", Colour);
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
  ShatterRegister(@"file.metadata.links", PictureLinks);
  ShatterRegister(@"image.combine", Combine);
  ShatterRegister(@"image.split", Split);
  ShatterRegister(@"image.publish-folder", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *from = input[@"from"], *out = input[@"out"];
    if (![from isKindOfClass:NSString.class] || ![out isKindOfClass:NSString.class] ||
        !from.isAbsolutePath || !out.isAbsolutePath) {
      return ShatterFail(error, @"usage", @"Give absolute paths for the staged and final folders.");
    }
    if (ShatterPublish(AT_FDCWD, from.fileSystemRepresentation, AT_FDCWD, out.fileSystemRepresentation)) return @{@"changed": @YES};
    if (errno == EEXIST) *error = ShatterRefusal(@"conflict", @"Choose a new folder.");
    else *error = ShatterRefusal(@"failed", @"Could not publish the output folder.");
    return nil;
  });
  ShatterRegister(@"image.compare", Compare);
}
