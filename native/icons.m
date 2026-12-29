#import "motion.h"
#import <dlfcn.h>
#import <mach-o/getsect.h>

static NSDictionary<NSString *, NSData *> *Drawings(void) {
  static NSDictionary *drawings;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    Dl_info info = {0};
    unsigned long size = 0;
    dladdr((const void *)Drawings,&info);
    const uint8_t *bytes = getsectiondata(info.dli_fbase,"__TEXT","__icons",&size);
    NSString *all = [[NSString alloc] initWithBytes:bytes length:size encoding:NSUTF8StringEncoding];
    NSMutableDictionary *found = [NSMutableDictionary dictionary];
    for (NSString *part in [all componentsSeparatedByString:@"\f"]) {
      NSRange line = [part rangeOfString:@"\n"];
      if (line.length) found[[part substringToIndex:line.location]] = [[part substringFromIndex:NSMaxRange(line)] dataUsingEncoding:NSUTF8StringEncoding];
    }
    drawings = found;
  });
  return drawings;
}

NSImage *SHIcon(NSString *name, CGFloat size, BOOL solid) {
  static NSCache<NSString *, NSImage *> *images;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ images = [NSCache new]; });
  NSString *path = [NSString stringWithFormat:@"app/icons/%@/%@.svg",solid ? @"solid" : @"color",name];
  NSString *key = [NSString stringWithFormat:@"%@ %g",path,size];
  NSImage *image = [images objectForKey:key];
  if (image) return image;
  NSData *drawing = Drawings()[path];
  if (!drawing) return nil;
  image = [[NSImage alloc] initWithData:drawing];
  image.size = NSMakeSize(size,size);
  [images setObject:image forKey:key];
  return image;
}

NSImage *SHSymbol(NSString *name, CGFloat points, NSColor *color) {
  NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:points weight:NSFontWeightMedium];
  config = [config configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[color]]];
  return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] imageWithSymbolConfiguration:config];
}
