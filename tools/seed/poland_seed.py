"""Polish Ekstraklasa / I liga identities for the seed.

ESPN publishes no usable `pol.1` standings for the 2026/27 window, so both
tiers ship from a curated 2026/27 snapshot (#1902, DR-20261221-01): a row is
(display name, abbr, city, stadium, capacity). Ekstraklasa is the agreed
18-club field; its squads are read from `data/fc_sheet.csv` where the sheet
carries the club, and the unlisted clubs and every I liga side are synthesised
by `tools/seed/pl_snapshot.py`, never licensed. Neither tier carries a reserve
side. The five `POL` UEFA entrants (Lech Poznań, Górnik Zabrze, Jagiellonia
Białystok, Raków Częstochowa, GKS Katowice) are Ekstraklasa clubs, so the
stubs resolve to them.
"""

EKS = [
    ('Cracovia', 'CRA', 'Kraków', 'Stadion Cracovii', 15016),
    ('GKS Katowice', 'GKS', 'Katowice', 'Stadion Miejski', 6710),
    ('Górnik Zabrze', 'GOR', 'Zabrze', 'Stadion im. Ernesta Pohla', 24563),
    ('Jagiellonia Białystok', 'JAG', 'Białystok', 'Stadion Miejski', 22386),
    ('Korona Kielce', 'KOR', 'Kielce', 'Arena Kielce', 15550),
    ('Lech Poznań', 'LEC', 'Poznań', 'Stadion Miejski', 42837),
    ('Legia Warsaw', 'LEG', 'Warsaw', 'Stadion Miejski', 31006),
    ('Motor Lublin', 'MOT', 'Lublin', 'Arena Lublin', 15247),
    ('Piast Gliwice', 'PIA', 'Gliwice', 'Stadion Miejski', 9913),
    ('Pogoń Szczecin', 'POG', 'Szczecin', 'Stadion Miejski', 21000),
    ('Radomiak Radom', 'RAD', 'Radom', 'Stadion im. Braci Czachorów', 8760),
    ('Raków Częstochowa', 'RAK', 'Częstochowa', 'Stadion Miejski', 5500),
    ('Śląsk Wrocław', 'SLA', 'Wrocław', 'Stadion Wrocław', 42771),
    ('Widzew Łódź', 'WID', 'Łódź', 'Stadion im. Władysława Króla', 18027),
    ('Wieczysta Kraków', 'WIE', 'Kraków', 'Stadion Wieczystej', 2000),
    ('Wisła Kraków', 'WIS', 'Kraków', 'Stadion Miejski im. Henryka Reymana', 33326),
    ('Wisła Płock', 'WPL', 'Płock', 'Stadion im. Kazimierza Górskiego', 10978),
    ('Zagłębie Lubin', 'ZAG', 'Lubin', 'Stadion Miejski', 16086),
]

PL1 = [
    ('Arka Gdynia', 'ARK', 'Gdynia', 'Stadion Miejski', 15347),
    ('Bruk-Bet Termalica Nieciecza', 'NIE', 'Nieciecza', 'Stadion Bruk-Bet', 4666),
    ('Chrobry Głogów', 'CHO', 'Głogów', 'Stadion Chrobrego', 5904),
    ('GKS Tychy', 'TYC', 'Tychy', 'Stadion Miejski', 15200),
    ('Górnik Łęczna', 'LEN', 'Łęczna', 'Stadion Górnika', 7526),
    ('Kotwica Kołobrzeg', 'KOT', 'Kołobrzeg', 'Stadion Miejski', 3000),
    ('ŁKS Łódź', 'LKS', 'Łódź', 'Stadion Miejski', 18029),
    ('Miedź Legnica', 'MIE', 'Legnica', 'Stadion Miejski', 6244),
    ('Odra Opole', 'ODR', 'Opole', 'Stadion Odry', 4560),
    ('Pogoń Siedlce', 'PSI', 'Siedlce', 'Stadion Miejski', 2801),
    ('Polonia Warszawa', 'PWA', 'Warsaw', 'Stadion im. generała Sosnkowskiego', 4256),
    ('Ruch Chorzów', 'RUC', 'Chorzów', 'Stadion Miejski', 9300),
    ('Stal Rzeszów', 'STR', 'Rzeszów', 'Stadion Stali', 6000),
    ('Stal Stalowa Wola', 'SSW', 'Stalowa Wola', 'Stadion Miejski', 3700),
    ('Znicz Pruszków', 'ZNI', 'Pruszków', 'Stadion Znicza', 1970),
    ('Lechia Gdańsk', 'LGD', 'Gdańsk', 'Polsat Plus Arena', 43615),
    ('Warta Poznań', 'WAR', 'Poznań', 'Stadion przy Drodze Dębińskiej', 2000),
    ('Zagłębie Sosnowiec', 'ZSO', 'Sosnowiec', 'ArcelorMittal Park', 11600),
]

## The 28 II/III liga clubs that fill the Puchar Polski's first round beside
## the 18 Ekstraklasa and 18 I liga clubs. The seed ships no third tier, so
## each is an identity and a rating band only. Tiers: 3 (II liga) and 4
## (III liga), split north and south.
POLISH_STUBS = [
    ('Olimpia Grudziądz', 'OLG', 'Grudziądz', 3, 'north', 62),
    ('Zawisza Bydgoszcz', 'ZAW', 'Bydgoszcz', 3, 'north', 61),
    ('Chojniczanka Chojnice', 'CHJ', 'Chojnice', 3, 'north', 61),
    ('Wisła Puławy', 'WPU', 'Puławy', 3, 'north', 60),
    ('Legionovia Legionowo', 'LVN', 'Legionowo', 3, 'north', 60),
    ('KKS 1925 Kalisz', 'KLZ', 'Kalisz', 3, 'north', 59),
    ('Olimpia Elbląg', 'OLE', 'Elbląg', 3, 'north', 59),
    ('Stomil Olsztyn', 'STO', 'Olsztyn', 3, 'north', 59),
    ('Pogoń Grodzisk Mazowiecki', 'PGM', 'Grodzisk Mazowiecki', 3, 'north', 58),
    ('Radunia Stężyca', 'RST', 'Stężyca', 3, 'north', 58),
    ('Sokół Kleczew', 'SOC', 'Kleczew', 3, 'north', 58),
    ('Unia Skierniewice', 'UNS', 'Skierniewice', 4, 'north', 57),
    ('GKS Bełchatów', 'BEL', 'Bełchatów', 4, 'north', 57),
    ('Drutex-Bytovia Bytów', 'BYT', 'Bytów', 4, 'north', 56),
    ('Sandecja Nowy Sącz', 'SAN', 'Nowy Sącz', 3, 'south', 60),
    ('Hutnik Kraków', 'HUT', 'Kraków', 3, 'south', 60),
    ('Garbarnia Kraków', 'GAR', 'Kraków', 3, 'south', 59),
    ('Resovia Rzeszów', 'RES', 'Rzeszów', 3, 'south', 59),
    ('Polonia Bytom', 'PBY', 'Bytom', 3, 'south', 59),
    ('Skra Częstochowa', 'SKR', 'Częstochowa', 3, 'south', 59),
    ('GKS Jastrzębie', 'JAS', 'Jastrzębie-Zdrój', 3, 'south', 59),
    ('Stal Brzeg', 'STB', 'Brzeg', 3, 'south', 58),
    ('KSZO Ostrowiec Świętokrzyski', 'KSZ', 'Ostrowiec Świętokrzyski', 4, 'south', 57),
    ('Wisłoka Dębica', 'WDE', 'Dębica', 4, 'south', 57),
    ('Podhale Nowy Targ', 'POD', 'Nowy Targ', 4, 'south', 56),
    ('Unia Tarnów', 'UNT', 'Tarnów', 4, 'south', 56),
    ('Karpaty Krosno', 'KAR', 'Krosno', 4, 'south', 55),
    ('Przebój Wolbrom', 'PRZ', 'Wolbrom', 4, 'south', 55),
]
