class_name CustomCompetitionFormats
extends RefCounted

const SHAPES := ["round_robin", "groups", "zoned_ac", "zoned", "closed"]
const SHAPE_NAMES := {"round_robin": "Round-Robin", "groups": "Groups", "zoned_ac": "Zoned A/C",
	"zoned": "Zoned table", "closed": "Closed"}
const PRESETS := {"single": ["round_robin", 1, 0, false], "double": ["round_robin", 2, 0, false],
	"triple": ["round_robin", 3, 0, false], "quadruple": ["round_robin", 4, 0, false],
	"groups": ["groups", 2, 0, false], "zoned_ac": ["zoned_ac", 1, 0, false],
	"zoned": ["zoned", 2, 0, false], "split": ["round_robin", 3, 2, false],
	"closed_finals": ["closed", 2, 0, true]}
const PRESET_NAMES := {"": "Keep current", "single": "Single Round-Robin",
	"double": "Classic Double Round-Robin", "triple": "Triple Round-Robin",
	"quadruple": "Quadruple Round-Robin", "groups": "Regional Groups",
	"zoned_ac": "Zoned Apertura/Clausura", "zoned": "Zoned Single Table",
	"split": "Split After Three Rounds", "closed_finals": "Closed With Finals"}
const TIEBREAKS := {"standard": ["points", "gd", "gf"],
	"h2h": ["points", "h2h_points", "h2h_gd", "h2h_gf", "gd", "gf"],
	"wins": ["points", "wins", "gd", "gf"], "goals": ["points", "gf", "gd"]}
const TIEBREAK_NAMES := {"standard": "Standard", "h2h": "H2H", "wins": "Wins", "goals": "Goals"}
const SHAPE_KEYS := ["groups", "zones", "zone_size", "annual_matchdays", "closed"]


static func shape(rules: Dictionary) -> String:
	if bool(rules.get("closed", false)):
		return "closed"
	if int(rules.get("zones", 0)) > 0:
		return "zoned_ac" if int(rules.get("annual_matchdays", 0)) > 0 else "zoned"
	return "groups" if int(rules.get("groups", 1)) > 1 else "round_robin"


static func per(rules: Dictionary) -> int:
	var n := int(rules.get("zone_size", 0)) if int(rules.get("zones", 0)) > 0 \
		else int(rules.get("clubs", 0))
	return maxi(n - 1 if n % 2 == 0 else n, 1)


static func meetings(rules: Dictionary) -> int:
	var base := int(rules.get("split_after", rules.get("matchdays", 0)))
	return clampi(roundi(float(base) / float(per(rules))), 1, 4)


static func bands(rules: Dictionary) -> int:
	if not rules.has("split_after"):
		return 0
	var raw: Variant = rules.get("split_bands", [])
	return (raw as Array).size() if raw is Array and not (raw as Array).is_empty() else 2


static func reshape(rules: Dictionary, meets: int) -> void:
	var clubs := int(rules.get("clubs", 0))
	var zones := int(rules.get("zones", 0))
	if zones > 0:
		rules["zone_size"] = clubs / zones
	var base := per(rules) * clampi(meets, 1, 4)
	if shape(rules) == "zoned_ac":
		rules["annual_matchdays"] = base * 2
	var split := bands(rules)
	if split > 0:
		_split_bands(rules, split)
		rules["split_after"] = base
		rules["matchdays"] = base + _band_rounds(rules)
	else:
		rules["matchdays"] = base
	if rules.get("finals") is Dictionary:
		var finals: Dictionary = rules["finals"]
		finals["qualifiers"] = clampi(int(finals.get("qualifiers", 4)), 2, maxi(clubs, 2))


static func _split_bands(rules: Dictionary, count: int) -> void:
	var clubs := int(rules.get("clubs", 0))
	rules.erase("split_bands")
	rules.erase("split_size")
	if count == 2:
		rules["split_size"] = maxi(clubs / 2, 2)
		return
	var out: Array = []
	for i in range(count):
		out.append(clubs / count + (1 if i < clubs % count else 0))
	rules["split_bands"] = out


static func _band_rounds(rules: Dictionary) -> int:
	var widest := int(rules.get("split_size", 0))
	for band in rules.get("split_bands", []):
		widest = maxi(widest, int(band))
	return maxi(widest - 1 if widest % 2 == 0 else widest, 1)


static func set_shape(rules: Dictionary, id: String, meets: int) -> void:
	for key in SHAPE_KEYS:
		rules.erase(key)
	match id:
		"groups":
			rules["groups"] = 2
		"zoned_ac":
			rules["zones"] = 2
			rules["annual_matchdays"] = 1
		"zoned":
			rules["zones"] = 2
		"closed":
			rules["closed"] = true
			for key in CustomCompetitionLinks.TOP_KEYS + CustomCompetitionLinks.BOTTOM_KEYS:
				rules[key] = 0
			rules.erase("playoff_format")
	reshape(rules, meets)


static func set_split(rules: Dictionary, count: int, meets: int) -> void:
	for key in ["split_after", "split_size", "split_bands", "split_points"]:
		if count == 0 or key != "split_points":
			rules.erase(key)
	if count > 0:
		rules["split_after"] = 1
		_split_bands(rules, count)
	reshape(rules, meets)


static func set_finals(rules: Dictionary, on: bool) -> void:
	rules.erase("finals")
	if on:
		rules["finals"] = {"qualifiers": mini(4, int(rules.get("clubs", 4))), "extra_time": true,
			"away_goals": false}


static func apply_preset(rules: Dictionary, id: String) -> int:
	var spec: Array = PRESETS.get(id, [])
	if spec.is_empty():
		return meetings(rules)
	set_split(rules, 0, int(spec[1]))
	set_shape(rules, str(spec[0]), int(spec[1]))
	set_split(rules, int(spec[2]), int(spec[1]))
	set_finals(rules, bool(spec[3]))
	return int(spec[1])


static func tiebreak(rules: Dictionary) -> String:
	var order: Array = rules.get("tiebreak_order", []) if rules.get("tiebreak_order") is Array \
		else []
	for id in TIEBREAKS:
		if TIEBREAKS[id] == order.map(func(t): return str(t)):
			return str(id)
	return "standard" if order.is_empty() else ""


static func set_winter(rules: Dictionary, on: bool) -> void:
	rules.erase("winter_break")
	if not on:
		return
	var start := str(rules.get("season_start", CustomCompetitionDefaults.SEASON_START))
	var year := int(start.substr(0, 4)) if start.length() >= 4 else 2026
	rules["winter_break"] = {"from": "%04d-12-22" % year, "to": "%04d-01-05" % (year + 1)}
