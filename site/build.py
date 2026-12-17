#!/usr/bin/env python3
"""Build the Keycord site: site/index.html (English) and site/zh/index.html (Chinese).

    python3 site/build.py

Reads site/src/page.html, site/src/strings.py, site/src/release.json, and the brand
table straight from Sources/KeycordCore/DeviceCatalog.swift, so the site's list of
recognised brands is the app's own. Fails when a string is missing in one language or a
placeholder is left unfilled.
"""
import hashlib
import html
import json
import re
import sys
from pathlib import Path

SITE = Path(__file__).resolve().parent
ROOT = SITE.parent
sys.path.insert(0, str(SITE / "src"))
from strings import EN, ZH  # noqa: E402

SITE_URL = "https://olivia295.github.io/keycord/"
REPO_URL = "https://github.com/Olivia295/keycord"

SOURCE_NAMES = {
    "usb.ids": "usb.ids",
    "qmk": "QMK",
    "wooting-sdk": "Wooting SDK",
    "Bluetooth SIG": "Bluetooth SIG",
}


def brands_from_source():
    """Brands Keycord names: by vendor ID (DeviceCatalog.vendors) or by product name (productBrands)."""
    swift = (ROOT / "Sources/KeycordCore/DeviceCatalog.swift").read_text()
    vendors = {}
    for vid, name, source in re.findall(r'0x([0-9A-F]{4}): Brand\(name: "([^"]+)", source: "([^"]+)"\)', swift):
        if name.startswith("QMK"):
            continue  # handwired boards, not a brand
        src = next((v for k, v in SOURCE_NAMES.items() if source.startswith(k)), source)
        entry = vendors.setdefault(name, {"name": name, "vendor": True, "product": False, "sources": []})
        if src not in entry["sources"]:
            entry["sources"].append(src)
    extra = re.search(r'let extra = \[(.*?)\]\n', swift, re.S).group(1)
    for key, name in re.findall(r'"([^"]+)": "([^"]+)"', extra):
        entry = vendors.setdefault(name, {"name": name, "vendor": False, "product": False, "sources": []})
        entry["product"] = True
        entry.setdefault("aliases", [])
        if key.lower() != name.lower():
            entry["aliases"].append(key)
    # "Akko / MonsGeek" share 0xFFFE; the product name tells them apart.
    shared = vendors.pop("Akko / MonsGeek", None)
    for n in ("Akko", "MonsGeek"):
        if n in vendors and shared:
            vendors[n]["vendor"] = True
            vendors[n]["sources"] = shared["sources"]
    wooting = re.findall(r'0x[0-9A-F]{4}: "(Wooting [^"]+)"', swift)
    if "Wooting" in vendors:
        vendors["Wooting"]["models"] = sorted(set(wooting))
    out = sorted(vendors.values(), key=lambda b: b["name"].lower())
    return out


def fill(text, values):
    return re.sub(r"\{(v|size)\}", lambda m: values[m.group(1)], text)


def render(lang, s, release, brands):
    v, size_mb = release["version"], release["dmg_size_mb"]
    size = f"{size_mb} MB"
    tv = {"v": v, "size": size}
    t = lambda k: fill(s[k], tv)  # noqa: E731
    base = "" if lang == "en" else "../"
    other = ZH if lang == "en" else EN
    dmg = f"{REPO_URL}/releases/download/v{v}/Keycord-{v}.dmg"

    vals = {k: fill(val, tv) for k, val in s.items() if isinstance(val, str)}
    ver = lambda f: hashlib.sha1((SITE / "assets" / f).read_bytes()).hexdigest()[:10]  # noqa: E731
    vals.update(
        css_v=ver("site.css"), js_v=ver("site.js"),
        lang=lang, base=base, path="" if lang == "en" else "zh/", site_url=SITE_URL, repo_url=REPO_URL,
        shots=f"{base}assets/shots/{lang}/", dmg_url=dmg,
        other_lang_href="zh/" if lang == "en" else "../", other_lang_code=other["lang_code"],
        other_lang_name="简体中文" if lang == "en" else "English",
    )

    esc = html.escape
    alt = lambda k: esc(s[k], quote=True)  # noqa: E731
    shots = vals["shots"]
    # One article per chapter: words, a live readout, and the same view cropped from the app.
    crops = {
        "heat": ("heatmap.webp", 1400, 436, "alt_heatmap", "left top"),
        "hands": ("hands.webp", 800, 615, "alt_hands", "left 40%"),
        "speed": ("wpm.webp", 499, 399, "alt_wpm", "center 30%"),
        "shortcuts": ("shortcuts.webp", 720, 320, "alt_short", "left top"),
        "pointer": ("clickgrid.webp", 1300, 658, "alt_click", "left 30%"),
        "devices": ("odometer.webp", 820, 380, "alt_odo", "left top"),
    }
    readouts = {
        "heat": (f'<dl class="read__stats"><div><dt>{s["r_presses"]}</dt><dd class="roll" data-roll="total">0</dd></div>'
                 f'<div><dt>{s["r_keys"]}</dt><dd class="roll" data-roll="distinct">0</dd></div></dl>'
                 f'<p class="read__label">{s["r_top"]}</p><ol class="read__top" data-top></ol>'),
        "hands": (f'<div class="split" data-split style="--l:50%"><span><small>{s["r_left"]}</small><b data-left>–</b></span>'
                  f'<span><small>{s["r_right"]}</small><b data-right>–</b></span></div>'
                  f'<dl class="read__stats"><div><dt>{s["r_travel"]}</dt><dd data-travel>0</dd></div></dl>'
                  f'<p class="read__label" data-home></p>'),
        "speed": (f'<dl class="read__stats"><div><dt>{s["r_wpm"]}</dt><dd data-wpm>–</dd></div></dl>'
                  f'<div class="burst" data-burst aria-hidden="true">' + "<i></i>" * 25 + '</div>'
                  f'<p class="read__label" data-wpm-msg></p><p class="read__label" data-wpm-best></p><p class="sr" aria-live="polite" data-wpm-live></p>'),
        "shortcuts": (f'<p class="read__label">{s["r_short"]}</p><ol class="read__short" data-short></ol>'),
        "pointer": (f'<dl class="read__stats"><div><dt>{s["r_cursor"]}</dt><dd data-cursor>0</dd></div>'
                    f'<div><dt>{s["r_clicks"]}</dt><dd class="roll" data-roll="clicks">0</dd></div>'
                    f'<div><dt>{s["r_scroll"]}</dt><dd data-scroll>0</dd></div></dl>'
                    f'<p class="read__note small">{s["r_pointer_note"]}</p>'),
        "devices": (f'<ul class="devs"><li><span class="devs__icon devs__icon--kb" aria-hidden="true"></span><span>{s["r_device_kb"]}</span><b data-dev-keys></b></li>'
                    f'<li><span class="devs__icon devs__icon--pt" aria-hidden="true"></span><span>{s["r_device_pointer"]}</span><b data-dev-clicks></b></li></ul>'),
    }
    arts, jump = [], []
    for cid, short, title, body in s["chapters"]:
        f_, w, h, a, pos = crops[cid]
        arts.append(
            f'<article class="ch" id="ch-{cid}" data-ch="{cid}" aria-labelledby="ch-{cid}-t">'
            f'<h2 class="ch__t" id="ch-{cid}-t">{title}</h2><p class="ch__d">{body}</p>'
            f'<div class="read" data-read="{cid}" data-sample="{esc(s["demo_tag"], quote=True)}">{readouts[cid]}</div>'
            f'<figure class="ch__app"><img src="{shots}{f_}" width="{w}" height="{h}" style="--pos:{pos}" alt="{alt(a)}" loading="lazy">'
            f'<figcaption>{s["in_app"]}</figcaption></figure></article>'
        )
        jump.append(f'<a class="jump" href="#ch-{cid}" data-jump="{cid}"><span>{short}</span></a>')
    vals["chapters_html"] = "\n    ".join(arts)
    vals["chapter_jump"] = "".join(jump)
    vals["sound_off"] = s["js"]["soundOff"]

    NOTAB, LAZY = ' tabindex="-1"', ' loading="lazy"'
    app_files = [("hero-overview.webp", "alt_hero_overview"), ("hero-typing.webp", "alt_hero_typing"), ("hero-pointing.webp", "alt_hero_pointing")]
    vals["app_tabs_html"] = "".join(
        f'<button class="cap cap--small" type="button" role="tab" id="app-tab-{i}" aria-controls="app-panel-{i}" '
        f'aria-selected="{"true" if i == 0 else "false"}"{"" if i == 0 else NOTAB} data-app-tab="{i}"><span>{name}</span></button>'
        for i, name in enumerate(s["app_tabs"])
    )
    vals["app_panels_html"] = "".join(
        f'<div class="app__frame{" is-on" if i == 0 else ""}" role="tabpanel" id="app-panel-{i}" aria-labelledby="app-tab-{i}"{"" if i == 0 else " hidden"}>'
        f'<img src="{shots}{f_}" width="1400" height="1050" alt="{alt(a)}"{LAZY}></div>'
        for i, (f_, a) in enumerate(app_files)
    )
    vals["app_more_html"] = "".join(f"<li>{x}</li>" for x in s["app_more"])

    vals["care_html"] = "".join(
        f'<div class="ck{" is-lit" if on else ""}"><button class="ck__key" type="button" id="care-{i}" aria-expanded="false" aria-controls="care-{i}-more">'
        f'<i class="led" aria-hidden="true"></i><small class="ck__state">{s["care_on"] if on else s["care_off"]}</small><span>{line}</span></button>'
        f'<p class="ck__more" id="care-{i}-more" hidden>{more}</p></div>'
        for i, (line, more, on) in enumerate(s["care"])
    )
    vals["hw_html"] = "".join(f'<div class="hw__item"><h3>{t}</h3><p>{b}</p></div>' for t, b in s["hw"])

    vals["privacy_kept"] = "".join(f"<li>{x}</li>" for x in s["privacy_kept"])
    vals["privacy_never"] = "".join(f"<li>{x}</li>" for x in s["privacy_never"])

    vals["steps_html"] = "".join(
        f'<li class="step"><span class="kcap kcap--word">{name}</span><p>{d}</p></li>' for name, d in s["steps"]
    )
    vals["faq_html"] = "".join(
        f'<details class="q" name="faq"{" open" if i == 0 else ""}><summary>{q}</summary><div class="q__a"><p>{a}</p></div></details>'
        for i, (q, a) in enumerate(s["faq"])
    )

    vals["brands_json"] = json.dumps(brands, ensure_ascii=False).replace("</", "<\\/")
    vals["brands_foot"] = s["brands_foot"].replace("{n}", str(len(brands)))
    vals["js_strings"] = json.dumps(s["js"], ensure_ascii=False).replace("</", "<\\/")
    vals["ld_json"] = json.dumps({
        "@context": "https://schema.org", "@type": "SoftwareApplication", "name": "Keycord",
        "operatingSystem": "macOS 14 or later", "applicationCategory": "UtilitiesApplication",
        "softwareVersion": v, "description": vals["meta_description"], "url": SITE_URL + vals["path"],
        "downloadUrl": dmg, "license": "https://opensource.org/licenses/MIT",
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
        "inLanguage": s["lang_code"],
    }, ensure_ascii=False)

    page = (SITE / "src/page.html").read_text()
    out = re.sub(r"\{\{(\w+)\}\}", lambda m: vals[m.group(1)], page)
    left = re.findall(r"\{\{\w+\}\}|\{v\}|\{size\}", out)
    if left:
        sys.exit(f"{lang}: unfilled placeholders {sorted(set(left))}")
    return out


def main():
    missing = (set(EN) ^ set(ZH))
    if missing:
        sys.exit(f"strings missing in one language: {sorted(missing)}")
    for k in EN:
        if isinstance(EN[k], list) and len(EN[k]) != len(ZH[k]):
            sys.exit(f"list {k} has {len(EN[k])} items in English, {len(ZH[k])} in Chinese")
    release = json.loads((SITE / "src/release.json").read_text())
    changelog = (ROOT / "CHANGELOG.md").read_text()
    latest = re.search(r"^## (\d+\.\d+\.\d+)", changelog, re.M).group(1)
    if latest != release["version"]:
        sys.exit(f"release.json says {release['version']} but CHANGELOG.md's latest is {latest}")
    brands = brands_from_source()
    (SITE / "index.html").write_text(render("en", EN, release, brands))
    (SITE / "zh").mkdir(exist_ok=True)
    (SITE / "zh/index.html").write_text(render("zh", ZH, release, brands))
    print(f"built site/index.html and site/zh/index.html: Keycord {release['version']}, {len(brands)} brands")


if __name__ == "__main__":
    main()
