"""Greek Super League 1 / 2 identities, reserve links and cup stubs for the seed.

ESPN publishes `gre.1` but the lower tier has no usable feed for this window, so
both tiers ship from a curated 2026/27 snapshot (the owner-approved fallback on
#1886): a row is (display name, abbr, city, stadium, capacity). Super League 1
is the agreed 14-club field; Super League 2 is the unified 16-club division with
PAOK B, Olympiacos B and Asteras Tripolis B linked by `reserve_of`. Squads are
synthesised by `tools/seed/pl_snapshot.py`, never licensed, exactly as the
Turkish, Belgian and Portuguese lower tiers. The Big Four identities also match
`data/fc_sheet.csv` club names so a later ratings pass can map cards.
"""

GSL = [
    ('Olympiacos', 'OLY', 'Piraeus', 'Georgios Karaiskakis Stadium', 33296),
    ('AEK Athens', 'AEK', 'Athens', 'OPAP Arena', 32500),
    ('PAOK', 'PAOK', 'Thessaloniki', 'Toumba Stadium', 28703),
    ('Panathinaikos', 'PAO', 'Athens', 'Apostolos Nikolaidis Stadium', 16003),
    ('Aris', 'ARI', 'Thessaloniki', 'Kleanthis Vikelidis Stadium', 22800),
    ('OFI Crete', 'OFI', 'Heraklion', 'Theodoros Vardinogiannis Stadium', 9088),
    ('Asteras Tripolis', 'AST', 'Tripoli', 'Theodoros Kolokotronis Stadium', 7500),
    ('Atromitos', 'ATR', 'Athens', 'Peristeri Stadium', 8939),
    ('Levadiakos', 'LEV', 'Livadeia', 'Levadia Municipal Stadium', 5500),
    ('Volos NFC', 'VOL', 'Volos', 'Panthessaliko Stadium', 22200),
    ('Panaitolikos', 'PAN', 'Agrinio', 'Panetolikos Stadium', 7000),
    ('Kifisia', 'KIF', 'Kifisia', 'Municipal Stadium of Kifisia', 1500),
    ('Iraklis 1908', 'IRA', 'Thessaloniki', 'Kaftanzoglio Stadium', 27770),
    ('Kalamata', 'KAL', 'Kalamata', 'Kalamata Municipal Stadium', 4500),
]

GSL2 = [
    ('PAS Giannina', 'PAS', 'Ioannina', 'Zosimades Stadium', 7500),
    ('Athens Kallithea', 'KTH', 'Athens', 'Grigoris Lambrakis Stadium', 6000),
    ('Niki Volos', 'NIK', 'Volos', 'Panthessaliko Stadium', 22200),
    ('Egaleo', 'EGA', 'Athens', 'Stavros Mavrothalassitis Stadium', 8000),
    ('Ilioupoli', 'ILI', 'Athens', 'Ilioupoli Municipal Stadium', 2000),
    ('Chania', 'CHA', 'Chania', 'Perivolia Municipal Stadium', 3000),
    ('Kampaniakos', 'KAM', 'Thessaloniki', 'Kampaniakos Stadium', 2000),
    ('Diagoras', 'DIA', 'Rhodes', 'Diagoras Stadium', 3700),
    ('Anagennisi Karditsa', 'ANK', 'Karditsa', 'Municipal Stadium of Karditsa', 9000),
    ('Panachaiki', 'PCH', 'Patras', 'Kostas Davourlis Stadium', 11321),
    ('Makedonikos', 'MAK', 'Thessaloniki', 'Makedonikos Stadium', 8000),
    ('PAOK B', 'PAOKB', 'Thessaloniki', 'Toumba Stadium', 28703),
    ('Olympiacos B', 'OLYB', 'Piraeus', 'Georgios Karaiskakis Stadium', 33296),
    ('Asteras Tripolis B', 'ASTB', 'Tripoli', 'Theodoros Kolokotronis Stadium', 7500),
    ('AEL', 'AEL', 'Larissa', 'AEL FC Arena', 16118),
    ('Panionios', 'PIO', 'Athens', 'Nea Smyrni Stadium', 11300),
]

## Reserve abbr -> senior abbr within Greece. The seed resolves the senior id;
## the season refuses a reserve side a promotion place and bars them from the cup.
RESERVE_OF = {
    'PAOKB': 'PAOK',
    'OLYB': 'OLY',
    'ASTB': 'AST',
}

## The 23 lower-tier clubs that fill the Greek Football Cup's opening round.
## The seed ships no Gamma Ethniki, so each is an identity and a rating band
## only. Tiers: 3 (Gamma Ethniki) through 5 (regional), split north and south.
GREEK_STUBS = [
    ('Apollon Smyrnis', 'APS', 'Athens', 3, 'south', 62),
    ('Ionikos', 'ION', 'Athens', 3, 'south', 61),
    ('Veria', 'VER', 'Veria', 3, 'north', 61),
    ('Doxa Dramas', 'DOX', 'Drama', 3, 'north', 60),
    ('Ethnikos Piraeus', 'ETH', 'Piraeus', 3, 'south', 60),
    ('Kavala', 'KAV', 'Kavala', 3, 'north', 59),
    ('Trikala', 'TRI', 'Trikala', 3, 'north', 59),
    ('Panserraikos', 'PSE', 'Serres', 3, 'north', 58),
    ('Olympiacos Volos', 'OLV', 'Volos', 4, 'north', 58),
    ('Panthrakikos', 'PTH', 'Komotini', 4, 'north', 57),
    ('Ergotelis', 'ERG', 'Heraklion', 4, 'south', 57),
    ('Platanias', 'PLA', 'Chania', 4, 'south', 56),
    ('AO Kerkyra', 'KER', 'Corfu', 4, 'north', 56),
    ('Aiginiakos', 'AIG', 'Aiginio', 4, 'north', 55),
    ('Thermaikos', 'THE', 'Thessaloniki', 4, 'north', 55),
    ('Episkopi', 'EPI', 'Rethymno', 5, 'south', 54),
    ('Irodotos', 'IRO', 'Heraklion', 5, 'south', 54),
    ('Atsalenios', 'ATS', 'Heraklion', 5, 'south', 53),
    ('Tilikratis', 'TIL', 'Lefkada', 5, 'south', 53),
    ('Anagennisi Epanomi', 'ANE', 'Thessaloniki', 5, 'north', 52),
    ('Pierikos', 'PIE', 'Katerini', 5, 'north', 52),
    ('Nestos Chrysoupoli', 'NES', 'Chrysoupoli', 5, 'north', 51),
    ('Fostiras', 'FOS', 'Athens', 5, 'south', 51),
]
