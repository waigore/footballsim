"""Polish Ekstraklasa / I liga identities for the seed.

ESPN publishes `pol.1` (the 2026/27 Ekstraklasa field, table and squads) but no
second-tier feed, so Ekstraklasa prefers ESPN and falls back to these rows, and
I liga (`PL1`) ships from a curated 2026/27 snapshot (#1902): a row is
(display name, abbr, city, stadium, capacity). Both tiers are 18-club double
round-robins with no reserve B-teams. Lower-tier squads are synthesised by
`tools/seed/pl_snapshot.py`, never licensed. Ekstraklasa names match the UEFA
entrant list so the five `POL` stubs resolve to real clubs, and `CLUB_ALIASES`
maps them onto `data/fc_sheet.csv` for the ratings pass.
"""

EKS = [
    ('Lech Poznań', 'LPO', 'Poznań', 'Enea Stadion', 42837),
    ('Górnik Zabrze', 'GOR', 'Zabrze', 'Arena Zabrze', 24563),
    ('Jagiellonia Białystok', 'JAG', 'Białystok', 'Chorten Arena', 22372),
    ('Raków Częstochowa', 'RAK', 'Częstochowa', 'zondacrypto Arena', 5500),
    ('GKS Katowice', 'GKS', 'Katowice', 'Arena Katowice', 15048),
    ('Legia Warsaw', 'LEG', 'Warsaw', 'Stadion Wojska Polskiego', 31103),
    ('Pogoń Szczecin', 'POG', 'Szczecin', 'Stadion im. Floriana Krygiera', 21163),
    ('Cracovia', 'CRA', 'Kraków', 'Stadion im. Józefa Piłsudskiego', 15114),
    ('Widzew Łódź', 'WID', 'Łódź', 'Serce Łodzi', 18018),
    ('Motor Lublin', 'MOT', 'Lublin', 'Motor Lublin Arena', 15247),
    ('Piast Gliwice', 'PIA', 'Gliwice', 'Stadion im. Piotra Wieczorka', 9913),
    ('Korona Kielce', 'KOR', 'Kielce', 'Exbud Arena', 15550),
    ('Zagłębie Lubin', 'ZAG', 'Lubin', 'KGHM Zagłębie Arena', 16086),
    ('Radomiak Radom', 'RAD', 'Radom', 'Stadion im. Braci Czachorów', 8840),
    ('Śląsk Wrocław', 'SLA', 'Wrocław', 'Tarczyński Arena', 42771),
    ('Wisła Kraków', 'WIS', 'Kraków', 'Stadion im. Henryka Reymana', 33326),
    ('Wisła Płock', 'WPL', 'Płock', 'Orlen Stadion', 15004),
    ('Wieczysta Kraków', 'WIE', 'Kraków', 'Stadion Miejski w Krakowie', 33326),
]

PL1 = [
    ('Arka Gdynia', 'ARK', 'Gdynia', 'Stadion Miejski w Gdyni', 15139),
    ('Bruk-Bet Termalica Nieciecza', 'BBT', 'Nieciecza', 'Stadion Sportowy Bruk-Bet Termalica', 4666),
    ('Lechia Gdańsk', 'LGD', 'Gdańsk', 'Polsat Plus Arena Gdańsk', 41620),
    ('Stal Mielec', 'STM', 'Mielec', 'Stadion Miejski w Mielcu', 6864),
    ('Puszcza Niepołomice', 'PUS', 'Niepołomice', 'Stadion Miejski w Niepołomicach', 2118),
    ('ŁKS Łódź', 'LKS', 'Łódź', 'Stadion Króla', 18029),
    ('Ruch Chorzów', 'RCH', 'Chorzów', 'Stadion Śląski', 54378),
    ('Miedź Legnica', 'MIE', 'Legnica', 'Stadion im. Orła Białego', 6194),
    ('Polonia Warsaw', 'PWW', 'Warsaw', 'Stadion im. gen. Kazimierza Sosnkowskiego', 7150),
    ('GKS Tychy', 'TYC', 'Tychy', 'Stadion Miejski w Tychach', 15150),
    ('Górnik Łęczna', 'GLE', 'Łęczna', 'Stadion Górnika Łęczna', 7464),
    ('Stal Rzeszów', 'STR', 'Rzeszów', 'Stadion Miejski Stal', 11547),
    ('Znicz Pruszków', 'ZNI', 'Pruszków', 'Stadion Znicza Pruszków', 2097),
    ('Odra Opole', 'ODR', 'Opole', 'Stadion Opolski', 11600),
    ('Chrobry Głogów', 'CHR', 'Głogów', 'Stadion GOS', 2817),
    ('Warta Poznań', 'WAR', 'Poznań', 'Stadion Dyskobolii', 5383),
    ('Kotwica Kołobrzeg', 'KOT', 'Kołobrzeg', 'Stadion im. Sebastiana Karpiniuka', 3014),
    ('Pogoń Siedlce', 'PSI', 'Siedlce', 'Stadion ROSRRiT', 2901),
]

## ESPN `pol.1` display names -> the seed's club names.
ESPN_ALIASES = {
    'Legia Warszawa': 'Legia Warsaw',
    'KS Cracovia': 'Cracovia',
    'MKS Cracovia': 'Cracovia',
    'KGHM Zagłębie Lubin': 'Zagłębie Lubin',
    'WKS Śląsk Wrocław': 'Śląsk Wrocław',
    'RTS Widzew Łódź': 'Widzew Łódź',
    'RKS Raków Częstochowa': 'Raków Częstochowa',
    'RKS Radomiak Radom': 'Radomiak Radom',
    'GKS Piast Gliwice': 'Piast Gliwice',
    'MKS Pogoń Szczecin': 'Pogoń Szczecin',
}

## The 28 II liga and III liga clubs that fill the Puchar Polski's 64-club
## first round alongside the 18 Ekstraklasa and 18 I liga clubs. The seed ships
## no third tier, so each is an identity and a rating band only; the same
## senior stubs refill I liga's closed floor. Tiers: 3 (II liga) and 4 (III
## liga), split north and south.
POLISH_STUBS = [
    ('Polonia Bytom', 'PBY', 'Bytom', 3, 'south', 62),
    ('Pogoń Grodzisk Mazowiecki', 'PGM', 'Grodzisk Mazowiecki', 3, 'north', 62),
    ('Chojniczanka Chojnice', 'CHO', 'Chojnice', 3, 'north', 61),
    ('KKS 1925 Kalisz', 'KAL', 'Kalisz', 3, 'north', 61),
    ('Hutnik Kraków', 'HUT', 'Kraków', 3, 'south', 61),
    ('Podbeskidzie Bielsko-Biała', 'PBB', 'Bielsko-Biała', 3, 'south', 61),
    ('Zagłębie Sosnowiec', 'ZSO', 'Sosnowiec', 3, 'south', 61),
    ('Resovia Rzeszów', 'RES', 'Rzeszów', 3, 'south', 60),
    ('Świt Szczecin', 'SWI', 'Szczecin', 3, 'north', 60),
    ('Rekord Bielsko-Biała', 'REK', 'Bielsko-Biała', 3, 'south', 59),
    ('Olimpia Grudziądz', 'OGR', 'Grudziądz', 3, 'north', 60),
    ('GKS Jastrzębie', 'JAS', 'Jastrzębie-Zdrój', 3, 'south', 59),
    ('Wisła Puławy', 'WPU', 'Puławy', 3, 'south', 59),
    ('Skra Częstochowa', 'SKR', 'Częstochowa', 3, 'south', 59),
    ('Olimpia Elbląg', 'OEL', 'Elbląg', 3, 'north', 58),
    ('Sandecja Nowy Sącz', 'SAN', 'Nowy Sącz', 3, 'south', 60),
    ('Stomil Olsztyn', 'STO', 'Olsztyn', 3, 'north', 59),
    ('GKS Bełchatów', 'BEL', 'Bełchatów', 3, 'north', 58),
    ('Unia Skierniewice', 'UNI', 'Skierniewice', 4, 'north', 57),
    ('Sokół Kleczew', 'SOK', 'Kleczew', 4, 'north', 57),
    ('Zawisza Bydgoszcz', 'ZAW', 'Bydgoszcz', 4, 'north', 58),
    ('Elana Toruń', 'ELA', 'Toruń', 4, 'north', 57),
    ('Błękitni Stargard', 'BLE', 'Stargard', 4, 'north', 57),
    ('Avia Świdnik', 'AVI', 'Świdnik', 4, 'south', 57),
    ('Siarka Tarnobrzeg', 'SIA', 'Tarnobrzeg', 4, 'south', 57),
    ('KSZO 1929 Ostrowiec', 'KSZ', 'Ostrowiec Świętokrzyski', 4, 'south', 56),
    ('Podhale Nowy Targ', 'PNT', 'Nowy Targ', 4, 'south', 56),
    ('MKS Kluczbork', 'KLU', 'Kluczbork', 4, 'south', 56),
]
