"""Norwegian Eliteserien / OBOS-ligaen identities and NM Cupen stubs for the seed.

Eliteserien prefers ESPN `nor.1` (squads, the completed 2026 table and its 240
fixtures) and falls back to these curated rows when ESPN is unavailable; ESPN
publishes no usable `nor.2`, so OBOS-ligaen always ships curated. A row is
(display name, abbr, city, stadium, capacity). Both leagues are the agreed
16-club fields on the March-November calendar year (#1907, DR-20261219-01), and
neither carries reserve B-teams. Squads outside ESPN are synthesised by
`tools/seed/pl_snapshot.py`, never licensed. Names match `data/fc_sheet.csv`
through `CLUB_ALIASES` so the ratings pass can map cards.
"""

ELS = [
    ('Bodø/Glimt', 'BOD', 'Bodø', 'Aspmyra Stadion', 8270),
    ('Viking', 'VIK', 'Stavanger', 'SR-Bank Arena', 15900),
    ('Rosenborg', 'ROS', 'Trondheim', 'Lerkendal Stadion', 21405),
    ('Lillestrøm', 'LSK', 'Lillestrøm', 'Åråsen Stadion', 11500),
    ('Tromsø', 'TRO', 'Tromsø', 'Romssa Arena', 6859),
    ('Molde', 'MOL', 'Molde', 'Aker Stadion', 11249),
    ('Brann', 'BRA', 'Bergen', 'Brann Stadion', 16750),
    ('Fredrikstad', 'FRE', 'Fredrikstad', 'Nye Fredrikstad Stadion', 12560),
    ('Sandefjord', 'SAN', 'Sandefjord', 'Release Arena', 6582),
    ('Sarpsborg 08', 'SAR', 'Sarpsborg', 'Sarpsborg Stadion', 8022),
    ('KFUM Oslo', 'KFU', 'Oslo', 'KFUM Arena', 3000),
    ('Vålerenga', 'VAL', 'Oslo', 'Intility Arena', 16556),
    ('Kristiansund BK', 'KBK', 'Kristiansund', 'Kristiansund Stadion', 4444),
    ('HamKam', 'HAM', 'Hamar', 'Briskeby Arena', 7800),
    ('Aalesund', 'AAL', 'Ålesund', 'Color Line Stadion', 10778),
    ('IK Start', 'STA', 'Kristiansand', 'Sparebanken Sør Arena', 14448),
]

OBO = [
    ('Strømsgodset', 'SIF', 'Drammen', 'Marienlyst Stadion', 8935),
    ('Haugesund', 'FKH', 'Haugesund', 'Haugesund Sparebank Arena', 8754),
    ('Bryne', 'BRY', 'Bryne', 'Bryne Stadion', 4000),
    ('Odd', 'ODD', 'Skien', 'Skagerak Arena', 11767),
    ('Kongsvinger', 'KIL', 'Kongsvinger', 'Gjemselund Stadion', 5800),
    ('Sogndal', 'SOG', 'Sogndal', 'Fosshaugane Campus', 5622),
    ('Lyn', 'LYN', 'Oslo', 'Bislett Stadion', 15400),
    ('Stabæk', 'STB', 'Bekkestua', 'Nadderud Stadion', 4938),
    ('Moss', 'MOS', 'Moss', 'Melløs Stadion', 6000),
    ('Ranheim', 'RAN', 'Trondheim', 'Extra Arena', 3000),
    ('Egersund', 'EGE', 'Egersund', 'Idrettsparken', 3000),
    ('Hødd', 'HOD', 'Ulsteinvik', 'Høddvoll Stadion', 4081),
    ('Åsane', 'ASA', 'Bergen', 'Åsane Arena', 3300),
    ('Raufoss', 'RAU', 'Raufoss', 'NAMMO Stadion', 3000),
    ('Sandnes Ulf', 'ULF', 'Sandnes', 'Øster Hus Arena', 6000),
    ('Tromsdalen', 'TUI', 'Tromsø', 'TUIL Arena', 3000),
]

## ESPN display name -> the seed's display name, where the two disagree.
ESPN_ALIASES = {
    'Bodo/Glimt': 'Bodø/Glimt',
    'Viking FK': 'Viking',
    'Lillestrom': 'Lillestrøm',
    'Tromso': 'Tromsø',
    'SK Brann': 'Brann',
    'Sarpsborg FK': 'Sarpsborg 08',
    'Hamarkameratene': 'HamKam',
}

## The 32 PostNord-ligaen and 3. divisjon clubs that fill the rest of the NM
## Cupen's all-in first round. The seed ships no playable third tier, so each is
## an identity and a rating band only: (name, abbr, city, tier, region, band).
NORWEGIAN_STUBS = [
    ('Skeid', 'SKE', 'Oslo', 3, 'south', 62),
    ('Mjøndalen', 'MJO', 'Mjøndalen', 3, 'south', 62),
    ('Jerv', 'JER', 'Grimstad', 3, 'south', 61),
    ('Arendal', 'ARE', 'Arendal', 3, 'south', 61),
    ('Fram Larvik', 'FRL', 'Larvik', 3, 'south', 60),
    ('Kjelsås', 'KJE', 'Oslo', 3, 'south', 60),
    ('Ullensaker/Kisa', 'ULK', 'Jessheim', 3, 'south', 60),
    ('Levanger', 'LEV', 'Levanger', 3, 'north', 60),
    ('Notodden', 'NOT', 'Notodden', 3, 'south', 59),
    ('Grorud', 'GRO', 'Oslo', 3, 'south', 59),
    ('Strømmen', 'STR', 'Strømmen', 3, 'south', 59),
    ('Hønefoss', 'HON', 'Hønefoss', 3, 'south', 59),
    ('Brattvåg', 'BRV', 'Brattvåg', 3, 'north', 59),
    ('Alta', 'ALT', 'Alta', 3, 'north', 59),
    ('Fyllingsdalen', 'FYL', 'Bergen', 3, 'north', 59),
    ('Junkeren', 'JUN', 'Bodø', 3, 'north', 58),
    ('Senja', 'SEN', 'Finnsnes', 3, 'north', 58),
    ('Florø', 'FLO', 'Florø', 3, 'north', 58),
    ('Vard Haugesund', 'VAR', 'Haugesund', 3, 'south', 58),
    ('Sotra', 'SOT', 'Straume', 3, 'north', 58),
    ('Asker', 'ASK', 'Asker', 3, 'south', 58),
    ('Træff', 'TRF', 'Molde', 3, 'north', 57),
    ('Eik Tønsberg', 'EIK', 'Tønsberg', 3, 'south', 57),
    ('Lokomotiv Oslo', 'LOK', 'Oslo', 3, 'south', 57),
    ('Ørn Horten', 'ORN', 'Horten', 3, 'south', 57),
    ('Follo', 'FOL', 'Ski', 3, 'south', 57),
    ('Pors', 'POR', 'Porsgrunn', 3, 'south', 57),
    ('Byåsen', 'BYA', 'Trondheim', 3, 'north', 57),
    ('Gjøvik-Lyn', 'GJL', 'Gjøvik', 4, 'south', 55),
    ('Stjørdals-Blink', 'SBL', 'Stjørdal', 4, 'north', 55),
    ('Nardo', 'NAR', 'Trondheim', 4, 'north', 54),
    ('Flekkerøy', 'FLE', 'Kristiansand', 4, 'south', 54),
]
