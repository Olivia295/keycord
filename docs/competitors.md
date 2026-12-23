# Keycord: competitor comparison

Researched 2026-11-24, only from primary sources: official sites and docs, GitHub READMEs and Mac App Store listings. Pages were read with the ego lite browser. App Store descriptions were also pulled from Apple's iTunes lookup API. Anything I could not confirm from a primary source is marked **unverified**. "Not found" means the official page does not mention the feature. It does not prove the feature is missing.

Keycord, for reference (as of 1.1.0, December 2026): a macOS SwiftUI menu bar app. It (a) detects keyboards, mice and trackpads: brand, model, transport and battery. (b) Reads and switches Wooting profiles, including automatic switching per frontmost app. (c) Shows VIA/QMK info. (d) Counts key presses per keyboard and clicks, cursor travel, scrolling and gestures per mouse and trackpad, with an overview of all of them. It stores counts only and has no network code. (e) Applies per-keyboard-model remaps through `hidutil`. This file was researched before 1.0, when Keycord counted keys only; its Keycord column has been updated since, the other products have not been re-checked.

## 1. Feature matrix

Columns: **Dev** = device detection, connection status and battery. **Prof** = hardware profile switching, plus automatic switching per app. **Remap** = key remapping (G = global, D = per device). **Count** = key-press counting. **Ergo** = ergonomics stats. **Local** = keystroke data stays on the Mac.

| Product | Platforms | Price | OSS | Dev | Prof | Remap | Count | Ergo | Local |
|---|---|---|---|---|---|---|---|---|---|
| **Keycord** | macOS | n/a | n/a | ✓ | ✓ Wooting + auto | ✓ D (per model, hidutil) | ✓ per keyboard | ✓ rows, Wooting press depth; hands, fingers and travel estimated from the touch-typing chart | ✓ |
| WhatPulse | Win/mac/Linux | Free + Premium | ✗ | ✗ | ✗ (time-tracking "profiles" only) | ✗ | ✓ (richest) | ✗ | partial (uploads aggregates; offline mode) |
| Karabiner-Elements | macOS 13+ | Free (donation) | ✓ | partial (lists devices) | ✗ | ✓ G + D | ✗ | ✗ | ✓ |
| Wootility v5 | Win/mac/Linux + web | Free | ✗ unverified | partial (Wooting only) | ✓ + auto (App Linking, v5.4) | ✓ D (on-board) | ✗ | ✗ | n/a |
| Wooting Profile Switcher (ShayBox) | Win/mac/Linux | Free | ✓ MIT | partial (serial, model) | ✓ auto (rules) | ✗ | ✗ | ✗ | n/a |
| VIA | Web/app, any OS | Free | ✓ GPL-3.0 | partial (VID/PID match) | partial (layers, not per app) | ✓ D (firmware) | ✗ | ✗ | n/a |
| Vial | Win/mac/Linux + web | Free | ✓ GPL-2.0 | partial | partial (layers) | ✓ D (firmware) | ✗ | ✗ | n/a |
| Logi Options+ | Win 10+/macOS 14+ | Free | ✗ | ✓ (battery, paired computers) | partial (app-specific settings) | ✓ D (Logi devices) | ✗ | ✗ | unverified |
| KeyCastr | macOS | Free | ✓ BSD-3 | ✗ | ✗ | ✗ | ✗ (visualizer only) | ✗ | ✓ |
| Keychron Launcher | Web (Chromium), any OS | Free | ✗ (firmware is QMK) | partial (connects over HID); battery unverified | partial (layers) | ✓ D (firmware) | ✗ | ✗ | n/a |
| BetterTouchTool | macOS | $15 Standard / $25 Lifetime, trial, Setapp | ✗ | ✗ | partial (presets per app) | ✓ G (shortcuts, Hyper Key) | ✗ | ✗ | unverified |
| KeyStats | mac/Win/Linux | Free | ✓ MIT | ✗ | ✗ | ✗ | ✓ | ✗ | ✓ (optional E2E sync) |
| Pulse (Typing Speed & WPM) | macOS 14+ | Free + Pro IAP | ✗ | partial (detects keyboards, Pro) | ✗ | ✗ | ✓ | partial (finger load, travel) | partial (opt-in leaderboard) |
| Keyboard Metrics | macOS 15+ | $4.99 | ✗ | ✗ | ✗ | ✗ | ✓ | ✗ | ✓ ("Data Not Collected") |
| TypeTally (Clack fork) | macOS | Free | ✓ MIT | ✗ | ✗ | ✗ | partial (totals only, by design) | ✓ (hand split, limits) | ✓ (no network code) |

### 1b. Statistics detail (counting apps only)

| Stat | WhatPulse | KeyStats | Pulse | Keyboard Metrics | TypeTally | Keycord (after this round) |
|---|---|---|---|---|---|---|
| Per-key heatmap | ✓ | ✓ | ✓ (Pro) | ✓ | ✗ (by design) | ✓ |
| Per app | ✓ (Premium; down to window title) | ✓ | ✓ | not found | ✗ (by design) | ✓ (new) |
| Per hour / time of day | ✓ (peak hours; Input History is Premium) | partial ("when activity is highest") | ✓ ("Best Hour") | ✓ (hourly) | ✓ (vs 30-day avg) | ✓ 7×24 punch card (new) |
| Typing speed (WPM) | ✗ (counts "words") | not found | ✓ (WPM, CPM, accuracy) | partial ("peak typing speed") | ✗ | ✓ burst WPM, typical + best (new) |
| Streaks / records | unverified | not found | ✓ | ✗ | ✗ ("no streaks", by design) | ✓ streaks, best day (new) |
| Key combinations | ✓ | ✓ | partial (slow key pairs) | ✗ | ✗ | ✓ ⌘/⌃/⌥ shortcuts (new) |
| Mouse / other input | ✓ (mouse, gamepad, network, uptime) | ✓ (clicks, distance, scroll) | not found | ✗ | ✗ | ✓ clicks per button, cursor travel, scrolling, gestures, click grid (1.0) |
| Leaderboards / social | ✓ (weekly Leagues, teams) | ✗ | ✓ (opt-in, off by default) | ✗ | ✗ | ✗ (no network code, by design) |
| **Per physical keyboard** | not found | ✗ ("no per-keyboard view", see notes) | ✓ ("Keyboard Intelligence", Pro) | ✗ | ✗ | ✓ + lifetime odometer across boards (new) |
| Export | ✓ CSV | ✓ JSON | not found | partial ("export and share") | ✗ | ✓ CSV or JSON per device, plus full backup (1.0) |

## 2. Per-product notes

**WhatPulse.** The market leader, counting since 2003. It tracks keys, clicks, apps, websites, uptime and bandwidth. It shows heatmaps with a layout selector, a per-key data table, key combinations, per-app and per-window-title breakdowns, and profiles for time tracking. Data is "pulsed" to an online account. The privacy page says it records "keystroke counts but not what was typed", and users can switch off each stat type. A Work Offline mode exists. Social features include weekly Leagues of about 50 users in eight divisions, teams and leaderboards. Premium adds per-app heatmaps, unlimited history and CSV export. A newer AI assistant, "Pulsar", sends aggregated stats to Anthropic. I found no per-keyboard-device stats and no WPM.
Sources: https://whatpulse.org/ · https://whatpulse.org/premium · https://whatpulse.org/privacy · https://whatpulse.org/help/docs/software/input/using-the-input-tab · https://whatpulse.org/help/docs/software/settings/intro

**Karabiner-Elements.** The standard macOS remapper: free, open source, macOS 13 to 27. Its Simple Modifications are chosen per target device. Complex rules can use `device_if` (vendor/product ID) and conditions on the frontmost app. It can disable the built-in keyboard while an external one is connected. It opens keyboard devices exclusively through a root daemon and a DriverKit virtual keyboard, which is heavier than `hidutil`. It does not collect keystrokes or usage statistics. It shows no battery and no stats.
Sources: https://karabiner-elements.pqrs.org/ · https://karabiner-elements.pqrs.org/docs/manual/configuration/configure-simple-modifications/ · https://karabiner-elements.pqrs.org/docs/json/complex-modifications-manipulator-definition/conditions/device/ · https://karabiner-elements.pqrs.org/docs/manual/configuration/disable-built-in-keyboard/ · https://karabiner-elements.pqrs.org/docs/privacy/ · https://karabiner-elements.pqrs.org/docs/pricing/

**Wootility v5 (Wooting).** The official app, available for desktop (macOS 11+, Apple Silicon and Intel) and on the web (Chromium). It covers actuation point, Rapid Trigger, DKS, Mod Tap, gamepad mode, firmware and on-board profiles. **v5.4.0 (14 July 2026) added App Linking**: profiles switch automatically based on the focused app, with up to 8 apps per profile. It runs through the separate "Wooting Background Service", firmware 2.14.0 is required, and Wootility itself does not need to stay open. v5.5.0-beta.0 (20 Nov 2026) adds Remap v2 with shortcuts, symbols, emoji, mouse movement and integrations such as Discord mute and OBS. It also adds a Global Remap that profiles can link to. There are no usage stats. Whether Wootility is open source is **unverified**: Wooting's GitHub holds SDKs, not Wootility.
Sources: https://wooting.io/wootility · https://wooting.io/wootility/changelogs/5.4.0 · https://wooting.io/wootility/changelogs/5.5.0-beta.0 · https://help.wooting.io/article/104-how-to-change-default-profile-at-startup

**Wooting Profile Switcher (ShayBox).** A Rust/Tauri tray app, MIT-licensed, 88 stars, latest version 3.0.4 "Fix Linux/macOS". Rules match app name, binary name, binary path or window title, with wildcards and regex. Rules are set per device serial, so it handles multiple Wootings. It can swap lighting with the profile. Wootility must not be running at the same time. Wootility's App Linking now overlaps with most of this.
Source: https://github.com/ShayBox/Wooting-Profile-Switcher

**VIA.** A web configurator for QMK-based boards; its site claims 1400+ keyboards. It identifies boards by USB VID/PID and stores dynamic keymaps, macros and layout options in the keyboard's EEPROM. It has 4 dynamic layers by default, a key tester with sounds, and an optional HID Console tab. It has no host-side stats and no per-app behavior.
Sources: https://www.caniusevia.com/ · https://www.caniusevia.com/docs/configuring_qmk · https://www.caniusevia.com/docs/whats_new · GPL-3.0 per https://github.com/the-via/app

**Vial.** An open-source QMK fork plus a GUI for Windows, Linux and Mac, and a web version. It configures boards in real time: layers, macros, tap dance, combos, QMK settings and Alt Repeat Key. The keyboard needs Vial firmware. A matrix or key tester is **unverified**: the docs page for it returned a 404.
Sources: https://get.vial.today/ · https://get.vial.today/manual/ · https://get.vial.today/manual/first-use.html · GPL-2.0 per https://github.com/vial-kb/vial-gui

**Logi Options+.** Logitech's app for Logitech devices only. It shows battery levels and which computers are paired, warns when Caps Lock is on, and offers app-specific customization, Smart Actions macros, Easy-Switch (3 hosts), Flow (control across computers) and an Actions Ring overlay. It has no keystroke stats. Its privacy and analytics practices are **unverified**: I did not read its privacy policy.
Source: https://www.logitech.com/en-us/software/logi-options-plus.html

**KeyCastr.** An open-source keystroke visualizer for screencasts (BSD-3, 15.2k stars). It can show command keys, all modified keys or all keystrokes, and optionally mouse clicks. Its only networking is the Sparkle updater. It does no counting. It is relevant for its privacy wording and its Input Monitoring setup guide.
Source: https://github.com/keycastr/keycastr

**Keychron Launcher.** A free web app (Chrome, Edge, Opera; v1.5.5 seen) for Keychron keyboards and mice. It handles remapping, macros, layers (2 for Mac and 2 for Windows), lighting, knobs and firmware updates. It connects over WebHID, wired or through the 2.4G receiver. Keychron cites QMK open-source firmware as a security point. Battery display and a key tester are **unverified**.
Sources: https://launcher.keychron.com/ · https://www.keychron.com/blogs/news/how-to-use-launcher-to-program-your-keyboard · https://www.keychron.com/blogs/archived/advantages-of-the-keychron-launcher-web-app

**BetterTouchTool (keyboard parts only).** Global hotkeys that tell left and right modifiers apart, short and long presses, typed key sequences, text triggers and a Hyper Key. Actions can depend on the active app, Wi-Fi or time. It handles generic HID devices and 43 macro-pad models, and supports "a different setup per controller & per app". Per-keyboard remapping is **unverified**. It has no stats. Prices: Standard $15 (2 years of updates), Lifetime $25; Black Friday prices were $10.50 and $15. A trial is available, and BTT is also on Setapp.
Sources: https://folivora.ai/ · https://folivora.ai/buy/

**KeyStats (debugtheworldbot).** The most popular open-source counter, with 1.5k stars and 65 releases. It is a menu bar or tray app for macOS 13+, Windows and Linux. It shows daily keys, left and right clicks, mouse distance and scroll distance, plus per-key and key-combination counts, a heatmap, per-app breakdowns, trends and JSON export and import. Optional end-to-end encrypted multi-device sync encrypts on the device before upload. It never stores text, key order or click coordinates. Daily totals reset at midnight. It has no per-keyboard view.
Sources: https://github.com/debugtheworldbot/keyStats · https://keystats.vercel.app/

**Pulse – Typing Speed & WPM (Mac App Store).** The closest competitor on statistics. It is a menu bar app that shows live WPM, CPM and accuracy from real typing. It offers a heatmap in your own layout, a "Fingers" view (load per finger, travel, slow key pairs), drills for weak keys, records (best WPM and longest session, per app), streaks, a Year in Review and a "Best Hour" view. **"Keyboard Intelligence" detects every connected keyboard and compares your typing across them** (Pro). It filters out "AI / autocomplete keystrokes". Widgets, Shortcuts and Spotlight are supported. A global leaderboard is opt-in and off by default, and when on it sends a daily anonymous summary. App Store privacy label: "Data Not Linked to You" covers Purchases, Identifiers, Usage Data and Diagnostics. Pro is a yearly subscription or a lifetime purchase.
Source: https://apps.apple.com/us/app/typing-speed-wpm-pulse/id6569242282

**Keyboard Metrics (Mac App Store).** $4.99, macOS 15+, menu bar. It offers a heatmap, hourly breakdown, weekly overview, a 30-day view, "peak typing speed" and export or share. All data stays local and the privacy label says "Data Not Collected". There is no per-app or per-device view.
Source: https://apps.apple.com/us/app/keyboard-metrics/id6737981817

**TypeTally (fork of Clack).** A menu bar app, MIT-licensed, with 0 stars. It is built for ergonomics. It shows left-hand versus right-hand presses with modifiers included, how long modifiers were held per hand, the longest stretch without a 5-minute pause, and presses by hour against the 30-day average. Optional alerts fire at a daily limit (for example "Auto = 1.3× recent average", which catches spikes) and at a rolling five-hour limit. By design it records no key identity, no app and nothing finer than an hour, and it contains no network code. Its README publishes CPU, wakeup and memory measurements, an example of transparency worth copying.
Source: https://github.com/spiljj/TypeTally

**Also seen (tiny, 0 stars, not in the matrix).** **Keylog** (https://github.com/irfanabdulhameed/keylog) is an offline open-source counter. It counts keys by physical position, so switching layouts does not scramble history. It offers WPM, the fastest second, a "correction rate" (share of Delete presses), a year calendar, 12 heatmap styles and **per-keyboard on/off switches**. Mac App Store searches for "key counter" and "keystroke counter" mostly returned visualizers and click counters.

## 3. Gaps Keycord can own

> **Update after this round:** Keycord now has the per-hour punch card, a 6-month calendar, the Backspace correction rate, a lifetime odometer per keyboard, per-profile stats and per-app stats. It also has one stat none of the products above show: **analog press depth** on Wooting boards (how far each press travels, average depth and bottom-out rate), read from the 0xFF53 analog interface (parser tested against the SDK's bit layout and confirmed on a real 80HE). Wootility's App Linking means automatic profile switching is no longer unique to Keycord.


Two findings change Keycord's position:

- Since July 2026, Wootility's native **App Linking** covers automatic profile switching per app.
- **Pulse** already compares typing across keyboards, behind its Pro tier.

So "auto-switch" and "per-keyboard counts" on their own are no longer unique. What no one combines is **hardware awareness** (model, transport, battery, Wooting profile, QMK info) **with local-only statistics**. The ideas below build on that combination. Where a competitor offers something similar, it is named.

**Statistics only a hardware-aware app can produce (no competitor found):**
1. **Per-board odometer and switch wear.** Lifetime presses per physical board and per key position, with "first seen", "last seen" and "days in rotation". For collectors who rotate several boards: which board you used most this month, and each board's share of the week.
2. **Stats split by Wooting profile.** Presses, top keys and the heatmap for each active profile, for example how much WASD you use under "Racing" against "Typing". It also shows how often App Linking (or Keycord's own switcher) changed profile.
3. **Transport and battery stats.** Presses per 1% of battery for each wireless board, a battery-life estimate learned from your own typing, wired versus Bluetooth versus 2.4G time, and a timeline of disconnect events. Logi Options+ shows battery level only, with no history.
4. **Remap usage.** How often each `hidutil`-remapped key fires per keyboard model, which tells you whether a remap is worth keeping. Karabiner and BTT remap but never report usage.
5. **Per-keyboard heatmap diff.** The same layout across two boards, for example a 60% board against a TKL, to show which keys move to layers or go unused. This needs a careful note: on QMK boards the host sees only the final keycodes, so firmware layer use is invisible. Stating this honestly is itself a differentiator.

**Ergonomics without surveillance (only TypeTally does this, and with no hardware context):**
6. Left versus right hand balance and modifier hold time **per keyboard**. A split or ergonomic board should show a measurable change.
7. Load relative to your own baseline: today by hour against the 30-day average, with an optional alert on a spike (TypeTally's "1.3× average" idea). No streaks to defend.
8. Rest pattern: the longest stretch without a pause, and micro-pause counts. These are hour-granular counts, not timelines.

**Quick wins competitors already have (so users will expect them):** a per-hour chart, which WhatPulse, Pulse, Keyboard Metrics and TypeTally all have. A year calendar heatmap (Keylog). Correction rate from Backspace and Delete share (Keylog). Local CSV and JSON export (WhatPulse, KeyStats). Counting by physical key position so layout switches don't scramble data (Keylog).

**Privacy stance to own:**
- Publish exactly what is stored (TypeTally does this well): counts per key, per keyboard and per hour; no text, no order, no app names unless you opt in. (Keycord records apps by default and lets you exclude any app, at two levels.)
- Include no network code, or say so loudly. WhatPulse uploads, Pulse's leaderboard uploads, and KeyStats syncs.
- Avoid stats that need key sequences, such as Pulse's "slow pairs" or n-grams. If per-app stats are ever added, make them opt-in.
- Publish measured CPU and wakeup numbers, as TypeTally does.

## 4. Unverified items

- Whether Wootility is closed source.
- Logi Options+ telemetry and privacy practices.
- Keychron Launcher battery display and key tester.
- Vial matrix or key tester (the docs page returned a 404).
- BetterTouchTool remapping per keyboard device.
- WhatPulse streaks and records, and any per-device stats (not found in its docs).
- KeyStats per-hour view (the site only says "when your input activity is highest").
- Pulse mouse stats (not mentioned).
- Keyboard Metrics per-app stats (not mentioned).
- Battery reporting for wireless Wooting boards (not checked).


## Settings in similar apps

Read from source (GitHub, Nov 2026) or official docs, to decide Keycord's settings.

| App | How settings are organised | Ideas Keycord took |
|---|---|---|
| LinearMouse | Sidebar: Pointer / Scrolling / Buttons / General; a header picks the device, app and display a setting applies to (`UI/Header/SchemeIndicator.swift`) | Settings as sidebar pages; battery % in the menu bar only when low (`GeneralSettings.swift`) |
| Stats | Sidebar: Dashboard, one entry per module, Settings; per-module Widgets / Popup / Notifications tabs (`Stats/Views/Settings.swift`, `Kit/module/window.swift`) | Choice of what the menu bar item shows; Export / Import / Reset settings (`AppSettings.swift`); notification thresholds (`Kit/types.swift`) |
| Ice | General / Menu Bar Layout / Appearance / Hotkeys / Advanced / About (`SettingsNavigationIdentifier.swift`) | A choice of menu bar icon (`ControlItemImageSet.swift`) |
| Mos | General / Scrolling / Buttons / Application / Update / About; per-app "inherit global settings" (`Options.swift`) | In-app language choice |
| MonitorControl | General / Menu / Keyboard / Displays / About; per-display cards with "Reset name" (`PrefKey.swift`) | Per-device rename with the original name as placeholder |
| WhatPulse | Settings › Exclusions: per app, "All stats" or "Window titles only"; heatmap layouts QWERTY / QWERTZ / AZERTY / Dvorak / Colemak (whatpulse.org/help/docs) | Excluded apps at two levels; key labels from the keyboard layout |
| iStat Menus | Global tab, one tab per item, Combined mode, Rules; File › Import / Export (bjango.com/help/istatmenus7) | Backup and restore of everything |

Languages shipped (`.lproj` folders): LinearMouse 33, Stats 41, MonitorControl 20, Mos 15 (String Catalog), WhatPulse 14. German, French, Russian and Simplified Chinese are in all five; Japanese, Korean, Traditional Chinese, Spanish, Brazilian Portuguese, Dutch, Polish and Turkish in four. Keycord ships those 12 plus Italian and Ukrainian.
