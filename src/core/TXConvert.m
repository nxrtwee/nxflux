#import "TXConvert.h"
#import "BQCore.h"
#import "TXZip.h"
#import <zlib.h>

// Minimal STORE zip writer (little-endian targets only: arm64).

static void txp16(NSMutableData *m, uint16_t v) { [m appendBytes:&v length:2]; }
static void txp32(NSMutableData *m, uint32_t v) { [m appendBytes:&v length:4]; }

static BOOL tx_junk_name(NSString *name) {
    for (NSString *c in [name pathComponents]) {
        if ([c isEqualToString:@"__MACOSX"] || [c isEqualToString:@"__MACOSXS"] ||
            [c isEqualToString:@".DS_Store"] || [c isEqualToString:@".AppleDouble"] ||
            [c hasPrefix:@"._"]) return YES;
    }
    return NO;
}

static void tx_collect(NSString *dir, NSString *prefix, NSMutableArray<NSString *> *out) {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *e in [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[]) {
        if ([e isEqualToString:@".DS_Store"]) continue;
        NSString *full = [dir stringByAppendingPathComponent:e];
        NSString *rel = prefix ? [prefix stringByAppendingPathComponent:e] : e;
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:full isDirectory:&isDir] && isDir) {
            tx_collect(full, rel, out);
        } else if (!tx_junk_name(rel)) {
            [out addObject:rel];
        }
    }
}

static BOOL tx_write_plain_zip(NSString *srcDir, NSString *outPath, NSString **err) {
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    tx_collect(srcDir, nil, files);
    [files sortUsingSelector:@selector(compare:)];
    if (!files.count) {
        if (err) *err = @"Nothing to pack";
        return NO;
    }
    if (files.count > 65535) {
        if (err) *err = @"Too many entries";
        return NO;
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableData *body = [NSMutableData data];
    NSMutableData *central = [NSMutableData data];
    uint32_t centralCount = 0;

    for (NSString *rel in files) {
        NSString *full = [srcDir stringByAppendingPathComponent:rel];
        NSData *d = [NSData dataWithContentsOfFile:full] ?: [NSData data];
        if (d.length > 0xFFFFFFFFULL) {
            if (err) *err = [NSString stringWithFormat:@"Entry too big: %@", rel];
            return NO;
        }
        uint32_t crc = (uint32_t)crc32(0, d.bytes, (uInt)d.length);
        uint32_t size = (uint32_t)d.length;
        NSData *nameData = [rel dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
        if (nameData.length > 65535) {
            if (err) *err = [NSString stringWithFormat:@"Entry name too long: %@", rel];
            return NO;
        }
        uint16_t nameLen = (uint16_t)nameData.length;
        uint32_t offset = (uint32_t)body.length;

        // local file header
        txp32(body, 0x04034b50);
        txp16(body, 20);      // version needed
        txp16(body, 0);       // flags
        txp16(body, 0);       // method: store
        txp16(body, 0);       // mod time
        txp16(body, 0);       // mod date
        txp32(body, crc);
        txp32(body, size);    // compressed
        txp32(body, size);    // uncompressed
        txp16(body, nameLen);
        txp16(body, 0);       // extra len
        [body appendData:nameData];
        [body appendData:d];

        // central directory entry
        txp32(central, 0x02014b50);
        txp16(central, 20);   // version made by
        txp16(central, 20);   // version needed
        txp16(central, 0);    // flags
        txp16(central, 0);    // method
        txp16(central, 0);    // time
        txp16(central, 0);    // date
        txp32(central, crc);
        txp32(central, size);
        txp32(central, size);
        txp16(central, nameLen);
        txp16(central, 0);    // extra
        txp16(central, 0);    // comment
        txp16(central, 0);    // disk number
        txp16(central, 0);    // internal attrs
        txp32(central, 0);    // external attrs
        txp32(central, offset);
        [central appendData:nameData];
        centralCount++;
    }

    NSMutableData *eocd = [NSMutableData data];
    txp32(eocd, 0x06054b50);
    txp16(eocd, 0);
    txp16(eocd, 0);
    txp16(eocd, centralCount);
    txp16(eocd, centralCount);
    txp32(eocd, (uint32_t)central.length);
    txp32(eocd, (uint32_t)body.length);
    txp16(eocd, 0);

    NSMutableData *all = [body mutableCopy];
    [all appendData:central];
    [all appendData:eocd];
    if (![all writeToFile:outPath atomically:YES]) {
        if (err) *err = @"Could not write output file";
        return NO;
    }
    BQLog(@"convert: packed %u file(s) -> %@", centralCount, outPath.lastPathComponent);
    return YES;
}

BOOL TXConvertToTendies(NSURL *inputURL, NSURL *outputURL, NSString **err) {
    NSData *data = [NSData dataWithContentsOfURL:inputURL];
    if (data.length < 4 || ((const uint8_t *)data.bytes)[0] != 'P' || ((const uint8_t *)data.bytes)[1] != 'K') {
        if (err) *err = [NSString stringWithFormat:@"%@ is not a zip archive", inputURL.lastPathComponent];
        return NO;
    }
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat:@"txconvert-%@", NSUUID.UUID.UUIDString]];
    NSString *zerr = nil;
    if (!BQUnzipData(data, tmp, &zerr)) {
        if (err) *err = zerr ?: @"unzip failed (wrong .tendiex password?)";
        return NO;
    }
    BOOL ok = tx_write_plain_zip(tmp, outputURL.path, err);
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
    return ok;
}
