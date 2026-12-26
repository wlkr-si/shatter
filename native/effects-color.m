#import "effects-color.h"
#import <Accelerate/Accelerate.h>
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>

static CIImage *Filter(NSString *name, CIImage *image, NSDictionary *settings) {
  NSMutableDictionary *inputs = [settings mutableCopy];
  inputs[kCIInputImageKey] = image;
  return [CIFilter filterWithName:name withInputParameters:inputs].outputImage;
}

static BOOL Number(id value, double low, double high) {
  return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID() &&
    [value doubleValue] >= low && [value doubleValue] <= high;
}

static BOOL RGB(id value, double rgb[3]) {
  if (![value isKindOfClass:NSString.class] || [value length] != 7 || ![value hasPrefix:@"#"]) return NO;
  NSString *hex = [value substringFromIndex:1];
  if ([hex rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet]].location != NSNotFound) return NO;
  unsigned int n = 0;
  [[NSScanner scannerWithString:hex] scanHexInt:&n];
  rgb[0] = (n >> 16) / 255.; rgb[1] = ((n >> 8) & 255) / 255.; rgb[2] = (n & 255) / 255.;
  return YES;
}

BOOL ShatterEffectStops(id value, BOOL colors) {
  if (![value isKindOfClass:NSArray.class] || [value count] < 2 || [value count] > (colors ? 16 : 5)) return NO;
  double previous = -1;
  for (id stop in value) {
    if (![stop isKindOfClass:NSArray.class] || [stop count] != 2 || !Number(stop[0], 0, 1) || [stop[0] doubleValue] <= previous) return NO;
    previous = [stop[0] doubleValue];
    double rgb[3];
    if (colors ? !RGB(stop[1], rgb) : !Number(stop[1], 0, 1)) return NO;
  }
  return [value[0][0] doubleValue] == 0 && previous == 1;
}

typedef void (^ColorTransform)(double rgb[3]);

static CIImage *Transform(CIImage *image, ColorTransform transform) {
  const NSUInteger side = 33;
  NSMutableData *data = [NSMutableData dataWithLength:side * side * side * 4 * sizeof(float)];
  float *output = data.mutableBytes;
  for (NSUInteger b = 0; b < side; b++) {
    for (NSUInteger g = 0; g < side; g++) {
      for (NSUInteger r = 0; r < side; r++) {
        double rgb[] = {r / (double)(side - 1), g / (double)(side - 1), b / (double)(side - 1)};
        transform(rgb);
        for (NSUInteger i = 0; i < 3; i++) *output++ = fmin(1, fmax(0, rgb[i]));
        *output++ = 1;
      }
    }
  }
  return Filter(@"CIColorCube", image, @{@"inputCubeDimension":@(side), @"inputCubeData":data});
}

static double Linear(double s) { return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4); }
static double Gamma(double l) { return l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055; }
static double Luma(double r, double g, double b) { return 0.2126 * r + 0.7152 * g + 0.0722 * b; }

static CIImage *Ramp(CIImage *image, NSDictionary *settings) {
  NSArray *stops = settings[@"stops"];
  BOOL linear = [settings[@"space"] isEqual:@"linear-srgb"];
  BOOL reverse = [settings[@"reverse"] boolValue];
  NSUInteger count = stops.count;
  double positions[16], colors[16][3];
  for (NSUInteger i = 0; i < count; i++) {
    positions[i] = [stops[i][0] doubleValue];
    RGB(stops[i][1], colors[i]);
    if (linear) for (NSUInteger k = 0; k < 3; k++) colors[i][k] = Linear(colors[i][k]);
  }
  const NSUInteger width = 2048;
  NSMutableData *data = [NSMutableData dataWithLength:width * 4 * sizeof(float)];
  float *pixel = data.mutableBytes;
  for (NSUInteger i = 0; i < width; i++) {
    double x = i / (double)(width - 1);
    if (reverse) x = 1 - x;
    NSUInteger right = 1;
    while (right + 1 < count && x > positions[right]) right++;
    double t = (x - positions[right - 1]) / (positions[right] - positions[right - 1]);
    for (NSUInteger k = 0; k < 3; k++) {
      double value = colors[right - 1][k] * (1 - t) + colors[right][k] * t;
      *pixel++ = linear ? Gamma(value) : value;
    }
    *pixel++ = 1;
  }
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CIImage *ramp = [CIImage imageWithBitmapData:data bytesPerRow:data.length size:CGSizeMake(width, 1)
                                       format:kCIFormatRGBAf colorSpace:space];
  CGColorSpaceRelease(space);
  CIImage *mapped = Filter(@"CIColorMap", image, @{@"inputGradientImage":ramp});
  NSString *blend = @{@"multiply":@"CIMultiplyBlendMode", @"screen":@"CIScreenBlendMode", @"overlay":@"CIOverlayBlendMode"}[settings[@"blend"] ?: @"normal"];
  if (!blend) return mapped;
  CIVector *opaque = [CIVector vectorWithX:0 Y:0 Z:0 W:0];
  NSDictionary *matrix = @{@"inputAVector":opaque, @"inputBiasVector":[CIVector vectorWithX:0 Y:0 Z:0 W:1]};
  CIImage *front = Filter(@"CIColorMatrix", mapped, matrix);
  CIImage *back = Filter(@"CIColorMatrix", image, matrix);
  CIImage *result = Filter(blend, front, @{kCIInputBackgroundImageKey:back});
  return Filter(@"CISourceInCompositing", result, @{kCIInputBackgroundImageKey:image});
}

static NSData *CubeText(NSString *path) {
  int fd = open(path.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return nil;
  struct stat info;
  NSData *data = nil;
  if (fstat(fd, &info) == 0 && S_ISREG(info.st_mode) && info.st_size > 0 && info.st_size <= 8 * 1024 * 1024) {
    NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:NO];
    data = [file readDataUpToLength:(NSUInteger)info.st_size + 1 error:nil];
    if (data.length != (NSUInteger)info.st_size) data = nil;
  }
  close(fd);
  return data;
}

static NSData *Cube(NSString *path, NSUInteger *side, double lo[3], double hi[3]) {
  NSData *data = CubeText(path);
  if (!data) return nil;
  NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  if (!text) return nil;
  NSMutableData *result = [NSMutableData data];
  BOOL minimum = NO, maximum = NO;
  NSLocale *locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  for (NSUInteger at = 0; at < text.length;) @autoreleasepool {
    NSUInteger start = at, end;
    [text getLineStart:NULL end:&at contentsEnd:&end forRange:NSMakeRange(start, 0)];
    NSString *line = [text substringWithRange:NSMakeRange(start, end - start)];
    NSRange comment = [line rangeOfString:@"#"];
    NSString *clean = [(comment.location != NSNotFound ? [line substringToIndex:comment.location] : line)
      stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!clean.length) continue;
    NSScanner *scanner = [NSScanner scannerWithString:clean];
    scanner.locale = locale;
    if (!result.length && [scanner scanString:@"TITLE" intoString:nil]) continue;
    if (!result.length && !*side && [scanner scanString:@"LUT_3D_SIZE" intoString:nil]) {
      NSInteger size = 0;
      if (![scanner scanInteger:&size] || !scanner.isAtEnd || size < 2 || size > 64) return nil;
      *side = size;
      continue;
    }
    double *domain = NULL;
    if (!result.length && !minimum && [scanner scanString:@"DOMAIN_MIN" intoString:nil]) { domain = lo; minimum = YES; }
    if (!result.length && !maximum && [scanner scanString:@"DOMAIN_MAX" intoString:nil]) { domain = hi; maximum = YES; }
    double values[3];
    for (NSUInteger k = 0; k < 3; k++) if (![scanner scanDouble:&values[k]] || !isfinite(values[k]) || fabs(values[k]) > 65504) return nil;
    if (!scanner.isAtEnd) return nil;
    if (domain) { memcpy(domain, values, sizeof(values)); continue; }
    if (!*side || result.length >= (*side) * (*side) * (*side) * 4 * sizeof(float)) return nil;
    float rgba[] = {values[0], values[1], values[2], 1};
    [result appendBytes:rgba length:sizeof(rgba)];
  }
  for (NSUInteger k = 0; k < 3; k++) if (hi[k] - lo[k] < 1e-6) return nil;
  return *side && result.length == (*side) * (*side) * (*side) * 4 * sizeof(float) ? result : nil;
}

static CIImage *Lookup(CIImage *image, NSString *path, ShatterError error) {
  NSUInteger side = 0;
  double lo[] = {0, 0, 0}, hi[] = {1, 1, 1};
  NSData *data = Cube(path, &side, lo, hi);
  if (!data) return ShatterFail(error, @"usage", @"Choose a UTF-8 3D .cube of at most 8 MiB, with side 2–64 and one RGB triple per entry.");
  if (!image) return CIImage.emptyImage;
  double scale[3];
  for (NSUInteger k = 0; k < 3; k++) scale[k] = 1 / (hi[k] - lo[k]);
  image = Filter(@"CIColorMatrix", image, @{
    @"inputRVector":[CIVector vectorWithX:scale[0] Y:0 Z:0 W:0],
    @"inputGVector":[CIVector vectorWithX:0 Y:scale[1] Z:0 W:0],
    @"inputBVector":[CIVector vectorWithX:0 Y:0 Z:scale[2] W:0],
    @"inputBiasVector":[CIVector vectorWithX:-lo[0]*scale[0] Y:-lo[1]*scale[1] Z:-lo[2]*scale[2] W:0]});
  return Filter(@"CIColorCube", image, @{@"inputCubeDimension":@(side), @"inputCubeData":data});
}

BOOL ShatterCubeFile(NSString *path, ShatterError error) { return Lookup(nil, path, error) != nil; }

typedef struct {
  double mean[3], spread[3];
  double cdf[256], black, white;
  NSUInteger count;
} ColorSample;

static BOOL Sample(CIImage *image, CIContext *renderer, ColorSample *sample) {
  CGRect extent = image.extent;
  double scale = fmin(1, 256 / fmax(extent.size.width, extent.size.height));
  CGRect bounds = CGRectMake(0, 0, fmax(1, round(extent.size.width * scale)), fmax(1, round(extent.size.height * scale)));
  image = [image imageByApplyingTransform:CGAffineTransformMakeTranslation(-extent.origin.x, -extent.origin.y)];
  image = [image imageByApplyingTransform:CGAffineTransformMakeScale(bounds.size.width / extent.size.width, bounds.size.height / extent.size.height)];
  NSUInteger count = bounds.size.width * bounds.size.height;
  NSMutableData *data = [NSMutableData dataWithLength:count * 4];
  CIRenderDestination *dest = [[CIRenderDestination alloc] initWithBitmapData:data.mutableBytes width:bounds.size.width
    height:bounds.size.height bytesPerRow:bounds.size.width * 4 format:kCIFormatRGBA8];
  dest.alphaMode = CIRenderDestinationAlphaUnpremultiplied;
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  dest.colorSpace = space;
  CGColorSpaceRelease(space);
  CIRenderTask *task = [renderer startTaskToRender:image fromRect:bounds toDestination:dest atPoint:CGPointZero error:nil];
  if (![task waitUntilCompletedAndReturnError:nil]) return NO;
  NSMutableData *luma = [NSMutableData dataWithLength:count];
  uint8_t *values = luma.mutableBytes;
  const uint8_t *pixel = data.bytes;
  double squared[3] = {0};
  for (NSUInteger i = 0; i < count; i++, pixel += 4) {
    if (!pixel[3]) continue;
    for (NSUInteger k = 0; k < 3; k++) { double v = pixel[k] / 255.; sample->mean[k] += v; squared[k] += v * v; }
    values[sample->count++] = (uint8_t)round(Luma(pixel[0], pixel[1], pixel[2]));
  }
  if (!sample->count) return YES;
  for (NSUInteger k = 0; k < 3; k++) {
    sample->mean[k] /= sample->count;
    sample->spread[k] = sqrt(fmax(0, squared[k] / sample->count - sample->mean[k] * sample->mean[k]));
  }
  vImagePixelCount histogram[256] = {0};
  vImage_Buffer plane = {values, 1, sample->count, sample->count};
  if (vImageHistogramCalculation_Planar8(&plane, histogram, kvImageNoFlags) != kvImageNoError) return NO;
  double cumulative = 0;
  sample->white = 1;
  for (NSUInteger i = 0; i < 256; i++) {
    cumulative += histogram[i];
    sample->cdf[i] = cumulative / sample->count;
    if (sample->cdf[i] < 0.01) sample->black = (i + 1) / 255.;
    if (sample->cdf[i] >= 0.99) { sample->white = i / 255.; break; }
  }
  for (NSUInteger i = (NSUInteger)round(sample->white * 255) + 1; i < 256; i++) {
    cumulative += histogram[i];
    sample->cdf[i] = cumulative / sample->count;
  }
  return YES;
}

static CIImage *Auto(CIImage *image, NSString *kind, NSDictionary *s, CIContext *renderer, ShatterError error) {
  ColorSample source = {0};
  if (!Sample(image, renderer, &source)) return ShatterFail(error, @"failed", @"Could not measure the picture colors.");
  if (!source.count) return image;
  if ([kind isEqual:@"match-color"]) {
    CIImage *reference = ShatterReadImage(s[@"path"], @"failed", @"Could not read the color reference.", error);
    ColorSample target = {0};
    if (!reference) return nil;
    if (!Sample(reference, renderer, &target) || !target.count) return ShatterFail(error, @"usage", @"Choose a color reference with visible pixels.");
    double amount = [s[@"amount"] doubleValue];
    return Transform(image, ^(double *rgb) {
      for (NSUInteger k = 0; k < 3; k++) {
        double scale = source.spread[k] > 1e-3 ? target.spread[k] / source.spread[k] : 1;
        double matched = target.mean[k] + (rgb[k] - source.mean[k]) * scale;
        rgb[k] += amount * (matched - rgb[k]);
      }
    });
  }
  if ([kind isEqual:@"auto-color"]) {
    double mean = (source.mean[0] + source.mean[1] + source.mean[2]) / 3;
    return Transform(image, ^(double *rgb) {
      for (NSUInteger k = 0; k < 3; k++) if (source.mean[k] > 0.01) rgb[k] *= fmin(2, mean / source.mean[k]);
    });
  }
  if (source.white - source.black < 1 / 255.) return image;
  BOOL equalize = [kind isEqual:@"equalize"];
  double first = 0;
  for (NSUInteger i = 0; i < 256 && first == 0; i++) first = source.cdf[i];
  return Transform(image, ^(double *rgb) {
    double y = Luma(rgb[0], rgb[1], rgb[2]);
    double next = equalize ? (source.cdf[(NSUInteger)round(y * 255)] - first) / (1 - first)
                           : (y - source.black) / (source.white - source.black);
    for (NSUInteger k = 0; k < 3; k++) rgb[k] += fmax(0, fmin(1, next)) - y;
  });
}

static CIVector *Weights(NSArray *values) {
  return [CIVector vectorWithX:[values[0] doubleValue] Y:[values[1] doubleValue] Z:[values[2] doubleValue] W:0];
}

CIImage *ShatterColorEffect(CIImage *image, NSString *kind, NSDictionary *s, CIContext *renderer, ShatterError error) {
  if ([kind isEqual:@"exposure"]) return Filter(@"CIExposureAdjust", image, @{@"inputEV":s[@"ev"]});
  if ([kind isEqual:@"vibrance"]) return Filter(@"CIVibrance", image, @{@"inputAmount":s[@"amount"]});
  if ([kind isEqual:@"shadows-highlights"] || [kind isEqual:@"hdr-toning"]) {
    CIImage *toned = Filter(@"CIHighlightShadowAdjust", image, @{@"inputShadowAmount":s[@"shadows"], @"inputHighlightAmount":s[@"highlights"], @"inputRadius":s[@"radius"]});
    if ([kind isEqual:@"shadows-highlights"]) return toned;
    return Filter(@"CIVibrance", toned, @{@"inputAmount":s[@"vibrance"]});
  }
  if ([kind isEqual:@"curves"]) {
    NSArray *points = s[@"points"];
    if (points.count == 5) {
      NSMutableDictionary *values = [NSMutableDictionary dictionary];
      for (NSUInteger i = 0; i < 5; i++) values[[NSString stringWithFormat:@"inputPoint%lu", i]] =
        [CIVector vectorWithX:[points[i][0] doubleValue] Y:[points[i][1] doubleValue]];
      return Filter(@"CIToneCurve", image, values);
    }
    return Transform(image, ^(double *rgb) {
      for (NSUInteger k = 0; k < 3; k++) {
        NSUInteger right = 1;
        while (right + 1 < points.count && rgb[k] > [points[right][0] doubleValue]) right++;
        double x = [points[right - 1][0] doubleValue], y = [points[right - 1][1] doubleValue];
        double t = (rgb[k] - x) / ([points[right][0] doubleValue] - x);
        rgb[k] = y + t * ([points[right][1] doubleValue] - y);
      }
    });
  }
  if ([kind isEqual:@"channel-mixer"]) return Filter(@"CIColorMatrix", image, @{
    @"inputRVector":Weights(s[@"red"]), @"inputGVector":Weights(s[@"green"]), @"inputBVector":Weights(s[@"blue"])});
  if ([kind isEqual:@"photo-filter"]) {
    double rgb[3] = {1, 1, 1};
    RGB([s[@"color"] substringToIndex:7], rgb);
    return Filter(@"CIWhitePointAdjust", image, @{@"inputColor":[CIColor colorWithRed:1 - (1 - rgb[0]) * [s[@"amount"] doubleValue]
      green:1 - (1 - rgb[1]) * [s[@"amount"] doubleValue] blue:1 - (1 - rgb[2]) * [s[@"amount"] doubleValue]]});
  }
  if ([kind isEqual:@"lookup-table"]) {
    if (s[@"path"]) return Lookup(image, s[@"path"], error);
    return Transform(image, ^(double *rgb) { double r = rgb[0]; rgb[0] = rgb[2]; rgb[2] = r; });
  }
  if ([kind isEqual:@"threshold"]) {
    CIImage *gray = Filter(@"CIColorControls", image, @{kCIInputSaturationKey:@0});
    return Filter(@"CIColorThreshold", gray, @{@"inputThreshold":s[@"level"]});
  }
  if ([kind isEqual:@"gradient-map"]) return Ramp(image, s);
  return Auto(image, kind, s, renderer, error);
}
