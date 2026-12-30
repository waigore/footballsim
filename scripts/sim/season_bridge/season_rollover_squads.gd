class_name SeasonRolloverSquads
extends RefCounted


static func review(season: LeagueSeason, hemisphere: String, competitions: Array,
		index: int, played_index: int, start: String) -> Dictionary:
	var steps: Array = []
	var result := {}
	var scoped := hemisphere != ""
	var cup_only := scoped and competitions.is_empty()
	var scoped_comps: Array = competitions if scoped else []
	var full_comps := _full_competitions(season, competitions) if scoped else []
	var ageing: Variant = SeasonAgeing.apply_hemisphere(season, index, competitions) \
		if scoped else SeasonAgeing.apply(season, index, start)
	steps.append("age")
	if not scoped:
		SeasonCondition.reset_all()
	else:
		SeasonCondition.reset_all_for(competitions)
	MarketAmortisation.dispose_orphaned(start, index)
	steps.append("dispose")
	var loans: Variant = MarketLoans.review(season.save, start)
	steps.append("loans")
	var contract_comps: Array = scoped_comps if not scoped_comps.is_empty() else (
		["__none__"] if scoped else [])
	var contracts: Variant = MarketContracts.review(season.save, index, start, contract_comps)
	steps.append("contracts")
	var jobs: Variant
	if scoped:
		jobs = SeasonHemisphere.scoped(season, full_comps, func() -> Variant:
			return JobTick.rollover(season.save, played_index, start))
	else:
		jobs = JobTick.rollover(season.save, played_index, start)
	steps.append("jobs_review")
	var academy: Variant = {}
	var youth: Variant = {}
	var developed: Variant = {}
	var replenished: Variant = {}
	if not cup_only:
		academy = AcademyPromotion.run_ai_rollover(season.save, start,
			full_comps if scoped else scoped_comps)
	steps.append("academy")
	if not cup_only:
		youth = YouthIntake.apply(season.save, index, start,
			full_comps if scoped else scoped_comps)
		developed = _develop(season, competitions, scoped, played_index, start, hemisphere)
		replenished = _replenish(season, competitions, scoped, index, start)
	steps.append("youth")
	DevelopmentBootstrap.ensure_new(season.save)
	_tick_finance(season, scoped, full_comps, played_index)
	steps.append("finance_tick")
	if not scoped:
		season.save.put_meta("gates_through", "")
		SeasonArchive.clear_live(season)
	else:
		SeasonHemisphereRollover.clear_fixtures(competitions)
	steps.append("clear_live")
	season.record.player_interest.sweep_orphans()
	if not scoped:
		PlayerForm.clear_all()
	else:
		PlayerForm.clear_for(competitions)
	steps.append("player_form")
	_reset_wars()
	steps.append("reset_wars")
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	result["aged"] = ageing
	result["loans"] = loans
	result["contracts"] = contracts
	result["jobs"] = jobs
	result["youth"] = youth
	result["academy"] = academy
	result["developed"] = developed
	result["replenished"] = replenished
	return {"trace": steps, "outcome": result}


static func _full_competitions(season: LeagueSeason, competitions: Array) -> Array:
	var out: Array = []
	for raw in competitions:
		var cid := str(raw)
		if season.save.is_full(cid):
			out.append(cid)
	return out


static func _fast_competitions(season: LeagueSeason, competitions: Array,
		scoped: bool) -> Array:
	var out: Array = []
	var source: Array = competitions if scoped else season.save.fast_competition_ids()
	for raw in source:
		var cid := str(raw)
		if season.save.is_fast(cid) and not out.has(cid):
			out.append(cid)
	return out


static func _develop(season: LeagueSeason, competitions: Array, scoped: bool,
		played_index: int, start: String, hemisphere: String) -> Variant:
	var fast_comps := _fast_competitions(season, competitions, scoped)
	if fast_comps.is_empty() and hemisphere != SeasonHemisphere.EUROPE:
		return {}
	var developed := FastDevelopment.apply(season.save, played_index, start, fast_comps,
		hemisphere, scoped)
	SeasonFastCache.invalidate(season.save.path)
	return developed


static func _replenish(season: LeagueSeason, competitions: Array, scoped: bool, index: int,
		start: String) -> Variant:
	var fast_comps := _fast_competitions(season, competitions, scoped)
	if fast_comps.is_empty():
		return {}
	return FastSquadReplenish.apply(season.save, index, start, fast_comps)


static func _tick_finance(season: LeagueSeason, scoped: bool, full_comps: Array,
		played_index: int) -> void:
	if not scoped:
		MarketFinanceFlows.tick_gates(season.save, season.save.current_date())
		MarketFinanceFlows.season_end(season.save, played_index)
		return
	SeasonHemisphere.scoped(season, full_comps, func() -> Variant:
		return MarketFinanceFlows.tick_gates(season.save, season.save.current_date()))
	SeasonHemisphere.scoped(season, full_comps, func() -> Variant:
		return MarketFinanceFlows.season_end(season.save, played_index))


static func _reset_wars() -> void:
	PLDatabase.execute("DELETE FROM market_war_event;")
	PLDatabase.execute("DELETE FROM market_bid;")
	PLDatabase.execute("DELETE FROM market_war;")
	PLDatabase.execute("DELETE FROM market_war_block;")
