#import "bridge.h"
#import <QuartzCore/QuartzCore.h>

void ShatterMuteCues(BOOL mute);

typedef NS_ENUM(NSInteger, SHPose) {
  SHRest, SHEnter, SHExit, SHPressed, SHLift, SHDragged, SHHidden, SHFreeze
};

BOOL SHReduceMotion(void);
BOOL SHSolid(void);
BOOL SHContrast(void);
void SHAnimate(NSView *view, SHPose from, SHPose to);
void SHFade(NSView *view, CGFloat from, CGFloat to);
void SHDismiss(NSPanel *panel);
void SHStopBar(NSPanel *panel);
