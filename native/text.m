#import "image.h"
#import "store.h"
#import <Vision/Vision.h>
#import <mach/mach.h>
#import <os/log.h>
#import <libproc.h>
#import <sys/resource.h>

bool shatter_index_guard(void) {
  pid_t parent = getppid();
  char caller[PROC_PIDPATHINFO_MAXSIZE], self[PROC_PIDPATHINFO_MAXSIZE];
  if (parent <= 1 || proc_pidpath(parent, caller, sizeof(caller)) <= 0 ||
      proc_pidpath(getpid(), self, sizeof(self)) <= 0 || strcmp(caller, self) != 0) return false;
  static dispatch_source_t exitWatch;
  exitWatch = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, parent, DISPATCH_PROC_EXIT, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
  if (!exitWatch) return false;
  dispatch_source_set_event_handler(exitWatch, ^{ _exit(0); });
  dispatch_resume(exitWatch);
  int inherited = getpriority(PRIO_PROCESS, 0);
  if (inherited < 15) setpriority(PRIO_PROCESS, 0, 15);
  return getppid() == parent;
}


static NSMutableDictionary *Reading(NSString *text, CGRect rect, CGSize size, float confidence) {
  CGRect box = CGRectIntegral(VNImageRectForNormalizedRect(rect, size.width, size.height));
  box = CGRectIntersection(box, (CGRect){CGPointZero, size});
  if (CGRectIsNull(box)) return nil;
  return [@{@"text": text, @"confidence": @(confidence), @"x": @(box.origin.x),
            @"y": @(size.height - CGRectGetMaxY(box)), @"w": @(box.size.width), @"h": @(box.size.height)} mutableCopy];
}

static NSArray *ReadWordParts(VNRecognizedText *reading, NSRange span, NSString *text, CGSize size) {
  static NSRegularExpression *script;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    script = [NSRegularExpression regularExpressionWithPattern:@"[\\p{Han}\\p{Hiragana}\\p{Katakana}]" options:0 error:nil];
  });
  NSRange all = NSMakeRange(0, text.length);
  if (!script || [script rangeOfFirstMatchInString:text options:0 range:all].location == NSNotFound) return nil;
  NSMutableArray *parts = [NSMutableArray array];
  __block NSUInteger start = 0;
  [text enumerateSubstringsInRange:all options:NSStringEnumerationByComposedCharacterSequences
                       usingBlock:^(NSString *part, NSRange range, NSRange enclosing, BOOL *stop) {
    NSUInteger end = start + [part lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    VNRectangleObservation *bounds = [reading boundingBoxForRange:NSMakeRange(span.location + range.location, range.length) error:nil];
    if (bounds) {
      NSMutableDictionary *box = Reading(part, bounds.boundingBox, size, reading.confidence);
      if (box) {
        [box removeObjectsForKeys:@[@"text", @"confidence"]];
        box[@"start"] = @(start);
        box[@"end"] = @(end);
        [parts addObject:box];
      }
    }
    start = end;
  }];
  return parts;
}

static CIImage *TextPicture(NSDictionary *input, ShatterError error) {
  CIImage *image = ShatterReadImage(input[@"path"], @"failed", @"The picture could not be read.", error);
  if (!image) return nil;
  if (CGRectIsEmpty(image.extent)) return ShatterFail(error, @"failed", @"The picture could not be read.");
  if (image.extent.size.width * image.extent.size.height > 134217728) {
    return ShatterFail(error, @"refused", @"Choose a smaller picture.");
  }
  return image;
}

static NSLock *indexLock;
static BOOL indexEnabled = YES;
static uint64_t indexGeneration = 1;
static VNRequest *indexRequest;

static NSError *VisionFailure(NSError *cause) {
  if (![cause.domain isEqual:VNErrorDomain]) return cause;
  if (cause.code == VNErrorTimeout) return ShatterRefusal(@"timeout", @"Vision timed out. Try again shortly.");
  BOOL busy = cause.code == VNErrorOutOfMemory || cause.code == VNErrorDataUnavailable;
#if __MAC_OS_X_VERSION_MAX_ALLOWED >= 270000
  if (@available(macOS 27.0, *)) busy |= cause.code == VNErrorResourceUnavailable;
#endif
  if (busy) return ShatterRefusal(@"busy", @"Vision needs more resources. Try again shortly.");
  return cause;
}

static BOOL VisionEngineError(NSError *cause) {
  if ([cause.domain isEqual:@"TextRecognition.CRImageReaderError"]) return YES;
  if (![cause.domain isEqual:VNErrorDomain]) return NO;
  return cause.code == VNErrorOperationFailed || cause.code == VNErrorInternalError ||
         cause.code == VNErrorUnknownError || cause.code == VNErrorTuriCoreErrorCode;
}

static BOOL PerformVision(VNImageRequestHandler *handler, VNRequest *request, uint64_t generation, ShatterError error) {
  NSError *cause = nil;
  if (!generation) {
    BOOL success = [handler performRequests:@[request] error:&cause];
    if (!success) *error = VisionFailure(cause);
    return success;
  }
  [indexLock lock];
  BOOL current = indexEnabled && generation == indexGeneration;
  if (current) indexRequest = request;
  [indexLock unlock];
  if (!current) {
    *error = ShatterRefusal(@"busy", @"Background reading was interrupted.");
    return NO;
  }
  BOOL success = NO;
  @try {
    success = [handler performRequests:@[request] error:&cause];
  } @finally {
    [indexLock lock];
    if (indexRequest == request) indexRequest = nil;
    current = indexEnabled && generation == indexGeneration;
    [indexLock unlock];
  }
  if (!current) *error = ShatterRefusal(@"busy", @"Background reading was interrupted.");
  else if (!success) *error = VisionFailure(cause);
  return current && success;
}

static BOOL PreferCPU(VNRequest *request) {
  Class cpu = NSClassFromString(@"MLCPUComputeDevice");
  NSDictionary *devices = [request supportedComputeStageDevicesAndReturnError:nil];
  BOOL assigned = NO;
  for (NSString *stage in devices) {
    for (id device in devices[stage]) {
      if (cpu && [device isKindOfClass:cpu]) {
        [request setComputeDevice:device forComputeStage:stage];
        assigned = YES;
        break;
      }
    }
  }
  return assigned;
}

static NSDictionary *ReadCodes(NSDictionary *input, CIImage *picture, uint64_t generation, ShatterError error);

typedef NS_ENUM(NSInteger, TextPass) { ReadPage, ReadBounded, ReadIndex, MeasureInk, ReadCrops };

static NSData *InkRaster(CIImage *original, NSProgress *work) {
  size_t w = original.extent.size.width, h = original.extent.size.height;
  if (!w || !h || w > 16384 || h > 16384 || w * h > 16000000 || work.cancelled) return nil;
  NSMutableData *data = [NSMutableData dataWithLength:w * h];
  static CIContext *context;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    context = [CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO}];
  });
  CGColorSpaceRef gray = CGColorSpaceCreateWithName(kCGColorSpaceGenericGrayGamma2_2);
  [context render:original toBitmap:data.mutableBytes rowBytes:w bounds:original.extent format:kCIFormatL8 colorSpace:gray];
  CGColorSpaceRelease(gray);
  for (size_t y = 0; y < h; y++) {
    if (work.cancelled) return nil;
    uint8_t *row = (uint8_t *)data.mutableBytes + y * w;
    size_t counts[256] = {}, peak = 0;
    for (size_t x = 0; x < w; x++) {
      uint8_t p = row[x];
      if (++counts[p] > counts[peak]) peak = p;
    }
    for (size_t x = 0; x < w; x++) {
      int delta = abs((int)row[x] - (int)peak);
      row[x] = delta < 16 ? 255 : MAX(0, 255 - delta * 5 / 4);
    }
  }
  return data;
}

static NSDictionary *InkBands(NSData *raster, size_t w, size_t h, NSProgress *work) {
  const uint8_t *pixels = raster.bytes;
  uint16_t cols[16384] = {};
  for (size_t y = 0; y < h; y++) {
    if (work.cancelled) return @{@"bands":@[], @"limited":@YES};
    for (size_t x = 0; x < w; x++) if (pixels[y*w+x] < 212) cols[x]++;
  }
  NSMutableArray *bands = [NSMutableArray array];
  size_t top = h, bottom = 0, runs = 0;
  for (size_t y = 0; y <= h && !work.cancelled; y++) {
    size_t weight = 0;
    if (y < h) {
      for (size_t x = 0; x < w; x++) if (cols[x] * 4 < h * 3 && pixels[y*w+x] < 212) weight++;
    }
    if (weight && weight * 2 < w) {
      top = MIN(top, y);
      bottom = y + 1;
    }
    if (top == h || (y < h && y < bottom + 1)) continue;
    size_t high = bottom - top;
    if (high <= 192) {
      size_t left = w, right = 0, start = w;
      NSMutableArray *spans = [NSMutableArray array];
      for (size_t x = 0; x <= w; x++) {
        BOOL ink = NO;
        if (x < w && cols[x] * 4 < h * 3) {
          for (size_t j = top; j < bottom; j++) {
            if (pixels[j*w+x] < 212) { ink = YES; break; }
          }
        }
        if (ink) {
          start = MIN(start, x);
        } else if (start < w) {
          size_t wide = x - start;
          if (high >= 3 || (wide >= 3 && wide <= high * 12)) {
            if (++runs > 4096) return @{@"bands":bands, @"limited":@YES};
            left = MIN(left, start);
            right = x;
            [spans addObject:@(start)];
            [spans addObject:@(right)];
          }
          start = w;
        }
        if (start < w || left == w || (x < w && x < right + high * 3 / 2)) continue;
        if (bands.count >= 512) return @{@"bands":bands, @"limited":@YES};
        [bands addObject:@{@"x":@(left), @"y":@(top), @"w":@(right-left), @"h":@(high), @"spans":spans}];
        spans = [NSMutableArray array];
        left = w;
      }
    }
    top = h;
  }
  return @{@"bands":bands, @"limited":@(work.cancelled)};
}

static CGSize InkSize(CGRect rect, BOOL broad) {
  CGFloat scale = MIN(4, MIN((broad ? 27 : 38) / rect.size.height, 1120 / rect.size.width));
  return CGSizeMake(ceil(rect.size.width * scale * (broad ? 1.2 : 1)), round(rect.size.height * scale));
}

static CIImage *InkSheet(NSData *raster, size_t w, size_t h, NSDictionary *input) {
  NSArray *bands = input[@"bands"], *crops = input[@"crops"];
  BOOL broad = [input[@"broad"] boolValue];
  if (!crops.count || crops.count > 10) return nil;
  const size_t pitch = 72, height = pitch * crops.count;
  size_t width = 160;
  for (NSArray *row in crops) {
    CGFloat end = 36;
    if (!row.count || row.count > 2) return nil;
    for (NSNumber *index in row) {
      if (index.unsignedIntegerValue >= bands.count) return nil;
      CGRect rect = ShatterRect(bands[index.unsignedIntegerValue]);
      if (CGRectIsEmpty(rect) || !CGRectContainsRect(CGRectMake(0, 0, w, h), rect)) return nil;
      end += InkSize(rect, broad).width + 18;
    }
    width = MAX(width, (size_t)end);
  }
  CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
  CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)raster);
  CGImageRef page = CGImageCreate(w, h, 8, 8, w, gray, (CGBitmapInfo)kCGImageAlphaNone, provider, NULL, false, kCGRenderingIntentDefault);
  CGDataProviderRelease(provider);
  CGContextRef sheet = CGBitmapContextCreate(NULL, width, height, 8, 0, gray, (CGBitmapInfo)kCGImageAlphaNone);
  CGColorSpaceRelease(gray);
  if (!sheet || !page) { CGContextRelease(sheet); CGImageRelease(page); return nil; }
  CGContextSetGrayFillColor(sheet, 1, 1);
  CGContextFillRect(sheet, CGRectMake(0, 0, width, height));
  CGContextSetInterpolationQuality(sheet, kCGInterpolationHigh);
  for (NSUInteger i = 0; i < crops.count; i++) {
    CGFloat x = 18;
    BOOL fragment = [input[@"fragments"] containsObject:@(i)];
    for (NSNumber *index in crops[i]) {
      CGRect rect = ShatterRect(bands[index.unsignedIntegerValue]);
      CGSize size = InkSize(rect, broad);
      CGImageRef crop = CGImageCreateWithImageInRect(page, rect);
      CGFloat high = size.height, wide = size.width;
      CGFloat y = height - (i + 1) * pitch + floor((pitch - high) / 2);
      if (crop) CGContextDrawImage(sheet, CGRectMake(x, y, wide, high), crop);
      CGImageRelease(crop);
      x += wide + (fragment ? 18 : 10);
    }
  }
  CGImageRelease(page);
  CGImageRef image = CGBitmapContextCreateImage(sheet);
  CGContextRelease(sheet);
  CIImage *result = image ? [CIImage imageWithCGImage:image] : nil;
  CGImageRelease(image);
  return result;
}

static NSDictionary *ReadText(NSDictionary *input, BOOL fast, uint64_t generation,
                              VNRecognizeTextRequest *request, NSProgress *work, uint64_t deadline, ShatterError error, TextPass pass) {
  if (pass == MeasureInk) {
    CIImage *picture = TextPicture(input, error);
    if (!picture) return nil;
    NSData *raster = InkRaster(picture, work);
    if (!raster) return @{@"bands":@[], @"limited":@YES, @"w":@(picture.extent.size.width), @"h":@(picture.extent.size.height)};
    NSMutableDictionary *ink = [InkBands(raster, picture.extent.size.width, picture.extent.size.height, work) mutableCopy];
    ink[@"w"] = @(picture.extent.size.width);
    ink[@"h"] = @(picture.extent.size.height);
    return ink;
  }
  if (!request) request = [VNRecognizeTextRequest new];
  request.recognitionLevel = fast ? VNRequestTextRecognitionLevelFast : VNRequestTextRecognitionLevelAccurate;
  request.usesLanguageCorrection = NO;
  request.preferBackgroundProcessing = [input[@"background"] boolValue];
  NSError *languageError = nil;
  NSArray *supported = [request supportedRecognitionLanguagesAndReturnError:&languageError];
  if (!supported) { *error = languageError; return nil; }
  if ([input[@"list"] boolValue]) return @{@"languages": supported};
  NSArray *languages = input[@"languages"] ?: @[];
  if (![languages isKindOfClass:NSArray.class] || ![[NSSet setWithArray:languages] isSubsetOfSet:[NSSet setWithArray:supported]]) {
    return ShatterFail(error, @"usage", @"Choose languages from text languages.");
  }
  if (languages.count) request.recognitionLanguages = languages;
  else request.automaticallyDetectsLanguage = YES;
  CIImage *original = TextPicture(input, error);
  if (!original) return nil;
  if (pass == ReadCrops) {
    NSData *raster = InkRaster(original, work);
    if (!raster) return @{@"lines":@[]};
    original = InkSheet(raster, original.extent.size.width, original.extent.size.height, input);
    if (!original) return @{@"lines":@[]};
    request.minimumTextHeight = 0.005;
  }
  CGSize size = original.extent.size;
  double percent = input[@"scale"] ? [input[@"scale"] doubleValue] : 100;
  if (![input[@"scale"] isKindOfClass:NSNumber.class] && input[@"scale"]) percent = 0;
  if (!(percent >= 50 && percent <= 200) || floor(percent) != percent) {
    return ShatterFail(error, @"usage", @"Choose a whole reading scale from 50 to 200 percent.");
  }
  CGFloat scale = percent / 100;
  if (size.width * size.height * scale * scale > 134217728 ||
      size.width * scale > 65536 || size.height * scale > 65536) {
    return ShatterFail(error, @"refused", @"Choose a smaller reading scale.");
  }
  CIImage *picture = scale == 1 ? original : [original imageByApplyingTransform:CGAffineTransformMakeScale(scale, scale)];

  if (work.cancelled) return ShatterFail(error, @"refused", @"The reading was canceled.");
  if (pass == ReadCrops && clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= deadline) return ShatterFail(error, @"timeout", @"The reading timed out.");
  VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCIImage:picture options:@{}];
  NSError *cause = nil;
  if (!PerformVision(handler, request, generation, &cause)) {
    if (!VisionEngineError(cause) || work.cancelled || clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= deadline) {
      *error = cause;
      return nil;
    }
    if ([cause.domain isEqual:@"TextRecognition.CRImageReaderError"]) PreferCPU(request);
    handler = [[VNImageRequestHandler alloc] initWithCIImage:picture options:@{}];
    if (work.cancelled || clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= deadline) {
      *error = cause;
      return nil;
    }
    os_log(OS_LOG_DEFAULT, "Vision retry %{public}ld", (long)cause.code);
    if (!PerformVision(handler, request, generation, error)) return nil;
  }
  NSMutableArray *lines = [NSMutableArray array], *strings = [NSMutableArray array];
  BOOL incomplete = NO;
  for (VNRecognizedTextObservation *result in request.results) {
    VNRecognizedText *best = [result topCandidates:1].firstObject;
    if (!best.string.length) { incomplete = YES; continue; }
    NSMutableDictionary *line = Reading(best.string, result.boundingBox, size, best.confidence);
    if (!line) { incomplete = YES; continue; }
    if (pass == ReadCrops) {
      [lines addObject:line];
      continue;
    }
    CGFloat dx = (result.topRight.x - result.topLeft.x) * size.width;
    CGFloat dy = (result.topRight.y - result.topLeft.y) * size.height;
    NSInteger turn = fabs(dy) > fabs(dx) ? (dy > 0 ? 1 : 3) : (dx < 0 ? 2 : 0);
    if (turn) line[@"turn"] = @(turn);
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
          if (!fast) continue;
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
        NSString *text = [best.string substringWithRange:part];
        NSMutableDictionary *item = Reading(text, bounds ? bounds.boundingBox : result.boundingBox, size, best.confidence);
        if (!bounds || !item) incomplete = YES;
        if (item) {
          if (generation || [input[@"parts"] boolValue]) {
            NSArray *parts = ReadWordParts(best, part, text, size);
            if (parts.count) item[@"parts"] = parts;
          }
          [words addObject:item];
        }
        start = i;
      }
    }
    if (!words.count) incomplete = YES;
    line[@"words"] = words;
    line[@"text"] = [[words valueForKey:@"text"] componentsJoinedByString:@" "];
    [lines addObject:line];
    [strings addObject:line[@"text"]];
  }
  NSMutableDictionary *page = [@{@"recognition": fast ? @"fast" : @"accurate", @"w": @(size.width), @"h": @(size.height),
                                 @"lines": lines, @"text": [strings componentsJoinedByString:@"\n"]} mutableCopy];
  if (incomplete) page[@"incomplete"] = @YES;
  if (generation) page[@"part_version"] = @1;
  if (generation || [input[@"with_codes"] boolValue]) {
    NSDictionary *codes = ReadCodes(input, original, generation, error);
    if (!codes && (!generation || [(*error).domain isEqual:@"busy"])) return nil;
    if (codes) page[@"codes"] = codes[@"codes"];
  }
  return page;
}

static NSDictionary *Recognize(NSDictionary *input, TextPass pass, ShatterError error) {
  BOOL background = pass == ReadIndex;
  BOOL bounded = pass == ReadBounded || pass == ReadCrops || pass == MeasureInk;
  if ([input[@"list"] boolValue]) {
    NSDictionary *accurate = ReadText(input, NO, 0, nil, nil, 0, error, ReadPage);
    if (!accurate) return nil;
    NSDictionary *fast = ReadText(input, YES, 0, nil, nil, 0, error, ReadPage);
    if (!fast) return nil;
    NSMutableDictionary *names = [NSMutableDictionary dictionary];
    NSLocale *locale = NSLocale.currentLocale;
    for (NSString *code in accurate[@"languages"]) names[code] = [locale displayNameForKey:NSLocaleIdentifier value:code] ?: code;
    return @{@"languages": accurate[@"languages"], @"fast": fast[@"languages"], @"names":names};
  }
  BOOL fast = ![input[@"accurate"] boolValue];
  if (fast && [input[@"languages"] isKindOfClass:NSArray.class]) {
    NSDictionary *available = ReadText(@{@"list": @YES}, YES, 0, nil, nil, 0, error, ReadPage);
    if (!available) return nil;
    for (NSString *language in input[@"languages"]) {
      if (![available[@"languages"] containsObject:language]) fast = NO;
    }
  }
  [indexLock lock];
  uint64_t generation = background && indexEnabled ? indexGeneration : 0;
  [indexLock unlock];
  if (background && !generation) {
    return ShatterFail(error, @"busy", @"Background reading is off.");
  }
  static dispatch_semaphore_t slots;
  static dispatch_once_t once;
  static dispatch_queue_t indexQueue;
  dispatch_once(&once, ^{
    slots = dispatch_semaphore_create(2);
    indexQueue = dispatch_queue_create("si.wlkr.shatter.index", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_BACKGROUND, 0));
  });
  if (dispatch_semaphore_wait(slots, DISPATCH_TIME_NOW)) {
    return ShatterFail(error, @"busy", @"Vision is reading other pictures. Try again shortly.");
  }
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  VNRecognizeTextRequest *request = bounded ? [VNRecognizeTextRequest new] : nil;
  NSProgress *work = bounded ? [NSProgress discreteProgressWithTotalUnitCount:1] : nil;
  __block NSDictionary *answer = nil;
  __block NSError *failure = nil;
  uint64_t duration = bounded && input[@"wait_ms"] ? MIN([input[@"wait_ms"] unsignedLongLongValue], 40000) : 40000;
  uint64_t deadline = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) + duration * NSEC_PER_MSEC;
  dispatch_async(background ? indexQueue : dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      @try {
        answer = ReadText(input, fast, generation, request, work, deadline, &failure, pass);
      } @catch (NSException *exception) {
        failure = ShatterRefusal(@"failed", @"Vision could not read the picture.");
      }
      dispatch_semaphore_signal(slots);
      dispatch_semaphore_signal(done);
    }
  });
  if (bounded) {
    for (;;) {
      uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
      BOOL gone = ShatterFilmClientGone(input);
      if (gone || now >= deadline) {
        [work cancel];
        [request cancel];
        return ShatterFail(error, gone ? @"refused" : @"timeout", gone ? @"The reading was canceled." : @"The reading timed out.");
      }
      if (!dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, MIN(deadline - now, 20 * NSEC_PER_MSEC)))) break;
    }
  } else if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_SEC))) {
    if (background) {
      [indexLock lock];
      VNRequest *cancel = generation == indexGeneration ? indexRequest : nil;
      if (generation == indexGeneration) indexGeneration++;
      [indexLock unlock];
      [cancel cancel];
    }
    return ShatterFail(error, @"timeout", @"Vision is still preparing recognition. Try again shortly.");
  }
  if (!answer) *error = failure ?: ShatterRefusal(@"failed", @"Vision could not read the picture.");
  return answer;
}

static NSDictionary *ReadCodes(NSDictionary *input, CIImage *picture, uint64_t generation, ShatterError error) {
  if (!picture) return nil;
  CGSize size = picture.extent.size;
  VNDetectBarcodesRequest *request = [VNDetectBarcodesRequest new];
  request.preferBackgroundProcessing = [input[@"background"] boolValue];
  VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCIImage:picture options:@{}];
  if (!PerformVision(handler, request, generation, error)) return nil;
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

static ShatterOp const MakeCode = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *kind = input[@"kind"] ?: @"qr";
  NSString *out = input[@"out"];
  NSString *text = input[@"text"];
  for (NSString *key in @[@"scale", @"size"]) {
    id value = input[key];
    if (!value) continue;
    if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID() ||
        [value doubleValue] != [value integerValue] || [value integerValue] < 1) {
      return ShatterFail(error, @"usage", @"Choose a whole number for the code size or scale.");
    }
  }
  if (input[@"size"] && (input[@"scale"] || ![kind isEqual:@"qr"] || [input[@"size"] integerValue] < 64 || [input[@"size"] integerValue] > 2048)) {
    return ShatterFail(error, @"usage", @"Choose a QR size from 64 to 2048 without a scale.");
  }
  NSInteger scale = [input[@"scale"] integerValue] ?: 8;
  NSDictionary *filters = @{@"qr": @"CIQRCodeGenerator", @"code128": @"CICode128BarcodeGenerator",
                            @"aztec": @"CIAztecCodeGenerator", @"pdf417": @"CIPDF417BarcodeGenerator"};
  if (![kind isKindOfClass:NSString.class] || !filters[kind] || ![text isKindOfClass:NSString.class] || !text.length || !ShatterPath(out) || !out.isAbsolutePath || scale < 1 || scale > 16) {
    return ShatterFail(error, @"usage", @"Choose qr, code128, aztec or pdf417, text, a PNG path and a scale from 1 to 16.");
  }
  CIFilter *filter = [CIFilter filterWithName:filters[kind]];
  NSData *message = [text dataUsingEncoding:[kind isEqual:@"code128"] ? NSASCIIStringEncoding : NSUTF8StringEncoding];
  if (!message || message.length > 3000 || ([kind isEqual:@"code128"] && message.length > 128)) {
    return ShatterFail(error, @"usage", @"Choose a shorter message. Code 128 needs ASCII.");
  }
  [filter setValue:message forKey:@"inputMessage"];
  CIImage *code = filter.outputImage;
  if (!code || CGRectIsEmpty(code.extent)) return ShatterFail(error, @"refused", @"This code cannot hold that message.");
  CGRect frame = CGRectInset(code.extent, -4, -4);
  NSInteger size = [input[@"size"] integerValue];
  if (size) {
    scale = size / (NSInteger)frame.size.width;
    if (scale < 1) return ShatterFail(error, @"refused", @"Choose a larger QR size to keep the white margin.");
  }
  NSInteger w = size ?: frame.size.width * scale, h = size ?: frame.size.height * scale;
  if (w * h > 33554432) return ShatterFail(error, @"refused", @"Choose a smaller scale.");
  NSDictionary *info = @{@"path": out, @"kind": kind, @"w": @(w), @"h": @(h), @"changed": [input[@"dry"] boolValue] ? @NO : @YES, @"dry": @([input[@"dry"] boolValue])};
  if ([input[@"dry"] boolValue]) return info;
  CGImageRef bars = [[CIContext context] createCGImage:code fromRect:code.extent];
  NSBitmapImageRep *png = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
  CGContextRef ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:png].CGContext;
  if (!ctx || !bars) {
    if (bars) CGImageRelease(bars);
    return ShatterFail(error, @"failed", @"Could not draw this code.");
  }
  CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
  CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
  CGContextSetInterpolationQuality(ctx, kCGInterpolationNone);
  NSInteger bw = CGImageGetWidth(bars) * scale, bh = CGImageGetHeight(bars) * scale;
  CGContextDrawImage(ctx, CGRectMake((w - bw) / 2, (h - bh) / 2, bw, bh), bars);
  CGImageRelease(bars);
  NSData *data = [png representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
  if (!ShatterWriteImage(data, out, NSDataWritingWithoutOverwriting, error)) return nil;
  return info;
};

void ShatterOpenText(void) {
  indexLock = [NSLock new];
  ShatterRegister(@"text.index-set", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    [indexLock lock];
    BOOL enabled = [input[@"enabled"] boolValue];
    indexEnabled = enabled;
    indexGeneration++;
    VNRequest *cancel = indexRequest;
    [indexLock unlock];
    [cancel cancel];
    return @{@"enabled": @(enabled)};
  });
  ShatterRegister(@"codes.read", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return ReadCodes(input, TextPicture(input, error), 0, error);
  });
  ShatterRegister(@"codes.make", MakeCode);
  ShatterRegister(@"text.ink", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Recognize(input, MeasureInk, error);
  });
  ShatterRegister(@"text.review", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Recognize(input, ReadCrops, error);
  });
  ShatterRegister(@"text.read", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Recognize(input, ReadPage, error);
  });
  ShatterRegister(@"text.read-bounded", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Recognize(input, ReadBounded, error);
  });
  ShatterRegister(@"text.index", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Recognize(input, ReadIndex, error);
  });
  ShatterRegister(@"text.capacity", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    host_cpu_load_info_data_t load;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    mach_port_t host = mach_host_self();
    kern_return_t result = host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&load, &count);
    mach_port_deallocate(mach_task_self(), host);
    if (result != KERN_SUCCESS) return ShatterFail(error, @"failed", @"Could not read processor activity.");
    NSProcessInfo *process = NSProcessInfo.processInfo;
    uint64_t busy = (uint64_t)load.cpu_ticks[CPU_STATE_USER] + load.cpu_ticks[CPU_STATE_SYSTEM] + load.cpu_ticks[CPU_STATE_NICE];
    return @{@"busy":@(busy), @"idle":@(load.cpu_ticks[CPU_STATE_IDLE]),
             @"low_power":@(process.lowPowerModeEnabled), @"thermal":@(process.thermalState)};
  });
}
