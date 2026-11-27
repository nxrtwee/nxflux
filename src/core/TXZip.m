#import "TXZip.h"
#import <CommonCrypto/CommonCrypto.h>
#import <CommonCrypto/CommonKeyDerivation.h>

// WinZip AES layout per spec:
//   [salt: keyBytes/2][pwVerify: 2][ciphertext: n][authCode: 10]
// Key derivation: PBKDF2-HMAC-SHA1, 1000 iterations, derived length =
//   aesKeySize + hmacKeySize + 2 (verification value).
// CTR mode: 128-bit big-endian counter starting at 1.

static NSString *gTXZipPassword;

void TXZipSetPassword(NSString *password) {
    gTXZipPassword = [password copy];
}

NSString *TXZipPassword(void) {
    return gTXZipPassword;
}

BOOL TXZipHasPassword(void) {
    return gTXZipPassword.length > 0;
}

NSData *TXZipDecryptEntry(const uint8_t *entryData, NSUInteger entryLen,
                          NSUInteger expectedUncompressedSize, NSString **err) {
    if (err) *err = nil;
    if (!entryData || entryLen < 16 + 2 + 10) {
        if (err) *err = @"AES entry too short";
        return nil;
    }
    NSString *pw = gTXZipPassword;
    if (!pw.length) {
        if (err) *err = @"No .tendiex password set (Settings → .tendiex password)";
        return nil;
    }

    static const NSUInteger kAESKeySize = 32;   // AES-256
    static const NSUInteger kSaltSize = 16;     // keyBytes/2 for AES-256
    static const NSUInteger kAuthSize = 10;
    static const NSUInteger kIterations = 1000;

    NSUInteger ctLen = entryLen - kSaltSize - 2 - kAuthSize;
    if (ctLen == 0 || (expectedUncompressedSize && ctLen > expectedUncompressedSize + 64)) {
        if (err) *err = @"AES entry has inconsistent sizes";
        return nil;
    }

    const uint8_t *salt = entryData;
    const uint8_t *pwVerify = entryData + kSaltSize;
    const uint8_t *ciphertext = entryData + kSaltSize + 2;
    const uint8_t *authCode = entryData + entryLen - kAuthSize;

    NSData *pwData = [pw dataUsingEncoding:NSUTF8StringEncoding];
    if (!pwData.length) {
        if (err) *err = @"Password must be non-empty";
        return nil;
    }

    uint8_t derived[kAESKeySize + kAESKeySize + 2];
    if (CCKeyDerivationPBKDF(kCCPBKDF2,
                             (const char *)pwData.bytes, pwData.length,
                             salt, kSaltSize,
                             kCCPRFHmacAlgSHA1, kIterations,
                             derived, sizeof(derived)) != kCCSuccess) {
        if (err) *err = @"PBKDF2 failed";
        return nil;
    }

    // 1) two-byte password verification value must match
    if (derived[64] != pwVerify[0] || derived[65] != pwVerify[1]) {
        if (err) *err = @"Wrong .tendiex password (verification bytes mismatch)";
        return nil;
    }

    // 2) HMAC-SHA1(password-hmac-key, salt||pwVerify||ciphertext)[:10] must match
    uint8_t mac[CC_SHA1_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA1, derived + kAESKeySize, kAESKeySize,
           entryData, entryLen - kAuthSize, mac);
    if (memcmp(mac, authCode, kAuthSize) != 0) {
        if (err) *err = @"Integrity check failed (wrong password or corrupt archive)";
        return nil;
    }

    // 3) AES-256-CTR, counter starts at 1 (big-endian, full 128-bit block)
    uint8_t iv[16] = {0};
    iv[15] = 1;
    NSMutableData *out = [NSMutableData dataWithLength:ctLen];
    if (!out) {
        if (err) *err = @"Out of memory";
        return nil;
    }
    CCCryptorRef cryptor = NULL;
    // kCCModeOptionCTR_BE: WinZip AES uses the standard big-endian counter
    // (CommonCrypto's default CTR increments little-endian).
    CCCryptorStatus st = CCCryptorCreateWithMode(kCCEncrypt,           // CTR decrypt == encrypt
                                                 kCCModeCTR, kCCAlgorithmAES,
                                                 ccNoPadding, iv,
                                                 derived, kAESKeySize,
                                                 NULL, 0, 0, kCCModeOptionCTR_BE, &cryptor);
    if (st != kCCSuccess) {
        if (err) *err = @"CCCryptorCreateWithMode failed";
        return nil;
    }
    size_t moved = 0;
    st = CCCryptorUpdate(cryptor, ciphertext, ctLen, out.mutableBytes, ctLen, &moved);
    CCCryptorRelease(cryptor);
    if (st != kCCSuccess || moved != ctLen) {
        if (err) *err = @"AES-CTR update failed";
        return nil;
    }
    return out;
}

// ---------------------------------------------------- password recovery ---

BOOL TXZipTestPassword(NSString *password, const uint8_t *entryData,
                       NSUInteger entryLen, NSUInteger saltLen) {
    if (!password.length || entryLen < saltLen + 2 + 10) return NO;
    NSData *pwData = [password dataUsingEncoding:NSUTF8StringEncoding];
    if (!pwData.length) return NO;
    uint8_t derived[66];
    if (CCKeyDerivationPBKDF(kCCPBKDF2,
                             (const char *)pwData.bytes, pwData.length,
                             entryData, saltLen,
                             kCCPRFHmacAlgSHA1, 1000,
                             derived, sizeof(derived)) != kCCSuccess) return NO;
    return derived[64] == entryData[saltLen] && derived[65] == entryData[saltLen + 1];
}

NSArray<NSString *> *TXZipBuiltinCandidates(void) {
    static NSArray *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        c = @[@"", @"infected", @"tendies", @"tendiex", @"tendie", @"nugget", @"goldennugget",
              @"golden_nugget", @"posterboard", @"poster", @"wallpaper", @"191", @"191bz",
              @"pocketposter", @"password", @"123456", @"12345678", @"1234567890", @"qwerty",
              @"114514", @"1919810", @"233", @"2333", @"520", @"1314", @"888", @"tendies191",
              @"tendiex191", @"191tendiex", @"tendiex2025", @"tendiex2026", @"tendies2026",
              @"ios27", @"ios26", @"2026", @"2025", @"leminlimez", @"cowabunga", @"kamui"];
    });
    return c;
}

static uint16_t txrd16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t txrd32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

// Full confirmation: HMAC-SHA1 over the whole payload with the derived
// hmac key. Eliminates the 1/65536 false-positive rate of the 2-byte check.
static BOOL TXFullConfirm(NSString *cand, NSData *payload, NSUInteger saltLen) {
    if (!cand.length || payload.length < (NSUInteger)(saltLen + 2 + 10)) return NO;
    NSData *pwData = [cand dataUsingEncoding:NSUTF8StringEncoding];
    if (!pwData.length) return NO;
    uint8_t derived[66];
    if (CCKeyDerivationPBKDF(kCCPBKDF2,
                             (const char *)pwData.bytes, pwData.length,
                             payload.bytes, saltLen,
                             kCCPRFHmacAlgSHA1, 1000,
                             derived, sizeof(derived)) != kCCSuccess) return NO;
    uint8_t mac[CC_SHA1_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA1, derived + 32, 32,
           payload.bytes, payload.length - 10, mac);
    return memcmp(mac, (const uint8_t *)payload.bytes + payload.length - 10, 10) == 0;
}

// Find the first AES-encrypted entry: emit its full payload
// (salt || verify || ciphertext || auth) and collect every central-directory
// name (for archive-derived candidates).
static BOOL TXFindFirstAESEntry(const uint8_t *b, NSUInteger n,
                                NSData **payloadOut, NSUInteger *saltLenOut,
                                NSMutableArray<NSString *> *namesOut) {
    if (n < 22) return NO;
    NSInteger eocd = -1;
    for (NSInteger i = (NSInteger)n - 22; i >= 0; i--) {
        if (txrd32(b + i) == 0x06054b50) { eocd = i; break; }
    }
    if (eocd < 0) return NO;
    uint16_t entries = txrd16(b + eocd + 10);
    uint32_t cdSize = txrd32(b + eocd + 12);
    uint32_t cdOff = txrd32(b + eocd + 16);
    if ((NSUInteger)cdOff + cdSize > n) return NO;

    NSUInteger p = cdOff;
    for (uint16_t i = 0; i < entries; i++) {
        if (p + 46 > n || txrd32(b + p) != 0x02014b50) break;
        uint16_t flags = txrd16(b + p + 8);
        uint16_t method = txrd16(b + p + 10);
        uint16_t nameLen = txrd16(b + p + 28);
        uint16_t extraLen = txrd16(b + p + 30);
        uint16_t commentLen = txrd16(b + p + 32);
        uint32_t localOff = txrd32(b + p + 42);
        if (p + 46 + nameLen > n) break;
        NSUInteger entryPos = p;
        const uint8_t *extraPtr = b + p + 46 + nameLen;
        NSString *rawName = [[NSString alloc] initWithBytes:b + p + 46 length:nameLen encoding:NSUTF8StringEncoding];
        if (!rawName) rawName = [[NSString alloc] initWithBytes:b + p + 46 length:nameLen encoding:NSISOLatin1StringEncoding];
        if (rawName.length && namesOut) [namesOut addObject:rawName];
        p += 46 + nameLen + extraLen + commentLen;

        if ((flags & 0x1) && method == 99) {
            // walk this entry's extras for the AES field
            NSUInteger q = 0;
            while (q + 4 <= extraLen) {
                uint16_t hid = txrd16(extraPtr + q);
                uint16_t size = txrd16(extraPtr + q + 2);
                if (hid == 0x9901 && size >= 7 && q + 4 + size <= extraLen) {
                    // extra field body: [version:2][vendor:'AE':2][strength:1][method:2]
                    uint8_t strength = extraPtr[q + 4 + 4];
                    NSUInteger saltLen = (strength == 1) ? 8 : (strength == 2) ? 12 : 16;
                    uint32_t csize = txrd32(b + entryPos + 20);
                    if (localOff + 30 > n || txrd32(b + localOff) != 0x04034b50) return NO;
                    uint16_t lnameLen = txrd16(b + localOff + 26);
                    uint16_t lextraLen = txrd16(b + localOff + 28);
                    NSUInteger dataOff = localOff + 30 + lnameLen + lextraLen;
                    if (dataOff + csize > n) return NO;
                    if (payloadOut)
                        *payloadOut = [NSData dataWithBytes:b + dataOff length:csize];
                    if (saltLenOut) *saltLenOut = saltLen;
                    return YES;
                }
                q += 4 + size;
            }
        }
    }
    return NO;
}

NSString *TXZipRecoverPassword(NSData *archiveData,
                               void (^progress)(NSUInteger done, NSUInteger total, NSString *current),
                               NSString **err) {
    if (err) *err = nil;
    const uint8_t *b = archiveData.bytes;
    NSUInteger n = archiveData.length;

    NSData *payload = nil;
    NSUInteger saltLen = 0;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    if (!TXFindFirstAESEntry(b, n, &payload, &saltLen, names) || !payload) {
        if (err) *err = @"No AES-encrypted entry found in the archive";
        return nil;
    }

    // candidate generation
    NSMutableArray<NSString *> *cands = [TXZipBuiltinCandidates() mutableCopy];

    NSMutableSet<NSString *> *stems = [NSMutableSet set];
    NSMutableSet<NSString *> *uuids = [NSMutableSet set];
    for (NSString *nm in names) {
        NSString *leaf = nm.lastPathComponent;
        if (leaf.length && ![leaf hasPrefix:@"."]) [stems addObject:leaf.stringByDeletingPathExtension];
        for (NSString *part in [nm pathComponents]) {
            if (part.length == 36 && [part componentsSeparatedByString:@"-"].count == 5) [uuids addObject:part];
        }
    }
    for (NSString *s in stems) {
        if (!s.length) continue;
        [cands addObject:s];
        [cands addObject:s.lowercaseString];
        [cands addObject:[s stringByReplacingOccurrencesOfString:@"_" withString:@""]];
        [cands addObject:[[s stringByReplacingOccurrencesOfString:@"_" withString:@""] lowercaseString]];
    }
    for (NSString *u in uuids) {
        [cands addObject:u];
        [cands addObject:u.lowercaseString];
        [cands addObject:[u stringByReplacingOccurrencesOfString:@"-" withString:@""]];
        [cands addObject:[[u stringByReplacingOccurrencesOfString:@"-" withString:@""] lowercaseString]];
    }
    for (NSString *w in @[@"tendies", @"tendiex", @"191", @"nugget", @"poster", @"wallpaper"]) {
        for (NSString *x in @[@"", @"191", @"2024", @"2025", @"2026", @"233", @"114514", @"bz", @"123"]) {
            [cands addObject:[w stringByAppendingString:x]];
            [cands addObject:[x stringByAppendingString:w]];
        }
    }
    // 4-digit numbers and popular community numbers
    for (int i = 0; i <= 9999; i++) [cands addObject:[NSString stringWithFormat:@"%04d", i]];
    for (NSString *x in @[@"1145141919", @"5201314", @"1314520", @"666666", @"888888", @"20262026",
                          @"123456789", @"12345678900", @"147258369", @"987654321"])
        [cands addObject:x];

    // dedupe, keep order
    NSMutableOrderedSet *uniq = [NSMutableOrderedSet orderedSet];
    for (NSString *c in cands) if (c) [uniq addObject:c];
    NSUInteger total = uniq.count;

    for (NSUInteger i = 0; i < total; i++) {
        NSString *cand = uniq[i];
        if (progress && (i % 200 == 0 || i + 1 == total)) progress(i + 1, total, cand);
        // cheap 2-byte filter, then the definitive HMAC check
        if (TXZipTestPassword(cand, payload.bytes, payload.length, saltLen)) {
            if (TXFullConfirm(cand, payload, saltLen)) return cand;
        }
    }
    return nil;
}
