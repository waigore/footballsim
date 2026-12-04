class_name LeagueRegions
extends RefCounted


const PATH := "res://data/league_regions.json"

const UNGROUPED := "UNGROUPED"

static var _records: Array = []
static var _loaded := false


static func regions() -> Array:
	var out: Array = []
	for record in _all():
		out.append(record.duplicate(true))
	return out


static func region_of(country: String) -> Dictionary:
	var found: Variant = _index().get(country, {})
	return (found as Dictionary).duplicate(true) if found is Dictionary else {}


static func region_id(country: String) -> String:
	return str(region_of(country).get("id", ""))


static func countries_in(region_id: String) -> Array:
	for record in _all():
		if str(record.get("id", "")) == region_id:
			return (record.get("countries", []) as Array).duplicate()
	return []


static func continental(region_id: String) -> Dictionary:
	for record in _all():
		if str(record.get("id", "")) == region_id:
			var entry: Variant = record.get("continental", {})
			return (entry as Dictionary).duplicate(true) if entry is Dictionary else {}
	return {}


static func label(region_id: String) -> String:
	for record in _all():
		if str(record.get("id", "")) == region_id:
			return str(record.get("label", ""))
	return UNGROUPED if region_id == UNGROUPED else ""


static func groups(nations: Array) -> Array:
	var seated := {}
	for country in nations:
		var id := region_id(str(country))
		seated[UNGROUPED if id == "" else id] = true
	var out: Array = []
	for record in _all():
		var id := str(record.get("id", ""))
		if not seated.has(id):
			continue
		seated.erase(id)
		var rows: Array = []
		for country in countries_in(id):
			if (nations as Array).has(country):
				rows.append(str(country))
		out.append({"id": id, "label": label(id), "countries": rows,
			"continental": continental(id)})
	if seated.has(UNGROUPED):
		var loose: Array = []
		for country in nations:
			if region_id(str(country)) == "":
				loose.append(str(country))
		out.append({"id": UNGROUPED, "label": UNGROUPED, "countries": loose, "continental": {}})
	return out


static func duplicates() -> Array:
	var seen := {}
	var out: Array = []
	for record in _all():
		for country in (record.get("countries", []) as Array):
			var name := str(country)
			if seen.has(name):
				out.append(name)
				continue
			seen[name] = str(record.get("id", ""))
	return out


static func install(records: Array = []) -> void:
	_records = records.duplicate(true) if not records.is_empty() else _read()
	_loaded = true


static func _all() -> Array:
	if not _loaded:
		install()
	return _records


static func _index() -> Dictionary:
	var out := {}
	for record in _all():
		for country in (record.get("countries", []) as Array):
			out[str(country)] = record
	return out


static func _read() -> Array:
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if not parsed is Dictionary:
		return []
	var rows: Array = (parsed as Dictionary).get("regions", [])
	var decorated: Array = []
	for i in range(rows.size()):
		var record: Variant = rows[i]
		if record is Dictionary:
			decorated.append({"order": int((record as Dictionary).get("order", 0)), "seat": i,
				"record": (record as Dictionary).duplicate(true)})
	decorated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["order"]) != int(b["order"]):
			return int(a["order"]) < int(b["order"])
		return int(a["seat"]) < int(b["seat"]))
	var ordered: Array = []
	for row in decorated:
		ordered.append((row as Dictionary)["record"])
	return ordered
