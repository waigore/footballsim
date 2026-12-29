class_name SeasonMidseasonLeagueStage
extends RefCounted


static func step(state: Dictionary) -> void:
	var ids: Array = state["league_ids"]
	var index := int(state["league_index"])
	if index >= ids.size():
		var flush: SeasonMidseasonFlush = state["flush"]
		if not bool(state.get("tables_locked", false)):
			state["tables_locked"] = true
			flush.apply_table_locks_and_penalties()
			return
		if flush.flush_tables("", 250) > 0:
			return
		state["phase"] = "cups"
		return
	var cleanup: Dictionary = state.get("league_cleanup", {})
	if not cleanup.is_empty():
		var cleanup_flush: SeasonMidseasonFlush = state["flush"]
		var cleanup_cid := str(cleanup["cid"])
		if int(cleanup["fixtures"]) > 0:
			if cleanup_flush.flush_fixtures(cleanup_cid, "", 500) > 0:
				return
			cleanup["fixtures"] = 0
		if int(cleanup["stats"]) > 0:
			if cleanup_flush.flush_stats(500, cleanup_cid) > 0:
				return
			cleanup["stats"] = 0
		if int(cleanup["forms"]) > 0:
			if cleanup_flush.flush_forms(500) > 0:
				return
			cleanup["forms"] = 0
		state["league_cleanup"] = {}
		state["league_index"] = index + 1
		state["league_current"] = ""
		return
	var cid := str(ids[index])
	if str(state.get("league_current", "")) != cid:
		state["league_current"] = cid
		state["league_fixtures"] = _load_league_rows(state, cid)
		state["league_pos"] = 0
		state["league_split_checked"] = false
		state["league_ties"] = {}
		state["league_ties_loaded"] = false
	var fixtures: Array = state["league_fixtures"]
	var pos := int(state["league_pos"])
	if pos < fixtures.size():
		var row: Array = fixtures[pos]
		state["league_pos"] = pos + 1
		_settle_league_fixture(state, cid, row)
		var burst: SeasonMidseasonFlush = state["flush"]
		if burst.fixtures.size() >= 120:
			burst.flush_fixtures(cid, "", 120)
		return
	if not bool(state["league_split_checked"]):
		state["league_split_checked"] = true
		_league_split(state, cid)
		return
	state["league_cleanup"] = {"cid": cid, "fixtures": 1, "stats": 1, "forms": 1}
	return


static func _load_league_rows(state: Dictionary, cid: String) -> Array:
	var row := PLDatabase.row(
		"SELECT json_group_array(json_array(id, kickoff, kickoff_time, stage, leg, "
		+ "home_club_id, away_club_id)) AS rows FROM (SELECT id, kickoff, kickoff_time, "
		+ "stage, leg, home_club_id, away_club_id FROM league_fixture WHERE status <> 'played' "
		+ "AND kickoff < ? AND competition_id = ? ORDER BY kickoff, kickoff_time, id);",
		[str(state["epoch"]), cid])
	var raw := str(row.get("rows", "[]"))
	if raw == "" or raw == "null":
		return []
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Array else []


static func _settle_league_fixture(state: Dictionary, cid: String, row: Array) -> void:
	var stage := str(row[3])
	if stage == "":
		SeasonMidseasonPlay.simulate_league(state, cid, str(row[0]), str(row[5]), str(row[6]),
			str(row[1]))
		return
	var fx := {"id": str(row[0]), "competition_id": cid, "kickoff": str(row[1]),
		"kickoff_time": str(row[2]), "stage": stage, "leg": int(row[4]),
		"home_club_id": str(row[5]), "away_club_id": str(row[6])}
	if not bool(state.get("league_ties_loaded", false)):
		var ties := {}
		for tie_row in PLDatabase.rows(
				"SELECT * FROM cup_tie WHERE competition_id = ? ORDER BY tie_index;", [cid]):
			ties["%s\u001f%d" % [str(tie_row.get("round_id", "")),
				int(tie_row.get("tie_index", 0))]] = tie_row
		state["league_ties"] = ties
		state["league_ties_loaded"] = true
	var tie_index := LeagueTieStore.tie_index_of(str(fx.get("id", "")))
	var key := "%s\u001f%d" % [stage, tie_index]
	var ties: Dictionary = state["league_ties"]
	var tie: Dictionary = ties.get(key, {})
	if tie.is_empty():
		SeasonMidseasonPlay.simulate_plain(state, fx)
	else:
		ties[key] = SeasonMidseasonPlay.simulate_tie(state, fx, tie)
	var any := false
	var complete := true
	for raw in ties.keys():
		if not str(raw).begins_with(stage + "\u001f"):
			continue
		any = true
		if str((ties[raw] as Dictionary).get("winner_club_id", "")) == "":
			complete = false
	if any and complete:
		var flush: SeasonMidseasonFlush = state["flush"]
		flush.flush_fixtures(cid, stage)
		flush.flush_ties(cid, stage)
		LeagueFinalsSeries.after_played(state["season"], fx)
		state["league_ties_loaded"] = false
		state["league_ties"] = {}
		(state["league_fixtures"] as Array).append_array(_load_league_rows(state, cid))


static func _league_split(state: Dictionary, cid: String) -> void:
	var season: LeagueSeason = state["season"]
	var rules: Dictionary = season.save.rules_for(cid)
	var may := int(rules.get("split_after", 0)) > 0 or LeagueFinalsRules.has_finals(cid) \
		or (rules.get("finals") is Dictionary and not (rules["finals"] as Dictionary).is_empty())
	if not may:
		return
	var flush: SeasonMidseasonFlush = state["flush"]
	flush.flush_fixtures(cid)
	flush.flush_ties(cid)
	flush.flush_tables(cid)
	if not LeagueSplits.maybe_apply_for(season, cid):
		return
	state["league_ties_loaded"] = false
	state["league_ties"] = {}
	(state["league_fixtures"] as Array).append_array(_load_league_rows(state, cid))
