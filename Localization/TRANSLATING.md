# Translating Keycord

Keycord is a macOS menu bar app that counts how people use their keyboards, mice and trackpads:
key presses per key, typing speed (WPM), shortcuts, clicks per button, cursor travel, scroll
distance, trackpad gestures and battery levels, per device. It stores counts only, never text.
The tone is plain, calm and exact, like Apple's own system apps: short labels, sentence case,
no exclamation marks, no marketing.

## Files

- `en.json` is the source. Every other `<code>.json` has exactly the same keys.
- `context.json` says where each key appears in the code and any note for translators.
- `registry.json` lists the languages. `dnt.txt` lists names kept as written.
- Check your work: `python3 scripts/l10n.py check --only <code>` (it must print `ok`).

## Rules

1. **Keys are the English text** (or `key.*` for key names). Never change a key; translate the value.
2. **Placeholders stay exactly as in the source**: `%@` (text), `%lld` (a whole number), `%%`.
   Reorder them with positions if your grammar needs it: `%2$@ … %1$@`.
3. **Counts are plurals.** A value like `{"one": "%lld key", "other": "%lld keys"}` must use every
   plural category your language has in CLDR (`new Intl.PluralRules("<code>").resolvedOptions().pluralCategories`):
   ja/ko/zh: `other` only; de/fr/es/it/pt-BR/nl/tr: `one`, `other` (fr/es/it/pt also use `many` in CLDR:
   include it, worded like `other`); ru/uk/pl: `one`, `few`, `many`, `other`. Every branch keeps `%lld`.
4. **Numbers inside `%@`** are already formatted for the user's region ("2.5", "2,5", "42 %").
   Sentences like `%@ tennis courts`, `%@× the height of the Eiffel Tower` take a decimal number
   (1.5, 2.0, 12), so word them to read correctly for any number, e.g. Russian `теннисных кортов: %@`.
5. **macOS names must match macOS in your language**, exactly as System Settings shows them:
   Input Monitoring, System Settings, Privacy & Security, Secure Input / Secure Keyboard Entry
   (Terminal's menu item), Launch at login, Menu Bar, Notifications.
6. **Keep short things short.** Tile labels (`today`, `all time`, `day streak`, `cursor today`),
   sidebar section titles, picker items, chart labels (`L pinky`), key names (`key.*`) and column
   headers sit in narrow places: aim for no more than ~130% of the English length.
   Lowercase tile labels (`today`, `best day`) are lowercase on purpose; follow your language's
   normal casing for such small labels.
7. **Names in `dnt.txt` may stay as written** (Keycord, Wooting, VIA, HID, hidutil, USB, Bluetooth,
   CSV, JSON, macOS, Mac, Finder, Logitech, Windows, WPM, Esc, Caps Lock, Control, GHz, ANSI, ISO, JIS,
   Dock, Spotlight), and symbols
   (⌘ ⌥ ⌃ ⇧ ⌫ ⌦ → ·) always do. Where macOS itself uses a local name, use it: 蓝牙 / 藍牙 for
   Bluetooth, Bloq Mayús for Caps Lock in Spanish, ターミナル for Terminal. A word that is truly the
   same in your language (German "Status", Dutch key caps "Home") goes in `allowIdentical` for your
   language in `registry.json`.
8. **Glossary: one word per idea**, used everywhere:
   press / key press (an act of pressing a key), click, cursor travel, scrolling, trackpad, mouse,
   device, keyboard, profile (a Wooting keyboard profile), remap, heatmap, streak (days in a row),
   typing burst (a stretch of continuous typing that gets a WPM rating), active minute (a minute
   with any press or click), Overview, Typing, Pointing, Setup (the three pages of a device).
9. **Quotes and apostrophes**: use your language's typographic marks (“ ” « » „ “ 「」), not ASCII.
10. `infoplist.NSHumanReadableCopyright` is the line under the app name in the About window.
