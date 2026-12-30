// KaM Remake for iOS: app + scene delegate (UIScene life cycle is required since iOS 27).
#import <UIKit/UIKit.h>
#import "KaMViewController.h"
#import "KaMHost.h"

@interface KaMAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation KaMAppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    KaMHostLogf(@"app start");
    return YES;
}
- (UISceneConfiguration *)application:(UIApplication *)app
    configurationForConnectingSceneSession:(UISceneSession *)session
                                   options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *c = [[UISceneConfiguration alloc] initWithName:@"Default" sessionRole:session.role];
    c.delegateClass = NSClassFromString(@"KaMSceneDelegate");
    return c;
}
@end

@interface KaMSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation KaMSceneDelegate {
    KaMViewController *_vc;
}
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UIWindowScene *ws = (UIWindowScene *)scene;
    _vc = [[KaMViewController alloc] init];
    self.window = [[UIWindow alloc] initWithWindowScene:ws];
    self.window.rootViewController = _vc;
    [self.window makeKeyAndVisible];
}
- (void)sceneWillResignActive:(UIScene *)scene { [_vc scenePaused]; }
- (void)sceneDidBecomeActive:(UIScene *)scene { [_vc sceneResumed]; }
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([KaMAppDelegate class]));
    }
}
