#import "image.h"

typedef CIImage *(^ShatterColorReference)(NSString *path, ShatterError error);

CIImage *ShatterColorEffect(CIImage *image, NSString *kind, NSDictionary *settings, CIContext *renderer,
                           ShatterColorReference reference, ShatterError error);
BOOL ShatterEffectStops(id value, BOOL colors);
BOOL ShatterCubeFile(NSString *path, ShatterError error);
