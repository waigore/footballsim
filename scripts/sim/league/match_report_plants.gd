class_name MatchReportPlants
extends RefCounted


const PATH := "res://data/match_report_plants.json"

static var _loaded := false
static var _plants: Array = []
static var _by_name: Dictionary = {}


static func all() -> Array:
	_ensure()
	return _plants


static func plant(name: String) -> Dictionary:
	_ensure()
	var spec = _by_name.get(name, {})
	return spec if typeof(spec) == TYPE_DICTIONARY else {}


static func expected(spec: Dictionary) -> Array:
	var out: Array = []
	for raw_id in spec.get("expected", []):
		out.append(str(raw_id))
	return out


static func miss(spec: Dictionary) -> bool:
	return bool(spec.get("miss", false))


static func scope(spec: Dictionary, fallback: String = "report") -> String:
	return str(spec.get("scope", fallback))


static func overrides(spec: Dictionary) -> Dictionary:
	var raw = spec.get("overrides", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func apply_sql(spec: Dictionary, bind: String = "") -> void:
	for raw in spec.get("sql", []):
		if typeof(raw) == TYPE_DICTIONARY:
			var statement := str((raw as Dictionary).get("sql", ""))
			var binds: Array = []
			var listed = (raw as Dictionary).get("binds", [])
			if typeof(listed) == TYPE_ARRAY and not (listed as Array).is_empty():
				for entry in listed:
					binds.append(bind if str(entry) == "club" else str(entry))
			elif bind != "":
				for _i in range(statement.count("?")):
					binds.append(bind)
			else:
				for _i in range(statement.count("?")):
					binds.append("")
			PLDatabase.execute(statement, binds)
		else:
			var statement := str(raw)
			var args: Array = []
			var fill := bind if bind != "" else ""
			for _i in range(statement.count("?")):
				args.append(fill)
			PLDatabase.execute(statement, args)


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var text := FileAccess.get_file_as_string(PATH)
	if text == "":
		return
	var doc = JSON.parse_string(text)
	if typeof(doc) != TYPE_DICTIONARY:
		return
	for spec in doc.get("plants", []):
		if typeof(spec) != TYPE_DICTIONARY:
			continue
		var name := str(spec.get("name", ""))
		if name == "":
			continue
		_plants.append(spec)
		_by_name[name] = spec
