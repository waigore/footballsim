class_name LeagueRulesMigrate
extends "res://scripts/data/league_rules_store.gd"


static func run(default_competition: String = "") -> void:
	var columns := _columns("league_rules")
	if not columns.is_empty() and not columns.has("competition_id"):
		var owner := default_competition
		if owner == "":
			var meta := PLDatabase.row("SELECT value FROM metadata WHERE key = 'league_name';")
			owner = "LL" if str(meta.get("value", "")).to_lower().begins_with("la liga") else "PL"
		PLDatabase.transaction("BEGIN TRANSACTION;")
		PLDatabase.execute("ALTER TABLE league_rules RENAME TO league_rules_pre_multi;")
		PLDatabase.execute(CREATE_SQL)
		var old := PLDatabase.row("SELECT * FROM league_rules_pre_multi WHERE id = 1;")
		PLDatabase.execute("DROP TABLE league_rules_pre_multi;")
		PLDatabase.transaction("COMMIT;")
		if not old.is_empty():
			write(owner, normalize(old))
		return
	PLDatabase.execute(CREATE_SQL)

	var have := _columns("league_rules")
	for column in LINK_COLUMNS:
		if not have.has(column):
			var default := "1" if column == "groups" else "0"
			PLDatabase.execute("ALTER TABLE league_rules ADD COLUMN %s INTEGER NOT NULL DEFAULT %s;"
				% [column, default])

	for column in TEXT_COLUMNS:
		if not have.has(column):
			PLDatabase.execute("ALTER TABLE league_rules ADD COLUMN %s TEXT NOT NULL DEFAULT '';"
				% column)


static func _columns(table: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("PRAGMA table_info(%s);" % table):
		out[str(row["name"])] = true
	return out
