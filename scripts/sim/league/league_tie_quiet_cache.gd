class_name LeagueTieQuietCache
extends RefCounted


static var enabled := false
static var _epoch := -1
static var _cache: Dictionary = {}
static var _fixtures: Dictionary = {}
static var _ties: Dictionary = {}
static var _deferred_rounds: Dictionary = {}
static var _deferred_tie_rows: Array = []
static var _deferred_fixture_rows: Array = []
static var _member_adds: Array = []
static var _member_clears: Array = []


static func begin() -> void:
	enabled = true
	_epoch = PLDatabase.db_epoch
	_clear()
	LeagueUefaTable.quiet_begin()
	_prime_rounds()


static func end() -> void:
	enabled = false
	_clear()
	LeagueUefaTable.quiet_end()
	_epoch = -1


static func _clear() -> void:
	_cache.clear()
	_fixtures.clear()
	_ties.clear()
	_deferred_rounds.clear()
	_deferred_tie_rows.clear()
	_deferred_fixture_rows.clear()
	_member_adds.clear()
	_member_clears.clear()


static func _ensure() -> void:
	if _epoch != PLDatabase.db_epoch:
		_cache.clear()
		_fixtures.clear()
		_ties.clear()
		LeagueUefaTable.quiet_clear()
		_epoch = PLDatabase.db_epoch


static func _prime_rounds() -> void:
	for row in PLDatabase.rows(
			"SELECT r.competition_id, r.round_id, COUNT(t.tie_index) AS n, "
			+ "SUM(CASE WHEN t.winner_club_id <> '' THEN 1 ELSE 0 END) AS done "
			+ "FROM cup_round r LEFT JOIN cup_tie t ON t.competition_id = r.competition_id "
			+ "AND t.round_id = r.round_id GROUP BY r.competition_id, r.round_id;"):
		var cid := str(row.get("competition_id", ""))
		var rid := str(row.get("round_id", ""))
		_cache["has|" + cid + "|" + rid] = true
		_cache["stage|" + cid + "|" + rid] = true
		var total := int(row.get("n", 0))
		var done := int(row.get("done", 0)) if row.get("done", null) != null else 0
		_cache["complete|" + cid + "|" + rid] = total > 0 and done >= total


static func prime_competitions(ids: Array) -> void:
	if not enabled:
		return
	_ensure()
	for raw in ids:
		var cid := str(raw)
		if cid == "":
			continue
		for round_id in CompetitionRules.round_ids(cid):
			var rid := str(round_id)
			if not _cache.has("has|" + cid + "|" + rid):
				_cache["has|" + cid + "|" + rid] = false
			if not _cache.has("stage|" + cid + "|" + rid):
				_cache["stage|" + cid + "|" + rid] = false
			if not _fixtures.has("fix|" + cid + "|" + rid):
				_fixtures["fix|" + cid + "|" + rid] = []
			if not _ties.has("ties|" + cid + "|" + rid):
				_ties["ties|" + cid + "|" + rid] = []


static func preload_active(ids: Array) -> void:
	if not enabled or ids.is_empty():
		return
	_ensure()
	for row in PLDatabase.select_in(
			"SELECT id, competition_id, kickoff, kickoff_time, stage, leg, matchday, "
			+ "home_club_id, away_club_id FROM league_fixture WHERE status <> 'played' AND",
			"competition_id", ids, " ORDER BY competition_id, stage, kickoff, kickoff_time, id;"):
		var key := "fix|" + str(row["competition_id"]) + "|" + str(row["stage"])
		if not _fixtures.has(key):
			_fixtures[key] = []
		(_fixtures[key] as Array).append(row)
	for row in PLDatabase.select_in(
			"SELECT * FROM cup_tie WHERE", "competition_id", ids,
			" ORDER BY competition_id, round_id, tie_index;"):
		var key := "ties|" + str(row["competition_id"]) + "|" + str(row["round_id"])
		if not _ties.has(key):
			_ties[key] = []
		(_ties[key] as Array).append(row)


static func lookup(key: String) -> Variant:
	if not enabled:
		return null
	_ensure()
	if _cache.has(key):
		return _cache[key]
	return null


static func put(key: String, value: Variant) -> void:
	if not enabled:
		return
	_ensure()
	_cache[key] = value


static func fixtures_for(competition_id: String, stage: String) -> Variant:
	if not enabled:
		return null
	_ensure()
	var key := "fix|" + competition_id + "|" + stage
	if not _fixtures.has(key):
		return null
	return _fixtures[key]


static func ties_for(competition_id: String, round_id: String) -> Variant:
	if not enabled:
		return null
	_ensure()
	var key := "ties|" + competition_id + "|" + round_id
	if not _ties.has(key):
		return null
	return _ties[key]


static func note_round(competition_id: String, round_id: String) -> void:
	if not enabled:
		return
	_ensure()
	_cache["has|" + competition_id + "|" + round_id] = true
	_cache["stage|" + competition_id + "|" + round_id] = true
	_cache["complete|" + competition_id + "|" + round_id] = false


static func note_stage(competition_id: String, round_id: String) -> void:
	if not enabled:
		return
	_ensure()
	_cache["stage|" + competition_id + "|" + round_id] = true
	_cache["has|" + competition_id + "|" + round_id] = true
	_cache["stage_done|" + competition_id + "|" + round_id] = false
	_fixtures.erase("fix|" + competition_id + "|" + round_id)
	_ties.erase("ties|" + competition_id + "|" + round_id)


static func note_install(competition_id: String, round_id: String, position: int,
		season_index: int, tie_rows: Array, fixture_rows: Array, defer_store: bool) -> void:
	if not enabled:
		return
	_ensure()
	_ties["ties|" + competition_id + "|" + round_id] = tie_rows.duplicate(true)
	_fixtures["fix|" + competition_id + "|" + round_id] = fixture_rows.duplicate(true)
	_deferred_rounds["%s\u001f%s" % [competition_id, round_id]] = {
		"competition_id": competition_id, "round_id": round_id,
		"position": position, "status": "open", "season_index": season_index}
	if defer_store:
		_deferred_tie_rows.append_array(tie_rows)
		_deferred_fixture_rows.append_array(fixture_rows)


static func invalidate_complete(competition_id: String, round_id: String) -> void:
	if enabled:
		_cache.erase("complete|" + competition_id + "|" + round_id)


static func invalidate_stage_complete(competition_id: String, round_id: String) -> void:
	if enabled:
		_cache.erase("stage_done|" + competition_id + "|" + round_id)


static func forget_groups(competition_id: String) -> void:
	if not enabled or competition_id == "":
		return
	_ensure()
	for prefix in ["groups_of|", "group_members|", "group_of_map|", "group_table|",
			"group_has|", "gf_groups|", "gf_members|", "gf_group_of_map|"]:
		var tag := str(prefix) + competition_id
		for key in _cache.keys():
			var k := str(key)
			if k == tag or k.begins_with(tag + "|"):
				_cache.erase(key)


static func buffer_member_rows(rows: Array) -> void:
	if enabled:
		_member_adds.append_array(rows)


static func buffer_member_clear(competition_id: String, role: String) -> void:
	if enabled:
		_member_clears.append([competition_id, role])


static func put_winners(competition_id: String, round_id: String, winners: Array,
		losers: Array) -> void:
	if not enabled:
		return
	_ensure()
	_cache["winners|" + competition_id + "|" + round_id] = winners.duplicate()
	_cache["losers|" + competition_id + "|" + round_id] = losers.duplicate()


static func winners_for(competition_id: String, round_id: String) -> Variant:
	return lookup("winners|" + competition_id + "|" + round_id)


static func losers_for(competition_id: String, round_id: String) -> Variant:
	return lookup("losers|" + competition_id + "|" + round_id)


static func take_deferred() -> Dictionary:
	var out := {
		"rounds": _deferred_rounds.values(),
		"ties": _deferred_tie_rows.duplicate(true),
		"fixtures": _deferred_fixture_rows.duplicate(true),
		"member_adds": _member_adds.duplicate(true),
		"member_clears": _member_clears.duplicate(true),
	}
	_deferred_rounds.clear()
	_deferred_tie_rows.clear()
	_deferred_fixture_rows.clear()
	_member_adds.clear()
	_member_clears.clear()
	return out
