class_name DevelopmentArchetypes
extends RefCounted


const KEYS := ["wonderkid", "average_starter", "late_bloomer", "declining_veteran"]
const ROLE := "CM"
const GLOVE_VALUE := 12
const MIN_PEAK := 23.0
const MAX_PEAK := 33.0
const MIN_GRADE := 1
const MAX_GRADE := 5

const SPECS := {
	"wonderkid": {
		"name": "WONDERKID", "tag": "EARLY RISE", "phase": "GROWING · EARLY RISE",
		"title": "WONDERKID · EARLY RISE", "start_age": 17.0, "now_age": 18.0,
		"end_age": 35.0, "peak_age": 26.0, "grade": 5, "mentored": true,
		"seed": 1701, "start_level": 71, "ceiling_level": 90,
	},
	"average_starter": {
		"name": "AVERAGE STARTER", "tag": "PRIME", "phase": "PEAK · STEADY PRIME",
		"title": "AVERAGE STARTER · PRIME", "start_age": 18.0, "now_age": 25.0,
		"end_age": 36.0, "peak_age": 27.0, "grade": 3, "mentored": false,
		"seed": 2502, "start_level": 65, "ceiling_level": 76,
	},
	"late_bloomer": {
		"name": "LATE BLOOMER", "tag": "LATE PEAK", "phase": "GROWING · LATE PEAK",
		"title": "LATE BLOOMER · LATE PEAK", "start_age": 18.0, "now_age": 24.0,
		"end_age": 37.0, "peak_age": 31.5, "grade": 4, "mentored": true,
		"seed": 3103, "start_level": 65, "ceiling_level": 80,
	},
	"declining_veteran": {
		"name": "DECLINING VETERAN", "tag": "PAST PEAK", "phase": "DECLINING · PAST PEAK",
		"title": "DECLINING VETERAN · PAST PEAK", "start_age": 20.0, "now_age": 32.0,
		"end_age": 37.0, "peak_age": 27.0, "grade": 3, "mentored": false,
		"seed": 3204, "start_level": 70, "ceiling_level": 85,
	},
}

static var _presets: Dictionary = {}
static var _curves: Array = []


static func keys() -> Array:
	return KEYS.duplicate()


static func preset(key: String) -> Dictionary:
	return _preset(key).duplicate(true)


static func presets() -> Dictionary:
	var out := {}
	for key in KEYS:
		out[key] = preset(key)
	return out


static func curves() -> Array:
	if _curves.is_empty():
		_curves = fresh()
	return _curves


static func fresh() -> Array:
	var out: Array = []
	for key in KEYS:
		out.append(_build(key))
	return out


static func example(key: String) -> Dictionary:
	for item in curves():
		if str((item as Dictionary).get("key", "")) == key:
			return (item as Dictionary).duplicate(true)
	return {}


static func clear_cache() -> void:
	_presets = {}
	_curves = []


static func _preset(key: String) -> Dictionary:
	if _presets.has(key):
		return _presets[key] as Dictionary
	var spec: Dictionary = SPECS.get(key, {})
	if spec.is_empty():
		return {}
	var subs := {}
	var ceiling := {}
	var floor_map := {}
	for raw_stat in DevelopmentFamilies.keys():
		var stat := str(raw_stat)
		var frozen := DevelopmentFamilies.frozen(stat, ROLE)
		var start := GLOVE_VALUE if frozen else int(spec.get("start_level", 65))
		var cap := start if frozen else maxi(start, int(spec.get("ceiling_level", 80)))
		subs[stat] = start
		ceiling[stat] = cap
		floor_map[stat] = clampf(0.55 * float(start), 20.0, 55.0)
	var grade := int(spec.get("grade", 3))
	var out: Dictionary = spec.duplicate(true)
	out["key"] = key
	out["role"] = ROLE
	out["grade"] = grade
	out["grades"] = {"facilities": grade, "coaching": grade, "mentoring": grade}
	out["has_mentor"] = bool(spec.get("mentored", false))
	out["subs"] = subs
	out["ceiling"] = ceiling
	out["floor"] = floor_map
	out["floor_map"] = floor_map.duplicate(true)
	_presets[key] = out
	return out


static func _build(key: String) -> Dictionary:
	var spec := _preset(key)
	if spec.is_empty():
		return {}
	var start_age := float(spec.get("start_age", 16.0))
	var now_age := float(spec.get("now_age", 20.0))
	var end_age := float(spec.get("end_age", 35.0))
	var peak_age := float(spec.get("peak_age", 27.0))
	var raw := DevelopmentCurve.project(spec["subs"], spec["ceiling"], spec["floor_map"],
		peak_age, ROLE, spec["grades"], bool(spec.get("has_mentor", false)),
		start_age, end_age, int(spec.get("seed", 0)), "archetype:%s" % key, 0)
	var points: Array = []
	var history: Array = []
	var projection: Array = []
	var values: Array = []
	var current_ovr := 0
	for raw_point in raw:
		var point_data: Dictionary = raw_point
		var age := float(point_data.get("age", start_age))
		var float_subs: Dictionary = point_data.get("subs", {})
		var int_subs := {}
		for raw_stat in float_subs:
			var stat := str(raw_stat)
			var value := clampi(FCRatings.half_up(float(float_subs[stat])), 1, 99)
			var cap := int((spec["ceiling"] as Dictionary).get(stat, 99))
			int_subs[stat] = mini(value, cap)
		var ovr := int(FCRatings.card(int_subs, ROLE, 1)["ovr"])
		var point := {"age": age, "ovr": ovr, "subs": int_subs}
		points.append(point)
		values.append(ovr)
		if age <= now_age + 0.0001:
			history.append({"age": age, "ovr": ovr})
		if age >= now_age - 0.0001:
			projection.append({"age": age, "ovr": ovr})
		if absf(age - now_age) <= 0.0001:
			current_ovr = ovr
	var bounds := DevelopmentCurve.bounds(values)
	var potential := int(FCRatings.card(spec["ceiling"], ROLE, 1)["ovr"])
	var out: Dictionary = spec.duplicate(true)
	out["age_min"] = start_age
	out["age_max"] = end_age
	out["peak"] = peak_age
	out["grades"] = (spec["grades"] as Dictionary).duplicate(true)
	out["subs"] = (spec["subs"] as Dictionary).duplicate(true)
	out["ceiling"] = (spec["ceiling"] as Dictionary).duplicate(true)
	out["floor_map"] = (spec["floor_map"] as Dictionary).duplicate(true)
	out["history"] = history
	out["projection"] = projection
	out["current"] = [now_age, current_ovr]
	out["points"] = points
	out["potential"] = potential
	out["y_min"] = int(bounds["y_min"])
	out["y_max"] = int(bounds["y_max"])
	return out
