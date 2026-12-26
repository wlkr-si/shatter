#import "support.h"
#import <AVFoundation/AVFoundation.h>
#include <fcntl.h>
#include <libproc.h>
#include <spawn.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <signal.h>
#include <unistd.h>

extern AVURLAsset *ShatterReadMovie(NSDictionary *input, ShatterError error);
extern BOOL ShatterFilmClientGone(NSDictionary *input);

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
  for (;;) @autoreleasepool {
    if (ShatterFilmClientGone(input)) return ShatterFail(error, @"refused", @"Keyframe search canceled.");
    if (VideoClock() >= until) return ShatterFail(error, @"timeout", @"Try a shorter video.");
    CMSampleBufferRef buffer = [packets copyNextSampleBuffer];
    if (!buffer) break;
    CMTime stamp = CMSampleBufferGetOutputPresentationTimeStamp(buffer);
    if (CMSampleBufferGetTotalSampleSize(buffer) && SyncPacket(buffer) &&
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
    return ShatterFail(error, @"failed", @"Apple could not export this video. Check the tracks and free disk space.");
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
    if (!begun && data && CMTimeCompare(pts, start) == 0) begun = SyncPacket(sample);
    boundary = begun && data && CMTimeCompare(pts, limit) >= 0;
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
    if (boundary) break;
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
    if (CMTimeGetSeconds(stamp) <= from && (!CMTIME_IS_VALID(start) || CMTimeCompare(stamp, start) > 0)) start = stamp;
  }
  if (list) return @{@"duration":@(duration), @"keyframes":[points sortedArrayUsingSelector:@selector(compare:)]};
  if (!CMTIME_IS_VALID(start)) return ShatterFail(error, @"refused", @"Choose a start at or after the first keyframe.");
  NSMutableArray *video = [NSMutableArray array], *audio = [NSMutableArray array];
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
  CMTime limit = to == duration ? movie.duration : CMTimeMakeWithSeconds(to, 600000);
  double until = VideoClock() + 120;
  CMTime end = CutEnd(movie, video.firstObject, start, limit, input, until, error);
  if (!CMTIME_IS_NUMERIC(end)) return nil;
  AVFileType type = [[input[@"out"] pathExtension].lowercaseString isEqual:@"mov"] ? AVFileTypeQuickTimeMovie : AVFileTypeMPEG4;
  BOOL dry = [input[@"dry"] boolValue];
  if (!dry) {
    if (!CopyCut(movie, tracks, type, start, end, input, until, error)) return nil;
    AVURLAsset *output = ShatterReadMovie(@{@"path":input[@"out"]}, error);
    if (!output) return nil;
    if (AudioCount(output) != audio.count)
      return ShatterFail(error, @"refused", @"The cut would lose an audio track. Try a different container.");
    end = CMTimeAdd(start, output.duration);
  }
  return @{@"from":@(CMTimeGetSeconds(start)), @"to":@(CMTimeGetSeconds(end)), @"requested_from":@(from),
           @"duration":@(CMTimeGetSeconds(CMTimeSubtract(end, start))), @"audio_tracks":@(audio.count),
           @"changed":@((BOOL)!dry), @"dry":@(dry), @"lossless":@YES};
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

static NSData *RunTool(NSDictionary *input, NSArray *args, NSMutableDictionary *job, double until, ShatterError error) {
  int inputFD = open([input[@"path"] fileSystemRepresentation], O_RDONLY | O_NONBLOCK | O_CLOEXEC);
  struct stat info;
  if (inputFD < 0 || fstat(inputFD, &info) != 0 || !S_ISREG(info.st_mode)) {
    if (inputFD >= 0) close(inputFD);
    return ShatterFail(error, @"not-found", @"Choose a readable local video.");
  }
  NSFileHandle *source = [[NSFileHandle alloc] initWithFileDescriptor:inputFD closeOnDealloc:YES];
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
        if (job) {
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
      return ShatterFail(error, @"refused", job ? @"FFmpeg could not write this format. Check the tracks, encoder options and available codecs." : @"FFprobe could not read these video tags.");
    return output;
  } @finally {
    if (task.running) {
      [task terminate];
      [task waitUntilExit];
    }
    [source closeFile];
    [pipe.fileHandleForReading closeFile];
  }
}

static NSArray *FileInput(NSDictionary *input) {
  NSString *demuxer = input[@"demuxer"];
  NSArray *options = [demuxer isEqual:@"mov"] ? @[@"-enable_drefs", @"0", @"-use_absolute_path", @"0"] : @[];
  return [@[@"-protocol_whitelist", @"fd", @"-f", demuxer, @"-fd", @"0"]
          arrayByAddingObjectsFromArray:[options arrayByAddingObjectsFromArray:@[@"-i", @"fd:"]]];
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
    if (apple) {
      if (!AppleExport(input, job, until, error)) return nil;
    } else {
      for (int pass = 1; !dry && pass <= passes; pass++) {
        @synchronized (jobs) { job[@"pass"] = @(pass); job[@"seconds"] = @0; }
        NSMutableArray *args = [@[@"-nostdin", @"-n", @"-v", @"error", @"-xerror", @"-nostats", @"-progress", @"pipe:1",
                                  @"-threads", @"3", @"-filter_threads", @"2"] mutableCopy];
        [args addObjectsFromArray:FileInput(input)];
        [args addObjectsFromArray:input[@"arguments"]];
        if (passes == 2) [args addObjectsFromArray:@[@"-pass", @(pass).stringValue, @"-passlogfile", @"stats"]];
        if (pass < passes) [args addObjectsFromArray:@[@"-an", @"-f", @"null", @"-"]];
        else [args addObjectsFromArray:@[@"-f", input[@"mux"], input[@"out"]]];
        if (!RunTool(input, args, job, until, error)) return nil;
      }
    }
    @synchronized (jobs) {
      if (Stopped(input, job, until, error)) return nil;
      job[@"finishing"] = @YES;
    }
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
  NSMutableArray *args = [@[@"-v", @"error", @"-show_entries", @"format_tags:stream_tags:stream=index", @"-of", @"json"] mutableCopy];
  [args addObjectsFromArray:FileInput(input)];
  NSData *raw = RunTool(input, args, nil, VideoClock() + 15, error);
  if (!raw) return nil;
  NSDictionary *info = [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
  if (![info isKindOfClass:NSDictionary.class]) return ShatterFail(error, @"failed", @"Could not read video tags.");
  NSMutableDictionary *tags = [info[@"format"][@"tags"] mutableCopy] ?: [NSMutableDictionary dictionary];
  for (NSDictionary *stream in info[@"streams"]) {
    if (stream[@"tags"]) tags[[NSString stringWithFormat:@"track-%@", stream[@"index"]]] = stream[@"tags"];
  }
  return @{@"tags":tags};
}

void ShatterOpenCut(void) {
  jobs = [NSMutableDictionary dictionary];
  ShatterRegister(@"video.keyframes", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Cut(input, YES, error); });
  ShatterRegister(@"video.cut", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Cut(input, NO, error); });
  ShatterRegister(@"cut.convert", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Convert(input, error); });
  ShatterRegister(@"cut.status", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Control(input, NO); });
  ShatterRegister(@"cut.cancel", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Control(input, YES); });
  ShatterRegister(@"cut.tags", ^NSDictionary *(NSDictionary *input, ShatterError error) { return Tags(input, error); });
}
