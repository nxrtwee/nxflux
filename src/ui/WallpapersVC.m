#import "WallpapersVC.h"
#import "../core/BQCore.h"
#import "../core/TXZip.h"
#import "../core/TXConvert.h"
#import "../TXUI.h"

@interface WallpapersVC ()
@property (nonatomic, strong) NSArray<NSString *> *files;
@end

@implementation WallpapersVC

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = NSLocalizedString(@"Wallpapers", nil);
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(reloadFiles) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:NSLocalizedString(@"Edit", nil)
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(toggleEdit)];
    [self reloadFiles];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadFiles];
}

- (void)toggleEdit {
    BOOL editing = !self.tableView.editing;
    [self.tableView setEditing:editing animated:YES];
    self.navigationItem.rightBarButtonItem.title = editing ? NSLocalizedString(@"Done", nil) : NSLocalizedString(@"Edit", nil);
}

- (NSString *)wallpapersDir {
    NSString *dir = [BQDocuments() stringByAppendingPathComponent:@"wallpapers"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (void)reloadFiles {
    NSArray *all = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[self wallpapersDir] error:nil] ?: @[];
    NSMutableArray *a = [NSMutableArray array];
    for (NSString *name in all) {
        NSString *l = name.lowercaseString;
        if ([l hasSuffix:@".tendies"] || [l hasSuffix:@".tendiex"] || [l hasSuffix:@".zip"]) {
            [a addObject:[[self wallpapersDir] stringByAppendingPathComponent:name]];
        }
    }
    [a sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    self.files = a;
    [self.tableView reloadData];
    [self.refreshControl endRefreshing];
}

#pragma mark - actions

- (void)applyFiles:(NSArray<NSString *> *)paths {
    TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Applying wallpapers...", nil)];
    NSArray *snapshot = [paths copy];
    dispatch_async(BQWorkQueue(), ^{
        int total = 0;
        NSMutableArray<NSString *> *errors = [NSMutableArray array];
        BOOL needsPassword = NO;
        for (NSString *path in snapshot) {
            NSString *err = nil;
            int c = 0;
            if (BQApplyTendies([NSURL fileURLWithPath:path], &c, &err)) {
                total += c;
            } else {
                [errors addObject:[NSString stringWithFormat:@"%@: %@", path.lastPathComponent, err ?: @"failed"]];
                if ([path.lowercaseString hasSuffix:@".tendiex"] && !TXZipHasPassword()) needsPassword = YES;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [busy hide];
            if (needsPassword) {
                [self promptForPasswordAndRetry:^{ [self applyFiles:snapshot]; }];
                return;
            }
            NSString *title = total > 0 ? NSLocalizedString(@"Wallpapers applied", nil) : NSLocalizedString(@"Apply failed", nil);
            NSMutableString *msg = [NSMutableString string];
            [msg appendFormat:NSLocalizedString(@"%d descriptor(s) written.\n\n1. Tap Open PosterBoard once so it discovers the new descriptors.\n2. Open the App Switcher and swipe PosterBoard away to close it.\n3. Return here and tap Respring.\n4. After respring, touch and hold the Lock Screen, tap +, and choose the wallpaper. PosterBoard itself is not the wallpaper picker.", nil), total];
            if (errors.count) {
                [msg appendString:@"\n\nErrors:\n"];
                [msg appendString:[errors componentsJoinedByString:@"\n"]];
            }
            UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                                                                       message:msg
                                                                preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Open PosterBoard", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                if (!BQOpenPosterBoard()) TXAlert(self, NSLocalizedString(@"Open failed", nil), NSLocalizedString(@"Could not open com.apple.PosterBoard.", nil));
            }]];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Respring", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                BQRespring();
            }]];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"OK", nil) style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
        });
    });
}

- (void)applyAll {
    if (!self.files.count) {
        TXAlert(self, NSLocalizedString(@"No wallpapers", nil), NSLocalizedString(@"Import a .tendies, .tendiex or .zip pack first.", nil));
        return;
    }
    [self applyFiles:self.files];
}

- (void)promptForPasswordAndRetry:(void (^)(void))retry {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@".tendiex password needed", nil)
                                                               message:NSLocalizedString(@"This pack is AES-encrypted and no password is set. Enter the password, or use “Recover .tendiex password” to run the offline dictionary search.", nil)
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = NSLocalizedString(@"password", nil);
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.spellCheckingType = UITextSpellCheckingTypeNo;
    }];
    [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Cancel", nil) style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Save and retry", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *pw = a.textFields.firstObject.text ?: @"";
        if (!pw.length) return;
        TXZipSetPassword(pw);
        [[NSUserDefaults standardUserDefaults] setObject:pw forKey:@"TXZipPassword"];
        if (retry) retry();
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

// Convert one pack; output lands next to the source.
- (void)convertFile:(NSString *)path {
    TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Converting...", nil)];
    dispatch_async(BQWorkQueue(), ^{
        NSString *stem = path.lastPathComponent.stringByDeletingPathExtension;
        NSString *outName;
        if ([path.lowercaseString hasSuffix:@".tendies"]) {
            outName = [stem stringByAppendingString:@"-converted.tendies"];
        } else {
            outName = [stem stringByAppendingString:@".tendies"];
        }
        NSString *out = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:outName];
        NSString *err = nil;
        BOOL ok = TXConvertToTendies([NSURL fileURLWithPath:path], [NSURL fileURLWithPath:out], &err);
        dispatch_async(dispatch_get_main_queue(), ^{
            [busy hide];
            [self reloadFiles];
            if (!ok) {
                BOOL isEncrypted = ([path.lowercaseString hasSuffix:@".tendiex"] && !TXZipHasPassword());
                if (isEncrypted) {
                    [self promptForPasswordAndRetry:^{ [self convertFile:path]; }];
                } else {
                    TXAlert(self, NSLocalizedString(@"Conversion failed", nil), err ?: @"unknown error");
                }
                return;
            }
            UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"Conversion finished", nil)
                                                                       message:[NSString stringWithFormat:NSLocalizedString(@"Saved as %@. You can now Apply it like any .tendies pack.", nil), outName]
                                                                preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"OK", nil) style:UIAlertActionStyleCancel handler:nil]];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Apply", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                [self applyFiles:@[out]];
            }]];
            [self presentViewController:a animated:YES completion:nil];
        });
    });
}

// Bulk convert: only encrypted .tendiex packs (plain .tendies need no conversion).
- (void)convertPacks {
    NSMutableArray *targets = [NSMutableArray array];
    for (NSString *path in self.files) {
        if ([path.lowercaseString hasSuffix:@".tendiex"]) [targets addObject:path];
    }
    if (!targets.count) {
        TXAlert(self, NSLocalizedString(@"No .tendiex packs", nil), NSLocalizedString(@"Nothing to convert — plain .tendies packs are applied directly. Use the row context menu to force-convert a specific file.", nil));
        return;
    }
    TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Converting...", nil)];
    NSArray *snapshot = [targets copy];
    dispatch_async(BQWorkQueue(), ^{
        NSMutableArray<NSString *> *ok = [NSMutableArray array];
        NSMutableArray<NSString *> *errors = [NSMutableArray array];
        for (NSString *path in snapshot) {
            NSString *stem = path.lastPathComponent.stringByDeletingPathExtension;
            NSString *out = [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:
                             [stem stringByAppendingString:@".tendies"]];
            NSString *err = nil;
            if (TXConvertToTendies([NSURL fileURLWithPath:path], [NSURL fileURLWithPath:out], &err)) {
                [ok addObject:out.lastPathComponent];
            } else {
                [errors addObject:[NSString stringWithFormat:@"%@: %@", path.lastPathComponent, err ?: @"failed"]];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [busy hide];
            [self reloadFiles];
            NSMutableString *msg = [NSMutableString string];
            if (ok.count) [msg appendFormat:NSLocalizedString(@"Converted: %@\n", nil), [ok componentsJoinedByString:@", "]];
            if (errors.count) {
                [msg appendString:NSLocalizedString(@"Errors:\n", nil)];
                [msg appendString:[errors componentsJoinedByString:@"\n"]];
            }
            TXAlert(self, NSLocalizedString(@"Conversion finished", nil), msg);
        });
    });
}

- (void)recoverPasswordForFile:(NSString *)target {
    if (!target.length) {
        TXAlert(self, NSLocalizedString(@"No .tendiex packs", nil), NSLocalizedString(@"Import a .tendiex file first — the recovery search needs its verification bytes.", nil));
        return;
    }
    __weak typeof(self) weakSelf = self;
    TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Recovering password...", nil)];
    dispatch_async(BQWorkQueue(), ^{
        NSData *data = [NSData dataWithContentsOfFile:target];
        NSString *err = nil;
        NSString *pw = TXZipRecoverPassword(data, ^(NSUInteger done, NSUInteger total, NSString *current) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [busy setText:[NSString stringWithFormat:NSLocalizedString(@"Recovering... %lu/%lu", nil), (unsigned long)done, (unsigned long)total]];
            });
        }, &err);
        dispatch_async(dispatch_get_main_queue(), ^{
            [busy hide];
            if (!pw.length) {
                TXAlert(weakSelf, NSLocalizedString(@"Password not found", nil),
                        [NSString stringWithFormat:NSLocalizedString(@"The dictionary search found nothing (%@). The password is likely unique to the 191.bz tools — a stronger wordlist or the leaked key is needed.", nil), err ?: @"-"]);
                return;
            }
            TXZipSetPassword(pw);
            [[NSUserDefaults standardUserDefaults] setObject:pw forKey:@"TXZipPassword"];
            UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"Password recovered", nil)
                                                                       message:[NSString stringWithFormat:NSLocalizedString(@"Found: %@\n\nSaved. You can now Apply the pack or Convert it to plain .tendies.", nil), pw]
                                                                preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Close", nil) style:UIAlertActionStyleCancel handler:nil]];
            [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Convert to .tendies", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
                [weakSelf convertFile:target];
            }]];
            [weakSelf presentViewController:a animated:YES completion:nil];
        });
    });
}

- (void)recoverPassword {
    NSString *target = nil;
    for (NSString *path in self.files) {
        if ([path.lowercaseString hasSuffix:@".tendiex"]) { target = path; break; }
    }
    [self recoverPasswordForFile:target];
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
    NSString *dir = [self wallpapersDir];
    NSMutableArray *errors = [NSMutableArray array];
    for (NSURL *u in urls) {
        BOOL access = [u startAccessingSecurityScopedResource];
        NSString *name = u.lastPathComponent.length ? u.lastPathComponent : @"wallpaper.tendies";
        NSString *dest = [dir stringByAppendingPathComponent:name];
        if ([fm fileExistsAtPath:dest]) {
            dest = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@", NSUUID.UUID.UUIDString, name]];
        }
        NSError *e = nil;
        if (![fm copyItemAtURL:u toURL:[NSURL fileURLWithPath:dest] error:&e]) {
            [errors addObject:[NSString stringWithFormat:@"%@: %@", name, e.localizedDescription ?: @"copy failed"]];
        }
        if (access) [u stopAccessingSecurityScopedResource];
    }
    [self reloadFiles];
    if (errors.count) TXAlert(self, NSLocalizedString(@"Import errors", nil), [errors componentsJoinedByString:@"\n"]);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

- (void)resetPosterBoard {
    TXConfirm(self, NSLocalizedString(@"Reset PosterBoard?", nil), NSLocalizedString(@"Remove all descriptors from the three provider folders, including stock collections. PosterBoard usually regenerates stock collections. Continue?", nil), ^{
        TXBusyView *busy = [TXBusyView showInView:self.view text:NSLocalizedString(@"Resetting PosterBoard...", nil)];
        dispatch_async(BQWorkQueue(), ^{
            NSString *err = nil;
            BOOL ok = BQResetPosterBoard(&err);
            dispatch_async(dispatch_get_main_queue(), ^{
                [busy hide];
                if (!ok) { TXAlert(self, NSLocalizedString(@"Reset failed", nil), err ?: NSLocalizedString(@"unknown error", nil)); return; }
                UIAlertController *a = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"PosterBoard reset", nil)
                                                                           message:NSLocalizedString(@"Descriptors removed. Respring to apply.", nil)
                                                                    preferredStyle:UIAlertControllerStyleAlert];
                [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"OK", nil) style:UIAlertActionStyleCancel handler:nil]];
                [a addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"Respring", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { BQRespring(); }]];
                [self presentViewController:a animated:YES completion:nil];
            });
        });
    });
}

- (void)openPosterBoard {
    if (!BQOpenPosterBoard()) TXAlert(self, NSLocalizedString(@"Open failed", nil), NSLocalizedString(@"Could not open com.apple.PosterBoard.", nil));
}

- (void)respring {
    TXConfirm(self, NSLocalizedString(@"Respring?", nil), NSLocalizedString(@"Restart SpringBoard to apply wallpaper changes.", nil), ^{ BQRespring(); });
}

- (void)deleteFile:(NSString *)path {
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    [self reloadFiles];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 7;
    return self.files.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return NSLocalizedString(@"Actions", nil);
    return self.files.count ? NSLocalizedString(@"Imported packs", nil) : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        return NSLocalizedString(@"Apply writes descriptor folders into PosterBoard; Reset removes them. Long-press or swipe an imported pack for per-file actions (Apply / Convert / Recover / Delete).", nil);
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"action"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"action"];
        NSArray *titles = @[NSLocalizedString(@"Apply All", nil),
                            NSLocalizedString(@"Import wallpapers", nil),
                            NSLocalizedString(@"Convert .tendiex to .tendies", nil),
                            NSLocalizedString(@"Recover .tendiex password", nil),
                            NSLocalizedString(@"Reset PosterBoard", nil),
                            NSLocalizedString(@"Open PosterBoard", nil),
                            NSLocalizedString(@"Respring", nil)];
        cell.textLabel.text = titles[indexPath.row];
        cell.textLabel.textColor = indexPath.row == 4 ? [UIColor systemRedColor] : self.view.tintColor;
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
    cell.accessoryType = self.tableView.editing ? UITableViewCellAccessoryNone : UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 0) return;
    switch (indexPath.row) {
        case 0: [self applyAll]; break;
        case 1: [self importFiles]; break;
        case 2: [self convertPacks]; break;
        case 3: [self recoverPassword]; break;
        case 4: [self resetPosterBoard]; break;
        case 5: [self openPosterBoard]; break;
        case 6: [self respring]; break;
    }
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.section == 1) {
        [self deleteFile:self.files[indexPath.row]];
    }
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != 1) return nil;
    NSString *path = self.files[indexPath.row];
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                     title:NSLocalizedString(@"Delete", nil)
                                                                   handler:^(UIContextualAction *action, UIView *v, void (^done)(BOOL)) {
        [self deleteFile:path];
        done(YES);
    }];
    UIContextualAction *apply = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                       title:NSLocalizedString(@"Apply", nil)
                                                                     handler:^(UIContextualAction *action, UIView *v, void (^done)(BOOL)) {
        [self applyFiles:@[path]];
        done(YES);
    }];
    apply.backgroundColor = self.view.tintColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[del, apply]];
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point API_AVAILABLE(ios(13.0)) {
    if (indexPath.section != 1) return nil;
    NSString *path = self.files[indexPath.row];
    BOOL isEncrypted = [path.lowercaseString hasSuffix:@".tendiex"];

    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    [actions addObject:[UIAction actionWithTitle:NSLocalizedString(@"Apply", nil) image:[UIImage systemImageNamed:@"paintbrush"] identifier:nil handler:^(__kindof UIAction *a) {
        [self applyFiles:@[path]];
    }]];
    [actions addObject:[UIAction actionWithTitle:NSLocalizedString(@"Convert to .tendies", nil) image:[UIImage systemImageNamed:@"arrow.2.squarepath"] identifier:nil handler:^(__kindof UIAction *a) {
        [self convertFile:path];
    }]];
    if (isEncrypted) {
        [actions addObject:[UIAction actionWithTitle:NSLocalizedString(@"Recover .tendiex password", nil) image:[UIImage systemImageNamed:@"key"] identifier:nil handler:^(__kindof UIAction *a) {
            [self recoverPasswordForFile:path];
        }]];
    }
    UIAction *del = [UIAction actionWithTitle:NSLocalizedString(@"Delete", nil) image:[UIImage systemImageNamed:@"trash"]
                                        identifier:nil handler:^(__kindof UIAction *a) {
        [self deleteFile:path];
    }];
    del.attributes = UIMenuElementAttributesDestructive;
    [actions addObject:del];

    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        return [UIMenu menuWithTitle:@"" children:actions];
    }];
}

@end
