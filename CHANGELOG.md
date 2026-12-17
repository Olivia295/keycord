# Changelog

## Unreleased

- **A MacBook's keyboard and trackpad are two devices**, as in System Settings: *Built-in Keyboard* and *Built-in Trackpad*, each with its own page. They are one HID device, so Keycord used to count them together; the clicks, scrolling, cursor travel and gestures counted so far move to the trackpad the first time it appears, and key presses stay with the keyboard.
- **No more silent stops**: when macOS gives Keycord no input, the menu bar icon turns into a warning triangle, and the menu says what to do if Keycord is already switched on in Input Monitoring (a copy signed differently, such as a new build).
- `scripts/release.sh` builds into `build/release/`, so making a release no longer replaces the copy you run from `build/` with one that Input Monitoring was not granted to.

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
