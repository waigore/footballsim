class_name TestPlants
extends RefCounted


static var _cache := {}


static func all(path: String) -> Array:
	_ensure(path)
	var out: Array = _cache.get(path, [])
	return out


static func plant(path: String, name: String) -> Dictionary:
	for spec in all(path):
		if str(spec.get("name", "")) == name:
			return spec
	return {}


static func expected(spec: Dictionary) -> Array:
	var out: Array = []
	for raw_id in spec.get("expected", []):
		out.append(str(raw_id))
	return out


static func miss(spec: Dictionary) -> bool:
	return bool(spec.get("miss", false))


static func scope(spec: Dictionary, fallback: String = "") -> String:
	return str(spec.get("scope", fallback))


static func overrides(spec: Dictionary) -> Dictionary:
	var raw: Variant = spec.get("overrides", {})
	return raw if raw is Dictionary else {}


static func apply_sql(spec: Dictionary, binds: Variant = null) -> void:
	for raw in spec.get("sql", []):
		if raw is Dictionary:
			var args: Array = []
			for key in (raw as Dictionary).get("binds", []):
				args.append(_named(str(key), binds))
			PLDatabase.execute(str((raw as Dictionary).get("sql", "")), args)
		else:
			PLDatabase.execute(str(raw), binds if binds is Array else [])


static func _named(key: String, binds: Variant) -> Variant:
	if binds is Dictionary:
		return (binds as Dictionary).get(key, key)
	if key.is_valid_int() and binds is Array:
		var index := key.to_int()
		return (binds as Array)[index] if index < (binds as Array).size() else key
	return key


static func _ensure(path: String) -> void:
	if _cache.has(path):
		return
	_cache[path] = []
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		return
	var doc: Variant = JSON.parse_string(text)
	if not doc is Dictionary:
		return
	for spec in (doc as Dictionary).get("plants", []):
		if spec is Dictionary:
			(_cache[path] as Array).append(spec)
