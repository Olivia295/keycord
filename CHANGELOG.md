# Changelog

## 1.1.1

- **Hands, fingers and finger travel are now marked as estimates.** Keycord knows which key you press, not which hand or finger presses it. Those two cards apply the standard touch-typing chart to your keys, and 1.0.0 and 1.1.0 showed the result as if it were measured. They now say *(estimate)* and explain how the numbers are worked out, in all 15 languages. The numbers themselves are unchanged.

## 1.1.0

Changes from a study of what users of 20 similar apps report (`docs/ux-audit-2026-12.md`: 46 items, each with its source and what Keycord does about it).

- **A MacBook's keyboard and trackpad are two devices**, as in System Settings: *Built-in Keyboard* and *Built-in Trackpad*, each with its own page. They are one HID device, so Keycord used to count them together; the clicks, scrolling, cursor travel and gestures counted so far move to the trackpad the first time it appears, and key presses stay with the keyboard.
- **Easier to find**: the welcome screen says Keycord lives in the menu bar and how to get it back when the icon is hidden behind the notch; *Show in the Dock*; global shortcuts to open Keycord and to pause or resume counting.
- **Counting doesn't stop silently**: when macOS gives Keycord no input, the menu bar icon turns into a warning triangle and the menu says what to do, also when Keycord shows as switched on in Input Monitoring but the permission belongs to a differently signed copy. The input listeners reopen after sleep; a watchdog notices when a mouse moves the cursor but its input no longer reaches Keycord, reopens them, and if that fails says so. VoiceOver reads the menu bar item as "Keycord, 1,234 keys today".
- **Your history is safer**: one automatic backup a day for 7 days, restorable from *Settings → Data*; *Delete what was counted in* an excluded app.
- **Fits more people**: a day can start as late as 6:00; ANSI, ISO and JIS heatmaps, found automatically; choose what the menu shows; *Pause for 1 Hour* and *Pause Until Tomorrow*; *Don't Count in <app>* from the menu.
- **Kinder break reminders**: they wait during calls and full-screen apps, can be put off by 10 minutes, count a pause of 2, 5 or 10 minutes as a break, and the menu shows when the next one is due. A daily key-press limit sends one notification a day.
- **Fixes**: every language appeared twice in the language list; long device names are cut so "#1" and "#2" stay visible, with the full name on hover; a wider sidebar.
- **For developers**: `scripts/release.sh` builds into `build/release/`, so making a release no longer replaces the copy you run from `build/` with one that Input Monitoring was not granted to.

## 1.0.0

The first public release.

- **Every keyboard, mouse and trackpad on its own**: key presses per key, typing speed, shortcuts, apps, hands and fingers, a heatmap; clicks per button, cursor travel and scrolling measured on the physical display, gestures, where on each display you click. An overview adds them up.
- **Each pointer event is credited to the device macOS says sent it**, even with a mouse utility such as Logitech Options+ running.
- **Wooting**: switch the four profiles from the menu bar or automatically by app, and see how deep each key press goes.
- **VIA / QMK** keyboard details, and per-model remaps (⌘/⌥ swap, Caps Lock → Esc or Control) with macOS's own `hidutil`.
- **Settings**: what the menu bar shows, excluded apps, no counting while Secure Input is on, low battery alerts, a break reminder, backup and restore.
- **15 languages**: English, 简体中文, 繁體中文, 日本語, 한국어, Deutsch, Français, Español, Italiano, Português (Brasil), Nederlands, Polski, Türkçe, Русский, Українська.
- **Private by design**: only counts are stored, never text, key order or the cursor's path, and nothing leaves the Mac.

Requires macOS 14 or later, on Apple silicon or Intel.
