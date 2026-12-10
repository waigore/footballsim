class_name CompetitionProjectionMemo
extends RefCounted


static var _store: Dictionary = {}
static var _cap := 24


static func key(season: LeagueSeason, parts: String) -> String:
	if season == null:
		return ""
	return "%d|%s|%d" % [season.get_instance_id(), parts, PLDatabase.write_stamp]


static func hit(kind: String, key: String) -> Dictionary:
	if key == "":
		return {}
	var found: Dictionary = _store.get("%s|%s" % [kind, key], {})
	return found.duplicate(true)


static func keep(kind: String, key: String, out: Dictionary) -> Dictionary:
	if key != "":
		if _store.size() >= _cap:
			_store.clear()
		_store["%s|%s" % [kind, key]] = out
	return out.duplicate(true)
