class_name CustomClubSchema
extends RefCounted


const FORMAT := "footballsim.custom_club"
const VERSION := 2
const STATURES := ["minnow", "modest", "established", "contender", "giant"]
const PATTERNS := ["solid", "halves", "stripes", "hoops", "sash"]
const MENTALITIES := ["cautious", "balanced", "positive"]
const LEVERS := ["mentality", "press", "formation", "width", "tempo", "line", "set_piece",
	"time_wasting", "press_trigger", "marking"]
const PRESS_TRIGGERS := ["standard", "high"]
const MARKINGS := ["zonal", "man"]
const STYLE_KEYS := ["style_possession", "style_tempo", "style_press", "style_line",
	"style_width", "style_directness", "style_crossing", "style_aggression"]
const PERSONALITY_KEYS := ["reactive", "stubborn", "risk", "patience", "sub_style"]
const FINANCE_KEYS := ["cash", "revenue_base", "wage_budget", "reputation"]
const ACADEMY_KEYS := ["facilities", "coaching", "mentoring"]
const COLOUR_KEYS := ["primary", "shorts", "gk"]
const OPTIONAL_COLOUR_KEYS := ["dark", "light", "text"]
const MIN_CAPACITY := 400
const MAX_CAPACITY := 120000
const UUID_PATTERN := "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"
const DATE_PATTERN := "^\\d{4}-\\d{2}-\\d{2}$"
const ABBR_PATTERN := "^[A-Z]{2,4}$"


static func validate(doc: Variant, expected_id: String = "") -> Dictionary:
	if not doc is Dictionary:
		return result(["file: the file is not a JSON object"], {})
	var club: Dictionary = (doc as Dictionary).duplicate(true)
	var head := _header(club, expected_id)
	if not head.is_empty():
		return result(head, club)
	var errors: Array = []
	var version := int(club["version"])
	errors.append_array(_identity(club.get("identity")))
	errors.append_array(_colours(club.get("colours")))
	errors.append_array(_stadium(club.get("stadium")))
	if not STATURES.has(str(club.get("stature", ""))):
		errors.append("stature: must be one of %s" % ", ".join(STATURES))
	if version >= 2 and club.has("finance_overrides"):
		errors.append("finance_overrides: finance overrides belong on league or competition "
			+ "placement, not the club file")
	elif version == 1:
		errors.append_array(finance_problems(club.get("finance_overrides")))
		club.erase("finance_overrides")
	errors.append_array(_tactics(club.get("tactics")))
	errors.append_array(_manager(club.get("manager")))
	errors.append_array(_academy(club.get("academy")))
	if not whole(club.get("squad_seed")):
		errors.append("squad_seed: must be a whole number")
	errors.append_array(CustomClubPlayers.validate(club))
	if errors.is_empty():
		CustomClubPlayers.normalize(club)
	return result(errors, club)


static func result(errors: Array, club: Dictionary) -> Dictionary:
	return {"ok": errors.is_empty(), "errors": errors, "club": club}


static func _header(club: Dictionary, expected_id: String) -> Array:
	if str(club.get("format", "")) != FORMAT:
		return ["format: this is not a Footballsim custom club file (expected %s)" % FORMAT]
	if not whole(club.get("version")):
		return ["version: must be a whole number"]
	var version := int(club["version"])
	if version > VERSION:
		return ["version: %d is newer than this game supports (%d)" % [version, VERSION]]
	if version < 1:
		return ["version: %d is not a valid version" % version]
	var id := str(club.get("id", ""))
	if not is_uuid(id):
		return ["id: must be a lowercase UUID v4"]
	if expected_id != "" and id != expected_id:
		return ["id: %s does not match the file name %s" % [id, expected_id]]
	return []


static func _identity(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["identity: missing"]
	var block: Dictionary = raw
	var errors: Array = []
	for key in ["name", "short"]:
		if str(block.get(key, "")).strip_edges() == "":
			errors.append("identity.%s: must not be empty" % key)
	if not matches(str(block.get("abbr", "")), ABBR_PATTERN):
		errors.append("identity.abbr: must be 2 to 4 capital letters")
	for key in ["nickname", "city"]:
		if not block.get(key, "") is String:
			errors.append("identity.%s: must be text" % key)
	if not nation_ok(str(block.get("nation", ""))):
		errors.append("identity.nation: must be a known 3-letter country code")
	return errors


static func _colours(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["colours: missing"]
	var block: Dictionary = raw
	var errors: Array = []
	for key in COLOUR_KEYS:
		if not Color.html_is_valid(str(block.get(key, ""))):
			errors.append("colours.%s: must be a hex colour like #c8102e" % key)
	for key in OPTIONAL_COLOUR_KEYS:
		if block.has(key) and not Color.html_is_valid(str(block[key])):
			errors.append("colours.%s: must be a hex colour like #c8102e" % key)
	if not PATTERNS.has(str(block.get("pattern", ""))):
		errors.append("colours.pattern: must be one of %s" % ", ".join(PATTERNS))
	if block.has("away_kits"):
		errors.append_array(_away_kits(block["away_kits"]))
	return errors


static func _away_kits(raw: Variant) -> Array:
	var errors: Array = []
	if not raw is Array:
		return ["colours.away_kits: must be a list"]
	if (raw as Array).size() > 3:
		return ["colours.away_kits: must have 0 to 3 kits"]
	for i in range((raw as Array).size()):
		var raw_kit: Variant = (raw as Array)[i]
		if not raw_kit is Dictionary:
			errors.append("colours.away_kits[%d]: must be an object" % i)
			continue
		var kit: Dictionary = raw_kit
		for key in ["shirt", "shorts"]:
			if not Color.html_is_valid(str(kit.get(key, ""))):
				errors.append("colours.away_kits[%d].%s: must be a hex colour like #c8102e"
					% [i, key])
		if kit.has("pattern") and not PATTERNS.has(str(kit["pattern"])):
			errors.append("colours.away_kits[%d].pattern: must be one of %s"
				% [i, ", ".join(PATTERNS)])
		elif not kit.has("pattern"):
			kit["pattern"] = "solid"
	return errors


static func _stadium(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["stadium: missing"]
	var block: Dictionary = raw
	var errors: Array = []
	if str(block.get("name", "")).strip_edges() == "":
		errors.append("stadium.name: must not be empty")
	if not whole_in(block.get("capacity"), MIN_CAPACITY, MAX_CAPACITY):
		errors.append("stadium.capacity: must be %d to %d" % [MIN_CAPACITY, MAX_CAPACITY])
	return errors


static func finance_problems(raw: Variant, label: String = "finance_overrides") -> Array:
	if raw == null:
		return []
	if not raw is Dictionary:
		return ["%s: must be an object" % label]
	var block: Dictionary = raw
	var errors: Array = []
	for key in FINANCE_KEYS:
		var value: Variant = block.get(key)
		if value == null:
			continue
		var low := 1 if key == "reputation" else 0
		var high := 99 if key == "reputation" else 1000000000000
		if not whole_in(value, low, high):
			errors.append("%s.%s: must be empty or a whole number %d to %d"
				% [label, key, low, high])
	return errors


static func _tactics(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["tactics: missing"]
	var block: Dictionary = raw
	var errors: Array = []
	if not Formations.is_catalogue(str(block.get("formation", ""))):
		errors.append("tactics.formation: must be a known formation")
	var second := str(block.get("second_formation", ""))
	if second != "" and not Formations.is_catalogue(second):
		errors.append("tactics.second_formation: must be empty or a known formation")
	errors.append_array(_units(block, STYLE_KEYS, "tactics"))
	return errors


static func _manager(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["manager: missing"]
	var block: Dictionary = raw
	var errors: Array = []
	if str(block.get("name", "")).strip_edges() == "":
		errors.append("manager.name: must not be empty")
	if not nation_ok(str(block.get("nation", ""))):
		errors.append("manager.nation: must be a known 3-letter country code")
	if not date_ok(str(block.get("date_of_birth", ""))):
		errors.append("manager.date_of_birth: must be a real date written YYYY-MM-DD")
	if not MENTALITIES.has(str(block.get("mentality", ""))):
		errors.append("manager.mentality: must be one of %s" % ", ".join(MENTALITIES))
	var levers: Variant = block.get("levers", [])
	if not levers is Array or (levers as Array).any(func(l): return not LEVERS.has(str(l))):
		errors.append("manager.levers: must list only %s" % ", ".join(LEVERS))
	if not block.get("trait", "") is String:
		errors.append("manager.trait: must be text")
	errors.append_array(_units(block, PERSONALITY_KEYS, "manager"))
	if block.has("press_trigger") and not PRESS_TRIGGERS.has(str(block["press_trigger"])):
		errors.append("manager.press_trigger: must be one of %s" % ", ".join(PRESS_TRIGGERS))
	if block.has("marking") and not MARKINGS.has(str(block["marking"])):
		errors.append("manager.marking: must be one of %s" % ", ".join(MARKINGS))
	return errors


static func _academy(raw: Variant) -> Array:
	if not raw is Dictionary:
		return ["academy: missing"]
	var errors: Array = []
	for key in ACADEMY_KEYS:
		if not whole_in((raw as Dictionary).get(key), 1, 5):
			errors.append("academy.%s: must be 1 to 5" % key)
	return errors


static func _units(block: Dictionary, keys: Array, label: String) -> Array:
	var errors: Array = []
	for key in keys:
		var value: Variant = block.get(key)
		if not (value is float or value is int) or float(value) < 0.0 or float(value) > 1.0:
			errors.append("%s.%s: must be a number from 0.0 to 1.0" % [label, key])
	return errors


static func whole(value: Variant) -> bool:
	if value is int:
		return true
	return value is float and is_finite(value) and float(value) == floorf(value)


static func whole_in(value: Variant, low: int, high: int) -> bool:
	return whole(value) and int(value) >= low and int(value) <= high


static func matches(text: String, pattern: String) -> bool:
	var regex := RegEx.create_from_string(pattern)
	return regex.search(text) != null


static func is_uuid(text: String) -> bool:
	return matches(text, UUID_PATTERN)


static func nation_ok(code: String) -> bool:
	if not matches(code, "^[A-Z]{3}$"):
		return false
	return MarketNationalities.code_of(code) == code


static func date_ok(text: String) -> bool:
	if not matches(text, DATE_PATTERN):
		return false
	var parts := text.split("-")
	var year := int(parts[0])
	var month := int(parts[1])
	var day := int(parts[2])
	if year < 1900 or month < 1 or month > 12 or day < 1:
		return false
	var leap := (year % 4 == 0 and year % 100 != 0) or year % 400 == 0
	var days := [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	return day <= int(days[month - 1])


static func canonical(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for key in value:
			out[str(key)] = canonical(value[key])
		return out
	if value is Array:
		return (value as Array).map(func(item): return canonical(item))
	if value is float and whole(value) and absf(value) < 9007199254740992.0:
		return int(value)
	return value


static func canonical_text(club: Dictionary) -> String:
	return JSON.stringify(canonical(club), "", true)


static func fingerprint(club: Dictionary) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(canonical_text(club).to_utf8_buffer())
	return hashing.finish().hex_encode()


static func new_uuid() -> String:
	return uuid_of(Crypto.new().generate_random_bytes(16))


static func uuid_of(source: PackedByteArray) -> String:
	var bytes := source.slice(0, 16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4),
		hex.substr(16, 4), hex.substr(20, 12)]
