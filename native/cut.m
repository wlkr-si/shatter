#import "support.h"
#import <AVFoundation/AVFoundation.h>

extern AVURLAsset *ShatterReadMovie(NSDictionary *input, ShatterError error);
extern BOOL ShatterFilmClientGone(NSDictionary *input);

static NSUInteger AudioCount(AVAsset *asset) {
  NSUInteger count = 0;
  for (AVAssetTrack *track in asset.tracks) if ([track.mediaType isEqual:AVMediaTypeAudio]) count++;
  return count;
}

static NSArray<NSValue *> *SyncTimes(AVURLAsset *movie, NSDictionary *input, ShatterError error) {
  AVAssetTrack *track = nil;
  for (AVAssetTrack *item in movie.tracks) if ([item.mediaType isEqual:AVMediaTypeVideo]) { track = item; break; }
  NSError *cause = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
  AVAssetReaderTrackOutput *packets = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:nil];
  packets.alwaysCopiesSampleData = NO;
  if (![reader canAddOutput:packets]) return ShatterFail(error, @"refused", @"Cannot read this video’s packets.");
  [reader addOutput:packets];
  if (![reader startReading]) { *error = reader.error; return nil; }
  NSMutableArray *times = [NSMutableArray array];
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
  for (;;) @autoreleasepool {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"Keyframe search canceled.");
    if (until.timeIntervalSinceNow <= 0) return ShatterFail(error, @"timeout", @"Try a shorter video.");
    CMSampleBufferRef buffer = [packets copyNextSampleBuffer];
    if (!buffer) break;
    NSArray *flags = (__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(buffer, false);
    CMTime stamp = CMSampleBufferGetOutputPresentationTimeStamp(buffer);
    if (CMSampleBufferGetTotalSampleSize(buffer) && ![flags.firstObject[(__bridge NSString *)kCMSampleAttachmentKey_NotSync] boolValue] &&
        CMTIME_IS_NUMERIC(stamp) && stamp.value >= 0 && CMTimeCompare(stamp, movie.duration) < 0)
      [times addObject:[NSValue valueWithCMTime:stamp]];
    CFRelease(buffer);
    if (times.count > 100000) return ShatterFail(error, @"refused", @"Choose a video with at most 100,000 keyframes.");
  }
  if (reader.status != AVAssetReaderStatusCompleted || !times.count)
    return ShatterFail(error, @"refused", @"Could not read the video’s keyframes.");
  return times;
}

static NSDictionary *Cut(NSDictionary *input, BOOL list, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  double duration = CMTimeGetSeconds(movie.duration);
  double from = [input[@"from"] doubleValue], to = [input[@"to"] ?: @(duration) doubleValue];
  if (!(0 <= from && from < to && to <= duration))
    return ShatterFail(error, @"usage", @"Choose start and end times inside the video, in seconds.");
  NSArray *times = SyncTimes(movie, input, error);
  if (!times) return nil;
  CMTime start = kCMTimeInvalid;
  NSMutableArray *points = [NSMutableArray array];
  for (NSValue *value in times) {
    CMTime stamp = value.CMTimeValue;
    if (list) [points addObject:@(CMTimeGetSeconds(stamp))];
    if (CMTimeGetSeconds(stamp) <= from) start = stamp;
  }
  if (list) return @{@"duration":@(duration), @"keyframes":points};
  if (!CMTIME_IS_VALID(start)) return ShatterFail(error, @"refused", @"Choose a start at or after the first keyframe.");
  CMTime end = to == duration ? movie.duration : CMTimeMakeWithSeconds(to, 600000);
  AVFileType type = [[input[@"out"] pathExtension].lowercaseString isEqual:@"mov"] ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
  AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:movie presetName:AVAssetExportPresetPassthrough];
  if (![session.supportedFileTypes containsObject:type])
    return ShatterFail(error, @"refused", @"This container cannot keep the original tracks. Try MOV.");
  session.outputURL = [NSURL fileURLWithPath:input[@"out"]];
  session.outputFileType = type;
  session.timeRange = CMTimeRangeFromTimeToTime(start, end);
  AVMutableMetadataItem *tool = [AVMutableMetadataItem metadataItem];
  tool.identifier = AVMetadataCommonIdentifierSoftware;
  tool.value = @"Shatter";
  session.metadata = @[tool];
  BOOL dry = [input[@"dry"] boolValue];
  NSUInteger audio = AudioCount(movie);
  if (!dry) {
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:120];
    while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
      BOOL canceled = ShatterFilmClientGone(input);
      if (canceled || until.timeIntervalSinceNow <= 0) {
        [session cancelExport];
        return ShatterFail(error, canceled ? @"refused" : @"timeout", canceled ? @"Cut canceled." : @"Try a shorter video.");
      }
    }
    if (session.status != AVAssetExportSessionStatusCompleted)
      return ShatterFail(error, @"refused", @"These tracks cannot be copied into this container.");
    AVURLAsset *output = ShatterReadMovie(@{@"path":session.outputURL.path}, error);
    if (!output) return nil;
    if (AudioCount(output) != audio)
      return ShatterFail(error, @"refused", @"The cut would lose an audio track. Try a different container.");
    end = CMTimeAdd(start, output.duration);
  }
  return @{@"from":@(CMTimeGetSeconds(start)), @"to":@(CMTimeGetSeconds(end)), @"requested_from":@(from),
           @"duration":@(CMTimeGetSeconds(CMTimeSubtract(end, start))), @"audio_tracks":@(audio),
           @"changed":@((BOOL)!dry), @"dry":@(dry), @"lossless":@YES};
}

void ShatterOpenCut(void) {
  ShatterRegister(@"video.keyframes", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Cut(input, YES, error); });
  ShatterRegister(@"video.cut", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Cut(input, NO, error); });
}
