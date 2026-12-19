class_name LeaguePlanner
extends RefCounted


const PICK_CAP := 5


static func suggest(season: LeagueSeason) -> Array:
	return arm(season).get("ids", []) as Array


static func arm(season: LeagueSeason) -> Dictionary:
	var out := {"ids": [], "armed": 0}
	if season == null or season.record == null or season.save == null:
		return out
	var date := season.save.current_date()
	var stories := MatchStorylines.day(date)
	var picked: Array = []
	for id in (stories.get("entries", {}) as Dictionary).keys():
		var entry: Dictionary = (stories.get("entries", {}) as Dictionary)[id]
		if str(entry.get("phase", "")) != "pre":
			continue
		picked.append(entry)
	picked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a.get("rank", 99))
		var rb := int(b.get("rank", 99))
		if ra != rb:
			return ra < rb
		var wa := float(a.get("weight", 0.0))
		var wb := float(b.get("weight", 0.0))
		if not is_equal_approx(wa, wb):
			return wa > wb
		return str((a.get("fixture", {}) as Dictionary).get("id", "")) \
			< str((b.get("fixture", {}) as Dictionary).get("id", "")))
	var ids: Array = []
	for entry in picked.slice(0, PICK_CAP):
		var fx: Dictionary = entry.get("fixture", {})
		if str(fx.get("status", "")) == "played":
			continue
		var id := str(fx.get("id", ""))
		if id != "":
			ids.append(id)
	if ids.is_empty():
		return out
	season.record.fixtures.suggest(ids)
	var armed := 0
	var binds: Array = []
	for id in ids:
		var fx := season.record.fixtures.one(str(id))
		if fx.is_empty() or str(fx.get("status", "")) == "played":
			continue
		if str(fx.get("watch_choice", "")) == "auto":
			continue
		if str(fx.get("watch_choice", "unset")) == "unset":
			binds.append([1, "watch", str(id)])
		elif int(fx.get("watched", 0)) != 1:
			binds.append([1, str(fx.get("watch_choice", "watch")), str(id)])
		if int(fx.get("watched", 0)) != 1:
			armed += 1
	if not binds.is_empty():
		PLDatabase.update_many(
			"UPDATE league_fixture SET watched = ?, watch_choice = ? WHERE id = ?;", binds)
	season.record.save.touch()
	season.state_changed.emit()
	out["ids"] = ids
	out["armed"] = armed
	return out
