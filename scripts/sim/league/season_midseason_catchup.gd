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
	var forms_empty := _forms_empty()
	var state := {
		"ok": true, "pending": true, "settled": 0, "real_scores": 0, "fast_sim": 0,
		"season": season, "save": save, "epoch": SeasonStart.epoch(start),
		"alignment": alignment, "midseason": midseason, "kinds": kinds,
		"seed_scores": seed_scores if seed_scores is Dictionary else {},
		"flush": SeasonMidseasonFlush.new(save, forms_empty),
		"cache": SeasonMidseasonCache.new(),
		"phase": "preload", "setup": "lists", "quiet": true,
		"season_seed": int(season.rng.seed),
		"cond": FixtureConditions.multiplier("clear"),
		"forms_empty": forms_empty,
	}
	LeagueInterest.quiet_installs = true
	state["news_quiet_before"] = NewsIngest.quiet
	NewsIngest.quiet = true
	LeagueTieQuietCache.begin()
	MarketPrize.begin_defer()
	if PLDatabase.transaction("BEGIN TRANSACTION;"):
		state["in_txn"] = true
		if PLDatabase.execute("DROP INDEX IF EXISTS player_form_recent_idx;"):
			state["form_index_dropped"] = true
	return state


static func _forms_empty() -> bool:
	if not PLDatabase.table_exists("player_form"):
		return false
	return PLDatabase.row("SELECT 1 AS n FROM player_form LIMIT 1;").is_empty()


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
			SeasonMidseasonPreload.step(state)
		"leagues":
			SeasonMidseasonLeagueStage.step(state)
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
	if flush.flush_tables("", 300) > 0:
		return
	if flush.flush_stats(6000) > 0:
		return
	if flush.flush_forms(6000) > 0:
		return
	if not bool(state.get("forms_pruned", false)):
		state["forms_pruned"] = true
		if not bool(state.get("forms_empty", false)):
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
	NewsIngest.quiet = bool(state.get("news_quiet_before", false))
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
