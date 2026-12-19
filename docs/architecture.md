# Architecture and design

**One native Mac app owns the printer.** HowlSpool uses Swift 6, SwiftUI and Apple frameworks. The Mac is the first target because a MacBook Pro produced the known CTP500TL print. The local signed app is ready for repeatability tests.

## Repository layout

```text
howlspool/
├── README.md                     now · entry point and local commands
├── package.json                  now · Bun workspace and docs scripts
├── docs/                         now · guides, evidence, decisions and tests
├── assets/                       now · layered icon, logos and test strips
├── apps/
│   ├── docs/                     now · static site and local downloads
│   ├── native/                   now · Xcode project and SwiftUI app
│   │   ├── HowlSpool/            UI, printer, layout and local templates
│   │   └── HowlSpoolTests/       protocol, rendering and storage checks
│   └── web/                      only for a distinct browser workflow
├── packages/                     only when code has multiple consumers
└── script/                       build, run, test and package
```

The current [Better-T-Stack structure](https://better-t-stack.dev/docs/project-structure) separates apps and packages. Its [CLI](https://better-t-stack.dev/docs/cli/options) mobile options target React Native. Running the generator would add configuration without improving this Swift project. Use its layout with [Bun workspaces](https://bun.com/docs/pm/workspaces), TypeScript and [Bun Markdown](https://bun.com/docs/runtime/markdown) for the actual docs consumer. The site renders the Markdown above without a server at runtime. No empty apps, shared configuration package, Turbo, account system, database, cloud print service or analytics.

If a second Apple target needs the same code, start with shared target membership. Extract a local Swift package under `packages/` when it has two consumers. A later Windows or Android implementation can share documented byte vectors and test images without a cross-language runtime. Consider `apps/web` only for something the docs cannot do, such as a validated browser editor.

## What to borrow from WolfWave

[WolfWave at d224f1d](https://github.com/MrDemonWolf/wolfwave/tree/d224f1d2d3f33ca947136ad34c168eb0b9488edb) separates the Swift app from its docs, keeps [editable icon artwork](https://github.com/MrDemonWolf/wolfwave/tree/d224f1d2d3f33ca947136ad34c168eb0b9488edb/apps/native/WolfWave/Resources/AppIcon.icon) and gives downloads a [dedicated page](https://github.com/MrDemonWolf/wolfwave/tree/d224f1d2d3f33ca947136ad34c168eb0b9488edb/apps/docs/app/%28home%29/download). Adopt those conventions, plain-language setup, troubleshooting and a single release source. WolfWave's Next.js/Fumadocs search, Sparkle feed, Homebrew cask, nightlies and other apps can wait until HowlSpool has the audience and release process to justify them. Keep project credentials and product identities separate.

## How a print moves through the app

```text
Manual fields, local artwork or an approved Twitch ticket
  → validated template and local image data
  → measured text and image layout at the printer's dot width
  → immutable monochrome raster used for preview and output
  → one active job → CTP500TL encoder → BLE → paper
```

- **App and UI.** One SwiftUI window with a template sidebar, editor and paper preview. The app owns printer state on the main actor. The build targets macOS 14. The oldest supported installation still needs a hands-on check.
- **Printer.** Core Bluetooth runs on the main queue with one active attempt. The app scans, connects on demand, verifies characteristics, subscribes, checks status, sends bounded frames and asks for status again. Both host and device flow control can pause sending. A partial failure stops the job and requires the operator to check the paper before another approval. [Bluetooth field notes](printer.md)
- **Layout.** Core Text and Core Graphics measure and render the template. The editor renders in the background and discards stale results. The preview and print share a frozen 384-dot raster. Image I/O normalizes imported photos to a small grayscale asset.
- **Storage.** The app saves Codable templates as versioned JSON using atomic replacement in the app container. If the library cannot load, the original remains on disk and saving is paused. Printer selection and Twitch rules stay in local preferences. Authorized Twitch tokens go in the Mac Keychain.
- **Device variation.** Keep row width, bit order, status and framing in the CTP500TL encoder. The layout engine needs printable dimensions only. Add a second encoder after another device passes its own paper test. Skip a plugin system.

The signed target has Bluetooth and read-only access for user-selected photos. Twitch uses outgoing network access and opens a short-lived loopback listener during sign-in. The local build uses `com.mrdemonwolf.howlspool` and the MrDemonWolf, Inc. Developer ID. Secure timestamping and notarization are release steps. [Apple's Bluetooth entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth)

## Editor and preview

**Current build.** Setup, test print and structured starter layouts. Custom Layout adds reordered text, divider and image blocks. Receipts and invoices use integer minor units and wrap descriptions beside a fixed amount column. Save a named local copy from the editor header. [Template gallery](templates.md)

**Fonts.** Choose an installed face for the heading and body, including bold and italic faces. Size and line spacing use dots. Templates store each face's PostScript name. The preview warns when a face or glyph needs substitution. [Compare four faces](getting-started.md#compare-typefaces)

**Paper.** The app uses 384 dots with provisional 16-dot side insets, a 448-row content cap and a fixed 96-row feed. Review shows the estimated length including feed. The preview stays black on white. Photo mode offers high contrast or dithering. Check placement and legibility on paper before relying on a dense or long print.

**Artwork.** Built-in stamps and imported PNG, JPEG and HEIC files share one picker. Normalize imports once and store the grayscale copies in the local app container. Saved templates take their own image snapshot. A template remains printable after its artwork is removed from the library.

**Twitch tickets.** The EventSub client accepts only configured event subscriptions. The queue sanitizes viewer text, limits intake and requires approval. Sample previews use local data. Live print approval sends the frozen raster for one copy through the same printer controller as a manual layout. [Twitch setup and limits](twitch.md)

## Desktop, mobile and accessibility

The Mac window uses a fixed sidebar with separate editor and preview panes. Narrow windows put the editor and preview in tabs. Preview Only frees the content width for the paper, and Fit and 2× control how the dots display. Command-P opens review. Block move buttons work by keyboard. For a future iPhone app, use separate edit and preview views and foreground printing.

Apply [SwiftUI accessibility](https://developer.apple.com/documentation/swiftui/view-accessibility) to the actual text and field order. Expose a readable transcript, image descriptions and estimated length alongside the pixels. Respect text scaling, contrast and reduced motion without changing the print layout. Test VoiceOver, keyboard-only operation and non-color error cues.

**MrDemonWolf identity.** Use navy `#091533` and cyan `#0FACED` from the official app. At 6.98:1 together they work for text. White on cyan is only 2.58:1. Use navy labels on cyan, native semantic colors for app surfaces, Montserrat and Roboto for the docs and a monochrome paw receipt for print. The [Icon Composer](https://developer.apple.com/icon-composer/) source separates housing, paper and ink. Keep the product symbol distinct from the company mascot.

References and the WolfWave checkout were reviewed on 19 December 2026.
