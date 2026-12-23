class_name SeasonRolloverRun
extends RefCounted


var season: LeagueSeason
var hemisphere := ""
var competitions: Array = []
var played_index := 0
var index := 0
var played_label := ""
var from_date := ""
var label := ""
var start := ""
var clock := ""
var winners: Dictionary = {}
var runners: Dictionary = {}
var trace: Array = []
var outcome: Dictionary = {}
var others_before: Dictionary = {}


func _init(owner: LeagueSeason, plan: Dictionary) -> void:
	season = owner
	hemisphere = str(plan["hemisphere"])
	competitions = plan["competitions"]
	played_index = int(plan["played_index"])
	index = int(plan["index"])
	played_label = str(plan["played_label"])
	from_date = str(plan["from_date"])
	others_before = _other_cycles()


func run() -> Dictionary:
	_settle()
	_close_books()
	_advance_calendar()
	_review_squads()
	_bump_season()
	_rebuild_competitions()
	_apply_market()
	_advance_clock()
	_seal()
	return _outcome()


func _settle() -> void:
	var settled := SeasonSettle.apply_hemisphere(season, competitions) if _scoped() \
		else SeasonSettle.apply(season)
	trace.append("settle")
	var sanctioned := MarketFFPSanctions.settle(season.save, season.save.current_date())
	trace.append("ffp_sanctions")
	var archived: Variant = SeasonHemisphereRollover.archive(season, hemisphere, played_index) \
		if _scoped() else SeasonArchive.write(season, played_index)
	trace.append("archive")
	outcome["settled"] = not settled.is_empty()
	outcome["sanctions"] = sanctioned
	outcome["archived"] = archived


func _close_books() -> void:
	var coefficients: Variant = 0
	if not _scoped():
		coefficients = LeagueUefaCoefficients.settle_all(season.save, played_index)
	elif hemisphere == SeasonHemisphere.EUROPE:
		coefficients = int(LeagueUefaCoefficients.settle_all(season.save, played_index)
			.get("settled", 0))
	trace.append("uefa_coefficients")
	var amortised := MarketAmortisation.post_due_for_save(season.save, index,
		season.save.current_date())
	trace.append("amortise")
	outcome["coefficients"] = coefficients
	outcome["amortised"] = amortised
	winners = cup_winners()
	runners = cup_runners()


func _advance_calendar() -> void:
	label = played_label
	start = from_date
	if not _scoped():
		SeasonCalendar.shift(season, 1)
		label = SeasonHemisphere.next_label(season, played_label)
		start = _start_date()
	elif SeasonHemisphere.split_year(hemisphere):
		label = SeasonCalendar.next_label(played_label)
	else:
		label = str(int(played_label.left(4)) + 1)
	trace.append("calendar")


func _review_squads() -> void:
	var ageing := SeasonAgeing.apply_hemisphere(season, index, competitions) if _scoped() \
		else SeasonAgeing.apply(season, index, start)
	trace.append("age")
	if not _scoped():
		SeasonCondition.reset_all()
	else:
		SeasonCondition.reset_all_for(competitions)
	MarketAmortisation.dispose_orphaned(start, index)
	trace.append("dispose")
	var loans := MarketLoans.review(season.save, start)
	trace.append("loans")
	var contracts := MarketContracts.review(season.save, index, start)
	trace.append("contracts")
	var jobs := JobTick.rollover(season.save, played_index, start)
	trace.append("jobs_review")
	var academy: Variant = {}
	var youth: Variant = {}
	if not _cup_only():
		academy = AcademyPromotion.run_ai_rollover(season.save, start,
			competitions if _scoped() else [])
	trace.append("academy")
	if not _cup_only():
		youth = YouthIntake.apply(season.save, index, start,
			competitions if _scoped() else [])
	trace.append("youth")
	DevelopmentBootstrap.ensure_new(season.save)
	MarketFinanceFlows.tick_gates(season.save, season.save.current_date())
	MarketFinanceFlows.season_end(season.save, played_index)
	trace.append("finance_tick")
	if not _scoped():
		season.save.put_meta("gates_through", "")
		SeasonArchive.clear_live(season)
	else:
		SeasonHemisphereRollover.clear_fixtures(competitions)
	trace.append("clear_live")
	season.record.player_interest.sweep_orphans()
	if not _scoped():
		PlayerForm.clear_all()
	else:
		PlayerForm.clear_for(competitions)
	trace.append("player_form")
	_reset_wars()
	trace.append("reset_wars")
	outcome["aged"] = ageing
	outcome["loans"] = loans
	outcome["contracts"] = contracts
	outcome["jobs"] = jobs
	outcome["youth"] = youth
	outcome["academy"] = academy


func _bump_season() -> void:
	if not _scoped():
		season.save.put_meta(SeasonSettle.LINKED_KEY, "")
		season.record.report.memo.clear()
		season.save.set_season(index, label)
	else:
		season.save.put_meta("%s_%s" % [SeasonSettle.LINKED_KEY, hemisphere], "")
		SeasonHemisphereRollover.set_season(season.save, hemisphere, index, label)
	trace.append("season_bump")
	_reset_cup_pools()
	if _scoped():
		SeasonHemisphereRollover.restart_cups(season, hemisphere, label)
	trace.append("cup_pools_reset")


func _rebuild_competitions() -> void:
	var entries: Variant = 0
	if not _scoped():
		entries = LeagueEuropeEntries.regenerate(season, played_index, winners)
	elif hemisphere == SeasonHemisphere.EUROPE:
		entries = int(LeagueEuropeEntries.regenerate(season, played_index, winners)
			.get("written", 0))
	trace.append("europe_entries")
	LeagueConmebolEntries.regenerate(season, played_index)
	trace.append("conmebol_entries")
	var pools: Variant = 0
	if not _scoped():
		pools = LeagueCupPools.rebuild(season, played_index, winners, runners)
		TurkeyCupPools.rebuild(season, played_index, winners, runners)
		CountryCupPools.rebuild(season, "Australia", played_index, winners, runners)
		CountryCupPools.rebuild(season, "Japan", played_index, winners, runners)
		CountryCupPools.rebuild(season, "South Korea", played_index, winners, runners)
	elif hemisphere == SeasonHemisphere.EUROPE:
		pools = int(LeagueCupPools.rebuild(season, played_index, winners, runners)
			.get("written", 0))
		pools = int(pools) + int(TurkeyCupPools.rebuild(
			season, played_index, winners, runners).get("written", 0))
		pools = int(pools) + int(CountryCupPools.rebuild(
			season, "Japan", played_index, winners, runners).get("written", 0))
	elif hemisphere == SeasonHemisphere.AUSTRALIA:
		pools = int(CountryCupPools.rebuild(season, "Australia", played_index, winners, runners)
			.get("ok", false))
	elif hemisphere == SeasonHemisphere.KOREA:
		pools = int(CountryCupPools.rebuild(season, "South Korea", played_index, winners, runners)
			.get("ok", false))
	trace.append("cup_pools")
	var installed := 0
	if not _scoped():
		installed = _install_fixtures()
	else:
		installed = SeasonHemisphereRollover.install_fixtures(season, competitions, index)
	trace.append("fixtures")
	outcome["entries"] = entries
	outcome["pools"] = pools
	outcome["fixtures"] = installed


func _apply_market() -> void:
	var applied := MarketFFPSanctions.apply_all(season.save)
	MarketFFPSanctions.sync_state(season.save, index, season.save.current_date())
	trace.append("ffp_apply")
	var lists := MarketLists.submit_all(start)
	trace.append("lists")
	season.record.standings.recompute()
	trace.append("standings")
	LineupSelection.apply_all()
	trace.append("xi")
	MarketFinanceFlows.roll(season.save, start)
	if not _scoped() or hemisphere == SeasonHemisphere.EUROPE:
		outcome["links"] = ClubLinkSeason.rollover(season.save, index, start)
	trace.append("finance_roll")
	outcome["applied"] = applied
	outcome["lists"] = lists


func _advance_clock() -> void:
	clock = from_date
	if not _scoped():
		clock = maxi_date(SeasonHemisphere.landing(season, "",
			season.record.fixtures.next_date("")), from_date)
	else:
		var other_next := SeasonHemisphere.next_date_outside(season, hemisphere)
		var own_next := SeasonHemisphere.landing(season, hemisphere,
			SeasonHemisphere.next_date(season, hemisphere))
		if own_next != "" and own_next > clock:
			clock = own_next
		if other_next != "" and other_next < clock:
			clock = other_next
		clock = maxi_date(clock, from_date)
	season.save.set_date(clock)
	season.save.set_matchday(season.matchday_of(clock))
	season.save.set_status("in_progress")
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	trace.append("clock")
	LeagueCupState.start(season)
	trace.append("cup_state")
	LeagueUefaState.start(season)
	trace.append("uefa_state")
	if not _scoped():
		FriendliesMint.run(season)
		var refreshed := season.record.fixtures.next_date("")
		if refreshed != "":
			clock = maxi_date(SeasonHemisphere.landing(season, "", refreshed), from_date)
		season.save.set_date(clock)
		season.save.set_matchday(season.matchday_of(clock))
		SeasonAvailability.day_tick(from_date, clock)
		season.save.reload()
		season.rules_by = season.save.rules_by
		season.rules = season.save.rules
	season.record.interest.force_watch()
	trace.append("interest")
	_reset_market()
	trace.append("market_scan")


func _seal() -> void:
	if _scoped():
		season.save.put_meta(SeasonHemisphere.trace_key(hemisphere), JSON.stringify(trace))
	season.save.put_meta(ConstraintOracles.TRACE_KEY, JSON.stringify(trace))
	ConstraintOracles.after("rollover", {
		"played_index": played_index, "index": index,
		"played_label": played_label, "label": label,
		"expected_label": _expected_label(),
		"others_before": others_before, "others_after": _other_cycles(),
		"trace": trace,
		"uefa_access": UefaAccessConstraints.context(season.save, played_index),
	})


func _outcome() -> Dictionary:
	var out := {
		"ok": true, "season_index": index, "season_label": label, "date": clock,
		"settled": bool(outcome.get("settled", false)),
		"archived": outcome.get("archived"), "aged": outcome.get("aged", {}),
		"amortised": outcome.get("amortised", 0), "loans": outcome.get("loans"),
		"contracts": outcome.get("contracts"), "jobs": outcome.get("jobs"),
		"youth": outcome.get("youth"), "academy": outcome.get("academy"),
		"fixtures": outcome.get("fixtures", 0),
		"entries": outcome.get("entries"), "pools": outcome.get("pools"),
		"lists": outcome.get("lists"), "sanctions": outcome.get("sanctions"),
		"applied": outcome.get("applied"), "coefficients": outcome.get("coefficients", 0),
	}
	if _scoped():
		out["hemisphere"] = hemisphere
	return out


func _scoped() -> bool:
	return hemisphere != ""


func _other_cycles() -> Dictionary:
	var out := {}
	if not _scoped():
		return out
	for cycle in SeasonHemisphere.CYCLES:
		if str(cycle) == hemisphere:
			continue
		out[str(cycle)] = "%d|%s" % [SeasonHemisphereRollover.index_of(season.save, str(cycle)),
			SeasonHemisphereRollover.label_of(season.save, str(cycle))]
	return out


func _cup_only() -> bool:
	return _scoped() and competitions.is_empty()


func _start_date() -> String:
	if season.save.actives.is_empty():
		return ""
	var rules := season.save.rules_for(str(season.save.actives[0]))
	return str(rules.get("season_start", ""))


func _install_fixtures() -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	for i in range(season.save.actives.size()):
		var cid := str(season.save.actives[i])
		var rules := season.save.rules_for(cid)
		var mode := str(rules.get("calendar_mode", "generated"))
		var built := LeagueSeasonBoot.build_fixtures(mode, rules,
			seed + index * 7919 + i * 97, cid)
		if mode == "real":
			for fx in built:
				fx["kickoff"] = FixtureCalendar.add_years(str(fx["kickoff"]), index)
		if not built.is_empty() and season.record.fixtures.install(built, cid, false):
			FixtureScheduler.settle(season.save)
			done += 1
	return done


func _expected_label() -> String:
	if not _scoped():
		return SeasonHemisphere.next_label(season, played_label)
	if SeasonHemisphere.split_year(hemisphere):
		return SeasonCalendar.next_label(played_label)
	return str(int(played_label.left(4)) + 1)


func _reset_market() -> void:
	if not _scoped():
		season.save.reload()
		season.rules_by = season.save.rules_by
		season.rules = season.save.rules
		MarketTick.invalidate()
		MarketShortlist.reset()
		PLRepository.shared().invalidate()
	else:
		PLRepository.shared().invalidate()
		MarketTick.invalidate()
		MarketShortlist.reset()


static func cup_winners() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		if not LeagueCup.is_cup(competition_id):
			continue
		var winner := LeagueCupState.winner(competition_id)
		if winner != "":
			out[competition_id] = winner
	var active := LeagueSeason.active
	if active != null:
		out.merge(EuropePlayoffs.winners(SeasonSettle.stored_payload(active)), true)
	return out


static func cup_runners() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT DISTINCT competition_id FROM cup_tie;"):
		var competition_id := str(row["competition_id"])
		if not LeagueCup.is_cup(competition_id):
			continue
		var runner := LeagueCupState.runner_up(competition_id)
		if runner != "":
			out[competition_id] = runner
	return out


static func maxi_date(a: String, b: String) -> String:
	return a if a >= b else b


func _reset_wars() -> void:
	PLDatabase.execute("DELETE FROM market_war_event;")
	PLDatabase.execute("DELETE FROM market_bid;")
	PLDatabase.execute("DELETE FROM market_war;")
	PLDatabase.execute("DELETE FROM market_war_block;")


func _reset_cup_pools() -> void:
	PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%';")
