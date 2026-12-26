#import "convert.h"
#import <objc/runtime.h>
#import <sys/clonefile.h>
#import <libkern/OSByteOrder.h>
#include <fcntl.h>
#include <libproc.h>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <signal.h>
#include <unistd.h>

extern BOOL ShatterFilmClientGone(NSDictionary *input);

static BOOL CompleteMovie(int fd, uint64_t size) {
  uint64_t at = 0;
  for (NSUInteger count = 0; at < size; count++) {
    uint8_t bytes[16];
    if (count == 1000000 || size - at < 8 || pread(fd, bytes, 8, at) != 8) return NO;
    uint64_t length = OSReadBigInt32(bytes, 0);
    if (!length) return YES;
    if (length == 1) {
      if (size - at < 16 || pread(fd, bytes + 8, 8, at + 8) != 8) return NO;
      length = OSReadBigInt64(bytes, 8);
      if (length < 16) return NO;
    }
    if (length < 8 || length > size - at) return NO;
    at += length;
  }
  return YES;
}

static NSFileHandle *ShatterMovieInput(NSString *path, BOOL quickTime, ShatterError error) {
  if (!ShatterPath(path) || !path.isAbsolutePath) return ShatterFail(error, @"usage", @"Give an absolute video path.");
  int fd = open(path.fileSystemRepresentation, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
  if (fd < 0) {
    if (errno == ENOENT) return ShatterFail(error, @"not-found", @"The video was not found.");
    if (errno == EPERM || errno == EACCES) return ShatterFail(error, @"permission", @"Check access to the video.");
    return ShatterFail(error, @"refused", @"Choose a readable local video.");
  }
  NSFileHandle *file = [[NSFileHandle alloc] initWithFileDescriptor:fd closeOnDealloc:YES];
  struct stat info;
  if (fstat(fd, &info) || !S_ISREG(info.st_mode) || info.st_size <= 0 || (uint64_t)info.st_size > ShatterMovieByteLimit)
    return ShatterFail(error, @"refused", @"Choose a nonempty regular video up to 32 GiB.");
  if (quickTime && !CompleteMovie(fd, info.st_size))
    return ShatterFail(error, @"refused", @"The video is incomplete. Choose a complete MP4 or MOV.");
  return file;
}

BOOL ShatterMovieSize(double width, double height) {
  return width >= 1 && height >= 1 && width <= 32768 && height <= 32768 && ceil(width) * ceil(height) <= 36000000;
}

BOOL ShatterMovieRate(double duration, double fps) {
  return duration > 0 && duration <= ShatterMovieSeconds && fps >= 0 && fps <= 480 && duration * fps <= ShatterFrameLimit;
}

@interface ShatterMovieCopy : NSObject
@property NSString *folder;
@property NSString *original;
@end

@implementation ShatterMovieCopy
- (void)dealloc {
  if (_folder) [NSFileManager.defaultManager removeItemAtPath:_folder error:nil];
}
@end

static char MovieCopyKey;

NSString *ShatterMoviePath(AVURLAsset *movie) {
  ShatterMovieCopy *copy = objc_getAssociatedObject(movie, &MovieCopyKey);
  return copy.original ?: movie.URL.path;
}

static BOOL CopyMedia(NSFileHandle *source, NSString *path) {
  struct stat start, end;
  int fd = source.fileDescriptor;
  if (fstat(fd, &start) || start.st_size <= 0 || (uint64_t)start.st_size > ShatterMovieByteLimit) return NO;
  if (fclonefileat(fd, AT_FDCWD, path.fileSystemRepresentation, CLONE_NOOWNERCOPY)) {
    int dest = open(path.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (dest < 0) return NO;
    NSFileHandle *out = [[NSFileHandle alloc] initWithFileDescriptor:dest closeOnDealloc:YES];
    for (off_t left = start.st_size; left > 0;) @autoreleasepool {
      NSData *block = [source readDataUpToLength:MIN(left, 1048576) error:nil];
      if (!block.length || ![out writeData:block error:nil]) return NO;
      left -= block.length;
    }
    if (![out closeAndReturnError:nil]) return NO;
  }
  return !fstat(fd, &end) && start.st_size == end.st_size &&
      start.st_mtimespec.tv_sec == end.st_mtimespec.tv_sec && start.st_mtimespec.tv_nsec == end.st_mtimespec.tv_nsec;
}

AVURLAsset *ShatterReadMovie(NSDictionary *input, ShatterError error) {
  NSString *path = input[@"path"];
  NSFileHandle *source = ShatterMovieInput(path, YES, error);
  if (!source) return nil;
  NSString *root = NSProcessInfo.processInfo.environment[@"SHATTER_HOME"];
  NSString *outbox = root.length ? [root stringByAppendingPathComponent:@"run/outbox"] : NSTemporaryDirectory();
  NSString *dir = [outbox stringByAppendingPathComponent:[@"transfer-media-" stringByAppendingString:NSUUID.UUID.UUIDString]];
  if (mkdir(dir.fileSystemRepresentation, 0700)) return ShatterFail(error, @"failed", @"Could not prepare a private video folder.");
  ShatterMovieCopy *copy = [ShatterMovieCopy new];
  copy.folder = dir;
  copy.original = path;
  NSString *name = [path.pathExtension.lowercaseString isEqual:@"mov"] ? @"source.mov" : @"source.mp4";
  NSURL *url = [NSURL fileURLWithPath:[dir stringByAppendingPathComponent:name]];
  if (!CopyMedia(source, url.path)) return ShatterFail(error, @"failed", @"Could not stage the video. Check the file and free space.");
  AVURLAsset *movie = [AVURLAsset URLAssetWithURL:url options:@{
    AVURLAssetPreferPreciseDurationAndTimingKey : @YES,
    AVURLAssetReferenceRestrictionsKey : @(AVAssetReferenceRestrictionForbidAll)
  }];
  if (!movie) return ShatterFail(error, @"refused", @"Choose a readable video.");
  objc_setAssociatedObject(movie, &MovieCopyKey, copy, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  double duration = CMTimeGetSeconds(movie.duration);
  if (!CMTIME_IS_NUMERIC(movie.duration) || !ShatterMovieRate(duration, 0) || movie.tracks.count > ShatterTrackLimit)
    return ShatterFail(error, @"refused", @"Choose a readable video up to 24 hours with at most 32 tracks.");
  BOOL found = NO;
  for (AVAssetTrack *track in movie.tracks) {
    double trackSeconds = CMTimeGetSeconds(track.timeRange.duration);
    if (!(trackSeconds >= 0 && trackSeconds <= ShatterMovieSeconds))
      return ShatterFail(error, @"refused", @"Choose tracks with readable durations up to 24 hours.");
    if (!track.selfContained) return ShatterFail(error, @"refused", @"This video takes its picture or sound from another file. Choose one that holds its own.");
    if (track.formatDescriptions.count > 128)
      return ShatterFail(error, @"refused", @"Choose a track with fewer format changes.");
    if ([track.mediaType isEqual:AVMediaTypeAudio]) {
      for (id entry in track.formatDescriptions) {
        const AudioStreamBasicDescription *format = CMAudioFormatDescriptionGetStreamBasicDescription((__bridge CMAudioFormatDescriptionRef)entry);
        if (!format || !format->mChannelsPerFrame || format->mChannelsPerFrame > 32 ||
            !(format->mSampleRate > 0 && format->mSampleRate <= 384000))
          return ShatterFail(error, @"refused", @"Choose audio up to 32 channels and 384 kHz.");
      }
    }
    if (![track.mediaType isEqual:AVMediaTypeVideo]) continue;
    CGSize size = track.naturalSize;
    CGAffineTransform transform = track.preferredTransform;
    CGRect bounds = CGRectApplyAffineTransform((CGRect){CGPointZero,size}, transform);
    if (!ShatterMovieSize(size.width, size.height) || !ShatterMovieSize(bounds.size.width, bounds.size.height) ||
        !isfinite(bounds.origin.x) || !isfinite(bounds.origin.y) || !track.formatDescriptions.count)
      return ShatterFail(error, @"refused", @"Choose a video up to 36 million pixels and 32768 pixels per side.");
    for (id entry in track.formatDescriptions) {
      CMVideoDimensions pixels = CMVideoFormatDescriptionGetDimensions((__bridge CMVideoFormatDescriptionRef)entry);
      if (!ShatterMovieSize(pixels.width, pixels.height))
        return ShatterFail(error, @"refused", @"Choose a video with smaller encoded frames.");
    }
    if (!ShatterMovieRate(MAX(duration, trackSeconds), track.nominalFrameRate))
      return ShatterFail(error, @"refused", @"Choose a video up to 480 fps and 10 million frames.");
    found = YES;
  }
  return found ? movie : ShatterFail(error, @"refused", @"Choose a readable video.");
}

static NSUInteger AudioCount(AVAsset *asset) {
  NSUInteger count = 0;
  for (AVAssetTrack *track in asset.tracks) if ([track.mediaType isEqual:AVMediaTypeAudio]) count++;
  return count;
}

static NSDictionary *SampleFlags(CMSampleBufferRef sample) {
  NSArray *flags = (__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample, false);
  return flags.firstObject;
}

static BOOL SyncPacket(CMSampleBufferRef sample) {
  NSDictionary *flags = SampleFlags(sample);
  return ![flags[(__bridge NSString *)kCMSampleAttachmentKey_NotSync] boolValue] &&
         ![flags[(__bridge NSString *)kCMSampleAttachmentKey_PartialSync] boolValue] &&
         ![flags[(__bridge NSString *)kCMSampleAttachmentKey_DependsOnOthers] boolValue] &&
         ![flags[(__bridge NSString *)kCMSampleAttachmentKey_DoNotDisplay] boolValue];
}

static BOOL IndependentPacket(CMSampleBufferRef sample) {
  if (!SyncPacket(sample)) return NO;
  CMFormatDescriptionRef format = CMSampleBufferGetFormatDescription(sample);
  if (!format) return NO;
  FourCharCode codec = CMFormatDescriptionGetMediaSubType(format);
  if (codec != kCMVideoCodecType_H264 && codec != kCMVideoCodecType_HEVC) return YES;
  int header = 0;
  OSStatus status = codec == kCMVideoCodecType_H264 ?
      CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, 0, NULL, NULL, NULL, &header) :
      CMVideoFormatDescriptionGetHEVCParameterSetAtIndex(format, 0, NULL, NULL, NULL, &header);
  if (status != noErr || header < 1 || header > 4) return NO;
  CMBlockBufferRef data = CMSampleBufferGetDataBuffer(sample);
  if (!data) return NO;
  size_t length = CMBlockBufferGetDataLength(data);
  for (size_t at = 0, count = 0; length - at > (size_t)header && count < 256; count++) {
    uint8_t bytes[5];
    if (CMBlockBufferCopyDataBytes(data, at, header + 1, bytes) != kCMBlockBufferNoErr) return NO;
    uint32_t size = 0;
    for (int i = 0; i < header; i++) size = (size << 8) | bytes[i];
    if (!size || size > length - at - header) return NO;
    if (codec == kCMVideoCodecType_H264) {
      int nal = bytes[header] & 31;
      if (nal >= 1 && nal <= 5) return nal == 5;
    } else {
      int nal = (bytes[header] >> 1) & 63;
      if (nal < 32) return nal == 19 || nal == 20;
    }
    at += header + size;
  }
  return NO;
}

static double VideoClock(void) { return NSProcessInfo.processInfo.systemUptime; }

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
  double until = VideoClock() + 30;
  NSUInteger frames = 0;
  for (;;) @autoreleasepool {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"Keyframe search canceled.");
    if (VideoClock() >= until) return ShatterFail(error, @"timeout", @"Try a shorter video.");
    CMSampleBufferRef buffer = [packets copyNextSampleBuffer];
    if (!buffer) break;
    if (++frames > ShatterFrameLimit) {
      CFRelease(buffer);
      [reader cancelReading];
      return ShatterFail(error, @"refused", @"Choose a video up to 10 million frames.");
    }
    CMTime stamp = CMSampleBufferGetOutputPresentationTimeStamp(buffer);
    if (CMSampleBufferGetTotalSampleSize(buffer) && IndependentPacket(buffer) &&
        CMTIME_IS_NUMERIC(stamp) && stamp.value >= 0 && CMTimeCompare(stamp, movie.duration) < 0)
      [times addObject:[NSValue valueWithCMTime:stamp]];
    CFRelease(buffer);
    if (times.count > 100000) return ShatterFail(error, @"refused", @"Choose a video with at most 100,000 keyframes.");
  }
  if (reader.status != AVAssetReaderStatusCompleted || !times.count)
    return ShatterFail(error, @"refused", @"Could not read the video’s keyframes.");
  return times;
}

static NSMutableDictionary<NSString *, NSMutableDictionary *> *jobs;

static NSDictionary *Control(NSDictionary *input, BOOL cancel) {
  NSString *key = input[@"job"];
  @synchronized (jobs) {
    NSMutableDictionary *job = jobs[key];
    BOOL change = cancel && job && ![job[@"finishing"] boolValue] && ![job[@"canceled"] boolValue] && ![input[@"dry"] boolValue];
    if (change) job[@"canceled"] = @YES;
    NSMutableDictionary *result = job.mutableCopy ?: [NSMutableDictionary dictionary];
    result[@"job"] = key;
    result[@"running"] = @((BOOL)(job != nil));
    result[@"changed"] = @(change);
    result[@"dry"] = @([input[@"dry"] boolValue]);
    return result;
  }
}

static BOOL Stopped(NSDictionary *input, NSMutableDictionary *job, double until, ShatterError error) {
  BOOL canceled = ShatterFilmClientGone(input);
  @synchronized (jobs) { canceled |= [job[@"canceled"] boolValue]; }
  if (canceled) *error = ShatterRefusal(@"refused", @"Conversion canceled.");
  else if (VideoClock() >= until) *error = ShatterRefusal(@"timeout", @"The video took too long. Try a shorter clip.");
  else return NO;
  return YES;
}

static NSDictionary *WriteMovie(AVAssetExportSession *session, NSDictionary *input, NSMutableDictionary *job, double until, ShatterError error) {
  AVMutableMetadataItem *tool = [AVMutableMetadataItem metadataItem];
  tool.identifier = AVMetadataCommonIdentifierSoftware;
  tool.value = @"Shatter";
  session.metadata = @[tool];
  if ([input[@"dry"] boolValue]) return @{};
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
  while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
    @synchronized (jobs) { job[@"progress"] = @(session.progress); }
    if (Stopped(input, job, until, error)) { [session cancelExport]; return nil; }
  }
  if (session.status != AVAssetExportSessionStatusCompleted)
    return input[@"paths"] ? ShatterFail(error, @"refused", @"Apple could not keep these samples together. Check disk space or omit --lossless.") :
        ShatterFail(error, @"failed", @"Apple could not export this video. Check the tracks and free disk space.");
  return @{};
}

static AVAssetReaderTrackOutput *PacketOutput(AVAssetReader *reader, AVAssetTrack *track) {
  AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:nil];
  output.alwaysCopiesSampleData = NO;
  if (![reader canAddOutput:output]) return nil;
  [reader addOutput:output];
  return output;
}

static CMTime CutEnd(AVAsset *movie, AVAssetTrack *track, CMTime start, CMTime limit,
                     NSDictionary *input, double until, ShatterError error) {
  NSError *cause = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
  AVAssetReaderTrackOutput *output = reader ? PacketOutput(reader, track) : nil;
  if (!output || ![reader startReading]) {
    ShatterFail(error, @"refused", @"Cannot read the video packets.");
    return kCMTimeInvalid;
  }
  BOOL begun = NO, boundary = NO;
  CMTime end = start;
  while (!Stopped(input, nil, until, error)) @autoreleasepool {
    CMSampleBufferRef sample = [output copyNextSampleBuffer];
    if (!sample) break;
    CMTime pts = CMSampleBufferGetOutputPresentationTimeStamp(sample);
    BOOL data = CMSampleBufferGetTotalSampleSize(sample) > 0 && CMTIME_IS_NUMERIC(pts);
    if (!begun && data && CMTimeCompare(pts, start) == 0) begun = IndependentPacket(sample);
    if (begun && data && CMTimeCompare(pts, limit) >= 0) boundary = YES;
    if (begun && data && CMTimeCompare(pts, start) < 0) {
      CFRelease(sample);
      ShatterFail(error, @"refused", @"This keyframe needs pictures outside the cut. Use a rendered trim.");
      break;
    }
    if (boundary && data && CMTimeCompare(pts, limit) < 0) {
      if (CMTimeCompare(pts, end) < 0) {
        CFRelease(sample);
        ShatterFail(error, @"refused", @"This end reorders pictures across the cut. Move it to a closed keyframe or omit --lossless.");
        break;
      }
    }
    if (begun && data && !boundary && CMTimeCompare(pts, start) >= 0 &&
        (CMSampleBufferGetNumSamples(sample) != 1 ||
         [SampleFlags(sample)[(__bridge NSString *)kCMSampleAttachmentKey_DoNotDisplay] boolValue])) {
      CFRelease(sample);
      ShatterFail(error, @"refused", @"This cut needs hidden video packets. Use a rendered trim.");
      break;
    }
    if (begun && data && !boundary && CMTimeCompare(pts, start) >= 0) {
      CMTime duration = CMSampleBufferGetOutputDuration(sample);
      if (CMTIME_IS_NUMERIC(duration)) end = CMTimeMaximum(end, CMTimeAdd(pts, duration));
    }
    CFRelease(sample);
  }
  if (reader.status == AVAssetReaderStatusFailed && !*error)
    *error = reader.error ?: ShatterRefusal(@"failed", @"Could not read the video packets.");
  [reader cancelReading];
  if (*error) return kCMTimeInvalid;
  if (CMTimeCompare(end, start) <= 0) {
    ShatterFail(error, @"refused", @"Choose a range containing a complete video frame.");
    return kCMTimeInvalid;
  }
  return boundary ? CMTimeMinimum(end, limit) : limit;
}

static CMTime TrimmedTime(CMSampleBufferRef sample, CFStringRef key) {
  CFTypeRef value = CMGetAttachment(sample, key, NULL);
  return value && CFGetTypeID(value) == CFDictionaryGetTypeID() ? CMTimeMakeFromDictionary(value) : kCMTimeZero;
}

static BOOL AppendAudio(AVAssetWriterInput *input, CMSampleBufferRef sample, CMTime start, CMTime end, BOOL *wrote) {
  CMItemCount count = CMSampleBufferGetNumSamples(sample);
  CMFormatDescriptionRef format = CMSampleBufferGetFormatDescription(sample);
  const AudioStreamBasicDescription *audio = format ? CMAudioFormatDescriptionGetStreamBasicDescription(format) : NULL;
  CMTime packetDuration = audio && audio->mSampleRate >= 1 && audio->mSampleRate <= INT32_MAX
    ? CMTimeMake(audio->mFramesPerPacket, (int32_t)audio->mSampleRate) : kCMTimeZero;
  CMItemCount first = -1, last = 0;
  CMTime pts = CMSampleBufferGetOutputPresentationTimeStamp(sample);
  CMTime head = TrimmedTime(sample, kCMSampleBufferAttachmentKey_TrimDurationAtStart);
  CMTime tail = TrimmedTime(sample, kCMSampleBufferAttachmentKey_TrimDurationAtEnd);
  if (CMTIME_IS_NUMERIC(head) && head.value > 0) {
    start = CMTimeMaximum(start, pts);
    pts = CMTimeSubtract(pts, head);
  }
  if (CMTIME_IS_NUMERIC(tail) && tail.value > 0) {
    CMTime visibleEnd = CMTimeAdd(CMSampleBufferGetOutputPresentationTimeStamp(sample), CMSampleBufferGetOutputDuration(sample));
    if (!CMTIME_IS_NUMERIC(visibleEnd)) return NO;
    end = CMTimeMinimum(end, visibleEnd);
  }
  for (CMItemIndex i = 0; i < count; i++) {
    CMSampleTimingInfo timing;
    if (CMSampleBufferGetSampleTimingInfo(sample, i, &timing) != noErr || !CMTIME_IS_NUMERIC(timing.duration) ||
        timing.duration.value <= 0 || !CMTIME_IS_NUMERIC(pts)) return NO;
    CMTime physicalEnd = CMTimeAdd(pts, CMTimeMaximum(timing.duration, packetDuration));
    if (CMTimeCompare(pts, start) >= 0 && CMTimeCompare(physicalEnd, end) <= 0) {
      if (first < 0) first = i;
      last = i + 1;
    }
    pts = CMTimeAdd(pts, timing.duration);
  }
  if (first < 0) return YES;
  if (!input) { *wrote = YES; return YES; }
  CMSampleBufferRef part = sample;
  if (first != 0 || last != count) {
    if (CMSampleBufferCopySampleBufferForRange(kCFAllocatorDefault, sample, CFRangeMake(first, last - first), &part) != noErr)
      return NO;
    CMRemoveAttachment(part, kCMSampleBufferAttachmentKey_TrimDurationAtStart);
    CMRemoveAttachment(part, kCMSampleBufferAttachmentKey_TrimDurationAtEnd);
  }
  BOOL ok = [input appendSampleBuffer:part];
  if (part != sample) CFRelease(part);
  *wrote |= ok;
  return ok;
}

static BOOL CheckCutAudio(AVAsset *movie, NSArray<AVAssetTrack *> *tracks, CMTime start, CMTime end,
                          NSDictionary *input, double until, ShatterError error) {
  for (AVAssetTrack *track in tracks) @autoreleasepool {
    NSError *cause = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
    AVAssetReaderTrackOutput *output = reader ? PacketOutput(reader, track) : nil;
    if (!output || ![reader startReading]) {
      ShatterFail(error, @"refused", @"Cannot read the original audio packets.");
      return NO;
    }
    BOOL wrote = NO;
    BOOL usable = YES;
    while (!wrote && !Stopped(input, nil, until, error)) @autoreleasepool {
      CMSampleBufferRef sample = [output copyNextSampleBuffer];
      if (!sample) break;
      CMTime pts = CMSampleBufferGetOutputPresentationTimeStamp(sample);
      BOOL data = CMSampleBufferGetTotalSampleSize(sample) > 0 && CMTIME_IS_NUMERIC(pts);
      BOOL finished = data && CMTimeCompare(pts, end) >= 0;
      if (data && !finished) usable = AppendAudio(nil, sample, start, end, &wrote);
      CFRelease(sample);
      if (finished || !usable) break;
    }
    [reader cancelReading];
    if (*error) return NO;
    if (!usable || !wrote) {
      ShatterFail(error, @"refused", @"This range would lose a track. Choose a wider range.");
      return NO;
    }
  }
  return YES;
}

static BOOL CopyCut(AVAsset *movie, NSArray<AVAssetTrack *> *tracks, AVFileType type, CMTime start, CMTime end,
                    NSDictionary *input, double until, ShatterError error) {
  NSError *cause = nil;
  AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:movie error:&cause];
  if (!reader) { *error = cause; return NO; }
  NSURL *url = [NSURL fileURLWithPath:input[@"out"]];
  AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:type error:&cause];
  if (!writer) { *error = cause; return NO; }
  writer.movieTimeScale = 600000;
  NSMutableArray<AVAssetReaderTrackOutput *> *outputs = [NSMutableArray array];
  NSMutableArray<AVAssetWriterInput *> *inputs = [NSMutableArray array];
  NSMutableIndexSet *finished = [NSMutableIndexSet indexSet];
  NSMutableIndexSet *written = [NSMutableIndexSet indexSet];
  for (AVAssetTrack *track in tracks) {
    AVAssetReaderTrackOutput *output = PacketOutput(reader, track);
    CMFormatDescriptionRef format = (__bridge CMFormatDescriptionRef)track.formatDescriptions.firstObject;
    AVAssetWriterInput *target = format ? [AVAssetWriterInput assetWriterInputWithMediaType:track.mediaType outputSettings:nil sourceFormatHint:format] : nil;
    if (!output || !target || ![writer canAddInput:target]) {
      ShatterFail(error, @"refused", @"This container cannot keep the original tracks. Try MOV.");
      return NO;
    }
    target.transform = track.preferredTransform;
    if ([track.mediaType isEqual:AVMediaTypeVideo]) target.mediaTimeScale = track.naturalTimeScale;
    [writer addInput:target];
    [inputs addObject:target];
    [outputs addObject:output];
  }
  if (![reader startReading] || ![writer startWriting]) {
    *error = reader.error ?: writer.error ?: ShatterRefusal(@"failed", @"Could not start the lossless cut.");
    return NO;
  }
  [writer startSessionAtSourceTime:start];
  @try {
    while (finished.count < inputs.count) @autoreleasepool {
      if (Stopped(input, nil, until, error)) return NO;
      if (writer.status != AVAssetWriterStatusWriting) { *error = writer.error; return NO; }
      BOOL advanced = NO;
      for (NSUInteger i = 0; i < inputs.count; i++) {
        AVAssetWriterInput *target = inputs[i];
        if ([finished containsIndex:i] || !target.readyForMoreMediaData) continue;
        advanced = YES;
        CMSampleBufferRef sample = [outputs[i] copyNextSampleBuffer];
        if (!sample) {
          if (reader.status == AVAssetReaderStatusFailed) { *error = reader.error; return NO; }
          [target markAsFinished];
          [finished addIndex:i];
          continue;
        }
        CMTime pts = CMSampleBufferGetOutputPresentationTimeStamp(sample);
        BOOL data = CMSampleBufferGetTotalSampleSize(sample) > 0 && CMTIME_IS_NUMERIC(pts);
        BOOL wrote = [written containsIndex:i], ok = YES;
        if (data && CMTimeCompare(pts, end) >= 0) {
          [target markAsFinished];
          [finished addIndex:i];
        } else if (data && i > 0) {
          ok = AppendAudio(target, sample, start, end, &wrote);
        } else if (data && CMTimeCompare(pts, start) >= 0 && (wrote || (CMTimeCompare(pts, start) == 0 && SyncPacket(sample)))) {
          ok = [target appendSampleBuffer:sample];
          wrote = ok;
        }
        CFRelease(sample);
        if (!ok) {
          *error = writer.error ?: ShatterRefusal(@"refused", @"Could not keep the original packet timing.");
          return NO;
        }
        if (wrote) [written addIndex:i];
      }
      if (!advanced) usleep(10000);
    }
    if (written.count != inputs.count) {
      ShatterFail(error, @"refused", @"This range would lose a track. Choose a wider range.");
      return NO;
    }
    [writer endSessionAtSourceTime:end];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    while (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 20))) {
      if (Stopped(input, nil, until, error)) return NO;
    }
    if (writer.status == AVAssetWriterStatusCompleted) return !Stopped(input, nil, until, error);
    *error = writer.error ?: ShatterRefusal(@"failed", @"Could not finish the lossless cut.");
    return NO;
  } @finally {
    [reader cancelReading];
    if (writer.status == AVAssetWriterStatusWriting) [writer cancelWriting];
  }
}

static BOOL SimpleCutTrack(AVAssetTrack *track) {
  NSUInteger edits = 0;
  for (AVAssetTrackSegment *segment in track.segments) {
    if (segment.isEmpty) continue;
    CMTimeMapping times = segment.timeMapping;
    if (++edits > 1 || CMTimeCompare(times.source.duration, times.target.duration) != 0) return NO;
  }
  return YES;
}

static BOOL CopyContainer(NSArray<AVAssetTrack *> *tracks, AVFileType type, ShatterError error) {
  if ([type isEqual:AVFileTypeQuickTimeMovie]) return YES;
  for (AVAssetTrack *track in tracks) {
    for (id entry in track.formatDescriptions) {
      FourCharCode codec = CMFormatDescriptionGetMediaSubType((__bridge CMFormatDescriptionRef)entry);
      if (codec == kCMVideoCodecType_AppleProRes422 || codec == kCMVideoCodecType_AppleProRes422HQ ||
          codec == kCMVideoCodecType_AppleProRes422LT || codec == kCMVideoCodecType_AppleProRes422Proxy ||
          codec == kCMVideoCodecType_AppleProRes4444 || codec == kCMVideoCodecType_AppleProRes4444XQ) {
        ShatterFail(error, @"refused", @"Use MOV to keep the original ProRes samples.");
        return NO;
      }
      if (codec == kAudioFormatLinearPCM) {
        ShatterFail(error, @"refused", @"Use MOV to keep uncompressed audio.");
        return NO;
      }
    }
  }
  return YES;
}

static CMTimeScale JoinTimeScale(CMTimeScale first, CMTimeScale second) {
  if (first <= 0 || second <= 0) return 0;
  CMTimeScale larger = MAX(first, second), smaller = MIN(first, second);
  return larger % smaller == 0 ? larger : 0;
}

static NSDictionary *JoinPackets(NSDictionary *input, double until, ShatterError error) {
  AVFileType type = [[input[@"out"] pathExtension].lowercaseString isEqual:@"mov"] ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
  AVMutableComposition *composition = [AVMutableComposition composition];
  NSMutableArray<AVMutableCompositionTrack *> *destinations = [NSMutableArray array];
  NSMutableArray *sources = [NSMutableArray array];
  NSArray<AVAssetTrack *> *first = nil;
  CMTime at = kCMTimeZero;
  double frames = 0;
  uint64_t bytes = 0;
  for (NSString *path in input[@"paths"]) @autoreleasepool {
    if (Stopped(input, nil, until, error)) return nil;
    AVURLAsset *movie = ShatterReadMovie(@{@"path":path}, error);
    if (!movie) return nil;
    [sources addObject:movie];
    NSNumber *size = nil;
    if (![movie.URL getResourceValue:&size forKey:NSURLFileSizeKey error:nil] || (bytes += size.unsignedLongLongValue) > ShatterMovieByteLimit)
      return ShatterFail(error, @"refused", @"Choose clips totaling at most 32 GiB.");
    NSMutableArray<AVAssetTrack *> *tracks = [NSMutableArray array];
    for (AVAssetTrack *track in movie.tracks) if ([track.mediaType isEqual:AVMediaTypeVideo]) [tracks addObject:track];
    if (tracks.count != 1) return ShatterFail(error, @"refused", @"A lossless join needs one video track per clip.");
    if ([input[@"paths"] count] > 1 && (CMTimeCompare(tracks.firstObject.timeRange.start, kCMTimeZero) != 0 ||
        CMTimeCompare(CMTimeRangeGetEnd(tracks.firstObject.timeRange), movie.duration) != 0))
      return ShatterFail(error, @"refused", @"The picture must cover each whole clip for a lossless join. Trim any audio-only tail first.");
    for (AVAssetTrack *track in movie.tracks) if ([track.mediaType isEqual:AVMediaTypeAudio]) [tracks addObject:track];
    if (!CopyContainer(tracks,type,error)) return nil;
    if (first && first.count != tracks.count)
      return ShatterFail(error, @"refused", @"A lossless join needs the same number of audio tracks in each clip.");
    if (!first) first = tracks;
    CMTime end = CMTimeAdd(at, movie.duration);
    frames += ceil(CMTimeGetSeconds(movie.duration) * tracks.firstObject.nominalFrameRate);
    if (!ShatterMovieRate(CMTimeGetSeconds(end), 0) || frames > ShatterFrameLimit)
      return ShatterFail(error, @"refused", @"Keep the joined video within 24 hours and 10 million frames.");
    for (NSUInteger i = 0; i < tracks.count; ++i) {
      AVAssetTrack *track = tracks[i], *reference = first[i];
      if (!SimpleCutTrack(track) || track.formatDescriptions.count != 1)
        return ShatterFail(error, @"refused", @"A retimed track or a format change needs a rendered join.");
      if (!i && (!CGSizeEqualToSize(track.naturalSize,reference.naturalSize) ||
                 !CGAffineTransformEqualToTransform(track.preferredTransform,reference.preferredTransform)))
        return ShatterFail(error, @"refused", @"A lossless join needs matching dimensions and rotation.");
      if (!CMFormatDescriptionEqual((__bridge CMFormatDescriptionRef)track.formatDescriptions.firstObject,
                                    (__bridge CMFormatDescriptionRef)reference.formatDescriptions.firstObject))
        return ShatterFail(error, @"refused", i ? @"A lossless join needs matching audio formats." :
            @"A lossless join needs matching video codecs and encoder settings.");
      if (i == destinations.count) {
        AVMutableCompositionTrack *dest = [composition addMutableTrackWithMediaType:track.mediaType preferredTrackID:kCMPersistentTrackID_Invalid];
        if (!dest) return ShatterFail(error, @"refused", @"Apple could not prepare a track for this join.");
        dest.preferredTransform = track.preferredTransform;
        dest.naturalTimeScale = track.naturalTimeScale;
        [destinations addObject:dest];
      }
      CMTimeScale scale = JoinTimeScale(destinations[i].naturalTimeScale, track.naturalTimeScale);
      if (!scale) return ShatterFail(error, @"refused", @"These track clocks cannot be joined without rounding their samples.");
      destinations[i].naturalTimeScale = scale;
      CMTimeRange range = CMTimeRangeGetIntersection(CMTimeRangeMake(kCMTimeZero,movie.duration),track.timeRange);
      NSError *cause = nil;
      if (!CMTIMERANGE_IS_VALID(range) || CMTIMERANGE_IS_EMPTY(range) ||
          ![destinations[i] insertTimeRange:range ofTrack:track atTime:CMTimeAdd(at,range.start) error:&cause])
        return ShatterFail(error, @"refused", @"Apple cannot join these tracks without encoding them.");
    }
    at = end;
  }
  AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:composition presetName:AVAssetExportPresetPassthrough];
  if (![session.supportedFileTypes containsObject:type])
    return ShatterFail(error, @"refused", @"The selected container cannot keep all tracks. Try MOV.");
  session.outputURL = [NSURL fileURLWithPath:input[@"out"]];
  session.outputFileType = type;
  BOOL dry = [input[@"dry"] boolValue];
  if (!WriteMovie(session,input,nil,until,error)) return nil;
  if (!dry) {
    AVURLAsset *result = ShatterReadMovie(@{@"path":input[@"out"]}, error);
    if (!result) return nil;
    if (AudioCount(result) != first.count - 1 || fabs(CMTimeGetSeconds(CMTimeSubtract(result.duration,at))) > .002)
      return ShatterFail(error, @"refused", @"This join would change the duration or lose an audio track.");
    at = result.duration;
  }
  return @{@"dry":@(dry),@"changed":@((BOOL)!dry),@"lossless":@YES,@"clips":@(sources.count),
           @"duration":@(CMTimeGetSeconds(at)),@"audio_tracks":@(first.count-1)};
}

static NSDictionary *CutRange(AVURLAsset *movie, NSArray *times, NSDictionary *input, double until, ShatterError error) {
  double duration = CMTimeGetSeconds(movie.duration);
  double from = [input[@"from"] doubleValue], to = [input[@"to"] ?: @(duration) doubleValue];
  if (!(0 <= from && from < to && to <= duration))
    return ShatterFail(error, @"usage", @"Choose start and end times inside the video, in seconds.");
  CMTime start = kCMTimeInvalid;
  for (NSValue *value in times) {
    CMTime stamp = value.CMTimeValue;
    if (CMTimeGetSeconds(stamp) <= from && (!CMTIME_IS_VALID(start) || CMTimeCompare(stamp, start) > 0)) start = stamp;
  }
  if (!CMTIME_IS_VALID(start)) return ShatterFail(error, @"refused", @"Choose a start at or after the first keyframe.");
  NSMutableArray<AVAssetTrack *> *video = [NSMutableArray array], *audio = [NSMutableArray array];
  for (AVAssetTrack *track in movie.tracks) {
    if ([track.mediaType isEqual:AVMediaTypeVideo]) [video addObject:track];
    if ([track.mediaType isEqual:AVMediaTypeAudio]) [audio addObject:track];
  }
  if (video.count != 1) return ShatterFail(error, @"refused", @"A lossless cut needs exactly one video track.");
  NSArray *tracks = [video arrayByAddingObjectsFromArray:audio];
  for (AVAssetTrack *track in tracks) {
    if (!SimpleCutTrack(track))
      return ShatterFail(error, @"refused", @"A discontinuous or retimed track needs a rendered trim.");
  }
  CMTime limit = to == duration ? movie.duration : CMTimeMakeWithSeconds(to, video.firstObject.naturalTimeScale);
  CMTime pictureEnd = CMTimeRangeGetEnd([video.firstObject timeRange]);
  if (CMTimeCompare(limit, pictureEnd) > 0) {
    if (input[@"spans"])
      return ShatterFail(error, @"refused", @"This range ends after the picture. Trim the audio-only tail or omit --lossless.");
    limit = pictureEnd;
  }
  if (input[@"spans"] && CMTimeGetSeconds(start) != from)
    return ShatterFail(error, @"refused", @"Every kept section must start at a keyframe. Check video keyframes or omit --lossless.");
  CMTime end = CutEnd(movie, video.firstObject, start, limit, input, until, error);
  if (!CMTIME_IS_NUMERIC(end)) return nil;
  AVFileType type = [[input[@"out"] pathExtension].lowercaseString isEqual:@"mov"] ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
  BOOL dry = [input[@"dry"] boolValue];
  if (!CopyContainer(tracks,type,error)) return nil;
  if (input[@"spans"] && fabs(CMTimeGetSeconds(end) - to) > .000001)
    return ShatterFail(error, @"refused", @"This end needs other frames to decode. Move it to a keyframe or omit --lossless.");
  if (dry) {
    if (!CheckCutAudio(movie, audio, start, end, input, until, error)) return nil;
  } else {
    if (!CopyCut(movie, tracks, type, start, end, input, until, error)) return nil;
    AVURLAsset *output = ShatterReadMovie(@{@"path":input[@"out"]}, error);
    if (!output) return nil;
    if (AudioCount(output) != audio.count)
      return ShatterFail(error, @"refused", @"The cut would lose an audio track. Try a different container.");
    end = CMTimeAdd(start, output.duration);
  }
  if (input[@"spans"] && fabs(CMTimeGetSeconds(end) - to) > .000001)
    return ShatterFail(error, @"refused", @"This end needs other frames to decode. Move it to a keyframe or omit --lossless.");
  return @{@"from":@(CMTimeGetSeconds(start)), @"to":@(CMTimeGetSeconds(end)), @"requested_from":@(from),
           @"duration":@(CMTimeGetSeconds(CMTimeSubtract(end, start))), @"audio_tracks":@(audio.count),
           @"changed":@((BOOL)!dry), @"dry":@(dry), @"lossless":@YES};
}

static NSDictionary *Cut(NSDictionary *input, BOOL list, ShatterError error) {
  double until = VideoClock() + 120;
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  NSArray *times = SyncTimes(movie, input, error);
  if (!times) return nil;
  if (list) {
    NSMutableArray *points = [NSMutableArray array];
    for (NSValue *value in times) [points addObject:@(CMTimeGetSeconds(value.CMTimeValue))];
    return @{@"duration":@(CMTimeGetSeconds(movie.duration)), @"keyframes":[points sortedArrayUsingSelector:@selector(compare:)]};
  }
  NSArray *spans = input[@"spans"];
  if (!spans) return CutRange(movie,times,input,until,error);
  NSMutableArray *paths = [NSMutableArray array];
  NSString *out = input[@"out"];
  double duration = 0;
  NSDictionary *result = nil;
  for (NSDictionary *span in spans) @autoreleasepool {
    NSMutableDictionary *part = input.mutableCopy;
    part[@"from"] = span[@"from"];
    part[@"to"] = span[@"to"];
    if (spans.count > 1)
      part[@"out"] = [out.stringByDeletingLastPathComponent stringByAppendingPathComponent:
          [NSString stringWithFormat:@"%lu.%@",(unsigned long)paths.count,out.pathExtension]];
    result = CutRange(movie,times,part,until,error);
    if (!result) return nil;
    duration += [result[@"duration"] doubleValue];
    [paths addObject:part[@"out"]];
  }
  if (spans.count == 1) return result;
  if ([input[@"dry"] boolValue]) return @{@"dry":@YES,@"changed":@NO,@"lossless":@YES,
      @"clips":@(paths.count),@"duration":@(duration),@"audio_tracks":@(AudioCount(movie))};
  NSMutableDictionary *join = input.mutableCopy;
  join[@"paths"] = paths;
  return JoinPackets(join,until,error);
}

static NSDictionary *AppleExport(NSDictionary *input, NSMutableDictionary *job, double until, ShatterError error) {
  AVURLAsset *movie = ShatterReadMovie(input, error);
  if (!movie) return nil;
  NSString *codec = input[@"codec"];
  NSString *preset = @{@"copy":AVAssetExportPresetPassthrough, @"hevc":AVAssetExportPresetHEVCHighestQuality,
                       @"audio":AVAssetExportPresetAppleM4A, @"h264":AVAssetExportPresetHighestQuality}[codec];
  AVFileType type = @{@"mov":AVFileTypeQuickTimeMovie, @"mp4":AVFileTypeMPEG4, @"ipod":AVFileTypeAppleM4A}[input[@"mux"]];
  if ([codec isEqual:@"audio"] && !AudioCount(movie)) return ShatterFail(error, @"refused", @"Choose a video with audio.");
  AVAssetExportSession *session = [AVAssetExportSession exportSessionWithAsset:movie presetName:preset];
  if (![session.supportedFileTypes containsObject:type]) return ShatterFail(error, @"refused", @"Apple cannot export this combination of tracks.");
  session.outputURL = [NSURL fileURLWithPath:input[@"out"]];
  session.outputFileType = type;
  return WriteMovie(session, input, job, until, error);
}

static volatile sig_atomic_t toolStopped;

static void StopTool(int signal) { toolStopped = 1; }

uint8_t shatter_codec_worker(const uint8_t *bytes, size_t length) {
  @autoreleasepool {
    NSData *data = [NSData dataWithBytes:bytes length:length];
    NSDictionary *plan = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![plan isKindOfClass:NSDictionary.class]) return 1;
    pid_t parent = getppid();
    char resident[PROC_PIDPATHINFO_MAXSIZE], self[PROC_PIDPATHINFO_MAXSIZE];
    if (parent <= 1 || parent != [plan[@"parent"] intValue] || proc_pidpath(parent, resident, sizeof resident) <= 0 ||
        proc_pidpath(getpid(), self, sizeof self) <= 0 || strcmp(resident, self) != 0) return 1;
    NSArray<NSString *> *args = plan[@"args"];
    NSString *binary = plan[@"binary"];
    if (![args isKindOfClass:NSArray.class] || args.count > 128 || ![binary isKindOfClass:NSString.class] || ![binary hasPrefix:@"/"])
      return 1;
    char *argv[130] = {(char *)binary.fileSystemRepresentation};
    for (NSUInteger i = 0; i < args.count; i++) {
      if (![args[i] isKindOfClass:NSString.class]) return 1;
      argv[i+1] = (char *)args[i].UTF8String;
    }
    char *env[] = {"LC_ALL=C", NULL};
    struct sigaction action = {.sa_handler = StopTool};
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGTERM, &action, NULL) != 0) return 1;
    posix_spawnattr_t attr;
    if (posix_spawnattr_init(&attr) != 0) return 1;
    pid_t child = 0;
    int spawned = posix_spawnattr_setpgroup(&attr, 0);
    if (!spawned) spawned = posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETPGROUP);
    if (!spawned && !toolStopped && getppid() == parent)
      spawned = posix_spawn(&child, argv[0], NULL, &attr, argv, env);
    posix_spawnattr_destroy(&attr);
    if (spawned) return 127;
    if (!child) return 1;
    double until = VideoClock() + [plan[@"seconds"] doubleValue] + 0.25;
    int status = 0;
    BOOL reaped = NO;
    while (!toolStopped && getppid() == parent && VideoClock() < until) {
      pid_t result = waitpid(child, &status, WNOHANG);
      if (result == child) { reaped = YES; break; }
      if (result < 0 && errno != EINTR) return 1;
      usleep(25000);
    }
    BOOL orphaned = getppid() != parent;
    if (toolStopped || orphaned || VideoClock() >= until) {
      if (!reaped) {
        kill(-child, SIGKILL);
        while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
      }
      if (orphaned && [plan[@"clean"] boolValue]) {
        NSString *folder = NSFileManager.defaultManager.currentDirectoryPath;
        if ([folder.lastPathComponent hasPrefix:@"transfer-video-"] && [folder.stringByDeletingLastPathComponent hasSuffix:@"/run/outbox"])
          [NSFileManager.defaultManager removeItemAtPath:folder error:nil];
      }
      return 1;
    }
    return WIFEXITED(status) ? (uint8_t)WEXITSTATUS(status) : 1;
  }
}

static NSData *RunTool(NSDictionary *input, NSFileHandle *source, NSArray *args, NSMutableDictionary *job, double until, ShatterError error) {
  if (lseek(source.fileDescriptor, 0, SEEK_SET) != 0)
    return ShatterFail(error, @"refused", @"Choose a seekable local video file.");
  BOOL probing = [[input[@"binary"] lastPathComponent] isEqual:@"ffprobe"];
  double seconds = until - VideoClock();
  if (Stopped(input, job, until, error)) return nil;
  NSDictionary *plan = @{@"binary":input[@"binary"], @"args":args, @"parent":@(getpid()),
                          @"seconds":@(seconds), @"clean":@(input[@"folder"] != nil)};
  NSData *config = [NSJSONSerialization dataWithJSONObject:plan options:0 error:nil];
  NSString *payload = [[NSString alloc] initWithData:config encoding:NSUTF8StringEncoding];
  char executable[PROC_PIDPATHINFO_MAXSIZE];
  if (!payload || proc_pidpath(getpid(), executable, sizeof executable) <= 0)
    return ShatterFail(error, @"failed", @"Could not prepare the video worker.");
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@(executable)];
  task.arguments = @[@"--codec-worker", payload];
  NSString *home = NSProcessInfo.processInfo.environment[@"SHATTER_HOME"];
  task.environment = home ? @{@"LC_ALL":@"C", @"SHATTER_HOME":home} : @{@"LC_ALL":@"C"};
  if (input[@"folder"]) task.currentDirectoryURL = [NSURL fileURLWithPath:input[@"folder"] isDirectory:YES];
  task.qualityOfService = NSQualityOfServiceUtility;
  task.standardInput = source;
  task.standardError = NSFileHandle.fileHandleWithNullDevice;
  NSPipe *pipe = [NSPipe pipe];
  task.standardOutput = pipe;
  int fd = pipe.fileHandleForReading.fileDescriptor;
  if (fcntl(fd, F_SETFL, O_NONBLOCK) < 0) return ShatterFail(error, @"failed", @"Could not read video progress.");
  NSError *cause = nil;
  if (![task launchAndReturnError:&cause]) return ShatterFail(error, @"not-found", @"Cannot run the selected FFmpeg tools. Check ffmpeg_path.");
  NSMutableData *output = [NSMutableData data];
  @try {
    for (;;) @autoreleasepool {
      BOOL running = task.running;
      if (Stopped(input, job, until, error)) return nil;
      char bytes[16384];
      ssize_t n = read(fd, bytes, sizeof bytes);
      if (n > 0) {
        if (output.length + n > 1024 * 1024) return ShatterFail(error, @"refused", @"The video has too much metadata.");
        [output appendBytes:bytes length:n];
        if (!probing) {
          NSString *chunk = [[NSString alloc] initWithData:output encoding:NSUTF8StringEncoding];
          NSArray *lines = [chunk componentsSeparatedByString:@"\n"];
          for (NSUInteger i = 0; i + 1 < lines.count; i++) {
            NSString *line = lines[i];
            if ([line hasPrefix:@"out_time_us="]) {
              double t = MAX(0, [line substringFromIndex:12].doubleValue / 1000000.);
              @synchronized (jobs) { job[@"seconds"] = @(t); }
            }
          }
          [output setData:[lines.lastObject dataUsingEncoding:NSUTF8StringEncoding]];
        }
      } else if (n < 0 && errno == EINTR) continue;
      else if (!running) break;
      else usleep(25000);
    }
    if (task.terminationStatus == 127)
      return ShatterFail(error, @"not-found", @"Cannot run the selected FFmpeg tools. Check ffmpeg_path.");
    if (task.terminationStatus != 0)
      return ShatterFail(error, @"refused", probing ? @"FFprobe could not read this video." : @"FFmpeg could not write this format. Check the tracks, encoder options and available codecs.");
    return output;
  } @finally {
    if (task.running) {
      [task terminate];
      [task waitUntilExit];
    }
    [pipe.fileHandleForReading closeFile];
  }
}

static NSArray *FileInput(NSDictionary *input) {
  NSString *demuxer = input[@"demuxer"];
  NSArray *options = [demuxer isEqual:@"mov"] ? @[@"-enable_drefs", @"0", @"-use_absolute_path", @"0"] : @[];
  return [@[@"-max_alloc", @"268435456", @"-max_pixels", @"36000000", @"-max_streams", @"32",
            @"-protocol_whitelist", @"fd", @"-f", demuxer, @"-fd", @"0"]
          arrayByAddingObjectsFromArray:[options arrayByAddingObjectsFromArray:@[@"-i", @"fd:"]]];
}

static NSDictionary *InspectVideo(NSDictionary *input, NSFileHandle *file, NSMutableDictionary *job, double until, ShatterError error) {
  NSMutableDictionary *probe = [input mutableCopy];
  if (job) {
    NSString *binary = [input[@"binary"] stringByDeletingLastPathComponent];
    probe[@"binary"] = [binary stringByAppendingPathComponent:@"ffprobe"];
    if (![NSFileManager.defaultManager isExecutableFileAtPath:probe[@"binary"]])
      return ShatterFail(error, @"not-found", @"Choose an ffmpeg with ffprobe beside it to check video limits.");
    [probe removeObjectForKey:@"folder"];
  }
  NSString *fields = @"format=duration:stream=index,codec_type,width,height,coded_width,coded_height,nb_frames,avg_frame_rate,r_frame_rate,duration,channels,sample_rate";
  if (!job) fields = [fields stringByAppendingString:@":format_tags:stream_tags"];
  NSMutableArray *args = [@[@"-v", @"error", @"-show_entries", fields, @"-of", @"json"] mutableCopy];
  [args addObjectsFromArray:FileInput(input)];
  NSData *raw = RunTool(probe, file, args, job, MIN(until, VideoClock() + 15), error);
  if (!raw) return nil;
  NSDictionary *info = [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
  if (![info isKindOfClass:NSDictionary.class] || ![info[@"streams"] isKindOfClass:NSArray.class])
    return ShatterFail(error, @"refused", @"Could not read the video tracks.");
  double duration = [info[@"format"][@"duration"] doubleValue];
  NSArray *tracks = info[@"streams"];
  if (!tracks.count || tracks.count > ShatterTrackLimit || !ShatterMovieRate(duration, 0))
    return ShatterFail(error, @"refused", @"Choose a video up to 24 hours with at most 32 tracks.");
  for (NSDictionary *stream in tracks) {
    double seconds = MAX(duration, [stream[@"duration"] doubleValue]);
    if (!ShatterMovieRate(seconds, 0) || [stream[@"channels"] intValue] > 32 || [stream[@"sample_rate"] doubleValue] > 384000)
      return ShatterFail(error, @"refused", @"Choose a shorter track with at most 32 channels and a sample rate up to 384 kHz.");
    if (![stream[@"codec_type"] isEqual:@"video"]) continue;
    double w = MAX([stream[@"width"] doubleValue], [stream[@"coded_width"] doubleValue]);
    double h = MAX([stream[@"height"] doubleValue], [stream[@"coded_height"] doubleValue]);
    if (!ShatterMovieSize(w, h)) return ShatterFail(error, @"refused", @"Choose video frames up to 36 million pixels.");
    double fps = 0;
    for (NSString *key in @[@"avg_frame_rate", @"r_frame_rate"]) {
      NSArray *rate = [stream[key] componentsSeparatedByString:@"/"];
      if (rate.count == 2 && [rate[1] doubleValue] > 0) fps = [rate[0] doubleValue] / [rate[1] doubleValue];
      if (fps > 0) break;
    }
    if (!ShatterMovieRate(seconds, fps) || [stream[@"nb_frames"] doubleValue] > ShatterFrameLimit)
      return ShatterFail(error, @"refused", @"Choose a video up to 480 fps and 10 million frames.");
  }
  return info;
}

static NSDictionary *Convert(NSDictionary *input, ShatterError error) {
  BOOL apple = [input[@"apple"] boolValue], dry = [input[@"dry"] boolValue];
  NSString *key = input[@"job"];
  int passes = [input[@"passes"] intValue];
  NSMutableDictionary *job = [@{@"pass":@1, @"passes":@(passes), @"seconds":@0, @"canceled":@NO} mutableCopy];
  @synchronized (jobs) {
    if (jobs[key]) return ShatterFail(error, @"busy", @"That conversion is already running. Choose another job name.");
    if (!dry) jobs[key] = job;
  }
  @try {
    double until = VideoClock() + [input[@"timeout"] doubleValue];
    NSDictionary *render = nil;
    if (input[@"spans"]) {
      render = ShatterConvertFilm(input, ^BOOL(double seconds, ShatterError failure) {
        @synchronized (jobs) {
          job[@"seconds"] = @(seconds);
          job[@"progress"] = @(seconds / [input[@"duration"] doubleValue]);
        }
        return Stopped(input, job, until, failure);
      }, error);
      if (!render) return nil;
    } else if (apple) {
      if (!AppleExport(input, job, until, error)) return nil;
    } else {
      NSFileHandle *file = ShatterMovieInput(input[@"path"], [input[@"demuxer"] isEqual:@"mov"], error);
      if (!file || !InspectVideo(input, file, job, until, error)) return nil;
      for (int pass = 1; !dry && pass <= passes; pass++) {
        @synchronized (jobs) { job[@"pass"] = @(pass); job[@"seconds"] = @0; }
        NSMutableArray *args = [@[@"-nostdin", @"-n", @"-v", @"error", @"-xerror", @"-nostats", @"-progress", @"pipe:1",
                                  @"-threads", @"3", @"-filter_threads", @"2"] mutableCopy];
        [args addObjectsFromArray:FileInput(input)];
        [args addObjectsFromArray:input[@"arguments"]];
        if (passes == 2) [args addObjectsFromArray:@[@"-pass", @(pass).stringValue, @"-passlogfile", @"stats"]];
        if (pass < passes) [args addObjectsFromArray:@[@"-an", @"-f", @"null", @"-"]];
        else [args addObjectsFromArray:@[@"-f", input[@"mux"], input[@"out"]]];
        if (!RunTool(input, file, args, job, until, error)) return nil;
      }
    }
    @synchronized (jobs) {
      if (Stopped(input, job, until, error)) return nil;
      job[@"finishing"] = @YES;
    }
    if (render) return render;
    return @{@"codec":input[@"codec"], @"audio":input[@"audio"], @"hardware":input[@"hardware"], @"passes":@(passes),
             @"tone_map":input[@"tone_map"], @"encoder":apple ? @"apple" : @"ffmpeg", @"job":key,
             @"dry":@(dry), @"changed":@((BOOL)!dry)};
  } @finally {
    if (!dry) @synchronized (jobs) { [jobs removeObjectForKey:key]; }
  }
}

static NSDictionary *Tags(NSDictionary *input, ShatterError error) {
  if ([input[@"demuxer"] isEqual:@"mov"]) {
    AVURLAsset *movie = ShatterReadMovie(input, error);
    if (!movie) return nil;
    NSMutableDictionary *tags = [NSMutableDictionary dictionary];
    for (AVMetadataItem *item in movie.metadata) {
      NSString *key = item.commonKey ?: item.identifier;
      NSString *value = item.stringValue;
      if (key.length && value.length && value.length <= 4096 && tags.count < 128) tags[key] = value;
    }
    return @{@"tags":tags};
  }
  NSFileHandle *file = ShatterMovieInput(input[@"path"], NO, error);
  if (!file) return nil;
  NSDictionary *info = InspectVideo(input, file, nil, VideoClock() + 15, error);
  if (!info) return nil;
  NSMutableDictionary *tags = [info[@"format"][@"tags"] mutableCopy] ?: [NSMutableDictionary dictionary];
  for (NSDictionary *stream in info[@"streams"]) {
    if (stream[@"tags"]) tags[[NSString stringWithFormat:@"track-%@", stream[@"index"]]] = stream[@"tags"];
  }
  return @{@"tags":tags};
}

void ShatterOpenCut(void) {
  jobs = [NSMutableDictionary dictionary];
  ShatterRegister(@"cut.join", ^NSDictionary *(NSDictionary *input, ShatterError error) { return JoinPackets(input,VideoClock()+120,error); });
  ShatterRegister(@"video.keyframes", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Cut(input, YES, error); });
  ShatterRegister(@"video.cut", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Cut(input, NO, error); });
  ShatterRegister(@"cut.convert", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Convert(input, error); });
  ShatterRegister(@"cut.status", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Control(input, NO); });
  ShatterRegister(@"cut.cancel", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Control(input, YES); });
  ShatterRegister(@"cut.tags", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Tags(input, error); });
}
