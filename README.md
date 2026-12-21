# Neko Storage

A storage analyzer for iPad (also runs on iPhone) that shows exactly what it is
allowed to measure on iOS: device totals, its own app sandbox, any folder you
pick in Files, and your photo library. With **Force Delete** multi-select batch
deletion everywhere iOS allows it.

- Bundle ID: `dev.dreedxxz.nekostorage`
- Version: 1.0.0 (1)
- Requires: iOS 17.0 or later
- No network code, no analytics, no accounts. Everything is measured on-device.

## The honest iOS limit (read first)

iOS does **not** let any sideloaded app list other apps or their data sizes, and
no app can scan the whole filesystem. That is the iOS sandbox, and it applies to
every storage-cleaner app on iPad without a jailbreak. Neko Storage does not
fake that data.

The only complete per-app list is built into iOS:

**Settings > General > iPad Storage** — every app shows App Size plus
Documents & Data, biggest first. Tap an app there to Offload or Delete it.

Force Delete has the same hard limit: it can delete this app's own
Documents / Caches / Temporary files, files inside a folder you picked (if that
folder is writable), and Photos items you select. It **cannot** force delete
other apps, their data, or system files, and it never deletes its own app
bundle. To remove another app: long-press its icon > Remove App > Delete App,
or Settings > General > iPad Storage > app > Delete App.

## Install

Download `NekoStorage_v1.0.0.ipa` from the GitHub release, then install it one
of two ways:

1. **As a guest app inside Neko Loader** — import the IPA in Neko Loader.
   In this mode the Sandbox tab scans only Neko Storage's own guest container.
2. **Standalone via SideStore** (or another sideloader) — the Sandbox tab then
   scans Neko Storage's own sandbox.

Either way, neither mode can see other apps. A free Apple ID signature still
expires in 7 days and needs refresh like any sideloaded app.

## Features and tap paths

### Dashboard tab
- Device total capacity, used, free (exact bytes), percent-used bar, last
  scan time.
- **Rescan Device + Sandbox** button with progress state.
- "All Apps — The Honest Truth" card: why no app can list other apps, the exact
  Settings > General > iPad Storage steps, and an **Open This App's Settings**
  button (iOS does not allow jumping straight to iPad Storage).
- Quick summary cards for Sandbox, Photos, and Picked Folder.
- Force Delete limits card.

### Sandbox tab (this app only)
- Tap **Scan Sandbox**: Documents, Library, Library / Caches, Temporary (tmp),
  and App Bundle sizes with file/folder counts. Caches is counted once (it is
  inside Library). Category totals and the largest 100 files with name,
  relative path, exact size, modified date, and type. Tap any file for detail.
- **Force Delete**: tap **Select** above Largest Files, check files (or
  **Select All** / **Deselect**), then tap the red **Force Delete N Items —
  size** button. One summary confirmation, then everything selected is deleted
  in one batch with progress, a result sheet (deleted count, space freed,
  failed items with reasons), and an automatic rescan. App bundle and protected
  Library files are locked and cannot be selected.
- **Force Clear All (Caches + Temporary)**: one batch, one confirmation.
- **Clear Caches** and **Clear Temporary** separately, each with confirmation
  and a result sheet.

### Folder tab (any folder you pick)
- Tap **Pick Folder** and choose a folder in Files (Downloads, a cloud folder,
  an external drive). Recursive scan with live progress and a **Cancel Scan**
  button. The last folder is remembered (security-scoped bookmark) —
  **Rescan Remembered Folder** reuses it.
- Total size, file/folder counts, largest 100 files, category totals
  (Video / Audio / Images / Documents / Archives / Apps-IPA / Other).
- Duplicate candidates grouped by same name + same size, labeled as candidates
  (not proven duplicates). Tap **Verify SHA-256** to confirm a group by hash
  (files up to 256 MB each, so the app never freezes on huge files).
- **Force Delete**: Select / Select All / Deselect, then the red Force Delete
  button. Works only where the picked folder is writable; read-only or failed
  files are listed per file in the result sheet.

### Photos tab
- Tap **Scan Photos** and allow access. Counts of photos/videos, estimated
  total size, largest 50 items (type, creation date, dimensions/duration,
  estimated size), and totals by year. Sizes are labeled **estimated** because
  iOS has no public exact per-asset size API.
- Limited or denied access is explained with the exact path:
  Settings > Privacy & Security > Photos > Neko Storage > All Photos.
- **Force Delete**: Select / Select All / Deselect, then the red Force Delete
  button. iOS shows **one system confirmation prompt** — no app can bypass it.
  Deleted items go to Photos > Albums > Recently Deleted for 30 days, and
  storage is only fully reclaimed after you empty Recently Deleted in the
  Photos app. This is not a permanent erase, and the app says so.

### Report tab
- Tap **Generate Report** for a plain-text report (device, sandbox, folder,
  Photos, largest files), then **Share Report** or **Copy to Clipboard**.

## Build

The IPA is built by GitHub Actions on a macOS runner (`.github/workflows/build.yml`):
XcodeGen generates the project from `project.yml`, `xcodebuild` builds unsigned
for iphoneos/arm64, and the `.app` is packaged as `NekoStorage_v1.0.0.ipa` with
a SHA-256 checksum, uploaded as a build artifact and attached to the `v1.0.0`
GitHub release. The IPA is unsigned; your sideloader signs it on install.

## License

Original code written for Dreedxxz. Not affiliated with SD Maid or any Android
storage tool; no third-party assets, names, or logos are used.

## Testing (CI gate)

Every push runs XCUITests on an iPad simulator in GitHub Actions **before**
the IPA is packaged. If any test fails, the build fails and no IPA/release
is published. Tests cover every function end to end on seeded test data
(DEBUG-only seed hook, compiled out of Release builds): Dashboard rescan,
all five tabs, rotation, Sandbox scan + file detail, actual Force Delete,
Force Clear All, Clear Caches/Temporary, the system folder picker, seeded
folder scan with duplicate candidates + SHA-256 verification + actual
folder Force Delete, Photos permission/scan + actual Photos Force Delete,
and report generation + copy + share sheet. The simulator screen is
recorded during the tests; the test log, screenshots, and recording are
uploaded as the `neko-storage-test-results` artifact on every run, and the
recording is attached to the release.
