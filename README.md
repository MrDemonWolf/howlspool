# HowlSpool - Custom layouts for pocket thermal printers

HowlSpool is a Mac app for designing short prints for the Core
Innovations CTP500TL. Choose installed Mac fonts and
review the same monochrome pixels the app will send to the printer.

## Features

- **Printer guide** covers setup, troubleshooting and the
  [Bluetooth exchange that worked](docs/printer.md).
- **Template editor** includes notes, itemized receipts, photos with
  captions, research cards, news briefs and mini invoices. Reorder
  text, dividers and images in a custom layout.
- **Assets** gives you three built-in stamps and local imports for
  PNG, JPEG and HEIC images. Reuse them across layouts.
- **Twitch Prints** has per-event rules, a ticket layout picker, a
  sample print and approval for live tickets. Live listening needs a
  public Twitch Client ID. [Twitch setup](docs/twitch.md)
- **Font preview** compares Helvetica, Montserrat, Georgia and Menlo
  on a 384-dot strip. [Try another Mac font](docs/getting-started.md#try-another-mac-font)
  with the optional Swift example.
- **Offline downloads** include the guides, the template previews and
  [editable Apple icon artwork](assets/README.md).

## Getting Started

Launch the local app with Xcode 27.3 and the MrDemonWolf Developer ID
identity installed on this Mac.

```bash
./script/build_and_run.sh
```

In HowlSpool, open **Printer Setup**, scan, select your CTP500TL and
review the test strip. See the [setup guide](docs/getting-started.md).
To explore the guides offline on a Mac with Bun installed,

1. Run `bun run build` from the repository root.
2. Open `apps/docs/dist/index.html` and select a typeface.
3. Choose **Downloads** for the guide ZIP, artwork or individual samples.

The signed local ZIP can be built with `./script/build_and_run.sh package`.
It lives at `DerivedData/HowlSpool-Local.zip`. Public distribution still
requires notarization and release approval.

## Usage

| Goal | Start here |
| --- | --- |
| Compare printers, platforms and tools | [Research](docs/research.md) |
| Understand the native editor and queue | [App design](docs/architecture.md) |
| Choose events and paper limits | [Twitch plan](docs/twitch.md) |
| Review the next test and release criteria | [Implementation plan](docs/plan.md) |
| Try a sample in CorePrint | [Hello World](assets/hello-world.png) or [font sampler](assets/font-sampler.png) |
| Find a layout for your next strip | [Template gallery](docs/templates.md) |
| Compare mastheads and story layouts | [Newspaper layouts](docs/newspaper.md) |

## Tech Stack

| Layer | Technology |
| --- | --- |
| Local guides | Bun, TypeScript, Markdown, HTML and CSS |
| Artwork | SVG, Apple Icon Composer and Xcode asset tools |
| Tested printer path | Swift, Core Bluetooth, Core Text and Core Graphics |
| Native editor | Swift 6 and SwiftUI, deployment target macOS 14 |

## Development

### Prerequisites

- [Bun](https://bun.com/) 1.4.5, the version used for the local build
- `zip` and `unzip`, included with macOS
- Xcode 27.3 for the native build and Icon Composer source

### Setup

1. Build the static pages and both ZIPs. No package install, accounts
   or credentials are required.

   ```bash
   bun run build
   ```

2. Open the local guide.

   ```bash
   open apps/docs/dist/index.html
   ```

### Development Scripts

- `bun run build` generates `apps/docs/dist/` from `docs/` and `assets/`.
- `bun run test` rebuilds the guides and runs the offline checks.
- `./script/build_and_run.sh test` runs the native tests in an isolated local test app.
- `./script/build_and_run.sh package` creates a Developer ID signed local ZIP.

### CI and QA downloads

GitHub Actions checks the guides on Linux and builds and tests the Mac
app on Apple silicon. Main and manual runs attach the offline guide,
artwork and an ad-hoc Mac QA ZIP to the workflow run. The local
`package` command uses the MrDemonWolf, Inc. Developer ID. A public
release requires a separate notarization and publishing step.

### Code Quality

Edit the Markdown sources and rebuild. Tests check links, section
anchors, sample sizes, font licenses and the contents of both ZIPs.
On a Mac with developer tools selected they also run the Swift font
example. Hardware tests require a separate, supervised run.

To reproduce the sample offline, run
`swift docs/font-proof.swift Helvetica-Bold`. The test Mac measured
248 dots across and 4,182 black dots in total. Font versions can
affect those numbers.

## Project Structure

```text
apps/docs/     Static guide, downloads and tests
apps/native/   Xcode project, SwiftUI editor, Bluetooth transport and tests
assets/        Logos, Icon Composer source, exports and print samples
docs/          Research, field notes, decisions and phased plan
package.json   Bun workspace and commands
script/        Build, run, test and package the Mac app
```

See the [architecture](docs/architecture.md) for responsibilities and
the [plan](docs/plan.md) for remaining hardware and release checks.

## Contact

[Join my server](https://mrdwolf.net/discord) for questions and feedback.

Made with love by [MrDemonWolf, Inc.](https://www.mrdemonwolf.com)
