#import "image.h"

CGImageRef ShatterRenderFrame(CGImageRef frame, NSDictionary *edit, ShatterError error) CF_RETURNS_RETAINED;
CGImageRef ShatterMarkedImage(CGImageRef source, size_t w, size_t h, NSArray *marks, BOOL preserveAlpha) CF_RETURNS_RETAINED;
CGImageRef ShatterCutArea(CGImageRef image, NSRect pixels, NSRect points, CGFloat scale, NSArray *areas, ShatterError error) CF_RETURNS_RETAINED;
CGImageRef ShatterCropImage(CGImageRef image, NSRect pixels, NSArray *shapes) CF_RETURNS_RETAINED;
NSDictionary *ShatterDraftField(NSDictionary *mark);
void ShatterDrawDraft(CGImageRef base, NSDictionary *mark);

static inline CGContextRef ShatterCanvas(CGSize size) {
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGContextRef canvas = CGBitmapContextCreate(NULL, size.width, size.height, 8, 0, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  return canvas;
}

static inline CIImage *ShatterShift(CIImage *image, CGFloat x, CGFloat y) {
  return [image imageByApplyingTransform:CGAffineTransformMakeTranslation(x, y)];
}

static inline unsigned ShatterHex(NSString *hex) {
  unsigned rgba = 0;
  [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&rgba];
  return hex.length == 7 ? (rgba << 8) | 255 : rgba;
}

static inline NSColor *ShatterColor(NSString *hex) {
  unsigned rgba = ShatterHex(hex);
  return [NSColor colorWithSRGBRed:(rgba >> 24) / 255.0 green:((rgba >> 16) & 255) / 255.0
                            blue:((rgba >> 8) & 255) / 255.0 alpha:(rgba & 255) / 255.0];
}

static inline BOOL ShatterWritePNG(CGImageRef image, NSString *path, NSString *failure, NSString *conflict, ShatterError error) {
  NSData *png = ShatterEncodeImage(image, UTTypePNG, nil);
  if (!png) {
    *error = ShatterRefusal(@"failed", failure);
    return NO;
  }
  return ShatterWriteNew(png, path, conflict, error);
}
