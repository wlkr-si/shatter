#import "bridge.h"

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
