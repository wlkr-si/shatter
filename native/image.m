#import "image.h"
#import <CommonCrypto/CommonDigest.h>

static NSString *InputPath(NSDictionary *input) {
  return input[@"path"] ?: input[@"in"] ?: input[@"source"];
}

static NSString *Format(NSString *extension) {
  NSString *name = extension.lowercaseString;
  if ([name isEqual:@"jpg"]) return @"jpeg";
  if ([name isEqual:@"tif"]) return @"tiff";
  if ([name isEqual:@"heif"]) return @"heic";
  return name;
}

static UTType *Destination(NSString *format, ShatterError error) {
  NSDictionary *types = @{@"png": UTTypePNG, @"jpeg": UTTypeJPEG, @"heic": UTTypeHEIC,
                          @"tiff": UTTypeTIFF, @"gif": UTTypeGIF, @"webp": UTTypeWebP};
  UTType *type = types[format];
  if (!type) return ShatterFail(error, @"usage", @"Choose png, jpeg, heic, tiff, gif or webp.");
  NSArray *writers = CFBridgingRelease(CGImageDestinationCopyTypeIdentifiers());
  if (![writers containsObject:type.identifier]) {
    return ShatterFail(error, @"refused", [NSString stringWithFormat:@"This Mac cannot write %@ pictures.", format]);
  }
  return type;
}

static CGImageSourceRef OpenPicture(NSString *path, ShatterError error) {
  if (!ShatterPath(path)) {
    *error = ShatterRefusal(@"usage", @"Give the path of a picture.");
    return NULL;
  }
  if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
    *error = ShatterRefusal(@"not-found", @"The picture was not found.");
    return NULL;
  }
  CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
  if (!source) *error = ShatterRefusal(@"failed", @"ImageIO could not open this picture.");
  return source;
}

static NSDictionary *PictureInfo(CGImageSourceRef source, ShatterError error) {
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  NSNumber *w = properties[(__bridge NSString *)kCGImagePropertyPixelWidth];
  NSNumber *h = properties[(__bridge NSString *)kCGImagePropertyPixelHeight];
  if (w.integerValue <= 0 || h.integerValue <= 0) return ShatterFail(error, @"failed", @"The file has no readable picture.");
  NSInteger orientation = [properties[(__bridge NSString *)kCGImagePropertyOrientation] integerValue];
  BOOL swap = orientation >= 5 && orientation <= 8;
  NSString *type = (__bridge NSString *)CGImageSourceGetType(source);
  return @{@"w": swap ? h : w, @"h": swap ? w : h,
           @"format": Format([UTType typeWithIdentifier:type].preferredFilenameExtension) ?: type,
           @"profile": properties[(__bridge NSString *)kCGImagePropertyProfileName] ?: @"",
           @"alpha": properties[(__bridge NSString *)kCGImagePropertyHasAlpha] ?: @NO,
           @"orientation": @(orientation ?: 1), @"frames": @(CGImageSourceGetCount(source))};
}

static CGImageRef Decode(CGImageSourceRef source, NSInteger limit, ShatterError error) {
  NSDictionary *info = PictureInfo(source, error);
  if (!info || !ShatterPictureFits(source, error)) return NULL;
  NSInteger w = [info[@"w"] integerValue], h = [info[@"h"] integerValue];
  double ratio = limit ? MIN(1, limit / (double)MAX(w, h)) : 1;
  if (limit < 0 || ceil(w * ratio) * ceil(h * ratio) > 134217728) {
    *error = ShatterRefusal(@"refused", @"Choose a smaller picture or thumbnail size.");
    return NULL;
  }
  CGImageRef image;
  if ([info[@"orientation"] integerValue] == 1 && (!limit || MAX(w, h) <= limit)) {
    image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
  } else {
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                              (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                              (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(limit ? MIN(limit, MAX(w, h)) : MAX(w, h))};
    image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
  }
  if (!image) *error = ShatterRefusal(@"failed", @"ImageIO could not read the pixels.");
  return image;
}

static NSData *EncodePicture(CGImageRef image, UTType *type, double quality, BOOL keepProfile, ShatterError error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGColorSpaceRef space = CGImageGetColorSpace(image);
  BOOL rgb = keepProfile && space && CGColorSpaceGetModel(space) == kCGColorSpaceModelRGB;
  space = rgb ? CGColorSpaceRetain(space) : CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  BOOL opaque = [type isEqual:UTTypeJPEG];
  CGContextRef canvas = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)(opaque ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast));
  CGColorSpaceRelease(space);
  if (!canvas) return ShatterFail(error, @"failed", @"Could not allocate the picture.");
  CGRect bounds = CGRectMake(0, 0, w, h);
  if (opaque) {
    CGContextSetRGBFillColor(canvas, 1, 1, 1, 1);
    CGContextFillRect(canvas, bounds);
  }
  CGContextDrawImage(canvas, bounds, image);
  CGImageRef pixels = CGBitmapContextCreateImage(canvas);
  CGContextRelease(canvas);
  NSMutableData *bytes = [NSMutableData data];
  CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)bytes, (__bridge CFStringRef)type.identifier, 1, NULL);
  BOOL ok = NO;
  if (dest && pixels) {
    NSDictionary *options = @{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality: @(quality)};
    CGImageDestinationAddImage(dest, pixels, (__bridge CFDictionaryRef)options);
    ok = CGImageDestinationFinalize(dest);
  }
  if (dest) CFRelease(dest);
  CGImageRelease(pixels);
  if (!ok) *error = ShatterRefusal(@"failed", @"ImageIO could not encode this picture.");
  return ok ? bytes : nil;
}

static NSDictionary *WritePicture(CGImageSourceRef source, NSDictionary *input, BOOL thumb, ShatterError error) {
  NSString *out = input[@"out"];
  if (!ShatterPath(out)) {
    return ShatterFail(error, @"usage", @"Give an output path.");
  }
  NSString *format = Format(input[@"format"] ?: (out.pathExtension.length ? out.pathExtension : (thumb ? @"jpeg" : @"png")));
  UTType *type = Destination(format, error);
  if (!type) return nil;
  double quality = [(input[@"quality"] ?: @0.9) doubleValue];
  if (quality > 1) quality /= 100;
  NSInteger limit = [(input[@"max"] ?: input[@"size"] ?: (thumb ? @400 : @0)) integerValue];
  if (quality < 0 || quality > 1 || !isfinite(quality) || limit < (thumb ? 1 : 0) || limit > 32768) {
    return ShatterFail(error, @"usage", @"Use quality 0 to 100 and a size between 1 and 32768.");
  }
  if ([input[@"dry"] boolValue]) {
    if (!PictureInfo(source, error)) return nil;
    return @{@"dry": @YES, @"changed": @NO, @"format": format, @"path": out};
  }
  CGImageRef pixels = Decode(source, limit, error);
  if (!pixels) return nil;
  BOOL keep = [input[@"profile"] isEqual:@"source"] || [input[@"preserve"] boolValue];
  NSData *bytes = EncodePicture(pixels, type, quality, keep, error);
  size_t w = CGImageGetWidth(pixels), h = CGImageGetHeight(pixels);
  CGImageRelease(pixels);
  if (!bytes) return nil;
  NSDataWritingOptions mode = [input[@"exclusive"] boolValue] ? NSDataWritingWithoutOverwriting : NSDataWritingAtomic;
  NSError *cause = nil;
  if (![bytes writeToFile:out options:mode error:&cause]) {
    *error = cause;
    if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
    return nil;
  }
  return @{@"changed": @YES, @"path": out, @"out": out, @"format": format, @"w": @(w), @"h": @(h), @"bytes": @(bytes.length)};
}

static NSDictionary *Convert(NSDictionary *input, BOOL thumb, ShatterError error) {
  NSString *path = InputPath(input);
  NSString *out = input[@"out"];
  if ([path.stringByResolvingSymlinksInPath isEqual:out.stringByResolvingSymlinksInPath]) {
    return ShatterFail(error, @"conflict", @"Choose an output path different from the original.");
  }
  CGImageSourceRef source = OpenPicture(path, error);
  if (!source) return nil;
  NSDictionary *result = WritePicture(source, input, thumb, error);
  CFRelease(source);
  return result;
}

static NSPasteboard *Board(NSDictionary *input) {
  NSString *name = input[@"pasteboard"];
  if (name.length && ![name isEqual:NSPasteboardNameGeneral]) return [NSPasteboard pasteboardWithName:name];
  if (!shatter_resident() || [NSProcessInfo.processInfo.environment[@"SHATTER_DEV"] isEqual:@"1"]) {
    return [NSPasteboard pasteboardWithName:[NSString stringWithFormat:@"si.wlkr.shatter.dev.%d", getpid()]];
  }
  return NSPasteboard.generalPasteboard;
}

static NSURL *ClipboardFolder(NSString *root, NSPasteboard *board) {
  NSData *name = [board.name dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(name.bytes, (CC_LONG)name.length, digest);
  NSMutableString *key = [NSMutableString stringWithCapacity:sizeof digest * 2];
  for (size_t i = 0; i < sizeof digest; i++) [key appendFormat:@"%02x", digest[i]];
  return [[NSURL fileURLWithPath:root isDirectory:YES] URLByAppendingPathComponent:key isDirectory:YES];
}

static NSDictionary *WriteClipboard(NSPasteboardItem *item, NSData *png, NSDictionary *input, ShatterError error) {
  NSPasteboard *board = Board(input);
  NSString *root = input[@"file_cache"];
  NSURL *folder = root.length ? ClipboardFolder(root, board) : nil;
  NSFileManager *files = NSFileManager.defaultManager;
  @synchronized (NSPasteboard.class) {
    if (input[@"if_change"] && board.changeCount != [input[@"if_change"] integerValue]) return @{@"changed": @NO};
    NSURL *file = nil;
    if (folder && png) {
      NSError *cause = nil;
      if (![files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&cause])
        { *error = cause; return nil; }
      NSString *name = [NSString stringWithFormat:@"Shatter-%@.png", NSUUID.UUID.UUIDString];
      file = [folder URLByAppendingPathComponent:name isDirectory:NO];
      if (![png writeToURL:file options:NSDataWritingAtomic error:&cause]) { *error = cause; return nil; }
      if (![item setString:file.absoluteString forType:NSPasteboardTypeFileURL]) {
        [files removeItemAtURL:file error:nil];
        return ShatterFail(error, @"failed", @"Could not attach the picture as a file.");
      }
    }
    [board clearContents];
    if (![board writeObjects:@[item]]) {
      if (file) [files removeItemAtURL:file error:nil];
      return ShatterFail(error, @"busy", @"The clipboard changed. Try copying again.");
    }
    if (folder) {
      for (NSURL *old in [files contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:nil]) {
        NSString *base = old.lastPathComponent.stringByDeletingPathExtension;
        if (![base hasPrefix:@"Shatter-"] || ![old.pathExtension isEqual:@"png"] || [old isEqual:file]) continue;
        if ([[NSUUID alloc] initWithUUIDString:[base substringFromIndex:8]]) unlink(old.fileSystemRepresentation);
      }
    }
    return @{@"changed": @YES, @"kind": png ? @"image" : @"text", @"change": @(board.changeCount)};
  }
}

static NSDictionary *Copy(NSDictionary *input, ShatterError error) {
  if (input[@"if_change"] && Board(input).changeCount != [input[@"if_change"] integerValue]) return @{@"changed": @NO};
  NSPasteboardItem *item = [NSPasteboardItem new];
  NSString *text = input[@"text"];
  NSString *path = InputPath(input);
  NSData *data = nil;
  if (text) {
    if (![item setString:text forType:NSPasteboardTypeString]) return nil;
  } else {
    CGImageSourceRef source = OpenPicture(path, error);
    if (!source) return nil;
    CGImageRef pixels = Decode(source, 0, error);
    CFRelease(source);
    if (!pixels) return nil;
    data = EncodePicture(pixels, UTTypePNG, 1, NO, error);
    CGImageRelease(pixels);
    if (!data || ![item setData:data forType:NSPasteboardTypePNG]) return nil;
  }
  return WriteClipboard(item, data, input, error);
}

static NSDictionary *Paste(NSDictionary *input, ShatterError error) {
  NSPasteboard *board = Board(input);
  NSString *type = [board availableTypeFromArray:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF, UTTypeJPEG.identifier, UTTypeHEIC.identifier, UTTypeGIF.identifier, UTTypeWebP.identifier]];
  if (type && ![input[@"kind"] isEqual:@"text"]) {
    NSData *bytes = [board dataForType:type];
    CGImageSourceRef source = bytes ? CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL) : NULL;
    if (!source) return ShatterFail(error, @"failed", @"The picture on the clipboard could not be read.");
    NSMutableDictionary *answer = [(input[@"out"] ? WritePicture(source, input, NO, error) : PictureInfo(source, error)) mutableCopy];
    CFRelease(source);
    answer[@"kind"] = @"image";
    return answer;
  }
  NSString *text = [board stringForType:NSPasteboardTypeString];
  if (text && !input[@"out"] && ![input[@"kind"] isEqual:@"image"]) return @{@"text": text, @"kind": @"text"};
  return ShatterFail(error, @"not-found", @"The clipboard has no matching picture or text.");
}

void ShatterOpenImage(void) {
  ShatterRegister(@"image.info", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    CGImageSourceRef source = OpenPicture(InputPath(input), error);
    if (!source) return nil;
    NSMutableDictionary *answer = [PictureInfo(source, error) mutableCopy];
    CFRelease(source);
    answer[@"path"] = InputPath(input);
    return answer;
  });
  ShatterRegister(@"image.convert", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Convert(input, NO, error);
  });
  ShatterRegister(@"image.thumb", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Convert(input, YES, error);
  });
  ShatterRegister(@"clipboard.read", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Paste(input, error);
  });
  ShatterRegister(@"clipboard.write", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return Copy(input, error);
  });
}
