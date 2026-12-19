# HowlSpool for Mac · distribution review

**Recommendation as of 19 December 2026.** Prepare the editor and CTP500TL printer for the Mac App Store first. Bluetooth is a supported sandbox capability. Apple can handle installation and updates. Keep the live Twitch integration in private testing while the service and paper-use questions below remain open. The current development build still includes Twitch. No build has been submitted.

## Distribution choices

| Route | What it takes | Updates |
| --- | --- | --- |
| Mac App Store | A self-contained, sandboxed app, Store signing, App Store Connect and review. Apple hosts the download. | Apple only. [Guideline 2.4.5(vii)](https://developer.apple.com/app-store/review/guidelines/#hardware-compatibility) excludes Sparkle from this build. |
| TestFlight | A beta uploaded through App Store Connect. External testing can require beta review. Builds expire after 90 days. [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) | TestFlight handles betas. |
| Direct download | [Developer ID](https://developer.apple.com/macos/distribution/), hardened runtime, secure timestamp, signed disk image and [notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Staple the ticket and verify a quarantined download with Gatekeeper on a clean Mac. | A manual download works. Add Sparkle if this becomes a supported channel. |
| Homebrew | Optional installer for the direct artifact. Provide a stable download, version and SHA-256. A [company tap](https://docs.brew.sh/How-to-Create-and-Maintain-a-Tap) can precede consideration for the [official cask repository](https://docs.brew.sh/Acceptable-Casks). | Use the [auto_updates flag](https://docs.brew.sh/Cask-Cookbook) if the app installs its own updates. |

Supporting both Store and direct downloads means testing two signed products. Keep Sparkle, its helpers, feed keys and update menus entirely out of Store archives. For direct releases, use a [signed HTTPS feed](https://sparkle-project.org/documentation/), keep the private key outside Git, and enable Sparkle's [sandboxed installer service](https://sparkle-project.org/documentation/sandboxing/). Check nested signatures and test an upgrade that preserves templates, assets and printer preferences. A private CI artifact with a retention deadline cannot serve as the public feed.

## App Store readiness

These findings apply to the source and a local Developer ID archive. **Pass** refers to the check described. Apple makes the review decision. Section numbers refer to the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

| Result | Check | Evidence and minimum next step |
| --- | --- | --- |
| **Fail** | Contact and privacy, 1.5 and 5.1.1 | No in-app support or policy link. Supply working, approved public URLs, add them to the app and Store listing, and document transfers, retention, deletion and withdrawal. Match [privacy answers](https://developer.apple.com/app-store/app-privacy-details/) to the actual build. |
| **Fail** | Submission package, 2.1 and 2.4.5 | The local ZIP disables secure timestamping and the QA build is ad hoc. Neither is a Store submission. Confirm the explicit app ID, team and [Store provisioning](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile/). Archive using the Store workflow and validate in Xcode. |
| **Fail** | Hardware review, 2.1 | Prepare the physical demonstration below. The owner reported successful paper output, including a job where the app missed the final status. Verify repeatability on the submission build. |
| **Fail with live Twitch** | Account access, 2.1 and 5.1.1(v) | Requiring a reviewer to create a developer client is impractical. Provide a dedicated public client and working review access. Current Unlink deletes local credentials only. Add [Twitch token revocation](https://dev.twitch.tv/docs/authentication/revoke-tokens/) and handle offline failure clearly. |
| **Unknown** | Viewer content, 1.2 and 5.2.2 | A private approval queue differs from public chat, but optional names and messages raise moderation and content rights questions. Text length checks and Reject do not provide filtering, reporting, blocking and a response process. Resolve applicability before including live content. |
| **Unknown** | Reliability and accessibility, 2.1 and 2.5.5 | Check minimum macOS 14 and current macOS, VoiceOver, keyboard navigation, permission denial, power cycling and ambiguous completion. Test IPv6-only service access including the Twitch localhost callback if present. A universal compile does not prove Intel hardware support. |
| **Unknown** | Metadata and rights, 2.3 and 5.2 | Check the record, screenshots, age rating, support contact, territories, version, [export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance) and third-party permissions. Describe only the tested profile. Avoid implying Core or Twitch endorsement. |
| **Pass** | Sandbox and public interfaces, 2.4.5 and 2.5.1 | Verified the sandbox, [Bluetooth entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth), user-selected read access, usage string, hardened runtime and absence of an updater in the signed local bundle. The app uses Core Bluetooth without a driver. |
| **Pass** | Utility, login and purchases, 4.2, 4.8 and 3.1.1 | Editing, saving and previewing work locally without an account. Twitch grants optional channel access, with no HowlSpool account creation, checkout, paid unlock, ads or regulated service. Revisit if that model changes. |

The local archive uses **com.mrdemonwolf.howlspool** and the MrDemonWolf, Inc. team. It includes the MIT notice and an [app-only UserDefaults declaration](https://developer.apple.com/documentation/technotes/tn3183-adding-required-reason-api-entries-to-your-privacy-manifest). A manifest cannot replace the public policy. MIT permits commercial distribution with the notice retained. Review [Apple's open-source and hardware terms](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/), artwork rights and the [MIT terms](https://opensource.org/license/mit) for each binary.

## Hardware demonstration and review notes

Apple's [MFi FAQ](https://mfi.apple.com/en/faqs) excludes ordinary Core Bluetooth BLE accessories from the MFi requirement. Disclose **Core Innovations CTP500TL** and **Bluetooth Low Energy** to Apple. Follow [Apple's hardware instructions](https://developer.apple.com/help/app-review/before-submitting-for-review/complete-review). Film the Mac and printer together with a camera. Show scan, selection, connection, one approved print and readable paper. Omit identifiers, viewers and credentials. Apple can request hardware access or a sample.

These draft notes assume the printer-only build has passed the physical checks.

> HowlSpool designs short monochrome thermal prints. Choose Note, edit the text and inspect the preview without signing in. For physical printing, power on a Core Innovations CTP500TL and disconnect other printer apps. Open Printer Setup, allow Bluetooth, scan and select the printer. Choose Review Test Print and Print One Copy. The app connects via Core Bluetooth over BLE for the job and then disconnects. A blinking green light between jobs is expected.

Include actual device and OS versions tested, the video, support details and any required review access in Apple's private review fields. If Twitch is omitted, remove its screens, live code and unneeded network entitlements from that product. Never hide a feature just for review.

## Twitch and physical prints

These constraints follow the integration across distribution channels. The [Twitch Developer Services Agreement](https://legal.twitch.com/en/legal/developer-agreement/) restricts storage and redistribution and requires deletion on specified events including authorization withdrawal. Review the local duplicate ledger on unlink, revocation and scope reduction. Age checks during intake do not erase stored IDs while the app is closed. Printed messages cannot be recalled electronically.

1. Keep viewer names and messages off. Use synthetic tickets for tests. Start with a broadcaster's own preset or artwork for a private on-stream reaction. Seek clarification before promising durable copies of API content or handing them to others.
2. Never sell or mail a physical strip in exchange for [Bits](https://legal.twitch.com/en/legal/bits-acceptable-use/) or [Channel Points](https://legal.twitch.com/en/legal/channel-points-acceptable-use-policy/). An on-stream reaction is a lower-risk design. The policies do not explicitly approve this printer workflow.
3. Before enabling live events publicly, verify [registration](https://dev.twitch.tv/docs/authentication/register-app/), broadcaster consent, review access, [hourly validation](https://dev.twitch.tv/docs/authentication/validate-tokens/), revocation, data removal, and a real approved event. [Twitch implementation notes](twitch.md)

All linked rules were reviewed on 19 December 2026. Recheck them against the release candidate. No App Store Connect record, production public download, live Twitch grant or public release was verified.
