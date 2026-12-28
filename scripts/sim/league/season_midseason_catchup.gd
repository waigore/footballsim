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
		"phase": "preload", "quiet": true,
	}
	LeagueInterest.quiet_installs = true
	LeagueTieStore.QuietCache.begin()
	LeagueMembership.quiet_cache = true
	LeagueMembership.prime_all()
	MarketPrize.begin_defer()
	var league_ids: Array = []
	for cid in save.actives:
		var key := str(cid)
		if midseason.has(key) and str(kinds.get(key, "")) == "league":
			league_ids.append(key)
	state["league_ids"] = league_ids
	var active_cups: Array = []
	for raw_cup in LeagueCupActive.ids(save):
		var cup_id := str(raw_cup)
		if midseason.has(cup_id) and str(kinds.get(cup_id, "")) != "league":
			active_cups.append(cup_id)
	state["active_cups"] = active_cups
	var active_cont: Array = []
	for raw_cont in LeagueContinental.active_ids(save):
		var cont_id := str(raw_cont)
		if midseason.has(cont_id):
			active_cont.append(cont_id)
	state["active_continental"] = active_cont
	var quiet_ids: Array = []
	quiet_ids.append_array(active_cups)
	quiet_ids.append_array(active_cont)
	LeagueTieStore.QuietCache.prime_competitions(quiet_ids)
	LeagueTieStore.QuietCache.preload_active(quiet_ids)
	var clubs := SeasonMidseasonCache.club_ids(league_ids, save, quiet_ids)
	var cache: SeasonMidseasonCache = state["cache"]
	state["preload_chunks"] = cache.prepare(clubs)
	state["preload_index"] = 0
	return state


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
	if not state.has("preload_batches"):
		cache.process_pending(0)
		cache.finish()
		var league_ids: Array = state["league_ids"]
		var batches: Array = []
		if not league_ids.is_empty():
			var per := maxi(1, int(ceil(float(league_ids.size()) / 3.0)))
			var at := 0
			while at < league_ids.size():
				batches.append(league_ids.slice(at, mini(at + per, league_ids.size())))
				at += per
		state["preload_batches"] = batches
		state["preload_batch_index"] = 0
		state["league_pending"] = {}
	if int(state["preload_batch_index"]) < (state["preload_batches"] as Array).size():
		var batches2: Array = state["preload_batches"]
		var bi := int(state["preload_batch_index"])
		var batch: Array = batches2[bi]
		var marks := ConstraintCommon.marks(batch.size())
		var binds: Array = [str(state["epoch"])]
		binds.append_array(batch)
		var pending: Dictionary = state["league_pending"]
		for row in PLDatabase.rows(
				"SELECT id, competition_id, kickoff, kickoff_time, stage, leg, matchday, "
				+ "home_club_id, away_club_id FROM league_fixture WHERE status <> 'played' "
				+ "AND kickoff < ? AND competition_id IN (" + marks + ") "
				+ "ORDER BY competition_id, kickoff, kickoff_time, id;", binds):
			var cid := str(row["competition_id"])
			if not pending.has(cid):
				pending[cid] = []
			(pending[cid] as Array).append(row)
		state["preload_batch_index"] = bi + 1
		return
	state["league_index"] = 0
	state["league_current"] = ""
	state["phase"] = "leagues"


static func _step_leagues(state: Dictionary) -> void:
	var ids: Array = state["league_ids"]
	var index := int(state["league_index"])
	if index >= ids.size():
		var flush: SeasonMidseasonFlush = state["flush"]
		flush.apply_table_locks_and_penalties()
		flush.flush_tables("", 0)
		state["phase"] = "cups"
		return
	var cid := str(ids[index])
	if str(state.get("league_current", "")) != cid:
		state["league_current"] = cid
		var pending: Dictionary = state.get("league_pending", {})
		state["league_fixtures"] = (pending.get(cid, []) as Array).duplicate()
		state["league_pos"] = 0
		state["league_split_checked"] = false
		state["league_ties"] = {}
		state["league_ties_loaded"] = false
	var fixtures: Array = state["league_fixtures"]
	var pos := int(state["league_pos"])
	if pos < fixtures.size():
		var fx: Dictionary = fixtures[pos]
		state["league_pos"] = pos + 1
		_settle_league_fixture(state, cid, fx)
		return
	if not bool(state["league_split_checked"]):
		state["league_split_checked"] = true
		_league_split(state, cid)
		return
	state["league_index"] = index + 1
	state["league_current"] = ""


static func _settle_league_fixture(state: Dictionary, cid: String, fx: Dictionary) -> void:
	var stage := str(fx.get("stage", ""))
	if stage == "":
		SeasonMidseasonPlay.simulate_plain(state, fx)
		return
	if not bool(state.get("league_ties_loaded", false)):
		var ties := {}
		for row in PLDatabase.rows(
				"SELECT * FROM cup_tie WHERE competition_id = ? ORDER BY tie_index;", [cid]):
			ties["%s\u001f%d" % [str(row.get("round_id", "")),
				int(row.get("tie_index", 0))]] = row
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
		var rows := PLDatabase.rows(
			"SELECT id, competition_id, kickoff, kickoff_time, stage, leg, matchday, "
			+ "home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "AND status <> 'played' AND kickoff < ? ORDER BY kickoff, kickoff_time, id;",
			[cid, str(state["epoch"])])
		(state["league_fixtures"] as Array).append_array(rows)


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
	var rows := PLDatabase.rows(
		"SELECT id, competition_id, kickoff, kickoff_time, stage, leg, matchday, "
		+ "home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
		+ "AND status <> 'played' AND kickoff < ? ORDER BY kickoff, kickoff_time, id;",
		[cid, str(state["epoch"])])
	(state["league_fixtures"] as Array).append_array(rows)


static func _step_flush(state: Dictionary) -> void:
	var flush: SeasonMidseasonFlush = state["flush"]
	if not bool(state.get("flush_ready", false)):
		flush.apply_table_locks_and_penalties()
		state["flush_ready"] = true
		return
	if not bool(state.get("deferred_done", false)):
		state["deferred_done"] = true
		flush.absorb_deferred(LeagueTieStore.QuietCache.take_deferred())
		return
	if flush.flush_fixtures("", "", 800) > 0:
		return
	if flush.flush_ties("", "", 800) > 0:
		return
	if flush.flush_rounds(600) > 0:
		return
	if not bool(state.get("tables_done", false)):
		flush.flush_tables("", 0)
		state["tables_done"] = true
		return
	if flush.flush_stats(1200) > 0:
		return
	if flush.flush_forms(1000) > 0:
		return
	if not bool(state.get("prizes_absorbed", false)):
		state["prizes_absorbed"] = true
		flush.absorb_prizes(MarketPrize.take_deferred())
		return
	if flush.flush_prizes(800) > 0:
		return
	_finish(state)


static func _finish(state: Dictionary) -> void:
	var summary := {"ok": true, "settled": int(state.get("settled", 0)),
		"real_scores": int(state.get("real_scores", 0)),
		"fast_sim": int(state.get("fast_sim", 0)),
		"queries": int(state.get("queries", 0)),
		"wall_ms": int(state.get("wall_ms", 0)),
		"worst_slice_ms": int(state.get("worst_slice_ms", 0))}
	last_summary = summary
	LeagueInterest.quiet_installs = false
	LeagueTieStore.QuietCache.end()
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
