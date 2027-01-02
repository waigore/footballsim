"""AFC club competitions: East/West access and the frozen 2026/27 field.

The Asian counterpart to `conmebol_seed_data`. It is data, not code:
`tools/seed/pl_snapshot.py` imports it once to build the shipped seed and
nothing here runs at game time. The rules source of truth is the wiki page
"AFC Continental Competitions" (DR-20261223-02, container #2290).

Field math (every season):

- ACL Elite = 36 entrants. Preliminary stage (PS) = 8 (4 West + 4 East,
  single-leg ties); league stage (LS) = 32 = two zones of 14 direct + 2
  preliminary winners.
- ACL Two = 35 entrants. Preliminary stage (PS2) = 6 (4 West + 2 East);
  group stage (GS) = 32 = 25 direct (12 West + 13 East) + 4 ACL Elite
  preliminary losers + 3 preliminary winners.

The slot table is frozen at 2026/27. Each association fills its places from
one ordered list: every LS place first, then PS, then GS, then PS2. Japan,
South Korea and Australia ship playable leagues; the other 21 associations
enter 53 authored clubs (34 West, 19 East) in the same order every season.
"""

## The two zones. A West club never meets an East club before the ACL Elite
## quarter-finals or the ACL Two final.
ZONES = {
    "west": ["KSA", "UAE", "QAT", "IRN", "UZB", "IRQ", "JOR", "BHR", "OMA", "IND",
             "TKM", "KUW"],
    "east": ["JPN", "KOR", "THA", "CHN", "AUS", "MAS", "VIE", "SGP", "HKG", "CAM",
             "IDN", "PHI"],
}

## The AFC association rank the 2026/27 slot allocation was read from.
ASSOCIATION_RANK = {
    "KSA": 1, "JPN": 2, "KOR": 3, "UAE": 4, "QAT": 5, "IRN": 6, "THA": 7, "CHN": 8,
    "UZB": 9, "AUS": 10, "MAS": 11, "IRQ": 12, "JOR": 13, "VIE": 14, "SGP": 15,
    "BHR": 16, "OMA": 17, "IND": 18, "HKG": 19, "TKM": 20, "KUW": 21, "CAM": 23,
    "IDN": 25, "PHI": 27,
}

## The fixed 2026/27 slot table: LS and PS are ACL Elite, GS and PS2 ACL Two.
ACCESS = {
    "KSA": {"LS": 4, "PS": 1, "GS": 1, "PS2": 0},
    "UAE": {"LS": 3, "PS": 1, "GS": 1, "PS2": 0},
    "QAT": {"LS": 3, "PS": 0, "GS": 1, "PS2": 0},
    "IRN": {"LS": 2, "PS": 0, "GS": 1, "PS2": 0},
    "UZB": {"LS": 1, "PS": 1, "GS": 1, "PS2": 0},
    "IRQ": {"LS": 1, "PS": 0, "GS": 1, "PS2": 0},
    "JOR": {"LS": 0, "PS": 1, "GS": 1, "PS2": 0},
    "BHR": {"LS": 0, "PS": 0, "GS": 2, "PS2": 0},
    "OMA": {"LS": 0, "PS": 0, "GS": 2, "PS2": 0},
    "IND": {"LS": 0, "PS": 0, "GS": 0, "PS2": 2},
    "TKM": {"LS": 0, "PS": 0, "GS": 0, "PS2": 1},
    "KUW": {"LS": 0, "PS": 0, "GS": 1, "PS2": 1},
    "JPN": {"LS": 4, "PS": 1, "GS": 1, "PS2": 0},
    "KOR": {"LS": 3, "PS": 1, "GS": 1, "PS2": 0},
    "THA": {"LS": 3, "PS": 0, "GS": 1, "PS2": 0},
    "CHN": {"LS": 2, "PS": 0, "GS": 1, "PS2": 0},
    "AUS": {"LS": 1, "PS": 1, "GS": 1, "PS2": 0},
    "MAS": {"LS": 1, "PS": 0, "GS": 1, "PS2": 0},
    "VIE": {"LS": 0, "PS": 1, "GS": 1, "PS2": 0},
    "SGP": {"LS": 0, "PS": 0, "GS": 2, "PS2": 0},
    "HKG": {"LS": 0, "PS": 0, "GS": 2, "PS2": 0},
    "CAM": {"LS": 0, "PS": 0, "GS": 2, "PS2": 0},
    "IDN": {"LS": 0, "PS": 0, "GS": 0, "PS2": 1},
    "PHI": {"LS": 0, "PS": 0, "GS": 0, "PS2": 1},
}

## The associations that ship a playable league: their entrants are seeded clubs.
PLAYABLE = ("JPN", "KOR", "AUS")

## The nationality-table name a stub squad carries, by association.
NATIONALITY = {
    "KSA": "Saudi Arabia", "UAE": "United Arab Emirates", "QAT": "Qatar", "IRN": "Iran",
    "UZB": "Uzbekistan", "IRQ": "Iraq", "JOR": "Jordan", "BHR": "Bahrain", "OMA": "Oman",
    "IND": "India", "TKM": "Turkmenistan", "KUW": "Kuwait", "THA": "Thailand",
    "CHN": "China PR", "MAS": "Malaysia", "VIE": "Vietnam", "SGP": "Singapore",
    "HKG": "Hong Kong", "CAM": "Cambodia", "IDN": "Indonesia", "PHI": "Philippines",
}

_BENCH = {"named": 12, "changes": 5, "stoppages": 3,
          "et_extra_sub": True, "et_extra_opportunity": True}
_SHARED = {
    "bench": _BENCH,
    "confederation": "AFC",
    "zones": ZONES,
    "association_rank": ASSOCIATION_RANK,
    "no_foreign_cap": True,
    "squad_list": 25,
}
_FINALS_VENUE = "King Abdullah Sports City"

## The two competitions. `rounds` is the path in order; a round id doubles as
## the `competition_member` role a club enters in. `drops` names where a
## round's losers go. ACL Elite's `holders_2026` is filled with club ids when
## the seed resolves the field.
COMPETITIONS = {
    "ACLE": {
        "id": "ACLE", "name": "AFC Champions League Elite",
        "short_name": "ACL ELITE", "country": "Asia",
        "kind": "continental", "confederation": "AFC",
        "rules": dict(_SHARED, **{
            "access": ACCESS,
            "holders_2026": {"ACLE": "", "ACL2": ""},
            "league_stage": {
                "clubs": 32, "zone_clubs": 16, "matches": 8, "pots": 4, "advance": 8,
                "matchdays": {
                    "west": ["2026-09-14", "2026-10-12", "2026-10-26", "2026-11-02",
                             "2026-11-23", "2026-12-07", "2027-02-08", "2027-02-15"],
                    "east": ["2026-09-15", "2026-10-13", "2026-10-27", "2026-11-03",
                             "2026-11-24", "2026-12-01", "2027-02-09", "2027-02-16"],
                },
            },
            "season_start": "2026-08-11", "season_end": "2027-05-01",
            "rounds": [
                {"id": "PS", "name": "Preliminary stage", "date": "2026-08-11",
                 "legs": 1, "extra_time": True, "host": "higher",
                 "zone_dates": {"west": "2026-08-11", "east": "2026-08-11"}},
                {"id": "LS", "name": "League stage", "date": "2026-09-14",
                 "legs": 0, "feeds": ["PS"]},
                {"id": "R16", "name": "Round of 16", "date": "2027-03-03",
                 "legs": 2, "second_leg": "2027-03-10", "extra_time": True},
                {"id": "QF", "name": "Quarter-finals", "date": "2027-04-23",
                 "legs": 1, "extra_time": True, "host": "neutral", "venue": _FINALS_VENUE},
                {"id": "SF", "name": "Semi-finals", "date": "2027-04-27",
                 "legs": 1, "extra_time": True, "host": "neutral", "venue": _FINALS_VENUE},
                {"id": "F", "name": "Final", "date": "2027-05-01",
                 "legs": 1, "extra_time": True, "host": "neutral", "venue": _FINALS_VENUE},
            ],
            "drops": {"PS": [{"to": "ACL2", "round": "GS", "count": 4}]},
        }),
    },
    "ACL2": {
        "id": "ACL2", "name": "AFC Champions League Two",
        "short_name": "ACL TWO", "country": "Asia",
        "kind": "continental", "confederation": "AFC",
        "rules": dict(_SHARED, **{
            "group_stage": {
                "clubs": 32, "groups": 8, "size": 4, "pots": 4, "matches": 6,
                "zone_groups": {"west": ["A", "B", "C", "D"], "east": ["E", "F", "G", "H"]},
                "matchdays": ["2026-09-15", "2026-09-29", "2026-10-20", "2026-11-03",
                              "2026-11-24", "2026-12-09"],
            },
            "season_start": "2026-08-12", "season_end": "2027-05-15",
            "rounds": [
                {"id": "PS", "name": "Preliminary stage", "date": "2026-08-12",
                 "legs": 1, "extra_time": True, "host": "higher",
                 "zone_dates": {"west": "2026-08-12", "east": "2026-08-31"}},
                {"id": "GS", "name": "Group stage", "date": "2026-09-15",
                 "legs": 0, "feeds": ["PS"]},
                {"id": "R16", "name": "Round of 16", "date": "2027-02-10",
                 "legs": 2, "second_leg": "2027-02-17", "extra_time": True},
                {"id": "QF", "name": "Quarter-finals", "date": "2027-03-04",
                 "legs": 2, "second_leg": "2027-03-11", "extra_time": True},
                {"id": "SF", "name": "Semi-finals", "date": "2027-04-07",
                 "legs": 2, "second_leg": "2027-04-14", "extra_time": True},
                {"id": "F", "name": "Final", "date": "2027-05-15",
                 "legs": 1, "extra_time": True, "host": "draw"},
            ],
            "drops": {},
        }),
    },
}

## Slot kind -> (competition, entry round). PS2 is ACL Two's preliminary stage.
SLOT_ENTRY = {"LS": ("ACLE", "LS"), "PS": ("ACLE", "PS"),
              "GS": ("ACL2", "GS"), "PS2": ("ACL2", "PS")}
SLOT_ORDER = ("LS", "PS", "GS", "PS2")

## Season one's field (frozen 2026/27), per association in its fill order
## LS -> PS -> GS -> PS2. Names are the seed's club names.
FIELD = {
    "KSA": ["Al-Ahli", "Al-Nassr", "Al-Hilal", "Al-Qadsiah", "Al-Ittihad", "Al Taawoun"],
    "UAE": ["Al Ain", "Shabab Al Ahli", "Al Wasl", "Al Jazira", "Al Wahda"],
    "QAT": ["Al Sadd", "Al-Gharafa", "Al-Shamal", "Al-Rayyan"],
    "IRN": ["Esteghlal", "Tractor", "Gol Gohar"],
    "UZB": ["Neftchi", "Pakhtakor", "Nasaf"],
    "IRQ": ["Al-Quwa Al-Jawiya", "Al-Shorta"],
    "JOR": ["Al-Hussein", "Al-Faisaly"],
    "BHR": ["Al-Muharraq", "Al-Khaldiya"],
    "OMA": ["Al-Seeb", "Al-Nahda"],
    "IND": ["East Bengal", "FC Goa"],
    "TKM": ["Arkadag"],
    "KUW": ["Al-Kuwait", "Al-Arabi"],
    "JPN": ["Kashima Antlers", "Vissel Kobe", "Kashiwa Reysol", "Kyoto Sanga",
            "Gamba Osaka", "Machida Zelvia"],
    "KOR": ["Jeonbuk Hyundai Motors", "Daejeon Hana Citizen", "Pohang Steelers",
            "Gangwon FC", "FC Seoul"],
    "THA": ["Buriram United", "Port", "Ratchaburi", "BG Pathum United"],
    "CHN": ["Shanghai Port", "Beijing Guoan", "Shanghai Shenhua"],
    "AUS": ["Newcastle Jets", "Adelaide United", "Melbourne Victory"],
    "MAS": ["Johor Darul Ta'zim", "Kuching City"],
    "VIE": ["Công An Hà Nội", "Thể Công–Viettel"],
    "SGP": ["Lion City Sailors", "Tampines Rovers"],
    "HKG": ["Kitchee", "Tai Po"],
    "CAM": ["PKR Svay Rieng", "Phnom Penh Crown"],
    "IDN": ["Persib"],
    "PHI": ["Manila Digger"],
}

## The 2025/26 title holders (AFC entry rule 3.6), by seed club name.
HOLDERS = {"ACLE": "Al-Ahli", "ACL2": "Gamba Osaka"}

## The 53 authored inactive-association clubs: name -> (abbr, city, colour,
## band). The band is the playable rating a synthesised squad is drawn at.
STUBS = {
    "Al-Ahli": ("AHL", "Jeddah", "#007a33", 74),
    "Al-Nassr": ("NAS", "Riyadh", "#f2c500", 75),
    "Al-Hilal": ("HIL", "Riyadh", "#0047ab", 75),
    "Al-Qadsiah": ("QAD", "Khobar", "#c8102e", 73),
    "Al-Ittihad": ("ITT", "Jeddah", "#1a1a1a", 74),
    "Al Taawoun": ("TAA", "Buraidah", "#d9a400", 72),
    "Al Ain": ("AIN", "Al Ain", "#5b2c83", 69),
    "Shabab Al Ahli": ("SAA", "Dubai", "#d2001f", 69),
    "Al Wasl": ("WAS", "Dubai", "#e8b400", 68),
    "Al Jazira": ("JAZ", "Abu Dhabi", "#b5121b", 67),
    "Al Wahda": ("WAH", "Abu Dhabi", "#7b1e3a", 66),
    "Al Sadd": ("SAD", "Doha", "#202020", 70),
    "Al-Gharafa": ("GHA", "Doha", "#f6c700", 68),
    "Al-Shamal": ("SHA", "Madinat ash Shamal", "#1e4f9c", 66),
    "Al-Rayyan": ("RAY", "Al Rayyan", "#c8102e", 67),
    "Esteghlal": ("EST", "Tehran", "#0047ab", 65),
    "Tractor": ("TRA", "Tabriz", "#d40000", 65),
    "Gol Gohar": ("GOL", "Sirjan", "#e35205", 64),
    "Neftchi": ("NEF", "Fergana", "#1f6fb5", 62),
    "Pakhtakor": ("PAK", "Tashkent", "#0b7a3b", 63),
    "Nasaf": ("NSF", "Qarshi", "#1f4e9c", 62),
    "Al-Quwa Al-Jawiya": ("QWJ", "Baghdad", "#3d9be9", 60),
    "Al-Shorta": ("SHO", "Baghdad", "#00843d", 60),
    "Al-Hussein": ("HUS", "Irbid", "#0057a8", 58),
    "Al-Faisaly": ("FAI", "Amman", "#0033a0", 58),
    "Al-Muharraq": ("MUH", "Muharraq", "#c8102e", 56),
    "Al-Khaldiya": ("KHA", "Riffa", "#0e7c3a", 56),
    "Al-Seeb": ("SEE", "Seeb", "#1c5ba8", 55),
    "Al-Nahda": ("NAH", "Al Buraimi", "#0a6e3a", 55),
    "East Bengal": ("EBG", "Kolkata", "#c8102e", 55),
    "FC Goa": ("GOA", "Margao", "#f26522", 56),
    "Arkadag": ("ARK", "Arkadag", "#00843d", 53),
    "Al-Kuwait": ("KUW", "Kuwait City", "#0b3d91", 54),
    "Al-Arabi": ("ARA", "Kuwait City", "#007a33", 54),
    "Buriram United": ("BUR", "Buriram", "#1a3e8c", 64),
    "Port": ("PORT", "Bangkok", "#f37021", 62),
    "Ratchaburi": ("RAT", "Ratchaburi", "#003da5", 62),
    "BG Pathum United": ("BGP", "Pathum Thani", "#00a3e0", 63),
    "Shanghai Port": ("SHP", "Shanghai", "#d71920", 66),
    "Beijing Guoan": ("BJG", "Beijing", "#00843d", 65),
    "Shanghai Shenhua": ("SHS", "Shanghai", "#0033a0", 65),
    "Johor Darul Ta'zim": ("JDT", "Johor Bahru", "#ce1126", 66),
    "Kuching City": ("KCH", "Kuching", "#e5b700", 60),
    "Công An Hà Nội": ("CAH", "Hanoi", "#b5121b", 58),
    "Thể Công–Viettel": ("TCV", "Hanoi", "#8a0000", 58),
    "Lion City Sailors": ("LCS", "Singapore", "#1d4f91", 57),
    "Tampines Rovers": ("TAM", "Singapore", "#e5b700", 55),
    "Kitchee": ("KIT", "Hong Kong", "#1e5aa8", 54),
    "Tai Po": ("TAP", "Hong Kong", "#00843d", 52),
    "PKR Svay Rieng": ("PKR", "Svay Rieng", "#0b3d91", 51),
    "Phnom Penh Crown": ("PPC", "Phnom Penh", "#c8102e", 51),
    "Persib": ("PSB", "Bandung", "#0047ab", 55),
    "Manila Digger": ("MDG", "Manila", "#1a1a1a", 50),
}

## Authored clubs the EA FC 26 sheet carries: seed name -> sheet `club_name`.
## They read their real squads from the sheet; the band above is their base.
SHEET_CLUBS = {
    "Al-Ahli": "Al Ahli SFC", "Al-Hilal": "Al Hilal", "Al-Nassr": "Al Nassr",
    "Al-Ittihad": "Al Ittihad", "Al-Qadsiah": "Al Qadsiah FC",
    "Al Taawoun": "Al Taawoun FC", "Al Ain": "Al Ain", "Shanghai Port": "Shanghai Port",
    "Shanghai Shenhua": "Shanghai Shenhua", "Beijing Guoan": "Beijing Guoan",
    "East Bengal": "East Bengal FC", "FC Goa": "FC Goa",
}

## Sheet players whose nationality is not their club's association, keyed by
## the sheet's `long_name`. Everyone else carries the club's association.
FOREIGN = {
    "Riyad Mahrezرياض محرز": "Algeria", "Roger Ibañez da Silva": "Brazil",
    "Ivan Benjamin Elijah Toney": "England",
    "Wenderson Rodrigues do Nascimento Galeno": "Brazil",
    "Franck Yannick Kessié": "Ivory Coast", "Édouard Osoque Mendy": "Senegal",
    "Enzo Camille Alain Millot": "France", "Merih Demiral": "Türkiye",
    "Valentin Atangana Edoa": "France", "Matteo Dams": "Belgium",
    "Theo Bernard François Hernández": "France", "João Pedro Cavaco Cancelo": "Portugal",
    "Sergej Milinković-SavićСергеј Милинковић-Савић": "Serbia",
    "Rúben Diogo da Silva Neves": "Portugal", "Malcom Filipe Silva de Oliveira": "Brazil",
    "Kalidou Koulibaly": "Senegal", "Yassine Bounouياسين بونو": "Morocco",
    "Darwin Gabriel Núñez Ribeiro": "Uruguay", "Marcos Leonardo Santos Almeida": "Brazil",
    "Renan Augusto Lodi dos Santos": "Brazil", "Kaio César Andrade Lima": "Brazil",
    "Mathieu Patouillet": "France", "Yusuf Akçiçek": "Türkiye",
    "Cristiano Ronaldo dos Santos Aveiro": "Portugal", "Íñigo Martínez Berridi": "Spain",
    "Sadio Mané": "Senegal", "Kingsley Junior Coman": "France",
    "Marcelo Brozović": "Croatia", "Mohamed Simakan": "France",
    "Bento Matheus Krepski": "Brazil", "João Félix Sequeira": "Portugal",
    "Ângelo Gabriel Borges Damaceno": "Brazil", "Wesley Gassova Ribeiro Teixeira": "Brazil",
    "N'Golo Kanté": "France", "Karim Benzemaكريم بن زيما": "France",
    "Moussa Diaby": "France", "Fábio Henrique Tavares": "Brazil",
    "Danilo Luís Hélio Pereira": "Portugal", "Steven Charles Bergwijn": "Netherlands",
    "Predrag RajkovićПредраг Рајковић": "Serbia", "Houssem Aouarحسام عوار": "Algeria",
    "Roger Fernandes": "Guinea-Bissau", "Jan-Carlo SimićЈан-Карло Симић": "Serbia",
    "Mahamadou Doumbia": "Mali", "Mario MitajΜάριο Μιτάζ": "Albania",
    "Mateo Retegui": "Italy", "Otávio Edmilson da Silva Monteiro": "Portugal",
    "José Ignacio Fernández Iglesias": "Spain", "Koen Casteels": "Belgium",
    "Julián Andrés Quiñones Quiñones": "Mexico", "Julian Weigl": "Germany",
    "Nahitan Michel Nández Acosta": "Uruguay", "Pedro Gastón Álvarez Sosa": "Uruguay",
    "Christopher Bansu Baah": "Ghana", "Aschraf El Mahdioui": "Morocco",
    "Musa Barrow": "Gambia", "Romain Faivre": "France", "Andrei Girotto": "Brazil",
    "Mailson Tenorio dos Santos": "Brazil", "Angelo Fulgini": "France",
    "Roger Beyker Martínez Tobinson": "Colombia", "Flávio Medeiros da Silva": "Brazil",
    "Cristhoper Douglas Zambrano Méndez": "Ecuador",
    "Victor Hugo Ramos de Souza": "Brazil",
    "Alejandro Sebastián Romero Gamarra": "Paraguay", "Soufiane Rahimiسفيان رحيمي": "Morocco",
    "Kodjo Fo Doh Laba": "Togo", "Erik Jorgens de Menezes": "Brazil",
    "Kouame Autonne Kouadio": "Ivory Coast", "Adis Jašić": "Bosnia and Herzegovina",
    "Matías Damián Palacios": "Argentina", "Yahia Nader Mostafa Sherif": "Egypt",
    "Rami Hisham Abdel Aziz Rabia": "Egypt", "Dramane Koumare": "Mali",
    "Marcel Ratnik": "Estonia", "Houssine Rahimi": "Morocco", "Yahya Benkhaleq": "Morocco",
    "Rilwanu Haliru Sarki": "Nigeria", "Amadou Niang": "Senegal", "Joshua Udoh": "Nigeria",
    "Yong-woo Park박용우 朴镕宇": "South Korea",
    "Leonardo Nascimento Lopes de Souza": "Brazil",
    "Gustavo Henrique da Silva Sousa": "Brazil", "Óscar Melendo Jiménez": "Spain",
    "Matheus Isaias dos Santos": "Brazil", "Mateus Da Silva Vital Assumpção": "Brazil",
    "Gabriel Airton de Souza": "Brazil", "André Luis Silva de Aguiar": "Brazil",
    "João Carlos Vilaça Teixeira": "Portugal", "Wilson Migueis Manafá Jancó": "Portugal",
    "Ibrahim Amadou": "France", "Saulo Rodrigues da Silva": "Brazil",
    "Luís Miguel Nlavo Asué": "Equatorial Guinea",
    "Gonçalo Rosa Gonçalves Pereira Rodrigues": "Portugal",
    "Fábio Gonçalves Abreu": "Angola", "Michael Ngadeu Ngadjui": "Cameroon",
    "Sérgio Antônio Soler de Oliveira Junior": "Brazil",
    "Dawhan Fran Urano da Purificação Oliveira": "Brazil", "Uroš SpajićУрош Спајић": "Serbia",
    "Cleiton Augusto Oliveira Silva": "Brazil", "Saúl Crespo Prieto": "Spain",
    "Hamid Ahadad": "Morocco", "Kevin Leonel Sibille": "Argentina",
    "Iker Guarrotxena Vallejo": "Spain", "Pol Moreno Sánchez": "Spain",
    "David Timor Copoví": "Spain", "Borja Herrera González": "Spain",
    "Javier Siverio Toro": "Spain", "Dejan DražićДејан Дражић": "Serbia",
}

## Synthetic squad name pools for a stub, by association family. Every given
## name is a full masculine regional name (no bare initials) so a stub reads as
## a real team sheet; the declared profile picks the cultural name order.
_ARAB = {
    "profile": "western_single",
    "first": ["Abdullah", "Ahmed", "Ali", "Faisal", "Hamad", "Ibrahim", "Khalid",
              "Mohammed", "Nasser", "Omar", "Rashid", "Salem", "Saud", "Tariq",
              "Youssef", "Zaid"],
    "last": ["Al-Harbi", "Al-Otaibi", "Al-Shammari", "Al-Dosari", "Al-Ghamdi",
             "Al-Zahrani", "Al-Mutairi", "Al-Qahtani", "Al-Mansouri", "Al-Hammadi",
             "Al-Kaabi", "Al-Marri", "Al-Naimi", "Hassan", "Saleh", "Khalil", "Nasser",
             "Ibrahim", "Youssef", "Haddad", "Mahmoud", "Rashid", "Saeed", "Jaber",
             "Al-Balushi", "Al-Ajmi", "Al-Enezi", "Al-Rumaihi", "Al-Sulaiti", "Abbas"],
}
_PERSIAN = {
    "profile": "western_single",
    "first": ["Amir", "Arash", "Behrad", "Dariush", "Ebrahim", "Farhad", "Hamid",
              "Hossein", "Javad", "Kamran", "Mehdi", "Navid", "Omid", "Reza",
              "Saeed", "Vahid"],
    "last": ["Rezaei", "Hosseini", "Mohammadi", "Karimi", "Ahmadi", "Jafari",
             "Rahimi", "Moradi", "Ghasemi", "Ebrahimi", "Nazari", "Sadeghi",
             "Taheri", "Kazemi", "Shirazi", "Abbasi", "Najafi", "Heidari"],
}
_CENTRAL = {
    "profile": "western_single",
    "first": ["Alisher", "Bekzod", "Doston", "Eldor", "Jasur", "Komil", "Otabek",
              "Rustam", "Sardor", "Sherzod", "Timur", "Ulugbek", "Zafar", "Doniyor",
              "Aziz", "Islom"],
    "last": ["Karimov", "Rakhimov", "Tursunov", "Yusupov", "Nurmatov", "Ergashev",
             "Abdullaev", "Mirzaev", "Saidov", "Khamdamov", "Annayev", "Orazov",
             "Atayev", "Gurbanov", "Nazarov", "Hamroyev", "Ismoilov", "Sharipov"],
}
_SOUTH = {
    "profile": "western_single",
    "first": ["Aarav", "Arjun", "Deepak", "Karan", "Manish", "Nikhil", "Pranav",
              "Rahul", "Rohan", "Sandeep", "Sunil", "Vikram", "Ankit", "Dev",
              "Gaurav", "Harpreet"],
    "last": ["Singh", "Kumar", "Das", "Ghosh", "Fernandes", "Naik", "Sharma",
             "Bose", "Mondal", "Chhetri", "Gurung", "Lalremsanga", "D'Souza",
             "Pereira", "Rao", "Thapa", "Sekar", "Menon"],
}
_CHINESE = {
    "profile": "east_asian_family_first",
    "first": ["Wei", "Hao", "Jian", "Lei", "Ming", "Qiang", "Tao", "Xiang",
              "Yang", "Yong", "Zhen", "Jun", "Bo", "Chen", "Feng", "Gang"],
    "last": ["Wang", "Li", "Zhang", "Liu", "Chen", "Yang", "Huang", "Zhao", "Wu",
             "Zhou", "Xu", "Sun", "Ma", "Zhu", "Hu", "Guo", "Lin", "He", "Cheung",
             "Wong", "Chan", "Lau"],
}
_THAI = {
    "profile": "western_single",
    "first": ["Anan", "Chai", "Kittisak", "Narong", "Prasit", "Somsak", "Surasak",
              "Tanawat", "Wichai", "Apichat", "Chalerm", "Krit", "Nopparat",
              "Pattanachai", "Surachai", "Thanakorn"],
    "last": ["Saelim", "Chaiyaphum", "Srisuk", "Thongchai", "Wongsa", "Boonmee",
             "Phromma", "Kaewsri", "Sukprasert", "Inthasan", "Rattana", "Somboon",
             "Chantra", "Panya", "Kongkaew", "Siriwat"],
}
_KHMER = {
    "profile": "east_asian_family_first",
    "first": ["Dara", "Sokha", "Vichea", "Rithy", "Piseth", "Kalyan", "Borey",
              "Chanthou", "Visal", "Sopheak", "Ratana", "Mony", "Kosal", "Panha",
              "Samnang", "Vannak"],
    "last": ["Sok", "Chea", "Keo", "Lim", "Phan", "Sam", "Heng", "Chan", "Ouk",
             "Prak", "Seng", "Touch", "Ly", "Yim", "Mao", "Nhem"],
}
_MALAY = {
    "profile": "western_single",
    "first": ["Ahmad", "Azlan", "Fikri", "Hafiz", "Iskandar", "Khairul", "Nazrul",
              "Rizal", "Shahrul", "Zulkifli", "Adib", "Faiz", "Harith", "Irfan",
              "Naufal", "Syafiq"],
    "last": ["Abdullah", "Ismail", "Rahman", "Hassan", "Ibrahim", "Yusof", "Hamid",
             "Aziz", "Rosli", "Saputra", "Pratama", "Hidayat", "Nugroho", "Tan",
             "Lim", "Wijaya", "Kurniawan", "Shahrul"],
}
_VIET = {
    "profile": "east_asian_family_first",
    "first": ["Duc", "Hieu", "Hung", "Khanh", "Long", "Minh", "Nam", "Phong",
              "Quang", "Son", "Tai", "Thanh", "Trung", "Viet", "Vinh", "Anh"],
    "last": ["Nguyen", "Tran", "Le", "Pham", "Hoang", "Phan", "Vu", "Dang", "Bui",
             "Do", "Ho", "Ngo", "Duong", "Ly", "Dinh", "Trinh"],
}
_FILIPINO = {
    "profile": "western_single",
    "first": ["Andres", "Carlo", "Daniel", "Emilio", "Gabriel", "Jose", "Kier",
              "Marco", "Miguel", "Paolo", "Rafael", "Rico", "Santino", "Tomas",
              "Vicente", "Arnel"],
    "last": ["Santos", "Reyes", "Cruz", "Bautista", "Ocampo", "Garcia", "Mendoza",
             "Torres", "Villanueva", "Ramos", "Aquino", "Castillo", "Navarro",
             "Dizon", "Lim", "Ortiz"],
}
NAME_POOLS = {
    "KSA": _ARAB, "UAE": _ARAB, "QAT": _ARAB, "IRQ": _ARAB, "JOR": _ARAB, "BHR": _ARAB,
    "OMA": _ARAB, "KUW": _ARAB, "IRN": _PERSIAN, "UZB": _CENTRAL, "TKM": _CENTRAL,
    "IND": _SOUTH, "CHN": _CHINESE, "HKG": _CHINESE, "THA": _THAI, "CAM": _KHMER,
    "MAS": _MALAY, "SGP": _MALAY, "IDN": _MALAY, "VIE": _VIET, "PHI": _FILIPINO,
}


def zone_of(iso: str) -> str:
    for zone, members in ZONES.items():
        if iso in members:
            return zone
    return ""


def afc_slots() -> list[tuple[str, str, int, str]]:
    """Season one's places: (association, club name, 1-based slot, slot kind).

    Each association's FIELD list is consumed in fill order LS -> PS -> GS ->
    PS2, so the slot number is the authored order an inactive association
    re-enters every season.
    """
    out: list[tuple[str, str, int, str]] = []
    for iso, counts in ACCESS.items():
        names = FIELD[iso]
        kinds = [kind for kind in SLOT_ORDER for _ in range(counts[kind])]
        if len(kinds) != len(names):
            raise SystemExit(f"AFC {iso}: {len(names)} names for {len(kinds)} places")
        for i, (name, kind) in enumerate(zip(names, kinds)):
            out.append((iso, name, i + 1, kind))
    return out


def afc_stub_rows() -> list[tuple[str, str, str, str, int, str, str]]:
    """The 53 authored clubs: (name, abbr, city, colour, band, iso, competition)."""
    out: list[tuple[str, str, str, str, int, str, str]] = []
    for iso, name, _slot, kind in afc_slots():
        if iso in PLAYABLE:
            continue
        abbr, city, colour, band = STUBS[name]
        out.append((name, abbr, city, colour, band, iso, SLOT_ENTRY[kind][0]))
    return out


def afc_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the frozen season-one field and the shipped order."""
    comps = {str(c["id"]): c for c in snapshot.get("competitions", [])}
    if "ACLE" not in comps and "ACL2" not in comps:
        return []
    problems: list[str] = []
    for cid in COMPETITIONS:
        rules = (comps.get(cid) or {}).get("rules", {})
        if rules.get("confederation") != "AFC" or rules.get("kind") != "continental":
            problems.append(f"{cid}: not an AFC continental competition")
    by_id = {str(c["id"]): c for c in snapshot["clubs"]}
    want = {("ACLE", "LS"): (14, 14), ("ACLE", "PS"): (4, 4),
            ("ACL2", "GS"): (12, 13), ("ACL2", "PS"): (4, 2)}
    got: dict[tuple[str, str], list[int]] = {key: [0, 0] for key in want}
    seen: list[str] = []
    for row in snapshot.get("members", []):
        key = (str(row.get("competition_id", "")), str(row.get("role", "")))
        if key[0] not in COMPETITIONS:
            continue
        club = by_id.get(str(row["member_id"]))
        if club is None:
            problems.append(f"{key[0]}: entry {row['member_id']} has no club")
            continue
        seen.append(str(club["id"]))
        iso = str(club.get("country", ""))
        if iso == "NZL":
            problems.append(f"{key[0]}: New Zealand club {club['id']} holds an AFC place")
        if key not in got:
            problems.append(f"{key[0]}: unknown entry round {key[1]}")
            continue
        got[key][0 if zone_of(iso) == "west" else 1] += 1
    for key, (west, east) in want.items():
        if tuple(got[key]) != (west, east):
            problems.append(f"{key[0]} {key[1]}: {got[key][0]} West + {got[key][1]} East, "
                            f"expected {west} + {east}")
    if len(seen) != 67 or len(set(seen)) != 67:
        problems.append(f"AFC: {len(seen)} entries ({len(set(seen))} clubs), expected 67")
    order = snapshot.get("afc_order", [])
    if sorted(str(r["club_id"]) for r in order) != sorted(set(seen)):
        problems.append("AFC: afc_order does not list exactly the season-one entrants")
    stubs = [c for c in snapshot["clubs"] if str(c.get("competition_id", "")) in COMPETITIONS]
    if len(stubs) != 53 or any(int(c.get("stub", 0)) != 1 for c in stubs):
        problems.append(f"AFC: {len(stubs)} authored clubs, expected 53 stubs")
    sheet = [c for c in stubs if str(c.get("sheet_club", "")) != ""]
    if len(sheet) != len(SHEET_CLUBS):
        problems.append(f"AFC: {len(sheet)} sheet squads, expected {len(SHEET_CLUBS)}")
    holders = (comps.get("ACLE") or {}).get("rules", {}).get("holders_2026", {})
    for cid in COMPETITIONS:
        if str(holders.get(cid, "")) not in by_id:
            problems.append(f"ACLE: the {cid} holder is not a seeded club")
    return problems
