# IPARenamer

Rename IPA files on your iPhone from the real values inside each IPA.

Pick one or many `.ipa` files from the Files app. See the real name, version, build and bundle ID before anything changes. Apply one naming pattern to all of them at once. No jailbreak. No computer.

**I'm here helping the community and would appreciate your help. Venmo me at https://venmo.com/u/Frank-Contreras-80**

## Download and install

1. Open the [latest release](https://github.com/batmanut801-sketch/ipa-renamer/releases/latest).
2. Download the `IPARenamer-<version>-<build>.ipa` file. The release and its files are public, so you do not need a GitHub account.
3. Open the file in LCSign or FlareStore on your iPhone and sign it with your own certificate.
4. Install the signed app.

The app is built unsigned in GitHub Actions. It works on iOS 17 and later (tested for iOS 26 in mind).

## Features

| Feature | What it does |
| --- | --- |
| Pick many IPAs | Uses the Files picker (document picker). Select one or many `.ipa` files at once, from any folder (On My iPhone, iCloud Drive, app folders). You can also pick a folder to add every `.ipa` inside it, or use Share → IPARenamer. Works in place, without copying the files into the app. Non-`.ipa` picks are skipped with a clear message. iCloud files are downloaded first if needed. |
| Read inside the IPA | Opens the zip, finds `Payload/<Something>.app/Info.plist`, and reads only that entry. Nothing is unzipped to disk. |
| Real values on each row | Shows display name, bundle name, version (`CFBundleShortVersionString`), build (`CFBundleVersion`), bundle ID (`CFBundleIdentifier`) and the `.app` folder name as a fallback. |
| Live preview | Shows old name → new name for every file before anything is touched. |
| Batch rename | Applies the selected pattern to all selected IPAs in one tap. |
| Rename in place | Renames the real file in the same folder. If that is not allowed, it copies to the new name in the same folder, then removes the old file. |
| Safe fallback | If the folder cannot be changed, it saves a renamed copy in the app folder under `Renamed/` and says so in the log. |
| Collisions | If the new name already exists, `-1`, `-2`, and so on are added. |
| Find Duplicates | Scans your picked IPAs for duplicates: same file content (SHA-256 hash), and same bundle ID + version. At first the copy with the highest version and build is kept (for example, build 12 stays and build 10 is removed), and on a tie the first file picked is kept. Tap any copy in a group to keep it instead. Shows a preview list with the version and build of every copy. The **Move to Old Copies folder** option is on by default (in Settings → Duplicates and on the Find Duplicates screen): removed copies go to Files → On My iPhone → IPARenamer → Old Copies, and nothing is deleted. Turn the option off to delete the copies for good. Shows how much space is freed when deleting, asks for confirmation, and writes the result to `Logs.txt`. |
| App icon | A home screen icon: a dark charcoal-navy package box with a blank cream tag and an indigo/teal glow. |
| Built-in presets | `Name-Version-Build`, `Name-Version`, `Name (Bundle Name)`, `BundleID-Version`, `Name_Version_Build`, `Name.Version.Build`, `BundleID-Version-Build`. |
| Your own presets | Add, edit, rename, reorder and delete presets in Settings → Presets. Saved on the phone. |
| Easy options | Edit these in Settings → Presets: choose the separator (`-`, `_`, `.`, space, none or your own), the field order, and an optional prefix and suffix. A live example is always shown on the main screen. |
| Log | Open it from Settings. Shows every rename, every move, every skip and every IPA that failed to read, with the reason. Saved to `Logs.txt` in the app folder. |
| Clean dark design | Deep navy background with a soft glow, rounded cards, one blue accent color and large readable text. Preset fields and the Old Copies option live in Settings, so the main screen stays simple. |

## How to use

1. Tap **Choose IPA Files** and pick one or many `.ipa` files from the Files app. You can also pick a folder that contains `.ipa` files, or send a file with Share → IPARenamer.
2. Wait a moment. Each row shows the real values from inside the IPA and the new name.
3. Tap a preset chip. To change fields, order, separator, prefix or suffix, open the gear icon → **Settings → Presets → Edit Presets**. The example and every row update at once.
4. Tap **Rename N Files**.
5. To remove duplicate copies, tap **Find Duplicates**. Check the list of copies to keep and copies to move. Tap any row to keep that copy instead. The copy with the highest version and build is kept first. The **Move to Old Copies folder** option is on by default, so removed copies go to the app's `Old Copies` folder and nothing is deleted. You can also change this option in **Settings → Duplicates**. Turn the option off to delete the copies for good and free space. Confirm in the alert to start.
6. Open the gear icon (Settings) to edit presets, change the Old Copies option, see the log and open the Venmo link.

## Naming presets

A preset is a list of fields in order, a separator, and an optional prefix and suffix.

| Field | Value used |
| --- | --- |
| Name | `CFBundleDisplayName`, then `CFBundleName`, then the `.app` folder name |
| Bundle Name | `CFBundleName`, then the `.app` folder name, then `CFBundleDisplayName` |
| Version | `CFBundleShortVersionString` |
| Build | `CFBundleVersion` |
| Bundle ID | `CFBundleIdentifier` |

- Fields with no value are skipped.
- Characters that are not safe in a file name (`/`, `:`, `\`, control characters) are replaced or removed.
- Example: `Name-Version-Build` with `Example App`, `1.2.3`, `45` gives `Example App-1.2.3-45.ipa`.
- Prefix and suffix are added around the joined fields. Example: prefix `[` and suffix `]` gives `[Example App-1.2.3-45].ipa`.

You can edit built-in presets too in **Settings → Presets**. **Settings → Reset Built-in Presets** restores them and keeps your own presets.

## Where files go

- **Normal case:** the `.ipa` is renamed in the same folder you picked it from. The row updates to the new name.
- **Folder is read-only for the app:** the app copies the file to the new name in the same folder, then removes the old file.
- **In-place rename and copy both fail:** the app saves a renamed copy in its own folder and logs the reason. Open the Files app, go to **On My iPhone → IPARenamer → Renamed**.
- **Same name already taken:** `-1`, `-2`, and so on are added before `.ipa`.
- **Name is already correct:** the file is skipped and logged as skipped.

## Old Copies

Find Duplicates has a **Move to Old Copies folder** option. It is on by default. You can also change it in **Settings → Duplicates**.

- Removed duplicate copies go to Files app → **On My iPhone → IPARenamer → Old Copies**.
- Nothing is deleted while the option is on. The copies stay there until you remove them yourself.
- A name that is already taken in Old Copies gets `-1`, `-2`, and so on.
- Turn the option off to delete removed copies for good. The confirmation alert tells you which action will run.
- Tap any copy in a group to keep it instead of the copy picked for you. The copy with the highest version and build is picked first.

## Log

The log is saved in two places:

- **In the app:** Settings (gear icon) → View Log.
- **As a file:** `Logs.txt` in the app folder: Files app → On My iPhone → IPARenamer → Logs.txt. File sharing is turned on, so you can open it or share it from the Files app.

Each line has a date, a tag (`RENAMED`, `MOVED`, `DELETED`, `SKIPPED`, `FAILED`, `INFO`) and a message. Find Duplicates writes one line per removed copy and one summary line. A moved copy says where it went in `Old Copies`. A deleted copy says how much space was freed. Read errors include the reason, for example a missing `Info.plist` or a damaged zip.

## Builds and versions

- The app is built in GitHub Actions on a macOS runner. Nothing is built on a PC.
- Every push to `main` (or a manual **Run workflow**) builds an unsigned IPA and publishes a GitHub release.
- Tag format: `ipa-<build>`, for example `ipa-1`, `ipa-2`.
- Version: `1.0.5` is the current version. Each new build moves the build number forward by one. The version is `1.0.5` unless you start a manual run with a new version, for example `1.0.6`.
- Release files: `IPARenamer-<version>-<build>.ipa`.

## Project layout

| Path | Purpose |
| --- | --- |
| `IPARenamer/IPARenamerApp.swift` | App entry point |
| `IPARenamer/ContentView.swift` | Main screen: picker button, presets, example, file rows, duplicates button, rename button |
| `IPARenamer/Theme.swift` | Shared dark colors, gradients, page background and card style |
| `IPARenamer/IPAReader.swift` | Read-only zip reader and `Info.plist` parser (no full unzip) |
| `IPARenamer/Naming.swift` | Builds file names from presets and cleans unsafe characters |
| `IPARenamer/Renamer.swift` | In-place rename, copy fallback, export fallback, collision handling |
| `IPARenamer/LogStore.swift` | Writes `Logs.txt` in the app folder |
| `IPARenamer/AppModel.swift` | App state: files, presets, logs, rename job, duplicate scan and removal jobs |
| `IPARenamer/Duplicates.swift` | Duplicate detection: SHA-256 file hash, bundle ID + version grouping, newest version + build kept first, tapping a copy to keep it, space formatting |
| `IPARenamer/OldCopies.swift` | Moves removed duplicate copies to the `Old Copies` folder and picks free names |
| `IPARenamer/DuplicateFinderView.swift` | Duplicate preview list, tap a row to keep that copy, Old Copies option, confirmation alert |
| `IPARenamer/Assets.xcassets/AppIcon.appiconset/` | App icon (1024x1024 PNG, added by the build workflow) |
| `IPARenamer/PresetListView.swift` | Preset list and editor (opened from Settings) |
| `IPARenamer/SettingsView.swift` | Settings: About, Venmo link, presets, Old Copies option, log |
| `IPARenamer/DocumentPicker.swift` | Files picker (multiple selection, folder pick, no copy) |
| `project.yml` | XcodeGen project definition |
| `.github/workflows/build.yml` | Build and release workflow |

## License

MIT. See [LICENSE](LICENSE).
