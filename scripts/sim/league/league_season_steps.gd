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
	NewsIngest.quiet = true
	var wanted: Array = known_competitions(custom["shipped"])
	var full: Array = wanted
	if bool(ctx.get("world", false)):
		var world := LeagueWorld.resolve(custom["shipped"], ctx.get("custom_docs", []))
		if (world["full"] as Array).is_empty() \
				and (ctx.get("custom_leagues", []) as Array).is_empty():
			return {"ok": false,
				"error": "Pick at least one nation for Full Simulation."}
		full = known_ordered(world["full"])
		wanted = known_ordered(world["world"])
	if full.is_empty() and not wanted.is_empty():
		full = wanted
	ctx["full"] = full
	ctx["wanted"] = wanted
	var regions := regions_of(full)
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
	var out := LeagueSeasonFixtureSteps.build_for_context(ctx, cid, index)
	if not bool(out.get("ok", true)):
		NewsIngest.quiet = false
	return out


static func _open_save(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var boot: Dictionary = ctx.get("bootstrap_state", {})
	if boot.is_empty():
		boot = SeasonBootstrapRun.begin(str(ctx["name"]), ctx["rules_map"], int(ctx["seed"]),
			ctx["wanted"], "building", ctx["placements"], ctx["custom_competitions"],
			ctx.get("full", null))
		ctx["bootstrap_state"] = boot
		return {"ok": true, "again": true}
	if not SeasonBootstrapRun.step(boot, LeagueBusyJob.BUDGET_USEC):
		return {"ok": true, "again": true}
	ctx.erase("bootstrap_state")
	if not bool(boot.get("ok", true)):
		return _fail(ctx, str(boot.get("error", "The season could not be created.")))
	var save: LeagueSave = boot["save"]
	PLDatabase.transaction("BEGIN TRANSACTION;")
	ctx["slug"] = save.slug
	PLDatabase.defer_schedule = true
	var start := str(ctx.get("season_start", ""))
	if SeasonStart.valid(start):
		ctx["alignment"] = SeasonAlignment.align_stored(save, start,
			(ctx["rules_map"] as Dictionary).keys())
		save.reload()
	var repaired := repair_claimed_fixtures(ctx)
	if not bool(repaired.get("ok", true)):
		return _fail(ctx, str(repaired.get("error", "")))
	var built_custom := LeagueSeasonFixtureSteps.custom_fixtures(ctx, save)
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
	var out := LeagueSeasonStages.install(ctx, index)
	if not bool(out.get("ok", true)):
		return _fail(ctx, str(out.get("error", "the fixtures could not be installed")))
	return out


static func repair_claimed_fixtures(ctx: Dictionary) -> Dictionary:
	var built: Array = ctx["built"]
	for i in range(built.size()):
		var entry: Dictionary = built[i]
		var cid := str(entry["competition_id"])
		var clubs := {}
		for raw in (entry["fixtures"] as Array):
			var fx: Dictionary = raw
			clubs[str(fx["home"])] = true
			clubs[str(fx["away"])] = true
		var now: Array = TeamData.team_ids(cid)
		if now.size() == clubs.size():
			var same := true
			for raw in now:
				if not clubs.has(str(raw)):
					same = false
					break
			if same:
				continue
		var rebuilt := LeagueSeasonFixtureSteps.build_for_context(ctx, cid, i)
		if not bool(rebuilt.get("ok", true)):
			return {"ok": false, "error": str(rebuilt.get("error", ""))}
		built[i] = built[built.size() - 1]
		built.pop_back()
	return {"ok": true}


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
	return LeagueSeasonStages.xi(ctx)


static func _meta(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var save := season.save
	season.rng.seed = int(ctx["seed"])
	save.put_meta(CompetitionDetail.WORLD_MARK,
		"on" if bool(ctx.get("world", false)) else "off")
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
	var state: Dictionary = ctx.get("friendlies_state", {})
	if state.is_empty():
		state = FriendliesMint.begin_state(season)
		ctx["friendlies_state"] = state
		if not bool(state.get("ok", true)):
			ctx["friendlies_state"] = {}
			return _fail(ctx, "the pre-season friendlies could not be built")
		if not bool(state.get("pending", false)):
			ctx["friendlies_state"] = {}
			_reload(season)
			return {"ok": true}
		return {"ok": true, "again": true}
	if not bool(state.get("ok", true)):
		ctx["friendlies_state"] = {}
		return _fail(ctx, "the pre-season friendlies could not be built")
	if not FriendliesMint.step_state(state, LeagueBusyJob.BUDGET_USEC):
		return {"ok": true, "again": true}
	ctx["friendlies_state"] = {}
	_reload(season)
	return {"ok": true}


static func _squads(ctx: Dictionary) -> Dictionary:
	return LeagueSeasonStages.squads(ctx)


static func _finish(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var save := season.save
	PLDatabase.defer_schedule = false
	var phase := int(ctx.get("finish_phase", 0))
	if phase == 0:
		var sched: Dictionary = ctx.get("sched_state", {})
		if sched.is_empty():
			sched = FixtureSchedulerStep.begin(save)
			ctx["sched_state"] = sched
			return {"ok": true, "again": true}
		if not FixtureSchedulerStep.step(sched, LeagueBusyJob.BUDGET_USEC):
			return {"ok": true, "again": true}
		ctx.erase("sched_state")
		ctx["finish_fixed"] = sched["out"]
		ctx["finish_phase"] = 1
		return {"ok": true, "again": true}
	var fixed: Dictionary = ctx.get("finish_fixed", {})
	if phase == 1:
		LeagueInterest.resync()
		FixturesConstraints.scan("fixtures")
		ctx["finish_phase"] = 2
		return {"ok": true, "again": true}
	if phase == 2:
		InterestConstraints.scan("interest")
		ctx["finish_phase"] = 3
		return {"ok": true, "again": true}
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
	PLDatabase.transaction("COMMIT;")
	NewsIngest.quiet = false
	LeagueSeasonCore.active = season
	return {"ok": true, "result": season}


static func abort_create(ctx: Dictionary) -> void:
	PLDatabase.defer_schedule = false
	NewsIngest.quiet = false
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


static func known_ordered(wanted: Array) -> Array:
	var known: Array = []
	for row in PLDatabase.rows("SELECT id FROM competition ORDER BY rowid;"):
		known.append(str(row["id"]))
	var out: Array = []
	for raw in wanted:
		var cid := str(raw)
		if known.has(cid) and not out.has(cid):
			out.append(cid)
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
