# Keycord

A small SwiftUI menu bar app that knows which keyboards, mice and trackpads are connected and does a few useful things with each one.

![Keycord's overview: today's keys, clicks, cursor travel and scrolling, how typing and pointing split, and the last 14 days](docs/screenshots/overview.png)

## Install

- **Download** `Keycord-<version>.dmg` from [Releases](https://github.com/Olivia295/keycord/releases), open it and drag Keycord to Applications. Releases are signed and notarized by Apple.
- **Homebrew**: `brew install --cask Olivia295/tap/keycord`
- Needs macOS 14 or later, on Apple silicon or Intel. To count keys and clicks, Keycord asks for Input Monitoring. It stores counts only, never what you type.

| Menu bar | Typing | Pointing |
|---|---|---|
| ![The menu bar popover with every connected device and today's counts](docs/screenshots/menu.png) | ![A keyboard's Typing page: punch card, typing speed, estimated hands and fingers, heatmap](docs/screenshots/typing.png) | ![A mouse's Pointing page: buttons, where you click on each display, cursor travel, scrolling](docs/screenshots/pointing.png) |

## What it does

- **Menu bar**: quick controls only: which devices are connected, today's keys and clicks, the time to the next break, the Wooting profile switch and the remap switches, pausing for an hour or until tomorrow, and *Don't Count in <app>* for the app you were just using. The menu bar item itself can show today's keys, clicks or both, with a choice of icon, and a low device's battery level; it turns into a warning triangle when Keycord gets no input. Which sections the menu shows is up to you.
- **Keycord window** (*Open Keycord* in the menu, ⌘O, or open the app again while it runs): an **Overview** of today across every device, then every keyboard, mouse and trackpad in a sidebar, including ones not plugged in now. Each device has a **Typing** page (keyboards), a **Pointing** page (mice, trackpads and the laptop's trackpad) and a **Setup** page (name, counting, profile names, per-app switching, remaps, device details, export, reset). ⌘0 Overview, ⌘1 Typing, ⌘2 Pointing, ⌘3 Setup, ⌘, Settings. The app shows in the Dock while this window is open, or always if you turn on *Show in the Dock*. Optional global shortcuts open the window (⌃⌥⌘K, ⌥⌘K or ⌃⌥K) and pause or resume counting (the same with P).
- **Settings** (in the sidebar): *General* (language, units, launch at login, Dock icon, pausing, mouse and trackpad counting, the hour a day starts, keyboard shortcuts, permission), *Menu Bar* (what the item and the menu show), *Privacy* (skip Secure Input, excluded apps and deleting what was counted in them), *Notifications* (battery threshold, break reminder, daily limit) and *Data* (backup, restore, automatic daily backups, reset all). The layout follows LinearMouse and Ice; the options come from what WhatPulse, Stats, iStat Menus, LinearMouse, Timing, Time Out and Stretchly offer, and from what their users ask for (see `docs/competitors.md` and `docs/ux-audit-2026-12.md`).
- **15 languages**: English, 简体中文, 繁體中文, 日本語, 한국어, Deutsch, Français, Español, Italiano, Português (Brasil), Nederlands, Polski, Türkçe, Русский, Українська. Keycord follows the Mac's language, or the one picked in *Settings → General*. Numbers, percentages, hours, dates and distances use the region's format; *Units* switches distances between metric and imperial.

- **Recognises keyboards**: brand, model, USB / Bluetooth / 2.4G receiver, firmware, battery. Two identical keyboards show up as two separate keyboards, numbered "#1" and "#2". The brand comes from the product name when the vendor ID is shared: Keychron K-series boards over Bluetooth report Apple's ID, Akko and MonsGeek share one, and many small brands use a chip maker's ID. Receivers and boards with generic names ("USB Receiver") get their model name from usb.ids.
- **Mice and trackpads**: clicks per button (left, right, middle, back, forward), double-clicks, cursor travel and scrolling measured on the physical display, trackpad gestures (pinch, rotate, swipe, smart zoom), the apps you click in, a 7×24 punch card, and **where you click** on a coarse 32 × 20 grid of each display. Each event is credited to the device that made it (see *How it works*).
- **Overview**: today's keys, clicks, cursor travel and scrolling; how your active minutes split between typing and pointing; keys and clicks per day for two weeks; and every device's share today.
- **Not everything that types is a keyboard**: security keys like a YubiKey (which types one-time passwords) are listed under *Other devices* and are not counted unless you turn counting on. Key codes sent by a mouse's macro buttons count as key presses on that mouse.
- **Per device**: rename it, turn counting off, and export its counts as CSV (daily keys, per key, daily clicks and distances) or JSON.
- **Low battery alerts**: one notification when a wireless keyboard or mouse drops to the chosen level (5–30%, 15% by default), and another only after it has been charged; a red warning in the menu meanwhile.
- **Excluded apps**: per app, either *Count nothing* or *Count, without app or shortcuts* (WhatPulse's two levels). Presses made while macOS Secure Input is on (password fields, Terminal's Secure Keyboard Entry) are skipped by default.
- **Break reminder**: optional, after 20–90 minutes of typing and clicking with no pause of 2, 5 or 10 minutes (your choice). It waits while a call is on (camera or microphone in use) or a full-screen app is in front, and can be put off by 10 minutes from the notification. A **daily limit** sends one notification when today's key presses pass 5,000–50,000.
- **Days that suit you**: a day can start at midnight or as late as 6:00, so a late evening stays on one day.
- **Backup and restore**: one JSON file with every statistic and setting, for keeping a copy or moving to another Mac. Keycord also keeps one automatic backup a day for the last 7 days (`Backups` in the data folder), restorable from *Settings → Data*.
- **Counting doesn't stop silently**: the HID listeners are reopened after sleep, and if macOS keeps moving the cursor while no input reaches Keycord, it reopens them and then says so.
- **ANSI, ISO and JIS heatmaps**: the heatmap takes the key shape of each keyboard (a tall Return and a key left of Z on ISO, ¥, ろ, 英数 and かな on JIS), found from keys only that shape has or the Mac's own keyboard type, or set on the device's Setup page.
- **Key labels follow your keyboard layout**: on AZERTY, QWERTZ or Dvorak the heatmap and shortcut names show your letters (⌘A on AZERTY is recorded as ⌘A, not ⌘Q). With an input method such as Pinyin or a Cyrillic layout, the Latin layout under it is used, as macOS does for shortcuts.
- **Wooting profiles**: reads and switches the 4 hardware profiles, then reads the profile back to confirm the switch worked. It can also switch profiles automatically depending on which app is in front.
- **VIA / QMK keyboards** (Keychron, KBDfans, Keebio and others): shows the VIA protocol version, layer count and uptime.
- **Key counts for each keyboard**, on the Statistics page:
  - **When**: a 7×24 punch card, a 6-month calendar, streaks, best day and active minutes.
  - **How fast**: typing speed measured in bursts of 25+ characters, with typical and best WPM.
  - **Rows, hands and fingers**: how much you use each row, and an *estimate* of the load on each hand and finger and of finger travel. macOS reports which key was pressed, never which finger pressed it, so the estimate applies the standard touch-typing chart (distances from the home keys on a 19.05 mm grid) and is marked as one in the app.
  - **Habits**: correction rate (⌫/⌦), top ⌘/⌃/⌥ shortcuts, and the apps you type in.
  - **Hardware**: presses per Wooting profile; **press depth** on Wooting (how far each press goes, average depth and bottom-out rate, read from the analog interface); a lifetime odometer comparing every keyboard Keycord has seen.

  Only aggregate counts are stored, never the order of keys or any text, so what you typed cannot be rebuilt from the data. For mice and trackpads the same goes for the cursor: totals, distances and the coarse click grid, never a path or the time of a click. `testEncodedStatsHoldOnlyAggregates` and `testEncodedPointerStatsHoldOnlyAggregates` check the saved JSON for this.
- **Remaps for one keyboard model only**: swap ⌘/⌥ (for Windows-layout keyboards), Caps Lock → Esc, or Caps Lock → Control. These use macOS's own `hidutil`, so no driver or root access is needed. They stay on while Keycord runs and are removed when you quit.

## Build from source

Double-click `start.command`, or run:

```bash
./start.sh
```

It runs the tests, builds `build/Keycord.app` and opens it. A keyboard icon appears in the menu bar. If a Wooting is connected, the icon also shows the active profile number.

Counting keys and clicks needs **Input Monitoring**. On a new install a welcome sheet explains what Keycord stores and asks for it; you can also click *Allow…* in the menu and turn on Keycord in System Settings → Privacy & Security → Input Monitoring. Mouse and trackpad counting can be turned off on its own in *Settings → General*.

## Try it with 24 devices

```bash
.build/debug/Keycord --simulate        # 24 sample devices from 11 brands, with demo counts
```

The sample set (`SimulatedDevices`) covers Wooting (three generations), Keychron (USB, Bluetooth, two identical boards), ZSA, MonsGeek, Logitech (Bolt receiver, MX Keys, MX Master 3S, G502), Apple (Magic Keyboard over Bluetooth and USB, Magic Mouse, Magic Trackpad, the built-in keyboard and trackpad), Razer, Corsair, HHKB, a no-name Holtek board and a YubiKey. Their IDs come from usb.ids, QMK `keyboard.json` files and the Wooting SDK; their interface layouts follow what each kind of device reports. In this mode nothing is read from or written to disk, and no keyboard or `hidutil` setting is touched.

## Command line

```bash
swift run keycordctl probe             # list keyboards, mice and trackpads, interfaces and capabilities
swift run keycordctl probe --simulate  # the same for 24 simulated devices from 11 brands
swift run keycordctl profile           # read the active Wooting profile
swift run keycordctl profile 2         # switch to profile 3 (0-based index) and confirm
swift run keycordctl analog-raw 10     # read the Wooting analog interface for 10 s (press keys meanwhile)
```

See [CONTRIBUTING.md](CONTRIBUTING.md) to help, [SECURITY.md](SECURITY.md) to report a vulnerability, and [docs/competitors.md](docs/competitors.md) for how Keycord compares with WhatPulse, Wootility, Karabiner-Elements, Pulse and 10 other tools, each with its source linked.

## Icon

The artwork (`design/icon/grok-keycap.jpg`) was generated with Grok Build's image tool: a sculpted white keycap whose legend is a rising bar chart, in the same blue and orange as the charts. `scripts/make-icon.swift` masks it to Apple's macOS icon grid (824 px body, continuous corners, rim light, drop shadow), enlarged slightly so the generator's corner watermark falls outside the corner, and renders every size from 16 px to 1024 px. `--vector` draws the older code-only keycap instead. The other concepts are in `design/icon/grok-concepts.jpg`.

## How it works

| Piece | Source of truth |
|---|---|
| Wooting config protocol (8-byte feature report, `0xD1DA` magic, multi-report on usage page `0xFF55`) | `WootingKb/wooting-rgb-sdk` `src/wooting-usb.c`, confirmed against bytes from a real 80HE |
| Profile commands (get 11, activate 23, reload 7) | `ShayBox/Wooting-Profile-Switcher` `src/lib.rs` |
| VIA commands over raw HID `0xFF60/0x61`, 32-byte reports | `qmk_firmware` `quantum/via.h`, `usb_descriptor_common.h` |
| Vendor IDs | linux-usb.org `usb.ids`, `keyboards.qmk.fm/v1/usb.json`, Wooting SDK |
| Remap codes (`0x7000000xx`) | Apple TN2450 / `hidutil` |
| Analog depth (usage page `0xFF53`, 16 × 4-byte entries, 10-bit value) | `WootingKb/wooting-analog-sdk` `src/device.rs` (`WootingAnalogProtocolV2`) |
| Finger map and key geometry (estimates only) | Standard touch-typing zones; ANSI key widths on a 19.05 mm (1u) pitch |

Device detection (`DeviceMonitor`) does not open any device, so it works without permissions. Each key press is credited to the right keyboard using `IOHIDManager` input values. If one press arrives from two interfaces of the same keyboard (boot + NKRO), it is counted once.

Clicks, scrolling and cursor travel come from screen events (`NSEvent` monitors); gestures go only to the app under the cursor, so they are read with a listen-only event tap. Each hardware event carries the registry ID of the HID event service that sent it (CGEvent field 87, not in the public enum). That service sits below the device's `IOHIDDevice`: for a Bluetooth MX Master it is `AppleUserHIDEventService` two levels down, for a MacBook trackpad `AppleMultitouchDevice` three levels down. Keycord maps every service below each pointing device to the device (`HIDRegistry.descendants`, `keycordctl senders` prints the map), so the sender names the device exactly (`PointerAttribution`). Verified on a MacBook with an MX Master 3S: every trackpad move and click carried the trackpad's service, every mouse event the mouse's. A trackpad's momentum scrolling stays with the device that started the flick. Events another app posts carry no sender: Logitech Options+ with smooth scrolling turns the MX Master's wheel into scroll events from its agent, with no wheel HID value. Those go to the device whose HID values (`PointerCapture`) arrived within 250 ms, else to the mouse used most recently, never to a trackpad. `Keycord --debug-pointer <file>` logs each event, its sender and the device it was credited to. Without Input Monitoring the device cannot be told, so nothing is counted rather than guessed. Distances use the physical size of the display the cursor is on (`CGDisplayScreenSize`), and cursor travel and scrolling are added to the statistics every few seconds rather than on every movement.

Data is stored in `~/Library/Application Support/Keycord/` (`stats.json`, `settings.json`).

## Languages

Translations live in `Localization/<code>.json`, one file per language, with English text as keys. `scripts/bundle.sh` compiles them into `Localizable.strings`, `Localizable.stringsdict` (plurals) and `InfoPlist.strings` in each `.lproj`. `scripts/l10n.py`:

```bash
python3 scripts/l10n.py extract       # list every string the code uses (swiftc -emit-localized-strings); add new ones to en.json
python3 scripts/l10n.py check         # fail on any missing key, empty value, wrong placeholder, missing plural form,
                                      # untranslated copy or wrong script (scripts/i18n-gate.mjs), for all 15 languages
PSEUDO=1 scripts/bundle.sh            # add the en-XA pseudo-locale, then:
build/Keycord.app/Contents/MacOS/Keycord --simulate --snapshot out/ -AppleLanguages '(en-XA)'
                                      # every localized string shows as ⟦Ŝéttîñĝš ···⟧; plain text is a missed string
```

The non-English translations are machine drafts, checked by the gate and by screenshots, and marked `beta` in `Localization/registry.json` until a native speaker reviews them. Names of macOS settings (Input Monitoring, System Settings, Privacy & Security, Menu Bar, Notifications) are Apple's own, read from this Mac's system bundles. `Localization/TRANSLATING.md` has the rules for translators.

## Releasing

`scripts/release.sh <version>` makes `dist/Keycord-<version>.dmg`, which opens on any Mac with macOS 14 or later, Apple silicon or Intel. In order, it:

1. Runs the translation check and the tests.
2. Builds a universal app, signed with a Developer ID certificate, the hardened runtime and a secure timestamp.
3. Makes a signed DMG with an Applications shortcut.
4. Sends the DMG to Apple for notarization, then staples the ticket.
5. Opens the image and checks the app the way Gatekeeper checks a download.
6. Writes a SHA-256 checksum and a ready Homebrew cask (`dist/keycord.rb`, from `packaging/homebrew/keycord.rb`).

It stops with a plain message at the first problem, before anything slow when it can.

```bash
scripts/release.sh 1.0.0 --skip-notarize   # test run: every step except notarization, this Mac only
scripts/release.sh 1.0.0                   # the real release
GITHUB_REPO=owner/keycord scripts/release.sh 1.0.0   # also fill the download URL into the cask
```

One-time setup, done by the owner of the Apple account:

1. Join the [Apple Developer Program](https://developer.apple.com/programs/) (99 USD a year). Only members can sign apps that other Macs open without warnings.
2. In Xcode › Settings › Accounts › Manage Certificates, click + and add a **Developer ID Application** certificate.
3. On [account.apple.com](https://account.apple.com) › Sign-In and Security › App-Specific Passwords, create one for notarization.
4. Store it in the keychain under the name the script uses. The command asks for the password and keeps it in the keychain:

   ```bash
   xcrun notarytool store-credentials keycord --apple-id <your Apple ID> --team-id <your team ID>
   ```

**Releasing without any prompt.** A key in the login keychain makes `codesign` ask for your Mac password unless you chose *Always Allow*. The release script also accepts a keychain used only for signing, which never asks:

- It lives at `~/Library/Keychains/keycord-signing.keychain-db` and holds its own Developer ID certificate and key. It has a random password, stored in the login keychain as the generic password "Keycord signing keychain".
- `release.sh` unlocks it with that password and prefers its identity, chosen by SHA-1 because two certificates can share a name.
- Its key's partition list allows `codesign`. It locks after six hours or on sleep.

**Notarization with an API key.** Instead of an app-specific password, the `keycord` profile can hold an App Store Connect API key with the Developer role (Users and Access › Integrations › App Store Connect API). Apple's tool copies the key into the keychain, and you can then delete the `.p8` file:

```bash
xcrun notarytool store-credentials keycord --key AuthKey_<KEY ID>.p8 --key-id <KEY ID> --issuer <ISSUER ID>
```

`release.sh` builds into `build/release/Keycord.app`, so the copy you run from `build/` keeps its signature. Input Monitoring is granted to one signature: a copy signed differently gets no input at all, while System Settings still shows Keycord as switched on. To move to a differently signed copy, remove Keycord from the Input Monitoring list with −, then open the new copy and allow it.

To publish:

1. Create a GitHub release tagged `v<version>`, with the DMG attached and the version's notes from `CHANGELOG.md`.
2. Copy `dist/keycord.rb` to the tap repository as `Casks/keycord.rb` (for this repository, [Olivia295/homebrew-tap](https://github.com/Olivia295/homebrew-tap)) and push it with the message `keycord <version>`.
3. People can then install with `brew install --cask <owner>/tap/keycord`, and `brew upgrade` picks up new versions. The official Homebrew cask list takes notarized apps only, and has a popularity bar.

## Checks

```bash
swift test                                     # 71 tests; fixtures are real device bytes and the simulated fleet
python3 scripts/l10n.py check                  # translation completeness gate
scripts/release.sh 1.0.0 --skip-notarize       # full release run without the upload to Apple
build/Keycord.app/Contents/MacOS/Keycord --snapshot out/ [--demo | --simulate] [-AppleLanguages '(de)']
                                               # render the menu, overview, typing, pointing, setup, every settings page
                                               # and the welcome sheet to PNG (light + dark), in any language
.build/debug/Keycord --capture-window out.png  # open the real window and print its layout (sidebar rows, page height)
swift scripts/make-icon.swift [--vector]       # rebuild Resources/AppIcon.icns
```

## Website

The site at [olivia295.github.io/keycord](https://olivia295.github.io/keycord/) lives in `site/`, in English and Simplified Chinese. Double-click `site/start.command` to build it and open it locally.

```bash
python3 site/build.py     # site/index.html and site/zh/index.html from site/src/ (words in strings.py)
python3 site/check.py     # every number and claim on the page against the source; --links also requests every link
python3 site/shots.py     # re-render the screenshots from the app (--simulate), in both languages
```

The keyboard you can type on at the top of the page counts with the app's own rules (finger map, finger travel, typing-speed bursts, shortcut labels), and `check.py` compares them with `Ergonomics.swift` and `StatsRecorder.swift`. The list of recognised brands is read from `DeviceCatalog.swift`, and the version from `CHANGELOG.md`; after a release, set the version and DMG size in `site/src/release.json`. `.github/workflows/pages.yml` builds, checks and publishes the site on every push to `main` that touches it. The site loads no fonts, scripts or analytics from anywhere else.

## License

MIT. See [LICENSE](LICENSE).
