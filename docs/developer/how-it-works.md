# How it works

The app reads the screen through ScreenCaptureKit while Orna is in the foreground. Apple's Vision framework reads the text on each frame. Only a frame that is clearly an item screen counts, so the rename dialog, the keyboard and other apps do not replace the latest item.

The stats on screen are then compared with the item's base stats. All stats must agree on the quality. When they do not, the app shows a question mark. The usual reason is that the item is adorned.

The keyboard keeps a log of its own, `keyboard-log.txt`: when it starts, is shown and hidden, whether its keys are in the view, and what kind of thing the bar shows (a name, a random item, nothing seen). It holds nothing that is typed and no name. With Full Access it is in the shared folder, without it in the extension's own Documents. From a development build, copy it with `xcrun devicectl device copy from --device <id> --domain-type appGroupDataContainer --domain-identifier group.io.github.krissen.ornagoggles --source keyboard-log.txt --destination <path>`, or with `--domain-type appDataContainer --domain-identifier io.github.krissen.ornagoggles.keyboard --source Documents/keyboard-log.txt`.
