"""Ligat Ha'Al, Liga Leumit and Israel State Cup identities and stubs.

DR-20261226-01 (#2564). The Israeli pair ships on the European calendar: the
14-club Ligat Ha'Al (`IPL`) is a 26-matchday double round robin before the
asymmetric 6/8 full-points split (the top six play ten more matchdays to 36,
the bottom eight seven more to 33), and the 16-club Liga Leumit (`IL2`) is a
30-matchday double round robin before the 8/8 split (seven more matchdays to
37, closed floor of two). A row is (display name, abbr, city, stadium,
capacity), strongest first. Ids carry `ISR-`.

`data/fc_sheet.csv` carries no Israeli club, so every squad is synthesised
from the rating band. The 34 `ISR-*` stubs are lower-tier Israel State Cup
entrants: all 14 `IPL` clubs and 16 `IL2` clubs join them in round one of the
64-club field.
"""

IPL = [
    ('Maccabi Tel Aviv', 'MTA', 'Tel Aviv', 'Bloomfield Stadium', 29400),
    ('Hapoel Be\'er Sheva', 'HBE', 'Be\'er Sheva', 'Turner Stadium', 16126),
    ('Maccabi Haifa', 'MHA', 'Haifa', 'Sammy Ofer Stadium', 30950),
    ('Beitar Jerusalem', 'BJ', 'Jerusalem', 'Teddy Stadium', 31733),
    ('Hapoel Tel Aviv', 'HTA', 'Tel Aviv', 'Bloomfield Stadium', 29400),
    ('Hapoel Jerusalem', 'HJE', 'Jerusalem', 'Teddy Stadium', 31733),
    ('Hapoel Haifa', 'HHA', 'Haifa', 'Sammy Ofer Stadium', 30950),
    ('Maccabi Netanya', 'MNE', 'Netanya', 'Netanya Stadium', 13610),
    ('Bnei Sakhnin', 'BSA', 'Sakhnin', 'Doha Stadium', 8500),
    ('Hapoel Petah Tikva', 'HPT', 'Petah Tikva', 'HaMoshava Stadium', 11500),
    ('Ironi Kiryat Shmona', 'IKS', 'Kiryat Shmona', 'Netanya Stadium', 13610),
    ('Maccabi Petah Tikva', 'MPT', 'Petah Tikva', 'HaMoshava Stadium', 11500),
    ('Hapoel Ramat Gan', 'HRG', 'Ramat Gan', 'Rehovot Stadium', 6000),
    ('Ironi Tiberias', 'ITB', 'Tiberias', 'Barel Stadium', 5200),
]

IL2 = [
    ('Bnei Yehuda Tel Aviv', 'BNY', 'Tel Aviv', 'Hatikva Neighborhood Stadium', 2700),
    ('F.C. Ashdod', 'ASH', 'Ashdod', 'Yud-Alef Stadium', 7800),
    ('F.C. Kafr Qasim', 'KQS', 'Kafr Qasim', 'Bat Yam Municipal Stadium', 2800),
    ('F.C. Kiryat Yam', 'KRY', 'Kiryat Yam', 'Acre Municipal Stadium', 5000),
    ('Hapoel Acre', 'HAC', 'Acre', 'Acre Municipal Stadium', 5000),
    ('Hapoel Afula', 'HAF', 'Afula', 'Afula Illit Stadium', 3000),
    ('Hapoel Kfar Saba', 'HKS', 'Kfar Saba', 'Levita Stadium', 5800),
    ('Hapoel Kfar Shalem', 'HKH', 'Tel Aviv', 'Hatikva Neighborhood Stadium', 2700),
    ('Hapoel Ra\'anana', 'HRA', 'Ra\'anana', 'Herzliya Municipal Stadium', 8100),
    ('Hapoel Rishon LeZion', 'HRL', 'Rishon LeZion', 'Haberfeld Stadium', 6000),
    ('Ironi Modi\'in', 'MOD', 'Modi\'in-Maccabim-Re\'ut', 'Lod Municipal Stadium', 3000),
    ('Maccabi Akhi Nazareth', 'MAN', 'Nazareth', 'Ilut Stadium', 4932),
    ('Maccabi Bnei Reineh', 'MBR', 'Reineh', 'Barel Stadium', 5200),
    ('Maccabi Herzliya', 'MHE', 'Herzliya', 'Herzliya Municipal Stadium', 8100),
    ('Maccabi Kiryat Gat', 'MKG', 'Kiryat Gat', 'Rehovot Stadium', 6000),
    ('Maccabi Jaffa', 'MJA', 'Tel Aviv', 'Ness Ziona Stadium', 3000),
]

## The 34 lower-tier Israel State Cup stubs: (name, abbr, city, tier, region, band).
ISRAELI_STUBS = [
    ('Hapoel Kaukab', 'KAU', 'Kaukab', 3, 'north', 56),
    ('F.C. Shefa-Amr', 'SFM', 'Shefa-Amr', 3, 'north', 56),
    ('Hapoel Daliyat al-Karmel', 'DAL', 'Daliyat al-Karmel', 3, 'north', 55),
    ('Maccabi Ironi Kafr Yona', 'MKY', 'Kafr Yona', 3, 'north', 55),
    ('Beitar Haifa', 'BHA', 'Haifa', 3, 'north', 55),
    ('Hapoel Bnei Ar\'ara \'Ara', 'BAA', 'Ar\'ara', 3, 'north', 54),
    ('Maccabi Isfiya', 'ISF', 'Isfiya', 3, 'north', 54),
    ('F.C. Netanya Kolat Cohen', 'FCN', 'Netanya', 3, 'north', 54),
    ('Ihud Bnei Baqa', 'IBQ', 'Baqa al-Gharbiyye', 3, 'north', 53),
    ('F.C. Or Akiva', 'ORA', 'Or Akiva', 3, 'north', 53),
    ('Hapoel Kafr Misr', 'HKM', 'Kafr Misr', 3, 'north', 53),
    ('Maccabi Sektzia Ma\'alot-Tarshiha', 'MST', 'Ma\'alot-Tarshiha', 3, 'north', 52),
    ('Hapoel Kiryat Haim Leibovich', 'KHL', 'Haifa', 3, 'north', 52),
    ('F.C. Carmel Haifa', 'CHA', 'Haifa', 3, 'north', 52),
    ('Hapoel Bnei Peki\'in', 'PEK', 'Peki\'in', 3, 'north', 51),
    ('F.C. Tzofi Haifa Robi', 'TZR', 'Haifa', 3, 'north', 51),
    ('Beitar Kfar Saba', 'BKS', 'Kfar Saba', 3, 'north', 51),
    ('Hapoel Hod HaSharon', 'HHS', 'Hod HaSharon', 3, 'north', 50),
    ('Bnei Jaffa Ortodoxim', 'BJO', 'Tel Aviv', 3, 'north', 50),
    ('Hakoah Amidar Ramat Gan', 'HAR', 'Ramat Gan', 3, 'north', 50),
    ('Ironi Beit Dagan', 'IBD', 'Beit Dagan', 3, 'north', 49),
    ('Beitar Tel Aviv Holon', 'BTH', 'Holon', 3, 'north', 49),
    ('Bnei Yehud', 'BYH', 'Yehud', 3, 'north', 49),
    ('Beitar Ramat Gan', 'BRG', 'Ramat Gan', 3, 'north', 49),
    ('Hapoel Lod Beni Regev', 'HLB', 'Lod', 3, 'north', 48),
    ('Beitar Petah Tikva', 'BPT', 'Petah Tikva', 3, 'north', 48),
    ('Maccabi Ironi Amishav Petah Tikva', 'AMI', 'Petah Tikva', 3, 'north', 48),
    ('F.C. Shikun HaMizrah', 'SHM', 'Sderot', 3, 'south', 48),
    ('Hapoel Bnei Ashdod', 'HBA', 'Ashdod', 3, 'south', 47),
    ('Hapoel Ironi Ashkelon', 'HIA', 'Ashkelon', 3, 'south', 47),
    ('Beitar Kiryat Gat', 'BKG', 'Kiryat Gat', 3, 'south', 47),
    ('Maccabi Ironi Netivot', 'MIN', 'Netivot', 3, 'south', 46),
    ('Bnei Eilat', 'BEL', 'Eilat', 3, 'south', 46),
    ('Sektzia Ness Ziona', 'SNZ', 'Ness Ziona', 3, 'south', 45),
]


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Israeli field, split rules, cup and super cup."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
             for cid in ("IPL", "IL2")}
    if not clubs["IPL"]:
        return problems
    for cid, size, fixtures, appearance in (("IPL", 14, 182, 26), ("IL2", 16, 240, 30)):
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
        problems.extend(f"{cid}: {club_id} plays {n}, not {appearance}"
                        for club_id, n in played.items() if n != appearance)
        for club in clubs[cid]:
            players = club.get("players", [])
            keepers = sum(1 for p in players if p.get("role") == "GK")
            if len(players) < 18 or keepers < 2:
                problems.append(f"{cid}: {club['id']} ships {len(players)} players, "
                                f"{keepers} keepers")
    rules = {str(c["id"]): c.get("rules", {}) for c in snapshot["competitions"]
             if str(c.get("id")) in ("IPL", "IL2")}
    for cid in ("IPL", "IL2"):
        row = rules.get(cid, {})
        if not row.get("tiebreak_order") == ["points", "gd", "gf", "name"] \
                or bool(row.get("h2h_tiebreak", True)):
            problems.append(f"{cid}: rules are not the house points, GD, GF, name chain")
    if int(rules.get("IPL", {}).get("clubs", 0)) != 14 \
            or int(rules.get("IPL", {}).get("matchdays", 0)) != 36 \
            or int(rules.get("IPL", {}).get("split_after", 0)) != 26 \
            or rules.get("IPL", {}).get("split_bands") != [6, 8]:
        problems.append("IPL: rules are not 14 clubs, 26 + 10/7 split")
    if int(rules.get("IPL", {}).get("relegation_places", 0)) != 2 \
            or int(rules.get("IPL", {}).get("ucl_places", 0)) != 1 \
            or int(rules.get("IPL", {}).get("uecl_places", 0)) != 2:
        problems.append("IPL: rules are not two down, one UCL and two UECL")
    if int(rules.get("IL2", {}).get("clubs", 0)) != 16 \
            or int(rules.get("IL2", {}).get("matchdays", 0)) != 37 \
            or int(rules.get("IL2", {}).get("split_after", 0)) != 30 \
            or rules.get("IL2", {}).get("split_bands") != [8, 8]:
        problems.append("IL2: rules are not 16 clubs, 30 + 7 8/8 split")
    if int(rules.get("IL2", {}).get("promotion_places", 0)) != 2 \
            or int(rules.get("IL2", {}).get("floor_places", 0)) != 2:
        problems.append("IL2: rules are not two promoted with a closed floor of two")
    country = {str(c["id"]): c for c in snapshot["clubs"]}
    field: list[str] = []
    roles: dict[str, int] = {}
    for row in snapshot.get("members", []):
        if row.get("competition_id") != "ISC":
            continue
        field.append(str(row["member_id"]))
        roles[str(row.get("role", ""))] = roles.get(str(row.get("role", "")), 0) + 1
    if len(field) != 64 or len(set(field)) != 64:
        problems.append(f"ISC: {len(field)} entrants ({len(set(field))} distinct), expected 64")
    if roles != {"R1": 64}:
        problems.append(f"ISC: entry rounds {roles} are not R1 64")
    problems.extend(f"ISC: {cid} is not an Israeli club" for cid in field
                    if str(country.get(cid, {}).get("country", "")) not in ("Israel", "ISR"))
    super_field: list[str] = []
    for row in snapshot.get("members", []):
        if row.get("competition_id") == "ISSC" and str(row.get("role", "")) == "F":
            super_field.append(str(row["member_id"]))
    if len(super_field) != 2 or len(set(super_field)) != 2:
        problems.append(f"ISSC: {len(super_field)} finalists, expected 2")
    for comp in snapshot.get("competitions", []):
        if comp.get("country") == "Israel" \
                and str(comp.get("id")) not in ("IPL", "IL2", "ISC", "ISSC"):
            problems.append(f"Israel ships an unexpected competition {comp.get('id')}")
    return problems
