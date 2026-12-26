#import "convert.h"
#import "motion.h"

@interface ShatterWriter : NSObject
@property NSString *encoder;
@property AVAssetWriter *file;
@property AVAssetWriterInput *video;
@property AVAssetWriterInput *sound;
@property AVAssetWriterInput *microphone;
@property AVAssetWriterInputPixelBufferAdaptor *pixels;
- (BOOL)open:(NSURL *)out width:(int)w height:(int)h fps:(int)fps options:(NSDictionary *)options live:(BOOL)live error:(ShatterError)error;
- (BOOL)append:(CVPixelBufferRef)image time:(CMTime)time error:(ShatterError)error;
- (BOOL)finish:(CMTime)end error:(ShatterError)error;
@end

static inline CMTime ShatterVideoTime(double value) { return CMTimeMakeWithSeconds(value, 60000); }

AVAssetImageGenerator *ShatterFrames(AVAsset *movie, CMTime tolerance);
CGImageRef ShatterCopyFrame(AVAssetImageGenerator *frames, CMTime time, ShatterError error) CF_RETURNS_RETAINED;
BOOL ShatterVideoWait(dispatch_semaphore_t done, double seconds, ShatterError error);
NSURL *ShatterVideoOutput(NSDictionary *input, ShatterError error);
NSDictionary *ShatterWrittenVideo(NSURL *out, ShatterError error);
NSDictionary *ShatterVideoGIF(NSDictionary *input, ShatterError error);
extern SHFrame const ShatterSampleFrame;
CVPixelBufferRef ShatterDrawVideoFrame(ShatterWriter *writer, double t, SHFrame draw) CF_RETURNS_RETAINED;
