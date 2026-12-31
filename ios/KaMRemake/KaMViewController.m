// Root view controller. See KaMViewController.h.
#import "KaMViewController.h"
#import "KaMGLView.h"
#import "KaMHost.h"

static NSString *const kUIScaleKey = @"ui_scale";
// Same keys as the engine (KM_MacHD, kam_host_pref_get) and Settings.bundle
static NSString *const kHDTexturesKey = @"hd_textures";
static NSString *const kHDFontsKey = @"hd_fonts";
static NSString *const kHDPendingKey = @"hd_start_pending";

@interface KaMViewController () <KaMGLViewDelegate>
@end

@implementation KaMViewController {
    KaMGLView *_glView;
    UILabel *_overlay;
    BOOL _hdSwitchedOff;
    NSString *_dataDir;
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures { return UIRectEdgeAll; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }

// Documents is shared with Finder (iPhone -> Files) and the Files app: the user copies the game data there
static NSString *DocumentsDir(void) {
    return NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
}

static BOOL HasGameData(NSString *dir) {
    // Same check as the Android port; data/sprites vs data/Sprites casing differs between game versions
    return [NSFileManager.defaultManager fileExistsAtPath:[dir stringByAppendingPathComponent:@"data/defines/houses.dat"]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _dataDir = DocumentsDir();
    KaMHostLogf(@"data folder: %@", _dataDir);

    // iOS may hide an empty app folder in the Files app: put a note there until the game data is copied
    NSString *note = [_dataDir stringByAppendingPathComponent:@"Copy game data here.txt"];
    if (HasGameData(_dataDir)) {
        [NSFileManager.defaultManager removeItemAtPath:note error:nil];
    } else {
        [@"Copy the KaM Remake game folders here (next to this file, not inside another folder):\n"
          "data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials\n\n"
          "Sem nakopíruj složky hry KaM Remake (vedle tohoto souboru, ne do další složky):\n"
          "data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials\n"
            writeToFile:note atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }

    if (!HasGameData(_dataDir)) {
        [self showMissingData];
        return;
    }

    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    float scale = [d objectForKey:kUIScaleKey] ? [d floatForKey:kUIScaleKey] : 1.0f;
    if (scale < 0.5f || scale > 2.0f) scale = 1.0f;
    BOOL hd = [self checkHDStart];
    _glView = [[KaMGLView alloc] initWithFrame:self.view.bounds dataDir:_dataDir uiScale:scale];
    _glView.fullResolution = hd;
    _glView.delegate = self;
    [self.view addSubview:_glView];

    _overlay = [self labelWithText:@"Knights and Merchants\nloading…" size:22];
    _overlay.textColor = [UIColor colorWithRed:230/255.0 green:210/255.0 blue:160/255.0 alpha:1];
    _overlay.textAlignment = NSTextAlignmentCenter;
    _overlay.backgroundColor = UIColor.blackColor;
    _overlay.frame = self.view.bounds;
    _overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_overlay];

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardChanged:)
                                               name:UIKeyboardWillChangeFrameNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardHidden:)
                                               name:UIKeyboardWillHideNotification object:nil];
}

// The game's sidebar is on the left: keep it clear of the Dynamic Island / camera housing (left safe area).
// The other edges stay full screen (an island on the right only covers a bit of the map).
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    CGFloat left = self.view.safeAreaInsets.left;
    // bounds + center, not frame: the view may be translated up above the soft keyboard (transform)
    _glView.bounds = CGRectMake(0, 0, b.size.width - left, b.size.height);
    _glView.center = CGPointMake(left + (b.size.width - left) / 2, b.size.height / 2);
}

- (void)viewSafeAreaInsetsDidChange {
    [super viewSafeAreaInsetsDidChange];
    [self.view setNeedsLayout];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_glView start];
}

- (UILabel *)labelWithText:(NSString *)text size:(CGFloat)size {
    UILabel *l = [[UILabel alloc] init];
    l.text = text;
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:size];
    l.textColor = UIColor.whiteColor;
    return l;
}

- (void)showMissingData {
    UILabel *l = [self labelWithText:[NSString stringWithFormat:
        @"Game data not found.\n\n"
        @"Copy the KaM Remake game folders (data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials) "
        @"into this app's folder (the folders themselves, not the folder they are in):\n"
        @"• Mac: Finder → your iPhone / iPad → Files → KaM Remake\n"
        @"• Windows: Apple Devices or iTunes → your iPhone / iPad → File Sharing → KaM Remake\n"
        @"• iPhone / iPad: Files app → On My iPhone / iPad → KaM Remake\n\n"
        @"Then close the app and start it again.\n\n%@",
#if TARGET_OS_SIMULATOR
        _dataDir // The Mac path to copy to; on a device the path says nothing to the user
#else
        @""
#endif
        ] size:16];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:l];
    UILayoutGuide *g = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [l.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:32],
        [l.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-32],
        [l.centerYAnchor constraintEqualToAnchor:g.centerYAnchor],
    ]];
}

#pragma mark - Life cycle (from the scene delegate)

// The display stays on while the game is in front (touch input alone does not reset the idle timer often enough,
// e.g. while watching a battle); the system idle timer works again in the background.
// Upscaled textures need much memory. When the last start with them did not get through (iOS killed the app),
// they are switched off, so the game starts again without copying anything (switch: game options or
// iOS Settings -> KaM Remake). Returns whether they are on for this start.
- (BOOL)checkHDStart {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    BOOL hd = [d boolForKey:kHDTexturesKey] || [d boolForKey:kHDFontsKey];
    if (hd && [d boolForKey:kHDPendingKey]) {
        KaMHostLogf(@"last start with upscaled textures did not finish: switching them off");
        [d setBool:NO forKey:kHDTexturesKey];
        [d setBool:NO forKey:kHDFontsKey];
        hd = NO;
        _hdSwitchedOff = YES;
    }
    [d setBool:hd forKey:kHDPendingKey];
    return hd;
}

- (void)hdStartSucceeded {
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:kHDPendingKey];
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    KaMHostLogMemory(@"iOS memory warning");
}

- (void)scenePaused {
    [self hdStartSucceeded]; // Leaving the app is not a crash
    UIApplication.sharedApplication.idleTimerDisabled = NO;
    [_glView pause];
}

- (void)sceneResumed {
    UIApplication.sharedApplication.idleTimerDisabled = YES;
    [_glView resume];
}

#pragma mark - KaMGLViewDelegate

- (void)glViewEngineStarted:(KaMGLView *)view {
    // Resources (also the upscaled ones) are loaded within a minute
    [self performSelector:@selector(hdStartSucceeded) withObject:nil afterDelay:60];
    if (_hdSwitchedOff) {
        BOOL cz = [NSLocale.preferredLanguages.firstObject hasPrefix:@"cs"];
        UIAlertController *a = [UIAlertController
            alertControllerWithTitle:@"KaM Remake"
                             message:cz ? @"Hra se minule s vylepšenou (HD) grafikou nespustila, nejspíš jí nestačila paměť. "
                                          "HD grafika je proto vypnutá. Zapnout jde v nastavení hry nebo v Nastavení iPhonu → KaM Remake."
                                        : @"The last start with upscaled (HD) graphics did not finish, probably not enough memory. "
                                          "HD graphics are off now. Switch them on in the game options or in iOS Settings → KaM Remake."
                      preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
    }
    [UIView animateWithDuration:0.3 animations:^{ self->_overlay.alpha = 0; }
                     completion:^(BOOL f) { [self->_overlay removeFromSuperview]; self->_overlay = nil; }];
}

- (void)glViewEngineFailed:(KaMGLView *)view {
    _overlay.text = [NSString stringWithFormat:@"Failed to start the game.\nSee the Logs folder in\n%@", _dataDir];
}

// Three finger tap: interface scale (as in the Android port)
- (void)glViewThreeFingerTap:(KaMGLView *)view {
    if (self.presentedViewController) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Interface scale"
                                                               message:[NSString stringWithFormat:@"Current: %.0f %%", view.uiScale * 100]
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *n in @[@0.75, @0.85, @1.0, @1.15, @1.3, @1.5]) {
        float s = n.floatValue;
        NSString *title = [NSString stringWithFormat:@"%.0f %%%@", s * 100, fabsf(s - view.uiScale) < 0.01f ? @"  ✓" : @""];
        [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            view.uiScale = s;
            [NSUserDefaults.standardUserDefaults setFloat:s forKey:kUIScaleKey];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = view;
    a.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds), 1, 1);
    a.popoverPresentationController.permittedArrowDirections = 0;
    [self presentViewController:a animated:YES completion:nil];
}

#pragma mark - Soft keyboard

- (void)keyboardChanged:(NSNotification *)n {
    CGRect r = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    r = [self.view convertRect:r fromCoordinateSpace:self.view.window.screen.coordinateSpace];
    CGFloat h = MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(r));
    [_glView setKeyboardHeight:h];
}

- (void)keyboardHidden:(NSNotification *)n {
    [_glView setKeyboardHeight:0];
}

@end
