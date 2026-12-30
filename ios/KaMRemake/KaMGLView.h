// Full screen OpenGL ES view the game renders into, with the engine's own thread.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class KaMGLView;

@protocol KaMGLViewDelegate <NSObject>
- (void)glViewEngineStarted:(KaMGLView *)view;
- (void)glViewEngineFailed:(KaMGLView *)view;
- (void)glViewThreeFingerTap:(KaMGLView *)view;
@end

// The engine (Free Pascal) and gl4es run on one dedicated thread with a big stack (the desktop game uses 8 MB,
// some algorithms recurse deeply; Android uses 128 MB). All kam_* calls happen on that thread: UIKit input and
// life cycle events are queued to it. The drawable is the game's "virtual" screen size (UI designed for
// 1024x720), scaled to the display by Core Animation, like the Android port's fixed surface size.
@interface KaMGLView : UIView <UIKeyInput>

@property (nonatomic, weak, nullable) id<KaMGLViewDelegate> delegate;
@property (nonatomic) float uiScale; // 0.5 .. 2.0, user preference (three finger tap)

// Render with all pixels of the display (set before the view is shown; for upscaled textures)
@property (nonatomic) BOOL fullResolution;
- (instancetype)initWithFrame:(CGRect)frame dataDir:(NSString *)dataDir uiScale:(float)uiScale;
- (void)start;
- (void)pause;  // waits until the engine thread stopped drawing (no GL work in background)
- (void)resume;
- (void)setKeyboardHeight:(CGFloat)height;
// Runs the block on the engine thread (from any thread), before the next frame
+ (void)runOnEngine:(dispatch_block_t)block;

@end

NS_ASSUME_NONNULL_END
