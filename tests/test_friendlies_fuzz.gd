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


func _friendly_rows() -> Array:
	return PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.kickoff, f.home_club_id, f.away_club_id, f.venue "
		+ "FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' ORDER BY f.id;")


func _modern_season(name: String, seed: int, alignment: Dictionary, fast: Array,
		inactive: Array):
	var season = TestFriendliesFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	for raw in fast:
		PLDatabase.execute(
			"UPDATE save_competition SET detail = 'fast' WHERE competition_id = ?;",
			[str(raw)])
	for raw in inactive:
		PLDatabase.execute(
			"UPDATE save_competition SET active = 0 WHERE competition_id = ?;", [str(raw)])
	PLDatabase.invalidate_caches()
	season.save.reload()
	season.save.put_meta("season_alignment", JSON.stringify(alignment))
	season.save.put_meta(Friendlies.META_KEY, "")
	season.save.put_meta("seed", str(seed))
	FriendliesWindows.clear_friendlies("")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var minted := FriendliesMint.run(season)
	assert_true(bool(minted.get("ok", false)),
		"%s did not mint friendlies: %s" % [name, str(minted)])
	var first := str(PLDatabase.row(
		"SELECT MIN(f.kickoff) AS d FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';")
		.get("d", ""))
	assert_true(first != "", "%s minted no friendly fixtures" % name)
	season.save.set_date(first)
	season.save.set_matchday(season.matchday_of(first))
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	return season


func _assert_modern_oneoff_scopes(label: String) -> void:
	assert_true(FriendliesCalendarScopes.modern_windows() is Dictionary,
		"%s stayed in legacy friendlies mode" % label)
	var oneoffs := 0
	for row in PLDatabase.rows(
			"SELECT f.id FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
			+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' "
			+ "AND c.rules LIKE '%\"format\":\"oneoff\"%';"):
		oneoffs += 1
	assert_gt(oneoffs, 0, "%s minted no one-off friendlies" % label)
	var pairing := FriendliesOneoffScopes.pairing()
	assert_eq(pairing.size(), 0,
		"%s one-off pairing is red: %s" % [label, JSON.stringify(pairing)])
	var balance := FriendliesOneoffScopes.balance()
	assert_eq(balance.size(), 0,
		"%s one-off balance is red: %s" % [label, JSON.stringify(balance)])
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"%s left the oracle red: %s" % [label, JSON.stringify(report.get("breaches"))])


func test_modern_fuzz_keeps_oneoff_mix_and_balance_green() -> void:
	for index in range(3):
		var seed := 6100 + index * 131
		_modern_season("modern_fuzz_%d" % index, seed,
			{"PL": {"mode": "opening"}, "LL": {"mode": "opening"}}, [], [])
		_assert_modern_oneoff_scopes("modern fuzz %d" % seed)


func test_fast_detail_fuzz_keeps_oneoff_mix_balance_and_guest_cap() -> void:
	_modern_season("fast_fuzz", 6401,
		{"PL": {"mode": "opening"}, "LL": {"mode": "opening"}}, ["LL"], [])
	_assert_modern_oneoff_scopes("fast-detail fuzz")
	assert_false(FriendliesScopeQueries.active_leagues().has("LL"),
		"a Fast-detail league stayed in Full demand")
	var windows: Variant = FriendliesCalendarScopes.modern_windows()
	assert_true(windows is Dictionary and (windows as Dictionary).has("LL"),
		"the Fast-detail league lost its opening window")
	var ff_clubs := {}
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'LL' AND stub = 0;"):
		ff_clubs[str(row["id"])] = true
	var counts := {}
	var fast_oneoffs := 0
	for raw in _friendly_rows():
		var fx: Dictionary = raw
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		counts[home] = int(counts.get(home, 0)) + 1
		counts[away] = int(counts.get(away, 0)) + 1
		if Friendlies.format(str(fx["competition_id"])) == Friendlies.FORMAT_ONEOFF \
				and (ff_clubs.has(home) or ff_clubs.has(away)):
			fast_oneoffs += 1
	assert_gt(fast_oneoffs, 0, "no one-off paired a Fast-detail supply guest")
	for raw in counts.keys():
		var club := str(raw)
		if not ff_clubs.has(club):
			continue
		assert_lte(int(counts[raw]), Friendlies.GUEST_MAX_TIES,
			"the Fast guest %s exceeded the guest cap" % club)


func test_single_nation_premier_league_keeps_mix_balance_and_supply_guests() -> void:
	_modern_season("single_pl_fuzz", 6501, {"PL": {"mode": "opening"}}, [], ["LL"])
	_assert_modern_oneoff_scopes("single-nation PL")
	assert_eq(FriendliesScopeQueries.active_leagues(), ["PL"],
		"the single-nation save kept another Full-detail league")
	var pl_clubs := {}
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0;"):
		pl_clubs[str(row["id"])] = true
	var nations := {}
	for row in PLDatabase.rows("SELECT id, competition_id, country FROM club;"):
		var league := str(row["competition_id"])
		var nation := FriendliesPool.nation_of_league(league)
		if nation == "":
			nation = str(row.get("country", ""))
		nations[str(row["id"])] = nation
	var counts := {}
	var homes := {}
	var aways := {}
	var oneoffs := 0
	var cross := 0
	for raw in _friendly_rows():
		var fx: Dictionary = raw
		var cid := str(fx["competition_id"])
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		counts[home] = int(counts.get(home, 0)) + 1
		counts[away] = int(counts.get(away, 0)) + 1
		if Friendlies.format(cid) != Friendlies.FORMAT_ONEOFF:
			continue
		oneoffs += 1
		var home_pl: bool = pl_clubs.has(home)
		var away_pl: bool = pl_clubs.has(away)
		assert_true(home_pl or away_pl,
			"single-nation one-off %s has no Full-detail club" % str(fx["id"]))
		if home_pl:
			homes[home] = int(homes.get(home, 0)) + 1
		if away_pl:
			aways[away] = int(aways.get(away, 0)) + 1
		if str(nations.get(home, "")) != str(nations.get(away, "")):
			cross += 1
	assert_gt(oneoffs, 0, "the single-nation save minted no one-off friendlies")
	assert_gt(cross, 0, "the single-nation save paired no foreign supply opponents")
	for raw in pl_clubs.keys():
		var club := str(raw)
		var n := int(counts.get(club, 0))
		assert_true(n >= Friendlies.MIN_TIES and n <= Friendlies.MAX_TIES,
			"the single-nation Full club %s played %d ties" % [club, n])
		assert_lte(absi(int(homes.get(club, 0)) - int(aways.get(club, 0))), 1,
			"the single-nation Full club %s has skewed one-off sides" % club)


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
