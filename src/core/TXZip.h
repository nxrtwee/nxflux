#pragma once
#import <Foundation/Foundation.h>

// WinZip AES (method 99) support for .tendiex archives.
// .tendiex packs PosterBoard descriptors into an AES-256 encrypted zip
// (vendor field 0x9901, strength 3, inner method deflate). The password is
// not public yet (191.bz's own tools decrypt server-side); until it leaks,
// the app can test candidate passwords against the 2-byte verification
// value and recover one by offline dictionary search.

void TXZipSetPassword(NSString *password);
NSString *TXZipPassword(void);
BOOL TXZipHasPassword(void);

// Decrypt one WinZip-AES entry.
//   entryData  -> pointer to the entry's data (right after the local header)
//   entryLen   -> compressed size stored in the directory (salt + 2 + data + 10)
//   expectedUncompressedSize -> uncompressed size from the directory (0 = unknown)
// Returns plain (still possibly deflate-compressed) bytes or nil.
NSData *TXZipDecryptEntry(const uint8_t *entryData, NSUInteger entryLen,
                          NSUInteger expectedUncompressedSize, NSString **err);

// Cheap check of a candidate password against one AES entry's payload
// (salt + verification bytes). saltLen is 16 for AES-256, 24 for AES-192,
// 8 for AES-128.
BOOL TXZipTestPassword(NSString *password, const uint8_t *entryData,
                       NSUInteger entryLen, NSUInteger saltLen);

// Built-in candidate list, always tried automatically before decryption
// fails (kept in sync with community-known passwords).
NSArray<NSString *> *TXZipBuiltinCandidates(void);

// Offline dictionary recovery against one .tendiex archive. Extracts the
// salt + verification bytes from the first encrypted entry, generates a
// candidate list (built-ins, names/UUIDs found in the archive, common
// numbers and word combos) and tests every candidate. Returns the password
// or nil. progress is called on the caller's queue.
NSString *TXZipRecoverPassword(NSData *archiveData,
                               void (^progress)(NSUInteger done, NSUInteger total, NSString *current),
                               NSString **err);
