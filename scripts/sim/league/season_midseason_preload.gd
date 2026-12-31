class_name SeasonMidseasonPreload
extends RefCounted


static func step(state: Dictionary) -> void:
	if str(state.get("setup", "")) != "ready":
		_step_setup(state)
		return
	var cache: SeasonMidseasonCache = state["cache"]
	if cache.has_pending():
		cache.process_pending(SeasonMidseasonCache.PROCESS_STEP)
		return
	var chunks: Array = state["preload_chunks"]
	var index := int(state["preload_index"])
	if index < chunks.size():
		cache.fetch_chunk(chunks[index])
		state["preload_index"] = index + 1
		return
	if not state.has("preload_loaded"):
		cache.process_pending(0)
		cache.finish()
		state["preload_loaded"] = true
		state["league_index"] = 0
		state["league_current"] = ""
		state["phase"] = "leagues"
		return


static func _load_league_rows_all(league_ids: Array, epoch: String) -> Dictionary:
	if league_ids.is_empty():
		return {}
	var marks := ConstraintCommon.marks(league_ids.size())
	var row := PLDatabase.row(
		"SELECT json_group_array(json_array(id, kickoff, kickoff_time, stage, leg, "
		+ "home_club_id, away_club_id, competition_id)) AS rows FROM (SELECT id, kickoff, "
		+ "kickoff_time, stage, leg, home_club_id, away_club_id, competition_id FROM "
		+ "league_fixture WHERE status <> 'played' AND kickoff < ? AND competition_id IN ("
		+ marks + ") ORDER BY competition_id, kickoff, kickoff_time, id);",
		[epoch] + league_ids)
	var raw := str(row.get("rows", "[]"))
	if raw == "" or raw == "null":
		return {}
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Array:
		return {}
	var out := {}
	for item in (parsed as Array):
		if not item is Array:
			continue
		var row_arr: Array = item
		var cid := str(row_arr[7])
		row_arr.resize(7)
		if not out.has(cid):
			out[cid] = []
		(out[cid] as Array).append(row_arr)
	return out


static func _step_setup(state: Dictionary) -> void:
	var setup := str(state.get("setup", ""))
	if setup == "lists":
		var save: LeagueSave = state["save"]
		var midseason: Dictionary = state["midseason"]
		var kinds: Dictionary = state["kinds"]
		var league_ids: Array = []
		for cid in save.actives:
			var key := str(cid)
			if midseason.has(key) and str(kinds.get(key, "")) == "league":
				league_ids.append(key)
		var active_cups: Array = []
		for raw_cup in LeagueCupActive.ids(save):
			var cup_id := str(raw_cup)
			if midseason.has(cup_id) and str(kinds.get(cup_id, "")) != "league":
				active_cups.append(cup_id)
		var active_cont: Array = []
		for raw_cont in LeagueContinental.active_ids(save):
			var cont_id := str(raw_cont)
			if midseason.has(cont_id):
				active_cont.append(cont_id)
		var quiet_ids: Array = []
		quiet_ids.append_array(active_cups)
		quiet_ids.append_array(active_cont)
		state["league_ids"] = league_ids
		state["active_cups"] = active_cups
		state["active_continental"] = active_cont
		state["quiet_ids"] = quiet_ids
		state["league_rows"] = _load_league_rows_all(league_ids, str(state["epoch"]))
		state["setup"] = "quiet" if not quiet_ids.is_empty() else "clubs"
		return
	if setup == "quiet":
		LeagueMembership.quiet_cache = true
		LeagueMembership.prime_all()
		LeagueTieQuietCache.prime_competitions(state["quiet_ids"])
		state["setup"] = "preload_active"
		return
	if setup == "preload_active":
		LeagueTieQuietCache.preload_active(state["quiet_ids"])
		state["setup"] = "clubs"
		return
	var cache: SeasonMidseasonCache = state["cache"]
	var clubs := SeasonMidseasonCache.club_ids(state["league_ids"], state["save"],
		state["quiet_ids"])
	state["preload_chunks"] = cache.prepare(clubs)
	state["preload_index"] = 0
	state["setup"] = "ready"
