# Third-party components

## kamui-escape (BQCore)

- Source: https://github.com/murk-sus/kamui-escape
- Files: `src/core/BQCore.h`, `src/core/BQCore.m`, `src/respring.html`
  (plus parts of the app skeleton and UI patterns)
- License: MIT — Copyright (c) kamui-escape authors
- Provides: the container-level sandbox escape
  (`libsystem_containermanager` class-7 part-directory symlink strategy),
  PosterBoard container discovery, the `.tendies` descriptor pipeline,
  MobileGestalt helpers, container browser primitives, NeoSpring respring.
- Local modifications: added `#import "TXZip.h"`, a `method == 99`
  (WinZip-AES) branch in the zip extractor, and the public `BQUnzipData`
  wrapper. Everything else is unmodified upstream code.

## AirCard (passcode theme logic)

- Source: https://github.com/madellahellbent2113/AirCard
- License: MIT — Copyright (c) 2026 Johnny Franks
- Provides: the `.passthm` filename matrix logic (locale/bold/subtext
  variants, Cyrillic keypad subtexts) and the TelephonyUI destination
  convention, reimplemented in `src/core/TXPassthm.m`.

## Other credits

- `bad_query` MCM traversal research: forcequitOS, 0xjohnny.
- NeoSpring respring technique: neonmodder123, skadz108 (via kamui-escape).
- Cowabunga ecosystem for the `.passthm` theme format.
