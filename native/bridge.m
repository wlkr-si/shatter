#import "bridge.h"
#import <mach-o/dyld.h>
#import <sys/socket.h>
#import <sys/un.h>

static NSMutableDictionary<NSString *, ShatterOp> *ops;
static NSMutableDictionary<NSNumber *, NSData *> *replies;
static NSMutableArray<NSData *> *events;
static NSCondition *gate;
static dispatch_semaphore_t watch;
static uint64_t next_reply;

static void Open(void) {
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    ops = [NSMutableDictionary dictionary];
    replies = [NSMutableDictionary dictionary];
    events = [NSMutableArray array];
    gate = [NSCondition new];
    watch = dispatch_semaphore_create(0);
    ShatterOpenBench();
    ShatterOpenCapture();
    ShatterOpenImage();
    ShatterOpenTools();
    ShatterOpenOverlay();
    ShatterOpenRender();
    ShatterOpenEffects();
    ShatterOpenText();
    ShatterOpenPin();
    ShatterOpenRecord();
    ShatterOpenCut();
    ShatterOpenFilm();
    ShatterOpenStitch();
    ShatterOpenDesk();
    ShatterOpenMotion();
    ShatterOpenSystem();
    ShatterOpenNet();
  });
}

static NSData *Encode(NSDictionary *value) {
  if (![NSJSONSerialization isValidJSONObject:value]) {
    value = @{@"code" : @"failed", @"error" : @"The answer could not be written as JSON."};
  }
  return [NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingWithoutEscapingSlashes error:nil];
}

static uint64_t Keep(NSData *data) {
  [gate lock];
  uint64_t reply = ++next_reply;
  replies[@(reply)] = data;
  [gate unlock];
  return reply;
}

void ShatterRegister(NSString *name, ShatterOp op) { ops[name] = op; }

static NSError *NativeFailure(void) {
  return ShatterRefusal(@"failed", @"The native operation could not finish.");
}

static BOOL Perform(dispatch_block_t work) {
  @try {
    work();
    return YES;
  } @catch (NSException *exception) {
    return NO;
  }
}

BOOL ShatterMain(dispatch_block_t work) {
  if (NSThread.isMainThread) return Perform(work);
  __block BOOL ok;
  dispatch_sync(dispatch_get_main_queue(), ^{ ok = Perform(work); });
  return ok;
}

BOOL ShatterCallback(dispatch_block_t work) {
  if (Perform(work)) return YES;
  ShatterEmit(@"native.failed", @{});
  return NO;
}

void ShatterAfter(dispatch_time_t time, dispatch_block_t work) {
  dispatch_after(time, dispatch_get_main_queue(), ^{ ShatterCallback(work); });
}

void ShatterRegisterMain(NSString *name, ShatterOp op) {
  ops[name] = ^NSDictionary *(NSDictionary *input, ShatterError error) {
    __block NSDictionary *answer = nil;
    __block NSError *refusal = nil;
    if (!ShatterMain(^{ answer = op(input, &refusal); })) refusal = NativeFailure();
    *error = refusal;
    return answer;
  };
}

NSError *ShatterRefusal(NSString *code, NSString *message) {
  return [NSError errorWithDomain:code code:1 userInfo:@{NSLocalizedDescriptionKey : message}];
}

void ShatterEmit(NSString *event, NSDictionary *detail) {
  NSMutableDictionary *whole = [detail mutableCopy];
  whole[@"event"] = event;
  NSData *data = Encode(whole);
  [gate lock];
  [events addObject:data];
  [gate signal];
  [gate unlock];
}

uint64_t shatter_call(const uint8_t *op, size_t op_length, const uint8_t *json, size_t json_length) {
  Open();
  @autoreleasepool {
    NSString *name = [[NSString alloc] initWithBytes:op length:op_length encoding:NSUTF8StringEncoding];
    ShatterOp run = name ? ops[name] : nil;
    if (!run) return Keep(Encode(@{@"code" : @"usage", @"error" : [NSString stringWithFormat:@"There is no native operation called %@.", name]}));
    NSData *data = json_length ? [NSData dataWithBytes:json length:json_length] : [@"{}" dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *input = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![input isKindOfClass:NSDictionary.class]) return Keep(Encode(@{@"code" : @"usage", @"error" : @"The input is not a JSON object."}));
    NSError *error = nil;
    NSDictionary *answer = nil;
    @try {
      answer = run(input, &error);
    } @catch (NSException *trouble) {
      error = NativeFailure();
      answer = nil;
    }
    if (answer) return Keep(Encode(answer));
    NSSet *known = [NSSet setWithArray:@[ @"usage", @"not-found", @"permission", @"busy", @"conflict", @"refused", @"failed", @"not-running", @"timeout" ]];
    NSString *code = error && [known containsObject:error.domain] ? error.domain : @"failed";
    return Keep(Encode(@{@"code" : code, @"error" : error.localizedDescription ?: @"It failed without saying why."}));
  }
}

uint64_t shatter_event(double seconds) {
  Open();
  @autoreleasepool {
    NSDate *until = seconds > 0 ? [NSDate dateWithTimeIntervalSinceNow:seconds] : nil;
    [gate lock];
    while (events.count == 0) {
      if (!until) [gate wait];
      else if (![gate waitUntilDate:until]) break;
    }
    NSData *data = events.firstObject;
    if (data) [events removeObjectAtIndex:0];
    [gate unlock];
    return data ? Keep(data) : 0;
  }
}

bool shatter_watch_wait(double seconds) {
  Open();
  return dispatch_semaphore_wait(watch, seconds > 0 ? dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)) : DISPATCH_TIME_FOREVER) == 0;
}

void shatter_watch_changed(void) {
  Open();
  dispatch_semaphore_signal(watch);
}

size_t shatter_size(uint64_t reply) {
  [gate lock];
  size_t size = replies[@(reply)].length;
  [gate unlock];
  return size;
}

void shatter_take(uint64_t reply, uint8_t *out, size_t length) {
  [gate lock];
  NSData *data = replies[@(reply)];
  [data getBytes:out length:MIN(length, data.length)];
  [replies removeObjectForKey:@(reply)];
  [gate unlock];
}

@interface ShatterApplication : NSApplication
@end

@implementation ShatterApplication
- (void)sendEvent:(NSEvent *)event {
  ShatterCallback(^{ [super sendEvent:event]; });
}
- (BOOL)sendAction:(SEL)action to:(id)target from:(id)sender {
  __block BOOL sent = NO;
  ShatterCallback(^{ sent = [super sendAction:action to:target from:sender]; });
  return sent;
}
- (void)reportException:(NSException *)exception {
  ShatterEmit(@"native.failed", @{});
}
@end

void shatter_app_run(void) {
  Open();
  @autoreleasepool {
    NSApplication *app = ShatterApplication.sharedApplication;
    [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
    ShatterSystemStart(app);
    [app run];
  }
}

void shatter_app_stop(void) {
  ShatterAfter(DISPATCH_TIME_NOW, ^{
    [NSApp stop:nil];
    NSEvent *nudge = [NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil subtype:0 data1:0 data2:0];
    [NSApp postEvent:nudge atStart:YES];
  });
}

bool shatter_resident(void) {
  @autoreleasepool {
    return getppid() == 1 && [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"si.wlkr.shatter"];
  }
}

bool shatter_installed(void) {
  static dispatch_once_t once;
  static bool installed;
  dispatch_once(&once, ^{
    char executable[PATH_MAX], resolved[PATH_MAX];
    uint32_t capacity = sizeof executable;
    installed = _NSGetExecutablePath(executable, &capacity) == 0 && realpath(executable, resolved) &&
      strcmp(resolved, "/Applications/Shatter.app/Contents/MacOS/Shatter") == 0;
  });
  return installed;
}

bool shatter_development(void) {
  const char *flag = getenv("SHATTER_DEV");
  return !shatter_installed() || (flag && strcmp(flag, "1") == 0);
}

uint64_t shatter_peer_path(int32_t fd, uint8_t *out, size_t capacity) {
  struct sockaddr_un address = {0};
  socklen_t length = sizeof address;
  if (getpeername(fd, (struct sockaddr *)&address, &length) != 0 || address.sun_family != AF_UNIX) return 0;
  size_t count = strnlen(address.sun_path, sizeof address.sun_path);
  if (count > capacity) return 0;
  memcpy(out, address.sun_path, count);
  return count;
}
