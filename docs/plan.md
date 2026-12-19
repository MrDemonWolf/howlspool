# HowlSpool implementation plan

**Current milestone.** The local SwiftUI build has printer setup, a Hello World test, a reusable Assets library, editable templates and Twitch ticket settings. The remaining gates are repeatable paper output and live EventSub with the owner's Twitch client.

## Verified so far

- On 19 December 2026, the owner confirmed one clear Hello World from a Swift diagnostic on their CTP500TL. A separate Bluetooth connection stayed open for two minutes without pings. See the [Bluetooth field notes](printer.md).
- The Mac app runs under bundle ID `com.mrdemonwolf.howlspool` with the MrDemonWolf, Inc. Developer ID and Bluetooth sandbox permission. Choose installed font faces and preview the 384-dot raster before sending. [Current starters](templates.md)
- Tests cover the known 166-frame, 9,015-byte job, malformed and fragmented printer replies, preview pixels, font fallback, receipt amounts, local imports and older templates. Twitch tests cover all sample event and layout combinations, approval limits, message filtering and callback validation. These checks use local data.

## 1 · Prove the signed app on paper

1. Use the charged CTP500TL, regular compatible paper and a ruler. Close CorePrint on other devices. From the signed build, scan, select and approve one test print.
2. Try a second short strip after disconnect and one after a printer power cycle. Record the visible results, estimated and actual length, edge clearance, and repeat or missing output. Keep Bluetooth addresses and serial numbers out of the records.
3. Exercise unavailable Bluetooth, denied permission, a cold scan, an idle printer and Mac sleep/wake. Inspect the paper before retrying after an interrupted send. For timing regressions, verify that a late timeout cannot override completed status and that a disconnect after the first job frame leaves no automatic resend path.

**Acceptance.** Each approved send yields a single legible strip. Once a failure has interrupted output, no job starts without another explicit review and acknowledgement. The app recovers from a powered-off printer without reinstalling. Do these checks where the owner can inspect the printer.

## 2 · Validate the editor

| Template | Check on the Mac and on paper |
| --- | --- |
| Note | Select a different installed face for heading and body. Try an accent, emoji, right-to-left text and a long word. The preview and output should preserve layout or show a warning before sending. |
| Receipt | Edit rows, amount and currency. Print a short receipt with wrapped descriptions and check alignment and totals. |
| Photo with caption | Import a local photo. Compare high-contrast and dithered modes, and verify that transparent areas stay white. Start with a small image. |
| Research card | Check a source, finding, evidence and action with different text lengths. The physical strip should keep the sections easy to identify. |
| News brief | Check that a two-line serif headline stays distinct from the masthead and byline. |
| Mini invoice | Verify the visible number, date, parties, item amounts and currency total against the approved preview. |
| Custom layout | Reorder text, a divider and an image. Reopen the saved design and verify the preview matches the saved order. |

Save named copies, relaunch and reopen them. Test keyboard-only setup, font selection and print review, then check the transcript, status and Stop control with VoiceOver. Calibrate more paper widths and photo tone if hardware tests justify it. [Setup and testing steps](getting-started.md)

## 3 · Validate live Twitch

Use the offline layout picker and sample review first. The rules tests cover duplicate delivery, canceled redemptions, throttling, viewer text, a large gift batch and repeated messages across restart. A supervised account test still needs to cover the real redirect, expired grants, reconnect and notification delivery.

With the owner's permission, register the public Twitch client, verify the chosen redirect and secretless refresh, and approve one real reward test. Require an awake Mac and an active listener. Introduce Bits, subscriptions, gifts and raids individually. [Event mapping and limits](twitch.md)

## Download and release gate

The workspace offers a signed local ZIP from `./script/build_and_run.sh package`. GitHub Actions tests the app and builds guide, artwork and ad-hoc QA ZIPs. Those private workflow downloads are for testing. The docs Downloads page offers the offline guide, icon kit and print samples.

For a public release, confirm support for each advertised architecture and macOS version. Build with hardened runtime and a secure timestamp, then notarize, staple and verify Gatekeeper on a clean install. Verify the Bluetooth permission prompt and a paper test from the installed bundle. [Apple's notarization instructions](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

With separate release approval, attach the DMG and checksum to an approved GitHub release. Point the docs at the actual uploaded asset, along with version, minimum OS, file size and release notes. Show the unavailable state when the asset is missing. The proposed domain is `howlspool.mrdemonwolf.dev`.

## Owner input when needed

- **Hardware check.** Access to the powered printer, compatible paper and a ruler. A photo of the model and FCC ID alone would help identify the revision.
- **Twitch trial.** Choose one reward and whether tickets should show names. Start with identities hidden and manual approval.
- **Distribution.** Approve notarization and publication separately after the paper tests.

iPhone, Android, Windows and additional printer models each need their own device proof before being advertised.
