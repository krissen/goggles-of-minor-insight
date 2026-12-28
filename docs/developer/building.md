# Building

What you need is listed under [Requirements](../../README.md#requirements).

1. Get the item data. It is not kept in this repository; see Data below.

   Make a folder of your own for YACO's files, for example with `mkdir -p local/yaco`; `local/` is ignored by git. Save `https://yaco-api.fqegg.top/manifest.json` there as `manifest.json` and `https://yaco-extra.fqegg.top/manifest.json` as `extra.json`. The first names a `codex.<hash>.json` and, under `locales`, an `en.<hash>.json`; the second names a `boss_scaling.<hash>.json`. Download `codex.<hash>.json` and `locales/en.<hash>.json` from the first host and `boss_scaling.<hash>.json` from the second, and put all three directly in the folder, without a `locales` subfolder. Keep the names of the first two and save the third as `boss.json`. Then build the catalog from the root of the repository:

   ```sh
   tools/import_yaco.py local/yaco
   ```

   Without the catalog the project still builds, but the app knows no items and says so, and the tests that need the catalog are skipped. The recordings of the game are not in the repository either, so the tests that replay them are skipped too.

2. Run the tests of the assessment engine. To also check the port against YACO's own code, save `src/utils/assess.ts` from [YACO's repository](https://github.com/67au/OrnaCodex) as `local/assess.ts` and run `tools/yaco_reference.mjs local/assess.ts` first.

   ```sh
   swift test
   ```

3. Generate the Xcode project and build for your phone.

   ```sh
   xcodegen generate
   open OrnaGoggles.xcodeproj
   ```

   The identifiers in the project belong to the developer's team. To sign with your own, change `io.github.krissen` to a prefix of your own in `project.yml` (the bundle identifiers and both App Group entries) and in `Shared/SharedStore.swift`, and generate the project again. Then pick your team for both targets under Signing & Capabilities in Xcode. XcodeGen writes the project anew each time, so the team has to be picked again after every `xcodegen generate`. Turn on Developer Mode on the phone, then build and run.

   Do not hand out builds. The catalog that a build bundles is third-party data.

   Each build says which one it is. The Diagnostics page behind the gear shows the version, the commit as `git describe` names it, the branch and the time of the build, and the diagnostics log carries the same line.

4. On the phone, add the keyboard under Settings › General › Keyboard › Keyboards.

## Data

Base stats and boss scaling come from [YACO (OrnaCodex)](https://github.com/67au/OrnaCodex) by 67au. `tools/import_yaco.py` turns YACO's published files into the small catalog the app bundles. Each entry also records the slot of the item when YACO gives it. Equipment whose stats cannot be assessed is kept with empty stats, so that the app still recognizes it by name. The catalog is generated locally and is not part of this repository.
