#import "bridge.h"

static inline NSNumber *ShatterModifier(NSEvent *event, NSEventModifierFlags flag) {
  return (event.modifierFlags & flag) ? @YES : @NO;
}

static inline id ShatterFail(ShatterError error, NSString *code, NSString *message) {
  if (error) *error = ShatterRefusal(code, message);
  return nil;
}

static inline BOOL ShatterPath(NSString *path) {
  return [path isKindOfClass:NSString.class] && path.length && ![path containsString:@"\0"];
}

static inline CGRect ShatterRect(NSDictionary *rect) {
  return CGRectMake([rect[@"x"] doubleValue], [rect[@"y"] doubleValue], [rect[@"w"] doubleValue], [rect[@"h"] doubleValue]);
}

static inline BOOL ShatterWriteNew(NSData *data, NSString *path, NSString *conflict, ShatterError error) {
  NSError *cause = nil;
  if ([data writeToFile:path options:NSDataWritingWithoutOverwriting error:&cause]) return YES;
  *error = cause.code == NSFileWriteFileExistsError ? ShatterRefusal(@"conflict", conflict) : cause;
  return NO;
}
