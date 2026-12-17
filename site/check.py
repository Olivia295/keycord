#!/usr/bin/env python3
"""Check the Keycord site against its sources, so a page can't claim what the app doesn't do.

    python3 site/check.py            # facts, both languages, local files and anchors
    python3 site/check.py --links    # also request every external link (needs network)

Each claim pairs words on the page with the line in the code or docs that backs them.
When the app changes (a new option, another language), this fails until the page is updated.
"""
import html
import json
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

SITE = Path(__file__).resolve().parent
ROOT = SITE.parent
sys.path.insert(0, str(SITE))
from build import brands_from_source  # noqa: E402

failures = []


def src(path):
    return (ROOT / path).read_text()


def text_of(page):
    page = re.sub(r"<script.*?</script>|<style.*?</style>", " ", page, flags=re.S)
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", page)))


def claim(name, ok, detail=""):
    print(("  ok   " if ok else "  FAIL ") + name + (f"  ({detail})" if detail and not ok else ""))
    if not ok:
        failures.append(name)


en_html = (SITE / "index.html").read_text()
zh_html = (SITE / "zh/index.html").read_text()
en, zh = text_of(en_html), text_of(zh_html)
release = json.loads((SITE / "src/release.json").read_text())
v = release["version"]

print("Facts on the page, against the source")
# (what, phrase on the English page, phrase on the Chinese page, file, pattern in that file)
FACTS = [
    ("version is the latest in CHANGELOG", f"Version {v}", f"版本 {v}", "CHANGELOG.md", rf"^## {re.escape(v)}$"),
    ("needs macOS 14", "macOS 14 or later", "macOS 14 或更高版本", "Resources/Info.plist", r"<string>14\.0</string>"),
    ("universal build", "Apple silicon and Intel", "Apple 芯片和 Intel", "scripts/release.sh", r"UNIVERSAL=1"),
    ("click grid is 32 × 20", "32 × 20 grid", "32×20", "Sources/KeycordCore/Pointer.swift", r"columns = 32[\s\S]{0,40}rows = 20"),
    ("key grid is 19.05 mm", "19.05 mm", "19.05 毫米", "Sources/KeycordCore/Ergonomics.swift", r"unitMM = 19\.05"),
    ("WPM bursts of 25+ characters", "bursts of 25 or more characters", "25 个字符以上", "Sources/KeycordCore/StatsRecorder.swift", r"minBurstChars = 25"),
    ("break reminder 20–90 minutes", "After 20 to 90 minutes", "20 到 90 分钟", "Sources/KeycordApp/SettingsPages.swift", r"\[20, 30, 45, 60, 90\]"),
    ("a break is 2, 5 or 10 minutes", "pause of 2, 5 or 10 minutes", "2、5 或 10 分钟", "Sources/KeycordApp/SettingsPages.swift", r"\[2, 5, 10\]"),
    ("battery alert 5–30%", "from 5 to 30%", "5% 到 30%", "Sources/KeycordApp/SettingsPages.swift", r"\[5, 10, 15, 20, 25, 30\]"),
    ("battery alert 15% by default", "15% by default", "默认 15%", "Sources/KeycordApp/AppState.swift", r"batteryThreshold = 15"),
    ("daily limit 5,000–50,000", "from 5,000 to 50,000", "5,000 到 50,000", "Sources/KeycordApp/SettingsPages.swift", r"\[5_000, 10_000, 15_000, 20_000, 30_000, 50_000\]"),
    ("day can start as late as 6:00", "as late as 6:00", "晚到 6:00", "Sources/KeycordApp/AppState.swift", r"0, 0\), 6\)"),
    ("7 daily backups", "for the last 7 days", "最近 7 天", "Sources/KeycordCore/Safety.swift", r"keep = 7"),
    ("pause for an hour", "pauses counting for an hour", "暂停计数一小时", "Sources/KeycordApp/ContentView.swift", r"Pause for 1 Hour"),
    ("Secure Input skipped by default", "This is on from the start", "默认就是打开的", "README.md", r"skipped by default"),
    ("24 sample devices", "24 sample devices", "24 台示例设备", "README.md", r"24 sample devices"),
    ("four Wooting profiles", "Switch all four", "全部四个配置文件", "README.md", r"4 hardware profiles"),
    ("remaps use hidutil", "hidutil", "hidutil", "README.md", r"macOS's own `hidutil`"),
    ("remaps removed on quit", "removed when you quit", "退出 Keycord 即移除", "README.md", r"removed when you quit"),
    ("privacy tests exist (key stats)", "two of its tests", "其中两个测试", "Tests/KeycordCoreTests/StatsV2Tests.swift", r"func testEncodedStatsHoldOnlyAggregates"),
    ("privacy tests exist (pointer stats)", "two of its tests", "其中两个测试", "Tests/KeycordCoreTests/PointerTests.swift", r"func testEncodedPointerStatsHoldOnlyAggregates"),
    ("data folder", "~/Library/Application Support/Keycord/", "~/Library/Application Support/Keycord/", "README.md", r"~/Library/Application Support/Keycord/"),
    ("Homebrew command", "brew install --cask Olivia295/tap/keycord", "brew install --cask Olivia295/tap/keycord", "README.md", r"brew install --cask Olivia295/tap/keycord"),
    ("MIT License", "MIT License", "MIT 许可证", "LICENSE", r"MIT License"),
    ("signed and notarized", "signed and notarized", "签名并经过公证", "README.md", r"signed and notarized"),
    ("export as CSV or JSON", "export as CSV or JSON", "导出为 CSV 或 JSON", "README.md", r"CSV .*or JSON"),
    ("warning triangle when no input", "warning triangle", "警告三角形", "README.md", r"warning triangle"),
    ("a burst ends after a 2-second pause", "2-second pause", "停顿 2 秒", "Sources/KeycordCore/StatsRecorder.swift", r"burstGap: TimeInterval = 2\.0"),
    ("the menu bar item can show today's keys", "today’s keys and clicks", "今天的按键和点按", "README.md", r"The menu bar item itself can show today's keys"),
    ("Wooting press depth", "average depth and how often you bottom out", "平均深度和触底比例", "README.md", r"(?i)press depth"),
]
for name, e, z, path, pattern in FACTS:
    in_src = re.search(pattern, src(path), re.M) is not None
    claim(name, e in en and z in zh and in_src,
          f"en:{e in en} zh:{z in zh} source:{in_src}")

langs = json.loads(src("Localization/registry.json"))["locales"]
claim(f"{len(langs)} languages, every one named", len(langs) == 15 and "Fifteen" in en and "15 种" in zh)
for code, name in [("ja", "日本語"), ("ko", "한국어"), ("uk", "Українська"), ("pt-BR", "Português (Brasil)")]:
    claim(f"language {code} listed", any(l["code"] == code for l in langs) and name in en and name in zh)

network = subprocess.run(["grep", "-rlE", r"URLSession|NWConnection|import Network|CFNetwork", str(ROOT / "Sources")],
                         capture_output=True, text=True).stdout.strip()
claim("no network code in Sources/", network == "" and "no network code" in en and "没有联网代码" in zh, network)

n = len(brands_from_source())
claim(f"brand count ({n}) matches DeviceCatalog.swift", f"These {n} are also named" in en and f"以上 {n} 个品牌" in zh)

print("The page's demo counts with the app's own rules")
js = (SITE / "assets/site.js").read_text()
recorder = src("Sources/KeycordCore/StatsRecorder.swift")
ergo = src("Sources/KeycordCore/Ergonomics.swift")
for name, js_pat, swift_pat, swift in [
    ("burst needs 25 characters", r"MIN_BURST_CHARS = 25\b", r"minBurstChars = 25\b", recorder),
    ("burst needs 5 seconds", r"MIN_BURST_SECONDS = 5\b", r"minBurstSeconds: TimeInterval = 5\b", recorder),
    ("burst ends after 2 seconds", r"BURST_GAP = 2\b", r"burstGap: TimeInterval = 2\.0", recorder),
    ("key pitch 19.05 mm", r"UNIT_MM = 19\.05", r"unitMM = 19\.05", ergo),
    ("WPM capped at 250", r"\), 250\)", r"\)\), 250\)", recorder),
]:
    claim(name, re.search(js_pat, js) is not None and re.search(swift_pat, swift) is not None)
swift_fingers = dict((f, chars) for f, chars in re.findall(r'set\(\.(\w+), "([^"]+)"\)', ergo))
js_fingers = dict((f, chars) for f, chars in re.findall(r'put\("(\w+)", "([^"]+)"\)', js))
names = {"lp": "leftPinky", "lr": "leftRing", "lm": "leftMiddle", "li": "leftIndex", "ri": "rightIndex", "rm": "rightMiddle", "rr": "rightRing", "rp": "rightPinky"}
claim("finger map matches Ergonomics.fingerMap", len(js_fingers) == 8 and all(swift_fingers.get(names[k]) == v for k, v in js_fingers.items()),
      f"js={js_fingers} swift={swift_fingers}")
# Keys without a character: the page's event codes, by the HID usage the app uses.
USAGE = {"Escape": 0x29, "Tab": 0x2B, "CapsLock": 0x39, "ShiftLeft": 0xE1, "ControlLeft": 0xE0, "AltLeft": 0xE2,
         "Backspace": 0x2A, "Enter": 0x28, "ShiftRight": 0xE5, "AltRight": 0xE6, "MetaLeft": 0xE3, "MetaRight": 0xE7,
         "ArrowLeft": 0x50, "ArrowDown": 0x51, "ArrowUp": 0x52, "ArrowRight": 0x4F, "Space": 0x2C}
swift_finger = {}
for usages, f in re.findall(r"for u: UInt16 in \[([^\]]+)\] \{ m\[u\] = \.(\w+) \}", ergo):
    for u in re.findall(r"0x([0-9A-F]+)", usages):
        swift_finger[int(u, 16)] = f
for u, f in re.findall(r"m\[0x([0-9A-F]+)\] = \.(\w+)", ergo):
    swift_finger[int(u, 16)] = f
names.update({"lt": "leftThumb", "rt": "rightThumb"})
js_finger = {code: names[f] for code, f in re.findall(r'k\("(\w+)", "[^"]*", [\d.]+, F\.(\w+)\)', js) if code in USAGE}
wrong = [c for c, u in USAGE.items() if c != "Space" and js_finger.get(c) != swift_finger.get(u)]
claim("fingers for modifiers, arrows and editing keys match Ergonomics", not wrong, ", ".join(wrong))
js_frow = re.search(r'const fRow = \[([^\]]+)\]', js).group(1)
swift_frow = re.search(r"let fRow: \[Finger\] = \[([^\]]+)\]", ergo).group(1)
claim("F-row fingers match Ergonomics", [names[x] for x in re.findall(r'"(\w+)"', js_frow)] == re.findall(r"\.(\w+)", swift_frow))
claim("thumbs rest 0.75u in from each end of the space bar", "sp.w / 2 + 0.75" in js and "sp.w / 2 - 0.75" in js
      and "space.width / 2 + 0.75" in ergo and "space.width / 2 - 0.75" in ergo)
keynames = src("Sources/KeycordCore/KeyNames.swift")
swift_named = {int(u, 16): name for u, name in re.findall(r'0x([0-9A-F]{2}): "([^"]+)"', keynames)}
js_stored = dict(re.findall(r'(\w+): "([^"]+)"', re.search(r"const STORED = \{([^}]+)\}", js).group(1)))
wrong = [c for c, label in js_stored.items() if swift_named.get(USAGE.get(c)) != label]
claim("shortcut labels match KeyNames.named", len(js_stored) == 10 and not wrong, ", ".join(wrong))
claim("shortcut modifiers in Apple's order ⌃⌥⇧⌘", re.search(r'mods\.ctrl \? "⌃".*mods\.alt \? "⌥".*mods\.shift \? "⇧".*mods\.meta \? "⌘"', js) is not None
      and re.search(r'if ctrl \{ s \+= "⌃" \}\s*if opt \{ s \+= "⌥" \}\s*if shift \{ s \+= "⇧" \}\s*if cmd \{ s \+= "⌘" \}', recorder) is not None)
claim("no network requests in site.js", not re.search(r"fetch\(|XMLHttpRequest|sendBeacon|WebSocket|navigator\.connection", js))

print("Both languages say the same things")
for label, pat in [("numbers", r"\d+(?:[.,]\d+)*"), ("code", r"<code[^>]*>(.*?)</code>")]:
    a = sorted(re.findall(pat, en_html if label == "code" else en))
    b = sorted(re.findall(pat, zh_html if label == "code" else zh))
    if label == "numbers":  # Chinese writes some numbers as words or with different units
        a = sorted(x for x in a if len(x) > 1)
        missing = sorted(set(a) - set(b))
        claim("every multi-digit number on the English page is on the Chinese page", not missing, ", ".join(missing))
    else:
        claim("the same code snippets in both", a == b)

print("Local files and anchors")
for name, page, base in [("en", en_html, SITE), ("zh", zh_html, SITE / "zh")]:
    ids = set(re.findall(r'\bid="([^"]+)"', page))
    for ref in sorted(set(re.findall(r'(?:href|src)="([^"#:?]+)(?:\?[^"]*)?"', page))):
        p = (base / ref)
        if ref.endswith("/"):
            p = p / "index.html"
        claim(f"{name}: {ref} exists", p.exists())
    for frag in sorted(set(re.findall(r'href="#([^"]+)"', page))):
        claim(f"{name}: #{frag} has a target", frag in ids)
    for ref in re.findall(r'aria-(?:labelledby|controls|describedby)="([^"]+)"', page):
        for i in ref.split():
            claim(f"{name}: aria reference {i}", i in ids)
    for img in re.findall(r"<img [^>]*>", page):
        claim(f"{name}: image has alt and size: {img[:60]}", "alt=" in img and "width=" in img and "height=" in img)

if "--links" in sys.argv:
    print("External links")
    urls = sorted(set(re.findall(r'href="(https://[^"]+)"', en_html + zh_html)))
    for u in urls:
        if u.startswith("https://olivia295.github.io/"):
            continue
        try:
            req = urllib.request.Request(u, method="HEAD", headers={"User-Agent": "keycord-site-check"})
            code = urllib.request.urlopen(req, timeout=20).status
        except Exception as e:  # noqa: BLE001
            code = getattr(e, "code", str(e))
        claim(f"{u} → {code}", code == 200)
    # The DMG size shown matches the release asset.
    try:
        out = subprocess.run(["gh", "api", f"repos/Olivia295/keycord/releases/tags/v{v}", "--jq",
                              '.assets[] | select(.name|endswith(".dmg")) | .size'], capture_output=True, text=True, timeout=30)
        size = int(out.stdout.strip())
        claim(f"DMG is about {release['dmg_size_mb']} MB ({size} bytes)", round(size / 1e6) == release["dmg_size_mb"])
    except Exception as e:  # noqa: BLE001
        claim("DMG size checked with gh", False, str(e))

print()
if failures:
    sys.exit(f"{len(failures)} check(s) failed")
print("All checks passed.")
