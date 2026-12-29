# Set up the printer

HowlSpool connects to the CTP500TL from macOS. Set up the roll, select your printer and review one short test print before printing a template. You can also check the hardware with the official CorePrint mobile app.

## Prepare the roll

1. Charge the printer. Check the model label and use a compatible thermal roll. For the first test, choose plain paper over adhesive stock.
2. Open the lid, match the roll direction to the diagram inside, pull about an inch of paper past the slot and close the lid. Leave the outlet clear.
3. Hold the power button for about three seconds. A blinking green light means pairing mode. A blinking red light means the battery is low. Connect one device at a time.

## Check with CorePrint

1. Use the [official download page](https://www.coreinnovationsinc.com/drivers/) to get CorePrint for [iPhone](https://apps.apple.com/us/app/coreprint/id6745878149) or [Android](https://play.google.com/store/apps/details?id=com.coreprint). Older instructions can mention InstaPrint.
2. Turn on Bluetooth and grant the app permission. In CorePrint, choose **Auto Connect → Mini Printer** and select your device. If several have similar names, power off the others or compare the label privately.
3. Use the photo or image option to select [Hello World](../assets/hello-world.png). Keep the proportions, check the preview and print one copy. A single short line should be readable. CorePrint may add its own margins or rescale the file.
4. Disconnect CorePrint before switching hosts. Avoid sharing a screenshot with your printer address, serial number or messages.

The [2025 quick start guide](https://manuals.plus/m/ca076ead508123df907158e581b4d311addb8cbabb63e38c32b5d371d4b88f90) covers loading and indicators. The [vendor troubleshooting guide](https://www.coreinnovationsinc.com/drivers/) covers charging, paper direction and Bluetooth. Both were checked on 19 December 2026.

## Print from HowlSpool on Mac

Follow the [Mac build instructions](https://github.com/MrDemonWolf/howlspool#getting-started) to build HowlSpool locally with Xcode on Apple silicon. The local build uses its own preferences and requires no developer certificate. See the [release plan](plan.md#download-and-release-gate) for distribution status.

1. Open **Printer Setup** and choose **Scan for Printers**. When macOS prompts for Bluetooth access, allow HowlSpool if you want it to connect.
2. Choose your CTP500TL. Stop CorePrint on other devices. Use **Check Connection** to request printer status without moving the paper.
3. Choose **Review Test Print**. Check the Hello World preview and select **Print One Copy**.
4. Check the paper after the app reports the job was sent. If the app reports an interrupted job, look at the output and wait for the printer to stop before approving another copy.
5. Choose **Note**, **Receipt** or **Photo** under **New Print**. Expand **More Prints** for **Newspaper**, **Invoice** or **Custom**. Choose a **Layout** in the toolbar. Edit the example and use **Save Template** to keep a local copy. **Review Print** uses the latest visible pixels. [Compare the layouts](templates.md)

Use **Reprint Last Job** in the toolbar to review the last submitted layout from this session. You can adjust the feed and transfer speed before printing one copy. Inspect the paper before resending an unconfirmed print.

Open **Printer Setup → Printer Details** for the configured print width. **Scan for Printers** refreshes the signal reading. **Check Connection** adds the last successful check time and, when available, the device version. Readings last for this session. A check confirms the printer replied at that moment. It cannot verify an earlier print or tell you the battery percentage.

You can review a test strip or a layout before selecting a printer. Press **Command-P** in the editor to open review, then choose **Choose Printer** and **Back to Review**. The preview and options stay in place. **Cancel** leaves the draft open.

## Use the sidebar

Press **Control–Command–S** or click the sidebar button beside HowlSpool in the title bar to give the editor more room. Use the same control to bring back your templates, **Assets**, **Twitch Prints** and **Printer Setup**. The number beside Twitch Prints counts tickets waiting for review.

An **Edited** badge marks unsaved work in that print type or saved template. You can switch layouts and come back to each draft during the same session. Use **Save Template** or **Save Changes** before quitting. To make a variation of a saved layout, give it a new name and choose **More Template Actions → Save as New Template**. The new copy opens and the original keeps its last saved content.

## Adjust the strip

Choose **Edit** to write, then **Format** to change the output. On a narrow window, choose **Preview** to inspect it. Every template has its own settings.

| Control | What changes |
| --- | --- |
| Side padding | The same number of white dots on the left and right. More padding gives text less room to wrap. |
| Top & bottom | White space above and below the design. The two padding settings each range from 0 to 48 dots, about 0–6 mm per edge. |
| Darkness | Lighter, Normal or Darker changes which gray pixels print black, including fine text edges. Pure black and white stay unchanged. Compare an image or fine lettering in the preview. |
| Bluetooth send speed | In **Review Print**, expand **Bluetooth send speed** and choose Normal, Slower or Slowest to space out the Bluetooth writes. Try a slower option if rows go missing. Printer motor speed and heater power stay fixed. |
| Extra paper for tearing | Leave the tested 12 mm for the first print. Try approximately 10 or 8 mm if you want less blank paper. Check that the design clears the slot before tearing. |

The editor shows the design itself. The print review includes the extra blank feed and an estimate of total length. The Mac remembers the last two controls across jobs, including samples. Physical measurements may vary.

![Reviewing a News brief with a 12 mm tear allowance and a paper length estimate](../assets/ui-review.png)

## Use your own images

1. Choose **Assets → Import Images** and select PNG, JPEG or HEIC files. HowlSpool makes grayscale copies for printing and keeps them in a local library on this Mac.
2. Open a Note or Photo with caption and choose **Image or logo → Choose Artwork**. Select an imported image or one of the built-in stamps. **Max width** limits the image to 96, 176 or 352 dots. Smaller images keep their original size. Side padding can reduce the available width.
3. For more control, choose **More Prints → Custom** and add text, divider and image blocks. Move them up or down to change the order. Select a saved image for each image block.
4. Adjust the image width, position and print style in **Format**. Switch to **Preview** to give the strip the full pane. The preview fits automatically, and **Review Print** stays in the same toolbar position.

If a selected image would print completely white, try **Dithered**, increase **Darkness** or choose a darker image. Choose artwork for every image block or remove the empty blocks before review. Saved layouts keep their own copies of applied images, so removing an image from Assets leaves existing layouts intact.

## Why the Mac can look disconnected

A paired Bluetooth device can appear idle in System Settings. The successful test opened a separate Bluetooth Low Energy connection, asked for status and sent one image. No system printer queue was required. The printer stayed connected for two minutes without pings in a separate check.

**Blinking green** means pairing mode. HowlSpool remembers your selection, connects on demand and releases the link after the job. Leave the printer on and use **Printer Setup → Check Connection** first. If the check succeeds, no manual button press is needed to connect. If the indicator goes completely dark, check power and charge.

**Missing final status** means the Mac did not get confirmation. One such job printed correctly on this CTP500TL. Inspect the strip before choosing **I Checked the Paper**. If it looks complete, there is no need to print it again. A reminder can reappear when you reopen HowlSpool after an interrupted print. A connection check uses no paper and cannot tell you whether an earlier job printed. See the [Mac test record](printer.md).

## Troubleshooting

| Symptom | Try this |
| --- | --- |
| A scan missed a saved printer | Try **Check Connection** with the saved selection. A printer can answer even when a scan misses it. |
| No printer in the list | Wake it and keep it close. Release the connection on the other device. Check Bluetooth permission for the app, then scan again. |
| Paired but no output | Confirm the correct device in CorePrint. A Mac serial port alone is inconclusive. Skip the CTP800BD shipping-printer driver. |
| Blank or pale strip | Check the thermal side, charge and roll type. Use the app's normal contrast first. |
| Blinking red status light | Charge the printer. The [CTP500 guide](https://manuals.plus/m/ca076ead508123df907158e581b4d311addb8cbabb63e38c32b5d371d4b88f90) identifies this as the low-battery warning. |
| Solid red paper light, hot housing or obstructed feed | Stop. Check the lid and paper. Let the printer cool before another attempt. Never touch the print head. |
| Half a print or uncertain result | Inspect the paper and wait for motion to stop. Retry manually only after confirming what came out. |

## Compare typefaces

![Hello World in Helvetica Bold, Montserrat Bold, Georgia Bold and Menlo Bold](../assets/font-sampler.png)

[Save the four-font strip](../assets/font-sampler.png) at its original 384 × 448 size. All four examples use Core Text size 46 at one pixel per dot. The Mac draws the letters before sending the image. No fonts need installing on the printer.

| Face | Width of Hello World | Suggested use |
| --- | ---: | --- |
| Helvetica Bold | 248 dots | Short notes. This was the one physical test. |
| Montserrat Bold | 276 dots | Titles and branding |
| Georgia Bold | 290 dots | A newspaper headline |
| Menlo Bold | 298 dots | Amounts and aligned receipt columns |

These are measured digital samples. The last three are pending a paper check. Allow room for accented characters and long names. A heavy headline can work well where a fine serif, small type or low-contrast photo loses detail.

## Try another Mac font

With Swift installed, open Terminal in the folder containing [font-proof.swift](font-proof.swift). In the repository this is `docs/`. In the unzipped guide it sits next to `index.html`.

```bash
swift font-proof.swift AvenirNext-DemiBold
```

The example saves a temporary 384 × 64 PNG and prints its path. Open that file in Preview. Copy it somewhere permanent to keep it. To try another face, use its exact PostScript name from Font Book. For example, try `Georgia-Bold` or `Courier-Bold`.

The sample keeps the phrase and size fixed for comparison. It stops on a missing font, missing letters or a line that crosses the margins. It has no Bluetooth code and uses no paper.
