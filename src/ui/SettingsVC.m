#import "SettingsVC.h"
#import "../core/BQCore.h"
#import "../core/TXZip.h"
#import "../core/TXPassthm.h"
#import "../TXUI.h"

@interface SettingsVC ()
@end

@implementation SettingsVC

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = NSLocalizedString(@"Settings", nil);
}

- (void)runDiagnostics {
    TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Running diagnostics...", nil)];
    dispatch_async(BQWorkQueue(), ^{
        BQLog(@"=== diagnostics start | iOS %@", [UIDevice currentDevice].systemVersion);
        BQLog(@"app group: %@ (root %@)", BQGroupID() ?: @"(none)", BQGroupRoot() ?: @"(none)");

        NSString *pbErr = nil;
        NSString *pb = BQFindPosterBoardContainer(&pbErr);
        BQLog(@"PosterBoard container: %@", pb ?: pbErr ?: @"nil");

        if (pb.length) {
            NSString *werr = nil;
            BOOL writable = BQCheckAccess(pb, YES, &werr);
            BQLog(@"PosterBoard access: %d err=%@", writable, werr ?: @"-");
        }

        NSString *tErr = nil;
        NSArray *telephony = TXPassthmTargetDirs(&tErr);
        BQLog(@"TelephonyUI dirs reachable: %@ err=%@", [telephony componentsJoinedByString:@", "] ?: @"(none)", tErr ?: @"-");

        NSString *lErr = nil;
        NSArray *existing = TXPassthmListCacheDirs(&lErr);
        BQLog(@"TelephonyUI dirs on disk: %@ err=%@", [existing componentsJoinedByString:@", "] ?: @"(none)", lErr ?: @"-");

        BQLog(@"tendiex password set: %d", TXZipHasPassword());
        BQLog(@"=== diagnostics done");

        dispatch_async(dispatch_get_main_queue(), ^{
            [busy hide];
            NSMutableString *msg = [NSMutableString string];
            [msg appendFormat:NSLocalizedString(@"App group: %@\n", nil), BQGroupID() ?: NSLocalizedString(@"(none) — class-7 escape unavailable", nil)];
            [msg appendFormat:NSLocalizedString(@"PosterBoard: %@\n", nil), pb ?: (pbErr ?: @"nil")];
            [msg appendFormat:NSLocalizedString(@"TelephonyUI dirs: %@\n", nil), telephony.count ? [telephony componentsJoinedByString:@", "] : NSLocalizedString(@"(none)", nil)];
            [msg appendFormat:NSLocalizedString(@"TelephonyUI on disk: %@\n\nFull details in the log — use “Share log” to save it.", nil), existing.count ? [existing componentsJoinedByString:@", "] : NSLocalizedString(@"(none)", nil)];
            TXAlert(self, NSLocalizedString(@"Diagnostics", nil), msg);
        });
    });
}

- (void)setTendiexPassword {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@".tendiex password", nil)
                                                               message:NSLocalizedString(@"AES password for .tendiex archives. Leave empty if you only use plain .tendies packs.", nil)
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"password";
        tf.text = TXZipPassword() ?: @"";
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.spellCheckingType = UITextSpellCheckingTypeNo;
    }];
    [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Save", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *pw = a.textFields.firstObject.text ?: @"";
        TXZipSetPassword(pw.length ? pw : nil);
        [[NSUserDefaults standardUserDefaults] setObject:pw.length ? pw : nil forKey:@"TXZipPassword"];
        [self.tableView reloadData];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)openLog {
    NSString *path = BQLogPath();
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] ?: @"";
    // show the tail so huge logs stay usable
    if (text.length > 16000) text = [NSString stringWithFormat:@"…\n%@", [text substringFromIndex:text.length - 16000]];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"Log", nil)
                                                               message:text.length ? text : NSLocalizedString(@"(empty)", nil)
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Close", nil) style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)shareLog {
    NSString *path = BQLogPath();
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        TXAlert(self, NSLocalizedString(@"Log", nil), NSLocalizedString(@"(empty)", nil));
        return;
    }
    UIActivityViewController *avc = [[UIActivityViewController alloc]
        initWithActivityItems:@[[NSURL fileURLWithPath:path]]
               applicationActivities:nil];
    UIViewController *top = TXTopViewController() ?: self;
    if ([top isKindOfClass:[UIViewController class]]) {
        if (@available(iOS 13.0, *)) avc.modalPresentationStyle = UIModalPresentationAutomatic;
        [top presentViewController:avc animated:YES completion:nil];
    }
}

- (void)clearLog {
    [[NSFileManager defaultManager] removeItemAtPath:BQLogPath() error:nil];
    TXAlert(self, NSLocalizedString(@"Log cleared", nil), nil);
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 4 : 2;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? NSLocalizedString(@"General", nil) : NSLocalizedString(@"About", nil);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return NSLocalizedString(@"Tendiex — wallpapers (.tendies/.tendiex) and passcode themes (.passthm) for iOS 26/27, built on the kamui-escape container-level escape (MIT). Use only on devices you own.", nil);
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"s"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"s"];
    cell.textLabel.textColor = self.view.tintColor;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0:
                cell.textLabel.text = NSLocalizedString(@"Run diagnostics", nil);
                cell.detailTextLabel.text = @"";
                break;
            case 1:
                cell.textLabel.text = NSLocalizedString(@".tendiex password", nil);
                cell.detailTextLabel.text = TXZipHasPassword() ? @"••••••" : NSLocalizedString(@"not set", nil);
                break;
            case 2:
                cell.textLabel.text = NSLocalizedString(@"Open log", nil);
                cell.detailTextLabel.text = @"";
                break;
            case 3:
                cell.textLabel.text = NSLocalizedString(@"Share log", nil);
                cell.detailTextLabel.text = @"";
                break;
        }
    } else {
        switch (indexPath.row) {
            case 0:
                cell.textLabel.text = NSLocalizedString(@"Clear log", nil);
                cell.detailTextLabel.text = @"";
                break;
            case 1:
                cell.textLabel.text = NSLocalizedString(@"Version", nil);
                cell.detailTextLabel.text = @"0.1.0";
                break;
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        switch (indexPath.row) {
            case 0: [self runDiagnostics]; break;
            case 1: [self setTendiexPassword]; break;
            case 2: [self openLog]; break;
            case 3: [self shareLog]; break;
        }
    } else {
        if (indexPath.row == 0) [self clearLog];
    }
}

@end
