class_name JobMint
extends RefCounted


const NAMES_PATH := "res://data/youth_names.json"

const COUNTRY_KEYS := {
	"ENG": "England", "ESP": "Spain", "GER": "Germany", "ITA": "Italy",
	"FRA": "France", "NED": "Netherlands", "POR": "Portugal", "BRA": "Brazil",
	"BEL": "Belgium", "SCO": "Scotland", "TUR": "Turkey", "GRE": "Greece",
	"CZE": "Czechia", "NOR": "Norway", "AUT": "Austria",
	"POL": "Poland", "DEN": "Denmark", "COL": "Colombia", "URU": "Uruguay", "ECU": "Ecuador",
	"CHI": "Chile", "JPN": "Japan", "KOR": "South Korea", "SUI": "Switzerland",
	"SWE": "Sweden", "ISR": "Israel",
}

const FORMATIONS := [
	"4-2-3-1", "4-3-3", "4-4-2", "4-1-4-1", "3-5-2", "5-3-2", "3-4-2-1",
	"3-4-3", "3-4-1-2", "4-2-2-2", "4-3-2-1", "4-3-1-2",
]

const MENTALITIES := ["cautious", "balanced", "positive"]
const LEVERS := ["mentality", "press", "formation", "width", "tempo", "line",
	"set_piece", "time_wasting"]
const TRAITS := [
	"front-foot, switches shape early", "compact, waits for his moment",
	"controls tempo, hates losing control", "relentless presser",
	"organised, set-piece focused", "brave build-up, quick to react",
	"stubborn low block", "wide overloads, brave press",
	"set-piece coach, front-foot", "young legs, high energy",
]

static var _names: Dictionary = {}


static func names() -> Dictionary:
	if not _names.is_empty():
		return _names
	var text := FileAccess.get_file_as_string(NAMES_PATH)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	_names = parsed if parsed is Dictionary else {}
	return _names


static func normalise_name(value: String) -> String:
	return JobPeople.normalise_name(value)


static func clashes(name: String, names: Array) -> bool:
	return JobPeople.clashes(name, names)


static func player_names(club_id: String) -> Array:
	return JobPeople.player_names(club_id)


static func club_names(club_id: String, generated_only: bool = false) -> Array:
	return JobPeople.club_names(club_id, generated_only)


static func name_for_club(club: Dictionary) -> String:
	var shipped := str(club.get("manager", ""))
	if shipped != "" and shipped != "The Manager":
		return shipped
	var club_id := str(club.get("id", ""))
	return name_for(str(club.get("country", "")), club_id, player_names(club_id))


static func name_for(country: String, key: String, taken: Array = []) -> String:
	var first_name := _pick_name(country, key)
	if taken.is_empty() or not clashes(first_name, taken):
		return first_name
	for n in range(1, pool_size(country)):
		var candidate := _pick_name(country, "%s|alt%d" % [key, n])
		if not clashes(candidate, taken):
			return candidate
	return first_name


static func pool_size(country: String) -> int:
	var named := str(COUNTRY_KEYS.get(country, "Default"))
	var pool: Dictionary = names().get(named, names().get("Default", {}))
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	return maxi(firsts.size() * lasts.size(), 1)


static func _pick_name(country: String, key: String) -> String:
	var named := str(COUNTRY_KEYS.get(country, "Default"))
	var pool: Dictionary = names().get(named, names().get("Default", {}))
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	var first := str(firsts[JobIds.mix(key + "|first", 11) % firsts.size()])
	var last := str(lasts[JobIds.mix(key + "|last", 12) % lasts.size()])
	return "%s. %s" % [first.substr(0, 1), last]


static func dob(reference: String, key: String, min_age: int, max_age: int) -> String:
	var span := maxi(max_age - min_age + 1, 1)
	var age := min_age + JobIds.mix(key + "|age", 13) % span
	var back := FixtureCalendar.add_years(reference, -age)
	return FixtureCalendar.add_days(back, -(JobIds.mix(key + "|day", 14) % 365))


static func persona(key: String) -> Dictionary:
	var pool: Array = LEVERS.duplicate()
	var count := 3 + JobIds.mix(key + "|levers", 15) % 2
	var levers: Array = []
	for i in range(count):
		var pick := JobIds.mix(key + "|lever%d" % i, 16) % pool.size()
		levers.append(str(pool[pick]))
		pool.remove_at(pick)
	return {
		"reactive": _bar(key, "reactive", 17),
		"stubborn": _bar(key, "stubborn", 18),
		"risk": _bar(key, "risk", 19),
		"patience": 0.40 + 0.30 * _bar(key, "patience", 20),
		"sub_style": _bar(key, "sub_style", 21),
		"levers": levers,
		"formation": str(FORMATIONS[JobIds.mix(key + "|shape", 22) % FORMATIONS.size()]),
		"mentality": str(MENTALITIES[JobIds.mix(key + "|mentality", 23) % MENTALITIES.size()]),
		"trait": str(TRAITS[JobIds.mix(key + "|trait", 24) % TRAITS.size()]),
	}


static func reputation(key: String, low: int = 35, high: int = 89) -> int:
	return low + JobIds.mix(key + "|rep", 25) % maxi(high - low + 1, 1)


static func wage(reputation: int) -> int:
	return 900 + reputation * 110


static func _bar(key: String, name: String, salt: int) -> float:
	return 0.20 + 0.70 * JobIds.unit(key + "|" + name, salt)
