"""Liga Portugal 2 club identities, reserve links and cup stubs for the seed.

ESPN publishes `por.1` but no `por.2`, so the second tier ships from a curated
2026/27 snapshot (the owner-approved alternate source, #1365): a row is
(display name, abbr, city, stadium, capacity). The 18 clubs are the real
Liga Portugal 2 identities; Benfica B and Porto B are the two reserve sides and
their `reserve_of` links are the senior clubs in LP1. Squads are synthesised by
`tools/seed/pl_snapshot.py`, never licensed, exactly as the Spanish lower tiers.
"""

LP2 = [
    ('Academico de Viseu', 'ACV', 'Viseu', 'Estadio Municipal do Fontelo', 6912),
    ('Benfica B', 'SLBB', 'Seixal', 'Benfica Campus', 2644),
    ('Academica de Coimbra', 'ACC', 'Coimbra', 'Estadio Cidade de Coimbra', 30210),
    ('Chaves', 'CHA', 'Chaves', 'Estadio Municipal Eng. Manuel Branco Teixeira', 8400),
    ('Farense', 'FAR', 'Faro', 'Estadio de Sao Luis', 7000),
    ('Feirense', 'FEI', 'Santa Maria da Feira', 'Estadio Marcolino Castro', 5401),
    ('Felgueiras', 'FEL', 'Felgueiras', 'Estadio Dr. Machado de Matos', 7540),
    ('Leixoes', 'LEX', 'Matosinhos', 'Estadio do Mar', 6000),
    ('Lusitania Lourosa', 'LUS', 'Lourosa', 'Estadio do Lusitania de Lourosa FC', 4900),
    ('Maritimo', 'MAR', 'Funchal', 'Estadio do Maritimo', 10600),
    ('Oliveirense', 'OLI', 'Oliveira de Azemeis', 'Estadio Carlos Osorio', 4000),
    ('Pacos de Ferreira', 'PDF', 'Pacos de Ferreira', 'Estadio Capital do Movel', 9076),
    ('Penafiel', 'PEN', 'Penafiel', 'Estadio Municipal 25 de Abril', 5230),
    ('Portimonense', 'PTM', 'Portimao', 'Estadio Municipal de Portimao', 5050),
    ('Porto B', 'FCPB', 'Porto', 'Estadio Luis Filipe Menezes', 3800),
    ('Torreense', 'TOR', 'Torres Vedras', 'Estadio Manuel Marques', 2431),
    ('Uniao de Leiria', 'UDL', 'Leiria', 'Estadio Dr. Magalhaes Pessoa', 23888),
    ('Vizela', 'VIZ', 'Vizela', 'Estadio do Futebol Clube de Vizela', 6000),
]

## Reserve abbr -> senior abbr within Portugal. The seed resolves the senior id;
## the season refuses a reserve side a promotion or play-off place.
RESERVE_OF = {
    'SLBB': 'SLB',
    'FCPB': 'FCP',
}

## The 25 lower-tier clubs that fill the Taca de Portugal's opening rounds. The
## seed ships no Portuguese third tier, so each is an identity and a rating band
## only: 24 enter round one (12 ties) and one joins round two to keep the pool
## even. Tiers: 3 (Liga 3) through 6 (district), split across the country.
PORTUGUESE_STUBS = [
    ('Varzim', 'VAR', 'Povoa de Varzim', 3, 'north', 63),
    ('Belenenses', 'BEL', 'Lisbon', 3, 'south', 63),
    ('Sporting Covilha', 'SCO', 'Covilha', 3, 'north', 62),
    ('Alverca', 'ALV', 'Alverca', 3, 'south', 62),
    ('Mafra', 'MAF', 'Mafra', 3, 'south', 62),
    ('Amarante', 'AMA', 'Amarante', 3, 'north', 61),
    ('Sanjoanense', 'SJO', 'Sao Joao da Madeira', 3, 'north', 60),
    ('Anadia', 'ANA', 'Anadia', 3, 'north', 60),
    ('Caldas', 'CAL', 'Caldas da Rainha', 3, 'south', 60),
    ('Oliveira do Hospital', 'ODH', 'Oliveira do Hospital', 3, 'north', 59),
    ('Trofense', 'TRO', 'Trofa', 4, 'north', 58),
    ('Fafe', 'FAF', 'Fafe', 4, 'north', 58),
    ('Lusitania FC', 'LFC', 'Lisbon', 4, 'south', 57),
    ('Real Sport Clube', 'RSC', 'Queluz', 4, 'south', 57),
    ('Pero Pinheiro', 'PPI', 'Sintra', 4, 'south', 56),
    ('Sintrense', 'SIN', 'Sintra', 4, 'south', 56),
    ('Moncarapachense', 'MON', 'Moncarapacho', 4, 'south', 55),
    ('Arouca B', 'ARC', 'Arouca', 4, 'north', 55),
    ('Vitoria B', 'VSCB', 'Guimaraes', 4, 'north', 55),
    ('Braga B', 'SCBB', 'Braga', 4, 'north', 55),
    ('Vitória de Setubal', 'VSE', 'Setubal', 5, 'south', 54),
    ('Aves', 'AVS', 'Vila das Aves', 5, 'north', 53),
    ('Salgueiros', 'SAL', 'Porto', 5, 'north', 52),
    ('Campomaiorense', 'CAM', 'Campo Maior', 6, 'south', 50),
    ('Freamunde', 'FRE', 'Freamunde', 6, 'north', 50),
]
