# HowlSpool artwork

![HowlSpool app icon](../apps/docs/icon.png)

The white torn receipt, navy paw and cyan printer form the HowlSpool
symbol. Use the product mark separately from the MrDemonWolf company
logo. The palette is navy `#091533`, cyan `#0FACED` and white.
The [brand notice](NOTICE.txt) ships with the artwork download. The
software's MIT license excludes the names, logos and icon artwork.

| Asset | Use |
| --- | --- |
| [Color logo](logo.svg) | Docs, project links and the site icon |
| [Monochrome logo](logo-mono.svg) | Black-on-white layouts for thermal paper. Test the printed size before release. |
| [HowlSpool.icon](HowlSpool.icon/icon.json) | Open the entire `HowlSpool.icon` package in [Apple Icon Composer](https://developer.apple.com/icon-composer/) to edit the printer, receipt and paw separately. |
| [Default](HowlSpool-Default.png) and [dark](HowlSpool-Dark.png) | 1024 × 1024 Mac exports for previews |
| [Mac ICNS](HowlSpool.icns) | Xcode asset compiler export for older Mac surfaces |

## Update the exports

With Xcode selected, run these commands from the project root. The
checked-in renders were made with Xcode 27.3 and its Icon Composer.
Keep edits to the SVG layers and the two standalone marks in sync.

```bash
icon_tool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
for appearance in Default Dark; do
  "$icon_tool" assets/HowlSpool.icon --export-image --platform macOS \
    --rendition "$appearance" --width 1024 --height 1024 --scale 1 \
    --output-file "assets/HowlSpool-$appearance.png"
done
"$icon_tool" assets/HowlSpool.icon --export-image --platform macOS \
  --rendition Default --width 256 --height 256 --scale 1 \
  --output-file apps/docs/icon.png

output="$(mktemp -d)"
xcrun actool --compile "$output" --app-icon HowlSpool \
  --output-partial-info-plist "$output/info.plist" --platform macosx \
  --minimum-deployment-target 14.0 --target-device mac assets/HowlSpool.icon &&
  cp "$output/HowlSpool.icns" assets/HowlSpool.icns
bun run test
```

Inspect the icon in dark, light and tinted appearances, including at
small sizes. The Xcode target uses the editable package directly.
The artwork download includes the package, both SVGs, the two
1024-pixel PNGs and the compiled ICNS.

## Type samples

[Hello World](hello-world.png) recreates one confirmed physical print.
[The sampler](font-sampler.png) compares four digital renderings. Both
are black-and-white PNGs at one pixel per printer dot. The Mac rendered
the glyphs with Core Text. These images contain no installable fonts.

The guide uses Montserrat and Roboto Latin web fonts from the existing
MrDemonWolf design assets. Their [Montserrat](../apps/docs/fonts/Montserrat-OFL.txt)
and [Roboto](../apps/docs/fonts/Roboto-OFL.txt) SIL Open Font License
texts ship with the guide. Keep the files together.

## Concept and source

The built-in image generator produced the concept from the prompt below.
The deliverables use separately drawn SVG paths and native Icon Composer
effects. The generated concept is not a dependency of the logo or the icon.

> Design a single new symbol for HowlSpool, a Mac thermal-printer app by MrDemonWolf, on a truly transparent canvas. This is a crisp, beautifully proportioned vector-style app icon foreground, centered in a square with safe space on every side. Straight front view, symmetrical, no perspective. The subject is a small modern cyan pocket thermal receipt printer with very round shoulders. A large WHITE strip of paper curves out the front over a midnight navy slot, ending in a bold zigzag torn edge. Centered on the white receipt is a very simple solid midnight navy paw print with four oval toe pads and one large paw pad. One small white horizontal status light above the slot. Strong geometries, very few details, bold graphic silhouette, great at 32 pixels. A hint of depth between the paper and housing. Use only MrDemonWolf cyan #0FACED, navy #091533 and white. Premium friendly Mac app identity, simple die-cut shapes suited for Apple Icon Composer layers. No background tile, no text, no letters, no other marks, no borders around the whole composition, no decoration, no floating sparkles, no mockup, no shadows outside of the symbol. Single isolated symbol with transparent margins.
