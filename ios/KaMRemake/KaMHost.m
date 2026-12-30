// Host services for the engine (callbacks are called on the engine thread). See KaMHost.h.
#import "KaMHost.h"
#import "KaMEngine.h"
#import "KaMGLView.h"
#import <UIKit/UIKit.h>
#include <os/log.h>
#include <os/proc.h>
#include <mach/mach.h>

static os_log_t KaMLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create("cz.kamremake", "engine"); });
    return log;
}

void kam_host_log(const char *text) {
    os_log(KaMLog(), "%{public}s", text ? text : "");
}

void KaMHostLogf(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *s = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log(KaMLog(), "host: %{public}@", s);
}

static NSString *Str(const char *s) {
    return s ? ([NSString stringWithUTF8String:s] ?: @"") : @"";
}

static UIViewController *TopViewController(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!w.isKeyWindow) continue;
            UIViewController *vc = w.rootViewController;
            while (vc.presentedViewController) vc = vc.presentedViewController;
            return vc;
        }
    }
    return nil;
}

static void cb_show_message(const char *title, const char *text) {
    NSString *t = Str(title), *m = Str(text);
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *a = [UIAlertController alertControllerWithTitle:t message:m
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [TopViewController() presentViewController:a animated:YES completion:nil];
    });
}

static void cb_clipboard_set(const char *text) {
    NSString *s = Str(text);
    dispatch_async(dispatch_get_main_queue(), ^{ UIPasteboard.generalPasteboard.string = s; });
}

static const char *cb_clipboard_get(void) {
    static char *buf;
    __block NSString *s = nil;
    // UIPasteboard belongs to the main thread; the UI never waits for the engine thread for long (pause has a timeout)
    dispatch_sync(dispatch_get_main_queue(), ^{ s = UIPasteboard.generalPasteboard.string; });
    free(buf);
    buf = strdup(s.UTF8String ?: "");
    return buf;
}

static void cb_open_url(const char *url) {
    NSURL *u = [NSURL URLWithString:Str(url)];
    if (!u) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];
    });
}

static void cb_quit(void) {
    // "Exit" in the main menu. iOS apps normally don't quit; settings are already saved by the engine
    KaMHostLogf(@"quit requested");
    dispatch_async(dispatch_get_main_queue(), ^{ exit(0); });
}

static void cb_play_video(const char *path, int volume, int stretch) {
    // Videos are not supported on iOS (yet): tell the engine the video is over, on the next frame
    KaMHostLogf(@"video skipped: %s", path ? path : "");
    [KaMGLView runOnEngine:^{ kam_video_finished(); }];
}

static void cb_stop_video(void) {
}

// Switches the engine reads and writes (KM_MacHD on iOS): NSUserDefaults, also shown in iOS Settings (Settings.bundle)
int kam_host_pref_get(const char *key) {
    return [NSUserDefaults.standardUserDefaults boolForKey:@(key)] ? 1 : 0;
}

void kam_host_pref_set(const char *key, int value) {
    [NSUserDefaults.standardUserDefaults setBool:value != 0 forKey:@(key)];
}

void KaMHostLogMemory(NSString *label) {
    task_vm_info_data_t info;
    mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    uint64_t footprint = 0;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &n) == KERN_SUCCESS)
        footprint = info.phys_footprint;
    size_t avail = os_proc_available_memory(); // 0 in the Simulator
    NSString *line = [NSString stringWithFormat:@"%@ %@: footprint %llu MB, available %zu MB, device RAM %llu MB\n",
                      [NSDate date], label, footprint >> 20, avail >> 20, NSProcessInfo.processInfo.physicalMemory >> 20];
    KaMHostLogf(@"%@", line);
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject
                     stringByAppendingPathComponent:@"Logs"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *path = [dir stringByAppendingPathComponent:@"memory.txt"];
    NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!h) { [line writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil]; return; }
    [h seekToEndOfFile];
    [h writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [h closeFile];
}

void KaMHostInstallCallbacks(void) {
    static kam_host_callbacks cb = {
        cb_show_message, cb_clipboard_set, cb_clipboard_get, cb_open_url, cb_quit, cb_play_video, cb_stop_video
    };
    kam_set_callbacks(&cb);
}
