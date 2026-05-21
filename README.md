# LexiCore

LexiCore is an English vocabulary trainer with spaced repetition, review modes,
searchable saved words, JSON import/export, and native SwiftUI builds for iPhone
and Mac.

## Native Swift App

Open this project in Xcode:

```text
LexiCoreSwift/LexiCore.xcodeproj
```

Targets:

- `LexiCore iOS` for iPhone/iPad.
- `LexiCore Mac` for macOS.

The Swift app includes the imported `lexicore_pro_2026-05-19.json` vocabulary
set as a bundled seed file. On launch it merges those words into the local
library without deleting words that were added manually.

## Web/PWA Version

The older web version is still available in the repository root:

- `index.html`
- `manifest.webmanifest`
- `sw.js`
