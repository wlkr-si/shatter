#import "api.h"
#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSError * _Nullable __strong * _Nonnull ShatterError;
typedef NSDictionary *_Nullable (^ShatterOp)(NSDictionary *input, ShatterError error);
BOOL ShatterBeginCapturePublication(NSDictionary *source, int *lock, BOOL wait, ShatterError error);
void ShatterEndCapturePublication(int *lock);

void ShatterRegister(NSString *name, ShatterOp op);
void ShatterRegisterMain(NSString *name, ShatterOp op);
BOOL ShatterMain(dispatch_block_t work);
BOOL ShatterCallback(dispatch_block_t work);
BOOL ShatterBoardEvent(dispatch_block_t work);
void ShatterAfter(dispatch_time_t time, dispatch_block_t work);
void ShatterEmit(NSString *event, NSDictionary *detail);
NSString *ShatterQuitReason(void);
NSError *ShatterRefusal(NSString *code, NSString *message);

void ShatterOpenBench(void);
void ShatterOpenHistory(void);
void ShatterOpenCapture(void);
NSError *_Nullable ShatterLiveRestriction(void);
BOOL ShatterWindowLevel(NSInteger level);
NSDictionary *_Nullable ShatterFreeze(ShatterError error);
NSDictionary *_Nullable ShatterFreezeWindow(NSDictionary *target, ShatterError error);
void ShatterOpenImage(void);
void ShatterOpenClipboard(void);
void ShatterFinishClipboard(void);
void ShatterOpenTools(void);
void ShatterOpenOverlay(void);
void ShatterOpenRender(void);
void ShatterOpenEffects(void);
CGContextRef _Nullable ShatterApplyEffects(CGImageRef image, NSArray *effects, ShatterError error) CF_RETURNS_RETAINED;
void ShatterOpenText(void);
void ShatterOpenPin(void);
void ShatterPinMenus(NSMutableArray *items, BOOL includeHidden);
void ShatterRecordingMenu(NSMutableArray *items, BOOL includeHidden);
void ShatterPressRecording(NSDictionary *item);
void ShatterOpenRecord(void);
void ShatterOpenVideo(void);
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

NS_ASSUME_NONNULL_END
