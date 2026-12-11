class_name SeasonAgeing
extends RefCounted


const RETIRE_FROM := 35
const RETIRE_CERTAIN := 40
const RETIRE_BASE := 0.4
const RETIRE_STEP := 0.15


static func apply(season: LeagueSeason, season_index: int, date: String) -> Dictionary:
	if season == null or season.save == null or not season.save.ensure_open():
		return {"aged": 0, "retired": 0}
	var aged := age_everyone(date)
	var retired := retire(season, season_index, date)
	return {"aged": aged, "retired": retired}


static func apply_hemisphere(season: LeagueSeason, season_index: int, comps: Array) -> Dictionary:
	if season == null or season.save == null or not season.save.ensure_open():
		return {"aged": 0, "retired": 0}
	if date_of(season) == "":
		return {"aged": 0, "retired": 0}
	var date := date_of(season)
	var aged := age_clubs(date, comps)
	var retired := retire_clubs(season, season_index, date, comps)
	return {"aged": aged, "retired": retired}


static func date_of(season: LeagueSeason) -> String:
	if season == null or season.save == null:
		return ""
	return str(season.save.current_date())


static func _club_ids(comps: Array) -> Array:
	var out: Array = []
	var wanted: Array = []
	for cid in comps:
		var competition_id := str(cid)
		if not wanted.has(competition_id):
			wanted.append(competition_id)
	if wanted.is_empty():
		return out
	var by_comp: Dictionary = {}
	for row in PLDatabase.select_in("SELECT id, competition_id FROM club WHERE",
			"competition_id", wanted):
		var key := str(row["competition_id"])
		var bucket: Array = by_comp.get(key, [])
		bucket.append(str(row["id"]))
		by_comp[key] = bucket
	for cid in comps:
		for club_id in (by_comp.get(str(cid), []) as Array):
			out.append(str(club_id))
	return out


static func age_clubs(date: String, comps: Array) -> int:
	var ids := _club_ids(comps)
	if ids.is_empty():
		return 0
	var marks := ",".join(PackedStringArray(ids.map(func(x): return "'%s'" % str(x))))
	PLDatabase.execute(
		"UPDATE player SET age = CAST((julianday(?) - julianday(date_of_birth)) / 365.25 AS INTEGER) "
		+ "WHERE club_id IN (" + marks + ") AND date_of_birth IS NOT NULL "
		+ "AND date_of_birth <> '' AND age IS NOT NULL;", [date])
	PLDatabase.execute(
		"UPDATE player SET age = age + 1 WHERE club_id IN (" + marks + ") AND age IS NOT NULL "
		+ "AND (date_of_birth IS NULL OR date_of_birth = '');")
	return ids.size()


static func retire_clubs(season: LeagueSeason, season_index: int, date: String,
		comps: Array) -> int:
	var ids := _club_ids(comps)
	if ids.is_empty():
		return 0
	var marks := ",".join(PackedStringArray(ids.map(func(x): return "'%s'" % str(x))))
	var seed := int(str(season.save.meta.get("seed", "0")))
	var count := 0
	for row in PLDatabase.rows(
			"SELECT id, club_id, age FROM player WHERE age >= ? AND club_id IN (" + marks
			+ ") ORDER BY id;", [RETIRE_FROM]):
		var age := int(row.get("age", 0))
		if chance(age) < 1.0 and roll(seed, str(row["id"]), season_index) >= chance(age):
			continue
		count += release(str(row["id"]), str(row["club_id"]), season_index, date)
	return count


static func age_everyone(date: String) -> int:
	if date == "":
		date = FixtureCalendar.date_from(FixtureCalendar.days_from("2026-07-01"))
	var dated := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE date_of_birth IS NOT NULL AND date_of_birth <> '';")
	PLDatabase.execute(
		"UPDATE player SET age = CAST((julianday(?) - julianday(date_of_birth)) / 365.25 AS INTEGER) "
		+ "WHERE date_of_birth IS NOT NULL AND date_of_birth <> '' AND age IS NOT NULL;",
		[date])
	PLDatabase.execute(
		"UPDATE player SET age = age + 1 WHERE age IS NOT NULL "
		+ "AND (date_of_birth IS NULL OR date_of_birth = '');")
	return int(dated.get("n", 0))


static func chance(age: int) -> float:
	if age >= RETIRE_CERTAIN:
		return 1.0
	if age < RETIRE_FROM:
		return 0.0
	return minf(RETIRE_BASE + RETIRE_STEP * float(age - RETIRE_FROM), 1.0)


static func retire(season: LeagueSeason, season_index: int, date: String) -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var count := 0
	for row in PLDatabase.rows(
			"SELECT id, club_id, age FROM player WHERE age >= ? ORDER BY id;", [RETIRE_FROM]):
		var age := int(row.get("age", 0))
		if chance(age) < 1.0 and roll(seed, str(row["id"]), season_index) >= chance(age):
			continue
		count += release(str(row["id"]), str(row["club_id"]), season_index, date)
	return count


static func roll(seed: int, player_id: String, season_index: int) -> float:
	var h := absi(seed) + season_index * 7919
	for i in range(player_id.length()):
		h = int((h * 31 + player_id.unicode_at(i)) % 2147483647)
	var rng := RandomNumberGenerator.new()
	rng.seed = h
	return rng.randf()


static func release(player_id: String, club_id: String, season_index: int, date: String) -> int:
	var competition_id := PLRepository.competition_of(club_id)
	_mark_retired(player_id, club_id)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, "
		+ "competition_id, kind, from_date, to_date) VALUES (?, ?, ?, ?, 'retired', '', ?);",
		[player_id, season_index, club_id, competition_id, date])
	PLDatabase.execute("DELETE FROM league_absence WHERE player_id = ?;", [player_id])
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ?;", [player_id])
	PLDatabase.execute("DELETE FROM player_contract WHERE player_id = ?;", [player_id])
	PLDatabase.execute("DELETE FROM player_registration WHERE player_id = ?;", [player_id])
	PlayerForm.delete_player(player_id)
	PLDatabase.execute("DELETE FROM player WHERE id = ?;", [player_id])
	return 1


static func _mark_retired(player_id: String, club_id: String) -> void:
	if player_id == "" or not PLDatabase.table_exists("player_interest"):
		return
	if PLDatabase.row(
			"SELECT player_id FROM player_interest WHERE player_id = ?;", [player_id]).is_empty():
		return
	var player := PLDatabase.row("SELECT name, age FROM player WHERE id = ?;", [player_id])
	var club_name := "FREE AGENT"
	if club_id != "":
		var found := str(PLDatabase.row(
			"SELECT name FROM club WHERE id = ?;", [club_id]).get("name", ""))
		if found != "":
			club_name = found
	var label := str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'season_label';").get("value", ""))
	LeaguePlayerInterest.note_retired_static(player_id, str(player.get("name", player_id)),
		club_name, int(player.get("age", 0)), label)
	PLDatabase.execute("DELETE FROM player_interest WHERE player_id = ?;", [player_id])
