#pragma once
#import <Foundation/Foundation.h>

// .passthm passcode keypad themes.
//
// A .passthm is a zip of PNG images named like
//   en-2-A B C--white.png | other-0---white.png | ru-5-М Н О--white-bold.png
// {lang}-{digit}-{subtext}--white[-bold].png
// Installing writes the full locale/bold/subtext filename matrix into
// /var/mobile/Library/Caches/TelephonyUI-N (N=8/9/10 depending on iOS major)
// through the class-7 escape, keeping a revert backup in Documents.
// Logic ported from AirCard (MIT) universal flasher.

NSArray<NSString *> *TXPassthmTargetDirs(NSString **err); // reachable TelephonyUI dirs
NSArray<NSString *> *TXPassthmListCacheDirs(NSString **err); // TelephonyUI-* dirs that exist in /var/mobile/Library/Caches
BOOL TXApplyPassthm(NSURL *url, int *count, NSString **err);
BOOL TXRevertPassthm(NSString **err);
BOOL TXPassthmBackupExists(void);
NSString *TXPassthmBackupRoot(void);
