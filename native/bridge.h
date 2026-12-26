#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSError * _Nullable __strong * _Nonnull ShatterError;
typedef NSDictionary *_Nullable (^ShatterOp)(NSDictionary *input, ShatterError error);

void ShatterRegister(NSString *name, ShatterOp op);
void ShatterRegisterMain(NSString *name, ShatterOp op);
BOOL ShatterMain(dispatch_block_t work);
BOOL ShatterCallback(dispatch_block_t work);
BOOL ShatterBoardEvent(dispatch_block_t work);
void ShatterAfter(dispatch_time_t time, dispatch_block_t work);
void ShatterEmit(NSString *event, NSDictionary *detail);
NSError *ShatterRefusal(NSString *code, NSString *message);

void ShatterOpenBench(void);
void ShatterOpenCapture(void);
NSError *_Nullable ShatterLiveRestriction(void);
NSDictionary *_Nullable ShatterFreeze(ShatterError error);
void ShatterOpenImage(void);
void ShatterOpenTools(void);
void ShatterOpenOverlay(void);
void ShatterOpenRender(void);
void ShatterOpenEffects(void);
CGContextRef _Nullable ShatterApplyEffects(CGImageRef image, NSArray *effects, ShatterError error) CF_RETURNS_RETAINED;
void ShatterOpenText(void);
void ShatterOpenPin(void);
void ShatterOpenRecord(void);
void ShatterOpenCut(void);
NSDictionary *ShatterRecordingInputs(void);
void ShatterOpenFilm(void);
void ShatterOpenStitch(void);
void ShatterOpenDesk(void);
void ShatterTrayRecording(NSString *_Nullable session, NSUInteger elapsed);
void ShatterTrayScroll(NSNumber *_Nullable session);
NSString *ShatterElapsed(NSUInteger seconds);
void ShatterOpenMotion(void);
void ShatterOpenSystem(void);
void ShatterSystemStart(NSApplication *app);
void ShatterSystemTray(NSView *_Nullable view);
void ShatterOpenNet(void);

uint64_t shatter_call(const uint8_t *op, size_t op_length, const uint8_t *json, size_t json_length);
uint64_t shatter_event(double seconds);
bool shatter_watch_wait(double seconds);
void shatter_watch_changed(void);
size_t shatter_size(uint64_t reply);
void shatter_take(uint64_t reply, uint8_t *out, size_t length);
uint8_t shatter_board_writer(void);
uint8_t shatter_codec_worker(const uint8_t *bytes, size_t length);
bool shatter_index_guard(void);
bool shatter_installed(void);
bool shatter_development(void);
uint64_t shatter_peer_path(int32_t fd, uint8_t *out, size_t capacity);
bool shatter_resident(void);
void shatter_app_run(void);
void shatter_app_stop(void);

NS_ASSUME_NONNULL_END
