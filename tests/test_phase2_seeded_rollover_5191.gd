extends GdToolsTest


const SEEDS: Array = [5191]
const SEASONS := 5
const CYCLE_LEAGUES: Array = ["PL", "BSA", "ELS", "ASV", "ALM", "KL1"]

var roll := TestRolloverFixtures.new(TestScratch.dir("saves_phase2_rollover_5191"),
	TestScratch.dir("cache_phase2_rollover_5191"))


func before_all() -> void:
	UefaAccessConstraints.assert_on_breach = false
	ConmebolAccessConstraints.assert_on_breach = false
	AfcAccessConstraints.assert_on_breach = false
	RolloverConstraints.assert_on_breach = false
	LeagueSetupConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	ConstraintOracles.domain_filter = ["rollover"]


func after_all() -> void:
	roll.teardown()
	UefaAccessConstraints.assert_on_breach = true
	ConmebolAccessConstraints.assert_on_breach = true
	AfcAccessConstraints.assert_on_breach = true
	RolloverConstraints.assert_on_breach = true
	LeagueSetupConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	ConstraintOracles.domain_filter = []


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
