class_name LeagueSaveSchema
extends RefCounted


static func table_exists(name: String) -> bool:
	return PLDatabase.table_exists(name)


static func active_from_disk() -> Array:
	var out: Array = []
	if not table_exists("save_competition"):
		return hint()
	for row in PLDatabase.rows(
			"SELECT competition_id FROM save_competition WHERE active = 1 ORDER BY position, competition_id;"):
		out.append(str(row["competition_id"]))
	if not out.is_empty():
		return out
	return hint()


static func details_from_disk() -> Dictionary:
	var out := {}
	if not table_exists("save_competition"):
		return out
	var have := columns("save_competition")
	if not have.has("detail"):
		return out
	for row in PLDatabase.rows(
			"SELECT competition_id, detail FROM save_competition WHERE active = 1;"):
		var value := str(row.get("detail", "full"))
		out[str(row["competition_id"])] = "fast" if value == "fast" else "full"
	return out


static func pending_from_disk() -> Dictionary:
	var out := {}
	if not table_exists("save_competition"):
		return out
	var have := columns("save_competition")
	if not have.has("pending_detail"):
		return out
	for row in PLDatabase.rows(
			"SELECT competition_id, pending_detail FROM save_competition WHERE active = 1;"):
		var value := str(row.get("pending_detail", ""))
		if value == "full" or value == "fast":
			out[str(row["competition_id"])] = value
	return out


static func hint() -> Array:
	if table_exists("save_meta"):
		var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'competitions';")
		if not row.is_empty() and str(row.get("value", "")) != "":
			var out: Array = []
			for part in str(row["value"]).split(",", false):
				if part != "":
					out.append(part)
			if not out.is_empty():
				return out
	if columns("league_fixture").has("competition_id"):
		var fx := PLDatabase.row("SELECT competition_id FROM league_fixture WHERE competition_id <> '' LIMIT 1;")
		if not fx.is_empty():
			return [str(fx["competition_id"])]
	var comp := PLDatabase.row("SELECT id FROM competition ORDER BY rowid LIMIT 1;")
	return [str(comp.get("id", "PL"))] if not comp.is_empty() else ["PL"]


static func valid(wanted: Array) -> Array:
	var known: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition ORDER BY rowid;"):
		known.append(str(row["id"]))
	var out: Array = []
	for cid in wanted:
		var key := str(cid)
		if known.has(key) and not out.has(key):
			out.append(key)
	if out.is_empty():
		out.append("PL" if known.has("PL") or known.is_empty() else str(known[0]))
	return out


static func migrate() -> void:
	LeagueSaveMigrate.run()


static func ensure_schema(save: LeagueSave) -> void:
	LeagueSaveMigrate.ensure(save)


static func columns(table: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("PRAGMA table_info(%s);" % table):
		out[str(row["name"])] = true
	return out


static func add_column(table: String, column: String,
		spec: String = "INTEGER NOT NULL DEFAULT 0") -> void:
	var have := {}
	for row in PLDatabase.rows("PRAGMA table_info(%s);" % table):
		have[str(row["name"])] = true
	if have.has(column):
		return
	PLDatabase.execute("ALTER TABLE %s ADD COLUMN %s %s;" % [table, column, spec])


static func backfill(table: String, competition_id: String) -> void:
	if competition_id == "":
		return
	PLDatabase.execute(
		"UPDATE %s SET competition_id = ? WHERE competition_id = '' OR competition_id IS NULL;"
		% table, [competition_id])
