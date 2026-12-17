#!/usr/bin/env python3
"""Build the Keycord site: site/index.html (English) and site/zh/index.html (Chinese).

    python3 site/build.py

Reads site/src/page.html, site/src/strings.py, site/src/release.json, and the brand
table straight from Sources/KeycordCore/DeviceCatalog.swift, so the site's list of
recognised brands is the app's own. Fails when a string is missing in one language or a
placeholder is left unfilled.
"""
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
    vals.update(
        lang=lang, base=base, path="" if lang == "en" else "zh/", site_url=SITE_URL, repo_url=REPO_URL,
        shots=f"{base}assets/shots/{lang}/", dmg_url=dmg,
        other_lang_href="zh/" if lang == "en" else "../", other_lang_code=other["lang_code"],
        other_lang_name="简体中文" if lang == "en" else "English",
    )

    bands = []
    for i, (line, more, tone, on) in enumerate(s["care"]):
        bands.append(
            f'<div class="band{" is-on" if on else ""}" data-tone="{tone}">'
            f'<div class="band__text"><p class="band__line" id="band-{i}">{line}</p>'
            f'<p class="band__more" id="band-{i}-more">{more}</p></div>'
            f'<button class="switch" type="button" role="switch" aria-checked="{"true" if on else "false"}" '
            f'aria-labelledby="band-{i}" aria-describedby="band-{i}-more" data-ui></button></div>'
        )
    vals["care_bands"] = "\n    ".join(bands)

    tiles = []
    for i, (title, body) in enumerate(s["hw"]):
        tiles.append(f'<div class="mark"><h3>{title}</h3><p>{body}</p></div>')
    vals["hw_tiles"] = "\n    ".join(tiles)

    vals["privacy_kept"] = "".join(f"<li>{x}</li>" for x in s["privacy_kept"])
    vals["privacy_never"] = "".join(f"<li>{x}</li>" for x in s["privacy_never"])

    vals["compare_head"] = "".join(
        ('<th scope="col" class="is-us">' if i == 0 else '<th scope="col">') + c + "</th>" for i, c in enumerate(s["compare_cols"])
    )
    rows = []
    for name, cells in s["compare_rows"]:
        tds = []
        for i, c in enumerate(cells):
            cls, text = (c.split(":", 1) if re.match(r"^(yes|no):", c) else ("", c))
            classes = " ".join(x for x in ("is-us" if i == 0 else "", cls) if x)
            attr = (' class="' + classes + '"' if classes else "") + ' data-label="' + html.escape(s["compare_cols"][i]) + '"'
            tds.append(f"<td{attr}>{text}</td>")
        rows.append(f'<tr><th scope="row">{name}</th>{"".join(tds)}</tr>')
    vals["compare_rows"] = "".join(rows)

    cards = []
    for i, (tab, q, a) in enumerate(s["faq"]):
        open_ = i == 0
        cards.append(
            f'<div class="card" style="--n:{min(i, 5)}"><span class="card__tab" aria-hidden="true">{tab}</span>'
            f'<div class="card__body"><h3><button class="card__q" type="button" aria-expanded="{"true" if open_ else "false"}" '
            f'aria-controls="faq-{i}" id="faq-q-{i}">{q}</button></h3>'
            f'<div class="card__a" id="faq-{i}" role="region" aria-labelledby="faq-q-{i}"{"" if open_ else " hidden"}><p>{a}</p></div></div></div>'
        )
    vals["faq_cards"] = "".join(cards)

    steps = [{"name": n, "clause": c, "detail": d} for n, c, d in s["steps"]]
    for i, st in enumerate(steps, 1):
        vals[f"step{i}_n"], vals[f"step{i}_t"], vals[f"step{i}_d"] = st["name"], st["clause"], st["detail"]
    vals["steps_json"] = json.dumps(steps, ensure_ascii=False).replace("</", "<\\/")

    vals["brands_json"] = json.dumps(brands, ensure_ascii=False).replace("</", "<\\/")
    vals["brands_foot"] = s["brands_foot"].replace("{n}", str(len(brands)))
    vals["js_strings"] = json.dumps({
        "count": s["try_count"], "countOne": s["try_count_one"], "countZero": s["try_count_zero"],
        "howVendor": s["how_vendor"], "howProduct": s["how_product"], "howBoth": s["how_both"],
        "more": s["brands_more"],
        "captions": [s["cap_hero_overview"], s["cap_hero_typing"], s["cap_hero_pointing"]],
    }, ensure_ascii=False).replace("</", "<\\/")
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
