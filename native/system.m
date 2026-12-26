#import "bridge.h"
#import <copyfile.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>

static NSView *shareAnchor;
static NSSharingServicePicker *sharePicker;
static NSMutableDictionary<NSString *, NSArray<NSURL *> *> *pickedFiles;

static NSArray<NSURL *> *PastedFiles(NSPasteboard *board) {
  return [board readObjectsForClasses:@[NSURL.class] options:@{NSPasteboardURLReadingFileURLsOnlyKey:@YES}] ?: @[];
}

static BOOL QueueFiles(NSArray<NSURL *> *urls, NSString *action) {
  if (!urls.count || urls.count > 32) return NO;
  NSString *batch = NSUUID.UUID.UUIDString;
  NSMutableArray *names = [NSMutableArray array];
  for (NSURL *url in urls) {
    if (!url.isFileURL || !url.lastPathComponent.length) return NO;
    [names addObject:url.lastPathComponent];
  }
  @synchronized (pickedFiles) {
    if (pickedFiles.count >= 32) return NO;
    pickedFiles[batch] = urls;
  }
  ShatterEmit(@"system.files", @{@"batch":batch, @"names":names, @"action":action});
  return YES;
}

@interface ShatterFileDrop : NSView <NSDraggingDestination>
@end

@implementation ShatterFileDrop
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
  return PastedFiles(sender.draggingPasteboard).count ? NSDragOperationCopy : NSDragOperationNone;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
  return QueueFiles(PastedFiles(sender.draggingPasteboard), @"import");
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

@interface ShatterSystemDelegate : NSObject <NSApplicationDelegate>
@end

@implementation ShatterSystemDelegate
- (void)application:(NSApplication *)app openURLs:(NSArray<NSURL *> *)urls {
  NSMutableArray *files = [NSMutableArray array];
  for (NSURL *url in urls) {
    if (url.isFileURL) [files addObject:url];
    else ShatterEmit(@"system.link", @{@"url":url.absoluteString ?: @""});
  }
  QueueFiles(files, @"import");
}
- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)paths {
  NSMutableArray *urls = [NSMutableArray array];
  for (NSString *path in paths) [urls addObject:[NSURL fileURLWithPath:path]];
  [app replyToOpenOrPrint:QueueFiles(urls, @"import") ? NSApplicationDelegateReplySuccess : NSApplicationDelegateReplyFailure];
}
- (void)shatterService:(NSPasteboard *)board userData:(NSString *)action error:(NSString **)error {
  if (!QueueFiles(PastedFiles(board), action ?: @"import") && error) *error = @"Choose up to 32 files in Finder.";
}
@end

void ShatterSystemStart(NSApplication *app) {
  static ShatterSystemDelegate *delegate;
  delegate = [ShatterSystemDelegate new];
  app.delegate = delegate;
  app.servicesProvider = delegate;
}

static NSDictionary *CopiedPick(NSDictionary *input, NSError **error) {
  NSString *batch = input[@"batch"];
  NSNumber *number = input[@"index"];
  NSString *out = input[@"out"];
  if (![batch isKindOfClass:NSString.class] || ![number isKindOfClass:NSNumber.class] ||
      ![out isKindOfClass:NSString.class] || !out.isAbsolutePath) {
    *error = ShatterRefusal(@"usage", @"Choose a picked file and an absolute private path.");
    return nil;
  }
  NSUInteger index = number.unsignedIntegerValue;
  NSURL *url = nil;
  @synchronized (pickedFiles) {
    NSArray *files = pickedFiles[batch];
    if (index < files.count) url = files[index];
  }
  if (!url) {
    *error = ShatterRefusal(@"not-found", @"Choose the file again in Finder.");
    return nil;
  }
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
  if (!copied) {
    *error = ShatterRefusal(@"permission", @"The selected file could not be read as a regular file.");
    return nil;
  }
  return @{};
}

void ShatterOpenSystem(void) {
  pickedFiles = [NSMutableDictionary dictionary];
  ShatterRegister(@"system.pick", ^NSDictionary *(NSDictionary *input, NSError **error) {
    return CopiedPick(input, error);
  });
  ShatterRegister(@"system.release", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *batch = input[@"batch"];
    @synchronized (pickedFiles) {
      if ([batch isKindOfClass:NSString.class]) [pickedFiles removeObjectForKey:batch];
    }
    return @{};
  });
  ShatterRegisterMain(@"system.share", ^NSDictionary *(NSDictionary *input, NSError **error) {
    NSString *path = input[@"path"];
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath) {
      *error = ShatterRefusal(@"usage", @"Choose a capture to share.");
      return nil;
    }
    NSArray *items = @[[NSURL fileURLWithPath:path]];
    BOOL front = [input[@"front"] isEqual:@YES];
    if (front && !shareAnchor.window) {
      *error = ShatterRefusal(@"not-running", @"Open Shatter with its menu bar icon to show the share sheet.");
      return nil;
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
