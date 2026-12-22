"""Austrian Bundesliga / 2. Liga identities for the seed.

ESPN publishes `aut.1` (the 2026/27 Bundesliga field, table and squads) but no
second-tier feed, so the Bundesliga prefers ESPN and falls back to these rows,
and the 2. Liga ships from a curated 2026/27 snapshot (#1897): a row is
(display name, abbr, city, stadium, capacity). The Bundesliga is the agreed
12-club field; the 2. Liga is 16 clubs with FC Liefering, Rapid Wien II,
Sturm Graz II and Austria Wien II linked by `reserve_of`. Lower-tier squads are
synthesised by `tools/seed/pl_snapshot.py`, never licensed. Bundesliga names
match the UEFA entrant list so the five `AUT` stubs resolve to real clubs, and
`CLUB_ALIASES` maps them onto `data/fc_sheet.csv` for the ratings pass.
"""

ABL = [
    ('Red Bull Salzburg', 'RBS', 'Salzburg', 'Red Bull Arena', 30188),
    ('Sturm Graz', 'STU', 'Graz', 'Merkur Arena', 16364),
    ('LASK', 'LAS', 'Linz', 'Raiffeisen Arena', 19080),
    ('Rapid Wien', 'RAP', 'Vienna', 'Allianz Stadion', 28345),
    ('Austria Wien', 'AWI', 'Vienna', 'Generali Arena', 17656),
    ('Wolfsberger AC', 'WAC', 'Wolfsberg', 'Lavanttal-Arena', 7300),
    ('TSV Hartberg', 'HAR', 'Hartberg', 'Profertil Arena', 4635),
    ('Rheindorf Altach', 'ALT', 'Altach', 'Stadion Schnabelholz', 8500),
    ('WSG Tirol', 'WSG', 'Innsbruck', 'Tivoli Stadion Tirol', 16008),
    ('SV Ried', 'RIE', 'Ried im Innkreis', 'Josko Arena', 7680),
    ('Grazer AK', 'GAK', 'Graz', 'Merkur Arena', 16364),
    ('Austria Lustenau', 'LUS', 'Lustenau', 'Planet Pure Stadion', 5138),
]

AL2 = [
    ('Blau-Weiß Linz', 'BWL', 'Linz', 'Hofmann Personal Stadion', 5595),
    ('Admira Wacker', 'ADM', 'Maria Enzersdorf', 'BSFZ-Arena', 10600),
    ('SKN St. Pölten', 'SKN', 'St. Pölten', 'NV Arena', 8000),
    ('First Vienna', 'FVI', 'Vienna', 'Hohe Warte', 5500),
    ('SV Horn', 'HOR', 'Horn', 'Waldviertler Volksbank Arena', 3000),
    ('Kapfenberger SV', 'KSV', 'Kapfenberg', 'Franz-Fekete-Stadion', 12000),
    ('SW Bregenz', 'BRE', 'Bregenz', 'ImmoAgentur Stadion', 12000),
    ('SV Austria Salzburg', 'ASA', 'Salzburg', 'Max Aicher Stadion', 4000),
    ('SKU Amstetten', 'AMS', 'Amstetten', 'Ertl Glas Stadion', 3000),
    ('FC Hertha Wels', 'WEL', 'Wels', 'Hertha Arena', 3000),
    ('Floridsdorfer AC', 'FAC', 'Vienna', 'FAC-Platz', 3000),
    ('DSV Leoben', 'LEO', 'Leoben', 'Monte-Schlacko-Stadion', 2500),
    ('FC Liefering', 'LIE', 'Salzburg', 'Untersberg-Arena', 4128),
    ('Rapid Wien II', 'RAPB', 'Vienna', 'Allianz Stadion', 28345),
    ('Sturm Graz II', 'STGB', 'Graz', 'Merkur Arena', 16364),
    ('Austria Wien II', 'AWIB', 'Vienna', 'Generali Arena', 17656),
]

## Reserve abbr -> senior abbr within Austria. The seed resolves the senior id;
## the season refuses a reserve side a promotion place and bars them from the
## ÖFB-Cup.
RESERVE_OF = {
    'LIE': 'RBS',
    'RAPB': 'RAP',
    'STGB': 'STU',
    'AWIB': 'AWI',
}

## ESPN `aut.1` display names -> the seed's club names.
ESPN_ALIASES = {
    'Rapid Vienna': 'Rapid Wien',
    'Austria Vienna': 'Austria Wien',
    'RB Salzburg': 'Red Bull Salzburg',
    'SK Sturm Graz': 'Sturm Graz',
    'LASK Linz': 'LASK',
    'SV Josko Ried': 'SV Ried',
    'SC Rheindorf Altach': 'Rheindorf Altach',
    'WSG Swarovski Tirol': 'WSG Tirol',
    'Wolfsberger': 'Wolfsberger AC',
}

## The 40 Regionalliga and Landesliga clubs that fill the ÖFB-Cup's first round
## with the Bundesliga and the eligible 2. Liga clubs. The seed ships no third
## tier, so each is an identity and a rating band only; the same senior stubs
## refill the 2. Liga's closed floor. Tiers: 3 (Regionalliga Ost, Mitte, West)
## and 4 (Landesliga), split east (north) and centre/west (south).
AUSTRIAN_STUBS = [
    ('SC Wiener Neustadt', 'WNS', 'Wiener Neustadt', 3, 'north', 62),
    ('Wiener Sport-Club', 'WSC', 'Vienna', 3, 'north', 61),
    ('FCM Traiskirchen', 'TRA', 'Traiskirchen', 3, 'north', 61),
    ('SV Leobendorf', 'LEB', 'Leobendorf', 3, 'north', 60),
    ('SC Neusiedl am See', 'NEU', 'Neusiedl am See', 3, 'north', 60),
    ('ASK-BSC Bruck/Leitha', 'BRU', 'Bruck an der Leitha', 3, 'north', 59),
    ('Wiener Viktoria', 'WVI', 'Vienna', 3, 'north', 59),
    ('SV Schwechat', 'SCH', 'Schwechat', 3, 'north', 59),
    ('FC Marchfeld Donauauen', 'MAR', 'Mannsdorf', 3, 'north', 58),
    ('SC Mauerwerk', 'MAU', 'Vienna', 3, 'north', 58),
    ('SV Stripfing', 'STR', 'Stripfing', 3, 'north', 60),
    ('ASV Draßburg', 'DRA', 'Draßburg', 3, 'north', 58),
    ('SV Oberwart', 'OBW', 'Oberwart', 4, 'north', 55),
    ('SC Austria Klagenfurt', 'KLA', 'Klagenfurt', 3, 'south', 62),
    ('SV Lafnitz', 'LAF', 'Lafnitz', 3, 'south', 61),
    ('SC Weiz', 'WEI', 'Weiz', 3, 'south', 59),
    ('Union Gurten', 'GUR', 'Gurten', 3, 'south', 59),
    ('ASKÖ Oedt', 'OED', 'Traun', 3, 'south', 58),
    ('SV Wallern', 'WAL', 'Wallern', 3, 'south', 58),
    ('FC Gleisdorf 09', 'GLE', 'Gleisdorf', 3, 'south', 58),
    ('TuS Bad Gleichenberg', 'BGL', 'Bad Gleichenberg', 3, 'south', 57),
    ('ATSV Wolfsberg', 'ATW', 'Wolfsberg', 3, 'south', 57),
    ('SAK Klagenfurt', 'SAK', 'Klagenfurt', 3, 'south', 58),
    ('SV Spittal/Drau', 'SPI', 'Spittal an der Drau', 3, 'south', 57),
    ('FC Wels', 'FCW', 'Wels', 3, 'south', 58),
    ('SV Treibach', 'TRE', 'Treibach', 3, 'south', 57),
    ('Vorwärts Steyr', 'STE', 'Steyr', 3, 'south', 60),
    ('SV Wals-Grünau', 'WGR', 'Wals-Siezenheim', 3, 'south', 58),
    ('SV Grödig', 'GRO', 'Grödig', 3, 'south', 59),
    ('USK Anif', 'ANI', 'Anif', 3, 'south', 58),
    ('Salzburger AK 1914', 'S14', 'Salzburg', 3, 'south', 58),
    ('SC Kitzbühel', 'KIT', 'Kitzbühel', 3, 'south', 57),
    ('SV Kufstein', 'KUF', 'Kufstein', 3, 'south', 57),
    ('FC Dornbirn 1913', 'DOR', 'Dornbirn', 3, 'south', 60),
    ('SC Schwaz', 'SWZ', 'Schwaz', 3, 'south', 58),
    ('FC Wacker Innsbruck', 'FWI', 'Innsbruck', 3, 'south', 61),
    ('FC Lustenau 07', 'FCL', 'Lustenau', 3, 'south', 57),
    ('SV Seekirchen', 'SEE', 'Seekirchen', 3, 'south', 57),
    ('SC Imst', 'IMS', 'Imst', 4, 'south', 55),
    ('SV Bischofshofen', 'BIS', 'Bischofshofen', 4, 'south', 55),
]
