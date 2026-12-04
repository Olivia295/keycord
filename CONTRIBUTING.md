# Contributing to Keycord

Thanks for helping. Bug reports, device reports and translation fixes are as welcome as code.

## Build and run

```bash
./start.sh                                  # tests, build build/Keycord.app, open it
.build/debug/Keycord --simulate             # 23 sample devices with demo counts; touches nothing
swift test                                  # unit tests (fixtures are real device bytes)
```

Counting needs Input Monitoring for the app you build (System Settings › Privacy & Security ›
Input Monitoring). `--simulate` needs no permission at all.

## Rules that keep Keycord trustworthy

- **Aggregates only.** Never store text, the order of keys, timestamps of single presses, or the
  cursor's path. Counts per key, per button, per hour and per day are fine; so is the coarse
  32 × 20 click grid. If a feature needs more, open an issue first.
- **Nothing leaves the Mac.** No network calls, analytics or crash reporters.
- **Credit the right device.** Pointer events go to the device macOS names as their sender
  (`PointerAttribution`); keep the tests in `PointerTests` passing.

## Pull requests

- `swift test` and `python3 scripts/l10n.py check` pass.
- New user-facing text goes through `Text("…")`, `String(localized: "…")` or a `LocalizedStringKey`.
  Run `python3 scripts/l10n.py extract`, then add the new keys to every `Localization/<code>.json`
  (or say in the pull request which languages still need them).
- UI changes: attach before/after snapshots from
  `build/Keycord.app/Contents/MacOS/Keycord --simulate --snapshot out/`.

## Translations

See [Localization/TRANSLATING.md](Localization/TRANSLATING.md). Native speakers reviewing a
language are especially welcome: every non-English language is still marked `beta`.

## A device Keycord does not know

Add its vendor or model to `Sources/KeycordCore/DeviceCatalog.swift`, a sample to
`SimulatedDevices.swift` if it is a new kind, and a test. The interface layout from
`swift run keycordctl probe` helps reviewers.
