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

**Reconnect when there is work.** Keep a strong reference to the peripheral through a job, reuse a healthy link for a short burst and release it when idle. Skip periodic pings. A fresh status check before printing matters more than a green system Bluetooth indicator. CorePrint and HowlSpool should take turns.

## How to talk to it

The usable interface is a local Bluetooth Low Energy service. GATT exposes named endpoints called characteristics. The meaning of the bytes is printer-specific. There is no web API key involved.

1. On explicit setup, request Bluetooth access. When `CBCentralManager` is powered on, scan briefly in the foreground. Show candidates to the owner. Use the advertised AF30 as a clue, then verify the selected peripheral. A generic name or signal strength alone is insufficient. Save the local peripheral identifier only on that Mac.
2. Stop scanning, connect and discover AE30, then check AE01 and AE02 properties. Ignore other endpoints. A wrong profile, a second ambiguous device, or no response must stop the test. Never guess a write characteristic.
3. Enable notifications, wait for subscription success, then send the state query once. Buffer fragmented or combined replies. Require the expected command, response marker, bounded length, CRC and trailer. Treat nonzero, unknown, stale or missing status as a stop. Keep just one query outstanding.
4. Freeze the approved preview. Submit one complete frame per `.withoutResponse` write. Recheck `maximumWriteValueLength(for:)` every session. If below 56, stop until fragmentation is tested. Respect `canSendWriteWithoutResponse` and resume on `peripheralIsReady(toSendWriteWithoutResponse:)`. The trial spaced frames by roughly 14 ms. This is a starting point for calibration.
5. Pause on device flow-control notifications (`AE` with nonzero data) and wait for zero to resume, with a bounded timeout. That behavior comes from community implementations and still needs an actual flow-control test. Respect host and printer backpressure independently.
6. End the stream, ask for status, and cancel the timeout immediately when the matching response arrives. Resolve the job once. Only a physical check can confirm what appeared on paper. Show **Sent** or **Check paper**, with manual confirmation for the test print. After any job byte, a disconnect, cancellation or ambiguous timeout must never trigger an automatic resend.

Apple references checked 19 December 2026 include [central role operations](https://developer.apple.com/library/archive/documentation/NetworkingInternetWeb/Conceptual/CoreBluetooth_concepts/PerformingCommonCentralRoleTasks/PerformingCommonCentralRoleTasks.html), [write types](https://developer.apple.com/documentation/corebluetooth/cbperipheral/writevalue%28_%3Afor%3Atype%3A%29), [write length](https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength%28for%3A%29) and [write readiness](https://developer.apple.com/documentation/corebluetooth/cbperipheral/cansendwritewithoutresponse).

## Reproducing the one-strip test

Use a charged printer with the included paper, cover shut and CorePrint disconnected. Ask before another physical run. Keep the first repeat to one copy of the known strip. Stop on abnormal heat, a warning light, a jam, or unexpected feed. Never exercise firmware, reset, arbitrary density or undocumented write endpoints.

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

## What can vary

- [James Cupps' CTP500 implementation](https://github.com/jamesccupps/CTP500-Print-Server/blob/b82023318a0dca2786f480c4bb6cd15b52e62c9e/ctp500/catproto.py) documents the matching framing and [TiMini's profiles](https://github.com/Dejniel/TiMini-Print/blob/361af97b7559fd7c8f77323b66ccd6a9388b6b44/timiniprint/data/printer_profiles.json) distinguish the Mini Printer settings. [Joe Hahn's field report](https://joehahn.dev/article/cat-printer-ctp-500-clothing) also describes AF30 and a silent serial path. Treat these as community observations.
- Other CTP500s have [printed ESC/POS-style raster over an ISSC UART](https://github.com/caraesten/re-ctp500-s1/blob/25b1e80e0512028ffd77d7481634190bb7db2d5c/CTP500-FINDINGS.md). A [Teal Printer Mac CLI](https://github.com/unxmaal/ctp500-macos-cli/blob/0ca65927017a6ac3a6730e11fb44a708526c3d35/README.md) uses that service. Their UUIDs, framing and bit order differ. Do not fall back to them on silence. Prove each profile separately.
- Unknowns include the unit's label revision, exact printable edges, true feed pitch, meanings of other status bytes, long or dark jobs, reconnection after power-off and the need for prior system pairing. [Next hardware checks](plan.md) cover these gaps. Keep serial numbers, Bluetooth addresses, peripheral identifiers and raw captures out of the repository.
