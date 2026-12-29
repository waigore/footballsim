class_name SeasonMidseasonCups
extends RefCounted


const PHASES := {"UEFA": "conmebol", "CONMEBOL": "afc", "AFC": "flush"}


static func load_pending(competition_id: String, stage: String, epoch: String) -> Array:
	var cached: Variant = LeagueTieStore.QuietCache.fixtures_for(competition_id, stage)
	if cached != null:
		var out: Array = []
		for raw in (cached as Array):
			var row: Dictionary = raw
			if str(row.get("kickoff", "")) < epoch:
				out.append(row)
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if str(a.get("kickoff", "")) != str(b.get("kickoff", "")):
				return str(a.get("kickoff", "")) < str(b.get("kickoff", ""))
			if str(a.get("kickoff_time", "")) != str(b.get("kickoff_time", "")):
				return str(a.get("kickoff_time", "")) < str(b.get("kickoff_time", ""))
			return str(a.get("id", "")) < str(b.get("id", "")))
		return out
	return PLDatabase.rows(
		"SELECT id, competition_id, kickoff, kickoff_time, stage, leg, matchday, "
		+ "home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
		+ "AND stage = ? AND status <> 'played' AND kickoff < ? "
		+ "ORDER BY kickoff, kickoff_time, id;", [competition_id, stage, epoch])


static func load_ties(competition_id: String, round_id: String) -> Dictionary:
	var out := {}
	var cached: Variant = LeagueTieStore.QuietCache.ties_for(competition_id, round_id)
	var rows: Array = cached if cached != null else PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "ORDER BY tie_index;", [competition_id, round_id])
	for row in rows:
		out[str(int(row.get("tie_index", 0)))] = row
	return out


static func ties_complete(ties: Dictionary) -> bool:
	if ties.is_empty():
		return false
	for value in ties.values():
		if str((value as Dictionary).get("winner_club_id", "")) == "":
			return false
	return true


static func tie_winners(ties: Dictionary) -> Array:
	var keys: Array = []
	for key in ties.keys():
		keys.append(int(key))
	keys.sort()
	var out: Array = []
	for key in keys:
		var winner := str((ties[str(key)] as Dictionary).get("winner_club_id", ""))
		if winner != "":
			out.append(winner)
	return out


static func step_cups(state: Dictionary) -> void:
	if not state.has("cup_ids"):
		var active := LeagueCupActive.ids(state["save"])
		var ids: Array = []
		for cid in active:
			if (state["midseason"] as Dictionary).has(str(cid)) \
					and CompetitionRules.kind(str(cid)) != "league":
				ids.append(str(cid))
		state["cup_ids"] = ids
		state["cup_cursor"] = 0
		state["cup_current"] = ""
		state["cup_round_index"] = 0
		state["cup_round"] = ""
		state["cup_fixtures"] = []
		state["cup_ties"] = {}
		state["cup_pos"] = 0
		state["cup_max_date"] = ""
	var ids: Array = state["cup_ids"]
	var cursor := int(state["cup_cursor"])
	if cursor >= ids.size():
		state["phase"] = "uefa"
		return
	var cid := str(ids[cursor])
	if str(state["cup_current"]) != cid:
		state["cup_current"] = cid
		state["cup_round_index"] = 0
		state["cup_round"] = ""
	if str(state["cup_round"]) == "":
		var rounds := LeagueCup.rounds(cid)
		var ri := int(state["cup_round_index"])
		if ri >= rounds.size() or str((rounds[ri] as Dictionary).get("date", "")) >= str(state["epoch"]):
			_advance_cup(state)
			return
		var rid := str((rounds[ri] as Dictionary).get("id", ""))
		if not LeagueCup.has_round(cid, rid) and not draw_round(state, cid, rid, ri, rounds):
			_advance_cup(state)
			return
		var fixtures := load_pending(cid, rid, str(state["epoch"]))
		if fixtures.is_empty():
			_advance_cup(state)
			return
		state["cup_round"] = rid
		state["cup_fixtures"] = fixtures
		state["cup_ties"] = load_ties(cid, rid)
		state["cup_pos"] = 0
		state["cup_max_date"] = ""
		return
	var fixtures: Array = state["cup_fixtures"]
	var pos := int(state["cup_pos"])
	if pos < fixtures.size():
		var fx: Dictionary = fixtures[pos]
		state["cup_pos"] = pos + 1
		var tie_index := LeagueTieStore.tie_index_of(str(fx["id"]))
		var ties: Dictionary = state["cup_ties"]
		var tie: Dictionary = ties.get(str(tie_index), {})
		if not tie.is_empty():
			var updated: Dictionary = SeasonMidseasonPlay.simulate_tie(state, fx, tie)
			ties[str(tie_index)] = updated
		else:
			SeasonMidseasonPlay.simulate_plain(state, fx)
		if str(fx.get("kickoff", "")) > str(state["cup_max_date"]):
			state["cup_max_date"] = str(fx.get("kickoff", ""))
		return
	_finish_cup_round(state, cid, str(state["cup_round"]), int(state["cup_round_index"]),
		LeagueCup.rounds(cid))


static func _advance_cup(state: Dictionary) -> void:
	state["cup_cursor"] = int(state["cup_cursor"]) + 1
	state["cup_current"] = ""
	state["cup_round_index"] = 0
	state["cup_round"] = ""
	state["cup_fixtures"] = []
	state["cup_ties"] = {}


static func _finish_cup_round(state: Dictionary, cid: String, rid: String, index: int,
		rounds: Array) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	if cid == "TSK":
		flush.flush_fixtures(cid, rid)
		flush.flush_ties(cid, rid)
	var ties: Dictionary = state["cup_ties"]
	var done := ties_complete(ties)
	LeagueTieStore.QuietCache.put("complete|" + cid + "|" + rid, done)
	_record_tie_results(cid, rid, ties)
	if not done:
		_advance_cup(state)
		return
	flush.add_round(cid, rid)
	SeasonMidseasonPrizes.cup_round(state, cid, rid, index, rounds.size(), ties, str(state["cup_max_date"]))
	if index + 1 < rounds.size():
		var next_rid := str((rounds[index + 1] as Dictionary).get("id", ""))
		if not LeagueCup.has_round(cid, next_rid):
			var pool: Array = tie_winners(ties)
			pool.append_array(LeagueCup.entrants(cid, next_rid))
			draw_round(state, cid, next_rid, index + 1, rounds, pool)
	state["cup_round_index"] = index + 1
	state["cup_round"] = ""
	state["cup_fixtures"] = []
	state["cup_ties"] = {}


static func draw_round(state: Dictionary, cid: String, rid: String, index: int,
		rounds: Array, pool_in: Array = []) -> bool:
	var pool := pool_in
	if pool.is_empty():
		if index == 0:
			pool = LeagueCup.entrants(cid, rid)
		else:
			var previous := str((rounds[index - 1] as Dictionary).get("id", ""))
			pool = LeagueTieStore.winners(cid, previous) + LeagueCup.entrants(cid, rid)
	var pairs := LeagueCupDraw.settle(state["season"], cid, rid, pool)
	if pairs.is_empty():
		return false
	var season: LeagueSeason = state["season"]
	var position := LeagueCup.round_index(cid, rid) + 1
	LeagueTieStore.install_round(cid, rid, position, pairs, LeagueCup.round_rule(cid, rid),
		"cup", season.save.season_index(), cid != "TSK")
	return true


static func step_continental(state: Dictionary, confederation: String) -> void:
	if str(state.get("cont_confed", "")) != confederation:
		var active := LeagueContinental.active_ids_of(state["save"], confederation)
		var ids: Array = []
		var order := LeagueContinental.ids_of(confederation)
		for wanted in order:
			for raw in active:
				if str(raw) == str(wanted) and (state["midseason"] as Dictionary).has(str(raw)):
					ids.append(str(raw))
		for raw in active:
			if (state["midseason"] as Dictionary).has(str(raw)) and not ids.has(str(raw)):
				ids.append(str(raw))
		state["cont_confed"] = confederation
		state["cont_ids"] = ids
		state["cont_cursor"] = 0
		state["cont_cid"] = ""
		state["cont_stage_index"] = 0
		state["cont_stage"] = ""
		state["cont_fixtures"] = []
		state["cont_ties"] = {}
		state["cont_pos"] = 0
		state["cont_max_date"] = ""
		state["cont_table"] = false
	var ids: Array = state["cont_ids"]
	var cursor := int(state["cont_cursor"])
	if cursor >= ids.size():
		state["phase"] = str(PHASES.get(confederation, "flush"))
		return
	var cid := str(ids[cursor])
	if str(state["cont_cid"]) != cid:
		state["cont_cid"] = cid
		state["cont_stage_index"] = 0
		state["cont_stage"] = ""
	if str(state["cont_stage"]) == "":
		var rounds := LeagueCup.rounds(cid)
		var si := int(state["cont_stage_index"])
		if si >= rounds.size():
			_advance_continental(state)
			return
		var rid := str((rounds[si] as Dictionary).get("id", ""))
		var fixtures := load_pending(cid, rid, str(state["epoch"]))
		if fixtures.is_empty():
			if _stage_exists(cid, rid, _table_stage(cid, rid)):
				_advance_continental(state)
			else:
				state["cont_stage_index"] = si + 1
			return
		var table := _table_stage(cid, rid)
		state["cont_stage"] = rid
		state["cont_table"] = table
		state["cont_fixtures"] = fixtures
		state["cont_ties"] = {} if table else load_ties(cid, rid)
		state["cont_pos"] = 0
		state["cont_max_date"] = ""
		return
	var fixtures: Array = state["cont_fixtures"]
	var pos := int(state["cont_pos"])
	if pos < fixtures.size():
		var fx: Dictionary = fixtures[pos]
		state["cont_pos"] = pos + 1
		if bool(state["cont_table"]):
			SeasonMidseasonPlay.simulate_plain(state, fx)
		else:
			var tie_index := LeagueTieStore.tie_index_of(str(fx["id"]))
			var ties: Dictionary = state["cont_ties"]
			var tie: Dictionary = ties.get(str(tie_index), {})
			if not tie.is_empty():
				ties[str(tie_index)] = SeasonMidseasonPlay.simulate_tie(state, fx, tie)
			else:
				SeasonMidseasonPlay.simulate_plain(state, fx)
		if str(fx.get("kickoff", "")) > str(state["cont_max_date"]):
			state["cont_max_date"] = str(fx.get("kickoff", ""))
		return
	_finish_stage(state, cid, str(state["cont_stage"]), confederation, bool(state["cont_table"]),
		state["cont_ties"], fixtures)


static func _advance_continental(state: Dictionary) -> void:
	state["cont_cursor"] = int(state["cont_cursor"]) + 1
	state["cont_cid"] = ""
	state["cont_stage_index"] = 0
	state["cont_stage"] = ""
	state["cont_fixtures"] = []
	state["cont_ties"] = {}


static func _table_stage(cid: String, rid: String) -> bool:
	if LeagueConmebol.is_table_fixture({"competition_id": cid, "stage": rid}):
		return true
	if LeagueAfc.is_table_fixture({"competition_id": cid, "stage": rid}):
		return true
	return LeagueUefa.is_continental(cid) and rid == LeagueUefa.LEAGUE_STAGE


static func _stage_exists(cid: String, rid: String, table: bool) -> bool:
	if table:
		if LeagueConmebol.is_table_fixture({"competition_id": cid, "stage": rid}):
			return LeagueConmebol.has_stage(cid, rid)
		if LeagueAfc.is_table_fixture({"competition_id": cid, "stage": rid}):
			return LeagueAfc.has_stage(cid, rid)
		return LeagueUefa.has_stage(cid, rid)
	return LeagueCup.has_round(cid, rid)


static func _stage_complete(cid: String, rid: String, confederation: String) -> bool:
	if confederation == LeagueContinental.UEFA:
		return LeagueUefa.stage_complete(cid, rid)
	if confederation == LeagueContinental.CONMEBOL:
		return LeagueConmebol.stage_complete(cid, rid)
	return LeagueAfc.stage_complete(cid, rid)


static func _record_tie_results(cid: String, rid: String, ties: Dictionary) -> void:
	var keys: Array = []
	for key in ties.keys():
		keys.append(int(key))
	keys.sort()
	var wins: Array = []
	var losses: Array = []
	for key in keys:
		var tie: Dictionary = ties[str(key)]
		var winner := str(tie.get("winner_club_id", ""))
		if winner == "":
			continue
		wins.append(winner)
		var home := str(tie.get("home_club_id", ""))
		var away := str(tie.get("away_club_id", ""))
		losses.append(away if winner == home else home)
	LeagueTieStore.QuietCache.put_winners(cid, rid, wins, losses)


static func _finish_stage(state: Dictionary, cid: String, rid: String, confederation: String,
		table: bool, ties: Dictionary, fixtures: Array) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	flush.flush_fixtures(cid, rid)
	var complete := false
	if not table:
		flush.flush_ties(cid, rid)
		complete = ties_complete(ties)
		LeagueTieStore.QuietCache.put("complete|" + cid + "|" + rid, complete)
		_record_tie_results(cid, rid, ties)
	else:
		LeagueTieStore.QuietCache.invalidate_stage_complete(cid, rid)
		complete = _stage_complete(cid, rid, confederation)
	if not complete:
		_advance_continental(state)
		return
	var date := str(state["cont_max_date"])
	var season: LeagueSeason = state["season"]
	SeasonMidseasonPrizes.continental(state, cid, rid, confederation, table, ties, fixtures,
		date)
	if confederation == LeagueContinental.UEFA:
		if rid != LeagueUefa.LEAGUE_STAGE:
			LeagueUefaKnockout.after_round(season, cid, rid)
		LeagueUefaState.advance(season, cid, rid)
	elif confederation == LeagueContinental.CONMEBOL:
		LeagueConmebolState.advance(season, cid, rid)
	else:
		LeagueContinentalDrops.route(cid, rid, LeagueAfc.drops(cid, rid))
		if rid == LeagueAfc.FINAL:
			var winner := SeasonMidseasonPrizes.last_winner(ties)
			if winner != "":
				season.save.put_meta(LeagueAfcDraw.WINNER_META % cid, winner)
		LeagueAfcState.pump(season)
	state["cont_stage_index"] = int(state["cont_stage_index"]) + 1
	state["cont_stage"] = ""
	state["cont_fixtures"] = []
	state["cont_ties"] = {}
