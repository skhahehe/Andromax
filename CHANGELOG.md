# Changelog

Every push to `main` is released automatically with the next patch version (see the README). Dates are when the release was built.

## 1.0.4 — 2026-12-28

### Settings you can actually use
- **Appearance:** System, Light or Dark. The whole app switches immediately, and the ink-and-yellow look has a proper dark version (photos and videos still sit on black, and text on yellow stays dark).
- **General:** default view (grid or list), tile size (small, medium, large), sort files (newest first or by name), show hidden files, preferred connection (automatic, ADB or MTP), and open phones at (main storage or Camera photos).
- **Copies & Viewer:** choose where Copy to Mac saves (Downloads by default), Show in Finder after copying, and autoplay videos in the big viewer.
- **Cache:** live sizes and Clear Cache (from 1.0.3).
- **About:** version, developer, links to the source, issues, changelog and releases, and the license and credits.

## 1.0.3 — 2026-12-28

### Cache control
- New **Settings** window (Andromax → Settings…, ⌘,) with a **Cache** section that updates live while it's open: thumbnail cache used out of 1 GB with a bar, temporary files, and a **Clear Cache** button.
- The thumbnail cache is capped at **1 GB**. Once it reaches that, the tiles looked at longest ago are removed first, down to 900 MB, so it doesn't trim again after every new tile. It's checked at launch and every 100 new tiles. Opening a tile counts as using it.
- Temporary full files (made for previews and drags to Finder) now live in their own folder. They're deleted when the phone disconnects, when Andromax quits, and at the next launch after a crash.

## 1.0.2 — 2026-12-28

- Added this changelog and `PRODUCT.md` (who Andromax is for, what it promises, and the principles the design follows).

## 1.0.1 — 2026-12-28

A redesign, plus big speed-ups for browsing photos and watching videos.

### New look
- Ink on light panels with one alert yellow and condensed figures.
- Phone header in the sidebar: name, connection, **free space and battery** (with a charging mark over ADB), and a storage bar. Battery now comes over MTP as well as ADB.
- Folder shortcuts: Phone, Camera, Screenshots, Download, Documents, WhatsApp Images (with fallbacks for phones that keep them elsewhere).
- Big one-step screens for plugging in, unlocking and tapping Allow.
- A yellow "MAC → PHONE" highlight when files are dragged onto the window, and yellow highlighting of search matches.

### See before you copy
- **Grid view** with real photo and video thumbnails; folders as compact rows above the files. Grid/list toggle in the toolbar.
- **Single click previews** a file in the side column: photos at full size, videos and music with a player, PDFs and text.
- **Expand** (or double-click, or Space) opens a full-size viewer with previous/next, ← → and Esc, file facts and Copy to Mac.
- Double-click no longer copies straight to Downloads; copying lives in the toolbar, the right-click menu and the previews.

### Video streaming
- Videos and audio play straight off the phone, even multi-GB files, starting in about a second with full seeking.
- Read in cached 4 MB chunks, three at a time, keeping about 64 MB loaded ahead of the playhead (roughly 10 s of 4K video).
- Uses ranged reads: `dd` over ADB and GetPartialObject over MTP.

### Copies
- Every copy shows as a **boarding pass**: from, to, files, size, live speed, time left, progress and Cancel, then Arrived (with Show in Finder).
- A **Copies today** board lists each copy with its direction, size, status and time.
- **NEW tags** on files added since the phone was last connected, with a strip that copies all of them to the Mac in one click.

### Faster and lighter
- Thumbnails load lazily: only tiles on screen, after a short pause, at most four at once, cancelled when scrolled away. They're cached on disk, so each file is read from the phone once.
- Fixed thumbnails that showed grey: Pixel photos carry no usable embedded preview, so the whole photo is now read and scaled while decoding.
- Full photos in the preview are read directly and swapped in with no spinner (about half a second for a 4 MB photo).
- A single click selects at once instead of waiting out the double-click delay.
- Item lists are filtered and sorted once per change instead of on every redraw (big folders stay smooth).
- Transfer progress redraws at most 15 times a second instead of on every callback.
- Folders you have opened reopen instantly and refresh in the background; sidebar shortcuts highlight on click.
- Battery and free space refresh every 15 s and right after each copy.
- Files are sorted newest first, like the phone's gallery; folders stay A–Z.

### Fixes
- Tiles can now be selected and opened with VoiceOver and other assistive tools.
- Fixed a crash when playing video (SwiftUI's `VideoPlayer` on macOS); the native AVKit player is used instead.

### For contributors
- **Demo mode:** start the app with `-demo YES` to get a made-up "Pixel 8" with generated photos. It never touches a real device. The README screenshots use it.
- README: screenshots, new features and the updated project layout.

## 1.0.0 — 2026-10-16

First release.

- Native SwiftUI app, universal for Intel and Apple Silicon (macOS 13+).
- Browses any Android phone over **MTP** (File Transfer) or **ADB** (USB debugging). A phone offering both shows up once, with a switch.
- Drag files and folders in from Finder; copy or move to the Mac; new folder, rename, delete, search, sort, hidden files.
- Live progress with speed, a transfer queue and cancel. Asks before replacing files on the phone, and never overwrites anything on the Mac.
- Fast listing of folders with thousands of photos, using a patched libmtp with a bulk children request.
- Sets up Google's platform-tools (`adb`) on first run if the Mac has none.
- Recovers from flaky connections: keeps the phone during USB resets and takes the MTP interface from macOS's camera service.
- DMG with an install script, built and released by GitHub Actions on every push to `main`.
