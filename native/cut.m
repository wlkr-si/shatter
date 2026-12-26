#import "support.h"
#import <AVFoundation/AVFoundation.h>
#include <fcntl.h>
#include <signal.h>
#include <unistd.h>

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

static NSMutableDictionary<NSString *, NSMutableDictionary *> *jobs;

static NSDictionary *Control(NSDictionary *input, BOOL cancel) {
  NSString *key = input[@"job"];
  @synchronized (jobs) {
    NSMutableDictionary *job = jobs[key];
    BOOL change = cancel && job && ![job[@"canceled"] boolValue] && ![input[@"dry"] boolValue];
    if (change) job[@"canceled"] = @YES;
    NSMutableDictionary *result = job.mutableCopy ?: [NSMutableDictionary dictionary];
    result[@"job"] = key;
    result[@"running"] = @((BOOL)(job != nil));
    result[@"changed"] = @(change);
    result[@"dry"] = @([input[@"dry"] boolValue]);
    return result;
  }
}

static BOOL Stopped(NSDictionary *input, NSMutableDictionary *job, NSDate *until, ShatterError error) {
  BOOL canceled = ShatterFilmClientGone(input);
  @synchronized (jobs) { canceled |= [job[@"canceled"] boolValue]; }
  if (canceled) *error = ShatterRefusal(@"refused", @"Conversion canceled.");
  else if (until.timeIntervalSinceNow <= 0) *error = ShatterRefusal(@"timeout", @"The video took too long. Try a shorter clip.");
  else return NO;
  return YES;
}

static NSDictionary *WriteMovie(AVAssetExportSession *session, NSDictionary *input, NSMutableDictionary *job, NSDate *until, ShatterError error) {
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
  BOOL dry = [input[@"dry"] boolValue];
  NSUInteger audio = AudioCount(movie);
  if (!WriteMovie(session, input, nil, [NSDate dateWithTimeIntervalSinceNow:120], error)) return nil;
  if (!dry) {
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

static NSDictionary *AppleExport(NSDictionary *input, NSMutableDictionary *job, NSDate *until, ShatterError error) {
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

static NSData *RunTool(NSDictionary *input, NSArray *args, NSMutableDictionary *job, NSDate *until, ShatterError error) {
  NSString *path = input[@"binary"];
  NSFileHandle *source = [NSFileHandle fileHandleForReadingAtPath:input[@"path"]];
  if (!source) return ShatterFail(error, @"not-found", @"Choose a readable local video.");
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:path];
  task.arguments = args;
  task.environment = @{@"LC_ALL":@"C"};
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
      } else if (!running) break;
      else usleep(25000);
    }
    if (task.terminationStatus != 0)
      return ShatterFail(error, @"refused", job ? @"FFmpeg could not write this format. Check the tracks, encoder options and available codecs." : @"FFprobe could not read these video tags.");
    return output;
  } @finally {
    if (task.running) {
      [task terminate];
      for (int i = 0; i < 20 && task.running; i++) usleep(10000);
      if (task.running) kill(task.processIdentifier, SIGKILL);
    }
    [source closeFile];
    [pipe.fileHandleForReading closeFile];
  }
}

static NSArray *FileInput(NSDictionary *input) {
  return @[@"-protocol_whitelist", @"fd", @"-f", input[@"demuxer"], @"-fd", @"0", @"-i", @"fd:"];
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
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:[input[@"timeout"] doubleValue]];
    if (apple) {
      if (!AppleExport(input, job, until, error)) return nil;
    } else {
      if ([input[@"demuxer"] isEqual:@"mov"] && !ShatterReadMovie(input, error)) return nil;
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
    if (Stopped(input, job, until, error)) return nil;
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
  NSData *raw = RunTool(input, args, nil, [NSDate dateWithTimeIntervalSinceNow:15], error);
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
