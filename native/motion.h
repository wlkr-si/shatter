#import "bridge.h"
#import <QuartzCore/QuartzCore.h>

@class CIImage;
CGImageRef SHCreateMotionImage(CIImage *source) CF_RETURNS_RETAINED;
void ShatterMuteCues(BOOL mute);

typedef NS_ENUM(NSInteger, SHPose) {
  SHRest, SHEnter, SHExit, SHPressed, SHLift, SHDragged, SHHidden, SHFreeze
};

BOOL SHReduceMotion(void);
BOOL SHSolid(void);
BOOL SHContrast(void);
NSImage *SHIcon(NSString *name, CGFloat size, BOOL solid);
NSImage *SHSymbol(NSString *name, CGFloat points, NSColor *color);
void SHAnimate(NSView *view, SHPose from, SHPose to);
void SHFade(NSView *view, CGFloat from, CGFloat to);
void SHDismiss(NSPanel *panel);
void SHStopBar(NSPanel *panel);

@interface SHPlateButton : NSButton
@end

NSRect SHFit(NSSize image, NSRect area);
NSSize SHToastSize(NSSize image);
NSRect SHToastFrame(NSRect source, NSSize image);
NSRect SHToastPlacement(NSRect source, NSSize size);
void SHFly(NSImage *image, NSRect start, NSRect end, BOOL editing, void (^arrived)(void));
void SHInterrupt(void);
void SHBeginToast(NSImage *image, NSRect source, NSString *session);

typedef BOOL (^SHFrame)(CGContextRef context, double seconds);
typedef void (^SHSelection)(NSRect rect, NSPoint cursor, BOOL dragging);
SHSelection SHFilmSelection(CGImageRef image);
void SHDrawToast(NSImage *image, BOOL hover);
void SHDrawPin(NSImage *image, NSRect bounds);
CGImageRef SHRecordPicture(NSString *state, NSAppearance *appearance) CF_RETURNS_RETAINED;
NSDictionary *SHMovie(NSDictionary *input, NSSize size, SHFrame draw, ShatterError error);
