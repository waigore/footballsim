class_name SeasonMidseasonCatchup
extends RefCounted


const LABEL := "Catching up mid-season competitions..."

static var last_summary: Dictionary = {}


static func settle(season: LeagueSeason) -> Dictionary:
	var state := begin(season, {})
	if not bool(state.get("ok", true)):
		return {"ok": false, "error": str(state.get("error", "")), "settled": 0,
			"real_scores": 0, "fast_sim": 0}
	while bool(state.get("pending", false)):
		slice(state, -1)
	return state.get("summary", {"ok": true, "settled": 0, "real_scores": 0, "fast_sim": 0})


static func begin(season: LeagueSeason, seed_scores: Dictionary = {}) -> Dictionary:
	var empty := {"ok": true, "pending": false, "settled": 0, "real_scores": 0,
		"fast_sim": 0}
	last_summary = {"ok": true, "settled": 0, "real_scores": 0, "fast_sim": 0,
		"queries": 0, "wall_ms": 0, "worst_slice_ms": 0}
	if season == null or season.save == null or season.record == null:
		return {"ok": false, "pending": false, "error": "no season to catch up",
			"settled": 0, "real_scores": 0, "fast_sim": 0}
	var save := season.save
	if not save.ensure_open():
		return {"ok": false, "pending": false, "error": "the save could not be opened",
			"settled": 0, "real_scores": 0, "fast_sim": 0}
	var start := LeagueSaveMeta.season_start_epoch(save)
	if not SeasonStart.valid(start):
		return empty
	var alignment: Dictionary = {}
	var raw: Variant = save.meta.get("season_alignment", "")
	if raw is String and str(raw) != "":
		var parsed: Variant = JSON.parse_string(str(raw))
		if parsed is Dictionary:
			alignment = parsed
	var midseason := {}
	var kinds := {}
	var repo := PLRepository.shared()
	repo.competitions()
	for key in alignment.keys():
		var info: Variant = alignment[key]
		if info is Dictionary and str((info as Dictionary).get("mode", "")) == "midseason":
			midseason[str(key)] = true
			kinds[str(key)] = CompetitionRules.kind(str(key))
	if midseason.is_empty():
		return empty
	var state := {
		"ok": true, "pending": true, "settled": 0, "real_scores": 0, "fast_sim": 0,
		"season": season, "save": save, "epoch": SeasonStart.epoch(start),
		"alignment": alignment, "midseason": midseason, "kinds": kinds,
		"seed_scores": seed_scores if seed_scores is Dictionary else {},
		"flush": SeasonMidseasonFlush.new(save), "cache": SeasonMidseasonCache.new(),
		"phase": "preload", "setup": "lists", "quiet": true,
		"season_seed": int(season.rng.seed),
		"cond": FixtureConditions.multiplier("clear"),
	}
	LeagueInterest.quiet_installs = true
	LeagueTieQuietCache.begin()
	MarketPrize.begin_defer()
	if PLDatabase.transaction("BEGIN TRANSACTION;"):
		state["in_txn"] = true
		if PLDatabase.execute("DROP INDEX IF EXISTS player_form_recent_idx;"):
			state["form_index_dropped"] = true
	return state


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


static func slice(state: Dictionary, budget_usec: int = 0) -> void:
	if not bool(state.get("pending", false)):
		return
	var started := Time.get_ticks_usec()
	while bool(state.get("pending", false)):
		_step(state)
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break


static func _step(state: Dictionary) -> void:
	if str(state.get("phase", "")) != "preload" and state.get("cache") != null:
		var cache: SeasonMidseasonCache = state["cache"]
		if PLRepository.shared()._teams.size() < cache.clubs.size():
			cache.install_repository()
	match str(state.get("phase", "")):
		"preload":
			_step_preload(state)
		"leagues":
			_step_leagues(state)
		"cups":
			SeasonMidseasonCups.step_cups(state)
		"uefa":
			SeasonMidseasonCups.step_continental(state, LeagueContinental.UEFA)
		"conmebol":
			SeasonMidseasonCups.step_continental(state, LeagueContinental.CONMEBOL)
		"afc":
			SeasonMidseasonCups.step_continental(state, LeagueContinental.AFC)
		"flush":
			_step_flush(state)
		_:
			_finish(state)


static func _step_preload(state: Dictionary) -> void:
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


static func _step_leagues(state: Dictionary) -> void:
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


static func _step_flush(state: Dictionary) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	if not bool(state.get("flush_ready", false)):
		flush.apply_table_locks_and_penalties()
		state["flush_ready"] = true
		return
	if not bool(state.get("deferred_done", false)):
		state["deferred_done"] = true
		flush.absorb_deferred(LeagueTieQuietCache.take_deferred())
		return
	if flush.flush_fixtures("", "", 400) > 0:
		return
	if flush.flush_ties("", "", 400) > 0:
		return
	if flush.flush_rounds(300) > 0:
		return
	if not bool(state.get("tables_done", false)):
		state["tables_done"] = true
		if flush.flush_tables("", 0) > 0:
			return
	if flush.flush_stats(600) > 0:
		return
	if flush.flush_forms(1000) > 0:
		return
	if not bool(state.get("forms_pruned", false)):
		state["forms_pruned"] = true
		flush.prune_forms()
		return
	if not bool(state.get("prizes_absorbed", false)):
		state["prizes_absorbed"] = true
		flush.absorb_prizes(MarketPrize.take_deferred())
		return
	if flush.flush_prizes(800) > 0:
		return
	_finish(state)


static func _finish(state: Dictionary) -> void:
	if bool(state.get("form_index_dropped", false)):
		state["form_index_dropped"] = false
		PLDatabase.execute(LeagueSaveDdlInterest.INDEXES[0])
	if bool(state.get("in_txn", false)):
		state["in_txn"] = false
		PLDatabase.transaction("COMMIT;")
	var summary := {"ok": true, "settled": int(state.get("settled", 0)),
		"real_scores": int(state.get("real_scores", 0)),
		"fast_sim": int(state.get("fast_sim", 0)),
		"queries": int(state.get("queries", 0)),
		"wall_ms": int(state.get("wall_ms", 0)),
		"worst_slice_ms": int(state.get("worst_slice_ms", 0))}
	last_summary = summary
	LeagueInterest.quiet_installs = false
	LeagueTieQuietCache.end()
	LeagueMembership.quiet_cache = false
	LeagueMembership.clear_quiet_cache()
	MarketPrize.end_defer()
	LeagueInterest.note_install()
	PLRepository.shared().invalidate()
	MarketFinance.invalidate()
	PoissonModel.reset_means()
	var flush: Variant = state.get("flush")
	if flush is SeasonMidseasonFlush:
		(flush as SeasonMidseasonFlush).clear()
	var cache: Variant = state.get("cache")
	if cache is SeasonMidseasonCache:
		(cache as SeasonMidseasonCache).clubs.clear()
		(cache as SeasonMidseasonCache).stubs.clear()
		(cache as SeasonMidseasonCache).attrs.clear()
	state["seed_scores"] = {}
	state["flush"] = null
	state["cache"] = null
	state["pending"] = false
	state["phase"] = "done"
	state["summary"] = summary
