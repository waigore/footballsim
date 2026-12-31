extends GdToolsTest


var opened: Array = []


func before_all() -> void:
	TestFriendliesFixture.open("friendlies_fuzz")
	assert_true(TestFriendliesFixture.ready(), "the friendlies fuzz pristine was not created")


func after_all() -> void:
	TestFriendliesFixture.close(opened)


func _synthetic(seed: int, nations: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var clubs: Array = []
	for i in range(20):
		var nation := "N%d" % (i % nations)
		clubs.append({"id": "C%02d" % i, "competition_id": "L%d" % (i % nations),
			"nation": nation, "capacity": 30000 + i * 100})
	return clubs


func test_pairing_fuzz_keeps_the_tie_band_and_cross_nation_preference() -> void:
	for seed in range(1, 13):
		var nations := 1 if seed % 3 == 0 else 2
		var clubs := _synthetic(seed, nations)
		var ties := {}
		var rng := RandomNumberGenerator.new()
		rng.seed = seed * 7
		if seed % 4 == 0:
			for club in clubs:
				ties[str((club as Dictionary)["id"])] = rng.randi_range(0, 2)
		var filled := FriendlyPairing.fill_oneoffs(clubs, ties, seed, seed % 3)
		var pairs: Array = filled.get("pairs", [])
		var final: Dictionary = filled.get("ties", {})
		assert_gt(pairs.size(), 0, "seed %d paired no one-offs" % seed)
		for club in clubs:
			var cid := str((club as Dictionary)["id"])
			var count := int(final.get(cid, 0))
			assert_gte(count, Friendlies.MIN_TIES, "seed %d left %s short" % [seed, cid])
			assert_lte(count, Friendlies.MAX_TIES, "seed %d overfilled %s" % [seed, cid])
		if nations > 1 and (seed % 4) != 0:
			var by_id := {}
			for club in clubs:
				by_id[str((club as Dictionary)["id"])] = str((club as Dictionary)["nation"])
			for pair in pairs:
				var home := str((pair as Dictionary)["home"])
				var away := str((pair as Dictionary)["away"])
				assert_ne(by_id[home], by_id[away],
					"seed %d paired two same-nation clubs while cross-nation existed" % seed)


func test_mint_fuzz_keeps_every_predicate_green() -> void:
	for index in range(4):
		var seed := 5000 + index * 131
		var season := TestFriendliesFixture.fresh("fuzz_%d" % index)
		assert_not_null(season, "fuzz season %d was not restored" % index)
		opened.append(season)
		season.save.put_meta(Friendlies.META_KEY, "")
		season.save.put_meta("seed", str(seed))
		FriendliesMint._clear()
		PLRepository.shared().invalidate()
		PLDatabase.invalidate_caches()
		var minted := FriendliesMint.run(season)
		assert_true(bool(minted.get("ok", false)), "seed %d did not mint friendlies" % seed)
		PLRepository.shared().invalidate()
		PLDatabase.invalidate_caches()
		var report := FriendliesConstraints.scan("friendlies")
		assert_true(bool(report.get("ok", false)),
			"seed %d left the oracle red: %s" % [seed, JSON.stringify(report.get("breaches"))])
		_assert_guest_checks_run(seed, season)
		var first_league := str(PLDatabase.row(
			"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id IN "
			+ "(SELECT competition_id FROM save_competition WHERE active = 1);").get("d", ""))
		var first_friendly := str(PLDatabase.row(
			"SELECT MIN(f.kickoff) AS d FROM league_fixture f JOIN competition c "
			+ "ON c.id = f.competition_id WHERE c.rules LIKE '%"
			+ '"kind":"friendly"' + "%';").get("d", ""))
		assert_eq(str(season.save.current_date()), first_friendly,
			"seed %d clock did not open on the first friendly" % seed)
		assert_true(first_friendly < first_league, "seed %d window starts after matchweek one" % seed)


func _assert_guest_checks_run(seed: int, season) -> void:
	season.save.put_meta("season_alignment", JSON.stringify({
		"PL": {"mode": "opening"}, "LL": {"mode": "opening"}}))
	season.save.put_meta(FriendliesWindows.META_WINDOWS, "{}")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	assert_true(FriendliesCalendarScopes.modern_windows() is Dictionary,
		"seed %d fell back to the legacy guest checks" % seed)
	assert_gt(FriendliesGuestScopes.eligibility().size(), 0,
		"seed %d guest eligibility exited early" % seed)
	var windows := FriendliesWindows.build_windows(["PL", "LL"], SeasonStart.epoch("europe"))
	season.save.put_meta(FriendliesWindows.META_WINDOWS, JSON.stringify(windows))
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	assert_eq(FriendliesGuestScopes.eligibility().size(), 0,
		"seed %d tripped guest eligibility" % seed)
	assert_eq(FriendliesGuestScopes.quality().size(), 0,
		"seed %d tripped guest quality" % seed)


func test_the_same_seed_mints_the_same_calendar() -> void:
	var first := _mint_calendar("determinism_a", 777)
	var second := _mint_calendar("determinism_b", 777)
	assert_eq(str(first), str(second), "the same seed minted two different friendlies calendars")


func _mint_calendar(name: String, seed: int) -> Array:
	var season := TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	season.save.put_meta(Friendlies.META_KEY, "")
	season.save.put_meta("seed", str(seed))
	FriendliesMint._clear()
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var minted := FriendliesMint.run(season)
	assert_true(bool(minted.get("ok", false)), "%s did not mint" % name)
	return PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.kickoff, f.home_club_id, f.away_club_id, f.venue "
		+ "FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%" + '"kind":"friendly"' + "%' ORDER BY f.id;")
