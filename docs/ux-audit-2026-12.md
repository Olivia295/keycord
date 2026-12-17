# Keycord UX audit, December 2026

What people dislike in apps like Keycord, where it was found, and what Keycord does about it.
Sources: GitHub issues of 11 open-source apps (Stats, LinearMouse, Ice, Mos, MonitorControl,
Mac Mouse Fix, Workrave, Stretchly, Input Source Pro, KeyCastr, Karabiner-Elements) and of
keystroke counters (keyStats, activity-bar, ClickPulse); App Store reviews (us, gb, de, jp, cn) of
Time Out, iStat Menus, Keyboard Metrics, LookAway, Intermission and AllMyBatteries; the docs of
Pulse, WhatPulse, Timing, Time Out, SteerMouse, BetterTouchTool and iStat Menus; and Keycord's own
screens in 15 languages, light and dark (`--simulate --snapshot`). Reaction (r) and comment (c)
counts are from 17 December 2026.

**Fixed** = changed in this round, with tests where the logic allows. **Already** = Keycord did
this before; checked in the code. **Later** = not done, with the reason.

## Finding Keycord and knowing it works

| # | Pain point | Seen in | Status |
|---|---|---|---|
| 1 | The language list showed every language twice, both copies ticked. | Keycord (user report) | **Fixed.** `Bundle.localizations` lists each language once from Info.plist and once from its `.lproj`; `ShippedLanguages` lists each once. Test: `LanguagesTests`. |
| 2 | The menu bar icon is hidden by the notch or a menu bar manager, and people think the app is broken. | [Ice#1](https://github.com/jordanbaird/Ice/issues/1) (54r/129c), [Ice#6](https://github.com/jordanbaird/Ice/issues/6), [Stats#3148](https://github.com/exelban/stats/issues/3148), [keyStats#111](https://github.com/debugtheworldbot/keyStats/issues/111), iStat Menus [help](https://bjango.com/help/istatmenus7/hiddenitems/) and reviews | **Fixed.** The welcome screen says where Keycord lives and how to get it back; *Show in the Dock*; a global shortcut opens the window. Opening Keycord again already showed the window. |
| 3 | Hiding the icon leaves no way back in. | [MonitorControl#189](https://github.com/MonitorControl/MonitorControl/issues/189) (12r/17c) | **Fixed** by the Dock option and the shortcut; Keycord has no "hide icon" setting to fall into. |
| 4 | Global shortcuts to open the app or pause it. | Timing, Time Out, iStat Menus, Pulse (⌥⇧P) | **Fixed.** *Open Keycord* (K) and *Pause or resume counting* (P) with ⌃⌥⌘, ⌥⌘ or ⌃⌥; Carbon hot keys need no permission; a taken shortcut is reported. |
| 5 | A Dock icon costs extra. | Time Out reviews (de 1★, us 2★) | **Fixed.** Free option. |
| 6 | The permission reads as on but has stopped working, and days of data are lost unnoticed. | [keyStats#157](https://github.com/debugtheworldbot/keyStats/issues/157), [Mos#537](https://github.com/Caldis/Mos/issues/537), Pulse, WhatPulse and BetterTouchTool docs; Keycord itself after a re-signed build | **Fixed** (75da0fd): a warning triangle in the menu bar and the fix (remove with −, open again) in the menu. |
| 7 | Counting stops after sleep or a long uptime until the app is restarted. | [Karabiner#3078](https://github.com/pqrs-org/Karabiner-Elements/issues/3078) (28r/32c), [Karabiner#4498](https://github.com/pqrs-org/Karabiner-Elements/issues/4498), [Mos#958](https://github.com/Caldis/Mos/issues/958), [keyStats#92](https://github.com/debugtheworldbot/keyStats/issues/92), WhatPulse 6.3, SteerMouse 5.7.1 | **Fixed.** The HID listeners are reopened on wake. A watchdog compares what macOS says moved the cursor with the HID input that reached Keycord: after 30 s of moves with no input it reopens the listeners, and if that does not help it shows a banner and the warning icon. Test: `SafetyTests`. The watchdog judges only devices that send movement values (mice): a MacBook's trackpad sends only raw multitouch frames on a vendor page (checked with `--debug-pointer`: 2,930 frames, no movement values, during 3,097 moves), so it is never judged and never raises a false alarm; reopening on wake covers it. |
| 8 | VoiceOver reads the menu bar item as an image name. | [Stats#2321](https://github.com/exelban/stats/issues/2321) | **Fixed.** "Keycord, 1,234 keys today", "counting paused" or "not counting". |
| 9 | Long device names are cut off; two identical boards look the same. | Keycord's own screenshots (ru, uk) | **Fixed.** A wider sidebar; "Keychron V1 #1" and "#2" are cut in the middle so the number stays; the full name shows on hover. |
| 10 | A laptop's keyboard and trackpad are listed as one device. | Keycord (user report) | **Fixed** (7c78cc3). |

## Trust in the numbers

| # | Pain point | Seen in | Status |
|---|---|---|---|
| 11 | Heatmaps assume US ANSI and miss or misplace ISO and JIS keys. | [keyStats#154](https://github.com/debugtheworldbot/keyStats/issues/154), [#75](https://github.com/debugtheworldbot/keyStats/issues/75), [ClickPulse#18](https://github.com/endNone/ClickPulse/issues/18), WhatPulse 6.3 notes, r/macapps | **Fixed.** ANSI, ISO and JIS heatmaps. Automatic picks JIS or ISO when the keyboard has sent a key only that shape has, else the Mac's own keyboard type for the built-in keyboard; per device in Setup. Apple's ISO boards, which send § and ` the other way round, are drawn the right way. Test: `PhysicalLayoutTests`. |
| 12 | Pasted text, snippets and AI-typed text inflate counts and WPM. | Pulse's synthetic keystroke filter; [keyStats#158](https://github.com/debugtheworldbot/keyStats/issues/158) | **Already.** Keycord counts HID values from the hardware; posted events never reach it. Karabiner's virtual keyboard is unverified (Later). |
| 13 | Mouse software swallows clicks or scrolling. | WhatPulse 6.3.1 with Options+ | **Already.** Posted events are credited to the device with HID activity just before (`PointerAttribution`). |
| 14 | Low-battery alerts repeat or fire on spikes. | AllMyBatteries reviews, [Stats#2436](https://github.com/exelban/stats/issues/2436), [#3631](https://github.com/exelban/stats/issues/3631) | **Already.** One alert per discharge, re-armed after 10 points of charge. |
| 15 | Battery levels go stale with no age shown. | AllMyBatteries (about half of 283 low-star reviews) | **Later.** macOS does not say when `BatteryPercent` was last updated; needs a polling design. |
| 16 | "Real distance" doesn't match the hand's movement. | [keyStats#23](https://github.com/debugtheworldbot/keyStats/issues/23), [#83](https://github.com/debugtheworldbot/keyStats/issues/83) | **Later.** Keycord measures the cursor on the physical display (`CGDisplayScreenSize`); a tooltip explaining that is due. |
| 17 | WPM misleads for Chinese, Japanese and Korean input. | [keyStats#125](https://github.com/debugtheworldbot/keyStats/issues/125) | **Later.** A note when an input method is active. |
| 18 | Devices are merged or split wrongly (USB charging, identical models). | [Stats#3025](https://github.com/exelban/stats/issues/3025), [LinearMouse#906](https://github.com/linearmouse/linearmouse/issues/906) | **Already** for identical models (serial or USB location). A "merge with…" action is Later. |

## Control and privacy

| # | Pain point | Seen in | Status |
|---|---|---|---|
| 19 | Pause for a while (screen sharing, games), visibly. | [keyStats#84](https://github.com/debugtheworldbot/keyStats/issues/84), [#36](https://github.com/debugtheworldbot/keyStats/issues/36), Stretchly, WhatPulse | **Fixed.** *Pause for 1 Hour* and *Pause Until Tomorrow* in the menu, resuming by themselves; the menu says until when; plus the shortcut. |
| 20 | Excluding an app keeps what was already recorded about it. | Pulse filters; r/macapps (Hikage) | **Fixed.** *Delete what was counted in …* next to each excluded app. Totals stay, as they never recorded the app. Test: `SafetyTests`. |
| 21 | Per-app rules are among the most wanted features; reaching them should be quick. | [Mac Mouse Fix#933](https://github.com/noah-nuebling/mac-mouse-fix/issues/933) (24r), [Karabiner#808](https://github.com/pqrs-org/Karabiner-Elements/issues/808) (39r) | **Fixed.** *Don't Count in <app>* in the menu for the app last in front. |
| 22 | Stats vanish after a crash, a power cut or an update. | [keyStats#14](https://github.com/debugtheworldbot/keyStats/issues/14), [#104](https://github.com/debugtheworldbot/keyStats/issues/104), [activity-bar#56](https://github.com/SuveenE/activity-bar/issues/56), [Stats#2737](https://github.com/exelban/stats/issues/2737) | **Fixed.** One automatic backup a day for 7 days (Settings › Data › Restore From). An empty Keycord never backs itself up, so a damaged file cannot push good backups out. Files were already written atomically. Test: `SafetyTests`. |
| 23 | Users fear keyloggers, especially closed source. | r/Colemak, r/whatpulse, r/macapps | **Already.** Open source, counts only, no network, "What is stored" in Settings. |
| 24 | Apps ask for more permissions than they need. | [Ice#75](https://github.com/jordanbaird/Ice/issues/75) (54r) | **Already.** Input Monitoring only; the new break checks read on/off states and need none. |
| 25 | The welcome window or update prompts at every login. | [Ice#837](https://github.com/jordanbaird/Ice/issues/837) (17r) | **Already.** The welcome shows once; Keycord has no updater. |
| 26 | Gatekeeper's "could not verify" blocks the first launch, also from Homebrew. | [Mos#606](https://github.com/Caldis/Mos/issues/606) (19r), [Stats#3011](https://github.com/exelban/stats/issues/3011) | **Already.** Notarized DMG; the cask installs it. |
| 27 | Multi-Mac merge or sync. | [keyStats#39](https://github.com/debugtheworldbot/keyStats/issues/39) | **Later.** No network by design; a "merge" restore could come. |

## Days, goals and reminders

| # | Pain point | Seen in | Status |
|---|---|---|---|
| 28 | Night owls' evenings split at midnight. | Timing "Wrap days at", ActivityWatch ([aw-webui#1351](https://github.com/ActivityWatch/aw-webui/pull/1351)) | **Fixed.** *A day starts at* midnight to 6:00; wall-clock hours, tested across both daylight-saving nights. Test: `DayStartTests`. |
| 29 | First day of the week. | Timing, ActivityWatch | **Already.** Follows macOS. |
| 30 | Break reminders interrupt meetings, screen sharing and full-screen apps. | [Stretchly#355](https://github.com/hovancik/stretchly/issues/355) (13r/32c), [#969](https://github.com/hovancik/stretchly/issues/969), [#389](https://github.com/hovancik/stretchly/issues/389), [Workrave#255](https://github.com/rcaelers/workrave/issues/255), Time Out (13 of 45 low-star reviews) | **Fixed.** *Wait during calls and full-screen apps* (camera or microphone in use, or a full-screen window in front); the reminder comes when that ends. |
| 31 | Snooze from the notification. | [Workrave#98](https://github.com/rcaelers/workrave/issues/98) (13r/29c), [Stretchly#161](https://github.com/hovancik/stretchly/issues/161), [#1757](https://github.com/hovancik/stretchly/issues/1757) | **Fixed.** *Remind Me in 10 Minutes*; dismissing skips. |
| 32 | Reading or watching counts as a break; the idle threshold is fixed. | [Workrave#120](https://github.com/rcaelers/workrave/issues/120), [#369](https://github.com/rcaelers/workrave/issues/369), Time Out "natural break" | **Fixed.** *A break is a pause of* 2, 5 or 10 minutes. |
| 33 | No idea when the next break is due. | [Stretchly#607](https://github.com/hovancik/stretchly/issues/607), Stretchly `trayIconStyle` | **Fixed.** "break in 12 min" under the menu's title. |
| 34 | Goals, limits or milestones. | WhatPulse milestones, Workrave daily limit, TypeTally limits | **Fixed.** *Daily limit*: one notification a day past 5,000–50,000 key presses. |
| 35 | Choose what the menu shows. | iStat Menus [Menus](https://bjango.com/help/istatmenus7/menus/), WhatPulse | **Fixed.** *In the menu*: devices, controls. |

## Later, with reasons

| # | Idea | Seen in | Why not now |
|---|---|---|---|
| 36 | Detect a hidden status item and open the window by itself. | keyStats#111, iStat Menus | Can't be reproduced or verified on this Mac; items 2–4 cover the need. |
| 37 | macOS 27.3's "System & App Protection Override" wording. | [Karabiner#4625](https://github.com/pqrs-org/Karabiner-Elements/issues/4625), [MonitorControl#1945](https://github.com/MonitorControl/MonitorControl/issues/1945), [LinearMouse#1562](https://github.com/linearmouse/linearmouse/issues/1562) | Unverified whether Input Monitoring is affected; test on a 27.3 machine before the next release. |
| 38 | Energy use with 8 kHz mice. | [Ice#334](https://github.com/jordanbaird/Ice/issues/334), [#479](https://github.com/jordanbaird/Ice/issues/479), [Karabiner#3703](https://github.com/pqrs-org/Karabiner-Elements/issues/3703) | Needs a high-polling mouse to measure; distances are already batched every 3 s. |
| 39 | Desktop widgets and Shortcuts actions. | [Stats#1626](https://github.com/exelban/stats/issues/1626) (16r), [#2115](https://github.com/exelban/stats/issues/2115) | Needs an extension target; Keycord builds with SwiftPM. |
| 40 | Hourly view for today and date ranges. | [keyStats#142](https://github.com/debugtheworldbot/keyStats/issues/142), [Stats#1194](https://github.com/exelban/stats/issues/1194) | The punch card covers hours; ranges are a bigger chart change. |
| 41 | Karabiner's virtual keyboard may take over counts. | keyStats#158 | Unverified; label virtual devices once tested. |
| 42 | Drawing tablets counted as mice. | [Mos#459](https://github.com/Caldis/Mos/issues/459) | Counting can be turned off per device already. |
| 43 | Diagnostic log switch in the app. | Pulse, WhatPulse 7.0 | `--debug-pointer <file>` exists for now. |
| 44 | Settings-only export for a second Mac. | iStat Menus reviews (3 of 72) | Backup and restore move everything. |
| 45 | Login Items shows the developer's name. | [Stats#2073](https://github.com/exelban/stats/issues/2073) | To check under System Settings › General › Login Items. |
| 46 | Sound when a break starts or ends. | Time Out reviews | Small; after the reminder changes settle. |
