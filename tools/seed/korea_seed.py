"""K League 1 and K League 2 identities, sheet squads and Korea Cup stubs.

DR-20261222-08 (#2285). ESPN publishes no K League feed, so both tiers ship
curated: a row is (display name, abbr, city, stadium, capacity), in the 2025
K League 1 finishing order for the clubs that played there and strongest first
for the rest, so the seeded table doubles as the previous season's order the
Korea Cup reads. Ids carry `KOR-`.

The EA FC 26 sheet carries the twelve clubs of the 2025 K League 1. Ten of them
play the 2026 K League 1 and two (Daegu FC, Suwon FC) the 2026 K League 2;
`SHEET_CLUBS` names each one's sheet club so its squad is read from the sheet
and every card maps in the ratings pass. Incheon United, Bucheon FC 1995 and
the other twelve K League 2 clubs ship synthesised squads. The sheet prints no
nationality: a player is Korean unless `FOREIGN` names him by `long_name`.

The 36 `KOR-*` Korea Cup stubs are the real 2026-27 K3, K4 and K5 entrants plus
the three 2026 K League 2 newcomers left out of the 14-club field.
"""

KL1 = [
    ('Jeonbuk Hyundai Motors', 'JEO', 'Jeonju', 'Jeonju World Cup Stadium', 42477),
    ('Daejeon Hana Citizen', 'DAE', 'Daejeon', 'Daejeon World Cup Stadium', 40535),
    ('Gimcheon Sangmu', 'GIM', 'Gimcheon', 'Gimcheon Stadium', 25000),
    ('Pohang Steelers', 'POH', 'Pohang', 'Pohang Steel Yard', 17443),
    ('Gangwon FC', 'GAN', 'Chuncheon', 'Chuncheon Songam Stadium', 20000),
    ('FC Seoul', 'SEO', 'Seoul', 'Seoul World Cup Stadium', 66704),
    ('Gwangju FC', 'GWA', 'Gwangju', 'Gwangju Football Stadium', 10007),
    ('FC Anyang', 'ANY', 'Anyang', 'Anyang Stadium', 17143),
    ('Ulsan HD', 'ULS', 'Ulsan', 'Ulsan Munsu Football Stadium', 37897),
    ('Jeju SK', 'JEJ', 'Seogwipo', 'Jeju World Cup Stadium', 29791),
    ('Incheon United', 'INC', 'Incheon', 'Incheon Football Stadium', 20891),
    ('Bucheon FC 1995', 'BUC', 'Bucheon', 'Bucheon Stadium', 34456),
]

## The 2026 K League 2 field without its three newcomers (DR-20261222-08).
KL2 = [
    ('Suwon FC', 'SFC', 'Suwon', 'Suwon Stadium', 11808),
    ('Daegu FC', 'DGU', 'Daegu', 'iM Bank Park', 12415),
    ('Suwon Samsung Bluewings', 'SSB', 'Suwon', 'Suwon World Cup Stadium', 43959),
    ('Busan IPark', 'BUS', 'Busan', 'Busan Gudeok Stadium', 12349),
    ('Jeonnam Dragons', 'JNM', 'Gwangyang', 'Gwangyang Football Stadium', 13496),
    ('Seoul E-Land', 'ELA', 'Seoul', 'Mokdong Stadium', 15511),
    ('Seongnam FC', 'SNM', 'Seongnam', 'Tancheon Sports Complex', 16146),
    ('Gyeongnam FC', 'GYE', 'Changwon', 'Changwon Football Center', 15116),
    ('Chungnam Asan', 'ASA', 'Asan', 'Yi Sun-sin Stadium', 19283),
    ('Gimpo FC', 'GMP', 'Gimpo', 'Gimpo Solteo Football Stadium', 5076),
    ('Chungbuk Cheongju', 'CHE', 'Cheongju', 'Cheongju Stadium', 15000),
    ('Ansan Greeners', 'ANS', 'Ansan', 'Ansan Wa~ Stadium', 35000),
    ('Cheonan City', 'CHN', 'Cheonan', 'Cheonan Stadium', 26000),
    ('Hwaseong FC', 'HWA', 'Hwaseong', 'Hwaseong Stadium', 35270),
]

## Seed display name -> the club name the EA FC 26 sheet prints.
SHEET_CLUBS = {
    'Jeonbuk Hyundai Motors': 'Jeonbuk Hyundai Motors',
    'Daejeon Hana Citizen': 'Daejeon Citizen',
    'Gimcheon Sangmu': 'Gimcheon Sangmu FC',
    'Pohang Steelers': 'Pohang Steelers',
    'Gangwon FC': 'Gangwon FC',
    'FC Seoul': 'FC Seoul',
    'Gwangju FC': 'Gwangju FC',
    'FC Anyang': 'FC Anyang',
    'Ulsan HD': 'Ulsan HD FC',
    'Jeju SK': 'Jeju United FC',
    'Daegu FC': 'Daegu FC',
    'Suwon FC': 'Suwon FC',
}

## Sheet `long_name` -> nationality for the foreign players at those clubs.
FOREIGN = {
    'Jesse Ellis Lingard': 'England',
    'Wanderson Carvalho Oliveira': 'Brazil',
    'Italo Moreira Barcelos': 'Brazil',
    'Oberdan Alionço de Lima': 'Brazil',
    'César Fernando Silva dos Santos': 'Brazil',
    'Darijan Bojanić': 'Sweden',
    'Bruno José Pavan Lamas': 'Brazil',
    'Matheus Oliveira Santos': 'Brazil',
    'Anderson de Oliveira da Silva': 'Brazil',
    'Gustav Erik Ludwigson': 'Sweden',
    'Masatoshi Ishida石田 雅俊': 'Japan',
    'Isnairo Reis Silva Morais': 'Brazil',
    'João Pedro da Costa Gamboa': 'Portugal',
    'Andrigo Oliveira de Araújo': 'Brazil',
    'Victor Bobsin Pereira': 'Brazil',
    'Thomas Oude Kotte': 'Netherlands',
    'Eduardo de Biasi': 'Brazil',
    'Anton Viktoroviç KrivotsyukАнтон Вікторович Кривоцюк': 'Azerbaijan',
    'Yuri Jonathan Vitor Coelho': 'Brazil',
    'Paulo Afonso da Rocha Júnior': 'Brazil',
    'Yago César da Silva': 'Brazil',
    'Willyan Da Silva Barbosa': 'Brazil',
    'Miłosz Trojak': 'Poland',
    'Marcos Vinicius Amaral Alves': 'Brazil',
    'Edgar Bruno da Silva': 'Brazil',
    'Patrick Twumasi': 'Ghana',
    'Patryk Klimala': 'Poland',
    'Bruno Rodrigues Mota': 'Brazil',
    'Andrea Compagno': 'Italy',
    'Tiago Pereira da Silva': 'Brazil',
    'Pablo David Sabbag Daccarett': 'Syria',
    'Carlos Eduardo Bacila Jatobá': 'Brazil',
    'Lucas Rodrigues da Silva': 'Brazil',
    'Jorge Luiz Barbosa Teixeira': 'Brazil',
    'Vladislavs Gutkovskis': 'Latvia',
    'Hernandes Rodrigues da Silva': 'Brazil',
    'Yazan Al Arabيزن أبو عرب': 'Jordan',
    'Erick Samuel Corrêa Farias': 'Brazil',
    'Matías Rafael Lacava González': 'Venezuela',
    'Hólmbert Aron Briem Friðjónsson': 'Iceland',
    'Marko Dugandžić': 'Croatia',
    'Pedro Ferreira': 'Brazil',
    'Marko TućiМарко Тући': 'Montenegro',
    'João Victor Lima Ferreira': 'Brazil',
    'Geovani Reis Nascimento Júnior': 'Brazil',
    'Vitor Gabriel Claudino Rego Ferreira': 'Brazil',
    'Caio Marcelo Pinheiro da Silva': 'Brazil',
    'Ivan Jukić': 'Croatia',
    'Evandro da Silva': 'Brazil',
    'Bruno de Oliveira Souza': 'Brazil',
    'Jonathan AspropotamitisΤζόναθαν Ασπροποταμίτης': 'Australia',
    'Valdenilson da Paz Araújo': 'Brazil',
    'Gbato Seloh Samuel': 'Ivory Coast',
}

## The 36 Korea Cup stubs: (name, abbr, city, tier, region, band). Tier 3 is
## K3 and the three K League 2 newcomers, tier 4 is K4, tier 5 the K5
## qualifiers. Every stub opens in round 1.
KOREAN_STUBS = [
    ('Gimhae FC 2008', 'GHE', 'Gimhae', 3, 'south', 60),
    ('Yongin FC', 'YON', 'Yongin', 3, 'north', 59),
    ('Paju Frontier', 'PAJ', 'Paju', 3, 'north', 59),
    ('Siheung Citizen', 'SIH', 'Siheung', 3, 'north', 58),
    ('Gyeongju KHNP', 'GKH', 'Gyeongju', 3, 'south', 58),
    ('Pocheon Citizen', 'POC', 'Pocheon', 3, 'north', 57),
    ('Daejeon Korail', 'DKR', 'Daejeon', 3, 'south', 57),
    ('Busan Transportation Corporation', 'BTC', 'Busan', 3, 'south', 57),
    ('Changwon FC', 'CWN', 'Changwon', 3, 'south', 57),
    ('Yangpyeong FC', 'YPG', 'Yangpyeong', 3, 'north', 57),
    ('Yeoju FC', 'YJU', 'Yeoju', 3, 'north', 57),
    ('FC Gangneung', 'GNG', 'Gangneung', 3, 'north', 57),
    ('FC Mokpo', 'MOK', 'Mokpo', 3, 'south', 57),
    ('Dangjin Citizen', 'DGJ', 'Dangjin', 3, 'north', 57),
    ('Ulsan Citizen', 'ULC', 'Ulsan', 3, 'south', 57),
    ('Chuncheon Citizen', 'CHC', 'Chuncheon', 3, 'north', 56),
    ('Jinju Citizen', 'JNJ', 'Jinju', 4, 'south', 54),
    ('Namyangju Citizen', 'NYJ', 'Namyangju', 4, 'north', 54),
    ('Pyeongchang United', 'PYC', 'Pyeongchang', 4, 'north', 54),
    ('Geoje Citizen', 'GEO', 'Geoje', 4, 'south', 54),
    ('Jincheon HR', 'JIN', 'Jincheon', 4, 'north', 53),
    ('Pyeongtaek Citizen', 'PYT', 'Pyeongtaek', 4, 'north', 53),
    ('Sejong SA', 'SEJ', 'Sejong', 4, 'north', 53),
    ('Seoul Jungnang', 'JNG', 'Seoul', 4, 'north', 53),
    ('Geumsan Insam', 'GSI', 'Geumsan', 4, 'south', 53),
    ('Jecheon Citizen', 'JEC', 'Jecheon', 4, 'north', 53),
    ('Haman FC', 'HAM', 'Haman', 4, 'south', 53),
    ('Seosan FC', 'SSN', 'Seosan', 4, 'north', 53),
    ('Gijang United', 'GIJ', 'Gijang', 4, 'south', 53),
    ('Yangju Citizen', 'YAN', 'Yangju', 4, 'north', 53),
    ('Goyang KH', 'GOY', 'Goyang', 4, 'north', 53),
    ('Seoul Nowon United', 'NOW', 'Seoul', 4, 'north', 52),
    ('Anseong Citizen', 'ANC', 'Anseong', 5, 'north', 50),
    ('Ulsan FC', 'UFC', 'Ulsan', 5, 'south', 49),
    ('Seoul Yangcheon TNT', 'TNT', 'Seoul', 5, 'north', 49),
    ('Incheon Seogot SM', 'ISG', 'Incheon', 5, 'north', 49),
]

## The previous season's K League 1 1st-4th (2025), who join the Korea Cup in
## the round of 16; the other eight K League 1 clubs enter in round 3.
KORC_LATE = ('Jeonbuk Hyundai Motors', 'Daejeon Hana Citizen', 'Gimcheon Sangmu',
             'Pohang Steelers')


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Korean field, fixture counts and Korea Cup pool."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
             for cid in ("KL1", "KL2")}
    if not clubs["KL1"]:
        return problems
    for cid, size, fixtures in (("KL1", 12, 198), ("KL2", 14, 273)):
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
        problems.extend(f"{cid}: {club_id} hosts {n}, not {half} or {half + 1}"
                        for club_id, n in homes.items() if n not in (half, half + 1))
    country = {str(c["id"]): c for c in snapshot["clubs"]}
    roles: dict[str, int] = {}
    field: list[str] = []
    for row in snapshot.get("members", []):
        if row.get("competition_id") != "KORC":
            continue
        field.append(str(row["member_id"]))
        roles[str(row.get("role", ""))] = roles.get(str(row.get("role", "")), 0) + 1
    if len(field) != 62 or len(set(field)) != 62:
        problems.append(f"KORC: {len(field)} entrants ({len(set(field))} distinct), expected 62")
    if roles != {"R1": 36, "R2": 14, "R3": 8, "R16": 4}:
        problems.append(f"KORC: entry rounds {roles} are not R1 36, R2 14, R3 8, R16 4")
    problems.extend(f"KORC: {cid} is not a Korean club" for cid in field
                    if str(country.get(cid, {}).get("country", "")) not in ("South Korea", "KOR"))
    return problems
