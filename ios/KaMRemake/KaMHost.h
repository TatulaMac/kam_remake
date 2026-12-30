// Host services for the engine: callbacks (messages, clipboard, URL, quit, video) and logging.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Registers the host callbacks with the engine (engine thread, before kam_init)
void KaMHostInstallCallbacks(void);
// Log into os_log (subsystem "cz.kamremake", visible in Xcode and Console.app)
void KaMHostLogf(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

// Appends the app's memory use (footprint, what iOS still allows) to Documents/Logs/memory.txt
void KaMHostLogMemory(NSString *label);

NS_ASSUME_NONNULL_END
