extends GdToolsTest


const SEEDS: Array = [5150, 5191]
const SEASONS := 5
const FULL_FLOORS: Array = [
	{"England": "CH"},
	{"Brazil": "BSA"},
	{"South Korea": "KL1"},
	{"England": "CH", "Brazil": "BSA", "South Korea": "KL1"},
]
const CONTINENTAL_IDS: Array = ["UCL", "UEL", "UECL", "LIB", "SUD", "REC", "ACLE", "ACL2"]
const CYCLE_LEAGUES: Array = ["PL", "BSA", "ELS", "ASV", "ALM", "KL1"]
const DETAIL_REGION := {
	"UCL": "europe",
	"UEL": "europe",
	"UECL": "europe",
	"LIB": "south_america",
	"SUD": "south_america",
	"REC": "south_america",
	"ACLE": "asia_oceania",
	"ACL2": "asia_oceania",
}
const REGION_TOGGLE := {
	"europe": "uefa",
	"south_america": "conmebol",
	"asia_oceania": "afc",
}

var world := FastDetailFixture.new()
var roll := TestRolloverFixtures.new(TestScratch.dir("saves_phase2_fuzz_2886"),
	TestScratch.dir("cache_phase2_fuzz_2886"))


func before_all() -> void:
	UefaAccessConstraints.assert_on_breach = false
	ConmebolAccessConstraints.assert_on_breach = false
	AfcAccessConstraints.assert_on_breach = false
	RolloverConstraints.assert_on_breach = false
	LeagueSetupConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false


func after_all() -> void:
	world.teardown()
	roll.teardown()
	UefaAccessConstraints.assert_on_breach = true
	ConmebolAccessConstraints.assert_on_breach = true
	AfcAccessConstraints.assert_on_breach = true
	RolloverConstraints.assert_on_breach = true
	LeagueSetupConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true


func test_seeded_world_saves_hold_the_phase_two_invariants_by_season() -> void:
	world.setup_world()
	assert_true(world.ok, "the Phase 2 fuzz world fixture could not open")
	for seed in SEEDS:
		var season = world.true_world("phase2_fuzz_world_%d" % int(seed))
		assert_not_null(season, "world fuzz save %d could not be restored" % int(seed))
		var save = season.save
		var rng := RandomNumberGenerator.new()
		rng.seed = int(seed)
		var floors: Dictionary = (FULL_FLOORS[rng.randi_range(0, FULL_FLOORS.size() - 1)]
			as Dictionary).duplicate()
		var full: Array = LeagueFloors.floor_set(floors)
		_flip_details(save, full)
		var cups_on := rng.randf() < 0.75
		var countries := _cup_countries()
		var off: Array = []
		if rng.randf() < 0.5 and not countries.is_empty():
			off.append(str(countries[rng.randi_range(0, countries.size() - 1)]))
		save.put_meta("cups", "on" if cups_on else "off")
		save.put_meta("cups_off", ",".join(PackedStringArray(off)))
		var toggles := {
			"uefa": _region_full(save, "europe") and rng.randf() < 0.75,
			"conmebol": _region_full(save, "south_america") and rng.randf() < 0.75,
			"afc": _region_full(save, "asia_oceania") and rng.randf() < 0.75,
		}
		for key in toggles.keys():
			save.put_meta(str(key), "on" if bool(toggles[key]) else "off")
		save.reload()
		assert_true(save.is_world(), "fuzz save %d lost its world mark" % int(seed))
		var activation: Dictionary = world.activation_ids(save)
		var active_cups: Array = activation.get("league_cups", [])
		for raw in PLRepository.shared().cups():
			var cup_id := str((raw as Dictionary).get("id", ""))
			assert_true(active_cups.has(cup_id),
				"world save %d lost shipped cup %s" % [int(seed), cup_id])
		for raw_id in CONTINENTAL_IDS:
			var cont := str(raw_id)
			assert_true((activation.get("uefa", []) as Array).has(cont)
				or (activation.get("conmebol", []) as Array).has(cont)
				or (activation.get("afc", []) as Array).has(cont),
				"world save %d lost continental competition %s" % [int(seed), cont])
		_assert_detail_rules(save, full, cups_on, off, toggles, int(seed))
		var ctx: Dictionary = world.setup_ctx(save, floors)
		var ordered: Array = []
		for raw in save.actives:
			if full.has(str(raw)):
				ordered.append(str(raw))
		for raw in save.actives:
			if not full.has(str(raw)):
				ordered.append(str(raw))
		ctx["competitions"] = ordered
		var setup_report := LeagueSetupConstraints.scan("league_setup", ctx)
		assert_true(bool(setup_report.get("ok", false)),
			"world save %d broke the league setup constraints: %s"
			% [int(seed), JSON.stringify(setup_report.get("breaches", []))])
		_assert_uefa_modes(save, int(seed))
		_assert_world_qualification(season, save, int(seed))


func test_seeded_five_season_rollovers_hold_across_six_calendar_cycles() -> void:
	roll.setup(false)
	assert_true(roll.tracked.is_empty(), "the Phase 2 fuzz rollover fixture carried a season")
	for seed in SEEDS:
		var season = roll.track(TestRolloverFixtures.create(
			"phase2_fuzz_cycles_%d" % int(seed), "generated", "fixture_days", int(seed),
			CYCLE_LEAGUES, false, [], true, false, ""))
		assert_not_null(season, "fuzz rollover save %d could not be created" % int(seed))
		var save = season.save
		for raw in CYCLE_LEAGUES:
			var league_id := str(raw)
			if league_id == "PL":
				continue
			PLDatabase.execute(
				"UPDATE save_competition SET detail = ? WHERE competition_id = ?;",
				["fast", league_id])
			PLDatabase.execute(
				"DELETE FROM player_registration WHERE competition_id = ?;",
				[league_id])
		save.reload()
		var cycle_starts := {}
		for cycle in SeasonHemisphere.cycles(season):
			cycle_starts[str(cycle)] = SeasonHemisphereRollover.index_of(save, str(cycle))
		for index in range(SEASONS):
			for cycle in SeasonHemisphere.cycles(season):
				var cycle_id := str(cycle)
				TestSeasonMint.mark_finished(season)
				ConstraintOracles.clear()
				var res: Dictionary
				if SeasonCycleState.fast_only(season, cycle_id):
					res = SeasonFastRollover.run(season, cycle_id)
				else:
					res = TestRolloverFixtures.apply_cached(season)
				assert_true(bool(res.get("ok", false)),
					"seed %d season %d cycle %s did not roll: %s"
					% [int(seed), index, cycle_id, JSON.stringify(res)])
				assert_eq(SeasonHemisphereRollover.index_of(save, cycle_id),
					int(cycle_starts[cycle_id]) + index + 1,
					"seed %d season %d cycle %s did not advance"
					% [int(seed), index, cycle_id])
				var comps: Array = SeasonCycleState.competitions(season, cycle_id)
				_assert_detail_holds(season, cycle_id, int(seed), index)
				if SeasonCycleState.fast_only(season, cycle_id):
					var probe: Dictionary = RolloverReplenishScopes.context(save, comps, 0, "", true)
					for raw_club in (probe.get("clubs", []) as Array):
						var club: Dictionary = raw_club
						if int(club.get("stub", 0)) != 0:
							continue
						assert_true(int(club.get("senior", 0)) >= FastSquadMint.MIN_SENIOR,
							"seed %d season %d cycle %s left %s short of seniors"
							% [int(seed), index, cycle_id, str(club.get("id", ""))])
						assert_true(int(club.get("gk", 0)) >= FastSquadMint.MIN_GK,
							"seed %d season %d cycle %s left %s short of keepers"
							% [int(seed), index, cycle_id, str(club.get("id", ""))])
				var oracles: Array = ConstraintOracles.breaches_for("rollover")
				assert_true(oracles.is_empty(),
					"seed %d season %d cycle %s raised rollover oracles: %s"
					% [int(seed), index, cycle_id, JSON.stringify(oracles)])
			for raw in CYCLE_LEAGUES:
				var league_id := str(raw)
				assert_false(SeasonArchive.table(index, league_id).is_empty(),
					"seed %d archived no %s table for season %d"
					% [int(seed), league_id, index])
		for cycle in SeasonHemisphere.cycles(season):
			var cycle_id := str(cycle)
			assert_eq(SeasonHemisphereRollover.index_of(save, cycle_id),
				int(cycle_starts[cycle_id]) + SEASONS,
				"seed %d cycle %s did not span %d seasons"
				% [int(seed), cycle_id, SEASONS])


func _flip_details(save, full: Array) -> void:
	for raw in save.actives:
		var cid := str(raw)
		PLDatabase.execute(
			"UPDATE save_competition SET detail = ? WHERE competition_id = ?;",
			["full" if full.has(cid) else "fast", cid])
	save.reload()


func _cup_countries() -> Array:
	var out: Array = []
	for raw in PLRepository.shared().cups():
		var country := str((raw as Dictionary).get("country", ""))
		if country != "" and not out.has(country):
			out.append(country)
	return out


func _has_full(save, country: String) -> bool:
	var full: Array = []
	for raw in save.actives:
		var cid := str(raw)
		if CompetitionDetail.detail_of(save, cid) == CompetitionDetail.DETAIL_FULL:
			full.append(cid)
	for raw in LeagueTiers.chain(country):
		if full.has(str(raw)):
			return true
	return false


func _region_full(save, region_id: String) -> bool:
	for raw in LeagueRegions.countries_in(region_id):
		if _has_full(save, str(raw)):
			return true
	return false


func _assert_detail_rules(save, full: Array, cups_on: bool, off: Array,
		toggles: Dictionary, seed: int) -> void:
	var active_full := {}
	for raw in save.actives:
		var cid := str(raw)
		var detail := CompetitionDetail.detail_of(save, cid)
		assert_true(detail == CompetitionDetail.DETAIL_FULL
			or detail == CompetitionDetail.DETAIL_FAST,
			"seed %d league %s carries detail %s" % [seed, cid, detail])
		if detail == CompetitionDetail.DETAIL_FULL:
			active_full[cid] = true
		assert_eq(detail == CompetitionDetail.DETAIL_FULL, full.has(cid),
			"seed %d league %s left its declared detail" % [seed, cid])
	for raw in PLRepository.shared().cups():
		var row: Dictionary = raw
		var cup_id := str(row.get("id", ""))
		var country := str(row.get("country", ""))
		var want := CompetitionDetail.DETAIL_FAST
		if cups_on and not off.has(country) and _has_full(save, country):
			want = CompetitionDetail.DETAIL_FULL
		assert_eq(CompetitionDetail.detail_of(save, cup_id), want,
			"seed %d cup %s derived the wrong detail" % [seed, cup_id])
	for raw_id in CONTINENTAL_IDS:
		var cont := str(raw_id)
		var region := str(DETAIL_REGION[cont])
		var toggle := bool(toggles.get(str(REGION_TOGGLE[region]), false))
		var want := CompetitionDetail.DETAIL_FAST
		if toggle and _region_full(save, region):
			want = CompetitionDetail.DETAIL_FULL
		assert_eq(CompetitionDetail.detail_of(save, cont), want,
			"seed %d continental %s derived the wrong detail" % [seed, cont])


func _assert_uefa_modes(save, seed: int) -> void:
	LeagueUefaAccess.bootstrap(save, 1)
	assert_false(LeagueUefaAccess.binding(save, 1).is_empty(),
		"world save %d carries no UEFA binding" % seed)
	save.put_meta("uefa", "on")
	_flip_details(save, LeagueFloors.floor_set({"England": "CH"}))
	assert_eq(CompetitionDetail.detail_of(save, "UCL"), CompetitionDetail.DETAIL_FULL,
		"seed %d Full UEFA mode lost its detail" % seed)
	var full_ctx: Dictionary = UefaAccessConstraints.context(save, 0)
	assert_false(full_ctx.is_empty(), "seed %d Full UEFA access context is empty" % seed)
	var full_scan := UefaAccessConstraints.scan("access", full_ctx)
	assert_true(bool(full_scan.get("ok", false)),
		"seed %d Full UEFA access broke: %s"
		% [seed, JSON.stringify(full_scan.get("breaches", []))])
	save.put_meta("uefa", "on")
	_flip_details(save, LeagueFloors.floor_set({"Brazil": "BSA"}))
	assert_eq(CompetitionDetail.detail_of(save, "UCL"), CompetitionDetail.DETAIL_FAST,
		"seed %d Fast UEFA mode lost its detail" % seed)
	var fast_ctx: Dictionary = UefaAccessConstraints.context(save, 0)
	assert_false(fast_ctx.is_empty(), "seed %d Fast UEFA access context is empty" % seed)
	var fast_scan := UefaAccessConstraints.scan("access", fast_ctx)
	assert_true(bool(fast_scan.get("ok", false)),
		"seed %d Fast UEFA access broke: %s"
		% [seed, JSON.stringify(fast_scan.get("breaches", []))])


func _assert_world_qualification(season, save, seed: int) -> void:
	var all_leagues: Array = []
	for raw in LeagueEuropePicks.ASSOCIATION_LEAGUE.values():
		all_leagues.append(str(raw))
	for raw_iso in LeagueConmebolEntries.PLAYABLE:
		var league := str(LeagueConmebolEntries.top_flight_for(save, str(raw_iso)))
		if league != "" and not all_leagues.has(league):
			all_leagues.append(league)
	for raw_iso in LeagueAfcEntries.NATIONS.keys():
		var league := str((LeagueAfcEntries.NATIONS[str(raw_iso)] as Dictionary).get("league", ""))
		if league != "" and not all_leagues.has(league):
			all_leagues.append(league)
	for played_index in range(SEASONS):
		assert_gt(SeasonArchive.archive_cycle(season, all_leagues, played_index), 0,
			"seed %d archived no table for season %d" % [seed, played_index])
		var uefa: Dictionary = LeagueEuropeEntries.regenerate(season, played_index, {})
		assert_true(bool(uefa.get("ok", false)),
			"seed %d UEFA entries blocked at season %d" % [seed, played_index])
		var uefa_ctx: Dictionary = UefaAccessWorldScopes.context(save)
		var uefa_scan := UefaAccessConstraints.scan("world_qualification", uefa_ctx)
		assert_true(bool(uefa_scan.get("ok", false)),
			"seed %d season %d broke UEFA world qualification: %s"
			% [seed, played_index, JSON.stringify(uefa_scan.get("breaches", []))])
		assert_true((uefa_ctx.get("carried", []) as Array).is_empty(),
			"seed %d season %d carried UEFA associations: %s"
			% [seed, played_index, JSON.stringify(uefa_ctx.get("carried", []))])
		var entries: Dictionary = uefa_ctx.get("entries", {})
		for raw_key in entries.keys():
			var row: Dictionary = entries[raw_key]
			if not LeagueEuropePicks.ASSOCIATION_LEAGUE.has(str(row.get("association", ""))):
				continue
			var source := str(row.get("source", ""))
			assert_false(source.begins_with("CARRIED OVER") or source.begins_with("STUB SLOT"),
				"seed %d season %d gave a shipped UEFA association the %s source"
				% [seed, played_index, source])
		LeagueConmebolEntries.regenerate(season, played_index, {})
		var carried: Dictionary = LeagueConmebolEntries.carried(save, played_index)
		var conmebol_ctx := {"enabled": true, "world": true, "carried": carried}
		var conmebol_scan := ConmebolAccessConstraints.scan("access", conmebol_ctx)
		assert_true(bool(conmebol_scan.get("ok", false)),
			"seed %d season %d broke CONMEBOL world qualification: %s"
			% [seed, played_index, JSON.stringify(conmebol_scan.get("breaches", []))])
		for raw_iso in LeagueConmebolEntries.PLAYABLE:
			assert_eq(int(carried.get(str(raw_iso), 0)), 0,
				"seed %d season %d carried %s stubs" % [seed, played_index, str(raw_iso)])
		LeagueAfcEntries.regenerate(season)
		var afc_scan := AfcAccessConstraints.scan("regeneration", {"world": true})
		assert_true(bool(afc_scan.get("ok", false)),
			"seed %d season %d broke AFC world qualification: %s"
			% [seed, played_index, JSON.stringify(afc_scan.get("breaches", []))])


func _assert_detail_holds(season, cycle_id: String, seed: int, index: int) -> void:
	var save = season.save
	for raw in SeasonCycleState.competitions(season, cycle_id):
		var cid := str(raw)
		var detail := CompetitionDetail.detail_of(save, cid)
		assert_true(detail == CompetitionDetail.DETAIL_FULL
			or detail == CompetitionDetail.DETAIL_FAST,
			"seed %d season %d league %s carries detail %s" % [seed, index, cid, detail])
	assert_eq(CompetitionDetail.detail_of(save, "PL"), CompetitionDetail.DETAIL_FULL,
		"seed %d season %d dropped the Full league" % [seed, index])
