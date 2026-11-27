#pragma once
#import <Foundation/Foundation.h>

// Convert a wallpaper pack (.tendiex / .tendies / .zip) into a plain
// .tendies archive: decrypt if needed, drop junk (__MACOSX, .DS_Store,
// AppleDouble) and repack with method 0 (store). The output is consumable
// by this app, kamui, Nugget and anything that reads PosterBoard
// descriptor zips.
BOOL TXConvertToTendies(NSURL *inputURL, NSURL *outputURL, NSString **err);
