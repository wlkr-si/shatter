#import <AppKit/AppKit.h>

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    if (argc != 2) return 2;
    NSString *directory = [NSString stringWithUTF8String:argv[1]];
    NSImage *grain = [[NSImage alloc] initWithContentsOfFile:@"app/assets/astral/even-day.png"];
    NSImage *light = [[NSImage alloc] initWithContentsOfFile:@"app/assets/astral/page-day.png"];
    if (!grain || !light) return 1;
    for (NSInteger scale = 1; scale <= 2; scale++) {
      NSBitmapImageRep *page = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
          pixelsWide:600 * scale pixelsHigh:288 * scale bitsPerSample:8 samplesPerPixel:4
          hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
      if (!page) return 1;
      page.size = NSMakeSize(600, 288);
      [NSGraphicsContext saveGraphicsState];
      NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:page];
      [NSColor.whiteColor setFill];
      NSRectFill(NSMakeRect(0, 0, 600, 288));
      for (NSInteger x = 0; x < 600; x += 512) {
        [grain drawInRect:NSMakeRect(x, 0, 512, 512) fromRect:NSZeroRect
               operation:NSCompositingOperationSourceOver fraction:0.43];
      }
      [light drawInRect:NSMakeRect(60, 0, 540, 360) fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver fraction:0.45];
      NSString *title = @"Drag Shatter to Applications";
      NSDictionary *style = @{
        NSFontAttributeName: [NSFont systemFontOfSize:19 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithSRGBRed:0.085 green:0.125 blue:0.11 alpha:1],
        NSKernAttributeName: @(-0.35)
      };
      CGFloat width = [title sizeWithAttributes:style].width;
      [title drawAtPoint:NSMakePoint(round((600 - width) / 2), 221) withAttributes:style];
      NSBezierPath *arrow = [NSBezierPath bezierPath];
      arrow.lineWidth = 3.5;
      arrow.lineCapStyle = NSLineCapStyleRound;
      arrow.lineJoinStyle = NSLineJoinStyleRound;
      [arrow moveToPoint:NSMakePoint(277, 138)];
      [arrow lineToPoint:NSMakePoint(323, 138)];
      [arrow moveToPoint:NSMakePoint(310, 151)];
      [arrow lineToPoint:NSMakePoint(323, 138)];
      [arrow lineToPoint:NSMakePoint(310, 125)];
      [[NSColor colorWithSRGBRed:0.055 green:0.57 blue:0.35 alpha:1] setStroke];
      [arrow stroke];
      [NSGraphicsContext restoreGraphicsState];
      NSString *name = scale == 1 ? @"Install.png" : @"Install@2x.png";
      NSData *data = [page representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
      if (![data writeToFile:[directory stringByAppendingPathComponent:name] atomically:YES]) return 1;
    }
  }
  return 0;
}
