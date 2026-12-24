"""SPFL League One, League Two and Scottish lower-tier cup stubs.

The Scottish Premiership (`SPL`) and Championship (`SCH`) ship real clubs from
ESPN (`sco.1` / `sco.2`). ESPN publishes no usable 2026/27 `sco.3` or `sco.4`
field for this window, so League One (`SL1`) and League Two (`SL2`) ship the
curated identities below with synthesised squads, like the Belgian, Portuguese
and Spanish lower tiers. Both tiers play the 36-matchday quadruple round
robin. Ids carry `SCO-`.

A row is (display name, abbr, city, stadium, capacity), strongest first. The
ten `SCOTTISH_STUBS` are the Highland / Lowland tier-5 clubs that complete
Scottish Cup round one; every tier-3 and tier-4 club graduated into its own
league so no club is duplicated across the cup stub pool and the pyramid.
"""

SL1 = [
    ('Cove Rangers', 'COV', 'Aberdeen', 'Balmoral Stadium', 3000),
    ('Alloa Athletic', 'ALL', 'Alloa', 'Indodrill Stadium', 3100),
    ('Annan Athletic', 'ANN', 'Annan', 'Galabank', 2500),
    ('Queen of the South', 'QOS', 'Dumfries', 'Palmerston Park', 8690),
    ('Dumbarton', 'DUM', 'Dumbarton', 'Dumbarton Football Stadium', 2020),
    ('East Fife', 'EFI', 'Methil', 'New Bayview', 1980),
    ('Kelty Hearts', 'KEL', 'Kelty', 'New Central Park', 2300),
    ('Montrose', 'MON', 'Montrose', 'Links Park', 4936),
    ('Edinburgh City', 'EDI', 'Edinburgh', 'Meadowbank Stadium', 1500),
    ('Hamilton Academical', 'HAM', 'Hamilton', 'New Douglas Park', 6018),
]

SL2 = [
    ('Bonnyrigg Rose', 'BON', 'Bonnyrigg', 'New Dundas Park', 2200),
    ('Clyde', 'CLY', 'Cumbernauld', 'Broadwood Stadium', 8086),
    ('East Kilbride', 'EKB', 'East Kilbride', 'K-Park', 1000),
    ('Peterhead', 'PET', 'Peterhead', 'Balmoor Stadium', 3150),
    ('Brechin City', 'BRE', 'Brechin', 'Glebe Park', 4155),
    ('Elgin City', 'ELG', 'Elgin', 'Borough Briggs', 4520),
    ('Forfar Athletic', 'FOR', 'Forfar', 'Station Park', 6777),
    ('Stirling Albion', 'STI', 'Stirling', 'Forthbank Stadium', 3808),
    ('The Spartans', 'SPA', 'Edinburgh', 'Ainslie Park', 3000),
    ('Stranraer', 'STR', 'Stranraer', 'Stair Park', 4178),
]

## The ten Highland / Lowland tier-5 stubs: (name, abbr, city, tier, region,
## band). Only these clubs remain in the Scottish Cup stub pool.
SCOTTISH_STUBS = [
    ('Brora Rangers', 'BRO', 'Brora', 5, 'north', 52),
    ('Buckie Thistle', 'BUC', 'Buckie', 5, 'north', 51),
    ('Formartine United', 'FRM', 'Ellon', 5, 'north', 52),
    ('Fraserburgh', 'FRA', 'Fraserburgh', 5, 'north', 51),
    ('Huntly', 'HUN', 'Huntly', 5, 'north', 50),
    ("Bo'ness United", 'BNU', "Bo'ness", 5, 'south', 51),
    ('Civil Service Strollers', 'CSS', 'Edinburgh', 5, 'south', 50),
    ('East Stirlingshire', 'ESF', 'Falkirk', 5, 'south', 51),
    ('Tranent Juniors', 'TRA', 'Tranent', 5, 'south', 50),
    ('University of Stirling', 'UOS', 'Stirling', 5, 'south', 50),
]


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Scottish lower tiers, cup pools and unique ids."""
    problems: list[str] = []
    clubs: dict[str, list[dict]] = {
        cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
        for cid in ("SPL", "SCH", "SL1", "SL2")
    }
    if not clubs["SL1"] and not clubs["SL2"]:
        return problems
    for cid, size, fixtures in (("SL1", 10, 180), ("SL2", 10, 180)):
        if len(clubs[cid]) != size:
            problems.append(f"{cid}: {len(clubs[cid])} clubs, expected {size}")
        ids = {str(c["id"]) for c in clubs[cid]}
        rows = [fx for fx in snapshot.get("fixtures", []) if fx.get("competition_id") == cid]
        if len(rows) != fixtures:
            problems.append(f"{cid}: {len(rows)} fixtures, expected {fixtures}")
        homes = {club_id: 0 for club_id in ids}
        for fx in rows:
            homes[str(fx["home"])] = homes.get(str(fx["home"]), 0) + 1
        half = fixtures // size
        problems.extend(f"{cid}: {club_id} hosts {n}, not {half}"
                        for club_id, n in homes.items() if n != half)
        for club in clubs[cid]:
            players = club.get("players", [])
            keepers = sum(1 for p in players if p.get("role") == "GK")
            if len(players) < 18 or keepers < 2:
                problems.append(f"{cid}: {club['id']} ships {len(players)} players, "
                                f"{keepers} keepers")
    rules = {str(c["id"]): c.get("rules", {}) for c in snapshot["competitions"]
             if str(c.get("id")) in ("SCH", "SL1", "SL2")}
    for cid in ("SL1", "SL2"):
        row = rules.get(cid, {})
        if int(row.get("clubs", 0)) != 10 or int(row.get("matchdays", 0)) != 36:
            problems.append(f"{cid}: rules are not ten clubs over 36 matchdays")
        if int(row.get("promotion_places", 0)) != 1 \
                or int(row.get("promotion_playoff_places", 0)) != 3:
            problems.append(
                f"{cid}: rules are not one automatic promotion and three play-off places")
        if str(row.get("playoff_format", "")) != "scottish_lower_playoff":
            problems.append(f"{cid}: rules lost the scottish_lower_playoff format")
    if int(rules.get("SCH", {}).get("relegation_places", 0)) != 1 \
            or int(rules.get("SCH", {}).get("relegation_playoff_places", 0)) != 1 \
            or int(rules.get("SCH", {}).get("floor_places", 0)) != 0:
        problems.append("SCH: rules are not one direct drop plus one play-off place")
    if int(rules.get("SL1", {}).get("relegation_places", 0)) != 1 \
            or int(rules.get("SL1", {}).get("relegation_playoff_places", 0)) != 1 \
            or int(rules.get("SL1", {}).get("floor_places", 0)) != 0:
        problems.append("SL1: rules are not one direct drop plus one play-off place")
    if int(rules.get("SL2", {}).get("floor_places", 0)) != 1 \
            or int(rules.get("SL2", {}).get("relegation_places", 0)) != 0:
        problems.append("SL2: rules are not a closed floor of one")
    if all(clubs[cid] for cid in ("SCH", "SL1", "SL2")):
        means = {}
        for cid in ("SCH", "SL1", "SL2"):
            ratings = [float(p.get("ovr", 0)) for club in clubs[cid]
                       for p in club.get("players", [])]
            means[cid] = sum(ratings) / len(ratings) if ratings else 0.0
        if not (means["SL1"] < means["SCH"] and means["SL2"] < means["SL1"]):
            problems.append("Scottish lower-tier ratings are not scaled below the Championship")
    by_id = {str(c["id"]): c for c in snapshot["clubs"]}
    stubs = [c for c in snapshot["clubs"]
             if c.get("competition_id") == "SCUP" and int(c.get("stub", 0)) == 1]
    if len(stubs) != 10 or any(int(c.get("tier", 0)) != 5 for c in stubs):
        problems.append(f"SCUP: {len(stubs)} stubs, expected the 10 tier-5 clubs")
    members: dict[str, list[str]] = {}
    for row in snapshot.get("members", []):
        cid = str(row.get("competition_id", ""))
        if cid in ("SCUP", "SLC"):
            members.setdefault(cid, []).append(str(row.get("member_id", "")))
    for cid, total in (("SCUP", 52), ("SLC", 27)):
        field = members.get(cid, [])
        if len(field) != total or len(set(field)) != total:
            problems.append(f"{cid}: {len(field)} entrants ({len(set(field))} distinct), "
                            f"expected {total}")
    for row in snapshot.get("members", []):
        if str(row.get("competition_id", "")) != "SCUP":
            continue
        role = str(row.get("role", ""))
        if role not in ("R1", "R32"):
            problems.append(f"SCUP: unexpected entry round {role}")
            continue
        club = by_id.get(str(row.get("member_id", "")), {})
        comp = str(club.get("competition_id", ""))
        name = str(club.get("name", club.get("id", "unknown")))
        if role == "R32" and comp != "SPL":
            problems.append(f"SCUP R32: {name} is not a Premiership club")
        if role == "R1" and comp not in ("SCH", "SL1", "SL2", "SCUP"):
            problems.append(f"SCUP R1: {name} is not an eligible tier club")
    slc_r1 = [by_id.get(str(r.get("member_id", "")), {})
              for r in snapshot.get("members", [])
              if str(r.get("competition_id", "")) == "SLC"
              and str(r.get("role", "")) == "R1"]
    sl1_in_slc = [c for c in slc_r1 if str(c.get("competition_id", "")) == "SL1"]
    if len(sl1_in_slc) != 5:
        problems.append(f"SLC R1: {len(sl1_in_slc)} League One clubs, expected 5")
    if any(int(c.get("stub", 0)) == 1 for c in slc_r1):
        problems.append("SLC R1: a cup stub entered the League Cup")
    seen: dict[str, str] = {}
    for club in snapshot["clubs"]:
        cid = str(club.get("competition_id", ""))
        if cid not in ("SPL", "SCH", "SL1", "SL2"):
            continue
        key = str(club["id"])
        if key in seen:
            problems.append(f"{key}: duplicated across {seen[key]} and {cid}")
        seen[key] = cid
    for comp in snapshot.get("competitions", []):
        if comp.get("country") == "Scotland" and str(comp.get("id")) not in (
                "SPL", "SCH", "SL1", "SL2", "SCUP", "SLC", "SCO"):
            problems.append(f"Scotland ships an unexpected competition {comp.get('id')}")
    return problems
