class_name SeasonRollover
extends RefCounted


static func apply(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {"ok": false, "reason": "no_season"}
	if SeasonHemisphere.both_continents(season):
		return _apply_finished_hemisphere(season)
	if season.save.status() != "complete" or season.record.fixtures.unplayed() > 0:
		return {"ok": false, "reason": "season_open"}
	var heal_from := str(season.save.current_date())
	var played_index := season.save.season_index()
	var played_label := season.save.season_label()
	var index := played_index + 1
	var trace: Array = []
	var settled := SeasonSettle.apply(season)
	trace.append("settle")
	var sanctioned := MarketFFPSanctions.settle(season.save, season.save.current_date())
	trace.append("ffp_sanctions")
	var archived := SeasonArchive.write(season, played_index)
	trace.append("archive")
	var coefficients := LeagueUefaCoefficients.settle_all(season.save, played_index)
	trace.append("uefa_coefficients")
	var amortised := MarketAmortisation.post_due_for_save(season.save, index, season.save.current_date())
	trace.append("amortise")
	var cup_winners := _cup_winners()
	var cup_runners := _cup_runners()
	SeasonCalendar.shift(season, 1)
	trace.append("calendar")
	var label := SeasonCalendar.next_label(season.save.season_label())
	var start := _start_date(season)
	var ageing := SeasonAgeing.apply(season, index, start)
	trace.append("age")
	SeasonCondition.reset_all()
	MarketAmortisation.dispose_orphaned(start, index)
	trace.append("dispose")
	var loans := MarketLoans.review(season.save, start)
	trace.append("loans")
	var contracts := MarketContracts.review(season.save, index, start)
	trace.append("contracts")
	var jobs := JobTick.rollover(season.save, played_index, start)
	trace.append("jobs_review")
	var youth := YouthIntake.apply(season.save, index, start)
	trace.append("youth")
	MarketFinanceFlows.tick_gates(season.save, season.save.current_date())
	MarketFinanceFlows.season_end(season.save, played_index)
	trace.append("finance_tick")
	season.save.put_meta("gates_through", "")
	SeasonArchive.clear_live(season)
	trace.append("clear_live")
	_reset_wars()
	trace.append("reset_wars")
	season.save.put_meta(SeasonSettle.LINKED_KEY, "")
	season.record.report.memo.clear()
	season.save.set_season(index, label)
	trace.append("season_bump")
	_reset_cup_pools()
	trace.append("cup_pools_reset")
	var entries := LeagueEuropeEntries.regenerate(season, played_index, cup_winners)
	trace.append("europe_entries")
	var conmebol_e := LeagueConmebolEntries.regenerate(season, played_index)
	trace.append("conmebol_entries")
	var pools := LeagueCupPools.rebuild(season, played_index, cup_winners, cup_runners)
	trace.append("cup_pools")
	var installed := _install_fixtures(season, index)
	trace.append("fixtures")
	var applied := MarketFFPSanctions.apply_all(season.save)
	MarketFFPSanctions.sync_state(season.save, index, season.save.current_date())
	trace.append("ffp_apply")
	var lists := MarketLists.submit_all(start)
	trace.append("lists")
	season.record.standings.recompute()
	trace.append("standings")
	StrongestXI.apply_all()
	trace.append("xi")
	MarketFinanceFlows.roll(season.save, start)
	trace.append("finance_roll")
	var first := season.record.fixtures.next_date("")
	SeasonAvailability.day_tick(heal_from, first)
	season.save.set_date(first)
	season.save.set_matchday(season.matchday_of(first))
	season.save.set_status("in_progress")
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	trace.append("clock")
	LeagueCupState.start(season)
	trace.append("cup_state")
	LeagueUefaState.start(season)
	trace.append("uefa_state")
	season.record.interest.force_watch()
	trace.append("interest")
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	MarketTick.invalidate()
	MarketShortlist.reset()
	PLRepository.shared().invalidate()
	trace.append("market_scan")
	season.save.put_meta(ConstraintOracles.TRACE_KEY, JSON.stringify(trace))
	ConstraintOracles.after("rollover", {
		"played_index": played_index, "index": index,
		"played_label": played_label, "label": label,
		"expected_label": SeasonCalendar.next_label(played_label),
		"trace": trace,
		"uefa_access": UefaAccessConstraints.context(season.save, played_index),
	})
	return {
		"ok": true, "season_index": index, "season_label": label, "date": first,
		"settled": not settled.is_empty(), "archived": archived, "aged": ageing,
		"amortised": amortised,
		"loans": loans, "contracts": contracts, "jobs": jobs, "youth": youth, "fixtures": installed,
		"entries": entries, "pools": pools, "lists": lists,
		"sanctions": sanctioned, "applied": applied, "coefficients": coefficients,
	}


static func _reset_cup_pools() -> void:
	PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%';")


static func _apply_finished_hemisphere(season: LeagueSeason) -> Dictionary:
	var hemisphere := ""
	if SeasonHemisphere.finished(season, SeasonHemisphere.EUROPE):
		hemisphere = SeasonHemisphere.EUROPE
	elif SeasonHemisphere.finished(season, SeasonHemisphere.SOUTH_AMERICA):
		hemisphere = SeasonHemisphere.SOUTH_AMERICA
	if hemisphere == "":
		return {"ok": false, "reason": "season_open"}
	var comps := SeasonHemisphere.competitions(season, hemisphere)
	var played_index := SeasonHemisphereRollover.index_of(season.save, hemisphere)
	var index := played_index + 1
	var played_label := SeasonHemisphereRollover.label_of(season.save, hemisphere)
	var label := SeasonCalendar.next_label(played_label) if hemisphere == SeasonHemisphere.EUROPE \
		else str(int(played_label.left(4)) + 1)
	var from_date := str(season.save.current_date())
	var trace: Array = []
	var settled := SeasonSettle.apply_hemisphere(season, comps)
	trace.append("settle")
	var sanctioned := MarketFFPSanctions.settle(season.save, season.save.current_date())
	trace.append("ffp_sanctions")
	var archived := SeasonHemisphereRollover.archive(season, hemisphere, played_index)
	trace.append("archive")
	var coefficients := 0
	if hemisphere == SeasonHemisphere.EUROPE:
		coefficients = int(LeagueUefaCoefficients.settle_all(season.save, played_index)
			.get("settled", 0))
	trace.append("uefa_coefficients")
	var amortised := MarketAmortisation.post_due_for_save(season.save, index,
		season.save.current_date())
	trace.append("amortise")
	var start := from_date
	var ageing := SeasonAgeing.apply_hemisphere(season, index, comps)
	trace.append("calendar")
	trace.append("age")
	SeasonCondition.reset_all_for(comps)
	MarketAmortisation.dispose_orphaned(start, index)
	trace.append("dispose")
	var loans := MarketLoans.review(season.save, start)
	trace.append("loans")
	var contracts := MarketContracts.review(season.save, index, start)
	trace.append("contracts")
	var jobs := JobTick.rollover(season.save, played_index, start)
	trace.append("jobs_review")
	var youth := YouthIntake.apply(season.save, index, start)
	trace.append("youth")
	MarketFinanceFlows.tick_gates(season.save, season.save.current_date())
	MarketFinanceFlows.season_end(season.save, played_index)
	trace.append("finance_tick")
	SeasonHemisphereRollover.clear_fixtures(comps)
	trace.append("clear_live")
	_reset_wars()
	trace.append("reset_wars")
	SeasonHemisphereRollover.set_season(season.save, hemisphere, index, label)
	trace.append("season_bump")
	_reset_cup_pools()
	trace.append("cup_pools_reset")
	var entries := 0
	if hemisphere == SeasonHemisphere.EUROPE:
		entries = int(LeagueEuropeEntries.regenerate(season, played_index, _cup_winners())
			.get("written", 0))
	trace.append("europe_entries")
	LeagueConmebolEntries.regenerate(season, played_index)
	trace.append("conmebol_entries")
	var pools := 0
	if hemisphere == SeasonHemisphere.EUROPE:
		pools = int(LeagueCupPools.rebuild(season, played_index, _cup_winners(), _cup_runners())
			.get("written", 0))
	trace.append("cup_pools")
	var installed := SeasonHemisphereRollover.install_fixtures(season, comps, index)
	trace.append("fixtures")
	var applied := MarketFFPSanctions.apply_all(season.save)
	MarketFFPSanctions.sync_state(season.save, index, season.save.current_date())
	trace.append("ffp_apply")
	var lists := MarketLists.submit_all(start)
	trace.append("lists")
	season.record.standings.recompute()
	trace.append("standings")
	StrongestXI.apply_all()
	trace.append("xi")
	MarketFinanceFlows.roll(season.save, start)
	trace.append("finance_roll")
	var other_next := SeasonHemisphere.next_date(season, SeasonHemisphere.other(hemisphere))
	var own_next := SeasonHemisphere.next_date(season, hemisphere)
	var clock := from_date
	if own_next != "" and own_next > clock:
		clock = own_next
	if other_next != "" and other_next < clock:
		clock = other_next
	clock = maxi_date(clock, from_date)
	season.save.set_date(clock)
	season.save.set_matchday(season.matchday_of(clock))
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	trace.append("clock")
	LeagueCupState.start(season)
	trace.append("cup_state")
	LeagueUefaState.start(season)
	trace.append("uefa_state")
	season.record.interest.force_watch()
	trace.append("interest")
	PLRepository.shared().invalidate()
	MarketTick.invalidate()
	MarketShortlist.reset()
	trace.append("market_scan")
	season.save.put_meta(SeasonHemisphere.trace_key(hemisphere), JSON.stringify(trace))
	season.save.put_meta(ConstraintOracles.TRACE_KEY, JSON.stringify(trace))
	ConstraintOracles.after("rollover", {
		"played_index": played_index, "index": index,
		"played_label": played_label, "label": label,
		"expected_label": label,
		"trace": trace,
		"uefa_access": UefaAccessConstraints.context(season.save, played_index),
	})
	return {
		"ok": true, "hemisphere": hemisphere, "season_index": index, "season_label": label,
		"date": clock, "settled": not settled.is_empty(), "archived": archived,
		"aged": ageing, "amortised": amortised, "loans": loans, "contracts": contracts,
		"jobs": jobs, "youth": youth, "fixtures": installed, "entries": entries,
		"pools": pools, "lists": lists, "sanctions": sanctioned, "applied": applied,
		"coefficients": coefficients,
	}


static func maxi_date(a: String, b: String) -> String:
	return a if a >= b else b


static func _reset_wars() -> void:
	for table in ["market_war_event", "market_bid", "market_war", "market_war_block"]:
		PLDatabase.execute("DELETE FROM %s;" % table)


static func _cup_winners() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		var winner := LeagueCupState.winner(competition_id)
		if winner != "":
			out[competition_id] = winner
	var season := LeagueSeason.active
	if season != null:
		var settled := SeasonSettle.stored_payload(season)
		var playoff: Variant = settled.get("europe_playoff", {})
		if playoff is Dictionary:
			var won := str((playoff as Dictionary).get("winner_club_id", ""))
			if won != "":
				out["_europe_playoff_winner"] = won
	return out


static func _cup_runners() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		var runner := LeagueCupState.runner_up(competition_id)
		if runner != "":
			out[competition_id] = runner
	return out


static func _start_date(season: LeagueSeason) -> String:
	if season.save.actives.is_empty():
		return ""
	var rules := season.save.rules_for(str(season.save.actives[0]))
	var start := str(rules.get("season_start", ""))
	return start


static func _install_fixtures(season: LeagueSeason, index: int) -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	for i in range(season.save.actives.size()):
		var cid := str(season.save.actives[i])
		var rules := season.save.rules_for(cid)
		var mode := str(rules.get("calendar_mode", "generated"))
		var built := FixtureCalendar.build(mode, rules, seed + index * 7919 + i * 97, cid)
		if mode == "real":
			for fx in built:
				fx["kickoff"] = FixtureCalendar.add_years(str(fx["kickoff"]), index)
		if not built.is_empty() and season.record.fixtures.install(built, cid, false):
			done += 1
	return done
