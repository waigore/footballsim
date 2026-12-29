class_name SeasonRolloverSquads
extends RefCounted


static func review(season: LeagueSeason, hemisphere: String, competitions: Array,
		index: int, played_index: int, start: String) -> Dictionary:
	var steps: Array = []
	var result := {}
	var scoped := hemisphere != ""
	var cup_only := scoped and competitions.is_empty()
	var scoped_comps: Array = competitions if scoped else []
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
	var contracts: Variant = MarketContracts.review(season.save, index, start)
	steps.append("contracts")
	var jobs: Variant = JobTick.rollover(season.save, played_index, start)
	steps.append("jobs_review")
	var academy: Variant = {}
	var youth: Variant = {}
	if not cup_only:
		academy = AcademyPromotion.run_ai_rollover(season.save, start, scoped_comps)
	steps.append("academy")
	if not cup_only:
		youth = YouthIntake.apply(season.save, index, start, scoped_comps)
	steps.append("youth")
	DevelopmentBootstrap.ensure_new(season.save)
	MarketFinanceFlows.tick_gates(season.save, season.save.current_date())
	MarketFinanceFlows.season_end(season.save, played_index)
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
	return {"trace": steps, "outcome": result}


static func _reset_wars() -> void:
	PLDatabase.execute("DELETE FROM market_war_event;")
	PLDatabase.execute("DELETE FROM market_bid;")
	PLDatabase.execute("DELETE FROM market_war;")
	PLDatabase.execute("DELETE FROM market_war_block;")
