# Changelog

<!--
The website reads this file. One section per version, newest first:

## [0.2.0] - 2026-12-15
- What changed

The number must match the release tag without "v" (tag v0.2.0 -> 0.2.0). Add the date when you release.
-->

## [1.0.0] - 2026-12-12

First stable release.

- Check for updates when the app opens and from Benz Mirror > Check for Updates. A new version is downloaded only when you click, and it is checked against the published SHA-256.
- A warning when the picture stays black because an app such as Netflix blocks mirroring.
- Every app list (Separate Display, Keymap, Database, Logcat, Traffic) now shows the app names you read on the phone instead of package names.
- Phone clipboard sync to the Mac is on by default, and can be turned off in Settings > Input > Clipboard.
- Back, Home and Recents sit at the bottom of the control rail in every mode.
- The Settings window can be resized, and long rows wrap.
- The website FAQ now describes the clipboard sync and the update check, in all 13 languages.

## [0.1.0-beta.2] - 2026-11-30

- Gaming mode: Armoury-style HUD with real frame rate, CPU temperature and per-game memory, opacity setting, and a keymap that pauses while the phone keyboard is open.
- Delete a keymap profile (it goes to the Trash).
- Scrolling: separate profiles for Normal, Developer and Gaming with speed, acceleration and reverse, custom scrolling per game, and a swipe on the trackpad now flips a whole page (for example in TikTok).
- Touchpad and mouse tuning: tap tolerance, pinch sensitivity and mouse wheel speed.
- Database: a code-style query editor with highlighting, autocomplete and Run Selected.
- Inspector: hints when a WebView or a self-drawn screen cannot be read.
- Quick Toggles ask before turning off the last phone connection only.
- Indonesian text rewritten to sound natural.
- Benz Dev Lab, a test app for Developer mode, in Tools/DevLab.

## [0.1.0-beta.1] - 2026-11-28

First beta. Tried so far on one phone (Samsung Galaxy S23, Android 17); expect rough edges.

- Mirror and control an Android phone from the Mac, with hardware video decoding and audio.
- Normal, Gaming and Developer modes with a customizable control rail (horizontal for landscape pictures).
- Game keymaps with an editor, macros, rapid tap, swipe and game controller bindings.
- Copy files from the Mac and paste them into phone apps such as WhatsApp.
- Stream to OBS locally, Stream Mode, screen recording, GIF export and screenshots.
- Developer tools: Logcat, UI inspector, performance HUD, quick toggles with network speed profiles, API log and database viewer.
- Look inside a debug app to see the contents of its HTTP and HTTPS calls (uses the profiler from your own Android Studio).
- Wireless setup, multiple phones, Mini Mirror, closing the window disconnects while the app stays in the Dock.
- Editable menu shortcuts, choosable adb program, and 13 languages with English as the fallback.
