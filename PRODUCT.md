# Product

<!-- impeccable:product-schema 1 -->

## Platform

macOS native (SwiftUI, macOS 13+, Intel and Apple Silicon). Not one of Impeccable's platform values; design mockups are made as web canvases, but every decision must hold for a native Mac window and follow macOS conventions.

## Users

Everyday Mac users with any Android phone who want photos, videos and files moved over a USB cable, without learning protocols. Typical moment: phone plugged in after a trip or a busy week, wanting the new photos on the Mac, or a file from the Mac on the phone, quickly. Developers and power users are secondary; ADB stays in the background for them.

## Product Purpose

Make wired file transfer between a Mac and any Android phone seamless: plug in, see the phone, drag files either way. Success is that a user never has to think about MTP, ADB, drivers or connection state.

## Positioning

Just works, free forever: native, open source (GPL-3.0), no Android app and no account needed, supports both MTP and ADB, installs its own adb on first run, and recovers from flaky connections on its own (keeps the phone during USB resets, takes the MTP interface from macOS's ptpcamerad). Compared against Android File Transfer, OpenMTP and MacDroid.

## Operating Context

A Mac with a phone on a cable. Users drag between Finder and the app, browse DCIM/Camera, Screenshots, Download, WhatsApp media. Folders can hold thousands of items; MTP opens can take seconds; the phone may need unlocking and "File transfer" chosen in its USB notification.

## Capabilities and Constraints

- Browse phone storage; grid (real thumbnails) and list views; new folder, rename, delete; copy to phone and copy to Mac; drag in and out; conflict prompt (replace or skip); cancel without partial files.
- Look before copying: single click previews in the side column, Expand or double-click opens a full-size viewer; video and audio stream straight off the phone.
- NEW tags for files added since the last connection; each copy shown as a boarding pass with a "Copies today" board.
- Transfers over MTP measured at about 30 MB/s on a Pixel 6 (200 MB in 6–7 s).
- Battery and free space come from ADB (`dumpsys battery`, `df`) and from MTP's BatteryLevel property; MTP cannot report charging. The MTP battery read is not yet verified on a device.
- Thumbnails: over ADB the whole photo is read and scaled while decoding (Pixel JPEGs carry no usable embedded preview); over MTP the phone's own GetThumb preview is used. Tiles are cached on disk. MTP thumbnail and streaming speed are untested.
- Haptics only via trackpad on macOS.

## Brand Commitments

- Name: Andromax.
- App icon: the black-and-white phone outline with up/down arrows (in Assets.xcassets/AppIcon.appiconset). Must be kept.
- Dark-only appearance is NOT binding; light and dark may both be designed.

## Evidence on Hand

- Tested on Pixel 6 and vivo phones. No testimonials, user counts or benchmarks beyond the measured MTP speed; do not invent any.
- Releases: GitHub Releases (skhahehe/Andromax), DMG with install script.

## Product Principles

1. The phone is the hero; protocols are invisible.
2. Never leave the user guessing: every wait says what is happening and what to do.
3. Drag and drop is the primary verb; every surface is a drop target.
4. Never lose or half-write a file.
5. Free and open, with no upsell, ever.
