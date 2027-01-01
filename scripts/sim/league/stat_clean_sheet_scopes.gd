class_name StatCleanSheetScopes
extends RefCounted

const ID_CLEAN := "C-STAT-08"


static func clean_sheets(ctx: Dictionary) -> Array:
	var found: Array = []
	if bool(ctx.get("bad_clean_sheets", false)):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"a planted credit broke the clean sheet ledger"))
	if PLDatabase.get_db() == null:
		return found
	if not PLDatabase.table_exists("league_player_stat"):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"league_player_stat is missing its clean sheet column"))
		return found
	if not LeagueSaveSchema.columns("league_player_stat").has("clean_sheets"):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"league_player_stat is missing the clean_sheets column"))
		return found
	for row in PLDatabase.rows(
			"SELECT player_id, club_id, apps, clean_sheets FROM league_player_stat "
			+ "WHERE clean_sheets < 0 OR clean_sheets > apps LIMIT 8;"):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"%s holds %d clean sheets for %d appearances" % [
				str(row.get("player_id", "")), int(row.get("clean_sheets", 0)),
				int(row.get("apps", 0))]))
	for row in PLDatabase.rows(
			"SELECT s.player_id FROM league_player_stat s JOIN player p ON p.id = s.player_id "
			+ "WHERE s.clean_sheets > 0 AND p.role <> 'GK' AND p.pos <> 'GK' LIMIT 8;"):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"outfielder %s was credited a clean sheet" % str(row.get("player_id", ""))))
	if PLDatabase.table_exists("league_fixture"):
		keep_shutouts(found)
	check_archive(found)
	check_defaults(found)
	return found


static func keep_shutouts(found: Array) -> void:
	var shutouts := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, home_club_id, away_club_id, home_goals, away_goals "
			+ "FROM league_fixture WHERE status = 'played' AND result_kind = '';"):
		var comp := str(row.get("competition_id", ""))
		if int(row.get("away_goals", 0)) == 0:
			var home := "%s|%s" % [comp, str(row.get("home_club_id", ""))]
			shutouts[home] = int(shutouts.get(home, 0)) + 1
		if int(row.get("home_goals", 0)) == 0:
			var away := "%s|%s" % [comp, str(row.get("away_club_id", ""))]
			shutouts[away] = int(shutouts.get(away, 0)) + 1
	for row in PLDatabase.rows(
			"SELECT competition_id, club_id, COALESCE(SUM(clean_sheets), 0) AS total "
			+ "FROM league_player_stat GROUP BY competition_id, club_id;"):
		var key := "%s|%s" % [str(row.get("competition_id", "")),
			str(row.get("club_id", ""))]
		if int(row.get("total", 0)) > int(shutouts.get(key, 0)):
			found.append(ConstraintDomain.breach(ID_CLEAN,
				"%s credits %d keeper clean sheets for %d shutouts" % [
					key, int(row.get("total", 0)), int(shutouts.get(key, 0))]))


static func check_archive(found: Array) -> void:
	if not PLDatabase.table_exists("player_season_archive"):
		return
	if not LeagueSaveSchema.columns("player_season_archive").has("clean_sheets"):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"player_season_archive is missing the clean_sheets column"))
		return
	for row in PLDatabase.rows(
			"SELECT player_id, apps, clean_sheets FROM player_season_archive "
			+ "WHERE clean_sheets < 0 OR clean_sheets > apps LIMIT 8;"):
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"archived %s holds %d clean sheets for %d appearances" % [
				str(row.get("player_id", "")), int(row.get("clean_sheets", 0)),
				int(row.get("apps", 0))]))


static func check_defaults(found: Array) -> void:
	_check_default(found, "league_player_stat")
	_check_default(found, "player_season_archive")


static func _check_default(found: Array, table: String) -> void:
	if not PLDatabase.table_exists(table):
		return
	var default_ok := false
	for raw in PLDatabase.rows("PRAGMA table_info(%s);" % table):
		var column: Dictionary = raw
		if str(column.get("name", "")) == "clean_sheets":
			default_ok = str(column.get("dflt_value", "")).replace("'", "") == "0"
	if not default_ok:
		found.append(ConstraintDomain.breach(ID_CLEAN,
			"%s clean_sheets does not default to zero" % table))
