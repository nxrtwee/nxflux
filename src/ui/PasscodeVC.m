#import "PasscodeVC.h"
#import "../core/BQCore.h"
#import "../core/TXPassthm.h"
#import "../TXUI.h"

@interface PasscodeVC ()
@property (nonatomic, strong) NSArray<NSString *> *files;
@property (nonatomic, copy) NSString *lastStatus;
@end

@implementation PasscodeVC

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = NSLocalizedString(@"Passcode", nil);
    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadFiles) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:NSLocalizedString(@"Edit", nil)
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(toggleEdit)];
    [self reloadFiles];
}

- (void)toggleEdit {
    BOOL editing = !self.tableView.editing;
    [self.tableView setEditing:editing animated:YES];
    self.navigationItem.rightBarButtonItem.title = editing ? NSLocalizedString(@"Done", nil) : NSLocalizedString(@"Edit", nil);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFiles];
}

- (NSString *)themesDir {
    NSString *dir = [BQDocuments() stringByAppendingPathComponent:@"passcode"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (void)reloadFiles {
    NSArray *all = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[self themesDir] error:nil] ?: @[];
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *name in all) {
        if ([name.lowercaseString hasSuffix:@".passthm"]) {
            [a addObject:[[self themesDir] stringByAppendingPathComponent:name]];
        }
    }
    [a sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    self.files = a;
    [self.tableView reloadData];
    [self.refreshControl endRefreshing];
}

- (void)importFiles {
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc]
        initWithDocumentTypes:@[@"public.data"]
                       inMode:UIDocumentPickerModeImport];
    p.delegate = self;
    p.allowsMultipleSelection = YES;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [self themesDir];
    for (NSURL *u in urls) {
        BOOL access = [u startAccessingSecurityScopedResource];
        NSString *name = u.lastPathComponent.length ? u.lastPathComponent : @"theme.passthm";
        NSString *dest = [dir stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:dest]) {
            dest = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@", NSUUID.UUID.UUIDString, name]];
        }
        [fm copyItemAtURL:u toURL:[NSURL fileURLWithPath:dest] error:nil];
        if (access) [u stopAccessingSecurityScopedResource];
    }
    [self reloadFiles];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

- (void)applyFile:(NSString *)path {
    TXConfirm(self,
              NSLocalizedString(@"Apply passcode theme?", nil),
              NSLocalizedString(@"Custom keycap images will be written into the TelephonyUI caches. The stock images are backed up and can be restored with Revert. A respring is required.", nil),
              ^{
        TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Applying theme...", nil)];
        dispatch_async(BQWorkQueue(), ^{
            NSString *err = nil;
            int c = 0;
            BOOL ok = TXApplyPassthm([NSURL fileURLWithPath:path], &c, &err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [busy hide];
                if (!ok) {
                    self.lastStatus = err;
                    TXAlert(self, NSLocalizedString(@"Apply failed", nil), err ?: @"unknown error");
                    [self.tableView reloadData];
                    return;
                }
                self.lastStatus = [NSString stringWithFormat:NSLocalizedString(@"%@ keycap file(s) written. Respring to see the new keypad.", nil), @(c)];
                UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"Theme applied", nil)
                                                                           message:self.lastStatus
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"OK", nil) style:UIAlertActionStyleCancel handler:nil]];
                [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Respring", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { BQRespring(); }]];
                [self presentViewController:a animated:YES completion:nil];
                [self.tableView reloadData];
            });
        });
    });
}

- (void)revertTheme {
    TXConfirm(self, NSLocalizedString(@"Revert passcode theme?", nil), NSLocalizedString(@"Restore the stock keycap images from the backup made on first apply.", nil), ^{
        TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Reverting...", nil)];
        dispatch_async(BQWorkQueue(), ^{
            NSString *err = nil;
            BOOL ok = TXRevertPassthm(&err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [busy hide];
                if (!ok) { TXAlert(self, NSLocalizedString(@"Revert failed", nil), err ?: @"unknown error"); return; }
                UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"Theme reverted", nil)
                                                                           message:NSLocalizedString(@"Stock keycaps restored. Respring to apply.", nil)
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"OK", nil) style:UIAlertActionStyleCancel handler:nil]];
                [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Respring", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { BQRespring(); }]];
                [self presentViewController:a animated:YES completion:nil];
            });
        });
    });
}

- (void)respring {
    TXConfirm(self, NSLocalizedString(@"Respring?", nil), NSLocalizedString(@"Restart SpringBoard to apply passcode changes.", nil), ^{ BQRespring(); });
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 4;
    return self.files.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return NSLocalizedString(@"Actions", nil);
    return self.files.count ? NSLocalizedString(@"Imported themes", nil) : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return NSLocalizedString(@"Applies .passthm keycap themes to the TelephonyUI caches for every locale. The first apply creates a revert backup in the app Documents.", nil);
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"action"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"action"];
        NSArray *titles = @[NSLocalizedString(@"Import .passthm", nil),
                            NSLocalizedString(@"Apply theme", nil),
                            NSLocalizedString(@"Revert to stock", nil),
                            NSLocalizedString(@"Respring", nil)];
        cell.textLabel.text = titles[indexPath.row];
        cell.textLabel.textColor = self.view.tintColor;
        if (indexPath.row == 2) {
            cell.textLabel.textColor = TXPassthmBackupExists() ? [UIColor systemOrangeColor] : [UIColor tertiaryLabelColor];
        }
        cell.textLabel.textAlignment = NSTextAlignmentLeft;
        cell.accessoryType = UITableViewCellAccessoryNone;
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"file"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"file"];
    NSString *path = self.files[indexPath.row];
    cell.textLabel.text = path.lastPathComponent;
    NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
    unsigned long long size = [attrs[NSFileSize] unsignedLongLongValue];
    cell.detailTextLabel.text = [NSByteCountFormatter stringFromByteCount:(long long)size countStyle:NSByteCountFormatterCountStyleFile];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.section == 1) {
        [[NSFileManager defaultManager] removeItemAtPath:self.files[indexPath.row] error:nil];
        [self reloadFiles];
    }
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point API_AVAILABLE(ios(13.0)) {
    if (indexPath.section != 1) return nil;
    NSString *path = self.files[indexPath.row];
    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    [actions addObject:[UIAction actionWithTitle:NSLocalizedString(@"Apply", nil) image:[UIImage systemImageNamed:@"lock.keypad"] identifier:nil handler:^(__kindof UIAction *a) {
        [self applyFile:path];
    }]];
    UIAction *del = [UIAction actionWithTitle:NSLocalizedString(@"Delete", nil) image:[UIImage systemImageNamed:@"trash"]
                                        identifier:nil handler:^(__kindof UIAction *a) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        [self reloadFiles];
    }];
    del.attributes = UIMenuElementAttributesDestructive;
    [actions addObject:del];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        return [UIMenu menuWithTitle:@"" children:actions];
    }];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 0) return;
    switch (indexPath.row) {
        case 0: [self importFiles]; break;
        case 1:
            if (self.files.count) [self applyFile:self.files.firstObject];
            else TXAlert(self, NSLocalizedString(@"No themes", nil), NSLocalizedString(@"Import a .passthm file first.", nil));
            break;
        case 2:
            if (TXPassthmBackupExists()) [self revertTheme];
            else TXAlert(self, NSLocalizedString(@"No backup", nil), NSLocalizedString(@"Nothing to revert yet.", nil));
            break;
        case 3: [self respring]; break;
    }
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != 1) return nil;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                     title:NSLocalizedString(@"Delete", nil)
                                                                   handler:^(UIContextualAction *action, UIView *v, void (^done)(BOOL)) {
        NSString *path = self.files[indexPath.row];
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        [self reloadFiles];
        done(YES);
    }];
    UIContextualAction *apply = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                       title:NSLocalizedString(@"Apply", nil)
                                                                     handler:^(UIContextualAction *action, UIView *v, void (^done)(BOOL)) {
        [self applyFile:self.files[indexPath.row]];
        done(YES);
    }];
    apply.backgroundColor = self.view.tintColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[del, apply]];
}

@end
