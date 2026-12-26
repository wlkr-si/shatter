#import "bridge.h"
#import <CommonCrypto/CommonDigest.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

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

static UTType *Destination(NSString *format, NSError **error) {
  NSDictionary *types = @{@"png": UTTypePNG, @"jpeg": UTTypeJPEG, @"heic": UTTypeHEIC,
                          @"tiff": UTTypeTIFF, @"gif": UTTypeGIF, @"webp": UTTypeWebP};
  UTType *type = types[format];
  if (!type) {
    *error = ShatterRefusal(@"usage", @"Choose png, jpeg, heic, tiff, gif or webp.");
    return nil;
  }
  NSArray *writers = CFBridgingRelease(CGImageDestinationCopyTypeIdentifiers());
  if (![writers containsObject:type.identifier]) {
    *error = ShatterRefusal(@"refused", [NSString stringWithFormat:@"This Mac cannot write %@ pictures.", format]);
    return nil;
  }
  return type;
}

static CGImageSourceRef OpenPicture(NSString *path, NSError **error) {
  if (![path isKindOfClass:NSString.class] || !path.length || [path containsString:@"\0"]) {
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

static NSDictionary *PictureInfo(CGImageSourceRef source, NSError **error) {
  NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
  NSNumber *w = properties[(__bridge NSString *)kCGImagePropertyPixelWidth];
  NSNumber *h = properties[(__bridge NSString *)kCGImagePropertyPixelHeight];
  if (w.integerValue <= 0 || h.integerValue <= 0) {
    *error = ShatterRefusal(@"failed", @"The file has no readable picture.");
    return nil;
  }
  NSInteger orientation = [properties[(__bridge NSString *)kCGImagePropertyOrientation] integerValue];
  BOOL swap = orientation >= 5 && orientation <= 8;
  NSString *type = (__bridge NSString *)CGImageSourceGetType(source);
  return @{@"w": swap ? h : w, @"h": swap ? w : h,
           @"format": Format([UTType typeWithIdentifier:type].preferredFilenameExtension) ?: type,
           @"profile": properties[(__bridge NSString *)kCGImagePropertyProfileName] ?: @"",
           @"alpha": properties[(__bridge NSString *)kCGImagePropertyHasAlpha] ?: @NO,
           @"orientation": @(orientation ?: 1), @"frames": @(CGImageSourceGetCount(source))};
}

static CGImageRef Decode(CGImageSourceRef source, NSInteger limit, NSError **error) {
  NSDictionary *info = PictureInfo(source, error);
  if (!info) return NULL;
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

static NSData *EncodePicture(CGImageRef image, UTType *type, double quality, BOOL keepProfile, NSError **error) {
  size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
  CGColorSpaceRef space = CGImageGetColorSpace(image);
  BOOL rgb = keepProfile && space && CGColorSpaceGetModel(space) == kCGColorSpaceModelRGB;
  space = rgb ? CGColorSpaceRetain(space) : CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  BOOL opaque = [type isEqual:UTTypeJPEG];
  CGContextRef canvas = CGBitmapContextCreate(NULL, w, h, 8, 0, space, (CGBitmapInfo)(opaque ? kCGImageAlphaNoneSkipLast : kCGImageAlphaPremultipliedLast));
  CGColorSpaceRelease(space);
  if (!canvas) {
    *error = ShatterRefusal(@"failed", @"Could not allocate the picture.");
    return nil;
  }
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

static NSDictionary *WritePicture(CGImageSourceRef source, NSDictionary *input, BOOL thumb, NSError **error) {
  NSString *out = input[@"out"];
  if (![out isKindOfClass:NSString.class] || !out.length || [out containsString:@"\0"]) {
    *error = ShatterRefusal(@"usage", @"Give an output path.");
    return nil;
  }
  NSString *format = Format(input[@"format"] ?: (out.pathExtension.length ? out.pathExtension : (thumb ? @"jpeg" : @"png")));
  UTType *type = Destination(format, error);
  if (!type) return nil;
  double quality = [(input[@"quality"] ?: @0.9) doubleValue];
  if (quality > 1) quality /= 100;
  NSInteger limit = [(input[@"max"] ?: input[@"size"] ?: (thumb ? @400 : @0)) integerValue];
  if (quality < 0 || quality > 1 || !isfinite(quality) || limit < (thumb ? 1 : 0) || limit > 32768) {
    *error = ShatterRefusal(@"usage", @"Use quality 0 to 100 and a size between 1 and 32768.");
    return nil;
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
  if (![bytes writeToFile:out options:mode error:error]) {
    if ((*error).code == NSFileWriteFileExistsError) *error = ShatterRefusal(@"conflict", @"Choose a new output path.");
    return nil;
  }
  return @{@"changed": @YES, @"path": out, @"out": out, @"format": format, @"w": @(w), @"h": @(h), @"bytes": @(bytes.length)};
}

static NSDictionary *Convert(NSDictionary *input, BOOL thumb, NSError **error) {
  NSString *path = InputPath(input);
  NSString *out = input[@"out"];
  if ([path.stringByResolvingSymlinksInPath isEqual:out.stringByResolvingSymlinksInPath]) {
    *error = ShatterRefusal(@"conflict", @"Choose an output path different from the original.");
    return nil;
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

static NSDictionary *WriteClipboard(NSPasteboardItem *item, NSData *png, NSDictionary *input, NSError **error) {
  NSPasteboard *board = Board(input);
  NSString *root = input[@"file_cache"];
  NSURL *folder = root.length ? ClipboardFolder(root, board) : nil;
  NSFileManager *files = NSFileManager.defaultManager;
  @synchronized (NSPasteboard.class) {
    NSURL *file = nil;
    if (folder && png) {
      if (![files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:error])
        return nil;
      NSString *name = [NSString stringWithFormat:@"Shatter-%@.png", NSUUID.UUID.UUIDString];
      file = [folder URLByAppendingPathComponent:name isDirectory:NO];
      if (![png writeToURL:file options:NSDataWritingAtomic error:error]) return nil;
      if (![item setString:file.absoluteString forType:NSPasteboardTypeFileURL]) {
        [files removeItemAtURL:file error:nil];
        *error = ShatterRefusal(@"failed", @"Could not attach the picture as a file.");
        return nil;
      }
    }
    [board clearContents];
    if (![board writeObjects:@[item]]) {
      if (file) [files removeItemAtURL:file error:nil];
      *error = ShatterRefusal(@"busy", @"The clipboard changed. Try copying again.");
      return nil;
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

static NSDictionary *Copy(NSDictionary *input, NSError **error) {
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

static NSDictionary *Paste(NSDictionary *input, NSError **error) {
  NSPasteboard *board = Board(input);
  NSString *type = [board availableTypeFromArray:@[NSPasteboardTypePNG, NSPasteboardTypeTIFF, UTTypeJPEG.identifier, UTTypeHEIC.identifier, UTTypeGIF.identifier, UTTypeWebP.identifier]];
  if (type && ![input[@"kind"] isEqual:@"text"]) {
    NSData *bytes = [board dataForType:type];
    CGImageSourceRef source = bytes ? CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL) : NULL;
    if (!source) {
      *error = ShatterRefusal(@"failed", @"The picture on the clipboard could not be read.");
      return nil;
    }
    NSMutableDictionary *answer = [(input[@"out"] ? WritePicture(source, input, NO, error) : PictureInfo(source, error)) mutableCopy];
    CFRelease(source);
    answer[@"kind"] = @"image";
    return answer;
  }
  NSString *text = [board stringForType:NSPasteboardTypeString];
  if (text && !input[@"out"] && ![input[@"kind"] isEqual:@"image"]) return @{@"text": text, @"kind": @"text"};
  *error = ShatterRefusal(@"not-found", @"The clipboard has no matching picture or text.");
  return nil;
}

void ShatterOpenImage(void) {
  ShatterRegister(@"image.info", ^NSDictionary *(NSDictionary *input, NSError **error) {
    CGImageSourceRef source = OpenPicture(InputPath(input), error);
    if (!source) return nil;
    NSMutableDictionary *answer = [PictureInfo(source, error) mutableCopy];
    CFRelease(source);
    answer[@"path"] = InputPath(input);
    return answer;
  });
  ShatterRegister(@"image.convert", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return Convert(input, NO, error);
  });
  ShatterRegister(@"image.thumb", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return Convert(input, YES, error);
  });
  ShatterRegister(@"clipboard.read", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return Paste(input, error);
  });
  ShatterRegister(@"clipboard.write", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return Copy(input, error);
  });
}
