#import "support.h"
#import <CoreImage/CoreImage.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static inline BOOL ShatterDisplayP3(CGColorSpaceRef space) {
  return space && [(__bridge NSString *)CGColorSpaceGetName(space) isEqual:(__bridge NSString *)kCGColorSpaceDisplayP3];
}

NSData *ShatterReadMedia(NSString *path, NSUInteger megabytes, ShatterError error);
NSDictionary *ShatterPictureInfo(CGImageSourceRef source, ShatterError error);
NSString *ShatterAnimationDictionary(NSString *type);
double ShatterAnimationDelay(NSDictionary *timing);
CGImageRef ShatterCopyAnimationFrame(CGImageSourceRef source, NSUInteger index, NSDictionary *info, size_t limit, ShatterError error) CF_RETURNS_RETAINED;
BOOL ShatterPictureFits(CGImageSourceRef source, ShatterError error);
CGImageSourceRef ShatterOpenPicture(NSString *path, NSData **bytes, ShatterError error) CF_RETURNS_RETAINED;
CIImage *ShatterOrientedImage(CGImageRef image, int orientation);
CIImage *ShatterReadImage(NSString *path, NSString *code, NSString *message, ShatterError error);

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

BOOL ShatterFilmClientGone(NSDictionary *input);
BOOL ShatterPublish(int from, const char *source, int to, const char *name);
BOOL ShatterWriteImage(NSData *data, NSString *path, NSDataWritingOptions mode, ShatterError error);
BOOL ShatterWriteImageForRequest(NSData *data, NSString *path, NSDataWritingOptions mode, NSDictionary *input, ShatterError error);
NSPasteboard *ShatterBoard(NSDictionary *input);
NSDictionary *ShatterBoardAccess(BOOL read, ShatterError error, NSDictionary *(^work)(ShatterError));
BOOL ShatterPrivateBoard(NSPasteboard *board, NSArray<NSPasteboardItem *> *items);
BOOL ShatterRGBA(CGImageRef image, CGColorSpaceRef space, void *pixels, size_t stride);
NSData *ShatterIndexedPixels(CGImageRef image, unsigned limit, BOOL dither, NSMutableData *palette, ShatterError error);
NSDictionary *ShatterPictureOptions(NSDictionary *input, BOOL thumb, ShatterError error);
NSDictionary *ShatterWritePicture(CGImageRef image, NSDictionary *input, ShatterError error);
typedef CGImageRef (^ShatterFrameEdit)(CGImageRef source, ShatterError error);
NSDictionary *ShatterWriteEditedAnimation(CGImageRef first, NSDictionary *input, ShatterFrameEdit edit, ShatterError error);
typedef CGImageRef (^ShatterAnimationFrame)(NSUInteger i, NSUInteger count, size_t w, size_t h, ShatterError error);
NSDictionary *ShatterWriteAnimation(NSDictionary *input, NSDictionary *options, size_t w, size_t h,
                                   NSArray<NSNumber *> *times, NSInteger loops, ShatterAnimationFrame frameAt, ShatterError error);
void ShatterOpenAnimation(void);
