#import "support.h"
#import <copyfile.h>
#import <sys/stat.h>
#import <sys/mount.h>
#import <fcntl.h>
#import <unistd.h>
#import <libproc.h>
#import <signal.h>
#import <stdatomic.h>

static NSView *shareAnchor;
static NSSharingServicePicker *sharePicker;
static NSMutableDictionary<NSString *, NSArray *> *pickedFiles;
static NSLock *systemState;
static NSMutableDictionary<NSString *, NSNumber *> *fileSizes;
static NSMutableDictionary<NSString *, NSNumber *> *workflowUses;
static uint64_t sizeGeneration, librarySize, captureSize, trashSize;
static BOOL sizeReady;
static NSString *newestCapture;

static void UpdateSize(NSString *key, NSNumber *value) {
  uint64_t before = fileSizes[key].unsignedLongLongValue;
  uint64_t after = value.unsignedLongLongValue;
  librarySize = librarySize - before + after;
  if ([key hasPrefix:@"captures/"]) captureSize = captureSize - before + after;
  if ([key hasPrefix:@"trash/"]) trashSize = trashSize - before + after;
  if (after) fileSizes[key] = value;
  else [fileSizes removeObjectForKey:key];
  if (![key hasPrefix:@"captures/"]) return;
  if (after && (!newestCapture || [key compare:newestCapture] == NSOrderedDescending)) newestCapture = key;
  if (!after && [key isEqual:newestCapture]) {
    newestCapture = nil;
    for (NSString *candidate in fileSizes) {
      if ([candidate hasPrefix:@"captures/"] && (!newestCapture || [candidate compare:newestCapture] == NSOrderedDescending)) {
        newestCapture = candidate;
      }
    }
  }
}


static NSArray<NSURL *> *PastedFiles(NSPasteboard *board) {
  return [board readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}] ?: @[];
}

static BOOL QueueFiles(NSArray<NSURL *> *urls, NSString *action) {
  if (!urls.count || urls.count > 32) return NO;
  NSString *batch = NSUUID.UUID.UUIDString;
  NSMutableArray *names = [NSMutableArray array];
  NSMutableArray *paths = [NSMutableArray array];
  for (NSURL *url in urls) {
    if (!url.isFileURL || !url.lastPathComponent.length) return NO;
    [names addObject:url.lastPathComponent];
    [paths addObject:url.path];
  }
  @synchronized (pickedFiles) {
    if (pickedFiles.count >= 32) return NO;
    pickedFiles[batch] = urls;
  }
  ShatterEmit(@"system.files", @{@"batch":batch, @"names":names, @"paths":paths, @"action":action});
  return YES;
}

static BOOL QueueServiceImage(NSPasteboard *board, NSString *action) {
  NSData *data = [board dataForType:NSPasteboardTypePNG];
  NSString *name = @"Service Picture.png";
  if (!data) {
    data = [board dataForType:NSPasteboardTypeTIFF];
    name = @"Service Picture.tiff";
  }
  if (!data.length || data.length > 64 * 1024 * 1024) return NO;
  NSString *batch = NSUUID.UUID.UUIDString;
  @synchronized (pickedFiles) {
    if (pickedFiles.count >= 8) return NO;
    pickedFiles[batch] = @[data];
  }
  ShatterEmit(@"system.files", @{@"batch":batch, @"names":@[name], @"action":action});
  return YES;
}

@interface ShatterFileDrop : NSView <NSDraggingDestination>
@end

@implementation ShatterFileDrop
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
  __block BOOL files = NO;
  ShatterBoardEvent(^{ files = [sender.draggingPasteboard.types containsObject:NSPasteboardTypeFileURL]; });
  return files ? NSDragOperationCopy : NSDragOperationNone;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
  __block BOOL queued = NO;
  ShatterBoardEvent(^{ queued = QueueFiles(PastedFiles(sender.draggingPasteboard), @"import"); });
  return queued;
}
- (void)mouseDown:(NSEvent *)event { [self.superview mouseDown:event]; }
- (void)rightMouseDown:(NSEvent *)event { [self.superview rightMouseDown:event]; }
@end

void ShatterSystemTray(NSView *view) {
  shareAnchor = view;
  if (!view) return;
  ShatterFileDrop *drop = [[ShatterFileDrop alloc] initWithFrame:view.bounds];
  drop.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  [drop registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
  [view addSubview:drop];
}

static void ExitOnSignal(void) {
  signal(SIGTERM, SIG_DFL);
  raise(SIGTERM);
}

static _Atomic uint64_t pendingQuit;
static uint64_t nextQuit;
static NSString *quitReason;

NSString *ShatterQuitReason(void) { return quitReason ?: @""; }

static void QuitOnMain(dispatch_block_t work) {
  CFRunLoopRef loop = CFRunLoopGetMain();
  CFRunLoopPerformBlock(loop, (__bridge CFArrayRef)@[NSModalPanelRunLoopMode, NSDefaultRunLoopMode], ^{
    ShatterCallback(work);
  });
  CFRunLoopWakeUp(loop);
}

static BOOL RequestShutdown(BOOL fromSignal) {
  uint64_t token = fromSignal ? 0 : ++nextQuit;
  if (!fromSignal) {
    quitReason = nil;
    atomic_store(&pendingQuit, token);
  }
  if (!ShatterCallback(^{ ShatterEmit(@"saved.shutdown", @{@"signal":@(fromSignal),@"token":@(token)}); })) {
    if (!fromSignal) atomic_store(&pendingQuit, 0);
    return NO;
  }
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    if (fromSignal) ExitOnSignal();
    uint64_t expected = token;
    if (token && atomic_compare_exchange_strong(&pendingQuit, &expected, 0)) QuitOnMain(^{
      quitReason = @"Shatter is still working. Try quitting again.";
      [NSApp replyToApplicationShouldTerminate:NO];
    });
  });
  return YES;
}

@interface ShatterSystemDelegate : NSObject <NSApplicationDelegate>
@end

@implementation ShatterSystemDelegate
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
  ShatterCallback(^{ ShatterEmit(@"system.reopen", @{@"front": @YES}); });
  return YES;
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
  return RequestShutdown(NO) ? NSTerminateLater : NSTerminateCancel;
}
- (void)application:(NSApplication *)app openURLs:(NSArray<NSURL *> *)urls {
  ShatterCallback(^{
    NSMutableArray *files = [NSMutableArray array];
    for (NSURL *url in urls) {
      if (url.isFileURL) [files addObject:url];
      else ShatterEmit(@"system.link", @{@"url":url.absoluteString ?: @""});
    }
    QueueFiles(files, @"open");
  });
}
- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)paths {
  __block BOOL queued = NO;
  ShatterCallback(^{
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *path in paths) [urls addObject:[NSURL fileURLWithPath:path]];
    queued = QueueFiles(urls, @"open");
  });
  [app replyToOpenOrPrint:queued ? NSApplicationDelegateReplySuccess : NSApplicationDelegateReplyFailure];
}
- (void)shatterService:(NSPasteboard *)board userData:(NSString *)action error:(NSString **)error {
  NSString *chosen = action ?: @"import";
  __block BOOL queued = NO;
  ShatterBoardEvent(^{ queued = QueueFiles(PastedFiles(board), chosen) || QueueServiceImage(board, chosen); });
  if (!queued && error) *error = @"Choose a picture or up to 32 files.";
}
@end

void ShatterSystemStart(NSApplication *app) {
  static ShatterSystemDelegate *delegate;
  delegate = [ShatterSystemDelegate new];
  app.delegate = delegate;
  app.servicesProvider = delegate;
  static dispatch_source_t termination;
  signal(SIGTERM, SIG_IGN);
  termination = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
  dispatch_source_set_event_handler(termination, ^{
    if (!RequestShutdown(YES)) ExitOnSignal();
  });
  dispatch_resume(termination);
}

static ShatterOp const CopiedPick = ^NSDictionary *(NSDictionary *input, ShatterError error) {
  NSString *batch = input[@"batch"];
  NSNumber *number = input[@"index"];
  NSString *out = input[@"out"];
  if (![batch isKindOfClass:NSString.class] || ![number isKindOfClass:NSNumber.class] ||
      ![out isKindOfClass:NSString.class] || !out.isAbsolutePath) {
    return ShatterFail(error, @"usage", @"Choose a picked file and an absolute private path.");
  }
  NSUInteger index = number.unsignedIntegerValue;
  id picked = nil;
  @synchronized (pickedFiles) {
    NSArray *files = pickedFiles[batch];
    if (index < files.count) picked = files[index];
  }
  if (!picked) return ShatterFail(error, @"not-found", @"Choose the file again in Finder.");
  if ([picked isKindOfClass:NSData.class]) {
    if ([picked writeToFile:out options:NSDataWritingWithoutOverwriting error:nil]) return @{};
    return ShatterFail(error, @"failed", @"The selected picture could not be staged.");
  }
  NSURL *url = picked;
  BOOL scoped = [url startAccessingSecurityScopedResource];
  int source = open(url.fileSystemRepresentation, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC);
  int target = -1;
  struct stat info;
  BOOL copied = NO;
  if (source >= 0 && fstat(source, &info) == 0 && S_ISREG(info.st_mode)) {
    target = open(out.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (target >= 0) {
      copied = fcopyfile(source, target, NULL, COPYFILE_DATA) == 0;
      if (close(target) != 0) copied = NO;
      if (!copied) unlink(out.fileSystemRepresentation);
    }
  }
  if (source >= 0) close(source);
  if (scoped) [url stopAccessingSecurityScopedResource];
  if (!copied) return ShatterFail(error, @"permission", @"The selected file could not be read as a regular file.");
  return @{};
};

void ShatterOpenSystem(void) {
  pickedFiles = [NSMutableDictionary dictionary];
  systemState = [NSLock new];
  fileSizes = [NSMutableDictionary dictionary];
  workflowUses = [NSMutableDictionary dictionary];
  ShatterRegister(@"system.space", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    struct statfs stat;
    if (![path isKindOfClass:NSString.class] || statfs(path.fileSystemRepresentation, &stat) != 0) {
      return ShatterFail(error, @"failed", @"Shatter could not measure free disk space.");
    }
    return @{@"bytes":@((uint64_t)stat.f_bavail * stat.f_bsize)};
  });
  ShatterRegister(@"system.sizes", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    [systemState lock];
    NSMutableDictionary *reply = [@{
      @"bytes":@(librarySize), @"captures":@(captureSize), @"trash":@(trashSize),
      @"generation":@(sizeGeneration), @"ready":@(sizeReady),
      @"newest":newestCapture ? [newestCapture substringFromIndex:9] : @""
    } mutableCopy];
    if ([input[@"detail"] isEqual:@YES]) reply[@"sizes"] = [fileSizes copy];
    [systemState unlock];
    return reply;
  });
  ShatterRegister(@"system.size-update", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSDictionary *sizes = input[@"sizes"];
    NSNumber *generation = input[@"generation"];
    [systemState lock];
    BOOL apply = !generation || generation.unsignedLongLongValue == sizeGeneration;
    if (apply && [sizes isKindOfClass:NSDictionary.class]) {
      if (generation) {
        [fileSizes removeAllObjects];
        librarySize = captureSize = trashSize = 0;
        newestCapture = nil;
        sizeReady = YES;
      }
      for (NSString *key in sizes) UpdateSize(key, sizes[key]);
      sizeGeneration++;
    }
    [systemState unlock];
    return @{@"changed":@(apply)};
  });
  ShatterRegister(@"system.workflow-uses", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *key = [input[@"id"] isKindOfClass:NSString.class] ? input[@"id"] : @"";
    int delta = [input[@"delta"] intValue];
    [systemState lock];
    if (key.length && delta == 1) workflowUses[key] = @(workflowUses[key].unsignedIntegerValue + 1);
    if (key.length && delta == -1) {
      NSUInteger count = workflowUses[key].unsignedIntegerValue;
      if (count > 1) workflowUses[key] = @(count - 1);
      else [workflowUses removeObjectForKey:key];
    }
    NSArray *keys = [workflowUses.allKeys copy];
    [systemState unlock];
    return @{@"ids":keys};
  });
  ShatterRegister(@"system.trash", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    NSURL *result = nil;
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath ||
        ![NSFileManager.defaultManager trashItemAtURL:[NSURL fileURLWithPath:path] resultingItemURL:&result error:nil]) {
      return ShatterFail(error, @"failed", @"macOS could not move a Shatter item to Trash.");
    }
    return @{@"path":result.path ?: path};
  });
  ShatterRegister(@"system.stop", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSNumber *number = input[@"pid"];
    if (![number isKindOfClass:NSNumber.class] || number.longLongValue <= 1 || number.longLongValue > INT_MAX) {
      return ShatterFail(error, @"usage", @"Shatter could not identify its running app.");
    }
    pid_t pid = number.intValue;
    char selfPath[PROC_PIDPATHINFO_MAXSIZE];
    char otherPath[PROC_PIDPATHINFO_MAXSIZE];
    if (proc_pidpath(pid, otherPath, sizeof(otherPath)) <= 0 ||
        proc_pidpath(getpid(), selfPath, sizeof(selfPath)) <= 0 || strcmp(selfPath, otherPath) != 0) {
      return ShatterFail(error, @"conflict", @"A different application owns this Shatter home.");
    }
    if (kill(pid, SIGTERM) != 0) return ShatterFail(error, @"failed", @"Shatter could not stop its running app.");
    return @{@"changed":@YES};
  });
  ShatterRegister(@"saved.terminate", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    if (![input[@"reason"] length]) ShatterFinishClipboard();
    if ([input[@"signal"] boolValue]) ExitOnSignal();
    uint64_t token = [input[@"token"] unsignedLongLongValue];
    if (!token || !atomic_compare_exchange_strong(&pendingQuit, &token, 0)) return @{@"accepted":@NO};
    NSString *reason = input[@"reason"];
    QuitOnMain(^{
      quitReason = reason;
      [NSApp replyToApplicationShouldTerminate:reason.length == 0];
    });
    return @{@"accepted":reason.length == 0 ? @YES : @NO};
  });
  ShatterRegister(@"system.pick", CopiedPick);
  ShatterRegister(@"system.release", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *batch = input[@"batch"];
    @synchronized (pickedFiles) {
      if ([batch isKindOfClass:NSString.class]) [pickedFiles removeObjectForKey:batch];
    }
    return @{};
  });
  ShatterRegisterMain(@"system.share", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *path = input[@"path"];
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath) {
      return ShatterFail(error, @"usage", @"Choose a capture to share.");
    }
    NSArray *items = @[[NSURL fileURLWithPath:path]];
    BOOL front = [input[@"front"] isEqual:@YES];
    if (front && !shareAnchor.window) {
      return ShatterFail(error, @"not-running", @"Open Shatter with its menu bar icon to show the share sheet.");
    }
    NSMutableArray *services = [NSMutableArray array];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (NSSharingService *service in [NSSharingService sharingServicesForItems:items]) [services addObject:service.title];
#pragma clang diagnostic pop
    if (front) {
      sharePicker = [[NSSharingServicePicker alloc] initWithItems:items];
      [sharePicker showRelativeToRect:shareAnchor.bounds ofView:shareAnchor preferredEdge:NSRectEdgeMinY];
    }
    return @{@"services":services, @"open":@(front), @"changed":@(front)};
  });
}
