# HowlSpool research

**Start on macOS with Swift, SwiftUI and Core Bluetooth.** A MacBook Pro sent a short raster print directly to the owner's CTP500TL. The owner confirmed one clear Hello World on paper. That gives us a real path to a desktop editor and, later, a local Twitch listener. Reliability testing comes first.

Research and hardware observations are dated **19 December 2026**. All linked sources were checked on that date. High confidence means direct observation or first-party documentation for the stated scope. Medium means related hardware, third-party evidence or a documented platform capability without a print on this unit. Open questions need more evidence.

## Identify the hardware

| Finding | Evidence and confidence |
| --- | --- |
| Model and maker | **High for the filing.** The [2025 model declaration](https://device.report/m/c702a60598c03940fe85c9f207aac04c96840510e9f228643dceb1c0644228a5) names CTP500TL. Core Innovations is the brand, DP Audio Video LLC the [FCC applicant](https://fccid.io/2AVRVCTP5001), and the [factory report](https://device.report/m/81cfa11511424ad8f31194adf162311deae37765e33c9f8cce59f3b4b2a348cf) lists Sobetter Binh Duong Trading Manufacture Company Limited in Vietnam. Confirm the individual label before assigning the FCC ID. |
| Family | The July 2025 declaration under `2AVRVCTP5001` groups TL with WH, PR, TD, BL, SB, PN, BR, SM, CK, FL, CH and CTP520WH/PN for board, structure and circuits. [Radio testing](https://fccid.io/2AVRVCTP5001/Test-Report/DSS-TEST-REPORT-P1-8462087) used CTP500BR. The [2023 filing](https://fcc.report/FCC-ID/2AVRVCTP500/6914964.pdf) omitted TL. **Open** for firmware equivalence or any second printer. |
| Specs | [Core's CTP500 page](https://www.coreinnovationsinc.com/product/ctp500/) and [2025 manual](https://fccid.io/2AVRVCTP5001/User-Manual/UM-8462083) describe black thermal output, 200 dpi, Bluetooth 5.3, USB-C charging, 1,200 mAh and 3.4 × 3.3 × 1.6 inches. Up to 1.5 hours is a vendor claim. **High** for published specs. |
| Media | [CTP500PW refills](https://www.coreinnovationsinc.com/product/ctp500pw/) list 2.18 in (55.4 mm) wide, three adhesive and two plain rolls. **High** for media width and the tested 384-dot row format. **Medium** for approximately 48.8 mm of print at nominal 200 dpi. Measure actual margins, feed and maximum roll diameter. Never derive line width from the full paper width. |
| Companion | **High.** Current [CorePrint support](https://www.coreinnovationsinc.com/drivers/) links [iOS](https://apps.apple.com/us/app/coreprint/id6745878149) and [Android](https://play.google.com/store/apps/details?id=com.coreprint). Use the app requirements (iOS 11+, Android 7+ on the support page) over older box figures. Only one active device is supported. Sharing CorePrint with the CTP100LG, shipping printers or CPLM10 establishes no shared protocol. |

The [2025 exhibit index](https://fccid.io/2AVRVCTP5001) is an alternate way to locate the model letter, test reports and manual if a mirror blocks direct links. For the older family, see [Model Difference in the 2023 exhibits](https://fccid.io/2AVRVCTP500). The [CorePrint App Store listing](https://apps.apple.com/us/app/coreprint/id6745878149) also lists macOS 11+ with Apple silicon. We haven't tested that app on this Mac.

### What is the printer API?

**High for this unit.** [The working path](printer.md) is BLE. Look for AF30 in advertising, discover AE30 after connecting, subscribe to AE02 and send framed binary images to AE01. The Mac creates all pixels, including fonts. The serial port did not reply to status probes. Other CTP500 models have conflicting [serial](https://thirtythreedown.com/2025/11/02/pc-app-for-walmart-thermal-printer/) and [BLE UART](https://github.com/unxmaal/ctp500-macos-cli) reports. Both are useful warnings against choosing a driver by color or name.

**Open.** We found no public CTP500TL developer SDK, vendor command specification, AirPrint, IPP, USB printing support or desktop driver in the product page, manual or [support catalog](https://www.coreinnovationsinc.com/drivers/). Core says the CTP500 needs no driver. The listed computer drivers target shipping printers. [Vendor support](https://www.coreinnovationsinc.com/support/) could clarify a developer agreement, profile revisions, safe continuous duty and status flags. No inquiry was sent.

## Platform choice

| Platform | Practical route and limit | Confidence |
| --- | --- | --- |
| macOS | SwiftUI, [Core Bluetooth](https://developer.apple.com/documentation/corebluetooth), Core Text and Core Graphics. One local editor and queue can stay running while streaming. Verify permission and [App Sandbox](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth) in a packaged build. [Classic RFCOMM](https://developer.apple.com/documentation/iobluetooth/iobluetoothdevice) is an alternate for other hardware only. | **High** for one direct print |
| iPhone and iPad | Reuse the BLE protocol and renderer. Test in the foreground on real hardware. [Background Bluetooth](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/CoreBluetoothBackgroundProcessingForIOSApps/PerformingTasksWhileYourAppIsInTheBackground.html) can wake apps for specific events. It cannot guarantee a continuous Twitch session. Do not depend on generic serial sockets or assume an [MFi accessory](https://developer.apple.com/documentation/externalaccessory). | **Medium**, next choice |
| Android | Native Kotlin [GATT](https://developer.android.com/develop/connectivity/bluetooth/ble/connect-gatt-server), or an Expo development build. Request [Scan and Connect](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions) at runtime on Android 12+, handle older location rules and [background limits](https://developer.android.com/develop/connectivity/bluetooth/ble/background). [RFCOMM](https://developer.android.com/develop/connectivity/bluetooth/connect-bluetooth-devices) needs a matching service. | **Medium** |
| Windows | C# with [WinRT GATT](https://learn.microsoft.com/en-us/windows/apps/develop/devices-sensors/gatt-client), notifications and the packaged Bluetooth capability. Desktop stream host candidate. [RFCOMM](https://learn.microsoft.com/en-us/windows/uwp/devices-sensors/send-or-receive-files-with-rfcomm) or a paired COM port still needs protocol proof. | **Medium** |
| Web | [Web Bluetooth](https://developer.chrome.com/docs/capabilities/bluetooth) on supported Chromium hosts needs a secure context, user gesture, chooser and access to AE30 even when AF30 is advertised. [Safari and Firefox coverage](https://caniuse.com/web-bluetooth) is insufficient. [Desktop Web Serial](https://developer.chrome.com/blog/serial-over-bluetooth/) covers paired Classic devices only. Tabs can sleep or close. | **Low** for a primary print host |

## Products and tools worth learning from

- **CorePrint and [Phomemo](https://phomemo.com/pages/app)** put device selection and image printing together on mobile. Keep a simple first print. Their vendor apps and templates stay separate from HowlSpool.
- **[Brother P-touch Editor](https://www.brother-usa.com/apps/label-makers-printers/ptouch-label-editor-software)** illustrates reusable label designs, typography and image import. [Receipt.js Designer](https://github.com/receiptline/receiptjs-designer) pairs editing and narrow paper preview. Start with ordered blocks and one paper width.
- **[Streamer.bot](https://docs.streamer.bot/faq/fulfill-cancel-cpr)** highlights how reward ownership affects refunds. [Twitch Stream Receipts](https://github.com/jeroenvanwissen/twitch-stream-receipts) demonstrates template fields, gift aggregation and mock printing. Avoid copying its DYMO-specific XML, token storage and avatar fetching.

### Reuse and maintenance

Dates below show the latest default-branch commits observed on 19 December 2026. These indicate activity only. Licenses describe the code reviewed. No third-party printer library was installed.

| Candidate | License · last commit | Use or limitation |
| --- | --- | --- |
| [CTP500 Print Server](https://github.com/jamesccupps/CTP500-Print-Server) | MIT · 2026-12-01 | Closest match for our packet framing, Linux/Pi and Python. Its server and automatic fallback are unnecessary here. |
| [TiMini Print Community](https://github.com/Dejniel/TiMini-Print) | Apache-2.0 · 2026-12-18 | Mac, Windows and Linux. Useful profile catalog. Distinguish its “tiny” and “instaprint_core” families. |
| [Cat-Printer](https://github.com/NaitLee/Cat-Printer) | GPL-3.0-or-later · 2026-07-25 | Related BLE printers across desktop and Android. Protocol reference only. No claim of identical models. |
| [CTP500 / S1](https://github.com/caraesten/re-ctp500-s1) · [Mac CLI](https://github.com/unxmaal/ctp500-macos-cli) | No project license found · 2026-11-28 / 2025-11-30 | Rust with Swift/Kotlin examples and a Python Mac path. Different printer profile. Do not vendor. |
| [Bleak](https://github.com/hbldh/bleak) | MIT · 2026-12-17 | Python GATT diagnostics on Mac, Windows and Linux. Swift already reached the device directly. |
| [Expo](https://github.com/expo/expo) and [React Native](https://github.com/facebook/react-native) | MIT · both 2026-12-19 | Share a TypeScript editor on iOS and Android. A native BLE module and per-platform permission and throughput tests remain necessary. Expo Go cannot load an arbitrary native module. |
| [React Native BLE Manager](https://github.com/innoveit/react-native-ble-manager) · [BLE PLX](https://github.com/dotintent/react-native-ble-plx) | Apache-2.0 · 2026-12-11 / 2026-03-09 | iOS and Android BLE. [Expo requires a native development build](https://docs.expo.dev/workflow/customizing/). Confirm SDK compatibility and write pacing if mobile parity becomes the priority. |
| [Electron](https://github.com/electron/electron) | MIT · 2026-12-18 | Desktop JavaScript on Mac, Windows and Linux. [Web Bluetooth](https://www.electronjs.org/docs/latest/tutorial/devices) needs an explicit picker handler. Test a full strip on each OS before switching stacks. |
| [Tauri](https://github.com/tauri-apps/tauri) | MIT or Apache-2.0 · 2026-12-19 | Desktop UI with the [system webview and Rust](https://v2.tauri.app/concept/architecture/). Plan a native BLE bridge on Mac. More languages and boundaries for one proven device. |
| [ReceiptLine](https://github.com/receiptline/receiptline) | Apache-2.0 · 2026-07-31 | Node.js receipt layout and SVG. Useful column ideas. Its printer commands do not match the tested profile. |
| [Twitch Stream Receipts](https://github.com/jeroenvanwissen/twitch-stream-receipts/blob/main/package.json) · [Twurple](https://github.com/twurple/twurple) | ISC declared · 2025-12-09 / MIT · 2026-09-13 | TypeScript and DYMO example, plus EventSub libraries. Direct Swift networking avoids a second runtime. |

**Decision.** Keep the first Mac app native. A browser shell would still need reliable Bluetooth access, and a Python bridge adds a second process. Reconsider Expo for a real two-platform mobile requirement or a Windows client for a Windows-based stream. See the [architecture](architecture.md), [Twitch rules](twitch.md) and [phased plan](plan.md).
