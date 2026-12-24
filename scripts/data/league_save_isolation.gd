class_name LeagueSaveIsolation
extends RefCounted


const BANNED_TABLES := ["season_stat", "career_stat", "table_row", "fixture",
	"sim_player_stat", "sim_club_stat"]
const BANNED_META := ["snapshot_date", "source", "ratings_source"]


static func strip() -> bool:
	var changed := false
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for table in BANNED_TABLES:
		if _drop_table(table):
			changed = true
	if _has("metadata"):
		var before := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM metadata WHERE key IN "
			+ "('snapshot_date', 'source', 'ratings_source');").get("n", 0))
		if before > 0:
			PLDatabase.execute(
				"DELETE FROM metadata WHERE key IN "
				+ "('snapshot_date', 'source', 'ratings_source');")
			changed = true
	PLDatabase.transaction("COMMIT;")
	if changed:
		PLDatabase.execute("VACUUM;")
	return changed


static func _drop_table(table: String) -> bool:
	if not PLDatabase.table_exists(table):
		return false
	return PLDatabase.execute("DROP TABLE IF EXISTS %s;" % table)


static func _has(table: String) -> bool:
	return PLDatabase.table_exists(table)


static func banned_present() -> Dictionary:
	var seen := {}
	for row in PLDatabase.rows("SELECT name FROM sqlite_master WHERE type = 'table';"):
		seen[str(row.get("name", ""))] = true
	var tables: Array = []
	for table in BANNED_TABLES:
		if seen.has(table):
			tables.append(table)
	var keys := {}
	if seen.has("metadata"):
		for row in PLDatabase.rows("SELECT key FROM metadata;"):
			keys[str(row.get("key", ""))] = true
	var meta: Array = []
	for key in BANNED_META:
		if keys.has(key):
			meta.append(key)
	return {"tables": tables, "meta": meta}
