#import "image.h"
#import <CommonCrypto/CommonDigest.h>
#import <libproc.h>
#import <signal.h>
#import <stdatomic.h>
#import <sys/stat.h>
#import <unistd.h>

static NSObject *BoardGate(void) {
  static NSObject *gate;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ gate = [NSObject new]; });
  return gate;
}

static atomic_bool slowOwner;
static BOOL boardHeld;
static NSMutableArray *boardReaders, *boardWriters;

static BOOL TakeBoard(BOOL writer, dispatch_time_t deadline) {
  dispatch_semaphore_t turn = dispatch_semaphore_create(0);
  NSMutableArray *line;
  @synchronized (BoardGate()) {
    if (!boardHeld) {
      boardHeld = YES;
      return YES;
    }
    if (!boardReaders) {
      boardReaders = [NSMutableArray array];
      boardWriters = [NSMutableArray array];
    }
    line = writer ? boardWriters : boardReaders;
    [line addObject:turn];
  }
  if (!dispatch_semaphore_wait(turn, deadline)) return YES;
  @synchronized (BoardGate()) {
    if ([line indexOfObjectIdenticalTo:turn] == NSNotFound) return YES;
    [line removeObjectIdenticalTo:turn];
    return NO;
  }
}

static void ReleaseBoard(BOOL writer) {
  @synchronized (BoardGate()) {
    NSMutableArray *line = writer ? boardReaders : boardWriters;
    if (!line.count) line = writer ? boardWriters : boardReaders;
    if (line.count) {
      dispatch_semaphore_t turn = line.firstObject;
      [line removeObjectAtIndex:0];
      dispatch_semaphore_signal(turn);
    } else {
      boardHeld = NO;
    }
  }
}

BOOL ShatterBoardEvent(dispatch_block_t work) {
  if (!TakeBoard(NO, dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC))) return NO;
  @try {
    return ShatterCallback(work);
  } @finally {
    ReleaseBoard(NO);
  }
}

NSDictionary *ShatterBoardAccess(BOOL read, ShatterError error, NSDictionary *(^work)(ShatterError)) {
  dispatch_time_t until = dispatch_time(DISPATCH_TIME_NOW, (read ? 750 : 150) * NSEC_PER_MSEC);
  if (!TakeBoard(!read, until)) return ShatterFail(error, @"busy", @"Waiting for the clipboard owner.");
  if (!read) {
    @try {
      return work(error);
    } @finally {
      ReleaseBoard(YES);
    }
  }
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  __block NSDictionary *reply = nil;
  __block NSError *failure = nil;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      if (!ShatterCallback(^{ reply = work(&failure); }))
        failure = ShatterRefusal(@"conflict", @"The clipboard is no longer available.");
    }
    atomic_store(&slowOwner, false);
    ReleaseBoard(NO);
    dispatch_semaphore_signal(done);
  });
  if (dispatch_semaphore_wait(done, until))
    return ShatterFail(error, @"timeout", @"The clipboard owner did not answer.");
  *error = failure;
  return reply;
}

static NSString *BoardName(NSDictionary *input) {
  NSString *name = input[@"pasteboard"];
  if (name.length && ![name isEqual:NSPasteboardNameGeneral]) return name;
  if (!shatter_resident() || shatter_development()) {
    return [NSString stringWithFormat:@"si.wlkr.shatter.dev.%d", getpid()];
  }
  return NSPasteboardNameGeneral;
}

static NSPasteboard *NamedBoard(NSString *name) {
  return [name isEqual:NSPasteboardNameGeneral] ? NSPasteboard.generalPasteboard : [NSPasteboard pasteboardWithName:name];
}

NSPasteboard *ShatterBoard(NSDictionary *input) {
  return NamedBoard(BoardName(input));
}

static BOOL PrivateTypes(NSArray<NSPasteboardType> *types) {
  for (NSString *type in types) {
    NSString *name = type.lowercaseString;
    if ([name isEqual:@"org.nspasteboard.concealedtype"] || [name isEqual:@"org.nspasteboard.transienttype"] ||
        [name isEqual:@"de.petermaurer.transientpasteboardtype"] || [name isEqual:@"com.agilebits.onepassword"]) return YES;
  }
  return NO;
}

BOOL ShatterPrivateBoard(NSPasteboard *board, NSArray<NSPasteboardItem *> *items) {
  if (PrivateTypes(board.types)) return YES;
  for (NSPasteboardItem *item in items) if (PrivateTypes(item.types)) return YES;
  return NO;
}

static NSString *PredictionType(NSString *marker, NSInteger change) {
  return [NSString stringWithFormat:@"si.wlkr.shatter.prediction.%@.%ld", marker, (long)change];
}

static NSDictionary *RetractPrediction(NSDictionary *input, ShatterError error) {
  NSString *marker = input[@"marker"];
  NSString *text = input[@"text"];
  NSString *name = input[@"pasteboard"];
  if (![marker isKindOfClass:NSString.class] || ![[NSUUID alloc] initWithUUIDString:marker] ||
      ![text isKindOfClass:NSString.class] || !text.length || ![name isKindOfClass:NSString.class] || !name.length)
    return ShatterFail(error, @"usage", @"Invalid predicted link receipt.");
  NSPasteboard *board = ShatterBoard(input);
  NSInteger change = board.changeCount;
  if (![board.types containsObject:PredictionType(marker, change)] || board.changeCount != change)
    return @{@"changed": @NO};
  [board clearContents];
  return @{@"changed": @YES};
}

static BOOL SetClipboardText(NSPasteboardItem *item, NSString *text) {
  if (![item setString:text forType:NSPasteboardTypeString]) return NO;
  if ([text containsString:@"\t"])
    return [item setString:text forType:@"public.utf8-tab-separated-values-text"];
  if ([text hasPrefix:@"https://"] || [text hasPrefix:@"http://"]) {
    NSURL *link = [NSURL URLWithString:text encodingInvalidCharacters:NO];
    if (link.host.length && !link.user && !link.password)
      return [item setString:text forType:NSPasteboardTypeURL];
  }
  if (text.length == 7 && [text hasPrefix:@"#"]) {
    NSScanner *scanner = [NSScanner scannerWithString:[text substringFromIndex:1]];
    scanner.charactersToBeSkipped = nil;
    unsigned rgb;
    if ([scanner scanHexInt:&rgb] && scanner.isAtEnd && ![text.lowercaseString hasPrefix:@"#0x"]) {
      NSColor *color = [NSColor colorWithSRGBRed:(rgb >> 16) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1];
      return [item setData:[color pasteboardPropertyListForType:NSPasteboardTypeColor] forType:NSPasteboardTypeColor];
    }
  }
  return YES;
}

static NSURL *TransferRoot(NSDictionary *input, BOOL drag) {
  NSString *home = NSProcessInfo.processInfo.environment[@"SHATTER_HOME"] ?: @"";
  NSString *scope = [NSString stringWithFormat:@"%@/%@", home, drag ? @"drag" : BoardName(input)];
  NSData *name = [scope dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA256_DIGEST_LENGTH];
  CC_SHA256(name.bytes, (CC_LONG)name.length, digest);
  NSMutableString *key = [NSMutableString stringWithCapacity:sizeof digest * 2];
  for (size_t i = 0; i < sizeof digest; i++) [key appendFormat:@"%02x", digest[i]];
  NSURL *root = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
  return [[root URLByAppendingPathComponent:drag ? @"Drops" : @"Copies" isDirectory:YES] URLByAppendingPathComponent:key isDirectory:YES];
}

static void SweepTransfers(NSURL *root, NSURL *keep, BOOL drag) {
  NSFileManager *files = NSFileManager.defaultManager;
  for (NSURL *old in [files contentsOfDirectoryAtURL:root includingPropertiesForKeys:nil options:0 error:nil]) {
    if ([old.lastPathComponent isEqual:keep.lastPathComponent] || ![[NSUUID alloc] initWithUUIDString:old.lastPathComponent]) continue;
    struct stat info;
    if (lstat(old.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode) || info.st_uid != getuid()) continue;
    if ((drag || ![files fileExistsAtPath:[old.path stringByAppendingPathComponent:@".published"]]) &&
        time(NULL) - info.st_mtime < 86400) continue;
    [files removeItemAtURL:old error:nil];
  }
}

static NSDictionary *TransferFolder(NSDictionary *input, ShatterError error) {
  BOOL drag = [input[@"drag"] boolValue];
  NSURL *root = TransferRoot(input, drag);
  if (drag) SweepTransfers(root, nil, YES);
  NSURL *folder = [root URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
  if (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil])
    return ShatterFail(error, @"failed", @"Could not prepare a private folder for the files.");
  return @{@"folder":folder.path};
}

static NSData *ClipboardTIFF(CGImageSourceRef source, NSUInteger limit) {
  for (NSNumber *compression in @[@5, @1]) {
    @autoreleasepool {
      NSMutableData *tiff = [NSMutableData data];
      CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)tiff, (__bridge CFStringRef)NSPasteboardTypeTIFF, 1, NULL);
      if (!dest) return nil;
      CGImageDestinationAddImageFromSource(dest, source, 0, (__bridge CFDictionaryRef)@{@"{TIFF}":@{@"Compression":compression}});
      BOOL ok = CGImageDestinationFinalize(dest);
      CFRelease(dest);
      if (ok && tiff.length <= limit) return tiff;
    }
  }
  return nil;
}

static atomic_uint pendingTiffCount;
static NSHashTable<NSPasteboardItem *> *promisedTiffs;

void ShatterFinishClipboard(void) {
  NSArray<NSPasteboardItem *> *items;
  @synchronized (BoardGate()) {
    items = promisedTiffs.allObjects;
    [promisedTiffs removeAllObjects];
  }
  if (!items.count) return;
  dispatch_group_t pending = dispatch_group_create();
  dispatch_group_async(pending, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      for (NSPasteboardItem *item in items) ShatterCallback(^{ [item dataForType:NSPasteboardTypeTIFF]; });
    }
  });
  dispatch_group_wait(pending, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC));
}

@interface SHTiffProvider : NSObject <NSPasteboardItemDataProvider>
- (instancetype)initWithPNG:(NSData *)png limit:(NSUInteger)limit;
- (void)prepare;
@end

@implementation SHTiffProvider {
  dispatch_group_t _ready;
  NSData *_png;
  NSUInteger _limit;
  NSData *_bytes;
}

- (instancetype)initWithPNG:(NSData *)png limit:(NSUInteger)limit {
  if (!(self = [super init])) return nil;
  _png = png;
  _limit = limit;
  return self;
}

- (void)prepare {
  @synchronized (self) {
    if (_ready) return;
    _ready = dispatch_group_create();
    NSData *png = _png;
    _png = nil;
    atomic_fetch_add(&pendingTiffCount, 1);
    dispatch_group_async(_ready, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      @autoreleasepool {
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)png, NULL);
        if (source) {
          self->_bytes = ClipboardTIFF(source, self->_limit);
          CFRelease(source);
        }
      }
      atomic_fetch_sub(&pendingTiffCount, 1);
    });
  }
}

- (void)pasteboard:(NSPasteboard *)board item:(NSPasteboardItem *)item provideDataForType:(NSPasteboardType)type {
  [self prepare];
  if (!dispatch_group_wait(_ready, dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) && _bytes)
    [item setData:_bytes forType:type];
}

@end

static NSDictionary *FileRepresentation(NSString *path, NSUInteger *remaining, BOOL single, ShatterError error) {
  NSURL *url = [NSURL fileURLWithPath:path isDirectory:NO];
  struct stat info;
  if (lstat(url.fileSystemRepresentation, &info) || !S_ISREG(info.st_mode) || info.st_size <= 0)
    return ShatterFail(error, @"failed", @"The finished file is missing.");
  NSString *ext = url.pathExtension;
  NSMutableDictionary *item = [@{@"url":url.absoluteString} mutableCopy];
  if ((uint64_t)info.st_size <= *remaining) {
    NSData *bytes = ShatterReadMedia(path, 64, error);
    if (!bytes) return nil;
    if (bytes.length > *remaining) return ShatterFail(error, @"conflict", @"The finished file changed.");
    *remaining -= bytes.length;
    if ([ext isEqual:@"png"]) {
      item[NSPasteboardTypePNG] = bytes;
      CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL);
      NSDictionary *props = source ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, 0, NULL)) : nil;
      double pixels = [props[@"PixelWidth"] doubleValue] * [props[@"PixelHeight"] doubleValue];
      if (source && CGImageSourceGetCount(source) == 1 && pixels > 0 && pixels * 4 <= *remaining) {
        BOOL fitsRaw = [props[@"Depth"] unsignedIntegerValue] == 8 && pixels * 4 + 1024 * 1024 <= *remaining;
        if (single && fitsRaw && atomic_load(&pendingTiffCount) < 2) {
          item[@"tiffLimit"] = @(*remaining);
        } else {
          NSData *tiff = ClipboardTIFF(source, *remaining);
          if (tiff) item[NSPasteboardTypeTIFF] = tiff;
          *remaining -= tiff.length;
        }
      }
      if (source) CFRelease(source);
    } else if ([ext isEqual:@"gif"]) item[UTTypeGIF.identifier] = bytes;
    else if ([ext isEqual:@"mp4"]) item[UTTypeMPEG4Movie.identifier] = bytes;
  }
  return item;
}

static NSDictionary *PublishClipboard(NSDictionary *plan, NSNumber *initial, ShatterError error) {
  NSPasteboard *board = NamedBoard(plan[@"pasteboard"]);
  BOOL clear = [plan[@"clear"] boolValue];
  NSMutableArray *items = [NSMutableArray array];
  SHTiffProvider *provider = nil;
  for (NSDictionary *file in plan[@"items"]) {
    NSPasteboardItem *item = [NSPasteboardItem new];
    for (NSString *type in @[NSPasteboardTypePNG, NSPasteboardTypeTIFF, UTTypeGIF.identifier, UTTypeMPEG4Movie.identifier]) {
      if (file[type] && ![item setData:file[type] forType:type]) return ShatterFail(error, @"failed", @"Could not prepare the clipboard item.");
    }
    if (file[@"tiffLimit"]) {
      provider = [[SHTiffProvider alloc] initWithPNG:file[NSPasteboardTypePNG] limit:[file[@"tiffLimit"] unsignedIntegerValue]];
      if (initial || atomic_load(&pendingTiffCount) >= 2 || ![item setDataProvider:provider forTypes:@[NSPasteboardTypeTIFF]]) {
        [provider pasteboard:board item:item provideDataForType:NSPasteboardTypeTIFF];
        provider = nil;
      }
    }
    if ((file[@"drag"] && ![item setString:file[@"url"] forType:NSPasteboardTypeURL]) ||
        ![item setString:file[@"url"] forType:NSPasteboardTypeFileURL])
      return ShatterFail(error, @"failed", @"Could not prepare the clipboard item.");
    [items addObject:item];
  }
  if (plan[@"text"]) {
    NSPasteboardItem *item = [NSPasteboardItem new];
    if (!SetClipboardText(item, plan[@"text"])) return ShatterFail(error, @"failed", @"Could not prepare the clipboard text.");
    [items addObject:item];
  }
  NSInteger current = board.changeCount;
  if (initial && clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) >= [plan[@"deadline"] unsignedLongLongValue])
    return ShatterFail(error, @"timeout", @"The clipboard writer expired before copying.");
  if ((initial && initial.integerValue != current) || (clear && ![plan[@"change"] isEqual:@(current)]))
    return ShatterFail(error, @"conflict", @"The clipboard changed. The newer copy was kept.");
  if (plan[@"if_change"] && current != [plan[@"if_change"] integerValue]) return @{@"changed":@NO};
  NSInteger change = [board clearContents];
  if (clear) return @{@"changed":@YES, @"change":@(change)};
  NSString *marker = plan[@"prediction_marker"];
  if (marker && ![items.firstObject setString:@"1" forType:PredictionType(marker, change)])
    return ShatterFail(error, @"failed", @"Could not mark the predicted link.");
  if (![board writeObjects:items]) return ShatterFail(error, @"busy", @"The clipboard changed. Try copying again.");
  if (provider) {
    if (plan[@"if_change"]) {
      __weak SHTiffProvider *current = provider;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 250 * NSEC_PER_MSEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [current prepare];
      });
    } else [provider prepare];
    @synchronized (BoardGate()) {
      if (!promisedTiffs) promisedTiffs = [NSHashTable weakObjectsHashTable];
      [promisedTiffs addObject:items.firstObject];
    }
  }
  return @{@"changed":@YES, @"kind":plan[@"kind"], @"count":@(items.count), @"change":@(change)};
}

static const NSUInteger BoardLimit = 64 * 1024 * 1024;

uint8_t shatter_board_writer(void) {
  @autoreleasepool {
    pid_t parent = getppid();
    char resident[PROC_PIDPATHINFO_MAXSIZE], self[PROC_PIDPATHINFO_MAXSIZE];
    struct stat in, out;
    if (parent <= 1 || proc_pidpath(parent, resident, sizeof resident) <= 0 ||
        proc_pidpath(getpid(), self, sizeof self) <= 0 || strcmp(resident, self) != 0 ||
        fstat(STDIN_FILENO, &in) || fstat(STDOUT_FILENO, &out) || !S_ISFIFO(in.st_mode) || !S_ISFIFO(out.st_mode)) return 1;
    alarm(3);
    NSString *name = NSProcessInfo.processInfo.environment[@"SHATTER_WRITE_BOARD"];
    if (!name.length || (shatter_development() && [name isEqual:NSPasteboardNameGeneral])) return 1;
    NSPasteboard *board = NamedBoard(name);
    NSNumber *initial = @(board.changeCount);
    NSMutableData *bytes = [NSMutableData data];
    while (bytes.length <= BoardLimit) {
      @autoreleasepool {
        NSData *part = [NSFileHandle.fileHandleWithStandardInput readDataOfLength:65536];
        if (!part.length) break;
        [bytes appendData:part];
      }
    }
    if (bytes.length > BoardLimit) return 1;
    NSDictionary *plan = [NSPropertyListSerialization propertyListWithData:bytes options:NSPropertyListImmutable format:nil error:nil];
    if (![plan isKindOfClass:NSDictionary.class] || ![plan[@"pasteboard"] isEqual:name] ||
        ![plan[@"parent"] isEqual:@(parent)] || getppid() != parent) return 1;
    NSError *error = nil;
    NSDictionary *answer = PublishClipboard(plan, initial, &error);
    if (!answer) answer = @{@"code":error.domain ?: @"failed", @"error":error.localizedDescription ?: @"Could not copy."};
    NSData *reply = [NSJSONSerialization dataWithJSONObject:answer options:0 error:nil];
    if (!reply.length || reply.length > 4096 || ![NSFileHandle.fileHandleWithStandardOutput writeData:reply error:nil]) return 1;
    return 0;
  }
}

static NSDictionary *UnconfirmedClipboard(void) {
  return @{@"code":@"timeout", @"unconfirmed":@YES, @"error":@"The clipboard writer did not confirm the change. Check before trying again."};
}

static NSDictionary *IsolatedWrite(NSMutableDictionary *plan, ShatterError error) {
  dispatch_time_t limit = dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC);
  plan[@"deadline"] = @(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) + 1500 * NSEC_PER_MSEC);
  char exe[PROC_PIDPATHINFO_MAXSIZE];
  if (proc_pidpath(getpid(), exe, sizeof exe) <= 0) return ShatterFail(error, @"failed", @"Could not start the clipboard writer.");
  NSData *data = [NSPropertyListSerialization dataWithPropertyList:plan format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
  if (!data || data.length > BoardLimit) return ShatterFail(error, @"busy", @"The clipboard is busy. Try copying again.");
  NSTask *task = [NSTask new];
  task.executableURL = [NSURL fileURLWithPath:@(exe)];
  task.arguments = @[@"--pasteboard-writer"];
  NSString *home = NSProcessInfo.processInfo.environment[@"SHATTER_HOME"];
  task.environment = @{@"SHATTER_HOME":home ?: @"", @"BLOOD_THREADS":@"1", @"SHATTER_WRITE_BOARD":plan[@"pasteboard"]};
  NSPipe *input = NSPipe.pipe, *output = NSPipe.pipe;
  task.standardInput = input;
  task.standardOutput = output;
  task.standardError = NSFileHandle.fileHandleWithNullDevice;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  task.terminationHandler = ^(NSTask *finished) { dispatch_semaphore_signal(done); };
  if (![task launchAndReturnError:nil]) return ShatterFail(error, @"failed", @"Could not start the clipboard writer.");
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    @autoreleasepool {
      [input.fileHandleForWriting writeData:data error:nil];
      [input.fileHandleForWriting closeAndReturnError:nil];
    }
  });
  if (dispatch_semaphore_wait(done, limit)) {
    if (task.running) kill(task.processIdentifier, SIGKILL);
    [task waitUntilExit];
    return UnconfirmedClipboard();
  }
  NSData *bytes = [output.fileHandleForReading readDataOfLength:4096];
  NSDictionary *reply = bytes.length ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil] : nil;
  if (task.terminationStatus || ![reply isKindOfClass:NSDictionary.class])
    return UnconfirmedClipboard();
  if (reply[@"error"]) return ShatterFail(error, reply[@"code"], reply[@"error"]);
  return reply;
}

static NSMutableDictionary *copies;

static NSDictionary *ReuseFile(NSDictionary *input, ShatterError error) {
  NSDictionary *previous;
  @synchronized (BoardGate()) { previous = copies[BoardName(input)]; }
  NSUInteger at = [input[@"index"] unsignedIntegerValue];
  if (![previous[@"change"] isEqual:input[@"if_change"]] || at >= [previous[@"files"] count])
    return ShatterFail(error, @"conflict", @"The clipboard has changed.");
  NSString *source = previous[@"files"][at];
  NSString *path = [input[@"folder"] stringByAppendingPathComponent:source.lastPathComponent];
  if (![NSFileManager.defaultManager copyItemAtPath:source toPath:path error:nil])
    return ShatterFail(error, @"failed", @"Could not keep the other clipboard files.");
  return @{@"path":path};
}

static NSDictionary *CommitClipboard(NSMutableDictionary *plan, NSDictionary *input, ShatterError error) {
  NSDictionary *reply = nil;
  dispatch_time_t deadline = atomic_load(&slowOwner) ? DISPATCH_TIME_NOW : dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC);
  if (!TakeBoard(YES, deadline)) {
    atomic_store(&slowOwner, true);
    reply = IsolatedWrite(plan, error);
  } else {
    @try {
      reply = PublishClipboard(plan, nil, error);
    } @finally {
      atomic_store(&slowOwner, false);
      ReleaseBoard(YES);
    }
  }
  NSURL *folder = plan[@"items"] && input[@"folder"] ? [NSURL fileURLWithPath:input[@"folder"] isDirectory:YES] : nil;
  if (folder && ([reply[@"changed"] boolValue] || [reply[@"unconfirmed"] boolValue]))
    [NSData.data writeToURL:[folder URLByAppendingPathComponent:@".published"] options:NSDataWritingWithoutOverwriting error:nil];
  if ([reply[@"changed"] boolValue]) {
    @synchronized (BoardGate()) {
      if (!copies) copies = [NSMutableDictionary dictionary];
      copies[plan[@"pasteboard"]] = folder ? @{@"files":input[@"files"], @"change":reply[@"change"]} : nil;
    }
    SweepTransfers(TransferRoot(input, NO), folder, NO);
  }
  return reply;
}

static NSMutableDictionary *prepared;

static NSDictionary *PrepareFiles(NSDictionary *input, ShatterError error) {
  BOOL drag = [input[@"drag"] boolValue];
  NSUInteger remaining = drag ? 0 : BoardLimit - 256 * 1024;
  NSMutableArray *items = [NSMutableArray array];
  for (NSString *path in input[@"files"]) {
    NSDictionary *file = FileRepresentation(path, &remaining, [input[@"files"] count] == 1, error);
    if (!file) return ShatterFail(error, @"failed", [NSString stringWithFormat:@"Could not prepare item %lu.", items.count + 1]);
    [items addObject:drag ? @{@"url":file[@"url"], @"drag":@YES} : file];
  }
  if (!items.count) return ShatterFail(error, @"usage", @"Give a picture, video or text.");
  @synchronized (BoardGate()) {
    if (!prepared) prepared = [NSMutableDictionary dictionary];
    prepared[input[@"folder"]] = items;
  }
  return @{};
}

static NSArray *TakeFiles(NSString *folder) {
  @synchronized (BoardGate()) {
    NSArray *items = prepared[folder];
    [prepared removeObjectForKey:folder];
    return items;
  }
}

static NSDictionary *WriteBoard(NSDictionary *input, BOOL clear, ShatterError error) {
  static dispatch_semaphore_t writer;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ writer = dispatch_semaphore_create(1); });
  NSMutableDictionary *plan = [@{@"pasteboard":BoardName(input), @"parent":@(getpid())} mutableCopy];
  if (clear) {
    plan[@"clear"] = @YES;
    plan[@"change"] = input[@"change"];
  } else if (input[@"text"]) {
    plan[@"text"] = input[@"text"];
    plan[@"kind"] = @"text";
    if ([input[@"prediction_marker"] isKindOfClass:NSString.class]) plan[@"prediction_marker"] = input[@"prediction_marker"];
  } else {
    NSArray *items = TakeFiles(input[@"folder"]);
    if (!items) return ShatterFail(error, @"failed", @"The prepared files are missing.");
    plan[@"items"] = items;
    plan[@"kind"] = items.count > 1 ? @"files" : [[input[@"files"] firstObject] hasSuffix:@".mp4"] ? @"video" : @"image";
  }
  if (!clear && input[@"if_change"]) plan[@"if_change"] = input[@"if_change"];
  if (dispatch_semaphore_wait(writer, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)))
    return ShatterFail(error, @"busy", @"The clipboard is busy. Try copying again.");
  @try {
    return CommitClipboard(plan, input, error);
  } @finally {
    dispatch_semaphore_signal(writer);
  }
}

static NSArray *ClipboardTypes(NSArray<NSPasteboardType> *types, BOOL *truncated) {
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *type in types) {
    if (out.count == 32) break;
    if ([type lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 255) [out addObject:type];
  }
  if (out.count < types.count) *truncated = YES;
  return out;
}

static NSDictionary *ChangedBoard(ShatterError error) {
  return ShatterFail(error, @"conflict", @"The clipboard changed. Read its formats again.");
}

static NSDictionary *ClipboardTool(NSDictionary *input, BOOL clear, ShatterError error) {
  NSPasteboard *board = ShatterBoard(input);
  NSInteger change = board.changeCount;
  BOOL matched = [input[@"change"] isEqual:@(change)];
  if (clear && input[@"change"] && !matched) return ShatterFail(error, @"conflict", @"The clipboard changed. Review it before clearing.");
  NSString *type = ShatterPath(input[@"type"]) ? input[@"type"] : nil;
  if (!clear && !type && matched) return @{@"change":@(change), @"unchanged":@YES};
  NSArray *declared = board.types ?: @[];
  if (clear) return @{@"changed":@NO, @"dry":@YES, @"would_change":(declared.count ? @YES : @NO)};
  NSArray<NSPasteboardItem *> *items = board.pasteboardItems ?: @[];
  if (ShatterPrivateBoard(board, items)) {
    if (type) return ShatterFail(error, @"refused", @"This clipboard is private.");
    return @{@"change":@(change), @"private":@YES, @"items":@[], @"types":@[]};
  }
  if (change != board.changeCount) return ChangedBoard(error);
  if (type) {
    NSUInteger at = [input[@"item"] unsignedIntegerValue];
    if ((input[@"change"] && !matched) || board.changeCount != change) return ChangedBoard(error);
    if (at >= items.count || ![items[at].types containsObject:type]) return ShatterFail(error, @"not-found", @"Choose a current item and format from clipboard view.");
    NSData *data = [items[at] dataForType:type];
    if (board.changeCount != change) return ChangedBoard(error);
    if (!data) return ShatterFail(error, @"failed", @"The clipboard owner could not provide that format.");
    NSUInteger size = MIN(data.length, 4096);
    BOOL text = [[UTType typeWithIdentifier:type] conformsToType:UTTypeText];
    NSString *preview = nil;
    if (text) {
      NSUInteger floor = size > 3 && size < data.length ? size - 3 : size;
      for (; size >= floor; size--) {
        preview = [[NSString alloc] initWithBytes:data.bytes length:size encoding:NSUTF8StringEncoding];
        if (preview || size == 0) break;
      }
    }
    if (!preview) {
      size = MIN(data.length, 128);
      const uint8_t *bytes = data.bytes;
      NSMutableString *hex = [NSMutableString stringWithCapacity:size * 3];
      for (NSUInteger i = 0; i < size; i++) [hex appendFormat:i ? @" %02X" : @"%02X", bytes[i]];
      preview = hex;
      text = NO;
    }
    return @{@"change":@(change), @"item":@(at), @"type":type, @"bytes":@(data.length),
             @"encoding":text ? @"text" : @"hex", @"preview":preview, @"truncated":(size < data.length ? @YES : @NO)};
  }
  NSMutableArray *formats = [NSMutableArray array];
  NSUInteger limit = MIN(items.count, 128);
  BOOL truncated = items.count > limit;
  for (NSUInteger i = 0; i < limit; i++) {
    [formats addObject:@{@"item":@(i), @"types":ClipboardTypes(items[i].types, &truncated)}];
  }
  NSArray *shown = ClipboardTypes(declared, &truncated);
  if (change != board.changeCount) return ChangedBoard(error);
  BOOL automatic = NO;
  if (@available(macOS 15.4, *)) automatic = board.accessBehavior == NSPasteboardAccessBehaviorAlwaysAllow;
  return @{@"change":@(change), @"automatic":@(automatic), @"items":formats, @"types":shown, @"truncated":truncated ? @YES : @NO};
}

void ShatterOpenClipboard(void) {
  ShatterRegister(@"clipboard.sweep-drops", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    SweepTransfers(TransferRoot(input, YES), nil, YES);
    return @{};
  });
  ShatterRegister(@"clipboard.prepare", ^NSDictionary *(NSDictionary *input, ShatterError error) { return PrepareFiles(input, error); });
  ShatterRegister(@"clipboard.discard", ^NSDictionary *(NSDictionary *input, ShatterError error) { TakeFiles(input[@"folder"]); return @{}; });
  ShatterRegister(@"clipboard.reuse", ^NSDictionary *(NSDictionary *input, ShatterError error) { return ReuseFile(input, error); });
  ShatterRegister(@"clipboard.folder", ^NSDictionary *(NSDictionary *input, ShatterError error) { return TransferFolder(input, error); });
  ShatterRegister(@"clipboard.write", ^NSDictionary *(NSDictionary *input, ShatterError error) { return WriteBoard(input, NO, error); });
  ShatterRegister(@"clipboard.reserve", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    return @{@"pasteboard": BoardName(input), @"marker": NSUUID.UUID.UUIDString};
  });
  ShatterRegister(@"clipboard.retract", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (!input[@"marker"] && input[@"change"]) {
      @synchronized (BoardGate()) {
        if (![copies[BoardName(input)][@"change"] isEqual:input[@"change"]]) return @{@"changed":@NO};
      }
      return WriteBoard(input, YES, error);
    }
    return ShatterBoardAccess(NO, error, ^NSDictionary *(ShatterError failure) {
      return RetractPrediction(input, failure);
    });
  });
  for (NSString *name in @[@"clipboard.view", @"clipboard.clear"]) {
    BOOL clear = [name isEqual:@"clipboard.clear"];
    ShatterRegister(name, ^NSDictionary *(NSDictionary *input, ShatterError error) {
      if (clear && ![input[@"dry"] boolValue]) return WriteBoard(input, YES, error);
      return ShatterBoardAccess(YES, error, ^NSDictionary *(ShatterError failure) {
        return ClipboardTool(input, clear, failure);
      });
    });
  }
}
