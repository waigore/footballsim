extends GdToolsTest


var save_dir := ""
var cache_dir := ""
var opened: Array = []


func before_all() -> void:
	save_dir = TestScratch.new_dir("saves_friendlies_fuzz")
	cache_dir = TestScratch.new_dir("cache_friendlies_fuzz")
	FriendliesWindowFixture.bind(save_dir, cache_dir)
	FriendliesWindowFixture.reset_database()
	var job = FriendliesWindowFixture.begin_epoch("_fuzz_pristine", "generated",
		["PL", "LL", "BL"], false, [], false, false, false, "europe", 1471)
	while not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	assert_false(job.failed, "the friendlies fuzz pristine was not created: %s" % job.error)
	var built = job.result
	assert_not_null(built, "the friendlies fuzz pristine is missing")
	TestSeasonMint.snapshot(built, save_dir)
	built.close()


func after_all() -> void:
	for season in opened:
		if season != null:
			season.close()
	opened.clear()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	FriendliesWindowFixture.unbind()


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


func test_mint_fuzz_keeps_every_predicate_green_with_fast_leagues() -> void:
	for index in range(4):
		var seed := 5000 + index * 131
		var season := _fresh("fuzz_%d" % index, seed, true)
		var report := FriendliesConstraints.scan("friendlies")
		assert_true(bool(report.get("ok", false)),
			"seed %d left the oracle red: %s" % [seed, JSON.stringify(report.get("breaches"))])
		assert_true(FriendliesCalendarScopes.modern_windows() is Dictionary,
			"seed %d did not run the modern guest checks" % seed)
		assert_eq(FriendliesGuestScopes.eligibility().size(), 0,
			"seed %d tripped guest eligibility" % seed)
		assert_eq(FriendliesGuestScopes.quality().size(), 0,
			"seed %d tripped guest quality" % seed)
		var full := {}
		for raw in season.save.full_actives():
			full[str(raw)] = true
		assert_false(full.has("LL"), "seed %d treated a fast league as full demand" % seed)
		var fast := _fast_league_set()
		var leagues := _club_leagues()
		var counts := _friendly_counts()
		var fast_guests := 0
		for raw in counts.keys():
			var club := str(raw)
			var league := str(leagues.get(club, ""))
			if not full.has(league):
				assert_lte(int(counts[raw]), Friendlies.GUEST_MAX_TIES,
					"seed %d supply guest %s exceeded the four-tie cap" % [seed, club])
			if fast.has(league):
				fast_guests += 1
		assert_gt(fast_guests, 0, "seed %d invited no fast-league cup guest" % seed)
		_assert_no_fast_clash(seed, season, leagues, fast)


func _assert_no_fast_clash(seed: int, season, leagues: Dictionary, fast: Dictionary) -> void:
	var windows := FriendliesWindowFixture.windows(season)
	for row in PLDatabase.rows(
			"SELECT f.kickoff, f.home_club_id, f.away_club_id FROM league_fixture f "
			+ "JOIN competition c ON c.id = f.competition_id "
			+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%';"):
		var date := str(row["kickoff"])
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row[key])
			var league := str(leagues.get(club, ""))
			if not fast.has(league):
				continue
			var win: Dictionary = windows.get(league, {})
			assert_false(win.is_empty(), "seed %d fast guest %s has no window" % [seed, club])
			assert_true(date >= str(win.get("start", "")) and date <= str(win.get("end", "")),
				"seed %d fast guest %s played %s outside its window" % [seed, club, date])
			var clash := PLDatabase.row(
				"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
				+ "AND kickoff = ? AND (home_club_id = ? OR away_club_id = ?);",
				[league, date, club, club])
			assert_eq(int(clash.get("n", 0)), 0,
				"seed %d fast guest %s clashed with a %s fixture on %s"
				% [seed, club, league, date])
			var mw1 := str(win.get("mw1", ""))
			assert_true(mw1 == "" or date < mw1,
				"seed %d fast guest %s played on or after matchweek one %s"
				% [seed, club, mw1])


func test_the_same_seed_mints_the_same_calendar() -> void:
	var first: Dictionary = _mint_calendar("determinism_a", 777)
	var second: Dictionary = _mint_calendar("determinism_b", 777)
	assert_eq(str(first), str(second), "the same seed minted two different friendlies calendars")


func _fresh(name: String, seed: int, fast: bool = false) -> LeagueSeasonReport:
	var season := TestSeasonMint.restore(save_dir, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	season.save.put_meta("seed", str(seed))
	if fast:
		_mark_fast_leagues(season)
	FriendliesWindows.clear_friendlies("")
	season.save.put_meta(Friendlies.META_KEY, "")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	var minted := FriendliesMint.run(season)
	assert_true(bool(minted.get("ok", false)), "%s did not mint: %s" % [name, str(minted)])
	_set_clock(season)
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	return season


func _mark_fast_leagues(season) -> void:
	var rows: Array = []
	for raw in LeaguePyramidLinks.shipped():
		var cid := str(raw)
		if cid == "PL" or LeagueTiers.tier_of(cid) != 0:
			continue
		rows.append([cid, 1, 100 + rows.size(), "fast"])
	if not rows.is_empty():
		PLDatabase.insert_many("save_competition",
			["competition_id", "active", "position", "detail"], rows, "REPLACE")
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()
	season.save.reload()


func _set_clock(season) -> void:
	var epoch := SeasonStart.epoch(SeasonStart.normalize_start(
		str(season.save.meta.get("season_start_epoch", ""))))
	var row := PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
	var clock := epoch
	if row.get("d", null) != null and str(row["d"]) > epoch:
		clock = str(row["d"])
	season.save.set_date(clock)


func _fast_league_set() -> Dictionary:
	var out := {}
	for raw in LeaguePyramidLinks.shipped():
		var cid := str(raw)
		if cid != "PL" and LeagueTiers.tier_of(cid) == 0:
			out[cid] = true
	return out


func _club_leagues() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club ORDER BY id;"):
		out[str(row["id"])] = str(row["competition_id"])
	return out


func _friendly_counts() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT f.home_club_id, f.away_club_id FROM league_fixture f JOIN competition c "
			+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';"):
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row[key])
			out[club] = int(out.get(club, 0)) + 1
	return out


func _mint_calendar(name: String, seed: int) -> Dictionary:
	var season := _fresh(name, seed)
	var rows := PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.kickoff, f.home_club_id, f.away_club_id, f.venue "
		+ "FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%" + '"kind":"friendly"' + "%' ORDER BY f.id;")
	return {"rows": rows, "windows": FriendliesWindowFixture.windows(season)}
