# HowlSpool implementation plan

**Current milestone.** The local SwiftUI build has printer setup, a Hello World test, one active print at a time, a reusable Assets library and editable templates. The next gate is repeatable paper output from the signed app.

## Verified so far

- On 19 December 2026, the owner confirmed one clear Hello World from a Swift diagnostic on their CTP500TL. A separate Bluetooth connection stayed open for two minutes without pings. See the [Bluetooth field notes](printer.md).
- The Mac app runs under bundle ID `com.mrdemonwolf.howlspool` with the MrDemonWolf, Inc. Developer ID and Bluetooth sandbox permission. Choose installed font faces and preview the 384-dot raster before sending. [Current starters](templates.md)
- The test suite covers the known 166-frame, 9,015-byte job, malformed and fragmented replies, preview pixel agreement, font fallback, receipt amounts, photo import and template persistence. These checks use local data and no printer.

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

Save named copies, relaunch and reopen them. Test keyboard-only setup, font selection and print review, then check the transcript, status and Stop control with VoiceOver. Keep freeform blocks, more paper widths and photo tone calibration for later. [Setup and testing steps](getting-started.md)

## 3 · Optional Twitch trial

Begin with one custom Channel Points reward and manual preview and approval. Use a mock EventSub socket and recording printer to test duplicate delivery, canceled redemptions, reconnect, expired grants, throttling and abusive viewer text. Include overflow scenarios such as a large gift batch and repeated messages across restart. Make no print for stale, rejected, unknown or duplicate events.

With the owner's permission, register the public Twitch client, verify the chosen redirect and secretless refresh, and approve one real reward test. Require an awake Mac and an active listener. Introduce Bits, subscriptions, gifts and raids individually. [Event mapping and limits](twitch.md)

## Download and release gate

The workspace offers a signed local ZIP from `./script/build_and_run.sh package`. This build is for testing on the development Mac. The docs Downloads page offers the offline guide, icon kit and print samples.

For a public release, confirm support for each advertised architecture and macOS version. Build with hardened runtime and a secure timestamp, then notarize, staple and verify Gatekeeper on a clean install. Verify the Bluetooth permission prompt and a paper test from the installed bundle. [Apple's notarization instructions](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

With separate release approval, attach the DMG and checksum to an approved GitHub release. Point the docs at the actual uploaded asset, along with version, minimum OS, file size and release notes. Show the unavailable state when the asset is missing. The proposed domain is `howlspool.mrdemonwolf.dev`.

## Owner input when needed

- **Hardware check.** Access to the powered printer, compatible paper and a ruler. A photo of the model and FCC ID alone would help identify the revision.
- **Twitch trial.** Choose one reward and whether tickets should show names. Start with identities hidden and manual approval.
- **Distribution.** Approve notarization and publication separately after the paper tests.

iPhone, Android, Windows and additional printer models each need their own device proof before being advertised.
