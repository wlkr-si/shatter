#import "support.h"
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static inline CIImage *ShatterReadImage(NSString *path, NSString *code, NSString *message, NSError **error) {
  if (![path isKindOfClass:NSString.class] || !path.length) return ShatterFail(error, @"usage", @"Give a picture path.");
  if (![NSFileManager.defaultManager fileExistsAtPath:path]) return ShatterFail(error, @"not-found", @"The picture was not found.");
  CIImage *image = [CIImage imageWithContentsOfURL:[NSURL fileURLWithPath:path] options:@{kCIImageApplyOrientationProperty: @YES}];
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

static inline BOOL ShatterWriteImage(NSData *data, NSString *path, NSDataWritingOptions mode, NSError **error) {
  if ([data writeToFile:path options:mode error:error]) return YES;
  if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
  return NO;
}
