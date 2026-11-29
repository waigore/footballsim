class_name AvailabilityPlants
extends RefCounted


const PATH := "res://data/availability_plants.json"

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


static func scope(spec: Dictionary, fallback: String = "ban") -> String:
	return str(spec.get("scope", fallback))


static func overrides(spec: Dictionary) -> Dictionary:
	var raw = spec.get("overrides", {})
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


static func apply_sql(spec: Dictionary, club_id: String) -> void:
	for raw in spec.get("sql", []):
		if typeof(raw) == TYPE_DICTIONARY:
			var binds: Array = []
			for bind in (raw as Dictionary).get("binds", []):
				binds.append(club_id if str(bind) == "club" else str(bind))
			PLDatabase.execute(str((raw as Dictionary).get("sql", "")), binds)
		else:
			var args: Array = []
			for _i in range(str(raw).count("?")):
				args.append(club_id)
			PLDatabase.execute(str(raw), args)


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
