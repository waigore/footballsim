class_name SeasonFastDay
extends RefCounted


static func settle_all(season: LeagueSeason, fixtures: Array) -> Array:
	var state := begin(season, fixtures)
	if state.is_empty():
		return []
	while bool(state.get("pending", false)):
		step(state, -1)
	return state.get("reports", [])


static func begin(season: LeagueSeason, fixtures: Array) -> Dictionary:
	if season == null or season.save == null or fixtures.is_empty():
		return {}
	var save := season.save
	if not save.ensure_open():
		return {}
	var cache := SeasonFastCache.acquire(save)
	if cache == null:
		return {}
	var flush := SeasonMidseasonFlush.new(save)
	flush.additive = true
	flush.form_store = null
	var kinds := {}
	for raw in save.fast_competition_ids():
		kinds[str(raw)] = CompetitionRules.kind(str(raw))
	for raw in fixtures:
		var cid := str((raw as Dictionary).get("competition_id", ""))
		if not kinds.has(cid):
			kinds[cid] = CompetitionRules.kind(cid)
	return {
		"ok": true, "pending": true, "season": season, "save": save,
		"fixtures": fixtures, "index": 0, "flush": flush, "cache": cache.cache,
		"fast_cache": cache, "kinds": kinds, "seed_scores": {},
		"season_seed": int(season.rng.seed),
		"cond": FixtureConditions.multiplier("clear"), "ties": {},
		"stage_done": {}, "settled_stages": {}, "settled_comps": {}, "reports": [],
	}


static func step(state: Dictionary, budget_usec: int = 0) -> bool:
	if state.is_empty() or not bool(state.get("pending", false)):
		return true
	var save: LeagueSave = state["save"]
	var cache: SeasonFastCache = state["fast_cache"]
	if not cache.step_load(save, budget_usec):
		return false
	var started := Time.get_ticks_usec()
	var fixtures: Array = state["fixtures"]
	while int(state["index"]) < fixtures.size():
		var fx: Dictionary = fixtures[int(state["index"])]
		state["index"] = int(state["index"]) + 1
		_settle_fixture(state, fx)
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			return false
	_finish(state)
	return true


static func _settle_fixture(state: Dictionary, fx: Dictionary) -> void:
	var cid := str(fx.get("competition_id", ""))
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var kickoff := str(fx.get("kickoff", ""))
	var stage := str(fx.get("stage", ""))
	var kind := str((state["kinds"] as Dictionary).get(cid, CompetitionRules.kind(cid)))
	var flush: SeasonMidseasonFlush = state["flush"]
	var cache: SeasonMidseasonCache = state["cache"]
	if not cache.attrs.has(home):
		cache.xi(home)
	if not cache.attrs.has(away):
		cache.xi(away)
	if kind == "league" and stage == "":
		SeasonMidseasonPlay.simulate_league(state, cid, fixture_id, home, away, kickoff)
	else:
		_settle_stage(state, fx, cid, kind, stage)
	(state["settled_comps"] as Dictionary)[cid] = true
	var row: Variant = flush.fixtures.get(fixture_id)
	if row is Array and (row as Array).size() >= 5:
		var arr: Array = row
		var copy: Dictionary = fx.duplicate(true)
		copy["home_goals"] = int(arr[3])
		copy["away_goals"] = int(arr[4])
		copy["status"] = "played"
		copy["summary_only"] = 1
		copy["pens_home"] = int(arr[5]) if arr.size() > 5 else -1
		copy["pens_away"] = int(arr[6]) if arr.size() > 6 else -1
		copy["extra_time"] = int(arr[7]) if arr.size() > 7 else 0
		copy["tie_winner"] = str(arr[8]) if arr.size() > 8 else ""
		copy["result_kind"] = str(arr[9]) if arr.size() > 9 else ""
		(state["reports"] as Array).append({
			"fixture": copy, "score": [int(arr[3]), int(arr[4])], "events": [],
			"highlights": [], "played": true,
		})


static func _settle_stage(state: Dictionary, fx: Dictionary, cid: String, kind: String,
		stage: String) -> void:
	var fixture_id := str(fx.get("id", ""))
	var ties := _ties_for(state, cid)
	var tie_index := LeagueTieStore.tie_index_of(fixture_id)
	var key := "%s\u001f%d" % [stage, tie_index]
	var tie: Dictionary = ties.get(key, {})
	if tie.is_empty():
		SeasonMidseasonPlay.simulate_plain(state, fx)
	else:
		ties[key] = SeasonMidseasonPlay.simulate_tie(state, fx, tie)
	if kind != "league":
		if kind == "cup" or kind == "supercup" or kind == "continental":
			(state["settled_stages"] as Dictionary)["%s\u001f%s" % [cid, stage]] = {
				"cid": cid, "fx": fx.duplicate(true),
			}
		return
	if tie.is_empty():
		return
	for raw in ties.keys():
		if not str(raw).begins_with(stage + "\u001f"):
			continue
		if str((ties[raw] as Dictionary).get("winner_club_id", "")) == "":
			return
	(state["stage_done"] as Dictionary)["%s\u001f%s" % [cid, stage]] = {
		"cid": cid, "fx": fx.duplicate(true),
	}


static func _ties_for(state: Dictionary, cid: String) -> Dictionary:
	var all: Dictionary = state["ties"]
	if all.has(cid):
		return all[cid]
	var ties := {}
	for tie_row in PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE competition_id = ? ORDER BY tie_index;", [cid]):
		ties["%s\u001f%d" % [str(tie_row.get("round_id", "")),
			int(tie_row.get("tie_index", 0))]] = tie_row
	all[cid] = ties
	return ties


static func _finish(state: Dictionary) -> void:
	var season: LeagueSeason = state["season"]
	var flush: SeasonMidseasonFlush = state["flush"]
	PLDatabase.transaction("BEGIN TRANSACTION;")
	flush.flush_fixtures("", "", 0)
	flush.flush_ties("", "", 0)
	flush.flush_tables("", 0)
	flush.flush_stats(0, "")
	flush.flush_prizes(0)
	PLDatabase.transaction("COMMIT;")
	FixtureScheduler.defer_begin()
	for raw in (state["stage_done"] as Dictionary).values():
		var done: Dictionary = raw
		LeagueFinalsSeries.after_played(season, done["fx"])
	var was_quiet := NewsIngest.quiet
	NewsIngest.quiet = true
	for raw in (state["settled_stages"] as Dictionary).values():
		var settled: Dictionary = raw
		var settled_fx: Dictionary = settled.get("fx", {})
		if LeagueCup.is_cup_fixture(settled_fx):
			LeagueCupState.after_played(season, settled_fx)
		elif LeagueContinental.is_continental(str(settled.get("cid", ""))):
			LeagueUefaState.after_played(season, settled_fx)
	NewsIngest.quiet = was_quiet
	FixtureScheduler.defer_end(season.save)
	for raw in (state["settled_comps"] as Dictionary).keys():
		var cid := str(raw)
		if _needs_split(season, cid):
			LeagueSplits.maybe_apply_for(season, cid)
	for raw in (state["reports"] as Array):
		var report: Dictionary = raw
		var reported: Dictionary = report.get("fixture", {})
		if CompetitionRules.kind(str(reported.get("competition_id", ""))) == "league":
			NewsIngest.from_fast_match(season, reported)
	PLRepository.shared().invalidate()
	flush.clear()
	state["cache"] = null
	state["fast_cache"] = null
	state["flush"] = null
	state["fixtures"] = []
	state["ties"] = {}
	state["stage_done"] = {}
	state["settled_stages"] = {}
	state["pending"] = false


static func _needs_split(season: LeagueSeason, cid: String) -> bool:
	if LeagueFinalsRules.has_finals(cid):
		return true
	var rules: Dictionary = season.save.rules_for(cid)
	return int(rules.get("split_after", 0)) > 0 \
		or TwoBandSplit.CONFIG.has(cid) or cid == GreekSplit.GSL or cid == CzechSplit.CZ1 \
		or cid == AustrianSplit.ABL or DanishSplit.META.has(cid) or IsraeliSplit.META.has(cid)
