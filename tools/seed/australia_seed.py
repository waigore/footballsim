"""A-League Men identities and Australia Cup stubs for the seed.

A-League Men (`ALM`) prefers ESPN `aus.1` (the 2026/27 squads, table and its
156-match fixture list from 16 October 2026) and falls back to these curated
rows. A row is (display name, abbr, city, stadium, capacity). The league is the
closed 12-club field of DR-20261222-03 (#2257): ten Australian clubs plus New
Zealand's Wellington Phoenix and Auckland FC, whose ids carry `NZL-` through
`COUNTRY_BY_CLUB`. Western United's participation was terminated on 10 August
2026, so it is never seeded even though the ratings sheet still carries it.
Names match `data/fc_sheet.csv` through `CLUB_ALIASES` for the ratings pass.
"""

ALM = [
    ('Auckland FC', 'AKL', 'Auckland', 'Go Media Stadium', 25000),
    ('Melbourne City', 'MCY', 'Melbourne', 'AAMI Park', 30050),
    ('Western Sydney Wanderers', 'WSW', 'Parramatta', 'CommBank Stadium', 30000),
    ('Sydney FC', 'SYD', 'Sydney', 'Allianz Stadium', 42500),
    ('Melbourne Victory', 'MVC', 'Melbourne', 'AAMI Park', 30050),
    ('Adelaide United', 'ADL', 'Adelaide', 'Coopers Stadium', 16500),
    ('Macarthur FC', 'MAC', 'Campbelltown', 'Campbelltown Sports Stadium', 17500),
    ('Wellington Phoenix', 'WEL', 'Wellington', 'Sky Stadium', 34500),
    ('Brisbane Roar', 'BRI', 'Brisbane', 'Suncorp Stadium', 52500),
    ('Central Coast Mariners', 'CCM', 'Gosford', 'Industree Group Stadium', 20059),
    ('Newcastle Jets', 'NEW', 'Newcastle', 'McDonald Jones Stadium', 33000),
    ('Perth Glory', 'PER', 'Perth', 'HBF Park', 20500),
]

## The two New Zealand clubs: eligible for the Premiers, the Finals Series and
## the Champions, never for the Australia Cup or an AFC place.
NEW_ZEALAND = ('Wellington Phoenix', 'Auckland FC')

## ESPN `aus.1` display name -> the seed's display name, where the two disagree.
ESPN_ALIASES = {
    'Adelaide United FC': 'Adelaide United',
    'Brisbane Roar FC': 'Brisbane Roar',
    'Central Coast Mariners FC': 'Central Coast Mariners',
    'Melbourne City FC': 'Melbourne City',
    'Perth Glory FC': 'Perth Glory',
    'Western Sydney Wanderers FC': 'Western Sydney Wanderers',
}

## The 22 member-federation clubs of the 2026 Australia Cup Round of 32: South
## Melbourne (the 2025 Australian Championship winner) first, then the 21 state
## qualifiers. The seed ships no playable second tier, so each is an identity and
## a rating band only: (name, abbr, city, tier, region, band). Every stub sits on
## tier 2 so the lower-league hosting rule always sends an A-League club away.
AUSTRALIAN_STUBS = [
    ('South Melbourne', 'SMH', 'Melbourne', 2, 'south', 62),
    ('Heidelberg United', 'HEI', 'Melbourne', 2, 'south', 61),
    ('Preston Lions', 'PRE', 'Melbourne', 2, 'south', 60),
    ('Brunswick Juventus', 'BRJ', 'Melbourne', 2, 'south', 59),
    ('North Sunshine Eagles', 'NSE', 'Melbourne', 2, 'south', 58),
    ('APIA Leichhardt', 'API', 'Sydney', 2, 'north', 61),
    ('Sydney Olympic', 'SOL', 'Sydney', 2, 'north', 61),
    ('Sydney United 58', 'SU5', 'Sydney', 2, 'north', 61),
    ('SD Raiders', 'SDR', 'Sydney', 2, 'north', 58),
    ('Tigers FC', 'TIG', 'Canberra', 2, 'south', 58),
    ('Maitland FC', 'MAI', 'Maitland', 2, 'north', 59),
    ('Weston Bears', 'WBE', 'Newcastle', 2, 'north', 58),
    ('Azzurri United', 'AZZ', 'Darwin', 2, 'north', 56),
    ('Marlin Coast Rangers', 'MCR', 'Cairns', 2, 'north', 55),
    ('Rochedale Rovers', 'ROC', 'Brisbane', 2, 'north', 57),
    ('Lions FC', 'LIO', 'Brisbane', 2, 'north', 59),
    ('Peninsula Power', 'PEN', 'Redcliffe', 2, 'north', 59),
    ('Cumberland United', 'CUM', 'Adelaide', 2, 'south', 57),
    ('FK Beograd', 'BEO', 'Adelaide', 2, 'south', 56),
    ('Kingborough Lions United', 'KLU', 'Kingston', 2, 'south', 56),
    ('Bayswater City', 'BAY', 'Perth', 2, 'south', 58),
    ('Fremantle City', 'FRC', 'Fremantle', 2, 'south', 57),
]


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the closed-league and Australia Cup geometry."""
    problems: list[str] = []
    clubs = [c for c in snapshot["clubs"] if c.get("competition_id") == "ALM"]
    if not clubs:
        return problems
    for club in clubs:
        players = club.get("players", [])
        keepers = sum(1 for p in players if p.get("pos") == "GK")
        if len(players) < 18 or keepers < 2:
            problems.append(f"ALM: {club['id']} ships {len(players)} players, {keepers} keepers")
    rules = next((c["rules"] for c in snapshot["competitions"] if c["id"] == "ALM"), {})
    if not rules.get("closed"):
        problems.append("ALM: the league is not marked closed")
    for key in ("promotion_places", "relegation_places", "promotion_playoff_places",
                "relegation_playoff_places", "floor_places"):
        if int(rules.get(key, 0)) != 0:
            problems.append(f"ALM: closed league declares {key}")
    finals = rules.get("finals", {})
    stages = [(r.get("stage"), r.get("legs")) for r in finals.get("rounds", [])]
    if finals.get("qualifiers") != 6 or stages != [
            ("FINALS_EF", 1), ("FINALS_SF", 2), ("FINALS_GF", 1)]:
        problems.append("ALM: the finals block is not the six-club EF/SF/GF series")
    country = {str(c["id"]): str(c.get("country", "")) for c in snapshot["clubs"]}
    field = [str(r["member_id"]) for r in snapshot.get("members", [])
             if r.get("competition_id") == "AUC"]
    if len(field) != 32:
        problems.append(f"AUC: {len(field)} entrants, expected 32")
    problems.extend(f"AUC: New Zealand club {cid} entered"
                    for cid in field if country.get(cid) == "NZL")
    return problems
