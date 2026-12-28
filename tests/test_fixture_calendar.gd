extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_calendar_issue58")

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _rules() -> Dictionary:
	var r := LeagueRulesTemplates.defaults()
	r["season_start"] = "2026-08-15"
	r["season_end"] = "2027-05-23"
	return r

func test_a_generated_season_is_a_double_round_robin() -> void:
	var rows := FixtureCalendar.generate(PLRepository.shared().club_ids("PL"), _rules(), 42)
	assert_eq(rows.size(), 380, "a twenty-club double round robin is 380 fixtures")
	var home := {}
	var away := {}
	var rounds := {}
	for fx in rows:
		home[str(fx["home"])] = int(home.get(str(fx["home"]), 0)) + 1
		away[str(fx["away"])] = int(away.get(str(fx["away"]), 0)) + 1
		rounds[int(fx["matchday"])] = int(rounds.get(int(fx["matchday"]), 0)) + 1
	assert_eq(rounds.size(), 38, "the calendar does not have 38 gameweeks")
	for id in PLRepository.shared().club_ids("PL"):
		assert_eq(int(home.get(id, 0)), 19, "%s does not host 19 games" % id)
		assert_eq(int(away.get(id, 0)), 19, "%s does not travel 19 times" % id)
	for round in rounds:
		assert_eq(int(rounds[round]), 10, "gameweek %d does not have ten games" % round)

func test_generated_pairings_meet_every_club_twice() -> void:
	var rows := FixtureCalendar.generate(PLRepository.shared().club_ids("PL"), _rules(), 7)
	var pairs := {}
	for fx in rows:
		var key := [str(fx["home"]), str(fx["away"])]
		key.sort()
		var k := "%s|%s" % key
		pairs[k] = int(pairs.get(k, 0)) + 1
	for key in pairs:
		assert_eq(int(pairs[key]), 2, "%s does not meet twice" % key)
	assert_eq(pairs.size(), 190, "20 clubs should meet in 190 distinct pairings")

func test_generated_dates_are_pl_like() -> void:
	var rules := _rules()
	var rows := FixtureCalendar.generate(PLRepository.shared().club_ids("PL"), rules, 99)
	var by_round := {}
	for fx in rows:
		by_round[int(fx["matchday"])] = str(fx["kickoff"])
	var last := ""
	var midweek := 0
	for round in range(1, 39):
		var date := str(by_round[round])
		assert_true(date > last, "gameweek %d does not follow the previous one" % round)
		last = date
		if CalendarArithmetic.weekday_of(CalendarArithmetic.days_from(date)) != 6:
			midweek += 1
	assert_true(last >= "2027-05-01", "the generated season ends before May")
	assert_lte(int(midweek), int(rules["midweek_matchdays"]), "too many midweek rounds")
	assert_gte(int(midweek), 3, "the calendar has almost no midweek football")
	assert_gte(CalendarArithmetic.days_from(str(by_round[1])), CalendarArithmetic.days_from("2026-08-15") - 7, "the season starts too early")

func test_generation_is_seeded_and_repeatable() -> void:
	var a := FixtureCalendar.generate(PLRepository.shared().club_ids("PL"), _rules(), 1234)
	var b := FixtureCalendar.generate(PLRepository.shared().club_ids("PL"), _rules(), 1234)
	var c := FixtureCalendar.generate(PLRepository.shared().club_ids("PL"), _rules(), 4321)
	assert_eq(a.size(), b.size(), "two runs of one seed differ in size")
	assert_eq(str(a[0]["home"]), str(b[0]["home"]), "one seed produced two calendars")
	assert_eq(str(a[0]["kickoff"]), str(b[0]["kickoff"]), "one seed produced two dates")
	var differ := false
	for i in range(a.size()):
		if str(a[i]["home"]) != str(c[i]["home"]):
			differ = true
			break
	assert_true(differ, "the seed does not reach the calendar")

func test_shuffle_is_seeded_and_keeps_every_id() -> void:
	var start: Array = ["A", "B", "C", "D", "E", "F", "G", "H"]
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 77
	var a: Array = start.duplicate()
	FixtureCalendar.shuffle(a, rng_a)
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 77
	var b: Array = start.duplicate()
	FixtureCalendar.shuffle(b, rng_b)
	assert_eq(a, b, "one seed produced two shuffles")
	var seen := {}
	for id in a:
		seen[str(id)] = true
	assert_eq(seen.size(), start.size(), "the shuffle dropped a club")
	for id in start:
		assert_true(seen.has(str(id)), "the shuffle lost %s" % str(id))

func test_a_real_calendar_matches_the_snapshot() -> void:
	var rows := FixtureCalendar.real_rows()
	assert_eq(rows.size(), 380, "the snapshot calendar lost fixtures")
	var rounds := {}
	for fx in rows:
		rounds[int(fx["matchday"])] = int(rounds.get(int(fx["matchday"]), 0)) + 1
	assert_eq(rounds.size(), 38, "the real calendar does not rebuild 38 gameweeks")
	for round in rounds:
		assert_eq(int(rounds[round]), 10, "real gameweek %d does not have ten games" % round)
	var snapshot := PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id FROM fixture WHERE competition_id = 'PL';")
	assert_eq(snapshot.size(), rows.size(), "the snapshot fixture count moved")
	var seen := {}
	for row in snapshot:
		seen["%s|%s|%s" % [str(row["kickoff"]), str(row["home_club_id"]), str(row["away_club_id"])]] = true
	for fx in rows:
		var key := "%s|%s|%s" % [str(fx["kickoff"]), str(fx["home"]), str(fx["away"])]
		assert_true(seen.has(key), "the real calendar invented a fixture: %s" % key)
		assert_eq(int(fx["home_goals"]) if fx.has("home_goals") else 0, 0, "a real fixture kept a result")

func test_a_real_calendar_keeps_one_gameweek_per_date() -> void:


	var rows := FixtureCalendar.real_rows()
	var rounds := {}
	var dates := {}
	for fx in rows:
		var md := int(fx["matchday"])
		var day := str(fx["kickoff"])
		if not rounds.has(md):
			rounds[md] = {"first": day, "last": day}
		var span: Dictionary = rounds[md]
		if day < str(span["first"]):
			span["first"] = day
		if day > str(span["last"]):
			span["last"] = day
		if dates.has(day) and int(dates[day]) != md:
			assert_eq(md, int(dates[day]), "%s carries two gameweeks" % day)
		dates[day] = md
	for md in rounds:
		var span: Dictionary = rounds[md]
		var days := CalendarArithmetic.days_from(str(span["last"])) - CalendarArithmetic.days_from(str(span["first"]))
		assert_lte(days, 4, "gameweek %d spreads over %d days" % [md, days])

func test_real_rows_refuses_a_bound_save_and_a_missing_table() -> void:
	assert_eq(FixtureCalendar.real_rows("PL").size(), 380, "the seed lost its real fixtures")
	PLDatabase.execute("CREATE TABLE league_fixture (id TEXT);")
	assert_eq(FixtureCalendar.real_rows("PL"), [],
		"a bound save read the snapshot fixture loader")
	PLDatabase.execute("DROP TABLE league_fixture;")
	assert_eq(FixtureCalendar.real_rows("PL").size(), 380,
		"the loader stayed blocked after the save table went")
	PLDatabase.execute("ALTER TABLE fixture RENAME TO fixture_off;")
	assert_eq(FixtureCalendar.real_rows("PL"), [],
		"the loader read a missing fixture table")
	PLDatabase.execute("ALTER TABLE fixture_off RENAME TO fixture;")


func test_real_scottish_lower_fixtures_are_quadruple_round_robins() -> void:
	for cid in ["SL1", "SL2"]:
		var rows := FixtureCalendar.real_rows(str(cid))
		assert_eq(rows.size(), 180, "%s real fixtures are not 180" % cid)
		var matchdays := {}
		var pairs := {}
		var homes := {}
		for raw in rows:
			var fx: Dictionary = raw
			matchdays[int(fx["matchday"])] = true
			var home := str(fx["home"])
			var away := str(fx["away"])
			var key := home + "|" + away if home < away else away + "|" + home
			pairs[key] = int(pairs.get(key, 0)) + 1
			homes[home] = int(homes.get(home, 0)) + 1
			assert_true(str(fx["id"]).begins_with("real-"), "%s real fixture lost its tag" % cid)
		assert_eq(matchdays.size(), 36, "%s real calendar is not 36 matchdays" % cid)
		assert_eq(pairs.size(), 45, "%s real calendar lost a pair" % cid)
		for key in pairs.keys():
			assert_eq(int(pairs[key]), 4, "%s pair %s meets %d times" % [cid, key,
				int(pairs[key])])
		assert_eq(homes.size(), 10, "%s real calendar has not ten home clubs" % cid)
		for club_id in homes.keys():
			assert_eq(int(homes[club_id]), 18, "%s %s hosts %d games" % [cid, club_id,
				int(homes[club_id])])


func test_real_gameweeks_follow_the_calendar() -> void:


	var rows := FixtureCalendar.build("real", _rules(), 1)
	var last_md := 0
	var last_day := ""
	for fx in rows:
		var day := str(fx["kickoff"])
		var md := int(fx["matchday"])
		if last_day != "":
			assert_true(day >= last_day, "%s follows %s in the calendar" % [day, last_day])
			assert_gte(md, last_md, "gameweek %d comes back after %d" % [md, last_md])
		last_day = day
		last_md = maxi(last_md, md)
	var first_week := {}
	for fx in rows:
		if str(fx["kickoff"]) <= "2026-08-24":
			first_week[int(fx["matchday"])] = true
	assert_eq(first_week.keys(), [1], "the opening weekend is not gameweek one")

func test_date_rounds_splits_dates_and_rolls_on_a_clash() -> void:


	var rows := [
		{"kickoff": "2026-08-21", "home_club_id": "A", "away_club_id": "B"},
		{"kickoff": "2026-08-22", "home_club_id": "C", "away_club_id": "D"},
		{"kickoff": "2026-08-22", "home_club_id": "E", "away_club_id": "F"},
		{"kickoff": "2026-08-23", "home_club_id": "A", "away_club_id": "C"},
	]
	assert_eq(FixtureCalendar.date_rounds(rows, 4), [1, 1, 1, 2], "a clash did not open a round")
	assert_eq(FixtureCalendar.date_rounds(rows, 2), [1, 2, 2, 3], "a full round did not close")
	assert_eq(FixtureCalendar.date_rounds([], 10), [], "an empty calendar took rounds")

	var same_day := [
		{"kickoff": "2026-08-22", "home_club_id": "A", "away_club_id": "B"},
		{"kickoff": "2026-08-22", "home_club_id": "C", "away_club_id": "D"},
	]
	assert_eq(FixtureCalendar.date_rounds(same_day, 1), [1, 1], "a date was split across rounds")

func test_the_calendar_builds_in_both_modes() -> void:
	var real := FixtureCalendar.build("real", _rules(), 1)
	assert_eq(real.size(), 380, "real mode did not build a calendar")
	var generated := FixtureCalendar.build("generated", _rules(), 1)
	assert_eq(generated.size(), 380, "generated mode did not build a calendar")
	assert_eq(FixtureCalendar.build("generated", _rules(), 1).size(), 380, "the build is not repeatable")

func test_an_unknown_mode_falls_back_to_the_generator() -> void:
	var rows := FixtureCalendar.build("nonsense", _rules(), 3)
	assert_eq(rows.size(), 380, "an unknown mode built no calendar")

func test_odd_club_counts_and_short_windows_still_build() -> void:
	var clubs: Array = []
	for i in range(21):
		clubs.append("T%d" % i)
	var rounds := FixtureCalendar.pairings(clubs)
	assert_eq(rounds.size(), 21, "an odd squad count did not get a bye round")
	for round in rounds:
		assert_eq((round as Array).size(), 10, "the bye round did not drop one pairing")
	var dates := FixtureCalendar.round_dates("2026-08-15", "2026-09-01", 10, 2)
	assert_eq(dates.size(), 10, "a short window produced the wrong number of dates")
	for i in range(1, dates.size()):
		assert_true(str(dates[i]) > str(dates[i - 1]), "short-window dates are not increasing")

func test_day_labels_are_readable() -> void:
	assert_eq(FixtureCalendar.day_label("2026-08-15"), "15/AUG/2026", "the date label is wrong")
	assert_eq(FixtureCalendar.day_label("2026-08-05"), "5/AUG/2026", "the day took a leading zero")
	assert_eq(FixtureCalendar.day_label("2026-08"), "", "a month key produced a day label")
	assert_eq(FixtureCalendar.day_label(""), "", "an empty date produced a label")
	assert_eq(FixtureCalendar.weekday_label("2026-08-15"), "SAT", "the weekday hint is wrong")
	assert_eq(FixtureCalendar.weekday_label(""), "", "an empty date produced a weekday")
	assert_eq(CalendarArithmetic.add_days("2026-08-15", 3), "2026-08-18", "date arithmetic is wrong")
	assert_eq(CalendarArithmetic.weekday_of(CalendarArithmetic.days_from("2026-08-15")), 6, "Saturday is miscounted")

func _screen(chrome: DateHints) -> Dictionary:
	return {
		"mouse": Vector2(30.0, 20.0), "hints": chrome, "rows_hints": DateHints.new(),
		"touch": false, "holding": false,
	}

func test_a_date_reads_as_day_month_year() -> void:
	assert_eq(FixtureCalendar.day_label("2026-08-15"), "15/AUG/2026", "the date form moved")
	assert_eq(FixtureCalendar.day_label("2026-08-05"), "5/AUG/2026", "a day took a leading zero")
	assert_eq(FixtureCalendar.day_label("2027-12-31"), "31/DEC/2027", "the last day of a year is wrong")

func test_a_non_date_reads_as_nothing() -> void:
	assert_eq(FixtureCalendar.day_label(""), "", "an empty field produced a date")
	assert_eq(FixtureCalendar.day_label("2026-08"), "", "a month key produced a day")
	assert_eq(FixtureCalendar.weekday_label(""), "", "an empty field produced a weekday")

func test_the_weekday_follows_the_date() -> void:
	assert_eq(FixtureCalendar.weekday_label("2026-08-15"), "SAT", "a Saturday is mislabelled")
	assert_eq(FixtureCalendar.weekday_label("2026-08-17"), "MON", "a Monday is mislabelled")

func test_a_strip_answers_only_for_the_date_it_registered() -> void:
	var hints := DateHints.new()
	hints.add(Rect2(10.0, 10.0, 60.0, 12.0), "2026-08-15")
	assert_eq(str(hints.at(Vector2(20.0, 15.0)).get("date", "")), "2026-08-15",
		"the strip lost its date")
	assert_true(hints.at(Vector2(5.0, 5.0)).is_empty(), "a point on no strip answered")
	hints.add(Rect2(10.0, 10.0, 60.0, 12.0), "2026-08-15")
	assert_eq(hints.zones.size(), 1, "re-registering the same strip grew the list")
	hints.add(Rect2(10.0, 10.0, 60.0, 12.0), "")
	assert_eq(hints.zones.size(), 1, "a strip with no date was registered")
	hints.clear()
	assert_true(hints.at(Vector2(20.0, 15.0)).is_empty(), "clear left a strip behind")

func test_a_label_reports_the_strip_it_wrote() -> void:
	var font: Font = UiChrome.fonts()["bold"]
	var left := DateHints.strip(font, "15/AUG/2026", Vector2(100.0, 40.0), 10)
	assert_eq(left.position, Vector2(100.0, 30.0), "a strip starts above its baseline")
	assert_gt(left.size.x, 0.0, "a strip has no width")
	var right := DateHints.strip_right(font, "15/AUG/2026", 200.0, 40.0, 10)
	assert_eq(right.end.x, 200.0, "a right-aligned strip does not end at its edge")
	assert_eq(right.size.x, left.size.x, "the two strips measure differently")
	assert_eq(DateHints.width(font, "15/AUG/2026", 10), left.size.x, "width and strip disagree")

func test_an_overlay_attaches_above_the_body() -> void:
	var sheet := Control.new()
	var body := Control.new()
	sheet.add_child(body)
	var over := DateOverlay.attach(sheet, body, true)
	assert_eq(sheet.get_child_count(), 2, "the overlay was not added to the sheet")
	assert_eq(sheet.get_child(sheet.get_child_count() - 1), over, "the overlay does not paint last")
	assert_true(over.rows_local, "the row space was not recorded")
	assert_eq(over.body, body, "the overlay does not watch the body")
	sheet.free()

func test_the_overlay_reads_the_chrome_before_the_rows() -> void:
	var chrome := DateHints.new()
	chrome.add(Rect2(10.0, 10.0, 60.0, 12.0), "2026-08-15")
	var over := DateOverlay.new()
	over.screen = _screen(chrome)
	assert_eq(str(over.zone_at().get("date", "")), "2026-08-15", "the chrome date was not found")
	over.screen["mouse"] = Vector2(300.0, 20.0)
	assert_true(over.zone_at().is_empty(), "a point on no strip answered")
	over.screen = null
	assert_true(over.zone_at().is_empty(), "an overlay with no sheet answered")

func test_rows_are_read_in_the_space_they_were_laid_out_in() -> void:
	var rows := DateHints.new()
	rows.add(Rect2(10.0, 100.0, 60.0, 12.0), "2026-08-15")
	var over := DateOverlay.new()
	over.screen = _screen(DateHints.new())
	over.screen["rows_hints"] = rows
	over.body = {"position": Vector2(0.0, 50.0), "size": Vector2(400.0, 300.0),
		"scroll": 4.0, "hscroll": 6.0}

	over.screen["mouse"] = Vector2(16.0, 100.0)
	assert_eq(str(over.zone_at().get("date", "")), "2026-08-15", "a league row was not found")

	over.rows_local = true
	over.screen["mouse"] = Vector2(16.0, 150.0)
	assert_eq(str(over.zone_at().get("date", "")), "2026-08-15", "a page row was not found")
	over.screen["mouse"] = Vector2(16.0, 10.0)
	assert_true(over.zone_at().is_empty(), "a point outside the window answered")

func test_a_touch_screen_reveals_on_a_held_press_only() -> void:
	var over := DateOverlay.new()
	over.screen = _screen(DateHints.new())
	assert_true(over.showing(), "a mouse should reveal on hover")
	over.screen["touch"] = true
	assert_false(over.showing(), "a touch screen revealed without a press")
	over.screen["holding"] = true
	assert_true(over.showing(), "a held press did not reveal the weekday")
	over.screen = null
	assert_false(over.showing(), "an overlay with no sheet showed a bubble")


func test_a_named_hint_reveals_its_full_text() -> void:
	var hints := DateHints.new()
	hints.add_text(Rect2(10.0, 10.0, 60.0, 12.0), "La Liga", true)
	assert_eq(str(hints.at(Vector2(20.0, 15.0)).get("text", "")), "La Liga",
		"the named hint lost its text")
	var over := DateOverlay.new()
	over.screen = _screen(hints)
	assert_eq(str(over.zone_at().get("text", "")), "La Liga", "the named hint was not found")
	over._ready()
	over.show_text(over.zone_at(), Vector2(400.0, 200.0))
	assert_true(over.tooltip.visible, "a named hint showed no bubble")
	assert_eq((over.tooltip.get_node("Label") as Label).text, "La Liga",
		"the bubble painted the wrong name")
	over.show_text({"rect": Rect2(10.0, 10.0, 60.0, 12.0), "date": "", "text": ""},
		Vector2(400.0, 200.0))
	over.queue_free()


class _FakePinned extends RefCounted:
	var open := true

	func list_open() -> bool:
		return open


func test_a_text_tooltip_wraps_inside_a_narrow_viewport() -> void:
	var over := DateOverlay.new()
	over._ready()
	var text := "TACA DE PORTUGAL · TACA DA LIGA · SUPERTACA"
	var vp := Vector2(160.0, 400.0)
	over.show_text({"rect": Rect2(120.0, 60.0, 30.0, 20.0), "text": text}, vp)
	var panel := over.tooltip.get_node("Panel") as Panel
	var label := over.tooltip.get_node("Label") as Label
	assert_true(over.tooltip.visible, "a text hint showed no bubble")
	assert_eq(label.text, text, "the wrapped bubble dropped part of the cup list")
	assert_lte(panel.size.x, vp.x - DateTooltip.EDGE * 2.0 + 0.01,
		"the tooltip runs past the phone's side margins")
	assert_lte(panel.size.x, DateTooltip.MAX_W + 0.01, "the tooltip exceeded its maximum width")
	assert_gte(panel.position.x, DateTooltip.EDGE - 0.01, "the tooltip hung off the left")
	assert_lte(panel.position.x + panel.size.x, vp.x - DateTooltip.EDGE + 0.01,
		"the tooltip hung off the right")
	assert_gt(panel.size.y, DateHints.BUBBLE_H, "a wrapped list stayed one line tall")
	over.queue_free()


func test_a_tooltip_flips_above_when_the_tick_sits_on_the_floor() -> void:
	var over := DateOverlay.new()
	over._ready()
	var vp := Vector2(400.0, 300.0)
	over.show_text({"rect": Rect2(20.0, 218.0, 70.0, 20.0), "text": "FA CUP"}, vp)
	var panel := over.tooltip.get_node("Panel") as Panel
	assert_lte(panel.position.y + panel.size.y, 218.0 + 0.01,
		"a low tick opened its tooltip below the fold")
	assert_lte(panel.position.y + panel.size.y, vp.y - 56.0 + 0.01,
		"the tooltip ran into the reserved bottom band")
	over.queue_free()


func test_a_scrolled_row_keeps_its_tooltip_on_the_tick() -> void:
	var over := DateOverlay.new()
	over._ready()
	var rows := DateHints.new()
	rows.add_text(Rect2(18.0, 140.0, 80.0, 24.0), "COPA DEL REY · SUPERCOPA", true)
	over.screen = {
		"mouse": Vector2(40.0, 105.0), "hints": DateHints.new(), "rows_hints": rows,
		"touch": false, "holding": false,
	}
	over.body = {"position": Vector2(0.0, 60.0), "size": Vector2(800.0, 600.0),
		"scroll": 40.0, "hscroll": 10.0}
	var zone := over.zone_at()
	assert_eq(str(zone.get("text", "")), "COPA DEL REY · SUPERCOPA",
		"the scrolled cup hint was not found")
	assert_eq(zone["rect"], Rect2(18.0, 140.0, 80.0, 24.0),
		"the row hint left the sheet's content coordinates")
	over.show_text(zone, Vector2(800.0, 600.0))
	var panel := over.tooltip.get_node("Panel") as Panel
	assert_almost_eq(panel.position.y, (140.0 - 40.0) + 24.0 + 2.0, 0.01,
		"the bubble did not follow the scrolled tick")
	assert_almost_eq(panel.position.x, 18.0 - 10.0, 0.01,
		"the bubble did not follow the scrolled tick sideways")
	over.queue_free()


func test_an_open_floor_list_suppresses_row_tooltips() -> void:
	var rows := DateHints.new()
	rows.add_text(Rect2(18.0, 140.0, 80.0, 24.0), "COPA DEL REY · SUPERCOPA", true)
	var pinned := _FakePinned.new()
	var over := DateOverlay.new()
	over.screen = {
		"mouse": Vector2(50.0, 145.0), "hints": DateHints.new(), "rows_hints": rows,
		"touch": false, "holding": false, "pinned": pinned,
	}
	over.body = {"position": Vector2(0.0, 60.0), "size": Vector2(800.0, 600.0),
		"scroll": 0.0, "hscroll": 0.0}
	assert_true(over.zone_at().is_empty(), "an open floor list still showed a cup tooltip")
	pinned.open = false
	assert_eq(str(over.zone_at().get("text", "")), "COPA DEL REY · SUPERCOPA",
		"a closed floor list kept suppressing cup tooltips")
	over.queue_free()
