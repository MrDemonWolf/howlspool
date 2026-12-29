# HowlSpool implementation plan

**Current milestone.** The local SwiftUI build has printer setup, a Hello World test, a reusable Assets library, editable templates and Twitch ticket settings. The remaining gates are repeatable paper output and live EventSub with the owner's Twitch client.

## Verified so far

- On 19 December 2026, the owner confirmed one clear Hello World from a Swift diagnostic on their CTP500TL. A separate Bluetooth connection stayed open for two minutes without pings. The owner also confirmed that an app job printed correctly despite a missing final status reply. See the [Bluetooth field notes](printer.md).
- On 29 December, the updated printer controller completed a paperless status and device version check on the saved CTP500TL. Its Bluetooth services did not expose a verified battery percentage. [Device readings](printer.md#printer-readouts)
- The Mac app runs under bundle ID `com.mrdemonwolf.howlspool` with the MrDemonWolf, Inc. Developer ID and Bluetooth sandbox permission. Choose installed font faces and preview the 384-dot raster before sending. [Current starters](templates.md)
- Tests cover the known 166-frame, 9,015-byte job, malformed and fragmented printer replies, preview pixels, font fallback, receipt amounts, local imports and older templates. Twitch tests cover all sample event and layout combinations, approval limits, message filtering and activation URL validation. These checks use local data.
- In an isolated Mac build, switching news styles changed the live preview. Changing the 12 mm tear setting to 8 mm reduced the estimated strip length by 4 mm. Moving between review and printer selection kept the draft and settings. The Hello World and Twitch sample previews opened without a printer or a Twitch account.

## 1 · Prove the signed app on paper

1. Use the charged CTP500TL, regular compatible paper and a ruler. Close CorePrint on other devices. From the signed build, scan, select and approve one test print.
2. With the green light blinking after the first job, run **Check Connection** and verify the paper stays still. Try a second short strip after disconnect and one after a printer power cycle. Record the visible results, estimated and actual length, edge clearance, and repeat or missing output. Keep Bluetooth addresses and serial numbers out of the records.
3. Exercise unavailable Bluetooth, denied permission, a cold scan and an idle printer. Check that closing the window or putting the Mac to sleep stops new writes and waking does not resume an interrupted strip. Inspect the paper before retrying. Verify that a late timeout cannot override completed status and that a disconnect after the first job frame leaves no automatic resend path.

**Acceptance.** Each approved send yields a single legible strip. Once a failure has interrupted output, no job starts without another explicit review and acknowledgement. The app recovers from a powered-off printer without reinstalling. Do these checks where the owner can inspect the printer.

## 2 · Validate the editor

| Template | Check on the Mac and on paper |
| --- | --- |
| Note | Select a different installed face for heading and body. Try an accent, emoji, right-to-left text and a long word. The preview and output should preserve layout or show a warning before sending. |
| Receipt | Edit rows, amount and currency. Print a short receipt with wrapped descriptions and check alignment and totals. |
| Photo with caption | Import a local photo. Compare high-contrast and dithered modes, and verify that transparent areas stay white. Start with a small image. |
| News brief | Check that a two-line serif headline stays distinct from the masthead and byline. |
| Mini invoice | Verify the visible number, date, parties, item amounts and currency total against the approved preview. |
| Custom layout | Reorder text, a divider and an image. Reopen the saved design and verify the preview matches the saved order. |

Test one control at a time. Compare the three software tones with the same short photo and measure side and vertical padding. Verify that shorter feed still clears the tear edge before using it for regular prints. With the same layout, compare Normal and Slower Bluetooth pacing for missing lines. Keep the normal motor and energy commands fixed.

Save named copies, relaunch and reopen them. Test keyboard-only setup, font selection and print review, then check the transcript, status and Stop control with VoiceOver. Calibrate more paper widths and photo tone if hardware tests justify it. [Setup and testing steps](getting-started.md)

## 3 · Validate live Twitch

Use the offline layout picker and sample review first. The rules tests cover duplicate delivery, canceled redemptions, throttling, viewer text, a large gift batch and repeated messages across restart. A supervised account test still needs to cover device-code consent, expired grants, reconnect and notification delivery.

The [public Twitch client](twitch.md#bundle-the-public-client-id) is registered. With the owner’s permission, verify device-code approval and public-client refresh, then approve one real reward test. Require an awake Mac and an active listener. Introduce Bits, subscriptions, gifts and raids individually. [Event mapping and limits](twitch.md)

## Download and release gate

The workspace offers a signed local ZIP from `./script/build_and_run.sh package`. GitHub Actions tests the app and verifies an ad hoc QA ZIP on the runner. GitHub Pages hosts the [website](https://mrdemonwolf.github.io/howlspool/), [guides](https://mrdemonwolf.github.io/howlspool/docs/), artwork and print samples. CI does not upload app builds.

The [direct download workflow](distribution.md#direct-download-workflow) checks a clean disk image. The local signing command stops before Apple submission. A tagged, reviewed build can go through notarization and into an unpublished draft after owner approval.

Read the [Mac distribution review](distribution.md) before choosing a channel. The recommended first submission is a standalone editor and Bluetooth printer app. Keep the full Twitch integration in private testing until its data handling and paper use are resolved. The current development build still includes Twitch.

Confirm each advertised architecture and macOS version. Verify Bluetooth permission and a paper test from the installed candidate. Only point the downloads page to a verified, approved Store listing or public artifact.

## Owner input when needed

- **Hardware check.** Access to the powered printer, compatible paper and a ruler. A photo of the model and FCC ID alone would help identify the revision.
- **Twitch trial.** Choose one reward and whether tickets should show names. Start with identities hidden and manual approval.
- **Distribution.** Choose the first channel after the paper tests. App Store Connect setup, external testing, notarization and publication require separate approval.

iPhone, Android, Windows and additional printer models each need their own device proof before being advertised.
