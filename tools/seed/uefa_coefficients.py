"""Live UEFA ranking data: the access-by-rank table, the league-phase composition,
five-season priors and the stub reserve.

Everything is **derived from the shipped 2026/27 entry list** in
`uefa_seed_data`, so the seeded priors reproduce the shipped shape by
construction (`C-UEFA-09`): the shipped association order is the rank order, and
each association's shipped slots become the bundle of the rank it occupies. The
table is keyed by rank, so an association that moves inherits the bundle of the
rank it reaches.

Two declarations make the league phase close at exactly 36 by construction
(`C-UEFA-07`):

* the **access-by-rank table** gives each association its places per round;
* the **composition** says how a league phase is built from them —
  `1 UCL TH + 1 UEL TH + 2 EPS + rank places + qualifying winners = 36`, where
  `qualifying winners` is the feeder-round winners plus the drop-ins.

The honour slots are competition-level, so they are not folded into one
association's bundle.
"""

from __future__ import annotations

import hashlib

PRIOR_SEASONS = 5
LP_CLUBS = 36
ASSOCIATION_FLOOR = 0.20
CLUB_CAP = 0.90
RESERVE_TOTAL = 3.5
BAND_RANGES = {1: (34.0, 26.0), 2: (22.0, 16.0), 3: (10.5, 7.5), 4: (5.5, 2.5)}

SHIPPED = ("ENG", "ESP", "GER", "ITA", "FRA")
SHIPPED_CUPS = {
    "ENG": {"UEL": "FAC", "UECL": "EFLC"},
    "ESP": {"UEL": "CDR"},
    "GER": {"UEL": "DFBP"},
    "ITA": {"UEL": "CI"},
    "FRA": {"UEL": "CDF"},
}
SHIPPED_CUP_ROUND = {
    "ENG": {"UEL": "LP", "UECL": "POMP"},
    "ESP": {"UEL": "LP"},
    "GER": {"UEL": "LP"},
    "ITA": {"UEL": "LP"},
    "FRA": {"UEL": "LP"},
}
CUP_ONLY = {"LIE"}
EXCLUDED = {"RUS"}
EPS_COUNT = 2

## The honour slots each league phase carries, and the feeder rounds whose
## winners fill the rest.  The shipped `drops` table supplies the drop-ins.
COMPOSITION = {
    "UCL": {"th": ["UCL", "UEL"], "eps": EPS_COUNT,
            "feeds": ["POCH", "POLP"], "clubs": LP_CLUBS},
    "UEL": {"th": [], "eps": 0, "feeds": ["PO"], "clubs": LP_CLUBS},
    "UECL": {"th": [], "eps": 0, "feeds": ["POCH", "POMP"], "clubs": LP_CLUBS},
}


def entrant_rounds() -> dict[str, dict[str, dict[str, int]]]:
    """association -> competition -> round -> entrant count, from the shipped list."""
    from uefa_seed_data import ENTRANTS

    out: dict[str, dict[str, dict[str, int]]] = {}
    for cid, rounds in ENTRANTS.items():
        for rid, entrants in rounds.items():
            for iso, _name in entrants:
                out.setdefault(iso, {}).setdefault(cid, {})
                out[iso][cid][rid] = out[iso][cid].get(rid, 0) + 1
    return out


def _slot(iso: str, cid: str, rid: str, index: int = 0) -> tuple:
    """The slot kind at `index` in one round of an association's bundle.

    The declared `ACCESS` row owns the kind: a cup winner fills its own slot and
    the Dutch play-off place is a `playoff` slot, not a league place. A `place`
    declaration or no declaration falls through to the shipped cup table and
    then to a plain place.
    """
    from uefa_seed_data import ACCESS

    declared = ACCESS.get(iso, {}).get(cid, {}).get(rid)
    if declared is not None:
        if index < len(declared):
            return declared[index]
        return ("place", 0)
    if iso in SHIPPED and rid == SHIPPED_CUP_ROUND.get(iso, {}).get(cid):
        return ("cup", SHIPPED_CUPS[iso][cid])
    return ("place", 0)


def access() -> dict[int, dict[str, dict[str, list]]]:
    """rank -> competition -> round -> slots. Rank 1 holds the strongest bundle.

    The rank is the **entrant order**, not the raw FIFA code order: Russia is
    excluded, so its gap closes and the 54 remaining associations occupy ranks
    1..54. The prior ranking is over the same 54, so the two line up exactly and
    the shipped shape is reproduced (`C-UEFA-09`).

    The Champions League league phase carries four honour slots — two title
    holders and two European Performance Spots — inside its 29 direct places.
    They are **not** part of any association's rank bundle: `honour_rows()`
    declares them once per competition, and the rank bundles carry the remaining
    25 places. Adding the two back gives the shipped 29, so the composition still
    closes at exactly 36.
    """
    from uefa_seed_data import ASSOCIATIONS

    by_iso = entrant_rounds()
    entrant_order = [iso for _rank, (iso, _name) in sorted(ASSOCIATIONS.items())
                     if iso not in EXCLUDED]
    rank_of = {iso: index + 1 for index, iso in enumerate(entrant_order)}
    table: dict[int, dict[str, dict[str, list]]] = {
        rank: {} for rank in range(1, len(entrant_order) + 1)}
    for iso, comps in by_iso.items():
        if iso in EXCLUDED:
            continue
        rank = rank_of.get(iso)
        if rank is None:
            continue
        bundle: dict[str, dict[str, list]] = {}
        for cid, rounds in comps.items():
            bundle[cid] = {}
            for rid, count in rounds.items():
                bundle[cid][rid] = [_slot(iso, cid, rid, i) for i in range(count)]
        if iso in CUP_ONLY:
            bundle = _cup_only(bundle)
        elif rank >= 9:
            bundle = _cup_covered(bundle)
        table[rank] = bundle
    return table


def _cup_covered(bundle: dict[str, dict[str, list]]) -> dict[str, dict[str, list]]:
    """Mark one Europa League slot as a cup-winner slot on a cup-bearing rank.

    The access list is keyed by rank, so a moved association inherits the bundle
    of the rank it reaches. A live national cup must never fall out of Europe
    because its new rank was authored from an association whose bundle named no
    cup slot; marking the first UEL slot as `cup` keeps the domestic-cup winner
    in every rank bundle below the frozen top eight. The detail stays empty so
    the sim fills it from the moving association's own cup.
    """
    uel = bundle.get("UEL", {})
    if not uel:
        return bundle
    for slots in uel.values():
        for kind, _detail in slots:
            if kind == "cup":
                return bundle
    round_id = next(iter(uel))
    if uel[round_id]:
        uel[round_id][0] = ("cup", "")
    return bundle


def _cup_only(bundle: dict[str, dict[str, list]]) -> dict[str, dict[str, list]]:
    out: dict[str, dict[str, list]] = {}
    for cid, rounds in bundle.items():
        if cid == "UECL" and "Q2MP" in rounds:
            out.setdefault(cid, {})["Q2MP"] = [("cup", "LIE") for _ in rounds["Q2MP"]]
    return out


def _road(cid: str) -> dict:
    from uefa_seed_data import COMPETITIONS

    return {r["id"]: r for r in COMPETITIONS[cid]["rules"]["rounds"]}


def _drops(cid: str) -> dict:
    from uefa_seed_data import COMPETITIONS

    return COMPETITIONS[cid]["rules"].get("drops", {})


def _field(cid: str, rid: str, drops_into: dict, winners: dict) -> int:
    """A qualifying round's field: entrants + feeder winners + drop-ins."""
    base = sum(count for rounds in entrant_rounds().values()
               for count in [rounds.get(cid, {}).get(rid, 0)] if count)
    total = base + drops_into.get((cid, rid), 0)
    for feeder in _road(cid)[rid].get("feeds", []):
        total += winners.get((cid, feeder), 0)
    return total


def composition_check() -> dict[str, dict]:
    """Prove every round's field is even and each league phase sums to 36."""
    from uefa_seed_data import COMPETITIONS

    winners: dict[tuple[str, str], int] = {}
    drops_into: dict[tuple[str, str], int] = {}
    fluent = ["Q1", "Q2", "Q2CH", "Q2LP", "Q3CH", "Q3LP", "Q2MP", "Q3MP", "Q3CH",
              "PO", "POCH", "POLP", "POMP"]
    out: dict[str, dict] = {}
    for cid in COMPETITIONS:
        rounds = [r["id"] for r in COMPETITIONS[cid]["rules"]["rounds"]
                  if r["id"] != "LP"]
        for _ in range(len(fluent) + 1):
            for rid in rounds:
                if (cid, rid) in winners:
                    continue
                feeds = _road(cid)[rid].get("feeds", [])
                if any((cid, f) not in winners for f in feeds):
                    continue
                field = _field(cid, rid, drops_into, winners)
                winners[(cid, rid)] = field // 2
                for drop in _drops(cid).get(rid, []):
                    drops_into[(drop["to"], drop["round"])] = \
                        drops_into.get((drop["to"], drop["round"]), 0) + drop["count"]
        comp = COMPOSITION[cid]
        direct = sum(r.get(cid, {}).get("LP", 0) for r in entrant_rounds().values())
        feeders = sum(winners.get((cid, f), 0) for f in comp["feeds"])
        lps = [k for k in drops_into if k[0] == cid and k[1] == "LP"]
        drop_in = sum(drops_into[k] for k in lps)
        honours = len(comp["th"]) + comp["eps"]
        rank_places = direct - honours
        total = honours + rank_places + feeders + drop_in
        even = all(_field(cid, rid, drops_into, winners) % 2 == 0
                   for rid in rounds if _field(cid, rid, drops_into, winners) > 0)
        out[cid] = {"direct": direct, "drop_in": drop_in, "honours": honours,
                    "rank_places": rank_places, "feeders": feeders,
                    "total": total, "even": even,
                    "closes": total == comp["clubs"] and even}
    return out


def league_phase_composition() -> dict[str, dict]:
    """The composition each league phase must satisfy, read from the shipped table."""
    checked = composition_check()
    out: dict[str, dict] = {}
    for cid, row in checked.items():
        comp = COMPOSITION[cid]
        out[cid] = {"clubs": comp["clubs"], "th": list(comp["th"]), "eps": comp["eps"],
                    "rank_places": row["rank_places"], "qualifying": row["feeders"],
                    "drop_ins": row["drop_in"], "closes": row["closes"]}
    return out


def association_priors() -> dict[str, dict[int, dict[str, float]]]:
    """Five prior seasons of association coefficient, ranked by entrant order.

    The five-season total falls strictly with rank, so ranking the end of every
    prior season reproduces the shipped order (`C-UEFA-09`).
    """
    from uefa_seed_data import ASSOCIATIONS

    by_iso = entrant_rounds()
    entrant_order = [iso for _rank, (iso, _name) in sorted(ASSOCIATIONS.items())
                     if iso not in EXCLUDED]
    out: dict[str, dict[int, dict[str, float]]] = {}
    for position, iso in enumerate(entrant_order):
        rank = position + 1
        total = max(58.0 - float(rank) * 0.9, 2.0)
        clubs = max(sum(count for rounds in by_iso.get(iso, {}).values()
                        for count in rounds.values()), 1)
        seasons: dict[int, dict[str, float]] = {}
        for offset in range(PRIOR_SEASONS):
            season = -PRIOR_SEASONS + offset
            coefficient = round(total / PRIOR_SEASONS, 3)
            seasons[season] = {"coefficient": coefficient, "clubs": clubs,
                               "points": round(coefficient * clubs, 3)}
        out[iso] = seasons
    return out


def association_five_year(priors: dict[str, dict[int, dict[str, float]]],
                          through: int = -1) -> dict[str, float]:
    return {iso: round(sum(seasons[s]["coefficient"]
                           for s in range(through - PRIOR_SEASONS + 1, through + 1)
                           if s in seasons), 3)
            for iso, seasons in priors.items()}


def _entrant_order() -> list[str]:
    """The shipped entrants from the strongest entry stage to the weakest.

    The round table is chronological, so walking a competition's rounds
    backwards reads the league phase first and the first qualifying round last;
    the three competitions stay in UCL, UEL, UECL order.
    """
    from uefa_seed_data import ENTRANTS

    names: list[str] = []
    seen: set[str] = set()
    for cid in ("UCL", "UEL", "UECL"):
        rounds = ENTRANTS.get(cid, {})
        for rid in reversed(list(rounds.keys())):
            for _iso, name in rounds[rid]:
                if name not in seen:
                    seen.add(name)
                    names.append(name)
    return names


def _club_slots() -> dict[str, tuple[int, int, int]]:
    """club -> (band, position inside the band, band size)."""
    names = _entrant_order()
    size = max(len(names) // 4, 1)
    grouped: dict[int, list[str]] = {}
    for index, name in enumerate(names):
        band = min(4, 1 + index // size)
        grouped.setdefault(band, []).append(name)
    out: dict[str, tuple[int, int, int]] = {}
    for band, members in grouped.items():
        for position, name in enumerate(members):
            out[name] = (band, position, len(members))
    return out


def club_bands() -> dict[str, int]:
    """The pot band the seed mints: the shipped entry stages cut into four."""
    return {name: band for name, (band, _position, _count) in _club_slots().items()}


def band_floor(band: int) -> float:
    return BAND_RANGES.get(band, BAND_RANGES[4])[1]


def band_ceiling(band: int) -> float:
    return BAND_RANGES.get(band, BAND_RANGES[4])[0]


def _band_total(band: int, position: int, count: int, key: str) -> float:
    high = band_ceiling(band)
    low = band_floor(band)
    descent = float(position) / float(max(count - 1, 1))
    base = high - (high - low) * descent
    digest = hashlib.sha1(("club|" + key).encode("utf-8")).hexdigest()
    jitter = (int(digest[:6], 16) % 41 - 20) / 1000.0
    return round(max(base + jitter, 0.5), 3)


def club_priors() -> dict[str, dict[int, float]]:
    """Five prior seasons of club coefficient for every authored and reserve club.

    A club's five-season target steps down from the strongest entry stage to
    the weakest with deterministic per-club jitter, is capped at 0.90 x its
    association's five-season total, and splits evenly across five prior
    seasons. Reserve stubs take a fixed low total so the association floor lifts
    them where it applies.
    """
    five_year = association_five_year(association_priors())
    priors: dict[str, dict[int, float]] = {}
    for name, (band, position, count) in _club_slots().items():
        cap = five_year.get(_association_of(name), 60.0) * CLUB_CAP
        total = min(_band_total(band, position, count, name), cap)
        priors[name] = _prior_seasons(total)
    for iso, stubs in reserve().items():
        cap = five_year.get(iso, 60.0) * CLUB_CAP
        for label, _abbr, _city, _band in stubs:
            priors[label] = _prior_seasons(min(RESERVE_TOTAL, cap))
    return priors


def _prior_seasons(total: float) -> dict[int, float]:
    season = round(max(total / PRIOR_SEASONS, 0.05), 3)
    return {(-PRIOR_SEASONS + off): season for off in range(PRIOR_SEASONS)}


def verify_problems() -> list[str]:
    """Prove the seeded club priors descend by entry stage, cap at 0.90 and stay selective."""
    from uefa_seed_data import ENTRANTS

    problems: list[str] = []
    five_year = association_five_year(association_priors())
    bands = club_bands()
    priors = club_priors()
    totals = {name: round(sum(seasons.values()), 3) for name, seasons in priors.items()}
    for name, band in bands.items():
        iso = _association_of(name)
        cap = five_year.get(iso, 60.0) * CLUB_CAP
        low = band_floor(band)
        high = band_ceiling(band)
        if totals[name] > cap + 0.002:
            problems.append(f"{name} holds {totals[name]:.3f}, over 0.90 x {iso} ({cap:.3f})")
        if totals[name] < low - 0.05 and totals[name] < cap - 0.05:
            problems.append(f"{name} holds {totals[name]:.3f}, under band {band} ({low:.1f})")
        if totals[name] > high + 0.05:
            problems.append(f"{name} holds {totals[name]:.3f}, over band {band} ({high:.1f})")
    last_band = 0
    for name in _entrant_order():
        band = bands[name]
        if band < last_band:
            problems.append(f"the band order climbs at {name}")
            break
        last_band = band
    direct: list[str] = []
    for cid in ("UCL", "UEL"):
        for rid, entrants in ENTRANTS.get(cid, {}).items():
            if rid == "LP":
                direct.extend(name for _iso, name in entrants)
    seen: dict[float, str] = {}
    for name in direct:
        iso = _association_of(name)
        floor = five_year.get(iso, 0.0) * ASSOCIATION_FLOOR
        if totals[name] <= floor + 0.0005:
            problems.append(
                f"direct entrant {name} holds {totals[name]:.3f}, at or under the {floor:.3f} floor")
        if totals[name] in seen:
            problems.append(
                f"direct entrants {seen[totals[name]]} and {name} share {totals[name]:.3f}")
        seen[totals[name]] = name
    weak = [name for rounds in ENTRANTS.get("UECL", {}).values() for _iso, name in rounds]
    weak_below = sum(
        1 for name in weak
        if totals[name] < five_year.get(_association_of(name), 0.0) * ASSOCIATION_FLOOR)
    if weak_below in (0, len(weak)):
        problems.append("the UECL entrants do not sit selectively under the association floor")
    reserve_below = 0
    reserve_total = 0
    for iso, stubs in reserve().items():
        for label, _abbr, _city, _band in stubs:
            reserve_total += 1
            if totals[label] > RESERVE_TOTAL + 0.002:
                problems.append(
                    f"reserve {label} holds {totals[label]:.3f}, over {RESERVE_TOTAL:.1f}")
            if totals[label] > five_year.get(iso, 60.0) * CLUB_CAP + 0.002:
                problems.append(f"reserve {label} holds {totals[label]:.3f}, over 0.90 x {iso}")
            if totals[label] < five_year.get(iso, 0.0) * ASSOCIATION_FLOOR:
                reserve_below += 1
    if reserve_below in (0, reserve_total):
        problems.append("the reserve stubs do not sit selectively under the association floor")
    return problems


def _association_of(name: str) -> str:
    from uefa_seed_data import ENTRANTS, STUBS

    for rounds in ENTRANTS.values():
        for entrants in rounds.values():
            for iso, entrant in entrants:
                if entrant == name:
                    return iso
    for label, _abbr, _city, _band, iso in STUBS:
        if label == name:
            return iso
    return ""


def max_reachable_slots() -> int:
    best = 0
    for bundle in access().values():
        total = sum(len(slots) for rounds in bundle.values() for slots in rounds.values())
        best = max(best, total)
    return best


def reserve() -> dict[str, list[tuple[str, str, str, int]]]:
    """association -> authored reserve stubs up to the table's maximum reach."""
    from uefa_seed_data import ASSOCIATIONS

    by_iso = entrant_rounds()
    ceiling = max_reachable_slots()
    out: dict[str, list[tuple[str, str, str, int]]] = {}
    for rank in sorted(ASSOCIATIONS):
        iso, name = ASSOCIATIONS[rank]
        if iso in EXCLUDED or iso in CUP_ONLY:
            continue
        current = sum(count for rounds in by_iso.get(iso, {}).values()
                      for count in rounds.values())
        out[iso] = [_reserve_stub(iso, name, index) for index in range(max(ceiling - current, 0))]
    return out


def _reserve_stub(iso: str, name: str, index: int) -> tuple[str, str, str, int]:
    digest = hashlib.sha1(("%s|reserve|%d" % (iso, index)).encode("utf-8")).hexdigest()
    word = ["Athletic", "Sporting", "Union", "Rovers", "Town", "City", "County",
            "Wanderers", "Albion", "Rangers"][int(digest[:2], 16) % 10]
    stem = name.split(" ")[0]
    label = "%s %s %d" % (stem, word, index + 1)
    abbr = ("%sR%d" % (iso, index + 1))[:6]
    band = 60 + (int(digest[2:4], 16) % 12)
    return (label, abbr, label, band)


def access_rows() -> list[tuple[int, str, str, int, str, str]]:
    """Flat seed rows: (rank, competition, round, slot_index, kind, detail)."""
    rows: list[tuple[int, str, str, int, str, str]] = []
    for rank in sorted(access()):
        bundle = access()[rank]
        for cid in sorted(bundle):
            for rid in sorted(bundle[cid]):
                for index, slot in enumerate(bundle[cid][rid]):
                    kind, detail = slot
                    rows.append((rank, cid, rid, index, str(kind), str(detail)))
    return rows
