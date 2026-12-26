#import "bridge.h"
#import <Vision/Vision.h>
#import <CoreImage/CoreImage.h>

static NSMutableDictionary *Reading(NSString *text, CGRect rect, CGSize size, float confidence) {
  CGRect box = CGRectIntegral(VNImageRectForNormalizedRect(rect, size.width, size.height));
  box = CGRectIntersection(box, (CGRect){CGPointZero, size});
  if (CGRectIsNull(box)) return nil;
  return [@{@"text": text, @"confidence": @(confidence), @"x": @(box.origin.x),
            @"y": @(size.height - CGRectGetMaxY(box)), @"w": @(box.size.width), @"h": @(box.size.height)} mutableCopy];
}

static CIImage *TextPicture(NSDictionary *input, NSError **error) {
  NSString *path = input[@"path"];
  if (![path isKindOfClass:NSString.class] || !path.length) {
    *error = ShatterRefusal(@"usage", @"Give a picture path.");
    return nil;
  }
  if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
    *error = ShatterRefusal(@"not-found", @"The picture was not found.");
    return nil;
  }
  CIImage *image = [CIImage imageWithContentsOfURL:[NSURL fileURLWithPath:path] options:@{kCIImageApplyOrientationProperty: @YES}];
  if (!image || CGRectIsEmpty(image.extent)) {
    *error = ShatterRefusal(@"failed", @"The picture could not be read.");
    return nil;
  }
  if (image.extent.size.width * image.extent.size.height > 134217728) {
    *error = ShatterRefusal(@"refused", @"Choose a smaller picture.");
    return nil;
  }
  return image;
}

static NSDictionary *ReadText(NSDictionary *input, NSError **error) {
  VNRecognizeTextRequest *request = [VNRecognizeTextRequest new];
  request.recognitionLevel = VNRequestTextRecognitionLevelFast;
  request.usesLanguageCorrection = NO;
  NSArray *supported = [request supportedRecognitionLanguagesAndReturnError:error];
  if (!supported) return nil;
  if ([input[@"list"] boolValue]) return @{@"languages": supported};
  NSArray *languages = input[@"languages"] ?: @[];
  if (![languages isKindOfClass:NSArray.class] || ![[NSSet setWithArray:languages] isSubsetOfSet:[NSSet setWithArray:supported]]) {
    *error = ShatterRefusal(@"usage", @"Choose languages from text languages.");
    return nil;
  }
  if (languages.count) request.recognitionLanguages = languages;
  else request.automaticallyDetectsLanguage = YES;
  CIImage *picture = TextPicture(input, error);
  if (!picture) return nil;
  CGSize size = picture.extent.size;
  VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCIImage:picture options:@{}];
  if (![handler performRequests:@[request] error:error]) return nil;
  NSMutableArray *lines = [NSMutableArray array], *strings = [NSMutableArray array];
  for (VNRecognizedTextObservation *result in request.results) {
    VNRecognizedText *best = [result topCandidates:1].firstObject;
    if (!best.string.length) continue;
    NSMutableDictionary *line = Reading(best.string, result.boundingBox, size, best.confidence);
    if (!line) continue;
    NSMutableArray *words = [NSMutableArray array];
    NSScanner *scanner = [NSScanner scannerWithString:best.string];
    NSCharacterSet *spaces = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *word;
    while ([scanner scanUpToCharactersFromSet:spaces intoString:&word]) {
      NSRange range = NSMakeRange(scanner.scanLocation - word.length, word.length);
      NSUInteger start = range.location;
      NSCharacterSet *alnum = NSCharacterSet.alphanumericCharacterSet;
      for (NSUInteger i = start + 1; i <= NSMaxRange(range); i++) {
        if (i < NSMaxRange(range)) {
          if (![alnum characterIsMember:[best.string characterAtIndex:i - 1]] ||
              ![alnum characterIsMember:[best.string characterAtIndex:i]]) continue;
          VNRectangleObservation *before = [best boundingBoxForRange:NSMakeRange(i - 1, 1) error:nil];
          VNRectangleObservation *after = [best boundingBoxForRange:NSMakeRange(i, 1) error:nil];
          if (!before || !after) continue;
          CGFloat gap = (CGRectGetMinX(after.boundingBox) - CGRectGetMaxX(before.boundingBox)) * size.width;
          if (gap < result.boundingBox.size.height * size.height * 0.33) continue;
        }
        NSRange part = NSMakeRange(start, i - start);
        VNRectangleObservation *bounds = [best boundingBoxForRange:part error:nil];
        NSDictionary *item = Reading([best.string substringWithRange:part], bounds ? bounds.boundingBox : result.boundingBox, size, best.confidence);
        if (item) [words addObject:item];
        start = i;
      }
    }
    line[@"words"] = words;
    line[@"text"] = [[words valueForKey:@"text"] componentsJoinedByString:@" "];
    [lines addObject:line];
    [strings addObject:line[@"text"]];
  }
  return @{@"w": @(size.width), @"h": @(size.height), @"lines": lines, @"text": [strings componentsJoinedByString:@"\n"]};
}

static NSDictionary *ReadCodes(NSDictionary *input, NSError **error) {
  CIImage *picture = TextPicture(input, error);
  if (!picture) return nil;
  CGSize size = picture.extent.size;
  VNDetectBarcodesRequest *request = [VNDetectBarcodesRequest new];
  VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCIImage:picture options:@{}];
  if (![handler performRequests:@[request] error:error]) return nil;
  NSMutableArray *codes = [NSMutableArray array];
  NSDictionary *kinds = @{VNBarcodeSymbologyQR: @"qr", VNBarcodeSymbologyCode128: @"code128",
                          VNBarcodeSymbologyAztec: @"aztec", VNBarcodeSymbologyPDF417: @"pdf417"};
  for (VNBarcodeObservation *result in request.results) {
    NSMutableDictionary *item = Reading(result.payloadStringValue ?: @"", result.boundingBox, size, result.confidence);
    if (!item) continue;
    item[@"kind"] = kinds[result.symbology] ?: result.symbology;
    if (!result.payloadStringValue && result.payloadData) item[@"base64"] = [result.payloadData base64EncodedStringWithOptions:0];
    [codes addObject:item];
  }
  return @{@"codes": codes, @"w": @(size.width), @"h": @(size.height)};
}

static NSDictionary *MakeCode(NSDictionary *input, NSError **error) {
  NSString *kind = input[@"kind"] ?: @"qr";
  NSString *out = input[@"out"];
  NSString *text = input[@"text"];
  NSInteger scale = [input[@"scale"] integerValue] ?: 8;
  NSDictionary *filters = @{@"qr": @"CIQRCodeGenerator", @"code128": @"CICode128BarcodeGenerator",
                            @"aztec": @"CIAztecCodeGenerator", @"pdf417": @"CIPDF417BarcodeGenerator"};
  if (!filters[kind] || ![text isKindOfClass:NSString.class] || !text.length || !out.length || scale < 1 || scale > 16) {
    *error = ShatterRefusal(@"usage", @"Choose qr, code128, aztec or pdf417, text, a PNG path and a scale from 1 to 16.");
    return nil;
  }
  CIFilter *filter = [CIFilter filterWithName:filters[kind]];
  NSData *message = [text dataUsingEncoding:[kind isEqual:@"code128"] ? NSASCIIStringEncoding : NSUTF8StringEncoding];
  if (!message || message.length > 3000 || ([kind isEqual:@"code128"] && message.length > 128)) {
    *error = ShatterRefusal(@"usage", @"Choose a shorter message. Code 128 needs ASCII.");
    return nil;
  }
  [filter setValue:message forKey:@"inputMessage"];
  CIImage *code = filter.outputImage;
  if (!code || CGRectIsEmpty(code.extent)) {
    *error = ShatterRefusal(@"refused", @"This code cannot hold that message.");
    return nil;
  }
  CGRect frame = CGRectInset(code.extent, -4, -4);
  NSInteger w = frame.size.width * scale, h = frame.size.height * scale;
  if (w * h > 33554432) {
    *error = ShatterRefusal(@"refused", @"Choose a smaller scale.");
    return nil;
  }
  NSDictionary *info = @{@"path": out, @"kind": kind, @"w": @(w), @"h": @(h), @"changed": [input[@"dry"] boolValue] ? @NO : @YES};
  if ([input[@"dry"] boolValue]) return info;
  CGImageRef bars = [[CIContext context] createCGImage:code fromRect:code.extent];
  NSBitmapImageRep *png = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
  CGContextRef ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:png].CGContext;
  if (!ctx || !bars) {
    if (bars) CGImageRelease(bars);
    *error = ShatterRefusal(@"failed", @"Could not draw this code.");
    return nil;
  }
  CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
  CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
  CGContextSetInterpolationQuality(ctx, kCGInterpolationNone);
  CGContextDrawImage(ctx, CGRectInset(CGRectMake(0, 0, w, h), 4 * scale, 4 * scale), bars);
  CGImageRelease(bars);
  NSData *data = [png representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
  if (![data writeToFile:out options:NSDataWritingWithoutOverwriting error:error]) {
    if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
    return nil;
  }
  return info;
}

void ShatterOpenText(void) {
  ShatterRegister(@"codes.read", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return ReadCodes(input, error);
  });
  ShatterRegister(@"codes.make", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return MakeCode(input, error);
  });
  ShatterRegister(@"text.read", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return ReadText(input, error);
  });
}
