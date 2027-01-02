class_name SeasonFastRollover
extends RefCounted


static func drain(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null or season.record == null:
		return out
	if season.save.status() == "complete":
		return out
	if season.save.fast_competition_ids().is_empty():
		return out
	var guard := 0
	while guard < SeasonHemisphere.CYCLES.size() * 2:
		guard += 1
		var cycle := SeasonCycleState.finished_cycle(season, true)
		if cycle == "":
			break
		var result := run(season, cycle)
		if not bool(result.get("ok", false)):
			break
		out.append(cycle)
	return out


static func run(season: LeagueSeason, hemisphere: String) -> Dictionary:
	var blocked := _blocked_reason(season, hemisphere)
	if blocked != "":
		return {"ok": false, "reason": blocked}
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var comps := SeasonCycleState.competitions(season, hemisphere)
	var played_index := SeasonHemisphere.index_of(season.save, hemisphere)
	var played_label := SeasonHemisphere.label(season.save, hemisphere)
	var index := played_index + 1
	var label := SeasonHemisphere.next_rollover_label(hemisphere, played_label)
	var from_date := str(season.save.current_date())
	var others_before := _other_cycles(season, hemisphere)
	var outcome := {}
	var trace := _apply_steps(season, hemisphere, comps, index, played_index, from_date, label,
		outcome)
	var switched: Dictionary = outcome.get("detail_switch", {})
	_seal(season, hemisphere, played_index, index, played_label, label, others_before,
		from_date, trace, switched, comps)
	_reload(season)
	var result := _result(season, hemisphere, index, label, outcome)
	PLDatabase.transaction("COMMIT;")
	return result


static func _blocked_reason(season: LeagueSeason, hemisphere: String) -> String:
	if season == null or season.save == null or season.record == null:
		return "no_season"
	if not SeasonHemisphere.CYCLES.has(hemisphere):
		return "no_cycle"
	if not season.save.ensure_open():
		return "no_save"
	if not SeasonCycleState.fast_only(season, hemisphere):
		return "full_cycle"
	if not SeasonCycleState.finished(season, hemisphere):
		return "cycle_open"
	return ""


static func _apply_steps(season: LeagueSeason, hemisphere: String, comps: Array, index: int,
		played_index: int, from_date: String, label: String, outcome: Dictionary) -> Array:
	var trace: Array = []
	outcome["settled"] = SeasonSettle.apply_hemisphere(season, comps)
	trace.append("settle")
	var winners := SeasonRolloverCups.winners()
	var runners := SeasonRolloverCups.runners()
	if hemisphere == SeasonHemisphere.EUROPE:
		outcome["links"] = ClubLinkSeason.rollover(season.save, index, from_date)
	outcome["archived"] = SeasonArchive.archive_cycle(season, comps, played_index)
	outcome["archived_players"] = SeasonArchive.archive_players(season, comps, played_index)
	trace.append("archive")
	outcome["coefficients"] = _coefficients(season, hemisphere, played_index)
	trace.append("coefficients")
	trace.append("calendar")
	outcome["aged"] = SeasonAgeing.apply_hemisphere(season, index, comps)
	trace.append("age")
	outcome["contracts"] = MarketContracts.review(season.save, index, from_date, comps)
	trace.append("contracts")
	outcome["developed"] = FastDevelopment.apply(season.save, played_index, from_date,
		comps, hemisphere, true)
	trace.append("fast_dev")
	outcome["replenished"] = FastSquadReplenish.apply(season.save, index, from_date, comps)
	trace.append("fast_replenish")
	outcome["cleared"] = _clear_live(season, hemisphere, comps)
	trace.append("clear_live")
	_bump(season, hemisphere, index, label)
	trace.append("season_bump")
	var switched := SimulationDetail.apply_rollover(season, hemisphere, comps, index,
		from_date)
	outcome["detail_switch"] = switched
	trace.append("detail_switch")
	outcome["pools"] = _cup_pools_reset(season, hemisphere, label)
	trace.append("cup_pools_reset")
	outcome["continental"] = _continental_entries(season, hemisphere, played_index, label,
		winners)
	trace.append("continental_entries")
	outcome["cup_pools"] = _cup_pools(season, hemisphere, played_index, winners, runners)
	trace.append("cup_pools")
	outcome["fixtures"] = _install_fixtures(season, comps, index)
	_start_states(season)
	_upgrade_friendlies(season, hemisphere, switched)
	SeasonArchive.settle_bans()
	trace.append("fixtures")
	return trace


static func _result(season: LeagueSeason, hemisphere: String, index: int, label: String,
		outcome: Dictionary) -> Dictionary:
	return {
		"ok": true, "season_index": index, "season_label": label, "fast": true,
		"date": str(season.save.current_date()), "hemisphere": hemisphere,
		"settled": not (outcome.get("settled", {}) as Dictionary).is_empty(),
		"archived": int(outcome.get("archived", 0)),
		"archived_players": int(outcome.get("archived_players", 0)),
		"coefficients": outcome.get("coefficients", 0),
		"aged": outcome.get("aged", {}), "contracts": outcome.get("contracts", {}),
		"developed": outcome.get("developed", {}),
		"replenished": outcome.get("replenished", {}),
		"cleared": int(outcome.get("cleared", 0)),
		"pools": outcome.get("pools", 0),
		"continental": outcome.get("continental", 0),
		"cup_pools": outcome.get("cup_pools", 0),
		"detail_switch": outcome.get("detail_switch", {}),
		"fixtures": int(outcome.get("fixtures", 0)),
	}


static func _coefficients(season: LeagueSeason, hemisphere: String,
		played_index: int) -> Variant:
	if SeasonHemisphere.cups(season, hemisphere).is_empty():
		return 0
	if hemisphere == SeasonHemisphere.EUROPE:
		return LeagueUefaCoefficients.settle_all(season.save, played_index)
	return 0


static func _clear_live(season: LeagueSeason, hemisphere: String, comps: Array) -> int:
	var other := SeasonHemisphere.cups(season, hemisphere)
	var cleared_ids: Array = []
	var binds: Array = []
	for cid in comps:
		cleared_ids.append(str(cid))
		binds.append([str(cid)])
	for cid in other:
		if not comps.has(str(cid)):
			cleared_ids.append(str(cid))
			binds.append([str(cid)])
	if not binds.is_empty():
		PLDatabase.transaction("BEGIN TRANSACTION;")
		SeasonArchive.clear_match_events(cleared_ids)
		PLDatabase.update_many(
			"DELETE FROM job_fixture_stat WHERE fixture_id IN (SELECT id FROM league_fixture "
			+ "WHERE competition_id = ?);", binds)
		for table in ["league_fixture", "league_table", "league_player_stat",
				"league_discipline", "cup_tie", "cup_round"]:
			PLDatabase.update_many("DELETE FROM %s WHERE competition_id = ?;" % table, binds)
		PLDatabase.transaction("COMMIT;")
	var cleared := 0
	for cid in comps:
		if LeagueSplits.clear_for(season, str(cid)):
			cleared += 1
	return cleared


static func _bump(season: LeagueSeason, hemisphere: String, index: int, label: String) -> void:
	season.save.put_meta("%s_%s" % [SeasonSettle.LINKED_KEY, hemisphere], "")
	season.save.put_meta(SeasonHemisphere.KEY_INDEX % hemisphere, str(maxi(index, 0)))
	season.save.put_meta(SeasonHemisphere.KEY_LABEL % hemisphere, label)


static func _cup_pools_reset(season: LeagueSeason, hemisphere: String, label: String) -> int:
	SeasonRolloverCups.prepare(season, hemisphere, label)
	return SeasonHemisphere.cups(season, hemisphere).size()


static func _continental_entries(season: LeagueSeason, hemisphere: String,
		played_index: int, label: String, winners: Dictionary) -> Variant:
	var entries: Variant = 0
	if hemisphere == SeasonHemisphere.EUROPE:
		entries = LeagueEuropeEntries.regenerate(season, played_index, winners)
	elif hemisphere == SeasonHemisphere.SOUTH_AMERICA:
		entries = LeagueConmebolEntries.regenerate(season, played_index,
			{"winners": winners})
	LeagueAfcDraw.close(season, hemisphere, label, winners)
	return entries


static func _cup_pools(season: LeagueSeason, hemisphere: String, played_index: int,
		winners: Dictionary, runners: Dictionary) -> Variant:
	return SeasonRolloverCups.rebuild_pools(season, hemisphere, played_index, winners,
		runners)


static func _start_states(season: LeagueSeason) -> void:
	FixtureScheduler.defer_begin()
	LeagueCupState.start(season)
	LeagueUefaState.start(season)
	LeagueConmebolState.start(season)
	LeagueAfcState.start(season)
	FixtureScheduler.defer_end(season.save)
	LeagueAfcDraw.tick(season)


static func _upgrade_friendlies(season: LeagueSeason, hemisphere: String,
		switched: Dictionary) -> void:
	if (switched.get("upgraded", []) as Array).is_empty():
		return
	_reload(season)
	FriendliesMint.run(season, hemisphere)
	_reload(season)


static func _install_fixtures(season: LeagueSeason, comps: Array, index: int) -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	FixtureScheduler.defer_begin()
	for cid in comps:
		var rules: Dictionary = season.save.rules_for(str(cid)).duplicate(true)
		rules["season_start"] = FixtureCalendar.add_years(str(rules.get("season_start", "")), 1)
		rules["season_end"] = FixtureCalendar.add_years(str(rules.get("season_end", "")), 1)
		LeagueRules.write(str(cid), rules)
		season.save.rules_by[str(cid)] = LeagueRules.normalize(rules)
		if LeagueGroups.regional(str(cid)):
			LeagueGroups.write_regional(str(cid), rules)
		var built := LeagueSeasonBoot.build_fixtures("generated", rules, seed + index * 7919,
			str(cid))
		if not built.is_empty() and season.record.fixtures.install(built, str(cid), false):
			FixtureScheduler.settle(season.save)
			done += 1
	FixtureScheduler.defer_end(season.save)
	if done > 0:
		season.record.standings.recompute()
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	return done


static func _seal(season: LeagueSeason, hemisphere: String, played_index: int, index: int,
		played_label: String, label: String, others_before: Dictionary, before_date: String,
		trace: Array, detail_switch: Dictionary = {}, competitions: Array = []) -> void:
	season.save.put_meta(SeasonHemisphere.trace_key(hemisphere), JSON.stringify(trace))
	season.save.put_meta(ConstraintOracles.TRACE_KEY, JSON.stringify(trace))
	RolloverConstraints.scan("rollover", {
		"played_index": played_index, "index": index,
		"played_label": played_label, "label": label,
		"expected_label": label,
		"before_date": before_date, "after_date": str(season.save.current_date()),
		"others_before": others_before,
		"others_after": _other_cycles(season, hemisphere),
		"trace": trace, "fast": true,
		"detail_switch": detail_switch,
		"replenish": RolloverReplenishScopes.context(season.save, competitions, index,
			before_date, true),
	})


static func _reload(season: LeagueSeason) -> void:
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	season.record.standings.recompute()


static func _other_cycles(season: LeagueSeason, hemisphere: String) -> Dictionary:
	var out := {}
	for cycle in SeasonHemisphere.CYCLES:
		if str(cycle) == hemisphere:
			continue
		out[str(cycle)] = "%d|%s" % [
			SeasonHemisphere.index_of(season.save, str(cycle)),
			SeasonHemisphere.label(season.save, str(cycle))]
	return out
