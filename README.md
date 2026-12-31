# HowlSpool - Custom layouts for pocket thermal printers

HowlSpool is a Mac app for designing short prints for the Core
Innovations CTP500TL. Choose installed Mac fonts and
review the same monochrome pixels the app will send to the printer.

[Website](https://mrdemonwolf.github.io/howlspool/) · [Changelog](CHANGELOG.md) · [Printer guides](https://mrdemonwolf.github.io/howlspool/docs/) · [Print samples](https://mrdemonwolf.github.io/howlspool/docs/download.html)

![News brief editor with three newspaper styles and a live thermal-paper preview](assets/ui-news.png)

## Features

- **Printer Setup** checks the connection without using paper. Open
  **Printer Details** for signal strength, the last check and device
  version when available.
- **New Print** starts with Note, Receipt and Photo. Expand **More Prints**
  for Newspaper, Invoice and Custom layouts.
- **Print controls** include side and vertical padding, lighter or darker
  rendering, Bluetooth send pacing and extra paper for tearing.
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

HowlSpool is available as source code. To try a local build on an
Apple silicon Mac with Xcode 27.3, run these commands from the repository
root. They use ad hoc signing and a separate bundle ID for local testing.

```bash
xcodebuild -project apps/native/HowlSpool.xcodeproj -scheme HowlSpool \
  -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath DerivedData/Local CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  HOWLSPOOL_APP_BUNDLE_ID=com.mrdemonwolf.howlspool.local build
open DerivedData/Local/Build/Products/Release/HowlSpool.app
```

On the MrDemonWolf signing Mac, use `./script/build_and_run.sh` instead.

In HowlSpool, open **Printer Setup**, scan, select your CTP500TL and
choose **Check Connection** without using paper. Then review the test
strip. See the [setup guide](docs/getting-started.md).

To explore the guides offline on a Mac with Bun installed, follow these steps.

1. Run `bun run build` from the repository root.
2. Open `apps/docs/dist/index.html` and select a typeface.
3. Choose **Downloads** for the guide ZIP, artwork or individual samples.

Press **Command-K** or **Control-K** to search the guides, including in the
unzipped offline edition. Search runs locally. The site follows your system
appearance unless you choose light or dark in the navigation bar.

On the signing Mac, build the local ZIP with `./script/build_and_run.sh package`. It lives at
`DerivedData/HowlSpool-Local.zip` and is for local testing.

To give people a **Connect with Twitch** button without a Client ID field,
set up the bundled public Client ID before building the ZIP. [Build setup](docs/twitch.md#bundle-the-public-client-id)

## Usage

| Goal | Start here |
| --- | --- |
| Choose events and paper limits | [Twitch plan](docs/twitch.md) |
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
- Xcode 27.3 for the local Mac build and Icon Composer source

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

- `bun run build` generates the local guides in `apps/docs/dist/` and the public site in `apps/docs/dist/site/`.
- `bun run test` rebuilds the guides and runs the offline checks.
- `bun run check:headers` checks Swift file headers against Git history.
- `./script/build_and_run.sh test` runs the native tests in an isolated local test app.
- `./script/build_and_run.sh package` creates a Developer ID signed local ZIP.

### CI and guide downloads

[GitHub Actions](https://github.com/MrDemonWolf/howlspool/actions/workflows/ci.yml)
checks the guides on Linux. GitHub’s Apple silicon runner pool has
experienced capacity timeouts, so hosted Swift tests run on
`macos-26-intel`. Both workflows cross-compile the app for Apple silicon
and check that the executable contains only `arm64`. Run
`./script/build_and_run.sh test` on Apple silicon for native coverage.
CI verifies the ad hoc app and ZIP on the runner, then discards them.
Main and manual runs attach **HowlSpool-guides** with the offline guide
and artwork for 14 days. For local printer tests on the signing Mac,
use the signed local ZIP.

After the guide tests pass on a push to `main`, GitHub Pages publishes only
`apps/docs/dist/site/`. Pull requests and manual cache tests skip deployment.

### Mac releases

The [macOS release workflow](https://github.com/MrDemonWolf/howlspool/actions/workflows/release.yml)
defaults to **check** on `main`. It verifies a clean Apple silicon archive
and mounts the disk image without Apple credentials. On the signing Mac,
`./script/release.sh sign` exports the Developer ID app, signs the disk
image and stops before notarization. Both need the
[public Twitch client ID](docs/twitch.md#bundle-the-public-client-id).

Before approval, review Twitch permissions, privacy, artwork rights, Bluetooth
access and real paper output on the tagged main commit. Test a clean install
and an upgrade preserving templates, artwork and printer settings. Verify
the draft checksum with `shasum -a 256 -c HowlSpool-*.sha256`. Only **notarize-and-draft** can submit to
Apple and attach a verified installer to an unpublished GitHub draft.
Publishing remains a separate decision.

### Mac updates

Direct builds with a HowlSpool signing key check stable releases by default.
Choose **HowlSpool → Use Nightly Builds** to opt in, then **Check for Updates…**.
Turning nightlies off waits for a newer stable build. The public verification key is bundled in the app.

- At 05:17 UTC the workflow checks main after CI passes by building
  and mounting a local disk image. It uploads nothing and uses no signing secrets.
- For distribution, use a reviewed `vX.Y.Z` or `vX.Y.Z-nightly.N` tag on
  the tested main commit. Both require manual dispatch and protected
  `release` approval. Each archive uses UTC epoch seconds as its build number.
- The public key in `Info.plist` matches the Keychain account
  `com.mrdemonwolf.howlspool`. GitHub stores its exported seed in the
  `SPARKLE_PRIVATE_KEY` Actions secret. The release environment needs `DEVELOPER_ID_CERT_P12`,
  `DEVELOPER_ID_CERT_PASSWORD`, `APPLE_ID` and `APPLE_APP_PASSWORD`.
  Never reuse another app's key.
- When approved for publication, mark the stable release containing
  `appcast.xml` as latest. Publish a nightly as a prerelease only, then
  copy its unchanged signed `appcast-nightly.xml` to the fixed `nightly`
  prerelease. The feed points to the immutable versioned installer.
  Check the download and update on a second Mac before announcing it.

### Build caches

CI reuses the Bun executable and Xcode compiler results. Every Mac run
still runs the Swift tests, builds the Release app and verifies the bundle.
Only successful Mac jobs on `main` save compiler results. Pull requests,
reruns and test-only edits can reuse them when the app source, build
settings, runner architecture, Xcode build and macOS SDK match.
The cache excludes app bundles, signing keys and test results.

- For one cold run, open **Actions → CI → Run workflow** and select
  **Skip restoring and saving the Bun and Xcode caches**. Existing caches
  stay available for subsequent runs.
- To clear a bad cache, open [Actions → Caches](https://github.com/MrDemonWolf/howlspool/actions/caches).
  Remove the affected `bun-` entry or the `howlspool-xcode-` entries
  sharing the prefix in the **Restore Xcode compiler cache** log.
  Run CI normally on `main` to repopulate the cache.

### Code Quality

The shared Xcode file template adds the HowlSpool header for new files.
Run `bun run check:headers --fix` before committing to normalize the
creation date to YYYY-MM-DD. Use the project name for tests too. The
checker covers the app, tests and Swift guide example and skips generated
`*.generated.swift` files.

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
docs/          Printer setup and printing guides
package.json   Bun workspace and commands
script/        Build, run, test and package the Mac app
```

## License

Copyright © 2026 MrDemonWolf, Inc. HowlSpool's original code and
accompanying documentation use the [MIT License](LICENSE). Keep the
copyright and permission notice with copies or substantial portions.

The [brand artwork and marks](assets/NOTICE.txt) are excluded. The guide's
[Montserrat](apps/docs/fonts/Montserrat-OFL.txt) and
[Roboto](apps/docs/fonts/Roboto-OFL.txt) fonts keep their SIL Open Font
Licenses. The software license grants no rights to third-party content
or artwork imported by users.

## Contact

[Join my server](https://mrdwolf.net/discord) for questions and feedback.

Made with love by [MrDemonWolf, Inc.](https://www.mrdemonwolf.com)
