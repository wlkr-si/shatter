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
      VNRectangleObservation *bounds = [best boundingBoxForRange:range error:nil];
      NSDictionary *item = Reading(word, bounds ? bounds.boundingBox : result.boundingBox, size, best.confidence);
      if (item) [words addObject:item];
    }
    line[@"words"] = words;
    [lines addObject:line];
    [strings addObject:best.string];
  }
  return @{@"w": @(size.width), @"h": @(size.height), @"lines": lines, @"text": [strings componentsJoinedByString:@"\n"]};
}

void ShatterOpenText(void) {
  ShatterRegister(@"text.read", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return ReadText(input, error);
  });
}
