"""Swiss Super League, Challenge League and Swiss Cup identities and stubs.

DR-20261225-21 (#2555). The Swiss pair ships on the European calendar: the
12-club Super League (SSL) is a 33-matchday triple round robin before the MD 33
6/6 split (198 pre-split fixtures in the seed), and the 10-club Challenge League
(SCL) is a 36-matchday quadruple round robin (180 fixtures). A row is
(display name, abbr, city, stadium, capacity), strongest first. Ids carry
`SUI-`; FC Vaduz carries association `LIE` through `COUNTRY_BY_CLUB`.

The EA FC 26 sheet carries all 12 Super League clubs; `SHEET_CLUBS` names each
one's sheet club so its squad is read from the sheet and every card maps in the
ratings pass. The ten Challenge League clubs ship synthesised squads. The sheet
prints no nationality, so a sheet player defaults to Switzerland unless
`FOREIGN` names him by `long_name`.

The 43 `SUI-*` stubs are lower-tier Swiss Cup entrants. The Swiss Cup always
fields 64 clubs: every non-LIE SSL and SCL club plus these 43 stubs, with FC
Vaduz excluded.
"""

SSL = [
    ('BSC Young Boys', 'YB', 'Bern', 'Stadion Wankdorf', 31789),
    ('FC Basel 1893', 'BAS', 'Basel', 'St. Jakob-Park', 38512),
    ('FC Lugano', 'LUG', 'Lugano', 'Stadio Cornaredo', 6390),
    ('FC Lausanne-Sport', 'LS', 'Lausanne', 'Stade de la Tuilière', 12544),
    ('FC Luzern', 'LUZ', 'Luzern', 'Swissporarena', 16800),
    ('FC Sion', 'SIO', 'Sion', 'Stade de Tourbillon', 14850),
    ('FC St. Gallen 1879', 'SG', 'St. Gallen', 'Kybunpark', 19456),
    ('FC Thun', 'THU', 'Thun', 'Stockhorn Arena', 10000),
    ('FC Zürich', 'ZUR', 'Zürich', 'Letzigrund', 26104),
    ('Grasshopper Club Zürich', 'GCZ', 'Zürich', 'Letzigrund', 26104),
    ('Servette FC', 'SFC', 'Geneva', 'Stade de Genève', 30084),
    ('FC Winterthur', 'WIN', 'Winterthur', 'Schützenwiese', 8550),
]

SCL = [
    ('FC Aarau', 'AAR', 'Aarau', 'Stadion Brügglifeld', 9249),
    ('FC Vaduz', 'VAD', 'Vaduz', 'Rheinpark Stadion', 6158),
    ('FC Wil 1900', 'WIL', 'Wil', 'Lidl Arena', 6100),
    ('FC Schaffhausen', 'SHA', 'Schaffhausen', 'Berformance Arena', 8197),
    ('AC Bellinzona', 'BEL', 'Bellinzona', 'Stadio Comunale', 5000),
    ('Neuchâtel Xamax FCS', 'XAM', 'Neuchâtel', 'Stade de la Maladière', 12850),
    ('FC Stade Nyonnais', 'NYO', 'Nyon', 'Stade de Colovray', 7200),
    ('Yverdon Sport FC', 'YVS', 'Yverdon-les-Bains', 'Stade Municipal', 4300),
    ('Étoile Carouge FC', 'ECA', 'Carouge', 'Stade de la Fontenette', 4000),
    ('FC Rapperswil-Jona', 'RAP', 'Rapperswil-Jona', 'Stadion Grünfeld', 2500),
]

## Seed display name -> the club name the EA FC 26 sheet prints.
SHEET_CLUBS = {
    'BSC Young Boys': 'BSC Young Boys',
    'FC Basel 1893': 'FC Basel 1893',
    'FC Lausanne-Sport': 'FC Lausanne-Sport',
    'FC Lugano': 'FC Lugano',
    'FC Luzern': 'FC Luzern',
    'FC Sion': 'FC Sion',
    'FC St. Gallen 1879': 'FC St.Gallen 1879',
    'FC Thun': 'FC Thun',
    'FC Winterthur': 'FC Winterthur',
    'FC Zürich': 'FC Zürich',
    'Grasshopper Club Zürich': 'Grasshopper Club Zürich',
    'Servette FC': 'Servette FC',
}

## Sheet `long_name` -> nationality for the foreign players at those clubs.
## The sheet prints no nationality column; unlisted players default to Swiss.
FOREIGN = {}

## The 43 lower-tier Swiss Cup stubs: (name, abbr, city, tier, region, band).
SWISS_STUBS = [
    ('FC Baden', 'BAD', 'Baden', 3, 'north', 59),
    ('FC Breitenrain', 'BRE', 'Bern', 3, 'north', 58),
    ('FC Bulle', 'BUL', 'Bulle', 3, 'south', 58),
    ('SC Cham', 'CHA', 'Cham', 3, 'north', 57),
    ('FC Grand-Saconnex', 'GSC', 'Grand-Saconnex', 3, 'south', 57),
    ('SC Kriens', 'KRI', 'Kriens', 3, 'north', 57),
    ('FC Meyrin', 'MEY', 'Meyrin', 3, 'south', 56),
    ('FC Paradiso', 'PAR', 'Paradiso', 3, 'south', 56),
    ('FC Tuggen', 'TUG', 'Tuggen', 3, 'north', 56),
    ('FC Vevey-Sports', 'VEV', 'Vevey', 3, 'south', 56),
    ('FC Wohlen', 'WOH', 'Wohlen', 3, 'north', 56),
    ('FC Biel-Bienne', 'BIE', 'Biel/Bienne', 3, 'north', 56),
    ('FC Bavois', 'BAV', 'Bavois', 3, 'south', 55),
    ('FC Brühl St. Gallen', 'BRU', 'St. Gallen', 3, 'north', 55),
    ('FC Kreuzlingen', 'KRE', 'Kreuzlingen', 3, 'north', 55),
    ('FC Lancy', 'LAN', 'Lancy', 3, 'south', 55),
    ('CS Chênois', 'CHE', 'Thônex', 3, 'south', 55),
    ('FC La Chaux-de-Fonds', 'CFD', 'La Chaux-de-Fonds', 3, 'south', 55),
    ('FC Monthey', 'MON', 'Monthey', 3, 'south', 54),
    ('FC Echallens', 'ECH', 'Echallens', 3, 'south', 54),
    ('FC Solothurn', 'SOL', 'Solothurn', 3, 'north', 54),
    ('FC Münsingen', 'MUN', 'Münsingen', 3, 'north', 54),
    ('FC Langenthal', 'LGT', 'Langenthal', 3, 'north', 54),
    ('FC Black Stars Basel', 'BSB', 'Basel', 3, 'north', 54),
    ('FC Dietikon', 'DIE', 'Dietikon', 3, 'north', 53),
    ('FC Thalwil', 'THA', 'Thalwil', 3, 'north', 53),
    ('FC Wädenswil', 'WAD', 'Wädenswil', 3, 'north', 53),
    ('FC Linth 04', 'LIN', 'Näfels', 3, 'north', 53),
    ('FC Uzwil', 'UZW', 'Uzwil', 3, 'north', 53),
    ('FC Gossau', 'GOS', 'Gossau', 3, 'north', 53),
    ('FC Amriswil', 'AMR', 'Amriswil', 3, 'north', 52),
    ('FC Freienbach', 'FRE', 'Freienbach', 3, 'north', 52),
    ('FC Schötz', 'SCH', 'Schötz', 3, 'north', 52),
    ('FC Sursee', 'SUR', 'Sursee', 3, 'north', 52),
    ('FC Emmenbrücke', 'EMM', 'Emmenbrücke', 3, 'north', 52),
    ('FC Wettingen', 'WET', 'Wettingen', 3, 'north', 52),
    ('FC Wangen bei Olten', 'WAN', 'Olten', 3, 'north', 52),
    ('FC Concordia Basel', 'CON', 'Basel', 3, 'north', 52),
    ('FC La Sarraz-Eclépens', 'LSE', 'La Sarraz', 3, 'south', 51),
    ('FC Portalban/Gletterens', 'POR', 'Portalban', 3, 'south', 51),
    ('FC Martigny-Sports', 'MAR', 'Martigny', 3, 'south', 51),
    ('FC Coffrane', 'COF', 'Coffrane', 3, 'south', 51),
    ('FC Châtel-St-Denis', 'CSD', 'Châtel-St-Denis', 3, 'south', 51),
]


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Swiss field, split rules, Vaduz and Swiss Cup pool."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
             for cid in ("SSL", "SCL")}
    if not clubs["SSL"]:
        return problems
    for cid, size, fixtures, appearances in (("SSL", 12, 198, 33), ("SCL", 10, 180, 36)):
        if len(clubs[cid]) != size:
            problems.append(f"{cid}: {len(clubs[cid])} clubs, expected {size}")
        ids = {str(c["id"]) for c in clubs[cid]}
        rows = [fx for fx in snapshot.get("fixtures", []) if fx.get("competition_id") == cid]
        if len(rows) != fixtures:
            problems.append(f"{cid}: {len(rows)} fixtures, expected {fixtures}")
        played = {club_id: 0 for club_id in ids}
        for fx in rows:
            played[str(fx["home"])] = played.get(str(fx["home"]), 0) + 1
            played[str(fx["away"])] = played.get(str(fx["away"]), 0) + 1
        problems.extend(f"{cid}: {club_id} plays {n}, not {appearances}"
                        for club_id, n in played.items() if n != appearances)
        for club in clubs[cid]:
            players = club.get("players", [])
            keepers = sum(1 for p in players if p.get("role") == "GK")
            if len(players) < 18 or keepers < 2:
                problems.append(f"{cid}: {club['id']} ships {len(players)} players, "
                                f"{keepers} keepers")
    rules = {str(c["id"]): c.get("rules", {}) for c in snapshot["competitions"]
             if str(c.get("id")) in ("SSL", "SCL")}
    ssl = rules.get("SSL", {})
    scl = rules.get("SCL", {})
    if int(ssl.get("clubs", 0)) != 12 or int(ssl.get("matchdays", 0)) != 38:
        problems.append("SSL: rules are not twelve clubs over 38 matchdays")
    if int(ssl.get("split_after", 0)) != 33 or int(ssl.get("split_size", 0)) != 6:
        problems.append("SSL: rules are not the MD 33 6/6 split")
    if int(ssl.get("relegation_places", 0)) != 1 \
            or int(ssl.get("relegation_playoff_places", 0)) != 1:
        problems.append("SSL: rules are not one relegated and 11th in the Barrage")
    if int(ssl.get("ucl_places", 0)) != 1 or int(ssl.get("uecl_places", 0)) != 2:
        problems.append("SSL: rules are not UCL 1 and UECL 2")
    if int(scl.get("clubs", 0)) != 10 or int(scl.get("matchdays", 0)) != 36:
        problems.append("SCL: rules are not ten clubs over 36 matchdays")
    if int(scl.get("promotion_places", 0)) != 1 \
            or int(scl.get("promotion_playoff_places", 0)) != 1 \
            or int(scl.get("floor_places", 0)) != 1:
        problems.append("SCL: rules are not one promoted, 2nd in the Barrage, floor one")
    if str(scl.get("playoff_format", "")) != "swiss_barrage":
        problems.append("SCL: rules lost the swiss_barrage format")
    tiebreak = ["points", "gd", "gf", "h2h_points", "h2h_gd", "h2h_gf",
                "h2h_away_games", "name"]
    for cid in ("SSL", "SCL"):
        row = rules.get(cid, {})
        if row.get("tiebreak_order") != tiebreak:
            problems.append(f"{cid}: the SFL tiebreak chain moved")
        if bool(row.get("h2h_both_legs", True)):
            problems.append(f"{cid}: head-to-head is gated to both legs")
    by_id = {str(c["id"]): c for c in snapshot["clubs"]}
    vaduz = [c for c in clubs["SCL"] if str(c.get("abbr", "")) == "VAD"]
    if len(vaduz) != 1:
        problems.append("SCL: FC Vaduz ships no single club record")
    else:
        country = str(vaduz[0].get("country", ""))
        if country not in ("LIE", "Liechtenstein"):
            problems.append("SCL: FC Vaduz carries a non-LIE association")
    for name in ("FC Thun", "FC St. Gallen 1879", "FC Lugano", "FC Sion", "FC Vaduz"):
        real = [c for c in snapshot["clubs"]
                if str(c.get("name", "")) == name and int(c.get("stub", 0)) == 0]
        if len(real) != 1:
            problems.append(f"{name}: ships {len(real)} real club records, expected 1")
    for name in ("Thun", "St. Gallen", "Lugano", "Sion", "Vaduz"):
        if any(str(c.get("name", "")) == name and int(c.get("stub", 0)) == 1
               for c in snapshot["clubs"]):
            problems.append(f"{name}: a stale UEFA stub remains")
    field: list[str] = []
    roles: dict[str, int] = {}
    for row in snapshot.get("members", []):
        if row.get("competition_id") != "SC":
            continue
        field.append(str(row["member_id"]))
        roles[str(row.get("role", ""))] = roles.get(str(row.get("role", "")), 0) + 1
    if len(field) != 64 or len(set(field)) != 64:
        problems.append(f"SC: {len(field)} entrants ({len(set(field))} distinct), expected 64")
    if roles != {"R1": 64}:
        problems.append(f"SC: entry rounds {roles} are not R1 64")
    tiers: dict[str, int] = {}
    for club_id in field:
        club = by_id.get(club_id, {})
        tier = str(club.get("competition_id", ""))
        tiers[tier] = tiers.get(tier, 0) + 1
        if tier not in ("SSL", "SCL", "SC"):
            problems.append(f"SC: {club_id} is not a Swiss club or stub")
        if str(club.get("country", "")) in ("LIE", "Liechtenstein"):
            problems.append(f"SC: {club_id} is a Liechtenstein club")
    if tiers != {"SSL": 12, "SCL": 9, "SC": 43}:
        problems.append(f"SC: entry tiers {tiers} are not 12 SSL, 9 SCL and 43 stubs")
    for comp in snapshot.get("competitions", []):
        if comp.get("country") == "Switzerland" \
                and str(comp.get("id")) not in ("SSL", "SCL", "SC"):
            problems.append(f"Switzerland ships an unexpected competition {comp.get('id')}")
    return problems
