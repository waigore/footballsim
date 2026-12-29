class_name LeagueSeasonSteps
extends RefCounted


static func begin(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var calendar_mode := str(ctx["calendar_mode"])
	ctx["saved_mode"] = calendar_mode if LeagueRules.CALENDAR_MODES.has(calendar_mode) else "generated"
	var seed := int(ctx["seed"])
	if seed == 0:
		seed = int(Time.get_unix_time_from_system()) % 1000000
	ctx["seed"] = seed
	ctx["align"] = {}


	if LeagueSeasonCore.active != null:
		LeagueSeasonCore.active.close()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var custom := LeagueSeasonCustom.prepare(ctx)
	if not bool(custom.get("ok", false)):
		return {"ok": false, "error": str(custom.get("error", ""))}
	var wanted: Array = known_competitions(custom["shipped"])
	ctx["wanted"] = wanted
	var regions := regions_of(wanted)
	ctx["uefa"] = bool(ctx["uefa"]) and regions.has("europe")
	ctx["conmebol"] = bool(ctx["conmebol"]) and regions.has("south_america")
	ctx["afc"] = bool(ctx["afc"]) and regions.has("asia_oceania")
	for i in range(wanted.size()):
		var index := i
		var cid := str(wanted[i])
		job.push(func() -> Dictionary: return _build(ctx, cid, index))
	job.push(func() -> Dictionary: return SeasonMidseasonSeedScores.collect(ctx))
	job.push(func() -> Dictionary: return _open_save(ctx, job))
	return {"ok": true}


static func _build(ctx: Dictionary, cid: String, index: int) -> Dictionary:
	var comp_rules := LeagueSeasonCustom.rules_for(ctx, cid, str(ctx["saved_mode"]))
	var info := {"mode": "opening", "years": 0}
	var start := str(ctx.get("season_start", ""))
	if SeasonStart.valid(start):
		info = SeasonStart.apply_epoch(comp_rules, cid, start)
	(ctx["align"] as Dictionary)[cid] = info
	var fixtures := build_fixtures(str(ctx["saved_mode"]), comp_rules,
		int(ctx["seed"]) + index * 97, cid, int(info.get("years", 0)))
	if fixtures.is_empty():
		return {"ok": false, "error": "the fixtures could not be built for %s" % cid}
	comp_rules["season_start"] = str(fixtures[0]["kickoff"])
	comp_rules["season_end"] = str(fixtures[fixtures.size() - 1]["kickoff"])
	var first := str(ctx["first"])
	if first == "" or str(fixtures[0]["kickoff"]) < first:
		first = str(fixtures[0]["kickoff"])
	ctx["first"] = first
	(ctx["built"] as Array).append({"competition_id": cid, "fixtures": fixtures})
	(ctx["rules_map"] as Dictionary)[cid] = comp_rules
	return {"ok": true}


static func build_fixtures(mode: String, rules: Dictionary, seed: int,
		competition_id: String, align_years: int = 0) -> Array:
	if CustomCompetitionSchema.custom_id(competition_id) != "":
		return CustomCompetitionFixtures.custom_fixtures(mode, rules, seed, competition_id)
	if ScottishSchedule.handles(competition_id):
		return ScottishSchedule.build(mode, rules, seed, competition_id, align_years)
	if KoreaSchedule.handles(competition_id):
		return KoreaSchedule.build(mode, rules, seed, competition_id, align_years)
	if SwissSchedule.handles(competition_id):
		return SwissSchedule.build(mode, rules, seed, competition_id, align_years)
	if RulesSplit.handles(competition_id, rules):
		return RulesSplit.pre_split(mode, rules, seed, competition_id, align_years)
	if ArgentinaSchedule.is_zoned(competition_id, rules) and mode != "real":
		return ArgentinaSchedule.build(competition_id, rules, seed)
	if LeagueGroups.grouped(rules) and mode != "real":
		return LeagueGroups.build(competition_id, rules, seed)["fixtures"]
	return FixtureCalendar.build(mode, rules, seed, competition_id, align_years)


static func _open_save(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var save := SeasonBootstrap.create(str(ctx["name"]), ctx["rules_map"], int(ctx["seed"]),
		ctx["wanted"], "building", ctx["placements"], ctx["custom_competitions"])
	if save == null:
		return _fail(ctx, LeagueSave.last_error if LeagueSave.last_error != "" \
			else "The season could not be created.")
	ctx["slug"] = save.slug
	PLDatabase.defer_schedule = true
	var start := str(ctx.get("season_start", ""))
	if SeasonStart.valid(start):
		ctx["alignment"] = SeasonAlignment.align_stored(save, start,
			(ctx["rules_map"] as Dictionary).keys())
		save.reload()
	var built_custom := LeagueSeasonCustom.fixtures(ctx, save)
	if not bool(built_custom.get("ok", true)):
		return _fail(ctx, str(built_custom.get("error", "the custom fixtures could not be built")))
	var season := LeagueSeason.new()
	season.save = save
	season.record = LeagueRecord.new(save)
	season.record.fixtures.clear()
	ctx["season"] = season
	for i in range((ctx["built"] as Array).size()):
		var index := i
		job.push(func() -> Dictionary: return _install(ctx, index))
	job.push(func() -> Dictionary: return _clock(ctx))
	job.push(func() -> Dictionary: return _xi(ctx))
	job.push(func() -> Dictionary: return _meta(ctx))
	for kind in ["cups", "uefa", "conmebol", "afc"]:
		var step_kind := str(kind)
		job.push(func() -> Dictionary: return _restart_state(ctx, step_kind))
	job.push(func() -> Dictionary: return SeasonMidseasonCatchupStep.run(ctx, job))
	job.push(func() -> Dictionary: return _friendlies(ctx))
	job.push(func() -> Dictionary: return _squads(ctx))
	job.push(func() -> Dictionary: return _finish(ctx))
	return {"ok": true}


static func _install(ctx: Dictionary, index: int) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var entry: Dictionary = (ctx["built"] as Array)[index]
	var competition_id := str(entry["competition_id"])
	if not season.record.fixtures.install(entry["fixtures"], competition_id, false):
		return _fail(ctx, "the fixtures could not be installed")
	var rules: Dictionary = (ctx["rules_map"] as Dictionary).get(competition_id, {})
	if LeagueGroups.grouped(rules):
		if LeagueGroups.regional(competition_id):
			LeagueGroups.write_regional(competition_id, rules)
		else:
			var groups: Array
			if CustomCompetitionSchema.custom_id(competition_id) != "":
				groups = CustomCompetitionFixtures.group_split(competition_id, rules)
			else:
				groups = LeagueGroups.build(competition_id, rules,
					int(ctx["seed"]) + index * 97)["groups"]
			LeagueGroups.write_groups(competition_id, groups)
	return {"ok": true}


static func _write_groups(competition_id: String, groups: Array) -> void:
	LeagueGroups.write_groups(competition_id, groups)


static func _reload(season: LeagueSeason) -> void:
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules


static func _clock(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var save := season.save
	var first := str(ctx["first"])
	_reload(season)
	save.set_date(first)
	save.set_matchday(season.matchday_of(first))
	return {"ok": true}


static func _xi(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	LineupSelection.apply_all()
	_reload(season)
	return {"ok": true}


static func _meta(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var save := season.save
	season.rng.seed = int(ctx["seed"])
	save.put_meta("cups", "on" if bool(ctx["cups"]) else "off")
	save.put_meta("cups_off", ",".join(PackedStringArray(_off_countries(ctx["countries"]))))
	save.put_meta("uefa", "on" if bool(ctx["uefa"]) else "off")
	save.put_meta("conmebol", "on" if bool(ctx.get("conmebol", false)) else "off")
	save.put_meta("afc", "on" if bool(ctx.get("afc", false)) else "off")
	var start := str(ctx.get("season_start", ""))
	var epoch_start := SeasonStart.normalize_start(start)
	save.put_meta("season_start_epoch", epoch_start)
	save.put_meta("opening_date", SeasonStart.epoch(epoch_start))
	save.put_meta("season_alignment", JSON.stringify(ctx.get("alignment", {})))
	if SeasonHemisphere.cycles(season) == [SeasonHemisphere.KOREA]:
		save.set_season(0, SeasonHemisphere.year_label(save, SeasonHemisphere.KOREA))
	return {"ok": true}


static func _restart_state(ctx: Dictionary, kind: String) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	if kind == "cups":
		LeagueCupState.start(season)
	elif kind == "conmebol":
		LeagueConmebolState.start(season)
	elif kind == "afc":
		LeagueAfcState.start(season)
	else:
		LeagueUefaState.start(season)
	_reload(season)
	return {"ok": true}


static func _friendlies(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var minted := FriendliesMint.run(season)
	if not bool(minted.get("ok", false)):
		return _fail(ctx, "the pre-season friendlies could not be built")
	_reload(season)
	return {"ok": true}


static func _squads(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	SquadListBootstrap.bootstrap(season.save)
	MarketLists.submit_all(str(ctx["first"]))
	return {"ok": true}


static func _finish(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var save := season.save
	PLDatabase.defer_schedule = false
	var fixed := FixtureScheduler.apply(save)
	LeagueInterest.resync()
	FixturesConstraints.scan("fixtures")
	InterestConstraints.scan("interest")
	if not (fixed.get("conflicts", []) as Array).is_empty():
		ctx["schedule_conflict"] = fixed.get("conflicts", [])
	var align: Variant = ctx.get("alignment", {})
	if SeasonStart.valid(str(ctx.get("season_start", ""))) and align is Dictionary and not (align as Dictionary).is_empty():
		var epoch := SeasonStart.epoch(str(ctx["season_start"]))
		var earliest := PLDatabase.row(
			"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
		var when := epoch
		if earliest.get("d", null) != null and str(earliest["d"]) > epoch:
			when = str(earliest["d"])
		save.set_date(when)
		save.set_matchday(season.matchday_of(when))
	elif bool(ctx["uefa"]) or bool(ctx.get("afc", false)):
		var earliest := PLDatabase.row(
			"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
		if earliest.get("d", null) != null and str(earliest["d"]) < save.current_date():
			save.set_date(str(earliest["d"]))
			save.set_matchday(season.matchday_of(str(earliest["d"])))
	save.set_status("in_progress")
	LeagueSeasonCore.active = season
	return {"ok": true, "result": season}


static func abort_create(ctx: Dictionary) -> void:
	PLDatabase.defer_schedule = false
	LeagueSave.close()
	if str(ctx.get("slug", "")) != "":
		LeagueSaveCatalog.remove(str(ctx["slug"]))


static func _fail(ctx: Dictionary, message: String) -> Dictionary:
	abort_create(ctx)
	return {"ok": false, "error": message}


static func _off_countries(cup_countries: Array) -> Array:
	var off: Array = []
	if cup_countries.is_empty():
		return off
	for country in LeagueCup.countries():
		if not cup_countries.has(country):
			off.append(str(country))
	return off


static func regions_of(competitions: Array) -> Dictionary:
	var out := {}
	for entry in competitions:
		var region := LeagueRegions.region_id(LeagueTiers.country_of(str(entry)))
		if region != "":
			out[region] = true
	return out


static func known_competitions(wanted: Array) -> Array:
	var known: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition ORDER BY rowid;"):
		known.append(str(row["id"]))
	var closed := LeagueTiers.close_up(wanted)
	var out: Array = []
	for cid in LeagueSeasonCore.COMPETITION_ORDER:
		if closed.has(cid) and known.has(cid):
			out.append(cid)
	for cid in closed:
		if known.has(str(cid)) and not out.has(str(cid)):
			out.append(str(cid))
	if out.is_empty() and not known.is_empty():
		out.append(str(known[0]))
	return out
