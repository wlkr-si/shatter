#import "support.h"
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static inline BOOL ShatterDisplayP3(CGColorSpaceRef space) {
  return space && [(__bridge NSString *)CGColorSpaceGetName(space) isEqual:(__bridge NSString *)kCGColorSpaceDisplayP3];
}

static inline BOOL ShatterPictureFits(CGImageSourceRef source, ShatterError error) {
  NSDictionary *info = source ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL)) : nil;
  double w = [info[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue];
  double h = [info[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue];
  if (w * h <= 134217728) return YES;
  ShatterFail(error, @"refused", @"Choose a picture up to 128 megapixels.");
  return NO;
}

static inline CIImage *ShatterReadImage(NSString *path, NSString *code, NSString *message, ShatterError error) {
  if (![path isKindOfClass:NSString.class] || !path.length) return ShatterFail(error, @"usage", @"Give a picture path.");
  if (![NSFileManager.defaultManager fileExistsAtPath:path]) return ShatterFail(error, @"not-found", @"The picture was not found.");
  NSURL *url = [NSURL fileURLWithPath:path];
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
  BOOL fits = ShatterPictureFits(source, error);
  if (source) CFRelease(source);
  if (!fits) return nil;
  CIImage *image = [CIImage imageWithContentsOfURL:url options:@{kCIImageApplyOrientationProperty: @YES}];
  return image ?: ShatterFail(error, code, message);
}

static inline NSData *ShatterEncodeImage(CGImageRef image, UTType *type, NSNumber *quality) {
  if (!image) return nil;
  NSMutableData *data = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data, (__bridge CFStringRef)type.identifier, 1, NULL);
  if (!dest) return nil;
  NSDictionary *options = quality ? @{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality: quality} : nil;
  CGImageDestinationAddImage(dest, image, (__bridge CFDictionaryRef)options);
  BOOL ok = CGImageDestinationFinalize(dest);
  CFRelease(dest);
  return ok ? data : nil;
}

static inline BOOL ShatterWriteImage(NSData *data, NSString *path, NSDataWritingOptions mode, ShatterError error) {
  NSError *cause = nil;
  if ([data writeToFile:path options:mode error:&cause]) return YES;
  *error = cause;
  if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
  return NO;
}

NSPasteboard *ShatterBoard(NSDictionary *input);
NSDictionary *ShatterWriteBoard(NSDictionary *input, NSData *png, BOOL clear, ShatterError error);
NSDictionary *ShatterBoardAccess(BOOL read, ShatterError error, NSDictionary *(^work)(ShatterError));
BOOL ShatterPrivateBoard(NSPasteboard *board, NSArray<NSPasteboardItem *> *items);
BOOL ShatterRGBA(CGImageRef image, CGColorSpaceRef space, void *pixels, size_t stride);
NSData *ShatterIndexedPixels(CGImageRef image, unsigned limit, BOOL dither, NSMutableData *palette, ShatterError error);
NSDictionary *ShatterPictureOptions(NSDictionary *input, BOOL thumb, ShatterError error);
NSDictionary *ShatterWritePicture(CGImageRef image, NSDictionary *input, ShatterError error);
typedef CGImageRef (^ShatterAnimationFrame)(NSUInteger i, NSUInteger count, size_t w, size_t h, ShatterError error);
NSDictionary *ShatterWriteAnimation(NSDictionary *input, NSDictionary *options, size_t w, size_t h,
                                   NSArray<NSNumber *> *times, NSInteger loops, ShatterAnimationFrame frameAt, ShatterError error);
void ShatterOpenAnimation(void);
