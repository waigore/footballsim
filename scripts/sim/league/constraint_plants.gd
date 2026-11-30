class_name ConstraintPlants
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


static func apply_sql(spec: Dictionary, binds: Array = []) -> void:
	for raw in spec.get("sql", []):
		if raw is Dictionary:
			var args: Array = []
			for key in (raw as Dictionary).get("binds", []):
				args.append(_bind(str(key), binds))
			PLDatabase.execute(str((raw as Dictionary).get("sql", "")), args)
		else:
			PLDatabase.execute(str(raw), binds)


static func _bind(key: String, binds: Array) -> Variant:
	if key.is_valid_int():
		var index := key.to_int()
		return binds[index] if index < binds.size() else key
	for bind in binds:
		if bind is Dictionary and (bind as Dictionary).has(key):
			return (bind as Dictionary)[key]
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
