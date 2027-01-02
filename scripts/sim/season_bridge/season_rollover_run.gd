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
var promoted_before: Dictionary = {}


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
	PLDatabase.transaction("BEGIN TRANSACTION;")
	_settle()
	_close_books()
	_advance_calendar()
	_review_squads()
	_bump_season()
	_rebuild_competitions()
	_apply_market()
	_advance_clock()
	_seal()
	var out := _outcome()
	PLDatabase.transaction("COMMIT;")
	return out


func _settle() -> void:
	promoted_before = SeasonRolloverPromotions.map_clubs(season.save,
		competitions if _scoped() else season.save.actives)
	var settled := SeasonSettle.apply_hemisphere(season, competitions) if _scoped() \
		else SeasonSettle.apply(season)
	trace.append("settle")
	var sanctions := _scoped_full(func() -> Variant:
		return MarketFFPSanctions.settle(season.save, season.save.current_date()))
	trace.append("ffp_sanctions")
	var archived: Variant = SeasonHemisphereRollover.archive(season, hemisphere, played_index) \
		if _scoped() else SeasonArchive.write(season, played_index)
	if _scoped():
		SeasonArchive.archive_players(season, competitions, played_index)
	trace.append("archive")
	outcome["settled"] = not settled.is_empty()
	outcome["sanctions"] = sanctions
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
		season.save.current_date(), full_competitions())
	trace.append("amortise")
	outcome["coefficients"] = coefficients
	outcome["amortised"] = amortised
	winners = SeasonRolloverCups.winners()
	runners = SeasonRolloverCups.runners()
	var honoured: Array = winners.keys() if not _scoped() \
		else SeasonHemisphere.cups(season, hemisphere)
	outcome["cup_honours"] = SeasonRolloverCups.record_honours(played_index, winners,
		runners, honoured)


func _advance_calendar() -> void:
	label = played_label
	start = from_date
	if not _scoped():
		var shift_label := SeasonCalendar.next_label(season.save.season_label())
		SeasonCalendar.shift(season, 1)
		_shift_continental(shift_label)
		label = SeasonHemisphere.next_label(season, played_label)
		start = _start_date()
	else:
		label = SeasonHemisphere.next_rollover_label(hemisphere, played_label)
	trace.append("calendar")


func _shift_continental(shift_label: String) -> void:
	var cups: Array = []
	for cid in LeagueConmebol.active_ids(season.save):
		if not cups.has(str(cid)):
			cups.append(str(cid))
	for cid in LeagueAfc.active_ids(season.save):
		if not cups.has(str(cid)):
			cups.append(str(cid))
	for cid in cups:
		SeasonCalendar.shift_competition(str(cid), 1, shift_label)
	PLRepository.shared().invalidate()


func _review_squads() -> void:
	SeasonRolloverPromotions.bootstrap(season.save, promoted_before, start, index)
	var reviewed: Dictionary = SeasonRolloverSquads.review(
		season, hemisphere, competitions, index, played_index, start)
	for step in (reviewed["trace"] as Array):
		trace.append(str(step))
	outcome.merge(reviewed["outcome"] as Dictionary, true)


func _bump_season() -> void:
	if not _scoped():
		season.save.put_meta(SeasonSettle.LINKED_KEY, "")
		season.record.report.memo.clear()
		season.save.set_season(index, label)
	else:
		season.save.put_meta("%s_%s" % [SeasonSettle.LINKED_KEY, hemisphere], "")
		SeasonHemisphereRollover.set_season(season.save, hemisphere, index, label)
	trace.append("season_bump")
	var switched := SimulationDetail.apply_rollover(season, hemisphere, competitions, index,
		start)
	outcome["detail_switch"] = switched
	trace.append("detail_switch")
	SeasonRolloverCups.prepare(season, hemisphere, label)
	trace.append("cup_pools_reset")


func _rebuild_competitions() -> void:
	var entries: Variant = 0
	if not _scoped():
		entries = LeagueEuropeEntries.regenerate(season, played_index, winners)
	elif hemisphere == SeasonHemisphere.EUROPE:
		entries = int(LeagueEuropeEntries.regenerate(season, played_index, winners)
			.get("written", 0))
	trace.append("europe_entries")
	var conmebol_overrides := {"winners": winners}
	if not _scoped() or hemisphere == SeasonHemisphere.SOUTH_AMERICA:
		LeagueConmebolEntries.regenerate(season, played_index, conmebol_overrides)
	LeagueAfcDraw.close(season, hemisphere, label, winners)
	trace.append("conmebol_entries")
	var pools: Variant = SeasonRolloverCups.rebuild_pools(
		season, hemisphere, played_index, winners, runners)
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
	var applied := MarketFFPSanctions.apply_all(season.save, full_competitions())
	_scoped_full(func() -> Variant:
		return MarketFFPSanctions.sync_state(season.save, index, season.save.current_date()))
	trace.append("ffp_apply")
	var lists_date := _lists_date()
	var lists: Variant = _scoped_full(func() -> Variant:
		return MarketListsSubmitAll.submit_all(lists_date))
	trace.append("lists")
	season.record.standings.recompute()
	trace.append("standings")
	_scoped_full(func() -> Variant:
		return LineupSelection.apply_all())
	trace.append("xi")
	_scoped_full(func() -> Variant:
		return MarketFinanceFlows.roll(season.save, start))
	if not _scoped() or hemisphere == SeasonHemisphere.EUROPE:
		outcome["links"] = ClubLinkSeason.rollover(season.save, index, start)
	trace.append("finance_roll")
	outcome["applied"] = applied
	outcome["lists"] = lists


func _advance_clock() -> void:
	var advanced: Dictionary = SeasonRolloverClock.advance(season, hemisphere, from_date)
	clock = str(advanced["clock"])
	for step in (advanced["trace"] as Array):
		trace.append(str(step))
	LeagueAfcDraw.tick(season)


func _seal() -> void:
	var scope: Array = []
	if _scoped():
		season.save.put_meta(SeasonHemisphere.trace_key(hemisphere), JSON.stringify(trace))
		scope = competitions.duplicate()
		for cid in SeasonHemisphere.cups(season, hemisphere):
			if not scope.has(str(cid)):
				scope.append(str(cid))
		SeasonArchive.settle_bans()
	season.save.put_meta(ConstraintOracles.TRACE_KEY, JSON.stringify(trace))
	ConstraintOracles.after("rollover", {
		"played_index": played_index, "index": index,
		"played_label": played_label, "label": label,
		"expected_label": _expected_label(),
		"before_date": from_date, "after_date": clock,
		"others_before": others_before, "others_after": _other_cycles(),
		"competitions": scope,
		"trace": trace,
		"detail_switch": outcome.get("detail_switch", {}),
		"uefa_access": UefaAccessConstraints.context(season.save, played_index),
		"replenish": RolloverReplenishScopes.context(season.save, competitions, index,
			start, _scoped()),
	})


func _outcome() -> Dictionary:
	var out := {
		"ok": true, "season_index": index, "season_label": label, "date": clock,
		"settled": bool(outcome.get("settled", false)),
		"archived": outcome.get("archived"), "aged": outcome.get("aged", {}),
		"amortised": outcome.get("amortised", 0), "loans": outcome.get("loans"),
		"contracts": outcome.get("contracts"), "jobs": outcome.get("jobs"),
		"youth": outcome.get("youth"), "academy": outcome.get("academy"),
		"developed": outcome.get("developed", {}),
		"fixtures": outcome.get("fixtures", 0),
		"entries": outcome.get("entries"), "pools": outcome.get("pools"),
		"lists": outcome.get("lists"), "sanctions": outcome.get("sanctions"),
		"applied": outcome.get("applied"), "coefficients": outcome.get("coefficients", 0),
		"detail_switch": outcome.get("detail_switch", {}),
	}
	if _scoped():
		out["hemisphere"] = hemisphere
	return out


func _scoped() -> bool:
	return hemisphere != ""


func full_competitions() -> Array:
	var out: Array = []
	if not _scoped():
		return out
	for raw in competitions:
		var cid := str(raw)
		if season.save.is_full(cid):
			out.append(cid)
	return out


func _scoped_full(fn: Callable) -> Variant:
	if not _scoped():
		return fn.call()
	return SeasonCycleState.scoped(season, full_competitions(), fn)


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


func _start_date() -> String:
	if season.save.actives.is_empty():
		return ""
	var rules := season.save.rules_for(str(season.save.actives[0]))
	return str(rules.get("season_start", ""))


func _lists_date() -> String:
	if not _scoped():
		return start
	var day := from_date
	var other_next := SeasonCycleState.next_date_outside(season, hemisphere)
	var own_next := SeasonHemisphere.landing(season, hemisphere,
		SeasonCycleState.next_date(season, hemisphere))
	if own_next != "" and own_next > day:
		day = own_next
	if other_next != "" and other_next < day:
		day = other_next
	return SeasonRolloverClock.maxi_date(day, from_date)


func _install_fixtures() -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	for i in range(season.save.actives.size()):
		var cid := str(season.save.actives[i])
		var rules := season.save.rules_for(cid)
		if LeagueGroups.regional(cid):
			LeagueGroups.write_regional(cid, rules)
		var built := LeagueSeasonBoot.build_fixtures("generated", rules,
			seed + index * 7919 + i * 97, cid)
		if not built.is_empty() and season.record.fixtures.install(built, cid, false):
			FixtureScheduler.settle(season.save)
			done += 1
	return done


func _expected_label() -> String:
	if not _scoped():
		return SeasonHemisphere.next_label(season, played_label)
	return SeasonHemisphere.next_rollover_label(hemisphere, played_label)
