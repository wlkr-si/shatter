#import "bridge.h"
#import <CoreServices/CoreServices.h>
#import <sys/mount.h>
#import <sys/stat.h>

static dispatch_queue_t delivery;
static FSEventStreamRef stream;
static NSString *identity;
static NSMutableSet<NSString *> *paths;
static BOOL lost;

static void Changed(ConstFSEventStreamRef source, void *context, size_t count, void *names,
                    const FSEventStreamEventFlags flags[], const FSEventStreamEventId ids[]) {
  @autoreleasepool {
    if (!ShatterCallback(^{
      NSArray *batch = (__bridge NSArray *)names;
      for (size_t i = 0; i < count && !lost; i++) {
        if (flags[i] & (kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped |
                        kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagEventIdsWrapped |
                        kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagMount |
                        kFSEventStreamEventFlagUnmount) || paths.count >= 4096) {
          lost = YES;
        } else {
          [paths addObject:batch[i]];
        }
      }
    })) lost = YES;
  }
}

static void CloseStream(void) {
  if (!stream) return;
  FSEventStreamStop(stream);
  FSEventStreamInvalidate(stream);
  FSEventStreamRelease(stream);
  stream = NULL;
  dispatch_sync(delivery, ^{
    paths = nil;
    lost = NO;
  });
}

static BOOL OpenStream(NSString *folder, NSString *key) {
  struct statfs fs;
  if (statfs(folder.fileSystemRepresentation, &fs) || !(fs.f_flags & MNT_LOCAL)) return NO;
  struct stat info;
  if (lstat(folder.fileSystemRepresentation, &info) || !S_ISDIR(info.st_mode)) return NO;
  CFUUIDRef uuid = FSEventsCopyUUIDForDevice(info.st_dev);
  if (!uuid) return NO;
  CFRelease(uuid);
  FSEventStreamCreateFlags flags = kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagFileEvents |
    kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagWatchRoot;
  stream = FSEventStreamCreate(NULL, Changed, NULL, (__bridge CFArrayRef)@[folder],
                               kFSEventStreamEventIdSinceNow, 0, flags);
  if (!stream) return NO;
  paths = [NSMutableSet set];
  FSEventStreamSetDispatchQueue(stream, delivery);
  if (!FSEventStreamStart(stream)) {
    FSEventStreamInvalidate(stream);
    FSEventStreamRelease(stream);
    stream = NULL;
    return NO;
  }
  identity = key;
  return YES;
}

static NSDictionary *Changes(NSString *folder, NSString *key) {
  if (![identity isEqual:key]) CloseStream();
  if (!stream) {
    if (OpenStream(folder, key)) FSEventStreamFlushSync(stream);
    return @{};
  }
  FSEventStreamFlushSync(stream);
  __block NSArray *batch = nil;
  dispatch_sync(delivery, ^{
    if (!lost) batch = paths.allObjects;
    [paths removeAllObjects];
  });
  if (batch) return @{@"paths": batch};
  CloseStream();
  return @{};
}

void ShatterOpenHistory(void) {
  dispatch_semaphore_t gate = dispatch_semaphore_create(1);
  ShatterRegister(@"history.changes", ^NSDictionary *(NSDictionary *input, ShatterError error) {
    NSString *folder = input[@"folder"], *key = input[@"identity"];
    if (![folder isKindOfClass:NSString.class] || ![key isKindOfClass:NSString.class]) return @{};
    if (dispatch_semaphore_wait(gate, DISPATCH_TIME_NOW)) return @{};
    if (!delivery) delivery = dispatch_queue_create("si.wlkr.shatter.history", DISPATCH_QUEUE_SERIAL);
    __block NSDictionary *batch = nil;
    dispatch_group_t flush = dispatch_group_create();
    dispatch_group_async(flush, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      @autoreleasepool {
        ShatterCallback(^{ batch = Changes(folder, key); });
      }
    });
    if (dispatch_group_wait(flush, dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_MSEC))) {
      dispatch_group_notify(flush, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        CloseStream();
        dispatch_semaphore_signal(gate);
      });
      return @{};
    }
    dispatch_semaphore_signal(gate);
    return batch ?: @{};
  });
}
