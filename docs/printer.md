# CTP500TL Bluetooth field notes

**A MacBook Pro printed Hello World once, clearly.** The owner confirmed the paper output on 19 December 2026. This proves one short raster job from a diagnostic on the owner-identified Core Innovations CTP500TL. The signed HowlSpool build now uses that profile. The [plan](plan.md) tracks repeatability and paper checks for the app.

![Recreated digital test strip reading Hello World in Helvetica Bold](../assets/hello-world.png)

This is a reconstruction from the same Swift drawing instructions. It matched the test's 384 × 64 dimensions and 4,182 black dots. No photo or byte capture of the original job was retained.

## What worked

| Step | Evidence from this Mac |
| --- | --- |
| Host | Apple silicon MacBook Pro, macOS 27.0.1, Swift 6.4.4. One-off command-line test using Core Bluetooth, Core Text and Core Graphics. No driver install. |
| Pairing | The owner paired in macOS. A `Mini Printer` serial port appeared. It opened but gave no response to either short status probe. Pairing alone did not establish a usable print channel. Pairing from a clean Mac remains untested. |
| Discovery | A foreground BLE scan found the matching name advertising **AF30**. After connection, GATT exposed **AE30**. Filtering by AE30 alone could miss this unit. |
| Data | Inside AE30, **AE01** accepts writes without response and **AE02** sends notifications. The negotiated maximum write without response was 182 bytes on this connection. The longest frame we used was 56. |
| Status | Subscribing to AE02 and writing the `A3` query to AE01 returned an 11-byte reply with valid CRC and flags `00`. The print session got valid zero-flag replies before and after the job. |
| Result | 166 job frames submitted. The owner saw exactly one legible print. A later timeout message was a diagnostic timer race. The valid final reply had already been logged. |
| Idle | A separate BLE session stayed connected at 30, 60, 90 and 120 seconds with no application writes. We closed it deliberately. The owner has seen disconnects. Longer idle, lid sleep and battery effects are unknown. |

**Update from the signed app, 19 December 2026.** The owner saw a blinking green light and a missing final status warning, and confirmed that the job printed correctly. The [CTP500 manual](https://manuals.plus/m/ca076ead508123df907158e581b4d311addb8cbabb63e38c32b5d371d4b88f90) identifies blinking green as pairing mode. HowlSpool deliberately disconnects after a job. The light alone gives no evidence of sleep. The precise reason the final reply was missed is unknown.

**Reconnect on demand.** Use **Printer Setup → Check Connection** with the saved printer. This opens a short session and asks for status without sending any image, feed, motor or energy frames. Leave periodic pings off. CorePrint and HowlSpool should take turns. An actual power-off may still require the button.

## Printer readouts

**29 December 2026 · One CTP500TL, no print job.** A foreground scan found the saved printer advertising AF30. A separate diagnostic enumerated both services and all eight characteristics visible to Core Bluetooth. The app’s controller then found the same printer at −47 dBm, received a valid ready reply and read device version `3.0.50H`. It disconnected with the previous paper warning intact. These observations apply to this unit.

| Service | Characteristics | What the Mac observed |
| --- | --- | --- |
| AE30 | AE01, AE02 | Write without response and notify. The known status and device information requests used this pair. |
| AE30 | AE03, AE04, AE05 | Write without response, notify and indicate respectively. Left unused. |
| AE30 | AE10 | Read and write. A read returned four zero bytes. Its meaning is unknown. No write was attempted. |
| AE3A | AE3B, AE3C | Write without response and notify. Left unused. |

The negotiated limits were 182 bytes per write without response and 512 with response. They describe that connection. Two controller checks measured −47 and −57 dBm. The signed app displayed the same version. Its first scan after disconnect missed the printer and the next found it at −52 dBm. A missed scan leaves the saved selection available for **Check Connection**. The 384-dot print width comes from HowlSpool’s profile.

**Check Connection** sends the usual `A3` request. After a valid ready reply, HowlSpool requests `A8` device information once if the link can send. This unit replied with a ten-byte payload containing three undocumented bytes followed by a seven-character version. The app checks the frame, CRC and version format. It skips the version if the reply is unsupported or takes longer than two seconds. Print jobs never request it. The [community CTP500 implementation](https://github.com/jamesccupps/CTP500-Print-Server/blob/b82023318a0dca2786f480c4bb6cd15b52e62c9e/ctp500/catproto.py) identifies this field as firmware text. The app uses **Device version** because the manufacturer has not confirmed the field.

**Battery and other readings.** This connection exposed neither the [Battery Service](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/BAS_v1.1/out/en/index-en.html) (`180F` / `2A19`) nor [Device Information](https://www.bluetooth.com/specifications/specs/device-information-service/) (`180A` / `2A26`). No verified field supplied charge, temperature, paper remaining or a specific fault description. Do not infer these from the signal, the two other status bytes, AE10 or manufacturer data. Battery commands described for [other printer families](https://docs.rs/meowprint/latest/meowprint/protocol/index.html) use different framing. The connected example in [CorePrint’s iPhone screenshots](https://apps.apple.com/us/app/coreprint/id6745878149) shows the printer name and “Connected.” The percentage in the iOS status bar belongs to the phone. A printer percentage elsewhere in CorePrint remains unverified.

**Data handling.** Keep the selected printer’s name and identifier on this Mac. Keep signal, check time and version in memory only. Clear the check and version on selection change. Discard raw replies and advertising data. Scan for the two known service IDs only, discover just the verified print endpoints in normal use and disconnect promptly. [Apple’s Bluetooth guidance](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/BestPracticesForInteractingWithARemotePeripheralDevice/BestPracticesForInteractingWithARemotePeripheralDevice.html)

## How to talk to it

The usable interface is a local Bluetooth Low Energy service. GATT exposes named endpoints called characteristics. The meaning of the bytes is printer-specific. There is no web API key involved.

1. On explicit setup, request Bluetooth access. When `CBCentralManager` is powered on, scan briefly in the foreground. Show candidates to the owner. Use the advertised AF30 as a clue, then verify the selected peripheral. A generic name or signal strength alone is insufficient. Save the local peripheral identifier only on that Mac.
2. Stop scanning, connect and discover AE30, then check AE01 and AE02 properties. Ignore other endpoints. A wrong profile, a second ambiguous device, or no response must stop the test. Never guess a write characteristic.
3. Enable notifications, wait for subscription success, then send the preflight query once. Buffer fragmented or combined replies. Require the expected command, response marker, bounded length, CRC and trailer. A missing or invalid preflight prevents printing. A link failure can trigger one fresh scan for the same peripheral before the first job frame.
4. Freeze the approved preview. Submit one complete frame per `.withoutResponse` write. Recheck `maximumWriteValueLength(for:)` every session. If below 56, stop until fragmentation is tested. Respect `canSendWriteWithoutResponse` and resume on `peripheralIsReady(toSendWriteWithoutResponse:)`. The trial spaced frames by roughly 14 ms. This is a starting point for calibration.
5. Pause writes as soon as an incomplete packet arrives. A flow-control notification (`AE` with nonzero data) holds the stream until a complete resume packet arrives or the send times out. This behavior comes from community implementations and still needs an actual flow-control test.
6. End the stream and request status. After six seconds of silence, the app may send one extra `A3` status query. It skips that query if the link is unavailable, writes are blocked, the printer has paused or a partial reply is buffered. The final wait ends after 12 seconds total, or 16 seconds for jobs over 320 frames. These timeouts are app choices awaiting hardware validation.
7. After a recheck, a ready reply stays provisional until the second reply or the deadline. A fault takes priority. One complete ready reply with no partial packet at the deadline counts as **Sent**. If no valid reply arrives, check the strip and acknowledge the unconfirmed result before approving another print. Even a valid status reply cannot confirm the contents of the paper.

HowlSpool cancels pending writes when the window closes or macOS announces sleep. Already buffered paper may still move. Stopping, losing Bluetooth or disconnecting while a reply is provisional leaves the paper check in place. The app never replays setup, image or feed frames after a send starts.

Before the first job frame, HowlSpool sets a local paper-check flag. A completed status check for that job or an explicit acknowledgement clears it. A separate **Check Connection** leaves it alone. On restart, the flag restores a reminder to inspect the paper. It contains no job content and relies on macOS preferences, so a sudden power loss can still leave the record incomplete.

Apple references checked 19 December 2026 include [central role operations](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/PerformingCommonCentralRoleTasks/PerformingCommonCentralRoleTasks.html), [write types](https://developer.apple.com/documentation/corebluetooth/cbperipheral/writevalue%28_%3Afor%3Atype%3A%29), [write length](https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength%28for%3A%29) and [write readiness](https://developer.apple.com/documentation/corebluetooth/cbperipheral/cansendwritewithoutresponse).

## Reproducing the one-strip test

Use a charged printer with the included paper, cover shut and CorePrint disconnected. Ask before another physical run. Keep the first repeat to one copy of the known strip. Stop on abnormal heat, a warning light, a jam, or unexpected feed. Never send firmware updates, resets or unverified density commands, or write to undocumented endpoints.

The frame layout below is the observed working subset of the community “cat printer” or “tiny” protocol. Numbers in code formatting are hexadecimal unless specified. A frame has a two-byte prefix, command, direction, two-byte little-endian payload length, payload, CRC-8 over the payload only and a trailing byte. CRC-8 uses polynomial `07`, initial value zero, no reflection or final XOR. The check value for ASCII `123456789` is `F4`.

```text
51 78 | command | 00 request or 01 response | length low high | payload | CRC | FF
51 78   A3        00                         01 00             00        00    FF
```

| In order | Command and payload | Purpose |
| --- | --- | --- |
| Before job | `A3 00` | Wait for a valid ready reply. Excluded from job count. |
| Setup | `A4 33` · `AF B0 36` · `BE 00` · `BD 14` | Four separate frames. Fixed normal preset, image mode and speed used for this test only. |
| Text image | `A2` × 64 rows | 48 bytes per row, top to bottom. Leftmost pixel is bit 0 of the first byte. Set bits print black. |
| Tear allowance | `A2` × 96 rows | Each row holds 48 zero bytes. Keep the allowance until measured on paper. |
| Finish | `BD 00` · `A3 00` | Stop and request fresh status. This is not a job receipt. |

**Offline checks.** At one pixel per dot, center Helvetica Bold at size 46 in a white 384 × 64 grayscale bitmap. Threshold below 145 of 255 to black. For a reproducible packing test, use the [two-color PNG](../assets/hello-world.png) directly. A blank row has CRC `00`. A row with only x = 0 black starts with `01` and has CRC `08`. A row with only x = 383 black ends in `80` and has CRC `89`. The complete job is 37 setup bytes + 160 × 56 row bytes + 18 finish bytes = **9,015 bytes**, excluding the 9-byte preflight.

## Print settings

The known job uses 14 ms between writes and 96 blank feed rows. The other pacing choices use 20 or 28 ms. Shorter feeds use 80 or 64 blank rows. These are changes to host timing and paper allowance. [TiMini’s Mini Printer profile](https://github.com/Dejniel/TiMini-Print/blob/361af97b7559fd7c8f77323b66ccd6a9388b6b44/timiniprint/data/printer_profiles.json#L3819-L3862) uses the same energy across its levels. No manufacturer-approved range for motor speed or heat on this revision was found. Keep the known setup bytes and vary darkness in the Mac renderer. The new options need separate physical checks.

## What can vary

- [James Cupps' CTP500 implementation](https://github.com/jamesccupps/CTP500-Print-Server/blob/b82023318a0dca2786f480c4bb6cd15b52e62c9e/ctp500/catproto.py) documents the matching framing and [TiMini's profiles](https://github.com/Dejniel/TiMini-Print/blob/361af97b7559fd7c8f77323b66ccd6a9388b6b44/timiniprint/data/printer_profiles.json) distinguish the Mini Printer settings. [Joe Hahn's field report](https://joehahn.dev/article/cat-printer-ctp-500-clothing) also describes AF30 and a silent serial path. Treat these as community observations.
- Other CTP500s have [printed ESC/POS-style raster over an ISSC UART](https://github.com/caraesten/re-ctp500-s1/blob/25b1e80e0512028ffd77d7481634190bb7db2d5c/CTP500-FINDINGS.md). A [Teal Printer Mac CLI](https://github.com/unxmaal/ctp500-macos-cli/blob/0ca65927017a6ac3a6730e11fb44a708526c3d35/README.md) uses that service. Their UUIDs, framing and bit order differ. Do not fall back to them on silence. Prove each profile separately.
- Unknowns include the unit's label revision, exact printable edges, true feed pitch, meanings of other status bytes, long or dark jobs, reconnection after power-off and the need for prior system pairing. [Next hardware checks](plan.md) cover these gaps. Keep serial numbers, Bluetooth addresses, peripheral identifiers and raw captures out of the repository.
