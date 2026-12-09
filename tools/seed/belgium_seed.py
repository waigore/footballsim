"""Belgian Pro League and Challenger Pro League identities for the seed.

ESPN publishes no usable `bel.1` / `bel.2` feed for this window, so both tiers
ship from a curated 2026/27 snapshot (the owner-approved fallback on #1383): a
row is (display name, abbr, city, stadium, capacity). The 18 Pro League clubs
are the classic-season field; the Challenger Pro League house field is 16, and
the four U23 sides ship `reserve_of` against their Pro League seniors. Squads
are synthesised by `tools/seed/pl_snapshot.py`, never licensed, exactly as the
Portuguese and Spanish lower tiers.
"""

JP = [
    ('Anderlecht', 'AND', 'Brussels', 'Lotto Park', 21500),
    ('Club Brugge', 'CLU', 'Bruges', 'Jan Breydelstadion', 29062),
    ('Union Saint-Gilloise', 'USG', 'Brussels', 'Stade Joseph Marien', 9400),
    ('Genk', 'GNK', 'Genk', 'Cegeka Arena', 23718),
    ('Gent', 'GNT', 'Ghent', 'Ghelamco Arena', 20000),
    ('Antwerp', 'ANT', 'Antwerp', 'Bosuilstadion', 16144),
    ('Standard Liege', 'STA', 'Liege', 'Stade Maurice Dufrasne', 27670),
    ('Cercle Brugge', 'CER', 'Bruges', 'Jan Breydelstadion', 29062),
    ('Westerlo', 'WES', 'Westerlo', 'Het Kuipje', 8000),
    ('Mechelen', 'MEC', 'Mechelen', 'AFAS Stadion', 16672),
    ('Charleroi', 'CHA', 'Charleroi', 'Stade du Pays de Charleroi', 15000),
    ('OH Leuven', 'OHL', 'Leuven', 'Den Dreef', 10020),
    ('Sint-Truiden', 'STV', 'Sint-Truiden', 'Stayen', 14600),
    ('Dender', 'DEN', 'Denderleeuw', 'Van Roystadion', 6430),
    ('Zulte Waregem', 'ZUL', 'Waregem', 'Regenboogstadion', 12500),
    ('La Louviere', 'LLO', 'La Louviere', 'Stade du Tivoli', 12000),
    ('Kortrijk', 'KOR', 'Kortrijk', 'Guldensporenstadion', 9399),
    ('Lommel', 'LOM', 'Lommel', 'Soevereinstadion', 8000),
]

CPL = [
    ('Beveren', 'BEV', 'Beveren', 'Freethielstadion', 8000),
    ('Beerschot', 'BEE', 'Antwerp', 'Olympisch Stadion', 12771),
    ('Eupen', 'EUP', 'Eupen', 'Kehrwegstadion', 8363),
    ('RWDM', 'RWD', 'Brussels', 'Edmond Machtensstadion', 12400),
    ('Seraing', 'SER', 'Seraing', 'Stade du Pairay', 8164),
    ('Patro Eisden', 'PAT', 'Eisden', 'Patrostadion', 5500),
    ('Lokeren-Temse', 'LOK', 'Lokeren', 'Daknamstadion', 12000),
    ('Lierse', 'LIE', 'Lier', 'Herman Vanderpoortenstadion', 14538),
    ('Francs Borains', 'FBO', 'Boussu', 'Stade Robert Urbain', 6000),
    ('Olympic Charleroi', 'OCH', 'Charleroi', 'Stade de la Neuville', 5000),
    ('KMSK Deinze', 'DEI', 'Deinze', 'Dakota Arena', 5000),
    ('URSL Vise', 'VIS', 'Vise', "Stade de la Cite de l'Oie", 5000),
    ('Club NXT', 'CLN', 'Bruges', 'The Nest', 3000),
    ('Jong Genk', 'JGN', 'Genk', 'Leunenstadion', 3000),
    ('Jong KAA Gent', 'JGG', 'Ghent', 'Chillax Arena', 3000),
    ('RSCA Futures', 'RSA', 'Brussels', 'Centre National', 3000),
]

## U23 abbr -> senior abbr within Belgium. The season refuses a U23 side a
## promotion or play-off place, keeps it out of the Croky Cup, and removes it
## from the playable pyramid when its senior is relegated into its tier.
RESERVE_OF = {
    'CLN': 'CLU',
    'JGN': 'GNK',
    'JGG': 'GNT',
    'RSA': 'AND',
}

## The 18 lower-tier clubs that fill the Croky Cup's early professional round.
## The seed ships no Belgian national division, so each is an identity and a
## rating band only. Tiers: 3 (National Division) through 6 (provincial).
BELGIAN_STUBS = [
    ('Sporting Hasselt', 'HAS', 'Hasselt', 3, 'north', 62),
    ('KVV Thes Sport', 'THE', 'Tessenderlo', 3, 'north', 61),
    ('Hoogstraten VV', 'HOO', 'Hoogstraten', 3, 'north', 60),
    ('Rupel Boom', 'RUP', 'Boom', 3, 'north', 60),
    ('Dessel Sport', 'DES', 'Dessel', 3, 'north', 59),
    ('KVK Ninove', 'NIN', 'Ninove', 4, 'north', 58),
    ('Sparta Petegem', 'SPE', 'Petegem', 4, 'north', 57),
    ('KRC Gent', 'KRG', 'Ghent', 4, 'north', 57),
    ('ASV Geel', 'GEE', 'Geel', 4, 'north', 56),
    ('KVK Westhoek', 'WHO', 'Westrozebeke', 5, 'north', 55),
    ('SK Pepingen-Halle', 'PEP', 'Pepingen', 5, 'north', 54),
    ('Royale Union Hutoise', 'HUT', 'Huy', 4, 'south', 58),
    ('RFC Meux', 'MEU', 'Meux', 4, 'south', 57),
    ('RCS Vervietois', 'VER', 'Verviers', 4, 'south', 57),
    ('RFC Tournai', 'TOU', 'Tournai', 4, 'south', 56),
    ('RUS Rebecquoise', 'REB', 'Rebecq', 5, 'south', 55),
    ('RCS Brainois', 'BRA', "Braine-l'Alleud", 5, 'south', 54),
    ('RFC Wavre', 'WAV', 'Wavre', 6, 'south', 52),
]
