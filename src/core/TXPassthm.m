#import "TXPassthm.h"
#import "BQCore.h"

static NSArray<NSString *> *TXKeypadLocales(void) {
    static NSArray *l;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        l = @[@"en", @"other", @"ru", @"uk", @"es", @"fr", @"de", @"it", @"pt",
              @"tr", @"pl", @"nl", @"ja", @"ko", @"zh", @"ar", @"he"];
    });
    return l;
}

static NSDictionary<NSString *, NSString *> *TXKeypadSubtexts(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{@"0": @"+",
              @"1": @"",
              @"2": @"A B C",
              @"3": @"D E F",
              @"4": @"G H I",
              @"5": @"J K L",
              @"6": @"M N O",
              @"7": @"P Q R S",
              @"8": @"T U V",
              @"9": @"W X Y Z"};
    });
    return d;
}

static NSDictionary<NSString *, NSString *> *TXCyrillicRU(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{@"2": @"А Б В Г", @"3": @"Д Е Ж З", @"4": @"И Й К Л", @"5": @"М Н О П",
              @"6": @"Р С Т У", @"7": @"Ф Х Ц Ч", @"8": @"Ш Щ Ъ Ы", @"9": @"Ь Э Ю Я"};
    });
    return d;
}

static NSDictionary<NSString *, NSString *> *TXCyrillicUK(void) {
    static NSDictionary *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = @{@"2": @"А Б В Г", @"3": @"Д Е Ж З", @"4": @"І Ї Й К", @"5": @"Л М Н О",
              @"6": @"П Р С Т", @"7": @"У Ф Х Ц", @"8": @"Ч Ш Щ Ь", @"9": @"Ю Я"};
    });
    return d;
}

NSString *TXPassthmBackupRoot(void) {
    return [BQDocuments() stringByAppendingPathComponent:@"PasscodeBackup"];
}

BOOL TXPassthmBackupExists(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *subs = [fm contentsOfDirectoryAtPath:TXPassthmBackupRoot() error:nil] ?: @[];
    for (NSString *s in subs) {
        NSString *dir = [TXPassthmBackupRoot() stringByAppendingPathComponent:s];
        NSArray *files = [fm contentsOfDirectoryAtPath:dir error:nil];
        if (files.count) return YES;
    }
    return NO;
}

static BOOL TXIsKeycapImage(NSString *name) {
    NSString *l = name.lowercaseString;
    if ([l hasPrefix:@"."]) return NO;
    return [l hasSuffix:@".png"] || [l hasSuffix:@".jpg"] || [l hasSuffix:@".jpeg"];
}

// Strip the style suffix: "--white", "-white", optionally followed by "-bold".
static NSString *TXStripStyleSuffix(NSString *stem) {
    NSError *e = nil;
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"(?:--?white)(?:-bold)?$"
                             options:NSRegularExpressionCaseInsensitive
                               error:&e];
    if (!re) return stem;
    return [re stringByReplacingMatchesInString:stem
                                        options:0
                                          range:NSMakeRange(0, stem.length)
                                   withTemplate:@""];
}

// Parse "{lang}-{digit}-{subtext}" from a cleaned stem. digit may be 0-9, * or #.
static void TXParseKeyStem(NSString *stem, NSString **langOut, NSString **digitOut, NSString **subtextOut) {
    NSString *lang = nil, *digit = nil, *subtext = @"";
    NSError *e = nil;
    NSRegularExpression *re = [NSRegularExpression
        regularExpressionWithPattern:@"^(?:([a-zA-Z]+)-)?([0-9*#])(?:-([^\\-]+))?$"
                             options:0
                               error:&e];
    NSTextCheckingResult *m = [re firstMatchInString:stem options:0 range:NSMakeRange(0, stem.length)];
    if (m.numberOfRanges >= 3) {
        NSRange r1 = [m rangeAtIndex:1];
        if (r1.location != NSNotFound)
            lang = [stem substringWithRange:r1];
        digit = [stem substringWithRange:[m rangeAtIndex:2]];
        if (m.numberOfRanges >= 4) {
            NSRange r3 = [m rangeAtIndex:3];
            if (r3.location != NSNotFound) {
                NSString *sub = [stem substringWithRange:r3];
                NSCharacterSet *ws = [NSCharacterSet whitespaceCharacterSet];
                sub = [sub stringByTrimmingCharactersInSet:ws];
                NSArray *noise = @[@"bold", @"regular", @"white", @"black", @"light", @"dark", @"normal"];
                if (sub.length && ![noise containsObject:sub.lowercaseString]) subtext = sub;
            }
        }
    }
    if (langOut) *langOut = lang;
    if (digitOut) *digitOut = digit;
    if (subtextOut) *subtextOut = subtext;
}

// Build the universal filename -> data matrix from the extracted theme.
static NSMutableDictionary<NSString *, NSData *> *TXBuildMatrix(NSString *dir, int *sourceImages) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableDictionary<NSString *, NSData *> *items = [NSMutableDictionary dictionary];
    NSArray *entries = [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[];

    NSMutableArray<NSString *> *stack = [NSMutableArray array];
    for (NSString *e in entries) [stack addObject:[dir stringByAppendingPathComponent:e]];
    NSMutableArray<NSDictionary<NSString *, NSData *> *> *images = [NSMutableArray array];
    while (stack.count) {
        NSString *p = stack.firstObject;
        [stack removeObjectAtIndex:0];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:p isDirectory:&isDir] && isDir) {
            for (NSString *c in [fm contentsOfDirectoryAtPath:p error:nil] ?: @[]) {
                [stack addObject:[p stringByAppendingPathComponent:c]];
            }
            continue;
        }
        NSString *leaf = p.lastPathComponent;
        if (!TXIsKeycapImage(leaf)) continue;
        NSData *data = [NSData dataWithContentsOfFile:p];
        if (!data) continue;
        [images addObject:@{@"leaf": leaf, @"data": data}];
    }
    if (sourceImages) *sourceImages = (int)images.count;

    NSMutableArray<NSString *> *langs = [TXKeypadLocales() mutableCopy];
    NSDictionary *std = TXKeypadSubtexts();

    for (NSDictionary *img in images) {
        NSString *leaf = img[@"leaf"];
        NSData *data = img[@"data"];
        NSString *stem = TXStripStyleSuffix(leaf.stringByDeletingPathExtension);
        NSString *origLang = nil, *digit = nil, *subtext = @"";
        TXParseKeyStem(stem, &origLang, &digit, &subtext);
        if (!digit.length) {
            // fallback: first digit-ish character in the leaf name
            NSRegularExpression *re = [NSRegularExpression
                regularExpressionWithPattern:@"[0-9*#]" options:0 error:nil];
            NSTextCheckingResult *m = [re firstMatchInString:leaf options:0 range:NSMakeRange(0, leaf.length)];
            if (m) digit = [leaf substringWithRange:m.range];
        }

        // keep the original leaf as-is (AirCard "universal" behaviour)
        if (!items[leaf]) items[leaf] = data;
        if (!digit.length) continue;

        if (![langs containsObject:origLang.lowercaseString] && origLang.length)
            [langs addObject:origLang.lowercaseString];

        for (NSString *lang in langs) {
            for (NSString *bold in @[@"", @"-bold"]) {
                // 1. blank subtext
                NSString *name = [NSString stringWithFormat:@"%@-%@---white%@.png", lang, digit, bold];
                if (!items[name]) items[name] = data;
                // 2. standard latin subtext (+ no-space variant)
                NSString *s = std[digit];
                if (s.length) {
                    name = [NSString stringWithFormat:@"%@-%@-%@--white%@.png", lang, digit, s, bold];
                    if (!items[name]) items[name] = data;
                    if ([s containsString:@" "]) {
                        name = [NSString stringWithFormat:@"%@-%@-%@--white%@.png", lang, digit,
                                [s stringByReplacingOccurrencesOfString:@" " withString:@""], bold];
                        if (!items[name]) items[name] = data;
                    }
                }
                // 3. cyrillic subtexts for ru/uk locales
                if ([lang isEqualToString:@"ru"] && TXCyrillicRU()[digit]) {
                    name = [NSString stringWithFormat:@"%@-%@-%@--white%@.png", lang, digit, TXCyrillicRU()[digit], bold];
                    if (!items[name]) items[name] = data;
                }
                if ([lang isEqualToString:@"uk"] && TXCyrillicUK()[digit]) {
                    name = [NSString stringWithFormat:@"%@-%@-%@--white%@.png", lang, digit, TXCyrillicUK()[digit], bold];
                    if (!items[name]) items[name] = data;
                }
                // 4. custom subtext from the source asset
                if (subtext.length) {
                    name = [NSString stringWithFormat:@"%@-%@-%@--white%@.png", lang, digit, subtext, bold];
                    if (!items[name]) items[name] = data;
                }
            }
        }
    }
    return items;
}

static NSString *TXTelephonyCachesRoot(void) {
    return @"/var/mobile/Library/Caches";
}

// Escape with retries: the daemon intermittently returns a result without a
// token (-5) even for valid targets; a retry usually flips it (observed on
// iOS 27.0: fail -> success for the same path).
static int64_t TXEscapeRetry(NSString *target, NSString **linkOut, int attempts) {
    int64_t h = -1;
    for (int i = 0; i < attempts; i++) {
        h = BQEscape(target, linkOut);
        if (h >= 0) {
            if (i > 0) BQLog(@"passthm: escape %@ ok on retry %d", target, i + 1);
            return h;
        }
        BQLog(@"passthm: escape %@ attempt %d failed (%lld)", target, i + 1, (long long)h);
    }
    return h;
}

// Probe one TelephonyUI dir for reachability through the escape.
// When keepOpen is YES the escape stays open and *linkOut/*handleOut are set
// for the caller; the caller MUST call BQEndEscape(*handleOut) afterwards.
static BOOL TXProbeTelephonyDir(NSString *name, BOOL keepOpen, NSString **linkOut, int64_t *handleOut) {
    NSString *target = [TXTelephonyCachesRoot() stringByAppendingPathComponent:name];
    NSString *link = nil;
    int64_t h = TXEscapeRetry(target, &link, 2);
    if (h < 0) {
        BQLog(@"passthm: probe %@ failed", target);
        return NO;
    }
    BOOL isDir = NO;
    BOOL exists = [[NSFileManager defaultManager] fileExistsAtPath:link isDirectory:&isDir] && isDir;
    if (exists && keepOpen) {
        if (linkOut) *linkOut = link;
        if (handleOut) *handleOut = h;
        return YES;
    }
    BQEndEscape(h);
    return exists;
}

NSArray<NSString *> *TXPassthmTargetDirs(NSString **err) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in @[@"TelephonyUI-10", @"TelephonyUI-9", @"TelephonyUI-8", @"TelephonyUI-11", @"TelephonyUI-12"]) {
        if (TXProbeTelephonyDir(name, NO, NULL, NULL)) [out addObject:name];
    }
    if (!out.count && err) *err = @"No reachable TelephonyUI cache dirs on this build (see log)";
    return out;
}

// What actually exists on the device: list /var/mobile/Library/Caches and
// collect every TelephonyUI-* entry. This tells us whether the passcode
// caches moved to a new version directory (e.g. TelephonyUI-11 on iOS 27).
NSArray<NSString *> *TXPassthmListCacheDirs(NSString **err) {
    NSString *link = nil;
    int64_t h = BQEscape(TXTelephonyCachesRoot(), &link);
    if (h < 0) {
        if (err) *err = [NSString stringWithFormat:@"escape to Caches failed (%lld)", (long long)h];
        BQLog(@"passthm: cache listing failed: %@", *err ?: @"?");
        return @[];
    }
    NSArray *all = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:link error:nil] ?: @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in all) {
        if ([name hasPrefix:@"TelephonyUI"]) [out addObject:name];
    }
    BQEndEscape(h);
    BQLog(@"passthm: caches root lists %@", out.count ? [out componentsJoinedByString:@", "] : @"(no TelephonyUI dirs)");
    return out;
}

// Escape to the Caches root and create the TelephonyUI dir if missing.
static BOOL TXEnsureTelephonyDir(NSString *name) {
    NSString *link = nil;
    int64_t h = TXEscapeRetry(TXTelephonyCachesRoot(), &link, 2);
    if (h < 0) return NO;
    NSString *child = [link stringByAppendingPathComponent:name];
    BOOL ok = [[NSFileManager defaultManager] createDirectoryAtPath:child
                                        withIntermediateDirectories:YES attributes:nil error:nil];
    BQEndEscape(h);
    return ok;
}

// Discover TelephonyUI dirs by listing the Caches root itself — on iOS 27
// the dir numbering may differ (e.g. no TelephonyUI-10 at all), and probing
// guessed names one by one misses whatever actually exists.
static NSArray<NSString *> *TXDiscoverTelephonyDirs(void) {
    NSString *link = nil;
    int64_t h = TXEscapeRetry(TXTelephonyCachesRoot(), &link, 2);
    if (h < 0) return @[];
    NSArray *all = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:link error:nil] ?: @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *name in all) {
        if ([name hasPrefix:@"TelephonyUI"]) [out addObject:name];
    }
    BQEndEscape(h);
    if (out.count) {
        BQLog(@"passthm: discovered TelephonyUI dirs: %@", [out componentsJoinedByString:@", "]);
    } else {
        BQLog(@"passthm: no TelephonyUI dirs found in Caches root");
    }
    return out;
}

// Back up existing keycaps once (first apply keeps the stock images).
// Keycaps live both in the dir root and in the _big variant subdir.
static int TXBackupDir(NSString *name, NSString *link) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *bdir = [TXPassthmBackupRoot() stringByAppendingPathComponent:name];
    [fm createDirectoryAtPath:[bdir stringByAppendingPathComponent:@"_big"]
       withIntermediateDirectories:YES attributes:nil error:nil];
    int n = 0;
    for (NSString *sub in @[@"", @"_big"]) {
        NSString *srcBase = sub.length ? [link stringByAppendingPathComponent:sub] : link;
        NSString *dstBase = sub.length ? [bdir stringByAppendingPathComponent:sub] : bdir;
        if (![fm fileExistsAtPath:dstBase]) {
            [fm createDirectoryAtPath:dstBase withIntermediateDirectories:YES attributes:nil error:nil];
        }
        NSArray *files = [fm contentsOfDirectoryAtPath:srcBase error:nil] ?: @[];
        for (NSString *f in files) {
            if (!TXIsKeycapImage(f)) continue;
            NSString *dest = [dstBase stringByAppendingPathComponent:f];
            if ([fm fileExistsAtPath:dest]) continue; // never overwrite the original backup
            NSString *src = [srcBase stringByAppendingPathComponent:f];
            if ([fm copyItemAtPath:src toPath:dest error:nil]) n++;
        }
    }
    return n;
}

BOOL TXApplyPassthm(NSURL *url, int *count, NSString **err) {
    if (count) *count = 0;
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data.length) {
        if (err) *err = @"Could not read the file";
        return NO;
    }
    if (data.length < 4 || ((const uint8_t *)data.bytes)[0] != 'P' || ((const uint8_t *)data.bytes)[1] != 'K') {
        if (err) *err = [NSString stringWithFormat:@"%@ is not a zip/passthm", url.lastPathComponent];
        return NO;
    }
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat:@"txpassthm-%@", NSUUID.UUID.UUIDString]];
    NSString *zerr = nil;
    if (!BQUnzipData(data, tmp, &zerr)) {
        if (err) *err = zerr ?: @"unzip failed";
        return NO;
    }
    int srcImages = 0;
    NSDictionary<NSString *, NSData *> *items = TXBuildMatrix(tmp, &srcImages);
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
    BQLog(@"passthm %@: %d source image(s), %lu matrix file(s)", url.lastPathComponent, srcImages, (unsigned long)items.count);
    if (!items.count) {
        if (err) *err = @"No keycap images found in the archive";
        return NO;
    }

    NSMutableArray<NSString *> *dirs = [TXDiscoverTelephonyDirs() mutableCopy];
    if (!dirs) dirs = [NSMutableArray array];
    if (!dirs.count) {
        // nothing on disk at all: create the classic dir and use it
        if (!TXEnsureTelephonyDir(@"TelephonyUI-10")) {
            if (err) *err = @"Caches root is not reachable through the escape (see log)";
            return NO;
        }
        [dirs addObject:@"TelephonyUI-10"];
    }

    int written = 0;
    int failed = 0;
    int backed = 0;
    BOOL readbackOk = YES;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *verifyName = items.allKeys.firstObject;
    NSData *verifyData = verifyName ? items[verifyName] : nil;

    for (NSString *name in dirs) {
        NSString *link = nil;
        NSString *target = [TXTelephonyCachesRoot() stringByAppendingPathComponent:name];
        int64_t h = TXEscapeRetry(target, &link, 3);
        if (h < 0) {
            BQLog(@"passthm: escape %@ failed after retries", target);
            continue;
        }
        backed += TXBackupDir(name, link);
        // keycaps live in the dir root and in the _big variant subdir
        NSString *bigLink = [link stringByAppendingPathComponent:@"_big"];
        [fm createDirectoryAtPath:bigLink withIntermediateDirectories:YES attributes:nil error:nil];
        for (NSString *dst in @[link, bigLink]) {
            for (NSString *fname in items) {
                NSData *d = items[fname];
                if ([fm createFileAtPath:[dst stringByAppendingPathComponent:fname]
                                contents:d attributes:nil]) {
                    written++;
                } else {
                    failed++;
                }
            }
        }
        if (verifyName) {
            NSData *rb = [NSData dataWithContentsOfFile:[bigLink stringByAppendingPathComponent:verifyName]];
            BOOL same = rb && [rb isEqualToData:verifyData];
            BQLog(@"passthm: %@ readback %@ (wrote %d, failed %d)", name, same ? @"OK" : @"MISMATCH", written, failed);
            if (!same) readbackOk = NO;
        }
        BQEndEscape(h);
    }
    if (!written) {
        if (err) *err = @"Could not write keycaps to any TelephonyUI dir (see log; run diagnostics and share the log)";
        return NO;
    }
    BQLog(@"passthm: DONE wrote %d file(s) (failed %d) across %@ , backed up %d stock file(s), readback %@",
          written, failed, [dirs componentsJoinedByString:@", "], backed, readbackOk ? @"OK" : @"MISMATCH");
    if (count) *count = written;
    return YES;
}

BOOL TXRevertPassthm(NSString **err) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *root = TXPassthmBackupRoot();
    NSArray *dirs = [fm contentsOfDirectoryAtPath:root error:nil] ?: @[];
    if (!dirs.count) {
        if (err) *err = @"No backup found — nothing to revert";
        return NO;
    }
    BOOL any = NO;
    for (NSString *name in dirs) {
        NSString *bdir = [root stringByAppendingPathComponent:name];
        NSString *link = nil;
        int64_t h = TXEscapeRetry([TXTelephonyCachesRoot() stringByAppendingPathComponent:name], &link, 3);
        if (h < 0) continue;
        // remove everything currently in the cache dir (+ _big), then restore the backup
        NSString *bigLink = [link stringByAppendingPathComponent:@"_big"];
        NSString *bigBak = [bdir stringByAppendingPathComponent:@"_big"];
        for (NSString *base in @[link, bigLink]) {
            NSArray *cur = [fm contentsOfDirectoryAtPath:base error:nil] ?: @[];
            for (NSString *f in cur) {
                if (!TXIsKeycapImage(f)) continue;
                [fm removeItemAtPath:[base stringByAppendingPathComponent:f] error:nil];
            }
        }
        int restored = 0;
        for (NSString *sub in @[@"", @"_big"]) {
            NSString *srcBase = sub.length ? [bdir stringByAppendingPathComponent:sub] : bdir;
            if (![fm fileExistsAtPath:srcBase]) continue;
            NSString *dstBase = sub.length ? [link stringByAppendingPathComponent:sub] : link;
            [fm createDirectoryAtPath:dstBase withIntermediateDirectories:YES attributes:nil error:nil];
            NSArray *bak = [fm contentsOfDirectoryAtPath:srcBase error:nil] ?: @[];
            for (NSString *f in bak) {
                [fm copyItemAtPath:[srcBase stringByAppendingPathComponent:f]
                            toPath:[dstBase stringByAppendingPathComponent:f] error:nil];
                restored++;
            }
        }
        BQEndEscape(h);
        [fm removeItemAtPath:bdir error:nil];
        any = YES;
        BQLog(@"passthm: reverted %@ (%d file(s) restored)", name, restored);
    }
    if (!any) {
        if (err) *err = @"Could not reach any backed-up TelephonyUI dir (see log)";
        return NO;
    }
    return YES;
}
