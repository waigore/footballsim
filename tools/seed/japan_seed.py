"""J1 League and J2 League identities, J3 and regional cup stubs for the seed.

DR-20261222-07 (#2279). J1 League (`J1L`) prefers ESPN `jpn.1` (the 2026/27
squads, table and the 380-match fixture list from 7 August 2026) and falls back
to these curated rows. ESPN publishes no J2 League, so `J2L` always ships
curated with synthesised squads. A row is (display name, abbr, city, stadium,
capacity), strongest first. The EA FC sheet carries no Japanese club, so every
J1 and J2 card is synthesised from the league's strength band. Ids carry `JPN-`.

The 48 `JPN-*` cup stubs stand in for J3 and regional football: 20 J3 clubs
(tier 3, also the Levain Cup's J3 third), 27 prefectural qualifiers (tiers 4-5)
and the amateur seed, the University of Tsukuba (tier 5).
"""

J1L = [
    ('Vissel Kobe', 'KOB', 'Kobe', 'Noevir Stadium Kobe', 30132),
    ('Kashima Antlers', 'KAS', 'Kashima', 'Mercari Stadium', 40728),
    ('Sanfrecce Hiroshima', 'HIR', 'Hiroshima', 'Edion Peace Wing Hiroshima', 28520),
    ('Kashiwa Reysol', 'KSW', 'Kashiwa', 'Sankyo Frontier Kashiwa Stadium', 15109),
    ('Machida Zelvia', 'MAC', 'Machida', 'Machida GION Stadium', 15489),
    ('FC Tokyo', 'FCT', 'Chofu', 'Ajinomoto Stadium', 49970),
    ('Kawasaki Frontale', 'KAW', 'Kawasaki', 'Uvance Todoroki Stadium', 26827),
    ('Urawa Red Diamonds', 'URA', 'Saitama', 'Saitama Stadium 2002', 62010),
    ('Yokohama F. Marinos', 'YFM', 'Yokohama', 'Nissan Stadium', 72327),
    ('Gamba Osaka', 'GAM', 'Suita', 'Panasonic Stadium Suita', 39694),
    ('Kyoto Sanga', 'KYO', 'Kameoka', 'Sanga Stadium by Kyocera', 21623),
    ('Cerezo Osaka', 'CER', 'Osaka', 'Yodoko Sakura Stadium', 24481),
    ('Nagoya Grampus', 'NAG', 'Toyota', 'Toyota Stadium', 44380),
    ('Avispa Fukuoka', 'AVI', 'Fukuoka', 'Best Denki Stadium', 21562),
    ('Shimizu S-Pulse', 'SHI', 'Shizuoka', 'IAI Stadium Nihondaira', 19594),
    ('Fagiano Okayama', 'OKA', 'Okayama', 'JFE Harenokuni Stadium', 15479),
    ('Tokyo Verdy', 'VER', 'Chofu', 'Ajinomoto Stadium', 49970),
    ('JEF United Chiba', 'JEF', 'Chiba', 'Fukuda Denshi Arena', 19781),
    ('Mito Hollyhock', 'MIT', 'Mito', "K's denki Stadium Mito", 10152),
    ('V-Varen Nagasaki', 'VVN', 'Nagasaki', 'Peace Stadium', 20027),
]

## The 2026/27 J2 field the JFA lists for the 106th Emperor's Cup: 2025 J1
## 18th-20th, 2025 J2 4th-17th, the 2025 J3 top two and the J2 play-off winner.
J2L = [
    ('Yokohama FC', 'YFC', 'Yokohama', 'Nippatsu Mitsuzawa Stadium', 15440),
    ('Shonan Bellmare', 'SHO', 'Hiratsuka', 'Lemon Gas Stadium Hiratsuka', 15380),
    ('Albirex Niigata', 'NII', 'Niigata', 'Denka Big Swan Stadium', 41684),
    ('Jubilo Iwata', 'IWA', 'Iwata', 'Yamaha Stadium', 15165),
    ('RB Omiya Ardija', 'OMI', 'Saitama', 'NACK5 Stadium Omiya', 15491),
    ('Tokushima Vortis', 'TOK', 'Naruto', 'Pocarisweat Stadium', 17924),
    ('Vegalta Sendai', 'SEN', 'Sendai', 'Yurtec Stadium Sendai', 19694),
    ('Sagan Tosu', 'TOS', 'Tosu', 'Ekimae Real Estate Stadium', 24130),
    ('Hokkaido Consadole Sapporo', 'SAP', 'Sapporo', 'Sapporo Dome', 41484),
    ('Montedio Yamagata', 'YAM', 'Tendo', 'ND Soft Stadium Yamagata', 20315),
    ('Ventforet Kofu', 'KOF', 'Kofu', 'JIT Recycle Ink Stadium', 15853),
    ('Iwaki FC', 'IWK', 'Iwaki', 'Hawaiians Stadium Iwaki', 5066),
    ('FC Imabari', 'IMA', 'Imabari', 'Asics Satoyama Stadium', 5316),
    ('Oita Trinita', 'OIT', 'Oita', 'Resonac Dome Oita', 31997),
    ('Blaublitz Akita', 'AKI', 'Akita', 'Soyu Stadium', 18560),
    ('Fujieda MYFC', 'FUJ', 'Fujieda', 'Fujieda Soccer Stadium', 13000),
    ('Kataller Toyama', 'TOY', 'Toyama', 'Toyama Stadium', 18588),
    ('Tochigi City', 'TCC', 'Tochigi', 'City Football Station', 5129),
    ('Vanraure Hachinohe', 'HAC', 'Hachinohe', 'Prifoods Stadium', 5124),
    ('Tegevajaro Miyazaki', 'MIY', 'Shintomi', 'Unilever Stadium Shintomi', 5354),
]

## ESPN `jpn.1` display name -> the seed's display name, where the two disagree.
ESPN_ALIASES = {
    'Tokyo Verdy 1969': 'Tokyo Verdy',
    'JEF United Ichihara-Chiba': 'JEF United Chiba',
}

## ESPN files the February-June 2026 bridge tournament under the same 2026
## season year; only fixtures from this date belong to the 2026/27 J1 League.
ESPN_FIXTURES_FROM = {'J1L': '2026-08-01'}

## The 48 Emperor's Cup stubs: (name, abbr, city, tier, region, band). Tier 3 is
## J3 (20 clubs, also in the Levain Cup); tiers 4-5 are the prefectural
## qualifiers and the amateur seed. Every stub opens in round 1.
JAPANESE_STUBS = [
    ('Matsumoto Yamaga', 'MTY', 'Matsumoto', 3, 'east', 58),
    ('Roasso Kumamoto', 'ROA', 'Kumamoto', 3, 'west', 58),
    ('Renofa Yamaguchi', 'REN', 'Yamaguchi', 3, 'west', 58),
    ('Ehime FC', 'EHI', 'Matsuyama', 3, 'west', 57),
    ('Kagoshima United', 'KAG', 'Kagoshima', 3, 'west', 57),
    ('FC Gifu', 'GIF', 'Gifu', 3, 'west', 57),
    ('Tochigi SC', 'TSC', 'Utsunomiya', 3, 'east', 57),
    ('Fukushima United', 'FUK', 'Fukushima', 3, 'east', 56),
    ('Zweigen Kanazawa', 'ZWE', 'Kanazawa', 3, 'east', 56),
    ('Kamatamare Sanuki', 'KAM', 'Takamatsu', 3, 'west', 56),
    ('Gainare Tottori', 'GAI', 'Tottori', 3, 'west', 56),
    ('Azul Claro Numazu', 'NUM', 'Numazu', 3, 'east', 56),
    ('FC Osaka', 'FCO', 'Higashiosaka', 3, 'west', 56),
    ('Nara Club', 'NAR', 'Nara', 3, 'west', 55),
    ('Giravanz Kitakyushu', 'GIR', 'Kitakyushu', 3, 'west', 55),
    ('FC Ryukyu', 'RYU', 'Okinawa', 3, 'west', 55),
    ('Kochi United', 'KOC', 'Kochi', 3, 'west', 55),
    ('SC Sagamihara', 'SAG', 'Sagamihara', 3, 'east', 55),
    ('Thespa Gunma', 'THE', 'Maebashi', 3, 'east', 55),
    ('AC Nagano Parceiro', 'PAR', 'Nagano', 3, 'east', 55),
    ('Honda FC', 'HON', 'Hamamatsu', 4, 'east', 54),
    ('Sony Sendai', 'SON', 'Sendai', 4, 'east', 53),
    ('Reilac Shiga', 'REI', 'Kusatsu', 4, 'west', 53),
    ('Veertien Mie', 'VEE', 'Kuwana', 4, 'west', 53),
    ('Criacao Shinjuku', 'CRI', 'Tokyo', 4, 'east', 53),
    ('Tiamo Hirakata', 'TIA', 'Hirakata', 4, 'west', 52),
    ('Briobecca Urayasu', 'BRI', 'Urayasu', 4, 'east', 52),
    ('Atletico Suzuka', 'ATS', 'Suzuka', 4, 'west', 52),
    ('Minebea Mitsumi', 'MIN', 'Miyota', 4, 'east', 52),
    ('Okinawa SV', 'OSV', 'Okinawa', 4, 'west', 52),
    ('ReinMeer Aomori', 'RMA', 'Aomori', 4, 'east', 52),
    ('Yokogawa Musashino', 'YOK', 'Musashino', 4, 'east', 52),
    ('Maruyasu Okazaki', 'MRY', 'Okazaki', 4, 'west', 52),
    ('Verspah Oita', 'VOI', 'Yufu', 4, 'west', 52),
    ('Iwate Grulla Morioka', 'GRU', 'Morioka', 4, 'east', 53),
    ('YSCC Yokohama', 'YSC', 'Yokohama', 4, 'east', 53),
    ('Vonds Ichihara', 'VON', 'Ichihara', 5, 'east', 50),
    ('Tokyo United', 'TKU', 'Tokyo', 5, 'east', 50),
    ('Fukui United', 'FUI', 'Fukui', 5, 'west', 50),
    ('Hokkaido Tokachi Sky Earth', 'TOC', 'Obihiro', 5, 'east', 49),
    ('FC Kariya', 'KAR', 'Kariya', 5, 'west', 50),
    ('Arterivo Wakayama', 'ART', 'Wakayama', 5, 'west', 50),
    ('Fukuyama City', 'FKY', 'Fukuyama', 5, 'west', 50),
    ('Nankatsu SC', 'NAN', 'Tokyo', 5, 'east', 49),
    ('Ococias Kyoto', 'OCO', 'Kyoto', 5, 'west', 49),
    ('Matsue City', 'MAT', 'Matsue', 5, 'west', 49),
    ('Baleine Shimonoseki', 'BAL', 'Shimonoseki', 5, 'west', 49),
    ('University of Tsukuba', 'TSU', 'Tsukuba', 5, 'east', 51),
]

## The previous season's J1 1st-4th (2025 J1 League), who hold the four Levain
## Cup byes past round 1 while the game has no Asian club competitions.
LEVC_BYES = ('Kashima Antlers', 'Kashiwa Reysol', 'Kyoto Sanga', 'Sanfrecce Hiroshima')


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Japanese field, cup pools and winter break."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
             for cid in ("J1L", "J2L")}
    if not clubs["J1L"]:
        return problems
    for cid, rows in clubs.items():
        if len(rows) != 20:
            problems.append(f"{cid}: {len(rows)} clubs, expected 20")
        rules = next((c["rules"] for c in snapshot["competitions"] if c["id"] == cid), {})
        gap = rules.get("winter_break", {})
        for fx in snapshot.get("fixtures", []):
            if fx.get("competition_id") == cid and \
                    str(gap.get("from", "~")) <= str(fx.get("kickoff", "")) <= str(gap.get("to", "")):
                problems.append(f"{cid}: fixture {fx['id']} falls in the winter break")
    country = {str(c["id"]): c for c in snapshot["clubs"]}
    members = snapshot.get("members", [])
    for cup_id, total in (("EMPC", 88), ("LEVC", 60)):
        field = [str(r["member_id"]) for r in members if r.get("competition_id") == cup_id]
        if len(field) != total or len(set(field)) != total:
            problems.append(f"{cup_id}: {len(field)} entrants ({len(set(field))} distinct), "
                            f"expected {total}")
        problems.extend(f"{cup_id}: {cid} is not a Japanese club" for cid in field
                        if str(country.get(cid, {}).get("country", "")) not in ("Japan", "JPN"))
    byes = [str(r["member_id"]) for r in members
            if r.get("competition_id") == "LEVC" and r.get("role") == "R2"]
    if len(byes) != 4 or any(country.get(cid, {}).get("competition_id") != "J1L" for cid in byes):
        problems.append("LEVC: the four round-1 byes are not J1 clubs")
    return problems
