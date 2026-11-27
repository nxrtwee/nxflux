#import "AppDelegate.h"
#import "core/BQCore.h"
#import "core/TXZip.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    BQCoreInit();

    if (!BQGroupID().length) {
        BQLog(@"no app group; class-7 escape unavailable, class-13/12 fallbacks only");
    }

    // restore the saved .tendiex password
    NSString *pw = [[NSUserDefaults standardUserDefaults] stringForKey:@"TXZipPassword"];
    if (pw.length) TXZipSetPassword(pw);

    return YES;
}

@end
