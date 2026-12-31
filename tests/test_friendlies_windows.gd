extends GdToolsTest


var save_dir := ""
var cache_dir := ""
var opened: Array = []


func before_all() -> void:
	save_dir = TestScratch.new_dir("saves_friendlies_windows")
	cache_dir = TestScratch.new_dir("cache_friendlies_windows")
	FriendliesWindowFixture.bind(save_dir, cache_dir)


func after_all() -> void:
	for season in opened:
		if season != null:
			season.close()
	opened.clear()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	FriendliesWindowFixture.unbind()


func _create(name: String, comps: Array, epoch: String, seed: int, cups: bool = true):
	FriendliesWindowFixture.reset_database()
	var countries := FriendliesWindowFixture.cup_countries() if cups else []
	var job = FriendliesWindowFixture.begin_epoch(name, "generated", comps, cups,
		countries, true, true, false, epoch, seed)
	while not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	assert_false(job.failed, "%s create failed: %s" % [name, job.error])
	var season = job.result
	opened.append(season)
	return season


func _friendly_rows() -> Array:
	return PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.kickoff, f.home_club_id, f.away_club_id, f.venue "
		+ "FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' ORDER BY f.id;")


func test_july_world_uses_league_windows_and_skips_midseason_clubs() -> void:
	var season = _create("fw_july", ["PL", "BSA"], "europe", 777)
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("PL"), "the July world did not record a Premier League window")
	assert_false(windows.has("BSA"), "the mid-season Brasileirao received a pre-season window")
	var pl_window: Dictionary = windows["PL"]
	assert_eq(str(pl_window.get("start", "")), "2026-07-25",
		"the Premier League window did not open 21 days before matchweek one")
	assert_eq(str(pl_window.get("end", "")), "2026-08-14",
		"the Premier League window did not end before matchweek one")
	assert_eq(str(pl_window.get("mw1", "")), "2026-08-15",
		"the Premier League window named another first match")
	var midseason := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "JOIN club h ON h.id = f.home_club_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%' "
		+ "AND h.competition_id = 'BSA';").get("n", 0))
	assert_eq(midseason, 0, "a mid-season Brasil club played a season-1 friendly")
	var comps := Friendlies.competition_ids()
	assert_true(comps.has(Friendlies.HOSTED_PREFIX + "PL"),
		"England did not install its hosted friendly cup")
	assert_false(comps.has(Friendlies.HOSTED_PREFIX + "BSA"),
		"the mid-season Brasileirao nation installed a hosted friendly cup")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(comps.has(tour), "%s was not minted in the European pre-season" % tour)
	var hosted_guests := _guest_ids(Friendlies.HOSTED_PREFIX + "PL")
	assert_eq(hosted_guests.size(), 3, "the England Cup did not invite three guests")
	_assert_top_flight_guests(season, Friendlies.HOSTED_PREFIX + "PL", hosted_guests)
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		_assert_top_flight_guests(season, tour, _guest_ids(tour))
	var demand := {}
	for raw in season.save.full_actives():
		demand[str(raw)] = true
	var leagues := _club_league_map()
	for raw_guest in hosted_guests:
		var league := str(leagues.get(str(raw_guest), ""))
		assert_true(FriendliesPool.is_shipped_league(league),
			"the England Cup invited a non-shipped guest")
		assert_false(demand.has(league), "a supply-only guest league was still full demand")
	_assert_guest_windows(season, [Friendlies.HOSTED_PREFIX + "PL", Friendlies.TOUR_AUDI,
		Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC])
	_assert_tie_caps(season)
	for row in _friendly_rows():
		var date := str(row["kickoff"])
		assert_true(date >= "2026-07-25" and date <= "2026-08-14",
			"%s fell outside the opening window" % str(row["id"]))
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the July windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))
	assert_eq(str(season.save.current_date()),
		str(PLDatabase.row(
			"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
			.get("d", "")), "the opening clock did not sit on the earliest unplayed fixture")
	assert_true(bool(FriendliesMint.run(season).get("skipped", false)),
		"a second mint in the same season was not skipped")
	MatchStorylines.clear_cache()
	assert_false(MatchStorylines.pre_season("2026-07-25"),
		"a modern pre-season date still used the legacy date range")
	var friendly_day := MatchStorylines.day("2026-07-25")
	assert_true(friendly_day is Dictionary, "a staggered pre-season day did not render")
	var friendly_fx := PLDatabase.row(
		"SELECT f.* FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' ORDER BY f.id LIMIT 1;")
	assert_eq(str(MatchStorylines.story(friendly_fx, []).get("text", "")), "",
		"a friendly fixture emitted a story")
	var competitive_fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND status <> 'played' "
		+ "ORDER BY kickoff, id LIMIT 1;")
	var roundup := MatchStorylines.roundup([{"fixture": competitive_fx, "events": []}])
	assert_true(roundup is Dictionary, "a competitive fixture report was dropped")


func test_january_world_clips_windows_at_the_epoch() -> void:
	var season = _create("fw_jan", ["BSA", "APD"], "south_america", 778)
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("BSA") and windows.has("APD"),
		"the January South American leagues did not receive opening windows")
	for league in ["BSA", "APD"]:
		var win: Dictionary = windows[league]
		assert_true(str(win["start"]) >= "2026-01-01",
			"%s's pre-season window started before the January epoch" % league)
		assert_true(str(win["end"]) < str(win["mw1"]),
			"%s's window ran into matchweek one" % league)
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the January windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(Friendlies.competition_ids().has(tour),
			"%s was not minted in the primary January cycle" % tour)
	for hosted in [Friendlies.HOSTED_PREFIX + "BSA", Friendlies.HOSTED_PREFIX + "APD"]:
		var guests := _guest_ids(hosted)
		assert_eq(guests.size(), 3, "%s did not invite three guests" % hosted)
		_assert_top_flight_guests(season, hosted, guests)
	_assert_guest_windows(season, [Friendlies.HOSTED_PREFIX + "BSA",
		Friendlies.HOSTED_PREFIX + "APD", Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES,
		Friendlies.TOUR_ICC])
	_assert_tie_caps(season)
	assert_true(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' "
		+ "AND kickoff < '2026-01-01';").get("n", 0)) == 0,
		"an unplayed fixture sat before the January epoch")


func test_oneoff_matchmaking_uses_pool_mix_balance_and_venues() -> void:
	var season = _create_plain("fw_oneoff_mix", ["PL", "LL"], "europe", 1009)
	_assert_oneoff_rules(season, "PL+LL", false)
	var lower = _create_plain("fw_oneoff_lower", ["PL", "CH"], "europe", 1010)
	_assert_oneoff_rules(lower, "PL+CH", true)
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the one-off worlds tripped the oracle: %s"
		% JSON.stringify(report.get("breaches")))


func _assert_oneoff_rules(season, label: String, lower_tier: bool) -> void:
	var fixtures: Array = []
	for row in PLDatabase.rows(
			"SELECT f.* FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
			+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' AND c.rules LIKE '%\"format\":\"oneoff\"%' "
			+ "ORDER BY f.kickoff, f.id;"):
		fixtures.append(row)
	assert_gt(fixtures.size(), 0, "%s: no one-off friendlies were minted" % label)
	var windows := FriendliesWindowFixture.windows(season)
	var leagues := _club_league_map()
	var demand := {}
	for raw in season.save.full_actives():
		demand[str(raw)] = true
	var has_neutral := FriendliesOneoffScopes.neutral_available()
	var homes := {}
	var aways := {}
	var counts := {}
	var mix := {}
	var domestic_seen := false
	for raw in fixtures:
		var fx: Dictionary = raw
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var home_league := str(leagues.get(home, ""))
		var away_league := str(leagues.get(away, ""))
		var date := str(fx["kickoff"])
		var home_win: Dictionary = windows.get(home_league, {})
		var away_win: Dictionary = windows.get(away_league, {})
		assert_false(home_win.is_empty(), "%s: %s has no window" % [label, home_league])
		assert_false(away_win.is_empty(), "%s: %s has no window" % [label, away_league])
		assert_true(date >= str(home_win.get("start", "")) and date <= str(home_win.get("end", "")),
			"%s: %s fell outside its league window" % [label, str(fx["id"])])
		assert_true(date >= str(away_win.get("start", "")) and date <= str(away_win.get("end", "")),
			"%s: %s fell outside its league window" % [label, str(fx["id"])])
		var home_demand := demand.has(home_league)
		var away_demand := demand.has(away_league)
		assert_true(home_demand or away_demand,
			"%s: %s paired two supply-only clubs" % [label, str(fx["id"])])
		var cross := FriendliesPool.nation_of_league(home_league) \
			!= FriendliesPool.nation_of_league(away_league)
		var top := (FriendliesPool.tier_of_league(home_league) == 0
			and FriendliesPool.tier_of_league(away_league) == 0)
		var venue := str(fx.get("venue", ""))
		if top and cross:
			if has_neutral:
				assert_true(venue != "",
					"%s: %s lost its neutral venue" % [label, str(fx["id"])])
		else:
			domestic_seen = true
			assert_eq(venue, "", "%s: %s used a neutral venue" % [label, str(fx["id"])])
			assert_false(MatchVenue.neutral(fx),
				"%s: %s read as neutral at the home stadium" % [label, str(fx["id"])])
		for side in [home, away]:
			var club := str(side)
			counts[club] = int(counts.get(club, 0)) + 1
			var league := str(leagues.get(club, ""))
			if not demand.has(league):
				continue
			if home == club:
				homes[club] = int(homes.get(club, 0)) + 1
			else:
				aways[club] = int(aways.get(club, 0)) + 1
			var entry: Dictionary = mix.get(club, {"n": 0, "f": 0})
			entry["n"] = int(entry["n"]) + 1
			if cross:
				entry["f"] = int(entry["f"]) + 1
			mix[club] = entry
	assert_true(domestic_seen, "%s: no domestic or lower-tier one-off was minted" % label)
	for raw in counts.keys():
		var league := str(leagues.get(str(raw), ""))
		if not demand.has(league):
			assert_lte(int(counts[raw]), Friendlies.GUEST_MAX_TIES,
				"%s: supply guest %s exceeded the cap" % [label, str(raw)])
	for raw in mix.keys():
		var club := str(raw)
		var league := str(leagues.get(club, ""))
		assert_lte(absi(int(homes.get(club, 0)) - int(aways.get(club, 0))), 1,
			"%s: %s was left with skewed home and away one-offs" % [label, club])
		var n := int((mix[raw] as Dictionary)["n"])
		var f := int((mix[raw] as Dictionary)["f"])
		if lower_tier and FriendliesPool.tier_of_league(league) > 0:
			if n <= 3:
				assert_eq(f, 0, "%s: lower-tier %s crossed nations in %d ties" % [label, club, n])
			else:
				assert_lte(f, 1, "%s: lower-tier %s crossed nations twice" % [label, club])
		elif not lower_tier and n >= 3:
			assert_eq(f, roundi(0.6 * float(n)),
				"%s: top-flight %s had %d cross ties in %d" % [label, club, f, n])


func test_windowed_minting_is_deterministic() -> void:
	var first = _create_plain("fw_det_a", ["PL", "LL"], "europe", 888)
	for hosted in [Friendlies.HOSTED_PREFIX + "PL", Friendlies.HOSTED_PREFIX + "LL"]:
		var guests := _guest_ids(hosted)
		assert_eq(guests.size(), 3, "%s did not invite three guests" % hosted)
		_assert_top_flight_guests(first, hosted, guests)
	_assert_guest_windows(first, [Friendlies.HOSTED_PREFIX + "PL",
		Friendlies.HOSTED_PREFIX + "LL", Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES,
		Friendlies.TOUR_ICC])
	_assert_tie_caps(first)
	var rows_first := JSON.stringify(_friendly_rows())
	var windows_first := JSON.stringify(FriendliesWindowFixture.windows(first))
	var second = _create_plain("fw_det_b", ["PL", "LL"], "europe", 888)
	var rows_second := JSON.stringify(_friendly_rows())
	var windows_second := JSON.stringify(FriendliesWindowFixture.windows(second))
	assert_eq(rows_first, rows_second, "the same seed minted two different friendly calendars")
	assert_eq(windows_first, windows_second, "the same seed minted two different windows")


func test_multi_nation_cup_guests_prefer_top_flight_and_distinct_nations() -> void:
	var season = _create_plain("fw_multi", ["PL", "LL", "BL"], "europe", 1006)
	var comps := Friendlies.competition_ids()
	for hosted in [Friendlies.HOSTED_PREFIX + "PL", Friendlies.HOSTED_PREFIX + "LL",
			Friendlies.HOSTED_PREFIX + "BL"]:
		assert_true(comps.has(hosted), "%s was not minted" % hosted)
		var guests := _guest_ids(hosted)
		assert_eq(guests.size(), 3, "%s did not invite three guests" % hosted)
		_assert_top_flight_guests(season, hosted, guests)
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(comps.has(tour), "%s was not minted in Europe" % tour)
		_assert_top_flight_guests(season, tour, _guest_ids(tour))
	_assert_guest_windows(season, [Friendlies.HOSTED_PREFIX + "PL",
		Friendlies.HOSTED_PREFIX + "LL", Friendlies.HOSTED_PREFIX + "BL",
		Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC])
	_assert_tie_caps(season)
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the multi-nation save tripped the oracle: %s"
		% JSON.stringify(report.get("breaches")))


func test_supply_windows_classify_leagues_missing_from_the_alignment() -> void:
	var season = _create_plain("fw_unaligned", ["PL", "BSA"], "europe", 1011)
	assert_false(FriendliesPool._opening("BSA", "", "europe", {}),
		"a mid-season league absent from alignment was treated as opening")
	assert_true(FriendliesPool._opening("LL", "", "europe", {}),
		"an opening league absent from alignment was not classified as opening")
	var raw := str(season.save.meta.get("season_alignment", "{}"))
	var align: Variant = JSON.parse_string(raw)
	if align is Dictionary:
		(align as Dictionary).erase("BSA")
		season.save.put_meta("season_alignment", JSON.stringify(align))
	assert_false(FriendliesWindows.opening_leagues(season.save).has("BSA"),
		"the mid-season BSA stayed an opening league without an alignment entry")
	FriendliesWindows.clear_friendlies("")
	season.save.put_meta(Friendlies.META_KEY, "")
	PLDatabase.invalidate_caches()
	var minted := FriendliesMint.run(season)
	assert_true(bool(minted.get("ok", false)),
		"the unaligned leave failed to mint: %s" % str(minted))
	assert_false(FriendliesWindowFixture.windows(season).has("BSA"),
		"the mid-season BSA received a supply window without an alignment entry")
	var bsa := {}
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'BSA';"):
		bsa[str(row["id"])] = true
	for row in PLDatabase.rows(
			"SELECT f.home_club_id, f.away_club_id FROM league_fixture f JOIN competition c "
			+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';"):
		assert_false(bsa.has(str(row["home_club_id"])) or bsa.has(str(row["away_club_id"])),
			"a mid-season BSA club entered the friendlies pool")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the unaligned leave tripped the oracle: %s" % JSON.stringify(report.get("breaches")))


func test_fast_leagues_active_keep_the_guest_cap_and_avoid_fixture_clashes() -> void:
	var season = _create_plain("fw_fast_guests", ["PL", "LL", "BL"], "europe", 1012)
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id IN ('LL', 'BL');")
	PLDatabase.invalidate_caches()
	season.save.reload()
	var raw := str(season.save.meta.get("season_alignment", "{}"))
	var align: Variant = JSON.parse_string(raw)
	if align is Dictionary:
		for cid in (align as Dictionary).keys():
			if str(cid) in ["PL", "LL", "BL"]:
				continue
			var info: Variant = (align as Dictionary)[cid]
			if info is Dictionary:
				(info as Dictionary)["mode"] = "midseason"
		season.save.put_meta("season_alignment", JSON.stringify(align))
	FriendliesWindows.clear_friendlies("")
	season.save.put_meta(Friendlies.META_KEY, "")
	PLDatabase.invalidate_caches()
	var minted := FriendliesMint.run(season)
	assert_true(bool(minted.get("ok", false)),
		"the Fast-league world failed to mint: %s" % str(minted))
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("LL") and windows.has("BL"),
		"the Fast active leagues did not get opening windows")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the Fast-league world tripped the oracle: %s"
		% JSON.stringify(report.get("breaches")))
	assert_true(FriendliesCalendarScopes.modern_windows() is Dictionary,
		"the Fast-league world skipped the modern checks")
	assert_eq(FriendliesGuestScopes.eligibility().size(), 0,
		"the Fast-league world tripped guest eligibility")
	assert_eq(FriendliesGuestScopes.quality().size(), 0,
		"the Fast-league world tripped guest quality")
	var full := {}
	for raw_league in season.save.full_actives():
		full[str(raw_league)] = true
	assert_false(full.has("LL") or full.has("BL"),
		"the Fast active leagues stayed full demand")
	var leagues := _club_league_map()
	var fast := {"LL": true, "BL": true}
	var counts := {}
	var fast_guests := {}
	for row in PLDatabase.rows(
			"SELECT f.kickoff, f.home_club_id, f.away_club_id FROM league_fixture f "
			+ "JOIN competition c ON c.id = f.competition_id WHERE c.rules LIKE '%"
			+ '"kind":"friendly"' + "%';"):
		var date := str(row["kickoff"])
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row[key])
			counts[club] = int(counts.get(club, 0)) + 1
			var league := str(leagues.get(club, ""))
			if not fast.has(league):
				continue
			fast_guests[club] = true
			var win: Dictionary = windows.get(league, {})
			assert_true(date >= str(win.get("start", ""))
				and date <= str(win.get("end", "")),
				"the Fast guest %s played %s outside its window" % [club, date])
			var clash := PLDatabase.row(
				"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
				+ "AND kickoff = ? AND (home_club_id = ? OR away_club_id = ?);",
				[league, date, club, club])
			assert_eq(int(clash.get("n", 0)), 0,
				"the Fast guest %s clashed with a %s fixture on %s" % [club, league, date])
			var mw1 := str(win.get("mw1", ""))
			assert_true(mw1 == "" or date < mw1,
				"the Fast guest %s played on or after matchweek one %s" % [club, mw1])
	assert_gt(fast_guests.size(), 0, "no Fast-league club was invited to a cup")
	for raw_club in counts.keys():
		var league := str(leagues.get(str(raw_club), ""))
		if full.has(league):
			continue
		assert_lte(int(counts[raw_club]), Friendlies.GUEST_MAX_TIES,
			"supply guest %s exceeded the four-tie cap" % str(raw_club))
	var auto_fixture := {}
	var watch_fixture := {}
	var auto_kickoff := ""
	for raw_pending in PLDatabase.rows(
			"SELECT f.* FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
			+ "WHERE c.rules LIKE '%" + '"kind":"friendly"' + "%' AND f.status <> 'played' "
			+ "ORDER BY f.kickoff, f.id;"):
		var pending: Dictionary = raw_pending
		var home_league := str(leagues.get(str(pending["home_club_id"]), ""))
		var away_league := str(leagues.get(str(pending["away_club_id"]), ""))
		if not fast.has(home_league) and not fast.has(away_league):
			continue
		if auto_fixture.is_empty():
			auto_fixture = pending
			auto_kickoff = str(pending["kickoff"])
		elif str(pending["kickoff"]) > auto_kickoff:
			watch_fixture = pending
			break
	assert_false(auto_fixture.is_empty(),
		"no pending friendly involves a Fast guest for AUTO")
	assert_false(watch_fixture.is_empty(),
		"no later pending friendly involves a Fast guest for WATCH")
	var auto_id := str(auto_fixture["id"])
	var advances := 0
	while str(season.save.current_date()) <= auto_kickoff and advances < 64:
		advances += 1
		season.advance()
	assert_eq(str(PLDatabase.row(
		"SELECT status FROM league_fixture WHERE id = ?;", [auto_id]).get("status", "")),
		"played", "the Fast guest AUTO friendly stayed pending")
	var watch_id := str(watch_fixture["id"])
	assert_true(season.set_watch(watch_id, true), "a Fast guest friendly refused Watch")
	var watch: Dictionary = season.start_watch(watch_id)
	assert_eq(str(watch.get("fixture_id", "")), watch_id,
		"the Fast guest watch did not open")
	TestMatchEnvelope.finish_friendly(season, TestFriendliesFixture.SEED + 41,
		str(watch["home"]), str(watch["away"]), 4, 3, 0)
	assert_eq(str(PLDatabase.row(
		"SELECT status FROM league_fixture WHERE id = ?;", [watch_id]).get("status", "")),
		"played", "the watched Fast guest friendly stayed pending")
	_assert_friendly_non_effects()


func _assert_friendly_non_effects() -> void:
	var found := FriendliesConstraintScopes._non_effects()
	assert_eq(found.size(), 0,
		"friendlies with supply guests wrote competition rows: %s" % JSON.stringify(found))


func _create_plain(name: String, comps: Array, epoch: String, seed: int):
	FriendliesWindowFixture.reset_database()
	var job = FriendliesWindowFixture.begin_epoch(name, "generated", comps, false, [],
		false, false, false, epoch, seed)
	while not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	assert_false(job.failed, "%s create failed: %s" % [name, job.error])
	var season = job.result
	opened.append(season)
	return season


func _club_league_map() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club ORDER BY id;"):
		out[str(row["id"])] = str(row["competition_id"])
	return out


func _guest_ids(cid: String) -> Array:
	var host := str(Friendlies.rules(cid).get("host_club_id", ""))
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "ORDER BY id;", [cid]):
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			if club != "" and club != host and not out.has(club):
				out.append(club)
	return out


func _assert_top_flight_guests(season, cid: String, guests: Array) -> void:
	var leagues := _club_league_map()
	var windows := FriendliesWindowFixture.windows(season)
	var dates: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT kickoff FROM league_fixture WHERE competition_id = ?;", [cid]):
		dates.append(str(row["kickoff"]))
	var host := str(Friendlies.rules(cid).get("host_club_id", ""))
	var host_nation := FriendliesPool.nation_of_league(str(leagues.get(host, "")))
	var top_nations := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		var league := str(row["competition_id"])
		if FriendliesPool.tier_of_league(league) != 0:
			continue
		var nation := FriendliesPool.nation_of_league(league)
		if nation == "" or nation == host_nation:
			continue
		var win: Dictionary = windows.get(league, {})
		if win.is_empty():
			continue
		var covers := true
		for raw_date in dates:
			if str(raw_date) < str(win.get("start", "")) \
					or str(raw_date) > str(win.get("end", "")):
				covers = false
				break
		if covers:
			top_nations[nation] = true
	for raw in guests:
		var league := str(leagues.get(str(raw), ""))
		assert_eq(FriendliesPool.tier_of_league(league), 0,
			"%s invited a lower-tier guest while top flight existed" % cid)
	if top_nations.size() < guests.size():
		return
	var nations := {}
	for raw in guests:
		var league := str(leagues.get(str(raw), ""))
		assert_ne(FriendliesPool.nation_of_league(league), host_nation,
			"%s repeated the host nation" % cid)
		nations[FriendliesPool.nation_of_league(league)] = true
	assert_eq(nations.size(), guests.size(), "%s repeated a guest nation" % cid)


func _assert_guest_windows(season, cids: Array) -> void:
	var windows := FriendliesWindowFixture.windows(season)
	var leagues := _club_league_map()
	for raw_cid in cids:
		var cid := str(raw_cid)
		for row in PLDatabase.rows(
				"SELECT kickoff, home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ? ORDER BY id;", [cid]):
			var date := str(row.get("kickoff", ""))
			for key in ["home_club_id", "away_club_id"]:
				var club := str(row.get(key, ""))
				var league := str(leagues.get(club, ""))
				var win: Dictionary = windows.get(league, {})
				assert_false(win.is_empty(), "%s has no window for %s" % [club, cid])
				assert_true(date >= str(win.get("start", ""))
					and date <= str(win.get("end", "")),
					"%s fell outside %s's window" % [cid, league])


func _assert_tie_caps(season) -> void:
	var windows := FriendliesWindowFixture.windows(season)
	var leagues := _club_league_map()
	var demand := {}
	for raw in season.save.full_actives():
		demand[str(raw)] = true
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT f.home_club_id, f.away_club_id FROM league_fixture f JOIN competition c "
			+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';"):
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			counts[club] = int(counts.get(club, 0)) + 1
	for raw in counts.keys():
		var club := str(raw)
		var league := str(leagues.get(club, ""))
		if not windows.has(league):
			continue
		var cap := Friendlies.MAX_TIES if demand.has(league) else Friendlies.GUEST_MAX_TIES
		assert_lte(int(counts[raw]), cap, "%s exceeded its friendly tie cap" % club)


func test_the_resumable_flow_rejects_a_missing_season() -> void:
	var state := FriendliesWindowFlow.begin(null)
	assert_false(bool(state.get("ok", true)), "the window flow accepted a null season")
	assert_eq(str(state.get("reason", "")), "no_season", "the window flow named another reason")
	assert_eq(str(FriendliesWindowFlow.run(null).get("reason", "")), "no_season",
		"the synchronous flow lost its missing-season reason")
	var legacy := FriendliesMint.begin_state(null)
	assert_false(bool(legacy.get("ok", true)), "the mint step accepted a null season")
	assert_false(bool(legacy.get("pending", true)), "a failed mint stayed pending")
	assert_eq(str(FriendliesMint.run(null).get("reason", "")), "no_season",
		"the synchronous mint lost its missing-season reason")
