"""Титры (§8.12): data/credits.json из audio/_source/manifest.csv и списка ниже.

Звуки CC-BY обязаны назвать автора, запись и лицензию — они берутся из манифеста, поэтому после нового звука
запустить снова. Остальное (модели, клипы, инструменты) — из docs/LICENSES.md, руками: строка здесь появляется
вместе со строкой там. Показывает CreditsScreen.
Запуск из корня проекта: python tools/ui/build_credits.py
"""
import csv
import json
import re
from pathlib import Path

MANIFEST = Path("audio/_source/manifest.csv")
OUT = Path("data/credits.json")

AFTER = [
    ("Модели и движения", [
        "Базовое тело — MakeHuman (MPFB), CC0",
        "Манекен и клипы — Quaternius, CC0",
        "Клипы — Mixamo (Adobe)",
        "Creep Creature — andriichykrii (CGTrader)",
        "Ork Berserker — dremorn (CGTrader)",
        "Free Animation Pack — animasterstudio (CGTrader)",
        "Глаза — Eye Kit, CG Boost",
        "Модели сделаны с помощью Tripo AI, TRELLIS.2 и Hi3D",
    ]),
    ("Сделано с помощью нейросетей", [
        "Музыка — ACE Music",
        "Звуковой фон — Stable Audio 3 (Stability AI)",
        "Движения и огонь — MiniMax H3, Wan 2.2",
        "Концепты — FLUX, Z-Image",
    ]),
    ("Движок", [
        "Godot Engine — © Juan Linietsky, Ariel Manzur и участники проекта, лицензия MIT",
        "godotengine.org/license",
        "Dialogic 2 — © Emilio Coppola и участники проекта, лицензия MIT",
    ]),
]


def split(row: dict) -> list[tuple[str, str, str]]:
    """Автор, запись, лицензия. Звук из двух записей назван через « + » — части идут по порядку."""
    authors = [part.strip() for part in row["author"].split(" + ")]
    licenses = [part.strip() for part in row["license"].split(" + ")]
    if len(licenses) != len(authors):
        licenses = [row["license"]] * len(authors)
    found = re.findall(r"freesound\.org/s/(\d+)", row["source"])
    links = iter(found)
    return [(author, next(links, "") if "Freesound" in author else "", license_) for author, license_ in zip(authors, licenses)]


def main() -> None:
    named: dict[tuple[str, str], set[str]] = {}
    free: set[str] = set()
    with MANIFEST.open(encoding="utf-8", newline="") as file:
        for row in csv.DictReader(file):
            for author, link, license_ in split(row):
                if license_.startswith("CC-BY"):
                    named.setdefault((author.replace(" (Freesound)", ""), license_.replace("CC-BY", "CC BY")), set()).add(link)
                elif license_ == "CC0":
                    free.add(author.replace(" (Freesound)", ""))
    sounds = []
    for (author, license_), links in sorted(named.items(), key=lambda item: item[0][0].lower().lstrip("-")):
        records = ", ".join(sorted(link for link in links if link))
        sounds.append(f"{author} — {license_}" + (f" · freesound.org/s/ {records}" if records else ""))
    parts = [{"title": "Звуки", "lines": sounds + ["Записи обрезаны и сведены.", "creativecommons.org/licenses/by/4.0 · by/3.0"]}]
    parts.append({"title": "Звуки в общественном достоянии, CC0", "lines": [", ".join(sorted(free, key=str.lower))]})
    parts += [{"title": title, "lines": lines} for title, lines in AFTER]
    OUT.write_text(json.dumps(parts, ensure_ascii=False, indent="\t") + "\n", encoding="utf-8", newline="\n")
    print(OUT, len(sounds), "авторов CC BY,", len(free), "CC0")


if __name__ == "__main__":
    main()
