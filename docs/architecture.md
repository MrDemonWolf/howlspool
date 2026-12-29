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

The signed target has Bluetooth and read-only access for user-selected photos. Twitch uses outgoing network access for device-code sign-in and EventSub. The local build uses `com.mrdemonwolf.howlspool` and the MrDemonWolf, Inc. Developer ID. Secure timestamps and notarization apply to direct downloads. Store distribution uses App Store Connect and Apple-managed updates. [Apple's Bluetooth entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth) · [Distribution review](distribution.md)

## Editor and preview

**Current build.** Setup, test print and structured starter layouts. Custom Layout adds reordered text, divider and image blocks. Receipts and invoices use integer minor units and wrap descriptions beside a fixed amount column. Save a named local copy from the editor header. [Template gallery](templates.md)

**Fonts.** Choose an installed face for the heading and body, including bold and italic faces. Size and line spacing use dots. Templates store each face's PostScript name. The preview warns when a face or glyph needs substitution. [Compare four faces](getting-started.md#compare-typefaces)

**Paper.** Each 384-dot row is 48 bytes. Templates default to 16 dots on each side and 14 at each end. Both controls allow 0–48 dots per edge. The 448-row content cap includes that padding. Review shows the design plus 64, 80 or 96 blank rows for tearing. The last option matches the first physical test. Photo mode offers high contrast or dithering. Darkness changes which gray pixels become black. [Print controls](getting-started.md#adjust-the-strip)

**Artwork.** Built-in stamps and imported PNG, JPEG and HEIC files share one picker. Normalize imports once and store the grayscale copies in the local app container. Saved templates take their own image snapshot. A template remains printable after its artwork is removed from the library.

**Twitch tickets.** The EventSub client accepts only configured event subscriptions. The queue sanitizes viewer text, limits intake and requires approval. Sample previews use local data. Live print approval sends the frozen raster for one copy through the same printer controller as a manual layout. [Twitch setup and limits](twitch.md)

## Desktop, mobile and accessibility

The Mac window uses a SwiftUI split view with separate [sidebar sections](https://developer.apple.com/design/human-interface-guidelines/sidebars) for templates, tools and saved work. As in [WolfWave's settings](https://github.com/MrDemonWolf/wolfwave/blob/d224f1d2d3f33ca947136ad34c168eb0b9488edb/apps/native/WolfWave/Views/SettingsView.swift#L185-L253), the list and column share a width, and one toggle lives in the detail toolbar so it remains visible during collapse. HowlSpool uses 224 points. **Printer Setup** stays below the list. Active print controls remain in the main pane with the sidebar hidden.

Twitch Connection and Printer Setup share native SwiftUI cards and status badges based on [WolfWave’s settings components](https://github.com/MrDemonWolf/wolfwave/tree/d224f1d2d3f33ca947136ad34c168eb0b9488edb/design-system/components). Action labels reserve room for their longest state so the same buttons stay under the pointer. Printer discovery uses a scrollable device list with a fixed footprint. Twitch sign-in places the activation code and setup details below the main action.

The sidebar keeps Note, Receipt and Photo visible. [Disclosure controls](https://developer.apple.com/design/human-interface-guidelines/disclosure-controls) reveal the remaining print types, device details and Bluetooth pacing. Each print type offers three starting layouts in the toolbar. The template library keeps unsaved drafts in memory by layout ID. The editor renders immediately on selection, waits 120 ms after subsequent edits and discards stale results. A successful save clears the source draft. A failed save keeps it. The window tracks the next Twitch approval expiry, so navigating away from Twitch leaves the queue and badge current without idle polling.

The editor borrows the separation of writing and formatting from [Pages](https://support.apple.com/en-ca/guide/pages/tan0870f78aa/mac). **Edit**, **Format** and **Preview** share a fixed toolbar with saving and print review. The workspace remembers the selected mode when you switch or save templates. At 680 points or wider, Edit and Format show the paper alongside the editor. Preview gives the paper the full pane at any width. The paper automatically fits the available width without changing the print.

As in the [Mac print dialog](https://support.apple.com/en-gb/guide/mac-help/mh35838/mac), Command-P opens a preview with settings. Printer selection returns to that review. Only **Print One Copy** authorizes output. Block move buttons work by keyboard. For a future iPhone app, use separate edit and preview views and foreground printing.

Apply [SwiftUI accessibility](https://developer.apple.com/documentation/swiftui/view-accessibility) to the actual text and field order. Expose a readable transcript, image descriptions and estimated length alongside the pixels. Respect text scaling, contrast and reduced motion without changing the print layout. Test VoiceOver, keyboard-only operation and non-color error cues.

**MrDemonWolf identity.** Use navy `#091533` and cyan `#0FACED` from the official app. At 6.98:1 together they work for text. White on cyan is only 2.58:1. Use navy labels on cyan, native semantic colors for app surfaces, Montserrat and Roboto for the docs and a monochrome paw receipt for print. The [Icon Composer](https://developer.apple.com/icon-composer/) source separates housing, paper and ink. Keep the product symbol distinct from the company mascot.

References and the WolfWave checkout were reviewed on 19 December 2026.
