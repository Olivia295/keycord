#!/usr/bin/env python3
"""Render the site's screenshots from the app itself, in English and Chinese.

    python3 site/shots.py

Builds a throwaway copy of Keycord (so the copy you run keeps its Input Monitoring permission),
runs it with --simulate --snapshot (24 sample devices; nothing is read from or written to disk),
then crops each screen into site/assets/shots/<lang>/<name>.webp. Needs cwebp (brew install webp)
and Pillow. Run it after a release that changes how the app looks.
"""
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DST = ROOT / "site/assets/shots"
LANGS = {"en": ("(en)", "en_US"), "zh": ("(zh-Hans)", "zh_CN")}

# name: (snapshot file, crop box in snapshot pixels, widest width kept)
CROPS = {
 # name: (file, box, max_width)
 "hero-overview": ("overview-sim-light.png", (0,0,2040,1530), 1400),
 "hero-typing":   ("stats-sim-light.png", (0,0,1960,1470), 1400),
 "hero-pointing": ("pointer-sim-light.png", (0,0,1960,1470), 1400),
 "overview":      ("overview-sim-light.png", (0,0,2040,1040), 1400),
 "punch":   ("stats-sim-light.png", (41,246,1388,827), 1100),
 "wpm":     ("stats-sim-light.png", (1420,246,1919,645), 700),
 "hands":   ("stats-sim-light.png", (41,863,841,1528), 840),
 "travel":  ("stats-sim-light.png", (1420,863,1919,1283), 700),
 "shortcuts":("stats-sim-light.png", (41,1562,761,1882), 760),
 "heatmap": ("stats-sim-light.png", (41,1974,1919,2559), 1400),
 "odometer":("stats-sim-light.png", (41,3048,861,3428), 860),
 "clickgrid":("pointer-sim-light.png", (40,865,1919,1816), 1300),
 "cursor":  ("pointer-sim-light.png", (40,1852,780,2181), 780),
 "gestures":("pointer-sim-light.png", (40,2215,638,2509), 700),
 "welcome": ("welcome-sim-light.png", (0,0,1080,970), 1000),
 "privacy": ("settings-privacy-sim-light.png", (522,0,1802,800), 1100),
}


def main():
    tmp = Path(tempfile.mkdtemp(prefix="keycord-shots-"))
    app = tmp / "Keycord.app"
    subprocess.run(["scripts/bundle.sh"], cwd=ROOT, env={**os.environ, "OUT": str(app)}, check=True,
                   stdout=subprocess.DEVNULL)
    binary = app / "Contents/MacOS/Keycord"
    for lang, (languages, locale) in LANGS.items():
        raw = tmp / lang
        raw.mkdir()
        subprocess.run([str(binary), "--simulate", "--snapshot", str(raw), "-AppleLanguages", languages,
                        "-AppleLocale", locale], check=True, timeout=120, stdout=subprocess.DEVNULL)
        out = DST / lang
        out.mkdir(parents=True, exist_ok=True)
        for name, (file, box, max_w) in CROPS.items():
            im = Image.open(raw / file).convert("RGB").crop(box)
            if im.width > max_w:
                im = im.resize((max_w, round(im.height * max_w / im.width)), Image.LANCZOS)
            save(im, out / f"{name}.webp", 86)
        # The menu without the simulation and low-battery notices: its header, then the device list.
        m = Image.open(raw / "menu-sim-light.png").convert("RGB")
        head, body = m.crop((0, 0, 680, 96)), m.crop((0, 298, 680, m.height))
        menu = Image.new("RGB", (680, head.height + body.height), "white")
        menu.paste(head, (0, 0))
        menu.paste(body, (0, head.height))
        save(menu, out / "menu.webp", 88)
        print(f"{lang}: {len(CROPS) + 1} screenshots in {out.relative_to(ROOT)}")


def save(im, path, quality):
    with tempfile.NamedTemporaryFile(suffix=".png") as f:
        im.save(f.name)
        subprocess.run(["cwebp", "-quiet", "-q", str(quality), f.name, "-o", str(path)], check=True)


if __name__ == "__main__":
    sys.exit(main())
