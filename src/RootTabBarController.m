#import "RootTabBarController.h"
#import "ui/WallpapersVC.h"
#import "ui/PasscodeVC.h"
#import "ui/SettingsVC.h"

@implementation RootTabBarController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    UINavigationController *(^nav)(UIViewController *, NSString *, NSString *) =
        ^UINavigationController *(UIViewController *root, NSString *title, NSString *icon) {
            root.title = title;
            UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:root];
            n.tabBarItem = [[UITabBarItem alloc] initWithTitle:title
                                                         image:[UIImage systemImageNamed:icon]
                                                 selectedImage:[UIImage systemImageNamed:icon]];
            return n;
        };

    self.viewControllers = @[
        nav([[WallpapersVC alloc] init], NSLocalizedString(@"Wallpapers", nil), @"photo.on.rectangle.angled"),
        nav([[PasscodeVC alloc] init], NSLocalizedString(@"Passcode", nil), @"lock.keypad"),
        nav([[SettingsVC alloc] init], NSLocalizedString(@"Settings", nil), @"gearshape"),
    ];
}

@end
