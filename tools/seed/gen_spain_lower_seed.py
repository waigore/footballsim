#!/usr/bin/env python3
"""Regenerate `tools/seed/spain_lower_seed.py` from the 2026-27 Wikipedia pages.

ESPN publishes no Spanish tier 3 or 4. The owner-approved alternate source
(#1227, sub-issue #1228) is the Primera/Segunda Federación 2026-27 pages on
Wikipedia, read through the MediaWiki API. This script fetches both, parses
every group's "Teams and locations" table into (display name, abbr, city,
stadium, capacity, group), and writes the data module the seed imports so the
identities stay faithful to the source rather than hand-typed.

It is a maintenance tool, not a build step: run it when the snapshot season
rolls over. Network needed.
"""

from __future__ import annotations

import json
import re
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tools" / "seed" / "spain_lower_seed.py"
API = "https://en.wikipedia.org/w/api.php?action=parse&page={}&prop=wikitext&format=json"
UA = "footballsim-seed/1.0 (https://github.com/waigore/footballsim)"

# Abbreviations are display-only and must be unique inside a competition. This
# map is authored so every club reads as itself; the generator falls back to a
# derived key (and then to a dedupe suffix) only for a name it has never seen.
KNOWN_ABBR = {
    # Primera Federación — Group 1
    "Arenas": "ARE", "Arenteiro": "ARN", "Avilés Industrial": "AVI", "Barakaldo": "BRK",
    "Bilbao Athletic": "BIA", "Cacereño": "CAC", "Celta Fortuna": "CFO",
    "Guadalajara": "GUA", "Lugo": "LUG", "Mérida": "MER", "Osasuna B": "OSB",
    "Ourense CF": "OUC", "Ponferradina": "PON", "Pontevedra": "PTV",
    "Racing Ferrol": "RFE", "Real Madrid Castilla": "RMC", "Talavera de la Reina": "TAL",
    "Tenerife": "TEN", "Unionistas": "UNI", "Zamora": "ZAM",
    # Primera Federación — Group 2
    "Alcorcón": "ALC", "Algeciras": "ALG", "Antequera": "ANT", "Atlético Madrileño": "ATM",
    "Atlético Sanluqueño": "ASL", "Betis Deportivo": "BET", "Cartagena": "CAR",
    "Eldense": "ELD", "Europa": "EUR", "Gimnàstic": "GIM", "Hércules": "HER",
    "Ibiza": "IBI", "Juventud Torremolinos": "JUV", "Marbella": "MAR", "Murcia": "MUR",
    "Sabadell": "SAB", "Sevilla Atlético": "SEA", "Tarazona": "TAR", "Teruel": "TER",
    "Villarreal B": "VIB",
    # Segunda Federación — Group 1
    "Atlético Astorga": "AST", "Ávila": "AVL", "Bergantiños": "BER", "Burgos Promesas": "BUP",
    "Coruxo": "CRX", "Deportivo Fabril": "FAB", "Gimnástica Segoviana": "GSE",
    "Langreo": "LAN", "Lealtad": "LEA", "Marino Luanco": "MLU", "Numancia": "NUM",
    "UD Ourense": "UOU", "Oviedo Vetusta": "OVV", "Rayo Cantabria": "RCA",
    "Salamanca": "SAL", "Sámano": "SAM", "Sarriana": "SAR", "Valladolid Promesas": "VAP",
    # Segunda Federación — Group 2
    "Alavés B": "ALB", "Alfaro": "ALF", "Amorebieta": "AMO", "Basconia": "BAS",
    "Beasain": "BEA", "Deportivo Aragón": "DAR", "Ebro": "EBR", "Eibar B": "EIB",
    "Ejea": "EJE", "Gernika": "GER", "SD Logroñés": "LOG", "UD Logroñés": "UDL",
    "Mutilvera": "MUT", "Náxara": "NAX", "Real Unión": "RUN", "Sestao River": "SES",
    "Tudelano": "TUD", "Utebo": "UTE",
    # Segunda Federación — Group 3
    "Alcoyano": "ALO", "Andratx": "AND", "Atlètic Lleida": "LLE",
    "Atlético Baleares": "BAL", "Barbastro": "BRB", "Barcelona Atlètic": "BAT",
    "Castellón B": "CAB", "Espanyol B": "ESB", "Girona B": "GIB",
    "Ibiza Islas Pitiusas": "IIP", "Olot": "OLO", "Poblense": "POB", "Porreres": "POR",
    "Reus FCR": "REU", "Sant Andreu": "SAN", "Terrassa": "TRS", "Torrent": "TOR",
    "Valencia Mestalla": "VAM",
    # Segunda Federación — Group 4
    "Águilas": "AGU", "Almería B": "ALM", "Atlético Antoniano": "ATO",
    "Atlético Malagueño": "AML", "Estepona": "EST", "Extremadura": "EXT", "Jaén": "JAE",
    "Linares": "LIN", "Lorca Deportiva": "LOR", "Málaga": "MLG", "Melilla": "MEL",
    "Minera": "MIN", "Puente Genil": "PGE", "Recreativo": "REC", "UCAM Murcia": "UCA",
    "Xerez": "XER", "Xerez Deportivo": "XED", "Yeclano": "YEC",
    # Segunda Federación — Group 5
    "Alcalá": "ALH", "Conquense": "CON", "Coria": "COR", "Elche Ilicitano": "ILI",
    "Fuenlabrada": "FUE", "Getafe B": "GEB", "Intercity": "INT",
    "Las Palmas Atlético": "LPA", "Moscardó": "MOS", "Navalcarnero": "NAV",
    "Orihuela": "ORI", "Quintanar del Rey": "QDR", "Rayo Majadahonda": "RMJ",
    "Rayo Vallecano B": "RVB", "Real Madrid C": "RMC",
    "San Sebastián de los Reyes": "SSR", "Socuéllamos": "SOC", "Tenerife B": "TEB",
}
# Two real clubs share the RMC key (Castilla in LL3, Real Madrid C in LL4) but
# they sit in different competitions, so the per-competition dedupe keeps both.

## A filial's senior, keyed by the filial's own display name -> the senior's
## abbreviation as the seed already ships it (the seed's LL/LL2 abbrs). A name
## absent from a tier this season simply drops out; the generator only emits
## the filiales that actually appear.
RESERVE_OF = {
    "Bilbao Athletic": "ATH",       # Athletic Club (LL)
    "Celta Fortuna": "CEL",         # Celta Vigo (LL)
    "Osasuna B": "OSA",             # Osasuna (LL)
    "Real Madrid Castilla": "RMA",  # Real Madrid (LL)
    "Villarreal B": "VIL",          # Villarreal (LL)
    "Sevilla Atlético": "SEV",      # Sevilla (LL)
    "Atlético Madrileño": "ATM",    # Atlético Madrid (LL)
    "Betis Deportivo": "BET",       # Real Betis (LL)
    "Burgos Promesas": "BUR",       # Burgos (LL2)
    "Deportivo Fabril": "DEP",      # Deportivo (LL)
    "Oviedo Vetusta": "OVI",        # Real Oviedo (LL2)
    "Valladolid Promesas": "VLL",   # Real Valladolid (LL2)
    "Alavés B": "ALA",              # Alavés (LL)
    "Eibar B": "EIB",               # Eibar (LL2)
    "Rayo Cantabria": "RAC",        # Racing Santander (LL)
    "Barcelona Atlètic": "BAR",     # Barcelona (LL)
    "Espanyol B": "ESP",            # Espanyol (LL)
    "Girona B": "GIR",              # Girona (LL2)
    "Castellón B": "CAS",           # Castellón (LL2)
    "Valencia Mestalla": "VAL",     # Valencia (LL)
    "Almería B": "ALM",             # Almería (LL2)
    "Atlético Malagueño": "MCF",    # Málaga (LL)
    "Getafe B": "GET",              # Getafe (LL)
    "Real Madrid C": "RMA",         # Real Madrid (LL)
    "Rayo Vallecano B": "RAY",      # Rayo Vallecano (LL)
    "Tenerife B": "TEN",            # Tenerife (LL2)
    "Las Palmas Atlético": "LPA",   # Las Palmas (LL2)
}


def fetch(page: str) -> str:
    cache = ROOT / ".cache" / "spain_lower" / (page.replace(" ", "_").replace("/", "-") + ".json")
    if cache.exists():
        return json.loads(cache.read_text(encoding="utf-8"))["parse"]["wikitext"]["*"]
    url = API.format(urllib.request.quote(page, safe=""))
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=40) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    cache.parent.mkdir(parents=True, exist_ok=True)
    cache.write_text(json.dumps(data), encoding="utf-8")
    return data["parse"]["wikitext"]["*"]


def _clean(cell: str) -> str:
    cell = re.sub(r"<ref.*?</ref>", "", cell, flags=re.S)
    cell = re.sub(r"<ref[^>]*/>", "", cell)
    cell = re.sub(r"\[\[([^\]|]+)\|([^\]]+)\]\]", r"\2", cell)
    cell = re.sub(r"\[\[([^\]]+)\]\]", r"\1", cell)
    return cell.strip().strip("|").strip()


_COMMUNITIES = {
    "Castile and León", "Galicia (Spain)", "Galicia", "Asturias", "Basque Country",
    "Valencian Community", "Murcia", "Madrid", "Canary Islands", "Andalusia",
    "Extremadura", "Aragon", "Catalonia", "Balearic Islands", "Castilla–La Mancha",
    "Navarre", "Cantabria", "La Rioja",
}


def _abbr(name: str) -> str:
    if name in KNOWN_ABBR:
        return KNOWN_ABBR[name]
    key = re.sub(r"[^A-Za-zÀ-ÿ ]", "", name)
    words = [w for w in key.split() if w]
    letters = "".join(w[0] for w in words if w.upper() not in ("DE", "DEL", "LA", "LAS"))
    cand = (letters or (words[0][:3] if words else "XXX")).upper()
    cand = re.sub(r"[^A-Z]", "", cand)
    if len(cand) < 3:
        cand = (cand + (words[-1].upper() if words else "XXX"))[:3]
    return cand[:3].ljust(3, "X")


def _group(text: str, prefix: str) -> list[tuple]:
    start = text.find("==Group " + prefix)
    if start < 0:
        start = text.find("==" + prefix)
    end = text.find("===League table", start)
    seg = text[start:end]
    # The group block carries a "Team changes" table before "Teams and
    # locations"; only the latter holds the club rows we want.
    anchor = seg.find("Teams and locations")
    if anchor >= 0:
        seg = seg[anchor:]
    opener = seg.find("{|")
    body = seg[opener:]
    body = body[: body.find("\n|}")]
    out: list[tuple] = []
    for chunk in body.split("\n|-"):
        normalized = re.sub(r"\n\s*\|(?!\|)", " || ", chunk)
        normalized = re.sub(r"\s+", " ", normalized)
        m = re.search(r"\[\[([^\]|]+?)(?:\|([^\]]+?))?\]\]\s*\|\|", normalized)
        if not m:
            continue
        display = (m.group(2) or m.group(1)).strip()
        # Column order on both pages: Team || Home city || [Community] || Stadium || Capacity.
        stripped = normalized.strip().lstrip("|").strip()
        raw_cells = [c.strip() for c in stripped.split("||")]
        cells = [_clean(re.sub(r"^align=[^|]*\|", "", c)) for c in raw_cells[1:]]
        cells = [c for c in cells if bool(c)]
        city = cells[0] if cells else ""
        stadium = ""
        cap = 0
        rest = cells[1:]
        # Drop an autonomous-community column when present.
        rest = [c for c in rest if c not in _COMMUNITIES]
        for cell in rest:
            nts = re.search(r"\{\{Nts\|([\d,]+)", cell)
            digits = re.fullmatch(r"([\d,]+)", cell)
            if nts:
                cap = int(nts.group(1).replace(",", ""))
            elif digits and int(digits.group(1).replace(",", "")) > 0:
                cap = int(digits.group(1).replace(",", ""))
            elif stadium == "":
                stadium = cell
        city = re.split(r"\s*\|\s*", city)[0].strip()
        out.append((display, _abbr(display), city, stadium, cap))
    return out


def _dedupe(rows: list[tuple]) -> list[tuple]:
    seen: dict[str, int] = {}
    out: list[tuple] = []
    for name, abbr, city, stadium, cap in rows:
        code = abbr
        n = 2
        while code in seen:
            code = (abbr[:2] + str(n))[:3]
            n += 1
        seen[code] = 1
        out.append((name, code, city, stadium, cap))
    return out


def emit() -> str:
    pf = fetch("2026–27 Primera Federación")
    sf = fetch("2026–27 Segunda Federación")
    primera = {"Group 1": _dedupe(_group(pf, "1")),
               "Group 2": _dedupe(_group(pf, "2"))}
    segunda = {f"Group {i}": _dedupe(_group(sf, str(i))) for i in range(1, 6)}
    assert [len(v) for v in primera.values()] == [20, 20], [len(v) for v in primera.values()]
    assert [len(v) for v in segunda.values()] == [18, 18, 18, 18, 18], \
        [len(v) for v in segunda.values()]

    lines: list[str] = []
    lines.append('"""Primera Federación and Segunda Federación club identities for the seed.')
    lines.append("")
    lines.append("Generated by `tools/seed/gen_spain_lower_seed.py` from the 2026-27")
    lines.append("Primera Federación and Segunda Federación pages on Wikipedia (the")
    lines.append("owner-approved alternate source for tiers 3-4, #1227). A row is")
    lines.append("(display name, abbr, city, stadium, capacity). Squads are synthesised")
    lines.append("by `tools/seed/pl_snapshot.py`, never licensed.")
    lines.append('"""')
    lines.append("")
    lines.append("PRIMERA_FEDERACION = {")
    for group, rows in primera.items():
        lines.append(f"    {group!r}: [")
        for row in rows:
            lines.append(f"        {row!r},")
        lines.append("    ],")
    lines.append("}")
    lines.append("")
    lines.append("SEGUNDA_FEDERACION = {")
    for group, rows in segunda.items():
        lines.append(f"    {group!r}: [")
        for row in rows:
            lines.append(f"        {row!r},")
        lines.append("    ],")
    lines.append("}")
    lines.append("")
    abbr_of = {name: abbr for rows in
               list(primera.values()) + list(segunda.values()) for name, abbr, *_ in rows}
    lines.append("## Filial abbr -> senior abbr, only for the filiales this season lists.")
    lines.append("RESERVE_OF = {")
    for comp, rows in (("LL3", primera), ("LL4", segunda)):
        codes: dict[str, str] = {}
        for group in rows.values():
            for name, abbr, *_ in group:
                if name in RESERVE_OF:
                    codes[abbr] = RESERVE_OF[name]
        lines.append(f"    {comp!r}: {{")
        for filial, senior in sorted(codes.items()):
            lines.append(f"        {filial!r}: {senior!r},")
        lines.append("    },")
    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def main() -> int:
    text = emit()
    OUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)} ({len(text.splitlines())} lines)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
