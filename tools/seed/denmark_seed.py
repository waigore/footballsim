"""Danish Superliga, Betinia Liga and DBU Pokalen identities and stubs.

DR-20261223-01 (#2358). ESPN publishes `den.1` and `den.2`, but the seed ships
the agreed 2026/27 fields from curated rows so the ratings pass reads real
Sofifa cards from `data/fc_sheet.csv` for every club the sheet carries. A row is
(display name, abbr, city, stadium, capacity), in prior-season order: the
Superliga ranks the promoted clubs 11th-12th so they enter DBU Pokalen round 1
and the top six enter round 2. Ids carry `DEN-`.

The EA FC 26 sheet carries ten of the twelve Superliga clubs and two of the
twelve Betinia Liga clubs; `SHEET_CLUBS` names each one's sheet club so its
squad is read from the sheet and every card maps in the ratings pass. The other
twelve league clubs ship synthesised squads. The sheet prints no nationality: a
player is Danish unless `FOREIGN` names him by `long_name`.

The 34 `DEN-*` stubs are the lower-league DBU Pokalen entrants.
"""

DSL = [
    ('AGF', 'AGF', 'Aarhus', 'Ceres Park', 20200),
    ('Copenhagen', 'COP', 'Copenhagen', 'Parken', 38065),
    ('Midtjylland', 'MID', 'Herning', 'MCH Arena', 11600),
    ('Nordsjælland', 'NOR', 'Farum', 'Right to Dream Park', 10300),
    ('Brøndby', 'BRO', 'Brøndby', 'Brøndby Stadion', 28000),
    ('Randers', 'RAN', 'Randers', 'Cepheus Park Randers', 10300),
    ('Silkeborg', 'SIL', 'Silkeborg', 'JYSK Park', 10000),
    ('OB', 'OB', 'Odense', 'Nature Energy Park', 15790),
    ('Viborg', 'VIB', 'Viborg', 'Energi Viborg Arena', 9566),
    ('Sønderjyske', 'SON', 'Haderslev', 'Sydbank Park', 10100),
    ('AC Horsens', 'HOR', 'Horsens', 'Nordstern Arena Horsens', 10500),
    ('Lyngby', 'LYN', 'Kongens Lyngby', 'Lyngby Stadion', 10000),
]

DSL2 = [
    ('AaB', 'AAB', 'Aalborg', 'Aalborg Portland Park', 13797),
    ('Esbjerg fB', 'ESB', 'Esbjerg', 'Blue Water Arena', 18100),
    ('FC Fredericia', 'FCR', 'Fredericia', 'Monjasa Park', 4000),
    ('Vejle', 'VEJ', 'Vejle', 'Vejle Stadion', 11060),
    ('Hvidovre', 'HVI', 'Hvidovre', 'Pro Ventilation Arena', 6000),
    ('Hobro', 'HOB', 'Hobro', 'DS Arena', 7500),
    ('Kolding', 'KOL', 'Kolding', 'Autocentralen Park', 12000),
    ('Hillerød', 'HIL', 'Hillerød', 'MFA Park', 4000),
    ('HB Køge', 'HBK', 'Køge', 'Capelli Sport Stadion', 5000),
    ('AB', 'AB', 'Gladsaxe', 'Gladsaxe Stadion', 14000),
    ('Aarhus Fremad', 'AFR', 'Aarhus', 'Riisvangen Stadion', 3500),
    ('Vendsyssel', 'VEN', 'Hjørring', 'Nord Energi Arena', 7500),
]

## Seed display name -> the club name the EA FC 26 sheet prints.
SHEET_CLUBS = {
    'AGF': 'Aarhus Gymnastikforening',
    'Copenhagen': 'FC København',
    'Midtjylland': 'FC Midtjylland',
    'Nordsjælland': 'FC Nordsjælland',
    'Brøndby': 'Brøndby IF',
    'Randers': 'Randers FC',
    'Silkeborg': 'Silkeborg IF',
    'OB': 'Odense Boldklub',
    'Viborg': 'Viborg FF',
    'Sønderjyske': 'Sønderjyske Fodbold',
    'Vejle': 'Vejle Boldklub',
    'FC Fredericia': 'Fredericia',
}

## The prior-season top six, who join DBU Pokalen in round 2. The other six
## Superliga clubs enter round 1 beside the twelve Betinia Liga clubs and the
## 34 lower-league stubs.
DBU_R2 = ('AGF', 'Copenhagen', 'Midtjylland', 'Nordsjælland', 'Brøndby', 'Randers')

## Sheet `long_name` -> nationality for the foreign players at those clubs.
FOREIGN = {
    'Mohamed Amine Elyounoussi': 'Norway',
    'Viktor Johan Anton Claesson': 'Sweden',
    'Marcos Johan López Lanfranco': 'Peru',
    'Rodrigo Jhossel Huescas Hurtado': 'Mexico',
    'Carl Henrik Jordan Larsson': 'Sweden',
    'Pantelis ChatzidiakosΠαντελής Χατζηδιάκος': 'Greece',
    'Birger Solberg Meling': 'Norway',
    'Youssoufa Moukoko': 'Germany',
    'Mohamed Elias Achouri': 'Tunisia',
    'Gabriel Pereira Magalhães dos Santos': 'Brazil',
    'Robert Vinicius Rodrigues Silva': 'Brazil',
    'Yoram Zague': 'France',
    'Junnosuke Suzuki鈴木 淳之介': 'Japan',
    'Munashe Peter Garananga': 'Zimbabwe',
    'Dominik Kotarski': 'Croatia',
    'Rúnar Alex Rúnarsson': 'Iceland',
    'Mats Köhlert': 'Germany',
    'Stijn Spierings': 'Netherlands',
    'Sean Desmond Klaiber': 'Netherlands',
    'Jordi Vanlerberghe': 'Belgium',
    'Michael Gregoritsch': 'Austria',
    'Marko Divković': 'Croatia',
    'Benjamin Tahirović': 'Bosnia and Herzegovina',
    'Shō Fukuda': 'Japan',
    'Luis Thomas Binks': 'England',
    'Kotaro Uchino': 'Japan',
    'Marcus Younis': 'Australia',
    'Patrick Pentz': 'Austria',
    'Melingo Kevin Mbabu': 'Switzerland',
    'Paulo Victor da Silva': 'Brazil',
    'Darío Esteban Osorio Osorio': 'Chile',
    'Ousmane Diao': 'Senegal',
    'Daniel Filipe Bandeira e Silva': 'Portugal',
    'Doğuhan Aral Şimşir': 'Germany',
    'Franculino Gluda Djú': 'Guinea-Bissau',
    'Denil Daniel Castillo Preciado': 'Colombia',
    'Edward Chilufya': 'Zambia',
    'Pedro Antonio Bravo Landazuri': 'Mexico',
    'Gue-sung Cho조규성': 'South Korea',
    'José Francisco dos Santos Júnior': 'Brazil',
    'Adam Gabriel': 'Czechia',
    'Martin Erlić': 'Croatia',
    'Han-beom Lee이한범': 'South Korea',
    'Friday Ubi Etim': 'Nigeria',
    'Elías Rafn Ólafsson': 'Iceland',
    'John Gunnar Björkengren': 'Sweden',
    'Wessel Dammers': 'Netherlands',
    'Nils Erik Elias Andersson': 'Sweden',
    'Stephen Pius Odey': 'Nigeria',
    'Florian Thomas Danho Séké': 'Ivory Coast',
    'Lucas Jozef Lissens': 'Belgium',
    'Ousseynou Fall Seck': 'Senegal',
    'Callum William McCowatt': 'New Zealand',
    'Younes Bakiz': 'Morocco',
    'Pontus Rödin': 'Sweden',
    'Simon Stüker': 'Germany',
    'Pedro Luís Machado Ganchas': 'Portugal',
    'Gift Links': 'South Africa',
    'Felix Olof Allan Nelson Beijmo': 'Sweden',
    'Eric Andre Kahl': 'Germany',
    'Markus Solbakken': 'Norway',
    'Youssouph Mamadou Badji': 'Senegal',
    'Leopold Wahlstedt': 'Sweden',
    'Ola Selvaag Solbakken': 'Norway',
    'Runar Robinsønn Norheim': 'Norway',
    'Juho Väinö Valtteri Lähteenmäki': 'Finland',
    'Issaka Seidu': 'Ghana',
    'Prince Amoako Junior': 'Ghana',
    'Stephen Acquah': 'Ghana',
    'Leeroy Owusu': 'Netherlands',
    'Jay-Roy Jornell Grot': 'Netherlands',
    'Jann-Fiete Arp': 'Germany',
    'Jona Niemiec': 'Germany',
    'Tom Trybull': 'Germany',
    'Ismahila Ouédraogo': 'Burkina Faso',
    'James Gomez': 'Gambia',
    'Noah Ganaus': 'Germany',
    'Nicolas Sandro Bürgy': 'Switzerland',
    'Viljar Røsholt Myhra': 'Norway',
    'Damian van Bruggen': 'Netherlands',
    'Jelle Duin': 'Netherlands',
    'Stefan Ivov VelkovСтефан Велков': 'Bulgaria',
    'Luka Hujber': 'Croatia',
    'Giorgi Tabatadze': 'Georgia',
    'Igor Vekič': 'Slovenia',
    'Mees Hoedemakers': 'Netherlands',
    'Jean-Manuel Mbom': 'Germany',
    'Daniel Francis Anyembe': 'Kenya',
    'Srđan Kuzmić': 'Serbia',
    'Tim Freriks': 'Netherlands',
    'Stipe Radić': 'Croatia',
    'Žan Zaletel': 'Slovenia',
    'Sefer EminiСефер Емини': 'North Macedonia',
    'Kristall Máni Ingason': 'Iceland',
    'Daníel Leó Grétarsson Schmidt': 'Iceland',
    'Rúnar Thór SigurgeirssonRúnar Þór Sigurgeirsson': 'Iceland',
    'Ivan NikolovИван Николов': 'Bulgaria',
    'Matthew Timothy Hoppe': 'United States',
    'Mohamed Cherif Haidara': 'Mali',
    'Chidiebube Gideon Duru': 'Nigeria',
    'Olti Hyseni': 'Kosovo',
    'Maxime Henry Armand Soulas': 'France',
    'Agon Fatmir Muçolli': 'Kosovo',
    'Daníel Freyr Kristjánsson': 'Iceland',
    'Etienne Green': 'England',
}

## The 34 lower-league DBU Pokalen stubs: (name, abbr, city, tier, region, band).
## Each opens in round 1 beside the bottom six Superliga clubs and Betinia Liga.
DANISH_STUBS = [
    ('B.93', 'B93', 'Copenhagen', 3, 'east', 60),
    ('Frem', 'FRE', 'Copenhagen', 3, 'east', 60),
    ('HIK', 'HIK', 'Hellerup', 3, 'east', 59),
    ('Næstved', 'NAE', 'Næstved', 3, 'east', 59),
    ('Roskilde', 'ROS', 'Roskilde', 3, 'east', 59),
    ('Middelfart', 'MFF', 'Middelfart', 3, 'west', 58),
    ('Ishøj', 'ISH', 'Ishøj', 3, 'east', 57),
    ('Nykøbing', 'NYK', 'Nykøbing Falster', 3, 'east', 58),
    ('Fremad Amager', 'FRM', 'Copenhagen', 3, 'east', 58),
    ('FC Helsingør', 'HEL', 'Helsingør', 3, 'east', 59),
    ('Thisted', 'THI', 'Thisted', 3, 'west', 57),
    ('Brabrand', 'BRB', 'Brabrand', 3, 'west', 56),
    ('Skive', 'SKI', 'Skive', 3, 'west', 56),
    ('Holstebro', 'HOL', 'Holstebro', 3, 'west', 55),
    ('Ringkøbing', 'RIN', 'Ringkøbing', 4, 'west', 54),
    ('VSK Aarhus', 'VSK', 'Aarhus', 4, 'west', 53),
    ('Avarta', 'AVA', 'Rødovre', 4, 'east', 55),
    ('Værløse', 'VAE', 'Værløse', 4, 'east', 53),
    ('Greve', 'GRV', 'Greve', 4, 'east', 54),
    ('Hørsholm-Usserød', 'HUS', 'Hørsholm', 4, 'east', 52),
    ('Frederikssund', 'FSD', 'Frederikssund', 4, 'east', 52),
    ('Herlev', 'HER', 'Herlev', 4, 'east', 53),
    ('Helsinge', 'HSL', 'Helsinge', 4, 'east', 51),
    ('Hundested', 'HUN', 'Hundested', 4, 'east', 51),
    ('Slagelse', 'SLA', 'Slagelse', 4, 'west', 54),
    ('OKS', 'OKS', 'Odense', 4, 'west', 53),
    ('Kjellerup', 'KJE', 'Kjellerup', 4, 'west', 52),
    ('Viby IF', 'VBY', 'Viby', 4, 'west', 52),
    ('Aabyhøj', 'ABY', 'Aabyhøj', 4, 'west', 52),
    ('Nørresundby', 'NSB', 'Nørresundby', 4, 'west', 51),
    ('Vejgaard', 'VJG', 'Aalborg', 4, 'west', 51),
    ('Aalborg Freja', 'FRJ', 'Aalborg', 4, 'west', 51),
    ('Tårnby', 'TAR', 'Tårnby', 4, 'east', 52),
    ('Vanløse', 'VAN', 'Vanløse', 4, 'east', 53),
]


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Danish field, squads and DBU Pokalen pool."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if c.get("competition_id") == cid]
             for cid in ("DSL", "DSL2")}
    if not clubs["DSL"]:
        return problems
    for cid, size, fixtures in (("DSL", 12, 132), ("DSL2", 12, 132)):
        if len(clubs[cid]) != size:
            problems.append(f"{cid}: {len(clubs[cid])} clubs, expected {size}")
        ids = {str(c["id"]) for c in clubs[cid]}
        rows = [fx for fx in snapshot.get("fixtures", []) if fx.get("competition_id") == cid]
        if len(rows) != fixtures:
            problems.append(f"{cid}: {len(rows)} fixtures, expected {fixtures}")
        homes = {club_id: 0 for club_id in ids}
        for fx in rows:
            homes[str(fx["home"])] = homes.get(str(fx["home"]), 0) + 1
        problems.extend(f"{cid}: {club_id} hosts {n}, not {fixtures // size}"
                        for club_id, n in homes.items() if n != fixtures // size)
        for club in clubs[cid]:
            players = club.get("players", [])
            keepers = sum(1 for p in players if p.get("role") == "GK")
            if len(players) < 18 or keepers < 2:
                problems.append(f"{cid}: {club['id']} ships {len(players)} players, "
                                f"{keepers} keepers")
    for cid in ("DSL", "DSL2"):
        rules = next((c["rules"] for c in snapshot["competitions"] if c["id"] == cid), {})
        if int(rules.get("clubs", 0)) != 12 or int(rules.get("matchdays", 0)) != 32:
            problems.append(f"{cid}: rules are not twelve clubs over 32 matchdays")
        if int(rules.get("split_after", 0)) != 22 or rules.get("split_bands") != [6, 6]:
            problems.append(f"{cid}: rules are not the MD 22 6/6 split")
        if rules.get("tiebreak_order") != ["points", "gd", "gf", "away_gf", "name"]:
            problems.append(f"{cid}: tiebreak order is not points, GD, GF, away goals, name")
    dsl = next((c["rules"] for c in snapshot["competitions"] if c["id"] == "DSL"), {})
    dsl2 = next((c["rules"] for c in snapshot["competitions"] if c["id"] == "DSL2"), {})
    if int(dsl.get("relegation_places", 0)) != 2:
        problems.append("DSL: rules do not relegate two directly")
    if int(dsl2.get("promotion_places", 0)) != 2 or int(dsl2.get("floor_places", 0)) != 2:
        problems.append("DSL2: rules are not two promoted with a closed floor of two")
    country = {str(c["id"]): c for c in snapshot["clubs"]}
    field: list[str] = []
    roles: dict[str, int] = {}
    for row in snapshot.get("members", []):
        if row.get("competition_id") != "DBP":
            continue
        field.append(str(row["member_id"]))
        roles[str(row.get("role", ""))] = roles.get(str(row.get("role", "")), 0) + 1
    if len(field) != 58 or len(set(field)) != 58:
        problems.append(f"DBP: {len(field)} entrants ({len(set(field))} distinct), expected 58")
    if roles != {"R1": 52, "R2": 6}:
        problems.append(f"DBP: entry rounds {roles} are not R1 52, R2 6")
    problems.extend(f"DBP: {cid} is not a Danish club" for cid in field
                    if str(country.get(cid, {}).get("country", "")) not in ("Denmark", "DEN"))
    late = [str(r["member_id"]) for r in snapshot.get("members", [])
            if r.get("competition_id") == "DBP" and r.get("role") == "R2"]
    problems.extend(f"DBP: {cid} is not a Superliga club" for cid in late
                    if str(country.get(cid, {}).get("competition_id", "")) != "DSL")
    for comp in snapshot.get("competitions", []):
        if comp.get("country") == "Denmark" and str(comp.get("id")) not in ("DSL", "DSL2", "DBP"):
            problems.append(f"Denmark ships an unexpected competition {comp.get('id')}")
    return problems
