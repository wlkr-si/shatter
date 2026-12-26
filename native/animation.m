#import "image.h"
#import <AVFoundation/AVFoundation.h>

extern AVURLAsset *ShatterReadMovie(NSDictionary *input, ShatterError error);

static NSDictionary *MovieAnimation(NSDictionary *input, NSString *format, ShatterError error) {
  NSMutableDictionary *output = [input mutableCopy];
  output[@"format"] = format;
  output[@"exclusive"] = @YES;
  if (!output[@"max_bytes"]) output[@"max_bytes"] = @134217728;
  NSDictionary *options = ShatterPictureOptions(output, NO, error);
  if (!options) return nil;
  NSNumber *width = input[@"width"] ?: @960, *fps = input[@"fps"] ?: @15;
  if (![width isKindOfClass:NSNumber.class] || ![fps isKindOfClass:NSNumber.class] ||
      width.doubleValue != width.integerValue || fps.doubleValue != fps.integerValue ||
      width.integerValue < 1 || width.integerValue > 4096 || fps.integerValue < 1 || fps.integerValue > 50)
    return ShatterFail(error, @"usage", @"Use a width up to 4096 and 1 to 50 fps.");
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  AVAssetTrack *video = nil;
  for (AVAssetTrack *track in movie.tracks) {
    if ([track.mediaType isEqual:AVMediaTypeVideo]) { video = track; break; }
  }
  CGSize size = CGSizeApplyAffineTransform(video.naturalSize, video.preferredTransform);
  double duration = CMTimeGetSeconds(movie.duration);
  if (!isfinite(duration) || duration <= 0 || duration > 120 || duration * fps.doubleValue > 1800 ||
      !isfinite(size.width) || !isfinite(size.height) || fabs(size.width) < 1 || fabs(size.height) < 1)
    return ShatterFail(error, @"refused", @"Trim the clip or choose a lower frame rate.");
  if ([input[@"dry"] boolValue]) return @{@"dry": @YES, @"changed": @NO, @"format": format, @"path": options[@"path"]};
  size_t w = MIN(width.unsignedIntegerValue, lround(fabs(size.width)));
  double h = MAX(1, round(w * fabs(size.height) / fabs(size.width)));
  if (h > 8192) return ShatterFail(error, @"refused", @"Choose a smaller width.");
  NSUInteger count = MAX(2, lround(duration * fps.doubleValue));
  int ms = MAX((int)count, (int)lround(duration * 1000));
  NSMutableArray *times = [NSMutableArray arrayWithCapacity:count + 1];
  for (NSUInteger i = 0; i <= count; i++) [times addObject:@(i * ms / count)];
  AVAssetImageGenerator *frames = [[AVAssetImageGenerator alloc] initWithAsset:movie];
  frames.appliesPreferredTrackTransform = YES;
  frames.requestedTimeToleranceBefore = CMTimeMake(1, 1000);
  frames.requestedTimeToleranceAfter = CMTimeMake(1, 1000);
  return ShatterWriteAnimation(output, options, w, (size_t)h, times, 0,
      ^CGImageRef(NSUInteger i, NSUInteger samples, size_t width, size_t height, ShatterError failure) {
        frames.maximumSize = CGSizeMake(width, height);
        CMTime at = CMTimeMultiplyByRatio(movie.duration, (int)(i * count / samples), (int)count);
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block id result = nil;
        [frames generateCGImageAsynchronouslyForTime:at completionHandler:^(CGImageRef image, CMTime actual, NSError *cause) {
          if (image) result = (__bridge id)image;
          dispatch_semaphore_signal(done);
        }];
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC))) {
          [frames cancelAllCGImageGeneration];
          ShatterFail(failure, @"timeout", @"Could not read a video frame in time.");
          return NULL;
        }
        if (!result) ShatterFail(failure, @"failed", @"Could not read a video frame.");
        return (__bridge_retained CGImageRef)result;
      }, error);
}

void ShatterOpenAnimation(void) {
  ShatterRegister(@"video.webp", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return MovieAnimation(input, @"webp", error);
  });
  ShatterRegister(@"video.apng", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return MovieAnimation(input, @"apng", error);
  });
}
