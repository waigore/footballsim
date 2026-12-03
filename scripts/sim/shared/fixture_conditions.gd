class_name FixtureConditions
extends RefCounted


const REGISTRY := "res://data/conditions_constraints.json"
const ORDER := ["clear", "cloudy", "rain", "wind", "snow"]
const DEFAULT_LADDER := {
	"clear": 1.0, "cloudy": 0.99, "rain": 0.94, "wind": 0.91, "snow": 0.84,
}
const DEFAULT_CLIMATE := {"clear": 60, "cloudy": 24, "rain": 11, "wind": 4, "snow": 1}
const DEFAULT_SNOW_MONTHS := [12, 1, 2]
const DEFAULT_PHYSICAL := {
	"clear": {"pass_sigma": 1.0, "shot_sigma": 1.0, "speed": 1.0, "parry": 0.0},
	"cloudy": {"pass_sigma": 1.0, "shot_sigma": 1.0, "speed": 1.0, "parry": 0.0},
	"rain": {"pass_sigma": 1.06, "shot_sigma": 1.0, "speed": 1.0, "parry": 0.06},
	"wind": {"pass_sigma": 1.10, "shot_sigma": 1.10, "speed": 1.0, "parry": 0.0},
	"snow": {"pass_sigma": 1.10, "shot_sigma": 1.0, "speed": 0.96, "parry": 0.0},
}

static var _config: Dictionary = {}


static func config() -> Dictionary:
	if not _config.is_empty():
		return _config
	var parsed: Variant = null
	var f := FileAccess.open(REGISTRY, FileAccess.READ)
	if f != null:
		parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and (parsed as Dictionary).get("conditions") is Dictionary:
		_config = (parsed as Dictionary)["conditions"]
	else:
		_config = {}
	return _config


static func reset() -> void:
	_config = {}


static func ladder() -> Dictionary:
	var raw: Variant = config().get("ladder", DEFAULT_LADDER)
	return raw as Dictionary if raw is Dictionary else DEFAULT_LADDER


static func climate() -> Dictionary:
	var raw: Variant = config().get("climate", DEFAULT_CLIMATE)
	return raw as Dictionary if raw is Dictionary else DEFAULT_CLIMATE


static func physical(weather: String) -> Dictionary:
	var table: Variant = config().get("physical", DEFAULT_PHYSICAL)
	var row: Variant = (table as Dictionary).get(weather, {}) if table is Dictionary else {}
	return row as Dictionary if row is Dictionary else {}


static func multiplier(weather: String) -> float:
	return float(ladder().get(weather, 1.0))


static func pass_sigma_factor(weather: String) -> float:
	return float(physical(weather).get("pass_sigma", 1.0))


static func shot_sigma_factor(weather: String) -> float:
	return float(physical(weather).get("shot_sigma", 1.0))


static func speed_factor(weather: String) -> float:
	return float(physical(weather).get("speed", 1.0))


static func parry_factor(weather: String) -> float:
	return float(physical(weather).get("parry", 0.0))


static func snow_months() -> Array:
	var raw: Variant = config().get("snow_months", DEFAULT_SNOW_MONTHS)
	return raw as Array if raw is Array else DEFAULT_SNOW_MONTHS


static func month_of(kickoff: String) -> int:
	if kickoff.length() < 7 or kickoff.substr(4, 1) != "-":
		return 0
	var text := kickoff.substr(5, 2)
	return int(text) if text.is_valid_int() else 0


static func pick(seed: int, fixture_key: String, kickoff: String) -> String:
	var mix := climate()
	var month := month_of(kickoff)
	var allow_snow := false
	for snow_month in snow_months():
		if int(snow_month) == month:
			allow_snow = true
	var entries: Array = []
	var total := 0.0
	for name in ORDER:
		if name == "snow" and not allow_snow:
			continue
		var weight := float(mix.get(name, 0.0))
		if weight <= 0.0:
			continue
		entries.append([name, weight])
		total += weight
	if entries.is_empty():
		return "clear"
	var rng := RandomNumberGenerator.new()
	rng.seed = hash_of(seed, fixture_key, kickoff)
	var roll := rng.randf() * total
	var acc := 0.0
	for entry in entries:
		acc += float(entry[1])
		if roll < acc:
			return str(entry[0])
	return str(entries[entries.size() - 1][0])


static func hash_of(seed: int, fixture_key: String, kickoff: String) -> int:
	var h := absi(int(seed)) % 2147483647
	var key := fixture_key + "|" + kickoff
	for i in range(key.length()):
		h = int((h * 31 + key.unicode_at(i)) % 2147483647)
	return h


static func of(seed: int, fixture_key: String, kickoff: String) -> Dictionary:
	var weather := pick(seed, fixture_key, kickoff)
	var out := {"weather": weather, "home": 1.0, "away": 1.0, "total": 1.0}
	if ConditionsConstraints.enabled:
		ConditionsConstraints.audit("resolver",
			{"seed": seed, "key": fixture_key, "kickoff": kickoff, "conditions": out})
	return out
