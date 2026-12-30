// Full screen OpenGL ES view + engine thread. See KaMGLView.h.
#import "KaMGLView.h"
#import "KaMEngine.h"
#import "KaMHost.h"
#import "KaMPathCase.h"
#import <QuartzCore/QuartzCore.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/EAGLDrawable.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#include <dlfcn.h>
#include <stdatomic.h>
#include <unistd.h>
#include "gl4es/gl4esinit.h"

// Game UI is designed for 1024x720; in game (map + sidebar) the screen may be smaller (sidebar scrolls).
// Message/chat panels start at the sidebar edge: 224 + 600 px. Same values as the Android port (KaMView.java).
static const int BASE_WIDTH = 1024, BASE_HEIGHT = 720;
static const int MIN_GAME_WIDTH = 830, MIN_GAME_HEIGHT = 400;
static const NSUInteger ENGINE_STACK_SIZE = 128u << 20;

// The host's own GL calls go to OpenGLES.framework directly: libgl4es.a defines the same gl* names
typedef struct {
    void (*GenFramebuffers)(GLsizei, GLuint *);
    void (*BindFramebuffer)(GLenum, GLuint);
    void (*GenRenderbuffers)(GLsizei, GLuint *);
    void (*BindRenderbuffer)(GLenum, GLuint);
    void (*RenderbufferStorage)(GLenum, GLenum, GLsizei, GLsizei);
    void (*FramebufferRenderbuffer)(GLenum, GLenum, GLenum, GLuint);
    void (*GetRenderbufferParameteriv)(GLenum, GLenum, GLint *);
    GLenum (*CheckFramebufferStatus)(GLenum);
    void (*Finish)(void);
} KaMGLES;

static void *gGLESLib;
static KaMGLES gles;
static int gMainFBWidth, gMainFBHeight;
static __weak KaMGLView *gEngineView;

static void *GLESProc(const char *name) { return dlsym(gGLESLib, name); }
static void MainFBSize(int *w, int *h) { *w = gMainFBWidth; *h = gMainFBHeight; }

static void LoadGLES(void) {
    gGLESLib = dlopen("/System/Library/Frameworks/OpenGLES.framework/OpenGLES", RTLD_LAZY);
    gles.GenFramebuffers = GLESProc("glGenFramebuffers");
    gles.BindFramebuffer = GLESProc("glBindFramebuffer");
    gles.GenRenderbuffers = GLESProc("glGenRenderbuffers");
    gles.BindRenderbuffer = GLESProc("glBindRenderbuffer");
    gles.RenderbufferStorage = GLESProc("glRenderbufferStorage");
    gles.FramebufferRenderbuffer = GLESProc("glFramebufferRenderbuffer");
    gles.GetRenderbufferParameteriv = GLESProc("glGetRenderbufferParameteriv");
    gles.CheckFramebufferStatus = GLESProc("glCheckFramebufferStatus");
    gles.Finish = GLESProc("glFinish");
}

@implementation KaMGLView {
    NSString *_dataDir;
    NSThread *_thread;
    EAGLContext *_context;
    CADisplayLink *_link;
    GLuint _fbo, _colorRB, _depthRB;
    int _fbW, _fbH;                 // engine thread: drawable pixels
    int _engW, _engH;               // engine thread: game resolution (= drawable / pixel scale)
    _Atomic(double) _pixelScale;    // main -> engine thread: drawable pixels per game pixel
    atomic_bool _needsStorage;      // main -> engine thread
    NSMutableArray<dispatch_block_t> *_events;
    BOOL _paused, _engineStarted, _engineFailed, _exiting;
    atomic_int _inGame;
    CFTimeInterval _memLogTime;     // When to log the memory use after the start (-1 = done)
    CFTimeInterval _nextGameMemLog; // Memory use every 2 minutes in a game
    CFTimeInterval _lastTextCheck;
    BOOL _textInputShown;
    // main thread
    NSMutableArray<UITouch *> *_touches;
    NSTimeInterval _firstTouchTime; // When the first finger of the current gesture went down
    CGFloat _touchScale;
    CGFloat _keyboardHeight;
    int _textInputBottom;
    BOOL _wantsKeyboard;
}

+ (Class)layerClass { return [CAEAGLLayer class]; }

- (instancetype)initWithFrame:(CGRect)frame dataDir:(NSString *)dataDir uiScale:(float)uiScale {
    if ((self = [super initWithFrame:frame])) {
        _dataDir = [dataDir copy];
        _uiScale = uiScale;
        _events = [NSMutableArray array];
        _touches = [NSMutableArray array];
        _touchScale = 1;
        _pixelScale = 1;
        _textInputBottom = -1;
        self.multipleTouchEnabled = YES;
        self.backgroundColor = UIColor.blackColor;
        CAEAGLLayer *layer = (CAEAGLLayer *)self.layer;
        layer.opaque = YES;
        layer.drawableProperties = @{ kEAGLDrawablePropertyRetainedBacking: @NO,
                                      kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8 };
        layer.magnificationFilter = kCAFilterLinear;
        gEngineView = self;
    }
    return self;
}

#pragma mark - Engine thread

- (void)start {
    if (_thread) return;
    _thread = [[NSThread alloc] initWithTarget:self selector:@selector(threadMain) object:nil];
    _thread.stackSize = ENGINE_STACK_SIZE;
    _thread.name = @"KaMEngine";
    _thread.qualityOfService = NSQualityOfServiceUserInteractive;
    [_thread start];
}

+ (void)runOnEngine:(dispatch_block_t)block {
    [gEngineView enqueue:block];
}

- (void)enqueue:(dispatch_block_t)block {
    @synchronized (_events) { [_events addObject:[block copy]]; }
    if (_thread)
        [self performSelector:@selector(drainEvents) onThread:_thread withObject:nil waitUntilDone:NO];
}

- (void)drainEvents {
    for (;;) {
        dispatch_block_t b = nil;
        @synchronized (_events) {
            if (_events.count == 0) return;
            b = _events.firstObject;
            [_events removeObjectAtIndex:0];
        }
        [EAGLContext setCurrentContext:_context];
        b();
    }
}

- (void)threadMain {
    _context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    [EAGLContext setCurrentContext:_context];
    LoadGLES();
    gles.GenFramebuffers(1, &_fbo);
    gles.GenRenderbuffers(1, &_colorRB);
    gles.GenRenderbuffers(1, &_depthRB);

    // gl4es: desktop GL on GLES2, entry points of the real driver from OpenGLES.framework
    set_getprocaddress(GLESProc);
    set_getmainfbsize(MainFBSize);
    initialize_gl4es();

    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [_link addToRunLoop:NSRunLoop.currentRunLoop forMode:NSDefaultRunLoopMode];
    while (!_exiting) {
        @autoreleasepool {
            [self drainEvents];
            [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.25]];
        }
    }
}

- (void)updateStorage {
    GLint w = 0, h = 0;
    gles.BindRenderbuffer(GL_RENDERBUFFER, _colorRB);
    if (![_context renderbufferStorage:GL_RENDERBUFFER fromDrawable:(CAEAGLLayer *)self.layer]) {
        kam_host_log("renderbufferStorage:fromDrawable: failed");
        return;
    }
    gles.GetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_WIDTH, &w);
    gles.GetRenderbufferParameteriv(GL_RENDERBUFFER, GL_RENDERBUFFER_HEIGHT, &h);
    gles.BindRenderbuffer(GL_RENDERBUFFER, _depthRB);
    gles.RenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8_OES, w, h);
    gles.BindFramebuffer(GL_FRAMEBUFFER, _fbo);
    gles.FramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, _colorRB);
    gles.FramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, _depthRB);
    gles.FramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, _depthRB);
    GLenum status = gles.CheckFramebufferStatus(GL_FRAMEBUFFER);
    if (status != GL_FRAMEBUFFER_COMPLETE)
        KaMHostLogf(@"framebuffer incomplete: 0x%x", status);
    _fbW = w;
    _fbH = h;
    double ps = atomic_load(&_pixelScale);
    _engW = (int)lround(w / ps);
    _engH = (int)lround(h / ps);
    kam_set_pixel_scale((float)w / _engW);
    gMainFBWidth = w;
    gMainFBHeight = h;
    // The window is our FBO: gl4es maps framebuffer 0 to it
    gl4es_setMainFBO(_fbo);
    void (*gl4esBindFramebuffer)(GLenum, GLuint) = gl4es_GetProcAddress("glBindFramebuffer");
    if (gl4esBindFramebuffer) gl4esBindFramebuffer(GL_FRAMEBUFFER, 0);
    KaMHostLogf(@"drawable %dx%d, game %dx%d", w, h, _engW, _engH);
    if (_engineStarted)
        kam_resize(_engW, _engH);
}

- (void)startEngine {
    _engineStarted = YES;
    // Game data comes from Windows: names may differ in case from what the engine opens (see KaMPathCase.c)
    KaMPathCaseSetRoot(_dataDir.fileSystemRepresentation);
    chdir(_dataDir.fileSystemRepresentation); // settings are written to the current folder (see kam_init)
    KaMHostInstallCallbacks();
    NSString *dir = [_dataDir hasSuffix:@"/"] ? _dataDir : [_dataDir stringByAppendingString:@"/"];
    KaMHostLogf(@"kam_init %@ %dx%d", dir, _engW, _engH);
    if (!kam_init(dir.fileSystemRepresentation, _engW, _engH)) {
        _engineFailed = YES;
        _link.paused = YES;
        dispatch_async(dispatch_get_main_queue(), ^{ [self.delegate glViewEngineFailed:self]; });
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{ [self.delegate glViewEngineStarted:self]; });
}

- (void)tick:(CADisplayLink *)link {
    [self drainEvents];
    if (_paused || _engineFailed) return;
    [EAGLContext setCurrentContext:_context];
    if (atomic_exchange(&_needsStorage, false))
        [self updateStorage];
    if (_fbW <= 0) return;
    if (!_engineStarted) {
        [self startEngine];
        if (_engineFailed) return;
    }

    kam_frame();
    gl4es_pre_swap();
    gles.BindRenderbuffer(GL_RENDERBUFFER, _colorRB);
    [_context presentRenderbuffer:GL_RENDERBUFFER];
    gl4es_post_swap();

    // Memory use for the HD texture budget: once the resources are loaded, and in every game
    CFTimeInterval t = CACurrentMediaTime();
    if (_memLogTime == 0) _memLogTime = t + 20;
    else if (_memLogTime > 0 && t > _memLogTime) { _memLogTime = -1; KaMHostLogMemory(@"menu (resources loaded)"); }
    if (atomic_load(&_inGame) && t > _nextGameMemLog) {
        if (_nextGameMemLog > 0) KaMHostLogMemory(@"in game");
        _nextGameMemLog = t + 120;
    }
    int ig = kam_in_game();
    if (ig != atomic_load(&_inGame)) {
        atomic_store(&_inGame, ig);
        if (ig) { KaMHostLogMemory(@"game started"); _nextGameMemLog = t + 120; }
        dispatch_async(dispatch_get_main_queue(), ^{ [self setNeedsLayout]; });
    }
    // Soft keyboard: only when the user tapped a text field, hide it when no field has focus (as on Android)
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _lastTextCheck > 0.2) {
        _lastTextCheck = now;
        BOOL active = kam_text_input_active() != 0;
        BOOL show = NO, hide = NO;
        if (kam_text_field_tapped() && active) { _textInputShown = YES; show = YES; }
        else if (!active && _textInputShown) { _textInputShown = NO; hide = YES; }
        int bottom = active ? kam_text_input_bottom() : -1;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (show) { self->_wantsKeyboard = YES; [self becomeFirstResponder]; }
            if (hide) { self->_wantsKeyboard = NO; [self resignFirstResponder]; }
            if (bottom != self->_textInputBottom) { self->_textInputBottom = bottom; [self updateKeyboardShift]; }
        });
    }
}

- (void)pause {
    if (!_thread) return;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [self enqueue:^{
        if (self->_engineStarted && !self->_engineFailed && !self->_paused) kam_pause();
        self->_paused = YES;
        self->_link.paused = YES;
        if (gles.Finish) gles.Finish();
        dispatch_semaphore_signal(done);
    }];
    // The engine thread may be busy (loading); don't block the UI forever
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC));
}

- (void)resume {
    [self enqueue:^{
        if (!self->_paused) return;
        self->_paused = NO;
        self->_link.paused = NO;
        if (self->_engineStarted && !self->_engineFailed) kam_resume();
    }];
}

#pragma mark - Layout: virtual game resolution

- (void)setUiScale:(float)uiScale {
    _uiScale = uiScale;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize b = self.bounds.size;
    if (b.width <= 0 || b.height <= 0) return;
    CGFloat ds = self.traitCollection.displayScale > 0 ? self.traitCollection.displayScale : 2;
    CGFloat w = b.width * ds, h = b.height * ds;
    BOOL inGame = atomic_load(&_inGame) != 0;
    CGFloat scale = MAX(MIN(h / BASE_HEIGHT, w / BASE_WIDTH) * _uiScale, 0.25);
    CGFloat vw = MAX(inGame ? MIN_GAME_WIDTH : BASE_WIDTH, round(w / scale));
    CGFloat vh = MAX(inGame ? MIN_GAME_HEIGHT : BASE_HEIGHT, round(h / scale));
    CGFloat aspect = w / h;
    if (vw / vh < aspect) vw = round(vh * aspect); else vh = round(vw / aspect);
    vw = (int)vw & ~1;
    CGFloat csf = vw / b.width; // game pixels per point
    _touchScale = csf;
    // Upscaled textures / smoothed font: render with all display pixels, the game keeps its resolution
    // (gRenderPixelScale in the engine, like Retina on macOS)
    CGFloat px = csf;
    if (_fullResolution && ds > csf) px = ds;
    atomic_store(&_pixelScale, (double)(px / csf));
    if (fabs(self.contentScaleFactor - px) > 0.0001 || fabs(self.layer.contentsScale - px) > 0.0001) {
        self.contentScaleFactor = px;
        self.layer.contentsScale = px;
    }
    atomic_store(&_needsStorage, true);
}

#pragma mark - Touch input -> engine (gestures are recognized by the engine, KM_AndroidExports)

- (void)sendTouch:(int)action {
    NSUInteger n = _touches.count;
    if (n == 0) return;
    CGPoint p0 = [_touches[0] locationInView:self];
    CGPoint p1 = n > 1 ? [_touches[1] locationInView:self] : p0;
    float s = _touchScale;
    float x0 = p0.x * s, y0 = p0.y * s, x1 = p1.x * s, y1 = p1.y * s;
    int count = (int)n;
    [self enqueue:^{
        if (self->_engineStarted && !self->_engineFailed) kam_touch(action, count, x0, y0, x1, y1);
    }];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) {
        if ([_touches containsObject:t]) continue;
        [_touches addObject:t];
        if (_touches.count == 1) _firstTouchTime = t.timestamp;
        if (_touches.count == 3) {
            // Only three fingers put down together open the interface scale menu, not a finger that
            // touches the screen by accident during a pinch
            if (t.timestamp - _firstTouchTime < 0.25) [self.delegate glViewThreeFingerTap:self];
            continue;
        }
        [self sendTouch:_touches.count == 1 ? KAM_TOUCH_DOWN : KAM_TOUCH_POINTER_DOWN];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self sendTouch:KAM_TOUCH_MOVE];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) {
        NSUInteger i = [_touches indexOfObject:t];
        if (i == NSNotFound) continue;
        if (_touches.count == 1) {
            [self sendTouch:KAM_TOUCH_UP];
        } else {
            // Android ACTION_POINTER_UP: the lifting pointer is still counted; keep it as pointer 0 or 1
            [self sendTouch:KAM_TOUCH_POINTER_UP];
        }
        [_touches removeObjectAtIndex:i];
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_touches.count > 0) [self sendTouch:KAM_TOUCH_CANCEL];
    [_touches removeAllObjects];
}

#pragma mark - Soft keyboard (UIKeyInput) and hardware keys

- (BOOL)canBecomeFirstResponder { return _wantsKeyboard; }
- (BOOL)hasText { return YES; }
- (UITextAutocorrectionType)autocorrectionType { return UITextAutocorrectionTypeNo; }
- (UITextAutocapitalizationType)autocapitalizationType { return UITextAutocapitalizationTypeNone; }
- (UITextSpellCheckingType)spellCheckingType { return UITextSpellCheckingTypeNo; }
- (UITextSmartQuotesType)smartQuotesType { return UITextSmartQuotesTypeNo; }
- (UITextSmartDashesType)smartDashesType { return UITextSmartDashesTypeNo; }
- (UIReturnKeyType)returnKeyType { return UIReturnKeyDone; }
- (UIKeyboardAppearance)keyboardAppearance { return UIKeyboardAppearanceDark; }

- (void)pressVirtualKey:(int)vk {
    [self enqueue:^{
        if (!self->_engineStarted) return;
        kam_key(KAM_KEY_DOWN, vk, 0);
        kam_char(vk);
        kam_key(KAM_KEY_UP, vk, 0);
    }];
}

- (void)insertText:(NSString *)text {
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length) options:NSStringEnumerationByComposedCharacterSequences
                          usingBlock:^(NSString *s, NSRange r, NSRange er, BOOL *stop) {
        if ([s isEqualToString:@"\n"] || [s isEqualToString:@"\r"]) {
            // Return/Done: Enter for the game, and the soft keyboard goes away (iOS convention)
            [self pressVirtualKey:13];
            self->_wantsKeyboard = NO;
            [self resignFirstResponder];
            return;
        }
        NSData *d = [s dataUsingEncoding:NSUTF32LittleEndianStringEncoding];
        const uint32_t *cp = d.bytes;
        for (NSUInteger i = 0; i < d.length / 4; i++) {
            int c = (int)cp[i];
            [self enqueue:^{ if (self->_engineStarted) kam_char(c); }];
        }
    }];
}

- (void)deleteBackward { [self pressVirtualKey:8]; }

static int VirtualKeyFromHID(UIKeyboardHIDUsage u) {
    if (u >= UIKeyboardHIDUsageKeyboardA && u <= UIKeyboardHIDUsageKeyboardZ) return 'A' + (int)(u - UIKeyboardHIDUsageKeyboardA);
    if (u >= UIKeyboardHIDUsageKeyboard1 && u <= UIKeyboardHIDUsageKeyboard9) return '1' + (int)(u - UIKeyboardHIDUsageKeyboard1);
    if (u == UIKeyboardHIDUsageKeyboard0) return '0';
    if (u >= UIKeyboardHIDUsageKeyboardF1 && u <= UIKeyboardHIDUsageKeyboardF12) return 112 + (int)(u - UIKeyboardHIDUsageKeyboardF1);
    if (u >= UIKeyboardHIDUsageKeypad1 && u <= UIKeyboardHIDUsageKeypad9) return 97 + (int)(u - UIKeyboardHIDUsageKeypad1);
    switch (u) {
        case UIKeyboardHIDUsageKeypad0: return 96;
        case UIKeyboardHIDUsageKeyboardDeleteOrBackspace: return 8;
        case UIKeyboardHIDUsageKeyboardTab: return 9;
        case UIKeyboardHIDUsageKeyboardReturnOrEnter: case UIKeyboardHIDUsageKeypadEnter: return 13;
        case UIKeyboardHIDUsageKeyboardLeftShift: case UIKeyboardHIDUsageKeyboardRightShift: return 16;
        case UIKeyboardHIDUsageKeyboardLeftControl: case UIKeyboardHIDUsageKeyboardRightControl: return 17;
        case UIKeyboardHIDUsageKeyboardLeftAlt: case UIKeyboardHIDUsageKeyboardRightAlt: return 18;
        case UIKeyboardHIDUsageKeyboardPause: return 19;
        case UIKeyboardHIDUsageKeyboardCapsLock: return 20;
        case UIKeyboardHIDUsageKeyboardEscape: return 27;
        case UIKeyboardHIDUsageKeyboardSpacebar: return 32;
        case UIKeyboardHIDUsageKeyboardPageUp: return 33;
        case UIKeyboardHIDUsageKeyboardPageDown: return 34;
        case UIKeyboardHIDUsageKeyboardEnd: return 35;
        case UIKeyboardHIDUsageKeyboardHome: return 36;
        case UIKeyboardHIDUsageKeyboardLeftArrow: return 37;
        case UIKeyboardHIDUsageKeyboardUpArrow: return 38;
        case UIKeyboardHIDUsageKeyboardRightArrow: return 39;
        case UIKeyboardHIDUsageKeyboardDownArrow: return 40;
        case UIKeyboardHIDUsageKeyboardInsert: return 45;
        case UIKeyboardHIDUsageKeyboardDeleteForward: return 46;
        case UIKeyboardHIDUsageKeypadAsterisk: return 106;
        case UIKeyboardHIDUsageKeypadPlus: return 107;
        case UIKeyboardHIDUsageKeypadHyphen: return 109;
        case UIKeyboardHIDUsageKeypadPeriod: return 110;
        case UIKeyboardHIDUsageKeypadSlash: return 111;
        case UIKeyboardHIDUsageKeyboardSemicolon: return 186;
        case UIKeyboardHIDUsageKeyboardEqualSign: return 187;
        case UIKeyboardHIDUsageKeyboardComma: return 188;
        case UIKeyboardHIDUsageKeyboardHyphen: return 189;
        case UIKeyboardHIDUsageKeyboardPeriod: return 190;
        case UIKeyboardHIDUsageKeyboardSlash: return 191;
        case UIKeyboardHIDUsageKeyboardGraveAccentAndTilde: return 192;
        case UIKeyboardHIDUsageKeyboardOpenBracket: return 219;
        case UIKeyboardHIDUsageKeyboardBackslash: return 220;
        case UIKeyboardHIDUsageKeyboardCloseBracket: return 221;
        case UIKeyboardHIDUsageKeyboardQuote: return 222;
        default: return 0;
    }
}

// Hardware keyboard: virtual keys for hotkeys and editing. While the soft keyboard is up (this view is the
// first responder) typed characters, Backspace and Return come through UIKeyInput instead.
- (BOOL)handlePresses:(NSSet<UIPress *> *)presses down:(BOOL)down {
    BOOL handled = NO;
    for (UIPress *p in presses) {
        UIKey *key = p.key;
        if (!key) continue;
        int vk = VirtualKeyFromHID(key.keyCode);
        if (vk == 0) continue;
        if (self.isFirstResponder && (vk == 8 || vk == 13 ||
            (key.characters.length > 0 && [key.characters characterAtIndex:0] >= 32))) continue;
        int shift = 0;
        if (key.modifierFlags & UIKeyModifierShift) shift |= 1;
        if (key.modifierFlags & UIKeyModifierControl) shift |= 2;
        if (key.modifierFlags & UIKeyModifierAlternate) shift |= 4;
        int action = down ? KAM_KEY_DOWN : KAM_KEY_UP;
        NSString *chars = down && !self.isFirstResponder ? key.characters : nil;
        [self enqueue:^{
            if (!self->_engineStarted) return;
            kam_key(action, vk, shift);
            // Without the soft keyboard, characters (e.g. chat) come with the key press, as on Android
            if (chars.length == 1 && [chars characterAtIndex:0] >= 32) kam_char([chars characterAtIndex:0]);
        }];
        handled = YES;
    }
    return handled;
}

- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    if (![self handlePresses:presses down:YES]) [super pressesBegan:presses withEvent:event];
}

- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    if (![self handlePresses:presses down:NO]) [super pressesEnded:presses withEvent:event];
}

#pragma mark - Keep the focused text field above the soft keyboard

- (void)setKeyboardHeight:(CGFloat)height {
    _keyboardHeight = height;
    [self updateKeyboardShift];
}

- (void)updateKeyboardShift {
    CGFloat shift = 0;
    if (_keyboardHeight > 0 && _textInputBottom >= 0 && _touchScale > 0) {
        CGFloat fieldBottom = _textInputBottom / _touchScale + 16;
        CGFloat visible = self.bounds.size.height - _keyboardHeight;
        shift = MAX(0, fieldBottom - visible);
    }
    [UIView animateWithDuration:0.25 animations:^{ self.transform = CGAffineTransformMakeTranslation(0, -shift); }];
}

@end
