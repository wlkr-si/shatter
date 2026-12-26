#import "support.h"
#import <AVFoundation/AVFoundation.h>

static const uint64_t ShatterMovieByteLimit = 32ULL * 1024 * 1024 * 1024;

enum { ShatterFrameLimit = 10000000, ShatterMovieSeconds = 86400, ShatterTrackLimit = 32 };

AVURLAsset *ShatterReadMovie(NSDictionary *input, ShatterError error);
NSArray<AVAssetTrack *> *ShatterTracks(AVAsset *movie, AVMediaType type);
AVAssetReaderTrackOutput *ShatterReadFrames(AVAsset *movie, AVAssetTrack *track, OSType type, BOOL dry, AVAssetReader **source, ShatterError error);
BOOL ShatterWriteFrame(AVAssetWriterInput *input, CVPixelBufferRef frame, CMTime at, CMTime until, ShatterError error);
NSString *ShatterMoviePath(AVURLAsset *movie);
BOOL ShatterMovieSize(double width, double height);
BOOL ShatterMovieRate(double duration, double fps);

typedef BOOL (^ShatterFilmProgress)(double seconds, ShatterError error);
NSDictionary *ShatterConvertFilm(NSDictionary *plan, ShatterFilmProgress stopped, ShatterError error);
