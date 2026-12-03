class_name JobEpisode
extends RefCounted


static func available() -> bool:
	return not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'job_episode';").is_empty()


static func ensure(kind: String, club_id: String, manager_id: String, date: String,
		state: String, reason: String, terms: Dictionary = {}) -> String:
	if not available() or club_id == "":
		return ""
	var existing := latest(club_id, kind)
	if not existing.is_empty():
		update(str(existing.get("id", "")), {"manager_id": manager_id, "state": state,
			"reason": reason, "date": date, "terms": JSON.stringify(terms)})
		return str(existing.get("id", ""))
	var id := JobIds.episode_id()
	PLDatabase.execute(
		"INSERT INTO job_episode (id, club_id, manager_id, kind, state, reason, date, terms, "
		+ "timeline) VALUES (?, ?, ?, ?, ?, ?, ?, ?, '[]');",
		[id, club_id, manager_id, kind, state, reason, date, JSON.stringify(terms)])
	return id


static func latest(club_id: String, kind: String) -> Dictionary:
	if not available() or club_id == "":
		return {}
	return PLDatabase.row(
		"SELECT * FROM job_episode WHERE club_id = ? AND kind = ? ORDER BY date DESC, id DESC "
		+ "LIMIT 1;", [club_id, kind])


static func one(id: String) -> Dictionary:
	if id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM job_episode WHERE id = ?;", [id])


static func update(id: String, fields: Dictionary) -> void:
	if id == "":
		return
	var sets: Array = []
	var binds: Array = []
	for key in ["manager_id", "state", "reason", "date", "terms", "timeline"]:
		if fields.has(key):
			sets.append("%s = ?" % key)
			binds.append(fields[key])
	if sets.is_empty():
		return
	binds.append(id)
	PLDatabase.execute("UPDATE job_episode SET " + ", ".join(sets) + " WHERE id = ?;", binds)


static func append(id: String, text: String) -> void:
	if id == "" or text == "":
		return
	var row := one(id)
	if row.is_empty():
		return
	var parsed: Variant = JSON.parse_string(str(row.get("timeline", "[]")))
	var lines: Array = parsed if parsed is Array else []
	lines.append(text)
	update(id, {"timeline": JSON.stringify(lines)})


static func timeline(row: Dictionary) -> Array:
	var parsed: Variant = JSON.parse_string(str(row.get("timeline", "[]")))
	return parsed if parsed is Array else []


static func terms(row: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(str(row.get("terms", "{}")))
	return parsed if parsed is Dictionary else {}
