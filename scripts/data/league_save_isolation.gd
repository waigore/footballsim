class_name LeagueSaveIsolation
extends RefCounted


const BANNED_TABLES := ["season_stat", "career_stat", "table_row", "fixture",
	"sim_player_stat", "sim_club_stat"]
const BANNED_META := ["snapshot_date", "source", "ratings_source"]


static func strip() -> bool:
	var changed := false
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for table in BANNED_TABLES:
		if PLDatabase.table_exists(table):
			PLDatabase.execute("DROP TABLE IF EXISTS %s;" % table)
			changed = true
	if PLDatabase.table_exists("metadata"):
		var marks := PackedStringArray()
		for _i in range(BANNED_META.size()):
			marks.append("?")
		var where := ",".join(marks)
		var present := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM metadata WHERE key IN (%s);" % where,
			BANNED_META).get("n", 0))
		if present > 0:
			PLDatabase.execute("DELETE FROM metadata WHERE key IN (%s);" % where, BANNED_META)
			changed = true
	PLDatabase.transaction("COMMIT;")
	if changed:
		PLDatabase.execute("VACUUM;")
	return changed


static func banned_present() -> Dictionary:
	var tables: Array = []
	for table in BANNED_TABLES:
		if PLDatabase.table_exists(table):
			tables.append(table)
	var meta: Array = []
	if PLDatabase.table_exists("metadata"):
		for key in BANNED_META:
			if not PLDatabase.row("SELECT key FROM metadata WHERE key = ?;", [key]).is_empty():
				meta.append(key)
	return {"tables": tables, "meta": meta}
