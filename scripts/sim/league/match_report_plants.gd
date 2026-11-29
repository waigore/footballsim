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


static func apply_sql(spec: Dictionary) -> void:
	for raw in spec.get("sql", []):
		if typeof(raw) == TYPE_DICTIONARY:
			_execute(str((raw as Dictionary).get("sql", "")),
				(raw as Dictionary).get("binds", []))
		else:
			_execute(str(raw), [])


static func _execute(statement: String, binds: Array) -> void:
	var args: Array = []
	if binds.is_empty():
		for _i in range(statement.count("?")):
			args.append("")
	else:
		for bind in binds:
			args.append(str(bind))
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
