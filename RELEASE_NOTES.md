# Neko Storage v1.0.1

Storage analyzer for iPad (also iPhone), iOS 17+. See exactly what iOS allows
an app to measure: device totals, this app's own sandbox, any folder you pick
in Files, and your photo library — with Force Delete multi-select batch
deletion everywhere iOS allows it.

Highlights:
- Dashboard: total / used / free with exact bytes, percent bar, Rescan.
- All Apps truth card: iOS blocks listing other apps; the complete per-app
  list is Settings > General > iPad Storage (exact steps in app).
- Sandbox scan: Documents, Library, Caches, Temporary, app bundle; largest 100
  files; Force Delete selected files; Force Clear All (Caches + Temporary).
- Folder scan: pick any Files folder, progress + cancel, categories, largest
  100 files, duplicate candidates with optional SHA-256 verification,
  Force Delete where writable.
- Photos: counts, estimated sizes, largest 50, totals by year; Force Delete
  selected items (one iOS system prompt; items go to Recently Deleted for
  30 days — empty it in Photos to fully reclaim storage).
- Plain-text report with share sheet and copy to clipboard.
- No network code, no analytics.

Install: import the IPA as a guest app in Neko Loader, or sideload standalone
with SideStore. As a Neko Loader guest it scans only its own guest container;
standalone it scans its own sandbox. Neither can see other apps — that is the
iOS sandbox. The IPA is unsigned; your sideloader signs it on install.
Verify the download with `NekoStorage_v1.0.1.ipa.sha256`.

Share sheet now presents reliably on iPad (UIActivityViewController sheet).
