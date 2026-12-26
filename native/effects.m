#import "effects-color.h"
#import <CoreText/CoreText.h>
#import <CoreImage/CIFilterBuiltins.h>

#define N(Key, Low, High, Default) @Key: @ {@"kind":@"number", @"min":@Low, @"max":@High, @"default":@Default}
#define I(Key, Low, High, Default) @Key: @ {@"kind":@"integer", @"min":@Low, @"max":@High, @"default":@Default}
#define C(Key, Default) @Key: @ {@"kind":@"color", @"default":@Default}
#define S(Key, Default, Limit) @Key: @ {@"kind":@"string", @"default":@Default, @"max":@Limit}
#define P(Key) @Key: @ {@"kind":@"path", @"required":@YES}
#define B(Key, Default) @Key: @ {@"kind":@"boolean", @"default":@Default}
#define A(Key, Kind, ...) @Key: @ {@"kind":@Kind, @"default":@ __VA_ARGS__}
#define E(Kind, Group, ...) @ {@"kind":@Kind, @"group":@Group, @"settings":@ {B("enabled", YES), A("region", "area", []), S("label", "", 80), __VA_ARGS__}}

static NSArray *Catalog(void) {
  static NSArray *catalog;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSDictionary *position = @{@"kind":@"string", @"max":@12, @"default":@"bottom-right",
      @"choices":@[@"top-left", @"top", @"top-right", @"left", @"center", @"right", @"bottom-left", @"bottom", @"bottom-right"]};
    catalog = @[
      E("background", "draw", C("color", "#EFC87D")),
      E("background-image", "draw", P("path"), N("opacity", 0, 1, 0.9)),
      E("border", "draw", I("size", 0, 2048, 12), C("color", "#F5B942")),
      E("checkerboard", "draw", I("size", 1, 1024, 20), C("color", "#262D46"), C("other", "#454F70"), N("opacity", 0, 1, 0.45)),
      E("particles", "draw", I("count", 0, 2000, 35), I("size", 1, 256, 6), I("seed", 0, 2147483647, 24), I("bleed", 0, 512, 0), C("color", "#FFDE8AC0")),
      E("watermark-text", "draw", S("text", "Shatter", 4096), @"position":position, N("degrees", -360, 360, 0), N("opacity", 0, 1, 1), I("size", 1, 1024, 34), I("margin", 0, 2048, 10), C("color", "#FFFFFFFF")),
      E("random-watermark", "draw", A("assets", "assets", []), S("folder", "", 4096), I("seed", 0, 2147483647, 24),
        @"position":position, N("degrees", -360, 360, 0), N("scale", 0.01, 1, 0.3), N("opacity", 0, 1, 0.75), I("margin", 0, 2048, 12)),
      E("scatter-images", "draw", A("assets", "assets", []), S("folder", "", 4096), I("seed", 0, 2147483647, 24),
        I("count", 1, 64, 12), N("scale", 0.01, 1, 0.15), N("opacity", 0, 1, 0.8)),
      E("watermark-image", "draw", P("path"), @"position":position, N("degrees", -360, 360, 0), N("scale", 0.01, 1, 0.3), N("opacity", 0, 1, 0.75), I("margin", 0, 2048, 12)),
      E("auto-crop", "geometry", N("tolerance", 0, 1, 0.02), B("transparent", YES), I("padding", 0, 2048, 0)),
      E("canvas", "geometry", I("width", 0, 32768, 0), I("height", 0, 32768, 0), I("pad", 0, 2048, 24), C("color", "#39415A")),
      E("crop", "geometry", I("x", 0, 32768, 0), I("y", 0, 32768, 0), I("width", 0, 32768, 0), I("height", 0, 32768, 0)),
      E("flip", "geometry", B("horizontal", YES), B("vertical", NO)),
      E("force-proportions", "geometry", I("width", 1, 32768, 1), I("height", 1, 32768, 1), C("color", "#161C2D00")),
      E("resize", "geometry", I("width", 0, 32768, 320), I("height", 0, 32768, 0)),
      E("rotate", "geometry", N("degrees", -360, 360, 18)),
      E("rounded-corners", "geometry", N("radius", 0, 4096, 36)),
      E("scale", "geometry", N("x", 0.01, 16, 0.66), N("y", 0.01, 16, 0.66)),
      E("skew", "geometry", N("x", -2, 2, 0.35), N("y", -2, 2, 0)),
      E("opacity", "color", N("amount", 0, 1, 0.48)),
      E("brightness", "color", N("amount", -1, 1, 0.22)),
      E("contrast", "color", N("amount", 0, 4, 1.5)),
      E("gamma", "color", N("amount", 0.1, 8, 0.6)),
      E("levels", "color", N("black-point", 0, 1, 0), N("white-point", 0, 1, 1), N("gamma", 0.1, 8, 1)),
      E("auto-contrast", "color"),
      E("color-balance", "color", N("red", -0.25, 0.25, 0), N("green", -0.25, 0.25, 0), N("blue", -0.25, 0.25, 0)),
      E("selective-color", "color", C("source-color", "#CC4A28"), N("tolerance", 0.01, 1, 0.35),
        N("red", -0.25, 0.25, 0), N("green", -0.25, 0.25, 0), N("blue", -0.25, 0.25, 0)),
      E("palette", "color", I("colors", 2, 16, 2), C("dark-color", "#162C3A"), C("light-color", "#F1D17D")),
      E("curves", "adjust", A("points", "curve", [@[@0,@0], @[@0.25,@0.13], @[@0.5,@0.5], @[@0.75,@0.87], @[@1,@1]])),
      E("exposure", "adjust", N("ev", -8, 8, 0.7)),
      E("vibrance", "adjust", N("amount", -1, 1, 0.6)),
      E("photo-filter", "adjust", C("color", "#FFA566"), N("amount", 0, 1, 0.45)),
      E("channel-mixer", "adjust", A("red", "weights", [@0.7,@0.3,@0]), A("green", "weights", [@0,@1,@0]), A("blue", "weights", [@0,@0,@1])),
      E("lookup-table", "adjust", P("path")),
      E("threshold", "adjust", N("level", 0, 1, 0.5)),
      E("gradient-map", "adjust", A("stops", "stops", [@[@0,@"#182849"], @[@0.48,@"#A03D83"], @[@1,@"#F9DF90"]]),
        B("reverse", NO), @"space":@{@"kind":@"string", @"max":@11, @"default":@"srgb", @"choices":@[@"srgb",@"linear-srgb"]},
        @"blend":@{@"kind":@"string", @"max":@8, @"default":@"normal", @"choices":@[@"normal",@"multiply",@"screen",@"overlay"]}),
      E("shadows-highlights", "adjust", N("shadows", -1, 1, 0.55), N("highlights", 0, 1, 0.75), N("radius", 0, 250, 15)),
      E("hdr-toning", "adjust", N("shadows", -1, 1, 0.8), N("highlights", 0, 1, 0.55), N("radius", 0, 250, 40), N("vibrance", -1, 1, 0.25)),
      E("match-color", "adjust", P("path"), N("amount", 0, 1, 0.8)),
      E("equalize", "adjust"),
      E("auto-tone", "adjust"),
      E("auto-color", "adjust"),
      E("crt", "finish", N("amount", 0, 1, 0.36), I("spacing", 2, 32, 4)),
      E("tile", "finish", I("columns", 1, 16, 2), I("rows", 1, 16, 2)),
      E("slice", "finish", I("height", 1, 1024, 25), I("offset", 0, 2048, 35), I("seed", 0, 2147483647, 12)),
      E("pixelated-border", "finish", I("size", 0, 2048, 20), I("block", 1, 512, 12)),
      E("multicolor-border", "finish", I("size", 0, 512, 8), A("colors", "colors", [@"#182849",@"#A03D83",@"#F9DF90"])),
      E("hue", "color", N("degrees", -360, 360, 110)),
      E("saturation", "color", N("amount", 0, 4, 1.8)),
      E("grayscale", "color"),
      E("sepia", "color", N("amount", 0, 1, 0.85)),
      E("invert", "color"),
      E("replace-color", "color", C("source-color", "#202840"), C("target-color", "#A62768"), N("tolerance", 0.01, 1, 0.17)),
      E("blur", "filter", N("radius", 0, 100, 7)),
      E("color-depth", "filter", I("levels", 2, 256, 4)),
      E("edge-detection", "filter", N("intensity", 0, 10, 3)),
      E("emboss", "filter", N("amount", 0, 4, 1)),
      E("glow", "filter", N("radius", 0, 100, 12), C("color", "#F3CB6ED9")),
      E("outline", "filter", N("size", 0, 100, 6), C("color", "#FFE08A")),
      E("pixelate", "filter", N("size", 1, 512, 16)),
      E("reflection", "filter", N("fraction", 0.01, 1, 0.45), N("opacity", 0, 1, 0.55), I("gap", 0, 1024, 6)),
      E("rgb-split", "filter", I("offset", 0, 100, 8)),
      E("shadow", "filter", N("radius", 0, 100, 15), I("x", -512, 512, 10), I("y", -512, 512, 14), C("color", "#171A28B8")),
      E("sharpen", "filter", N("amount", 0, 2, 1)),
      E("smooth", "filter", N("noise", 0, 0.1, 0.04), N("sharpness", 0, 2, 0.3)),
      E("torn-edge", "filter", N("depth", 0, 512, 20), I("spacing", 2, 1024, 27), I("seed", 0, 2147483647, 42)),
      E("wave-edge", "filter", N("depth", 0, 512, 18), I("spacing", 2, 1024, 65))
    ];
  });
  return catalog;
}

static NSDictionary *Specs(void) {
  static NSDictionary *specs;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSMutableDictionary *byKind = [NSMutableDictionary dictionary];
    for (NSDictionary *spec in Catalog()) byKind[spec[@"kind"]] = spec;
    specs = [byKind copy];
  });
  return specs;
}

static BOOL Fits(CGRect bounds) {
  return !CGRectIsInfinite(bounds) && !CGRectIsEmpty(bounds) &&
    bounds.size.width <= 32768 && bounds.size.height <= 32768 &&
    bounds.size.width * bounds.size.height <= 67108864;
}

static CIContext *Renderer(void) {
  static CIContext *context;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    context = [CIContext contextWithOptions:@{kCIContextWorkingColorSpace:(__bridge id)space,
                                              kCIContextOutputColorSpace:(__bridge id)space,
                                              kCIContextCacheIntermediates:@NO}];
    CGColorSpaceRelease(space);
  });
  return context;
}

static CGContextRef Canvas(CGRect bounds) {
  if (!Fits(bounds)) return NULL;
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef canvas = CGBitmapContextCreate(NULL, bounds.size.width, bounds.size.height, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (canvas) CGContextSetInterpolationQuality(canvas, kCGInterpolationHigh);
  return canvas;
}

static CIImage *Filter(NSString *name, NSDictionary *inputs) {
  return [CIFilter filterWithName:name withInputParameters:inputs].outputImage;
}

static CIImage *Shift(CIImage *image, CGFloat x, CGFloat y) {
  return [image imageByApplyingTransform:CGAffineTransformMakeTranslation(x, y)];
}

static CIImage *Origin(CIImage *image) {
  CGRect extent = image.extent;
  return Shift(image, -extent.origin.x, -extent.origin.y);
}

static CIColor *Color(NSString *text) {
  unsigned int hex = 0;
  if (![text isKindOfClass:NSString.class] || ![text hasPrefix:@"#"] || (text.length != 7 && text.length != 9)) return nil;
  NSScanner *scanner = [NSScanner scannerWithString:[text substringFromIndex:1]];
  if (![scanner scanHexInt:&hex] || !scanner.isAtEnd) return nil;
  if (text.length == 7) hex = (hex << 8) | 255;
  return [CIColor colorWithRed:((hex >> 24) & 255) / 255.0 green:((hex >> 16) & 255) / 255.0
                         blue:((hex >> 8) & 255) / 255.0 alpha:(hex & 255) / 255.0];
}

static CIImage *Flat(CIColor *color, CGRect bounds) {
  return [[CIImage imageWithColor:color] imageByCroppingToRect:bounds];
}

static CIImage *Alpha(CIImage *image, NSNumber *opacity) {
  return Filter(@"CIColorMatrix", @{kCIInputImageKey:image, @"inputAVector":[CIVector vectorWithX:0 Y:0 Z:0 W:opacity.doubleValue]});
}

typedef CIImage *(^EffectPictures)(NSString *path, BOOL colorReference, ShatterError error);

static EffectPictures Pictures(NSUInteger used) {
  NSMutableDictionary *images = [NSMutableDictionary dictionary];
  __block NSUInteger remaining = 134217728 - used;
  return ^CIImage *(NSString *path, BOOL colorReference, ShatterError error) {
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath)
      return ShatterFail(error, @"usage", @"Give an absolute picture path.");
    NSString *limit = @"Choose a picture of at most 64 megapixels and 32768 pixels on either side.";
    NSArray *entry = images[path];
    if (!entry) {
      CGImageSourceRef source = ShatterOpenPicture(path, NULL, error);
      if (!source) return nil;
      @try {
        NSDictionary *info = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
        NSUInteger w = [info[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
        NSUInteger h = [info[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
        if (!colorReference && !Fits(CGRectMake(0, 0, w, h))) return ShatterFail(error, @"refused", limit);
        if (w * h > remaining)
          return ShatterFail(error, @"refused", @"Use smaller pictures. The original and distinct effect pictures must fit in 128 megapixels together.");
        remaining -= w * h;
        NSDictionary *options = @{(__bridge NSString *)kCGImageSourceShouldCache:@YES};
        id image = CFBridgingRelease(CGImageSourceCreateImageAtIndex(source, 0, (__bridge CFDictionaryRef)options));
        if (!image) return ShatterFail(error, @"failed", @"Could not read the picture.");
        entry = @[image, info[(__bridge NSString *)kCGImagePropertyOrientation] ?: @1];
        images[path] = entry;
      } @finally {
        CFRelease(source);
      }
    }
    CGImageRef image = (__bridge CGImageRef)entry[0];
    if (!colorReference && !Fits(CGRectMake(0, 0, CGImageGetWidth(image), CGImageGetHeight(image))))
      return ShatterFail(error, @"refused", limit);
    CGImageRef layer = CGImageCreateCopy(image);
    if (!layer) return ShatterFail(error, @"failed", @"Could not prepare the effect picture.");
    CIImage *result = Origin(ShatterOrientedImage(layer, [entry[1] intValue]));
    CGImageRelease(layer);
    return result;
  };
}

static CIImage *Sized(CIImage *image, CGFloat width, CGFloat height) {
  CGRect size = CGRectMake(0, 0, MAX(1, round(width)), MAX(1, round(height)));
  if (!Fits(size)) return nil;
  CGFloat x = size.size.width / image.extent.size.width, y = size.size.height / image.extent.size.height;
  return [Filter(@"CILanczosScaleTransform", @{kCIInputImageKey:[image imageByClampingToExtent], kCIInputScaleKey:@(y), kCIInputAspectRatioKey:@(x / y)})
      imageByCroppingToRect:size];
}

static CGRect Inside(CGRect picture, CGRect cell, BOOL enlarge) {
  CGFloat scale = MIN(cell.size.width / picture.size.width, cell.size.height / picture.size.height);
  if (!enlarge) scale = MIN(1, scale);
  CGFloat w = picture.size.width * scale, h = picture.size.height * scale;
  return CGRectMake(CGRectGetMidX(cell) - w / 2, CGRectGetMidY(cell) - h / 2, w, h);
}

static CGAffineTransform Watermark(CGRect ink, CGSize bounds, NSDictionary *settings) {
  CGFloat margin = [settings[@"margin"] doubleValue];
  NSString *anchor = settings[@"position"];
  CGAffineTransform t = CGAffineTransformMakeRotation(-[settings[@"degrees"] doubleValue] * M_PI / 180);
  if (fabs(t.a) < 1e-10) t.a = t.d = 0;
  if (fabs(t.b) < 1e-10) t.b = t.c = 0;
  CGRect frame = CGRectApplyAffineTransform(ink, t);
  CGFloat dx = bounds.width - frame.size.width, dy = bounds.height - frame.size.height;
  CGFloat x = [anchor hasSuffix:@"left"] ? MIN(dx, margin) : [anchor hasSuffix:@"right"] ? MAX(0, dx - margin) : dx / 2;
  CGFloat y = [anchor hasPrefix:@"top"] ? MAX(0, dy - margin) : [anchor hasPrefix:@"bottom"] ? MIN(dy, margin) : dy / 2;
  t.tx = round(x - frame.origin.x);
  t.ty = round(y - frame.origin.y);
  return t;
}

static void Text(CGContextRef canvas, NSString *string, CGFloat x, CGFloat y, CGFloat size, CIColor *color, CGFloat right, NSDictionary *settings) {
  CTFontRef font = CTFontCreateWithName(CFSTR("HelveticaNeue-Bold"), size, NULL);
  CGColorRef ink = CGColorCreateGenericRGB(color.red, color.green, color.blue, color.alpha);
  NSDictionary *attributes = @{(__bridge NSString *)kCTFontAttributeName:(__bridge id)font,
                                (__bridge NSString *)kCTForegroundColorAttributeName:(__bridge id)ink};
  NSAttributedString *text = [[NSAttributedString alloc] initWithString:string attributes:attributes];
  CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text);
  CGFloat width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
  CGContextSaveGState(canvas);
  CGContextSetTextMatrix(canvas, CGAffineTransformIdentity);
  if (settings) CGContextSetAlpha(canvas, [settings[@"opacity"] doubleValue]);
  if (settings && (![settings[@"position"] isEqual:@"bottom-right"] || [settings[@"degrees"] doubleValue] != 0)) {
    CGRect box = CTLineGetBoundsWithOptions(line, kCTLineBoundsUseGlyphPathBounds);
    CGSize bounds = CGSizeMake(CGBitmapContextGetWidth(canvas), CGBitmapContextGetHeight(canvas));
    if (!CGRectIsEmpty(box)) CGContextConcatCTM(canvas, Watermark(box, bounds, settings));
    CGContextSetTextPosition(canvas, 0, 0);
  } else {
    CGContextSetTextPosition(canvas, right > 0 ? MAX(x, right - width) : x, y);
  }
  CTLineDraw(line, canvas);
  CGContextRestoreGState(canvas);
  CFRelease(line);
  CFRelease(font);
  CGColorRelease(ink);
}

static uint32_t Next(uint32_t *seed) {
  *seed = *seed * 1664525u + 1013904223u;
  return *seed;
}

static CIImage *Drawing(CIImage *image, NSString *kind, NSDictionary *settings) {
  CGRect bounds = image.extent;
  CGFloat bleed = [settings[@"bleed"] doubleValue];
  CGRect outer = CGRectInset(bounds, -bleed, -bleed);
  CGContextRef canvas = Canvas(outer);
  if (!canvas) return nil;
  CGContextTranslateCTM(canvas, bleed, bleed);
  CIColor *color = Color(settings[@"color"]);
  if ([kind isEqual:@"watermark-text"]) {
    CGFloat margin = [settings[@"margin"] doubleValue];
    Text(canvas, settings[@"text"], margin, margin, [settings[@"size"] doubleValue], color, bounds.size.width - margin, settings);
  } else {
    uint32_t seed = [settings[@"seed"] unsignedIntValue];
    CGFloat radius = [settings[@"size"] doubleValue];
    CGContextSetRGBFillColor(canvas, color.red, color.green, color.blue, color.alpha);
    for (NSInteger i = 0; i < [settings[@"count"] integerValue]; i++) {
      CGFloat x = Next(&seed) / (double)UINT32_MAX, y = Next(&seed) / (double)UINT32_MAX;
      CGFloat size = radius * (0.35 + 0.65 * Next(&seed) / (double)UINT32_MAX);
      CGContextFillEllipseInRect(canvas, CGRectMake(x * bounds.size.width - size, y * bounds.size.height - size, size * 2, size * 2));
    }
  }
  CGImageRef pixels = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  if (!pixels) return nil;
  CIImage *layer = [CIImage imageWithCGImage:pixels];
  CGImageRelease(pixels);
  return [layer imageByCompositingOverImage:Shift(image, bleed, bleed)];
}

static CIImage *Trim(CIImage *image, NSDictionary *settings) {
  CGRect bounds = image.extent;
  CGContextRef canvas = Canvas(bounds);
  if (!canvas) return nil;
  CGImageRef pixels = [Renderer() createCGImage:image fromRect:bounds];
  if (!pixels) {
    CGContextRelease(canvas);
    return nil;
  }
  CGContextDrawImage(canvas, bounds, pixels);
  CGImageRelease(pixels);
  size_t w = bounds.size.width, h = bounds.size.height, stride = CGBitmapContextGetBytesPerRow(canvas);
  const uint8_t *bytes = CGBitmapContextGetData(canvas);
  int tolerance = round([settings[@"tolerance"] doubleValue] * 255);
  BOOL transparent = [settings[@"transparent"] boolValue];
  size_t left = w, right = 0, top = h, bottom = 0;
  for (size_t y = 0; y < h; y++) {
    const uint8_t *row = bytes + y * stride;
    for (size_t x = 0; x < w; x++, row += 4) {
      BOOL inside = transparent ? row[3] > tolerance :
        abs(row[0] - bytes[0]) > tolerance || abs(row[1] - bytes[1]) > tolerance ||
        abs(row[2] - bytes[2]) > tolerance || abs(row[3] - bytes[3]) > tolerance;
      if (!inside) continue;
      left = MIN(left, x);
      right = MAX(right, x);
      top = MIN(top, y);
      bottom = MAX(bottom, y);
    }
  }
  CGContextRelease(canvas);
  if (left == w) return image;
  CGRect kept = CGRectMake(left, h - bottom - 1, right - left + 1, bottom - top + 1);
  CGFloat pad = [settings[@"padding"] doubleValue];
  kept = CGRectIntersection(bounds, CGRectInset(kept, -pad, -pad));
  return Origin([image imageByCroppingToRect:kept]);
}

static CIImage *Mask(CIImage *image, CIImage *alpha) {
  return Filter(@"CISourceInCompositing", @{kCIInputImageKey:image, kCIInputBackgroundImageKey:alpha});
}

static CIImage *CutEdges(CIImage *image, NSString *kind, NSDictionary *settings) {
  CGRect bounds = image.extent;
  CGFloat w = bounds.size.width, h = bounds.size.height;
  CGFloat depth = MIN(MIN(w, h) / 3, [settings[@"depth"] doubleValue]);
  if (depth == 0) return image;
  BOOL wave = [kind isEqual:@"wave-edge"];
  CGFloat spacing = [settings[@"spacing"] doubleValue];
  uint32_t seed = [settings[@"seed"] unsignedIntValue];
  CGContextRef canvas = Canvas(bounds);
  if (!canvas) return nil;
  CGPoint corners[] = {{depth, 0}, {w, depth}, {w - depth, h}, {0, h - depth}};
  CGVector directions[] = {{1, 0}, {0, 1}, {-1, 0}, {0, -1}};
  CGFloat lengths[] = {w - depth * 2, h - depth * 2, w - depth * 2, h - depth * 2};
  CGContextBeginPath(canvas);
  for (NSUInteger side = 0; side < 4; side++) {
    CGFloat length = lengths[side];
    NSUInteger count = MAX(2, ceil(length / (wave ? MAX(1, spacing / 10) : spacing)));
    CGVector along = directions[side];
    for (NSUInteger i = 0; i <= count; i++) {
      CGFloat distance = length * i / count;
      CGFloat inset = i == 0 || i == count ? depth : depth * (wave ? 0.5 - 0.5 * cos(distance * 2 * M_PI / spacing) : Next(&seed) / (double)UINT32_MAX);
      CGFloat x = corners[side].x + along.dx * distance - along.dy * inset;
      CGFloat y = corners[side].y + along.dy * distance + along.dx * inset;
      if (side == 0 && i == 0) CGContextMoveToPoint(canvas, x, y);
      else CGContextAddLineToPoint(canvas, x, y);
    }
  }
  CGContextClosePath(canvas);
  CGContextSetRGBFillColor(canvas, 1, 1, 1, 1);
  CGContextFillPath(canvas);
  CGImageRef pixels = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  if (!pixels) return nil;
  CIImage *alpha = [CIImage imageWithCGImage:pixels];
  CGImageRelease(pixels);
  return [Mask(image, alpha) imageByCroppingToRect:bounds];
}

static CIImage *Geometry(CIImage *image, NSString *kind, NSDictionary *s, ShatterError error) {
  CGRect bounds = image.extent;
  CGFloat w = bounds.size.width, h = bounds.size.height;
  CGFloat width = [s[@"width"] doubleValue], height = [s[@"height"] doubleValue];
  if ([kind isEqual:@"auto-crop"]) return Trim(image, s);
  if ([kind isEqual:@"crop"]) {
    CGFloat x = [s[@"x"] doubleValue], y = [s[@"y"] doubleValue];
    if (!width) width = w - x;
    if (!height) height = h - y;
    CGRect crop = CGRectMake(x, h - y - height, width, height);
    if (width <= 0 || height <= 0 || !CGRectContainsRect(bounds, crop)) {
      return ShatterFail(error, @"usage", @"Keep the effect crop inside the current picture.");
    }
    return Origin([image imageByCroppingToRect:crop]);
  }
  if ([kind isEqual:@"resize"]) return Sized(image, width ?: (height ? w * height / h : w), height ?: (width ? h * width / w : h));
  if ([kind isEqual:@"scale"]) return Sized(image, w * [s[@"x"] doubleValue], h * [s[@"y"] doubleValue]);
  if ([kind isEqual:@"rounded-corners"]) {
    CGFloat radius = MIN([s[@"radius"] doubleValue], MIN(w, h) / 2);
    CIImage *shape = Filter(@"CIRoundedRectangleGenerator", @{@"inputExtent":[CIVector vectorWithCGRect:bounds], @"inputRadius":@(radius)});
    return [Mask(image, shape) imageByCroppingToRect:bounds];
  }
  if ([kind isEqual:@"canvas"] || [kind isEqual:@"force-proportions"]) {
    if ([kind isEqual:@"force-proportions"]) {
      CGFloat ratio = width / height;
      width = MAX(w, ceil(h * ratio));
      height = MAX(h, ceil(w / ratio));
    } else {
      CGFloat pad = [s[@"pad"] doubleValue];
      width = width ?: w + 2 * pad;
      height = height ?: h + 2 * pad;
    }
    CGRect frame = CGRectMake(0, 0, width, height);
    if (!Fits(frame)) return nil;
    CIImage *centered = Shift(image, floor((width - w) / 2), floor((height - h) / 2));
    return [[centered imageByCompositingOverImage:Flat(Color(s[@"color"]), frame)] imageByCroppingToRect:frame];
  }
  CGAffineTransform transform = CGAffineTransformIdentity;
  if ([kind isEqual:@"flip"]) {
    transform = CGAffineTransformMakeScale([s[@"horizontal"] boolValue] ? -1 : 1, [s[@"vertical"] boolValue] ? -1 : 1);
  } else if ([kind isEqual:@"rotate"]) {
    transform = CGAffineTransformMakeRotation(-[s[@"degrees"] doubleValue] * M_PI / 180);
    if (fabs(transform.a) < 1e-10) transform.a = transform.d = 0;
    if (fabs(transform.b) < 1e-10) transform.b = transform.c = 0;
  } else if ([kind isEqual:@"skew"]) {
    transform = CGAffineTransformMake(1, -[s[@"y"] doubleValue], -[s[@"x"] doubleValue], 1, 0, 0);
    if (fabs(transform.a * transform.d - transform.b * transform.c) < 1e-9) {
      return ShatterFail(error, @"usage", @"Choose skew factors that do not collapse the picture.");
    }
  }
  return Origin([image imageByApplyingTransform:transform]);
}

static CIImage *DrawEffect(CIImage *image, NSString *kind, NSDictionary *s, EffectPictures read, ShatterError error) {
  CGRect bounds = image.extent;
  if ([kind isEqual:@"border"]) {
    CGFloat pad = [s[@"size"] doubleValue];
    CGRect outer = CGRectInset(bounds, -pad, -pad);
    if (!Fits(outer)) return nil;
    CIImage *ink = Flat(Color(s[@"color"]), outer);
    CIImage *hole = Flat(CIColor.whiteColor, bounds);
    CIImage *frame = Filter(@"CISourceOutCompositing", @{kCIInputImageKey:ink, kCIInputBackgroundImageKey:hole});
    return Origin([image imageByCompositingOverImage:frame]);
  }
  if ([kind isEqual:@"background"]) return [image imageByCompositingOverImage:Flat(Color(s[@"color"]), bounds)];
  if ([kind isEqual:@"random-watermark"] || [kind isEqual:@"scatter-images"]) {
    NSArray *assets = s[@"assets"];
    if (!assets.count) return ShatterFail(error, @"usage", @"Choose a folder with pictures.");
    uint32_t seed = [s[@"seed"] unsignedIntValue];
    if ([kind isEqual:@"random-watermark"]) {
      NSMutableDictionary *chosen = [s mutableCopy];
      chosen[@"path"] = assets[Next(&seed) % assets.count][@"path"];
      return DrawEffect(image, @"watermark-image", chosen, read, error);
    }
    NSMutableDictionary *pictures = [NSMutableDictionary dictionary];
    CGSize max = CGSizeMake(bounds.size.width * [s[@"scale"] doubleValue], bounds.size.height * [s[@"scale"] doubleValue]);
    for (NSUInteger i = 0; i < [s[@"count"] unsignedIntegerValue]; i++) {
      NSString *path = assets[Next(&seed) % assets.count][@"path"];
      CIImage *layer = pictures[path];
      if (!layer) {
        layer = read(path, NO, error);
        if (!layer) return nil;
        CGRect frame = Inside(layer.extent, CGRectMake(0, 0, max.width, max.height), YES);
        layer = Sized(layer, frame.size.width, frame.size.height);
        if (!layer) return nil;
        layer = Alpha(layer, s[@"opacity"]);
        pictures[path] = layer;
      }
      CGFloat x = (bounds.size.width - layer.extent.size.width) * (Next(&seed) / (double)UINT32_MAX);
      CGFloat y = (bounds.size.height - layer.extent.size.height) * (Next(&seed) / (double)UINT32_MAX);
      image = [Shift(layer, round(x), round(y)) imageByCompositingOverImage:image];
    }
    return [image imageByCroppingToRect:bounds];
  }
  if ([kind isEqual:@"background-image"] || [kind isEqual:@"watermark-image"]) {
    CIImage *layer = read(s[@"path"], NO, error);
    if (!layer) return nil;
    if ([kind isEqual:@"background-image"]) {
      CGFloat zoom = MAX(bounds.size.width / layer.extent.size.width, bounds.size.height / layer.extent.size.height);
      layer = Sized(layer, layer.extent.size.width * zoom, layer.extent.size.height * zoom);
      if (!layer) return nil;
      layer = Shift(layer, (bounds.size.width - layer.extent.size.width) / 2, (bounds.size.height - layer.extent.size.height) / 2);
      return [[image imageByCompositingOverImage:Alpha(layer, s[@"opacity"])] imageByCroppingToRect:bounds];
    }
    CGRect cell = CGRectMake(0, 0, bounds.size.width * [s[@"scale"] doubleValue], bounds.size.height * [s[@"scale"] doubleValue]);
    CGRect frame = Inside(layer.extent, cell, YES);
    layer = Sized(layer, frame.size.width, frame.size.height);
    if (!layer) return nil;
    layer = [layer imageByApplyingTransform:Watermark(layer.extent, bounds.size, s)];
    return [[Alpha(layer, s[@"opacity"]) imageByCompositingOverImage:image] imageByCroppingToRect:bounds];
  }
  if ([kind isEqual:@"checkerboard"]) {
    CIImage *checker = Filter(@"CICheckerboardGenerator", @{@"inputColor0":Color(s[@"color"]), @"inputColor1":Color(s[@"other"]),
                                                            kCIInputWidthKey:s[@"size"], kCIInputSharpnessKey:@1});
    return [Alpha([checker imageByCroppingToRect:bounds], s[@"opacity"]) imageByCompositingOverImage:image];
  }
  return Drawing(image, kind, s);
}

static CIImage *Levels(CIImage *image, double black, double white, double gamma) {
  if (black == 0 && white == 1 && gamma == 1) return image;
  double scale = 1 / (white - black), bias = -black * scale;
  CIImage *mapped = Filter(@"CIColorMatrix", @{kCIInputImageKey:image,
    @"inputRVector":[CIVector vectorWithX:scale Y:0 Z:0 W:0],
    @"inputGVector":[CIVector vectorWithX:0 Y:scale Z:0 W:0],
    @"inputBVector":[CIVector vectorWithX:0 Y:0 Z:scale W:0],
    @"inputBiasVector":[CIVector vectorWithX:bias Y:bias Z:bias W:0]});
  mapped = Filter(@"CIColorClamp", @{kCIInputImageKey:mapped});
  return gamma == 1 ? mapped : Filter(@"CIGammaAdjust", @{kCIInputImageKey:mapped, @"inputPower":@(1 / gamma)});
}

static CIImage *AutoContrast(CIImage *image, ShatterError error) {
  CGRect extent = image.extent;
  size_t width = extent.size.width, height = extent.size.height;
  const size_t rows = 64;
  NSMutableData *strip = [NSMutableData dataWithLength:width * rows * 4];
  int low = 255, high = 0;
  for (size_t y = 0; y < height; y += rows) {
    @autoreleasepool {
      size_t count = MIN(rows, height - y);
      CIRenderDestination *target = [[CIRenderDestination alloc] initWithBitmapData:strip.mutableBytes
          width:width height:count bytesPerRow:width * 4 format:kCIFormatRGBA8];
      target.alphaMode = CIRenderDestinationAlphaUnpremultiplied;
      CGRect region = CGRectMake(extent.origin.x, extent.origin.y + y, width, count);
      NSError *cause = nil;
      CIRenderTask *task = [Renderer() startTaskToRender:image fromRect:region toDestination:target atPoint:CGPointZero error:&cause];
      if (!task || ![task waitUntilCompletedAndReturnError:&cause]) {
        return ShatterFail(error, @"failed", @"Could not measure the picture contrast.");
      }
      const uint8_t *pixel = strip.bytes;
      for (size_t i = 0; i < width * count; i++, pixel += 4) {
        if (pixel[3] == 0) continue;
        low = MIN(low, MIN(pixel[0], MIN(pixel[1], pixel[2])));
        high = MAX(high, MAX(pixel[0], MAX(pixel[1], pixel[2])));
      }
    }
    if (low == 0 && high == 255) return image;
  }
  return high > low ? Levels(image, low / 255.0, high / 255.0, 1) : image;
}

static CIVector *BalanceCurve(NSNumber *offset) {
  double gain = 4 * offset.doubleValue;
  return [CIVector vectorWithX:0 Y:1 + gain Z:-gain W:0];
}

static CIImage *ColorBalance(CIImage *image, NSDictionary *s) {
  return Filter(@"CIColorPolynomial", @{kCIInputImageKey:image,
    @"inputRedCoefficients":BalanceCurve(s[@"red"]),
    @"inputGreenCoefficients":BalanceCurve(s[@"green"]),
    @"inputBlueCoefficients":BalanceCurve(s[@"blue"])});
}

static CIImage *MatchColor(CIImage *image, NSString *kind, NSDictionary *s) {
  CIColor *from = Color(s[@"source-color"]), *to = Color(s[@"target-color"]);
  CGFloat tolerance = [s[@"tolerance"] doubleValue];
  double offsets[] = {[s[@"red"] doubleValue], [s[@"green"] doubleValue], [s[@"blue"] doubleValue]};
  BOOL replace = [kind isEqual:@"replace-color"];
  double replacements[] = {to.red, to.green, to.blue};
  const NSUInteger side = 32;
  NSMutableData *cube = [NSMutableData dataWithLength:side * side * side * 4 * sizeof(float)];
  float *output = cube.mutableBytes;
  for (NSUInteger b = 0; b < side; b++) {
    for (NSUInteger g = 0; g < side; g++) {
      for (NSUInteger r = 0; r < side; r++) {
        double channels[] = {r / (double)(side - 1), g / (double)(side - 1), b / (double)(side - 1)};
        double distance = hypot(hypot(channels[0] - from.red, channels[1] - from.green), channels[2] - from.blue);
        double weight = 1 - MIN(1, MAX(0, (distance - tolerance * 0.7) / (tolerance * 0.3)));
        for (NSUInteger k = 0; k < 3; k++) {
          double v = channels[k];
          double target = replace ? replacements[k] : v + 4 * offsets[k] * v * (1 - v);
          *output++ = v + (target - v) * weight;
        }
        *output++ = 1;
      }
    }
  }
  return Filter(@"CIColorCube", @{kCIInputImageKey:image, @"inputCubeDimension":@(side), @"inputCubeData":cube});
}

static CIImage *ColorEffect(CIImage *image, NSString *kind, NSDictionary *s, ShatterError error) {
  NSNumber *amount = s[@"amount"];
  if ([kind isEqual:@"opacity"]) return Alpha(image, amount);
  if ([kind isEqual:@"gamma"]) return Filter(@"CIGammaAdjust", @{kCIInputImageKey:image, @"inputPower":amount});
  if ([kind isEqual:@"hue"]) return Filter(@"CIHueAdjust", @{kCIInputImageKey:image, kCIInputAngleKey:@([s[@"degrees"] doubleValue] * M_PI / 180)});
  if ([kind isEqual:@"sepia"]) return Filter(@"CISepiaTone", @{kCIInputImageKey:image, kCIInputIntensityKey:amount});
  if ([kind isEqual:@"invert"]) return Filter(@"CIColorInvert", @{kCIInputImageKey:image});
  if ([kind isEqual:@"auto-contrast"]) return AutoContrast(image, error);
  if ([kind isEqual:@"levels"]) {
    double black = [s[@"black-point"] doubleValue], white = [s[@"white-point"] doubleValue];
    if (black >= white) return ShatterFail(error, @"usage", @"Keep the black point below the white point.");
    return Levels(image, black, white, [s[@"gamma"] doubleValue]);
  }
  if ([kind isEqual:@"palette"]) {
    CIImage *gray = Filter(@"CIColorControls", @{kCIInputImageKey:image, kCIInputSaturationKey:@0});
    CIImage *steps = Filter(@"CIColorPosterize", @{kCIInputImageKey:gray, @"inputLevels":s[@"colors"]});
    return Filter(@"CIFalseColor", @{kCIInputImageKey:steps,
      @"inputColor0":Color(s[@"dark-color"]), @"inputColor1":Color(s[@"light-color"])});
  }
  if ([kind isEqual:@"color-balance"]) return ColorBalance(image, s);
  if ([kind isEqual:@"replace-color"] || [kind isEqual:@"selective-color"]) return MatchColor(image, kind, s);
  NSString *input = @{@"contrast":kCIInputContrastKey, @"brightness":kCIInputBrightnessKey,
                      @"saturation":kCIInputSaturationKey, @"grayscale":kCIInputSaturationKey}[kind];
  return Filter(@"CIColorControls", @{kCIInputImageKey:image, input:amount ?: @0});
}

static CIImage *Halo(CIImage *image, NSString *kind, NSDictionary *s) {
  CGRect bounds = image.extent;
  BOOL outline = [kind isEqual:@"outline"];
  CGFloat radius = [s[outline ? @"size" : @"radius"] doubleValue];
  CGFloat x = [s[@"x"] doubleValue], y = -[s[@"y"] doubleValue];
  CGFloat pad = ceil(outline ? radius : radius * 3);
  CGRect outer = CGRectUnion(bounds, CGRectOffset(CGRectInset(bounds, -pad, -pad), x, y));
  if (!Fits(outer)) return nil;
  CIImage *alpha = Shift(image, x, y);
  if (radius > 0) {
    alpha = Filter(outline ? @"CIMorphologyMaximum" : @"CIGaussianBlur",
                   @{kCIInputImageKey:alpha, kCIInputRadiusKey:@(radius)});
  }
  CIImage *halo = Mask(Flat(Color(s[@"color"]), outer), alpha);
  return Origin([[image imageByCompositingOverImage:halo] imageByCroppingToRect:outer]);
}

static CIImage *Reflection(CIImage *image, NSDictionary *s) {
  CGRect bounds = image.extent;
  CGFloat h = MAX(1, round(bounds.size.height * [s[@"fraction"] doubleValue]));
  CGFloat gap = [s[@"gap"] doubleValue];
  CGRect pane = CGRectMake(0, -gap - h, bounds.size.width, h);
  CIImage *copy = Shift([image imageByApplyingTransform:CGAffineTransformMakeScale(1, -1)], 0, -gap);
  CIImage *fade = Filter(@"CILinearGradient", @{@"inputPoint0":[CIVector vectorWithX:0 Y:-gap],
    @"inputPoint1":[CIVector vectorWithX:0 Y:-gap - h], @"inputColor0":[CIColor colorWithRed:1 green:1 blue:1 alpha:[s[@"opacity"] doubleValue]],
    @"inputColor1":[CIColor colorWithRed:1 green:1 blue:1 alpha:0]});
  return Origin([image imageByCompositingOverImage:[Mask(copy, fade) imageByCroppingToRect:pane]]);
}

static CIImage *RGBSplit(CIImage *image, CGFloat offset) {
  CGRect bounds = image.extent;
  CIVector *zero = [CIVector vectorWithX:0 Y:0 Z:0 W:0];
  CIImage *red = Filter(@"CIColorMatrix", @{kCIInputImageKey:Shift(image, -offset, 0), @"inputGVector":zero, @"inputBVector":zero});
  CIImage *green = Filter(@"CIColorMatrix", @{kCIInputImageKey:image, @"inputRVector":zero, @"inputBVector":zero});
  CIImage *blue = Filter(@"CIColorMatrix", @{kCIInputImageKey:Shift(image, offset, 0), @"inputRVector":zero, @"inputGVector":zero});
  CIImage *mix = Filter(@"CIMaximumCompositing", @{kCIInputImageKey:red, kCIInputBackgroundImageKey:green});
  return [Filter(@"CIMaximumCompositing", @{kCIInputImageKey:blue, kCIInputBackgroundImageKey:mix}) imageByCroppingToRect:bounds];
}

static CIImage *FilterEffect(CIImage *image, NSString *kind, NSDictionary *s) {
  CGRect bounds = image.extent;
  if ([kind isEqual:@"shadow"] || [kind isEqual:@"glow"] || [kind isEqual:@"outline"]) return Halo(image, kind, s);
  if ([kind isEqual:@"reflection"]) return Reflection(image, s);
  if ([kind isEqual:@"rgb-split"]) return RGBSplit(image, [s[@"offset"] doubleValue]);
  if ([kind isEqual:@"torn-edge"] || [kind isEqual:@"wave-edge"]) return CutEdges(image, kind, s);
  if ([kind isEqual:@"emboss"]) {
    CGFloat a = [s[@"amount"] doubleValue];
    CGFloat weights[] = {-a, -a, 0, -a, 0, a, 0, a, a};
    CIImage *filtered = Filter(@"CIConvolutionRGB3X3", @{kCIInputImageKey:[image imageByClampingToExtent],
        @"inputWeights":[CIVector vectorWithValues:weights count:9], @"inputBias":@0.5});
    return [filtered imageByCroppingToRect:bounds];
  }
  if ([kind isEqual:@"smooth"]) {
    return [Filter(@"CINoiseReduction", @{kCIInputImageKey:image, @"inputNoiseLevel":s[@"noise"], kCIInputSharpnessKey:s[@"sharpness"]})
        imageByCroppingToRect:bounds];
  }
  NSArray *rule = @{@"blur":@[@"CIGaussianBlur", kCIInputRadiusKey, @"radius"],
    @"color-depth":@[@"CIColorPosterize", @"inputLevels", @"levels"], @"edge-detection":@[@"CIEdges", kCIInputIntensityKey, @"intensity"],
    @"pixelate":@[@"CIPixellate", kCIInputScaleKey, @"size"], @"sharpen":@[@"CISharpenLuminance", kCIInputSharpnessKey, @"amount"]}[kind];
  CIImage *input = [kind isEqual:@"blur"] || [kind isEqual:@"pixelate"] ? [image imageByClampingToExtent] : image;
  return [Filter(rule[0], @{kCIInputImageKey:input, rule[1]:s[rule[2]]}) imageByCroppingToRect:bounds];
}

static CIImage *Finish(CIImage *image, NSString *kind, NSDictionary *s, ShatterError error) {
  CGRect bounds = image.extent;
  CGFloat w = bounds.size.width, h = bounds.size.height;
  if ([kind isEqual:@"tile"]) {
    CGRect frame = CGRectMake(0, 0, w * [s[@"columns"] doubleValue], h * [s[@"rows"] doubleValue]);
    if (!Fits(frame)) return nil;
    CIFilter<CIAffineTile> *tile = [CIFilter affineTileFilter];
    tile.inputImage = image;
    tile.transform = CGAffineTransformIdentity;
    return [tile.outputImage imageByCroppingToRect:frame];
  }
  CGFloat size = [s[@"size"] doubleValue];
  if ([kind isEqual:@"multicolor-border"] || [kind isEqual:@"pixelated-border"]) {
    CGRect frame = CGRectInset(bounds, -size, -size);
    if ([kind isEqual:@"pixelated-border"]) {
      if (!Fits(frame)) return nil;
      CIImage *blocks = Filter(@"CIPixellate", @{kCIInputImageKey:[image imageByClampingToExtent], kCIInputScaleKey:s[@"block"]});
      CIImage *ring = Filter(@"CISourceOutCompositing", @{kCIInputImageKey:[blocks imageByCroppingToRect:frame],
        kCIInputBackgroundImageKey:Flat(CIColor.whiteColor, bounds)});
      return Origin([image imageByCompositingOverImage:ring]);
    }
    for (NSString *color in s[@"colors"]) {
      image = DrawEffect(image, @"border", @{@"size":s[@"size"], @"color":color}, nil, error);
      if (!image) return nil;
    }
    return image;
  }
  if ([kind isEqual:@"crt"]) {
    CIImage *lines = Filter(@"CIStripesGenerator", @{@"inputCenter":[CIVector vectorWithX:0 Y:0],
      @"inputColor0":[CIColor colorWithRed:0 green:0 blue:0 alpha:[s[@"amount"] doubleValue]],
      @"inputColor1":[CIColor colorWithRed:0 green:0 blue:0 alpha:0],
      kCIInputWidthKey:@([s[@"spacing"] doubleValue] / 2), kCIInputSharpnessKey:@1});
    lines = [[lines imageByApplyingTransform:CGAffineTransformMakeRotation(M_PI_2)] imageByCroppingToRect:bounds];
    return Filter(@"CISourceAtopCompositing", @{kCIInputImageKey:lines, kCIInputBackgroundImageKey:image});
  }
  CGFloat step = MAX([s[@"height"] doubleValue], ceil(h / 512));
  int offset = MIN([s[@"offset"] intValue], (int)w);
  if (!offset) return image;
  CGContextRef canvas = Canvas(bounds);
  if (!canvas) return nil;
  CGImageRef pixels = [Renderer() createCGImage:image fromRect:bounds];
  if (!pixels) { CGContextRelease(canvas); return nil; }
  CGContextDrawImage(canvas, bounds, pixels);
  CGImageRelease(pixels);
  uint8_t *data = CGBitmapContextGetData(canvas);
  size_t stride = CGBitmapContextGetBytesPerRow(canvas), length = (size_t)w * 4;
  NSMutableData *scratch = [NSMutableData dataWithLength:length];
  uint32_t seed = [s[@"seed"] unsignedIntValue];
  for (size_t y = 0; y < h; y += step) {
    int dx = (int)(Next(&seed) % (2 * offset + 1)) - offset;
    size_t shift = (size_t)(dx < 0 ? w + dx : dx) * 4;
    if (!shift || shift == length) continue;
    for (size_t i = y; i < MIN(y + step, h); i++) {
      uint8_t *row = data + ((size_t)h - 1 - i) * stride;
      memcpy(scratch.mutableBytes, row + length - shift, shift);
      memmove(row + shift, row, length - shift);
      memcpy(row, scratch.bytes, shift);
    }
  }
  CGImageRef output = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  if (!output) return nil;
  CIImage *result = [CIImage imageWithCGImage:output];
  CGImageRelease(output);
  return result;
}

static BOOL ArraySetting(id value, NSString *type) {
  if ([type isEqual:@"curve"] || [type isEqual:@"stops"]) return ShatterEffectStops(value, [type isEqual:@"stops"]);
  if (![value isKindOfClass:NSArray.class] || ![value count] || [value count] > 8) return NO;
  if ([type isEqual:@"colors"]) {
    for (id entry in value) if (!Color(entry)) return NO;
    return YES;
  }
  if ([value count] != 3) return NO;
  for (id entry in value) {
    if (![entry isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)entry) == CFBooleanGetTypeID() ||
        !([entry doubleValue] >= -2 && [entry doubleValue] <= 2)) return NO;
  }
  return YES;
}

static NSMutableDictionary *Settings(NSDictionary *effect, NSDictionary *spec) {
  NSMutableDictionary *settings = [NSMutableDictionary dictionary];
  for (NSString *key in spec) {
    NSDictionary *rule = spec[key];
    id value = effect[key] ?: rule[@"default"];
    NSString *type = rule[@"kind"];
    BOOL valid;
    if ([type isEqual:@"color"]) valid = Color(value) != nil;
    else if ([type isEqual:@"string"] || [type isEqual:@"path"]) {
      valid = [value isKindOfClass:NSString.class] && ([type isEqual:@"path"] ? [value isAbsolutePath] : [value length] <= [rule[@"max"] unsignedIntegerValue]);
    } else if ([type isEqual:@"boolean"]) valid = value && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
    else if ([@[@"curve", @"stops", @"weights", @"colors"] containsObject:type]) valid = ArraySetting(value, type);
    else {
      valid = [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID();
      if (valid) {
        double number = [value doubleValue];
        valid = number >= [rule[@"min"] doubleValue] && number <= [rule[@"max"] doubleValue] &&
          (![type isEqual:@"integer"] || number == trunc(number));
      }
    }
    if ([type isEqual:@"assets"]) {
      valid = [value isKindOfClass:NSArray.class] && [value count] <= 32;
      if (valid) for (id asset in value) {
        if (![asset isKindOfClass:NSDictionary.class] || [asset count] != 1 ||
            ![asset[@"path"] isKindOfClass:NSString.class] || ![asset[@"path"] isAbsolutePath]) { valid = NO; break; }
      }
    }
    if ([type isEqual:@"area"]) {
      if (!effect[key] || ([value isKindOfClass:NSArray.class] && [value count] == 0)) continue;
      valid = [value isKindOfClass:NSArray.class] && [value count] == 4;
      if (valid) for (NSUInteger i = 0; i < 4; i++) {
        id item = value[i];
        if (![item isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)item) == CFBooleanGetTypeID()) { valid = NO; break; }
        double n = [item doubleValue];
        if (!(n >= (i >= 2 ? 1 : 0) && n <= 32768 && n == trunc(n))) { valid = NO; break; }
      }
    }
    if (!valid || (rule[@"choices"] && ![rule[@"choices"] containsObject:value])) return nil;
    settings[key] = value;
  }
  for (NSString *key in effect) if (![key isEqual:@"kind"] && !spec[key]) return nil;
  return settings;
}

static CIImage *Pipeline(CIImage *image, NSArray *effects, EffectPictures read, ShatterError error) {
  if (![effects isKindOfClass:NSArray.class] || effects.count > 32) {
    return ShatterFail(error, @"usage", @"Give an ordered list of up to 32 effects.");
  }
  for (id effect in effects) {
    NSString *kind = [effect isKindOfClass:NSDictionary.class] ? effect[@"kind"] : nil;
    NSDictionary *spec = [kind isKindOfClass:NSString.class] ? Specs()[kind] : nil;
    if (!spec) return ShatterFail(error, @"usage", @"Choose a kind from effects list.");
    NSMutableDictionary *settings = Settings(effect, spec[@"settings"]);
    if (!settings) return ShatterFail(error, @"usage", [NSString stringWithFormat:@"Check the settings for %@ in effects list.", kind]);
    if (![settings[@"enabled"] boolValue]) continue;
    CIImage *whole = image;
    NSArray *area = settings[@"region"];
    CGRect region = CGRectNull;
    if (area) {
      CGFloat x = [area[0] doubleValue], y = [area[1] doubleValue], w = [area[2] doubleValue], h = [area[3] doubleValue];
      region = CGRectMake(x, whole.extent.size.height - y - h, w, h);
      if (!CGRectContainsRect(whole.extent, region)) return ShatterFail(error, @"usage", @"Keep the effect region inside the picture.");
      image = Origin([whole imageByCroppingToRect:region]);
    }
    NSString *group = spec[@"group"];
    if ([kind isEqual:@"match-color"]) {
      settings[@"reference"] = read(settings[@"path"], YES, error);
      if (!settings[@"reference"]) return nil;
    }
    if ([group isEqual:@"draw"]) image = DrawEffect(image, kind, settings, read, error);
    else if ([group isEqual:@"geometry"]) image = Geometry(image, kind, settings, error);
    else if ([group isEqual:@"color"]) image = ColorEffect(image, kind, settings, error);
    else if ([group isEqual:@"adjust"]) image = ShatterColorEffect(image, kind, settings, Renderer(), error);
    else if ([group isEqual:@"finish"]) image = Finish(image, kind, settings, error);
    else image = FilterEffect(image, kind, settings);
    if (!image || !Fits(CGRectIntegral(image.extent))) {
      if (!*error) *error = ShatterRefusal(@"refused", [NSString stringWithFormat:@"%@ could not produce a picture within the size limit.", kind]);
      return nil;
    }
    CGRect frame = CGRectIntegral(image.extent);
    image = Origin([image imageByCroppingToRect:frame]);
    if (area) {
      CIImage *clip = Flat(CIColor.whiteColor, region);
      CIImage *outside = Filter(@"CISourceOutCompositing", @{kCIInputImageKey:whole, kCIInputBackgroundImageKey:clip});
      CIImage *inside = Shift(image, region.origin.x, CGRectGetMaxY(region) - image.extent.size.height);
      image = [[Mask(inside, clip) imageByCompositingOverImage:outside] imageByCroppingToRect:whole.extent];
    }
  }
  return image;
}

CGContextRef ShatterApplyEffects(CGImageRef image, NSArray *effects, ShatterError error) {
  size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
  if (!Fits(CGRectMake(0, 0, width, height))) {
    ShatterFail(error, @"refused", @"Use effects on a picture up to 64 megapixels and 32768 pixels per side.");
    return NULL;
  }
  CGColorSpaceRef space = CGImageGetColorSpace(image);
  CGBitmapInfo layout = kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst;
  NSMutableData *data = [NSMutableData dataWithLength:width * height * 4];
  CGContextRef bitmap = CGBitmapContextCreate(data.mutableBytes, width, height, 8, width * 4, space, layout);
  if (!bitmap) {
    *error = ShatterRefusal(@"failed", @"Could not read the composite pixels.");
    return NULL;
  }
  CGContextSetBlendMode(bitmap, kCGBlendModeCopy);
  CGContextDrawImage(bitmap, CGRectMake(0, 0, width, height), image);
  CGContextRelease(bitmap);
  CIImage *input = [CIImage imageWithBitmapData:data bytesPerRow:width * 4 size:CGSizeMake(width, height)
                                         format:kCIFormatBGRA8 colorSpace:space];
  CIImage *output = Pipeline(input, effects, Pictures(width * height), error);
  if (!output) return NULL;
  size_t w = output.extent.size.width, h = output.extent.size.height;
  CGContextRef result = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space, layout);
  if (result) {
    CIRenderDestination *target = [[CIRenderDestination alloc] initWithBitmapData:CGBitmapContextGetData(result)
        width:w height:h bytesPerRow:w * 4 format:kCIFormatBGRA8];
    target.flipped = YES;
    target.alphaMode = CIRenderDestinationAlphaPremultiplied;
    target.colorSpace = space;
    CIRenderTask *task = [Renderer() startTaskToRender:output toDestination:target error:nil];
    if ([task waitUntilCompletedAndReturnError:nil]) return result;
    CGContextRelease(result);
  }
  *error = ShatterRefusal(@"failed", @"Could not render the effects.");
  return NULL;
}

static NSDictionary *Write(CGImageRef image, NSDictionary *input, ShatterError error) {
  NSMutableDictionary *options = [input mutableCopy];
  options[@"exclusive"] = @YES;
  return ShatterWritePicture(image, options, error);
}

static NSDictionary *Apply(NSDictionary *input, ShatterError error) {
  EffectPictures read = Pictures(0);
  CIImage *image = read(input[@"path"], NO, error);
  if (!image) return nil;
  CIImage *result = Pipeline(image, input[@"effects"], read, error);
  if (!result) return nil;
  CGImageRef pixels = ShatterDisplayP3(image.colorSpace)
    ? [Renderer() createCGImage:result fromRect:result.extent format:kCIFormatRGBA8 colorSpace:image.colorSpace]
    : [Renderer() createCGImage:result fromRect:result.extent];
  if (!pixels) return ShatterFail(error, @"failed", @"Could not render the effects.");
  NSDictionary *reply = Write(pixels, input, error);
  CGImageRelease(pixels);
  return reply;
}

static NSDictionary *Sheet(NSDictionary *input, ShatterError error) {
  EffectPictures read = Pictures(0);
  CIImage *original = read(input[@"path"], NO, error);
  if (!original) return nil;
  CGRect sample = Inside(original.extent, CGRectMake(0, 0, 600, 400), NO);
  original = Sized(original, sample.size.width, sample.size.height);
  if (!original) return nil;
  const NSUInteger columns = 5;
  const CGFloat width = 240, height = 180, gap = 14;
  NSUInteger count = Catalog().count + 1;
  NSUInteger rows = (count + columns - 1) / columns;
  CGRect bounds = CGRectMake(0, 0, columns * (width + gap) + gap, rows * (height + gap) + gap);
  CGContextRef canvas = Canvas(bounds);
  if (!canvas) return nil;
  CGContextSetRGBFillColor(canvas, 0.004, 0.004, 0.004, 1);
  CGContextFillRect(canvas, bounds);
  NSMutableArray *samples = [NSMutableArray array];
  for (NSUInteger i = 0; i < count; i++) {
    @autoreleasepool {
      CGFloat x = gap + (i % columns) * (width + gap);
      CGFloat y = bounds.size.height - gap - (i / columns) * (height + gap) - height;
      CGRect tile = CGRectMake(x, y, width, height);
      CGContextSetRGBFillColor(canvas, 0.039, 0.039, 0.039, 1);
      CGContextFillRect(canvas, tile);
      NSString *kind = i == 0 ? @"Original" : Catalog()[i - 1][@"kind"];
      NSMutableDictionary *effect = [@{@"kind":kind} mutableCopy];
      CIImage *image = original;
      if ([kind isEqual:@"crop"]) {
        effect[@"x"] = @(floor(original.extent.size.width / 5));
        effect[@"y"] = @(floor(original.extent.size.height / 5));
        effect[@"width"] = @(MAX(1, floor(original.extent.size.width * 0.6)));
        effect[@"height"] = @(MAX(1, floor(original.extent.size.height * 0.6)));
      } else if ([kind isEqual:@"background-image"] || [kind isEqual:@"watermark-image"]) {
        effect[@"path"] = input[@"path"];
      } else if ([kind isEqual:@"random-watermark"] || [kind isEqual:@"scatter-images"]) {
        effect[@"assets"] = @[@{@"path":input[@"path"]}];
      } else if ([kind isEqual:@"match-color"]) {
        effect[@"path"] = input[@"path"];
        image = Filter(@"CISepiaTone", @{kCIInputImageKey:original, kCIInputIntensityKey:@0.9});
      } else if ([kind isEqual:@"particles"]) {
        effect[@"bleed"] = @30;
      } else if ([kind isEqual:@"auto-crop"]) {
        effect[@"padding"] = @12;
      } else if ([kind isEqual:@"watermark-text"]) {
        effect[@"color"] = @"#A3155F";
      } else if ([kind isEqual:@"levels"]) {
        effect[@"black-point"] = @0.08;
        effect[@"white-point"] = @0.85;
        effect[@"gamma"] = @1.2;
      } else if ([kind isEqual:@"color-balance"]) {
        effect[@"blue"] = @0.15;
        effect[@"red"] = @(-0.08);
      } else if ([kind isEqual:@"selective-color"]) {
        effect[@"green"] = @0.18;
        effect[@"tolerance"] = @0.5;
      }
      if ([@[@"auto-crop", @"background", @"background-image"] containsObject:kind]) {
        CGRect backdrop = CGRectInset(original.extent, -35, -35);
        image = Origin([original imageByCompositingOverImage:Flat([CIColor colorWithRed:0 green:0 blue:0 alpha:0], backdrop)]);
      }
      if ([kind isEqual:@"lookup-table"]) {
        NSString *path = input[@"lut"];
        image = ShatterColorEffect(image, kind, path ? @{@"path":path} : @{}, Renderer(), error);
      } else if (i) image = Pipeline(image, @[effect], read, error);
      CGImageRef pixels = image ? [Renderer() createCGImage:image fromRect:image.extent] : NULL;
      if (!pixels) {
        if (!*error) *error = ShatterRefusal(@"failed", [NSString stringWithFormat:@"Could not draw %@ on the sheet.", kind]);
        CGContextRelease(canvas);
        return nil;
      }
      NSNumber *seed = Specs()[kind][@"settings"][@"seed"][@"default"];
      CGFloat foot = seed ? 42 : 27;
      CGContextDrawImage(canvas, Inside(image.extent, CGRectMake(x + 8, y + foot, width - 16, height - foot - 8), NO), pixels);
      if (seed) {
        NSString *detail = [NSString stringWithFormat:@"Seed %@", effect[@"seed"] ?: seed];
        Text(canvas, detail, x + 9, y + 23, 11, Color(@"#A0A0A0"), 0, nil);
      }
      if (i) {
        NSDictionary *rules = Specs()[kind][@"settings"];
        NSMutableDictionary *values = [NSMutableDictionary dictionary];
        for (NSString *key in rules) {
          id value = effect[key] ?: rules[key][@"default"];
          if (value && ![key isEqual:@"path"] && ![key isEqual:@"assets"]) values[key] = value;
        }
        [samples addObject:@{@"kind":kind, @"settings":values}];
      }
      CGImageRelease(pixels);
      Text(canvas, kind, x + 9, y + 8, 13, CIColor.whiteColor, 0, nil);
      NSString *dimensions = [NSString stringWithFormat:@"%.0f × %.0f", image.extent.size.width, image.extent.size.height];
      Text(canvas, dimensions, x + 9, y + 8, 11, Color(@"#A0A0A0"), x + width - 9, nil);
    }
  }
  CGImageRef pixels = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  if (!pixels) return nil;
  NSMutableDictionary *reply = [Write(pixels, input, error) mutableCopy];
  CGImageRelease(pixels);
  reply[@"effects"] = @(Catalog().count);
  reply[@"samples"] = samples;
  return reply;
}

static void ChartText(CGContextRef ctx, NSString *text, CGFloat x, CGFloat y, CGFloat width, CGFloat size, NSString *face, BOOL muted, BOOL right) {
  CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)face, size, NULL);
  CGFloat tone = muted ? 0.41 : 0.004;
  CGColorRef color = CGColorCreateGenericGray(tone, 1);
  NSDictionary *attributes = @{(__bridge id)kCTFontAttributeName:(__bridge id)font, (__bridge id)kCTForegroundColorAttributeName:(__bridge id)color};
  NSAttributedString *value = [[NSAttributedString alloc] initWithString:text attributes:attributes];
  CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)value);
  CGFloat length = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
  if (length > width) {
    NSAttributedString *ellipsis = [[NSAttributedString alloc] initWithString:@"…" attributes:attributes];
    CTLineRef token = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)ellipsis);
    CTLineRef shortLine = CTLineCreateTruncatedLine(line, width, kCTLineTruncationEnd, token);
    CFRelease(token);
    CFRelease(line);
    line = shortLine;
    length = width;
  }
  if (line) {
    CGContextSetTextPosition(ctx, x + (right ? width - length : 0), y);
    CTLineDraw(line, ctx);
    CFRelease(line);
  }
  CGColorRelease(color);
  CFRelease(font);
}

static NSDictionary *HistoryChart(NSDictionary *input, ShatterError error) {
  NSArray *groups = input[@"groups"];
  if (![groups isKindOfClass:NSArray.class] || groups.count > 4)
    return ShatterFail(error, @"usage", @"Give up to four groups of history counts.");
  CGFloat height = 176;
  for (NSDictionary *group in groups) {
    if (![group isKindOfClass:NSDictionary.class] || ![group[@"title"] isKindOfClass:NSString.class] ||
        ![group[@"bars"] isKindOfClass:NSArray.class] || [group[@"bars"] count] > 8)
      return ShatterFail(error, @"usage", @"Give up to eight readings per group.");
    for (NSDictionary *bar in group[@"bars"]) {
      if (![bar isKindOfClass:NSDictionary.class] || ![bar[@"label"] isKindOfClass:NSString.class] ||
          ![bar[@"count"] isKindOfClass:NSNumber.class])
        return ShatterFail(error, @"usage", @"Give a label and count per reading.");
    }
    height += 70 + 38 * [group[@"bars"] count];
  }
  for (NSString *key in @[@"count", @"edited", @"unreadable"]) {
    if (![input[key] isKindOfClass:NSNumber.class]) return ShatterFail(error, @"usage", @"Give numeric history totals.");
  }
  CGRect bounds = CGRectMake(0, 0, 960, height);
  CGContextRef ctx = Canvas(bounds);
  if (!ctx) return ShatterFail(error, @"failed", @"Could not create the history picture.");
  CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
  CGContextFillRect(ctx, bounds);
  CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
  ChartText(ctx, @"Capture history", 44, height-73, 610, 40, @"Geist-Medium", NO, NO);
  ChartText(ctx, @"Shatter", 714, height-73, 202, 24, @"Geist-Medium", YES, YES);
  NSString *summary = [NSString stringWithFormat:@"%@ %@    ·    %@ edited", input[@"count"],
                       [input[@"count"] integerValue] == 1 ? @"capture" : @"captures", input[@"edited"]];
  if ([input[@"unreadable"] integerValue]) summary = [summary stringByAppendingFormat:@"    ·    %@ unreadable", input[@"unreadable"]];
  ChartText(ctx, summary, 44, height-112, 872, 22, @"GeistMono-Regular", YES, NO);
  CGFloat y = height-144;
  for (NSDictionary *group in groups) {
    CGContextSetRGBFillColor(ctx, .92, .92, .92, 1);
    CGContextFillRect(ctx, CGRectMake(44, y, 872, 2));
    y -= 40;
    ChartText(ctx, group[@"title"], 44, y, 872, 24, @"Geist-Medium", NO, NO);
    for (NSDictionary *bar in group[@"bars"]) {
      y -= 38;
      ChartText(ctx, bar[@"label"], 44, y, 294, 20, @"Geist-Regular", NO, NO);
      CGFloat ratio = [bar[@"count"] doubleValue] / MAX(1, [input[@"count"] doubleValue]);
      CGContextSetRGBFillColor(ctx, .94, .94, .94, 1);
      CGContextFillRect(ctx, CGRectMake(360, y+2, 430, 12));
      CGContextSetRGBFillColor(ctx, .004, .004, .004, 1);
      CGContextFillRect(ctx, CGRectMake(360, y+2, round(430 * MIN(1, MAX(0, ratio))), 12));
      ChartText(ctx, [bar[@"count"] stringValue], 798, y, 118, 20, @"GeistMono-Regular", NO, YES);
    }
    y -= 30;
  }
  CGImageRef pixels = CGBitmapContextCreateImage(ctx);
  CGContextRelease(ctx);
  if (!pixels) return ShatterFail(error, @"failed", @"Could not draw the history picture.");
  NSDictionary *reply = Write(pixels, input, error);
  CGImageRelease(pixels);
  return reply;
}

void ShatterOpenEffects(void) {
  ShatterRegister(@"history.chart", ^NSDictionary *(NSDictionary *input, ShatterError error) { return HistoryChart(input, error); });
  ShatterRegister(@"effects.list", ^NSDictionary *(NSDictionary *input, ShatterError error) { return @{@"items":Catalog()}; });
  ShatterRegister(@"effects.cube.check", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute .cube path.");
    return ShatterCubeFile(path, error) ? @{@"valid":@YES} : nil;
  });
  ShatterRegister(@"effects.apply", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Apply(input, error); });
  ShatterRegister(@"effects.sheet", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Sheet(input, error); });
}
