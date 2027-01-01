# Building

This page takes you from a Mac to the app on your iPhone. Check the [requirements](../../README.md#requirements) first. You type the commands in Terminal.

## Get the tools

1. Get Xcode 27.

2. Install XcodeGen with Homebrew:

   ```sh
   brew install xcodegen
   ```

3. Check that XcodeGen is there. You should see a version number.

   ```sh
   xcodegen --version
   ```

4. Check that Python 3 is there. You should see a version number.

   ```sh
   python3 --version
   ```

Node 22.13 or later is only needed for the optional check in [Check the port against YACO](#check-the-port-against-yaco).

## Get the code

1. Clone the repository:

   ```sh
   git clone https://github.com/krissen/goggles-of-minor-insight.git
   ```

2. Go into it. Run all the commands below from here.

   ```sh
   cd goggles-of-minor-insight
   ```

## Get the item data

The item data is not kept in the repository, so you download it yourself.

1. Make a folder for it. Git ignores `local/`.

   ```sh
   mkdir -p local/yaco
   ```

2. Download the first list of files:

   ```sh
   curl -f -o local/yaco/manifest.json https://yaco-api.fqegg.top/manifest.json
   ```

3. Download the second list of files:

   ```sh
   curl -f -o local/yaco/extra.json https://yaco-extra.fqegg.top/manifest.json
   ```

4. Read the first list. It names a `codex.<hash>.json` and, under `locales`, an `en.<hash>.json`.

   ```sh
   cat local/yaco/manifest.json
   ```

5. Read the second list. It names a `boss_scaling.<hash>.json`.

   ```sh
   cat local/yaco/extra.json
   ```

6. Download the codex. Replace both `CODEX_HASH` with the hash from the first list.

   ```sh
   curl -f -o local/yaco/codex.CODEX_HASH.json https://yaco-api.fqegg.top/codex.CODEX_HASH.json
   ```

7. Download the English names. Replace both `EN_HASH` with the hash from the first list. The file goes straight into `local/yaco`, not into a `locales` folder.

   ```sh
   curl -f -o local/yaco/en.EN_HASH.json https://yaco-api.fqegg.top/locales/en.EN_HASH.json
   ```

8. Download the boss scaling. Replace `BOSS_HASH` with the hash from the second list. It is saved as `boss.json`.

   ```sh
   curl -f -o local/yaco/boss.json https://yaco-extra.fqegg.top/boss_scaling.BOSS_HASH.json
   ```

9. Build the catalog, which also holds the names of raids and events. You should see how many items, raid names and event names were written, and the path of `items.json`.

   ```sh
   tools/import_yaco.py local/yaco
   ```

## Check the port against YACO

You can skip this. It checks the app's formulas against YACO's own code, and needs Node.

1. Save `src/utils/assess.ts` from [YACO's repository](https://github.com/67au/OrnaCodex) as `local/assess.ts`.

2. Build the reference table:

   ```sh
   tools/yaco_reference.mjs local/assess.ts
   ```

## Run the tests

Run the tests to check that the data is in. You should see `0 failures`. Some tests are skipped, since the recordings of the game are not in the repository.

```sh
swift test
```

If you have recordings of your own in `local/`, run `tools/test_local.sh` instead. `swift test` skips tests when the item catalog or the reference table is missing. The script stops instead and names the missing file. It ends with the number of skipped tests for each reason.

## Work in a second worktree

A worktree made by hand has none of the files that git ignores, and many tests then skip. Make it with the script instead:

```sh
tools/new_worktree.sh my-change --branch fix/my-change --issue 123
```

A new worktree needs `--issue <N>` with the number of the branch's issue, or `--no-issue` if there is none. The number is saved as `git config branch.<name>.issue` and is not looked up on GitHub.

The worktree is placed beside your checkout, in `goggles-of-minor-insight-worktrees/my-change`. It gets a new branch from `dev`, or the branch you name if that exists. The item catalog, the reference table and your recordings and lists in `local/` are links to the files in your main checkout. Run the tools that write these files in the main checkout: in the worktree they stop before writing. Builds and the rest of `local/` belong to the worktree. The script prints one line for each path.

To give an existing worktree the links, run `tools/new_worktree.sh my-change --relink`. It never removes a folder, or a file that differs from the one in the main checkout. If one is in the way, the script names it and you move it yourself. The script itself is checked with `tools/test_new_worktree.sh`.

## Draw a mock of a page

Draw a mock before you change how a page looks. `tools/mock_kit.swift` has the game's colours and typefaces, a phone and its rows. These commands build and run `tools/notice_mock.swift`, a mock of the settings for notifications. Run them from the repository root:

```sh
swiftc -parse-as-library -o /tmp/notice_mock tools/mock_kit.swift tools/notice_mock.swift
/tmp/notice_mock local/notice-mock.png
```

`tools/bar_icons.swift` draws the bar above the keyboard's keys. With `--corner` it draws the ends of the bar against the keyboard's rounded background, beside a screenshot, and prints the distance to the curve and how many names each variant cuts. The comment at the top of the file says how to build it.

To see the app's real pages, run `tools/preview_pages.sh`.

## Clean up

After a pull request is merged, run `tools/post_merge_cleanup.sh <PR>`, and add `--channel <id>` for each coms channel to close. It removes the branch's worktree, deletes the branch in your checkout and on GitHub, closes those channels and brings `dev` up to date. It refuses a pull request that is not merged, and deletes a branch only when its tip is the commit that was merged. An open channel with the branch's name is mentioned but not closed. Exit status 3 means that something is left for you to do. Each such thing has a line that starts with `left:`. Do it and run the command again. The worktree's own files in `local/replay`, `local/stitch` and `local/notices-sv` are deleted, since the tools can make them again. If it has files of its own elsewhere under `local/`, the worktree is not removed.

Run `tools/cleanup_sweep.sh` now and then, for example after a day of merges, to find what was never cleaned up: branches, worktrees, commits that are only on `test/*` branches, open channels and old processes. It removes nothing and prints the command for each line where there is one. Both scripts are checked with `tools/test_cleanup.sh`.

## Use your own identifiers

The identifiers in the project belong to the developer's team, so change them to your own.

1. Replace `io.github.krissen` with your own prefix. Write it where the command says `com.example.yourname`.

   ```sh
   /usr/bin/sed -i '' 's/io\.github\.krissen/com.example.yourname/g' project.yml Shared/SharedStore.swift
   ```

2. Check the result. You should see six lines with your prefix: the prefix, two bundle identifiers and two App Group entries in `project.yml`, and the App Group in `Shared/SharedStore.swift`.

   ```sh
   grep -n com.example.yourname project.yml Shared/SharedStore.swift
   ```

To the phone, a build with other identifiers is a different app. It is installed beside the existing one and starts with no data. To keep your data, choose Export all data in the old app, then Import data in the new one, as described in [Moving your data](../user/moving-your-data.md). Allow what the new app asks for, add its keyboard under Settings › General › Keyboard › Keyboards, and delete the old app once you have checked the new one. Deleting it removes its data.

## Generate the project and sign it

1. Generate the Xcode project. You should see `Created project at` and a path.

   ```sh
   xcodegen generate
   ```

2. Open it in Xcode:

   ```sh
   open OrnaGoggles.xcodeproj
   ```

3. Add your Apple account in Xcode, under Xcode › Settings › Accounts. A free Apple account is enough. An app signed with one stops opening after seven days, and you then build and run it again.

4. Under Signing & Capabilities, pick your team for both targets, `Goggles` and `GogglesKeyboard`.

Every `xcodegen generate` replaces the project, so pick the team again afterwards.

## Put the app on the phone

1. Turn on Developer Mode on the phone, under Settings › Privacy & Security › Developer Mode.

2. In Xcode, choose your phone as the destination, then build and run. The app does not build for the simulator.

3. The first time, trust the developer on the phone, under Settings › General › VPN & Device Management. You should then see Orna Goggles open on the phone.

4. Allow notifications when the app asks.

5. On the phone, add the keyboard under Settings › General › Keyboard › Keyboards.

## Check that it works

1. In Orna Goggles, tap Start capture and choose to share the screen.

2. Switch to Orna and open an item in your inventory. You should see a notification with its quality.

3. Open the rename dialog and switch to the Orna Goggles keyboard with the globe key. You should see the name at the top of the keyboard.

The Diagnostics page behind the gear shows which build you run: the version, the commit as `git describe` names it, the branch and the time of the build.

## TestFlight

This needs a paid Apple Developer membership. The steps make a build for [internal testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/), up to 100 App Store Connect users with access to the app. Such a build cannot be given to external testers.

1. Start from `dev` or `main` with nothing uncommitted. The build number is the number of commits on the branch, so numbers from other branches cannot be compared with it.

2. Generate the project:

   ```sh
   xcodegen generate
   ```

3. Make a Release archive. Replace `YOUR_TEAM_ID` with your team ID. You should see `ARCHIVE SUCCEEDED`, and the archive is in `build/Goggles.xcarchive`.

   ```sh
   xcodebuild -scheme Goggles -destination 'generic/platform=iOS' -archivePath build/Goggles.xcarchive -allowProvisioningUpdates DEVELOPMENT_TEAM=YOUR_TEAM_ID CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)" archive
   ```

   If signing fails because a profile does not match the `com.apple.security.application-groups` entitlement, the App Group is not registered for your team. Open the project in Xcode, pick your team under Signing & Capabilities for both targets, and check that the App Group is listed and ticked. Then run the command again.

4. In Finder, double-click `build/Goggles.xcarchive`. It opens in Xcode's Organizer. Do not open it from a shell if Xcode is not running, see the last point under "If it goes wrong".

5. Choose Validate App. The first time, App Store Connect needs an app record for the bundle identifier, and Xcode offers to create it.

6. When the validation passes, choose Distribute App, then TestFlight Internal Only.

### Upload from the command line

Instead of steps 4 to 6 you can run `tools/upload_testflight.sh`. It uploads for internal testing only, without a separate validation step. It needs an App Store Connect API key: the `.p8` file, its key ID and the issuer ID.

Write the three in a file outside the repository:

```sh
APP_STORE_CONNECT_API_KEY_KEY_ID='YOUR_KEY_ID'
APP_STORE_CONNECT_API_KEY_ISSUER_ID='YOUR_ISSUER_ID'
APP_STORE_CONNECT_API_KEY_KEY_FILEPATH='/absolute/path/to/AuthKey.p8'
```

Then check the setup, and upload. Replace `ENV_FILE` with the path of your file, or set `ORNA_GOGGLES_ASC_ENV` to it and leave the option out. The first command uploads nothing. After the second you should see `EXPORT SUCCEEDED`. The script is checked with `tools/test_upload_testflight.sh`.

```sh
tools/upload_testflight.sh --env-file ENV_FILE --dry-run
tools/upload_testflight.sh --env-file ENV_FILE
```

The app record in App Store Connect has to exist before the upload. The build number stays the number of commits, so a second upload needs a new commit.

## If it goes wrong

- The app says `No item catalog in this build`. Go through [Get the item data](#get-the-item-data) again, then generate the project and run it again.
- Xcode has lost your team. This happens every time you run `xcodegen generate`. Pick the team again.
- The build fails for the simulator. Screen capture does not build there, so use a phone.
- The app does not find your items. The game has to be set to English.
- Validating or distributing an archive from Xcode's Organizer fails at the IPA step with `Copy failed`, and the log says `rsync: --extended-attributes: unknown option`. Xcode was started from a shell and has taken the shell's `PATH`, so it runs the `rsync` from Homebrew instead of the one in macOS. Quit Xcode and start it from the Dock or Finder, or with `open -a Xcode --env PATH=/usr/bin:/bin:/usr/sbin:/sbin`.

## Data

Base stats and boss scaling come from [YACO (OrnaCodex)](https://github.com/67au/OrnaCodex) by 67au. `tools/import_yaco.py` turns YACO's published files into the small catalog the app bundles. Each entry also has the item's slot, when YACO gives one. A weapon's adornments, which YACO places with the weapons, get a slot of their own, `weapon__for_adornments_`. Equipment whose stats cannot be assessed is kept with empty stats, so that the app still recognizes it by name. The names of raids and events are in the catalog too, and a misread name is corrected against them. Without them the app keeps the names as they were read. The catalog is generated locally and is not part of this repository.
