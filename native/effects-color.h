#import "image.h"

CIImage *ShatterColorEffect(CIImage *image, NSString *kind, NSDictionary *settings, CIContext *renderer, ShatterError error);
BOOL ShatterEffectStops(id value, BOOL colors);
BOOL ShatterCubeFile(NSString *path, ShatterError error);
