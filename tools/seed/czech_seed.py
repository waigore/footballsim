"""Czech Chance Liga / Chance Národní Liga identities for the seed.

ESPN publishes `cze.1` but no usable second-tier feed for this window, so both
tiers ship from a curated 2026/27 snapshot (the owner-approved fallback on
#1892): a row is (display name, abbr, city, stadium, capacity). Chance Liga is
the agreed 16-club field; Chance Národní Liga is the unified 16-club division
with Slavia Prague B and Baník Ostrava B linked by `reserve_of`. Squads are
synthesised by `tools/seed/pl_snapshot.py`, never licensed, exactly as the
Belgian, Portuguese and Turkish lower tiers. Big-three identities match
`data/fc_sheet.csv` club names so a later ratings pass can map cards.
"""

CZ1 = [
    ('Slavia Prague', 'SLA', 'Prague', 'Fortuna Arena', 19370),
    ('Sparta Prague', 'SPA', 'Prague', 'epet ARENA', 18996),
    ('Viktoria Plzeň', 'PLZ', 'Plzeň', 'Doosan Arena', 11700),
    ('Baník Ostrava', 'OST', 'Ostrava', 'Městský stadion', 15123),
    ('Slovan Liberec', 'LIB', 'Liberec', 'Stadion u Nisy', 9900),
    ('Sigma Olomouc', 'OLM', 'Olomouc', 'Andrův stadion', 12486),
    ('Jablonec', 'JAB', 'Jablonec nad Nisou', 'Stadion Střelnice', 6108),
    ('Hradec Králové', 'HRA', 'Hradec Králové', 'Malšovická aréna', 9300),
    ('Bohemians 1905', 'BOH', 'Prague', 'Ďolíček', 6300),
    ('Mladá Boleslav', 'MLB', 'Mladá Boleslav', 'Lokotrans Aréna', 5000),
    ('Teplice', 'TEP', 'Teplice', 'Na Stínadlech', 18221),
    ('Slovácko', 'SLO', 'Uherské Hradiště', 'Městský fotbalový stadion Miroslava Valenty', 8000),
    ('Pardubice', 'PAR', 'Pardubice', 'CFIG Arena', 4620),
    ('Zlín', 'ZLN', 'Zlín', 'Stadion Letná', 5898),
    ('Zbrojovka Brno', 'BRN', 'Brno', 'Srbská', 12550),
    ('Artis Brno', 'ART', 'Brno', 'Stadion Za Lužánkami', 12000),
]

CZ2 = [
    ('Dukla Prague', 'DUK', 'Prague', 'Stadion Juliska', 8150),
    ('Dynamo České Budějovice', 'CEB', 'České Budějovice', 'Střelecký ostrov', 6681),
    ('SFC Opava', 'OPA', 'Opava', 'Stadion v Městských sadech', 7738),
    ('FC SILON Táborsko', 'TAB', 'Sezimovo Ústí', 'Kvapilova', 2500),
    ('MFK Chrudim', 'CHR', 'Chrudim', 'Za Vodojemem', 2500),
    ('FK Viagem Příbram', 'PRI', 'Příbram', 'Na Litavce', 9100),
    ('SK Líšeň', 'LIS', 'Brno', 'Stadion SK Líšeň', 2000),
    ('FC Vysočina Jihlava', 'JIH', 'Jihlava', 'Stadion v Jiráskově ulici', 4155),
    ('1. SK Prostějov', 'PRO', 'Prostějov', 'Stadion Za Místním nádražím', 3500),
    ('FC Sellier & Bellot Vlašim', 'VLA', 'Vlašim', 'Stadion Kollárova', 3000),
    ('FK Viktoria Žižkov', 'ZIZ', 'Prague', 'FK Viktoria Stadion', 5600),
    ('Hanácká Slavia Kroměříž', 'KRO', 'Kroměříž', 'Stadion SK Hanácká Slavia', 2500),
    ('FK Ústí nad Labem', 'UST', 'Ústí nad Labem', 'Městský stadion', 4000),
    ('FK Varnsdorf', 'VAR', 'Varnsdorf', 'Městský stadion v Kotlině', 5000),
    ('Slavia Prague B', 'SLAB', 'Prague', 'Fortuna Arena', 19370),
    ('Baník Ostrava B', 'OSTB', 'Ostrava', 'Městský stadion', 15123),
]

## Reserve abbr -> senior abbr within Czechia. The seed resolves the senior id;
## the season refuses a reserve side a promotion or barrage place and bars them
## from the MOL Cup.
RESERVE_OF = {
    'SLAB': 'SLA',
    'OSTB': 'OST',
}

## The 18 lower-tier clubs that fill the MOL Cup's opening round. The seed ships
## no ČFL / MSFL, so each is an identity and a rating band only. Tiers: 3
## (ČFL/MSFL) through 5 (regional), split Bohemia (north) and Moravia (south).
CZECH_STUBS = [
    ('FK Příbram B', 'PRIB', 'Příbram', 3, 'north', 62),
    ('SK Zápy', 'ZAP', 'Zápy', 3, 'north', 61),
    ('FK Chlumec nad Cidlinou', 'CHL', 'Chlumec nad Cidlinou', 3, 'north', 61),
    ('FK Admira Prague', 'ADM', 'Prague', 3, 'north', 60),
    ('TJ Jiskra Domažlice', 'DOM', 'Domažlice', 3, 'north', 60),
    ('FK Přepeře', 'PRE', 'Přepeře', 3, 'north', 59),
    ('SK Benešov', 'BEN', 'Benešov', 4, 'north', 58),
    ('FC Písek', 'PIK', 'Písek', 4, 'north', 58),
    ('TJ Sokol Živanice', 'ZIV', 'Živanice', 4, 'north', 57),
    ('1. FC Slovácko B', 'SLOB', 'Uherské Hradiště', 3, 'south', 61),
    ('FC Zbrojovka Brno B', 'BRNB', 'Brno', 3, 'south', 60),
    ('1. SC Znojmo FK', 'ZNO', 'Znojmo', 3, 'south', 59),
    ('SFK Vrchovina', 'VRC', 'Nové Město na Moravě', 4, 'south', 58),
    ('FK Blansko', 'BLA', 'Blansko', 4, 'south', 57),
    ('TJ Sokol Lanžhot', 'LAN', 'Lanžhot', 4, 'south', 56),
    ('SK Uničov', 'UNI', 'Uničov', 4, 'south', 56),
    ('FK Hodonín', 'HOD', 'Hodonín', 5, 'south', 54),
    ('TJ Tatran Bohunice', 'BOH2', 'Brno', 5, 'south', 53),
]
