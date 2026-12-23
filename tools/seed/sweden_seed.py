"""Allsvenskan, Superettan and Svenska Cupen identities, sheet clubs and stubs.

The Swedish pair ships on the April-November calendar year (#2364). A row is
(display name, abbr, city, stadium, capacity), strongest first. Both tiers are
the 16-club fields the agreed 2026 season carries. Ids carry `SWE-`.

The EA FC 26 sheet carries 13 of the 16 Allsvenskan clubs and three Superettan
clubs; `SHEET_CLUBS` names each one's sheet club so its squad is read from the
sheet and every card maps in the ratings pass. Hammarby is printed as Hammarby
Fotboll. The remaining clubs ship synthesised squads. The sheet prints no
nationality, so every sheet player defaults to Sweden.

The 32 `SWE-*` stubs are Ettan clubs that open Svenska Cupen round one beside
all 32 league clubs.
"""

ASV = [
    ('Mjällby AIF', 'MA', 'Mjällby', 'Strandvallen', 6500),
    ('Hammarby IF', 'HI', 'Stockholm', 'Tele2 Arena', 30000),
    ('GAIS', 'GAI', 'Gothenburg', 'Gamla Ullevi', 18000),
    ('IFK Göteborg', 'IG', 'Gothenburg', 'Gamla Ullevi', 18000),
    ('Malmö FF', 'MFF', 'Malmö', 'Eleda Stadion', 22500),
    ('IF Elfsborg', 'ELF', 'Borås', 'Borås Arena', 16000),
    ('Djurgårdens IF', 'DJU', 'Stockholm', 'Tele2 Arena', 30000),
    ('AIK', 'AIK', 'Solna', 'Strawberry Arena', 50000),
    ('BK Häcken', 'BKH', 'Gothenburg', 'Bravida Arena', 6500),
    ('IK Sirius', 'SIR', 'Uppsala', 'Studenternas IP', 10000),
    ('Halmstads BK', 'HBK', 'Halmstad', 'Örjans Vall', 7500),
    ('Degerfors IF', 'DEG', 'Degerfors', 'Stora Valla', 6000),
    ('IF Brommapojkarna', 'BP', 'Stockholm', 'Grimsta IP', 5000),
    ('Kalmar FF', 'KFF', 'Kalmar', 'Guldfågeln Arena', 12150),
    ('Örgryte IS', 'OIS', 'Gothenburg', 'Gamla Ullevi', 18000),
    ('Västerås SK', 'VSK', 'Västerås', 'Hitachi Energy Arena', 7000),
]

SUP = [
    ('Helsingborgs IF', 'HIF', 'Helsingborg', 'Olympia', 16500),
    ('IFK Norrköping', 'NKP', 'Norrköping', 'Platinumcars Arena', 16000),
    ('Östers IF', 'OST', 'Växjö', 'Visma Arena', 12000),
    ('Örebro SK', 'OSK', 'Örebro', 'Behrn Arena', 12000),
    ('GIF Sundsvall', 'GIF', 'Sundsvall', 'NP3 Arena', 10000),
    ('Landskrona BoIS', 'LAN', 'Landskrona', 'Landskrona IP', 10000),
    ('Östersunds FK', 'OFK', 'Östersund', 'Jämtkraft Arena', 8400),
    ('Varbergs BoIS', 'VB', 'Varberg', 'Påskbergsvallen', 4000),
    ('IFK Värnamo', 'IFV', 'Värnamo', 'Finnvedsvallen', 5000),
    ('IK Brage', 'IKB', 'Borlänge', 'Domnarvsvallen', 6500),
    ('Falkenbergs FF', 'FFF', 'Falkenberg', 'Falcon Alkoholfri Arena', 5565),
    ('Ljungskile SK', 'LJU', 'Ljungskile', 'Skarsvallen', 5000),
    ('IK Oddevold', 'ODV', 'Uddevalla', 'Rimnersvallen', 4200),
    ('Nordic United FC', 'NUF', 'Södertälje', 'Södertälje Fotbollsarena', 6000),
    ('Norrby IF', 'NBY', 'Borås', 'Norrbyvallen', 4000),
    ('Sandvikens IF', 'SND', 'Sandviken', 'Jernvallen', 7000),
]

## Seed display name -> the club name the EA FC 26 sheet prints.
SHEET_CLUBS = {
    'AIK': 'AIK',
    'BK Häcken': 'BK Häcken',
    'Degerfors IF': 'Degerfors IF',
    'Djurgårdens IF': 'Djurgårdens IF',
    'GAIS': 'GAIS',
    'Halmstads BK': 'Halmstads BK',
    'Hammarby IF': 'Hammarby Fotboll',
    'IF Brommapojkarna': 'IF Brommapojkarna',
    'IF Elfsborg': 'IF Elfsborg',
    'IFK Göteborg': 'IFK Göteborg',
    'IK Sirius': 'IK Sirius',
    'Malmö FF': 'Malmö FF',
    'Mjällby AIF': 'Mjällby AIF',
    'IFK Norrköping': 'IFK Norrköping',
    'IFK Värnamo': 'IFK Värnamo',
    'Östers IF': 'Östers IF',
}

## The 32 Ettan stubs: (name, abbr, city, tier, region, band). Every stub opens
## Svenska Cupen in round one beside the 32 league clubs.
SWEDISH_STUBS = [
    ('IFK Stocksund', 'STK', 'Stocksund', 3, 'north', 60),
    ('FC Stockholm Internazionale', 'FCI', 'Stockholm', 3, 'north', 59),
    ('Vasalunds IF', 'VAS', 'Solna', 3, 'north', 59),
    ('Enskede IK', 'ENK', 'Stockholm', 3, 'north', 58),
    ('FC Arlanda', 'FCA', 'Märsta', 3, 'north', 58),
    ('Umeå FC', 'UFC', 'Umeå', 3, 'north', 57),
    ('Bodens BK', 'BOD', 'Boden', 3, 'north', 57),
    ('Piteå IF', 'PIT', 'Piteå', 3, 'north', 56),
    ('IFK Luleå', 'LUL', 'Luleå', 3, 'north', 56),
    ('Friska Viljor FC', 'FVI', 'Örnsköldsvik', 3, 'north', 55),
    ('Kungsängens IF', 'KUN', 'Kungsängen', 3, 'north', 55),
    ('IK Frej Täby', 'FRJ', 'Täby', 3, 'north', 55),
    ('IFK Haninge', 'HAN', 'Haninge', 3, 'north', 54),
    ('Sollentuna FK', 'SOL', 'Sollentuna', 3, 'north', 54),
    ('Täby FK', 'TAB', 'Täby', 3, 'north', 53),
    ('Segeltorps IF', 'SEG', 'Segeltorp', 3, 'north', 52),
    ('Hässleholms IF', 'HAS', 'Hässleholm', 3, 'south', 60),
    ('Ängelholms FF', 'ANG', 'Ängelholm', 3, 'south', 59),
    ('Torns IF', 'TOR', 'Stångby', 3, 'south', 59),
    ('Ariana FC', 'ARI', 'Malmö', 3, 'south', 58),
    ('IFK Malmö', 'IKM', 'Malmö', 3, 'south', 58),
    ('Eskilsminne IF', 'ESK', 'Helsingborg', 3, 'south', 57),
    ('Hittarps IK', 'HIT', 'Helsingborg', 3, 'south', 57),
    ('Oskarshamns AIK', 'OAI', 'Oskarshamn', 3, 'south', 56),
    ('Åtvidabergs FF', 'ATV', 'Åtvidaberg', 3, 'south', 56),
    ('Tvååkers IF', 'TVA', 'Tvååker', 3, 'south', 55),
    ('Onsala BK', 'ONS', 'Onsala', 3, 'south', 55),
    ('Lindome GIF', 'LIN', 'Lindome', 3, 'south', 55),
    ('Laholms FK', 'LAH', 'Laholm', 3, 'south', 54),
    ('IFK Berga', 'BER', 'Kalmar', 3, 'south', 54),
    ('Nosaby IF', 'NOS', 'Kristianstad', 3, 'south', 53),
    ('IFK Karlskrona', 'KAR', 'Karlskrona', 3, 'south', 52),
]


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Swedish field, fixture counts and Svenska Cupen pool."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
             for cid in ("ASV", "SUP")}
    if not clubs["ASV"]:
        return problems
    for cid, size, fixtures in (("ASV", 16, 240), ("SUP", 16, 240)):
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
             if str(c.get("id")) in ("ASV", "SUP")}
    for cid in ("ASV", "SUP"):
        row = rules.get(cid, {})
        if int(row.get("clubs", 0)) != 16 or int(row.get("matchdays", 0)) != 30:
            problems.append(f"{cid}: rules are not sixteen clubs over 30 matchdays")
        if not bool(row.get("h2h_tiebreak", False)) \
                or not bool(row.get("gd_gf_before_h2h", False)):
            problems.append(f"{cid}: rules are not points, GD, GF, head-to-head")
    if int(rules.get("ASV", {}).get("relegation_places", 0)) != 2 \
            or int(rules.get("ASV", {}).get("relegation_playoff_places", 0)) != 1:
        problems.append("ASV: rules are not two relegated and 14th in the play-off")
    if int(rules.get("SUP", {}).get("promotion_places", 0)) != 2 \
            or int(rules.get("SUP", {}).get("floor_places", 0)) != 2:
        problems.append("SUP: rules are not two promoted with a closed floor of two")
    country = {str(c["id"]): c for c in snapshot["clubs"]}
    field: list[str] = []
    roles: dict[str, int] = {}
    for row in snapshot.get("members", []):
        if row.get("competition_id") != "SVC":
            continue
        field.append(str(row["member_id"]))
        roles[str(row.get("role", ""))] = roles.get(str(row.get("role", "")), 0) + 1
    if len(field) != 64 or len(set(field)) != 64:
        problems.append(f"SVC: {len(field)} entrants ({len(set(field))} distinct), expected 64")
    if roles != {"R1": 64}:
        problems.append(f"SVC: entry rounds {roles} are not R1 64")
    problems.extend(f"SVC: {cid} is not a Swedish club" for cid in field
                    if str(country.get(cid, {}).get("country", "")) not in ("Sweden", "SWE"))
    for comp in snapshot.get("competitions", []):
        if comp.get("country") == "Sweden" and str(comp.get("id")) not in ("ASV", "SUP", "SVC"):
            problems.append(f"Sweden ships an unexpected competition {comp.get('id')}")
    return problems
