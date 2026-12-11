"""Scottish lower-tier cup stubs for the seed.

The Scottish Premiership (`SPL`) and Championship (`SCH`) ship real clubs from
ESPN (`sco.1` / `sco.2`). The two domestic cups need the tiers below the
Championship for their staggered pools, so this module carries the 30 authored
lower-tier identities the seed mints as cup stubs: 10 League One (tier 3), 10
League Two (tier 4) and 10 Highland / Lowland (tier 5). The Scottish League Cup
reuses five of the tier-3 rows, so the two cups share one stub pool and never
mint a duplicate club.

A row is (display name, abbreviation, city, tier, region, rating band). Squads
are synthesised by `tools/seed/pl_snapshot.py`, never licensed, exactly as the
Belgian, Portuguese and Spanish lower tiers.
"""

SCOTTISH_STUBS = [
    ('Alloa Athletic', 'ALL', 'Alloa', 3, 'north', 60),
    ('Annan Athletic', 'ANN', 'Annan', 3, 'south', 59),
    ('Cove Rangers', 'COV', 'Aberdeen', 3, 'north', 60),
    ('Dumbarton', 'DUM', 'Dumbarton', 3, 'south', 58),
    ('East Fife', 'EFI', 'Methil', 3, 'south', 58),
    ('Edinburgh City', 'EDI', 'Edinburgh', 3, 'south', 57),
    ('Kelty Hearts', 'KEL', 'Kelty', 3, 'south', 58),
    ('Montrose', 'MON', 'Montrose', 3, 'north', 58),
    ('Queen of the South', 'QOS', 'Dumfries', 3, 'south', 59),
    ('Hamilton Academical', 'HAM', 'Hamilton', 3, 'south', 57),
    ('Bonnyrigg Rose', 'BON', 'Bonnyrigg', 4, 'south', 55),
    ('Brechin City', 'BRE', 'Brechin', 4, 'north', 54),
    ('Clyde', 'CLY', 'Cumbernauld', 4, 'south', 55),
    ('East Kilbride', 'EKB', 'East Kilbride', 4, 'south', 55),
    ('Elgin City', 'ELG', 'Elgin', 4, 'north', 54),
    ('Forfar Athletic', 'FOR', 'Forfar', 4, 'north', 54),
    ('Peterhead', 'PET', 'Peterhead', 4, 'north', 55),
    ('Stirling Albion', 'STI', 'Stirling', 4, 'south', 54),
    ('Stranraer', 'STR', 'Stranraer', 4, 'south', 53),
    ('The Spartans', 'SPA', 'Edinburgh', 4, 'south', 54),
    ('Brora Rangers', 'BRO', 'Brora', 5, 'north', 52),
    ('Buckie Thistle', 'BUC', 'Buckie', 5, 'north', 51),
    ('Formartine United', 'FRM', 'Ellon', 5, 'north', 52),
    ('Fraserburgh', 'FRA', 'Fraserburgh', 5, 'north', 51),
    ('Huntly', 'HUN', 'Huntly', 5, 'north', 50),
    ("Bo'ness United", 'BNU', "Bo'ness", 5, 'south', 51),
    ('Civil Service Strollers', 'CSS', 'Edinburgh', 5, 'south', 50),
    ('East Stirlingshire', 'ESF', 'Falkirk', 5, 'south', 51),
    ('Tranent Juniors', 'TRA', 'Tranent', 5, 'south', 50),
    ('University of Stirling', 'UOS', 'Stirling', 5, 'south', 50),
]
