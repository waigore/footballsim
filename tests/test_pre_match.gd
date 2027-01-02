extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_prematch")
var CACHE_DIR := TestScratch.dir("cache_test_prematch")
const SEED := 909
const UEFA_SNAP := "_uefa_pristine.sqlite"

var season: LeagueSeasonReport = null
var briefing_slug := ""
var uefa_ready := false
class StubGame extends Node:
	var prematch = null
	var paused := false
	var touch := false
	var chrome_scale := 1.0
	var home_id := "ENG-MUN1"
	var away_id := "ENG-MCI1"
	var select_open := false
	var select_from_menu := false
	var sel_layer = CanvasLayer.new()
	var hud_layer = null
	var menus = null
	var selector = null
	var seeded := 1000
	var match_started := false
	var engine = null
	var narrative_context: Dictionary = {}
	var matched_narrative: Dictionary = {}
	func new_match(seed: int) -> void:
		seeded = seed
		match_started = true
		matched_narrative = narrative_context
class StubSelector extends RefCounted:
	var back_to_menu := false
	var visible := true
	var clubs := Vector2.ZERO
	var winner_mode := "draw"
	func setup(home: String, away: String) -> void:
		clubs = Vector2(0, 0)
		back_to_menu = false
class StubPreMatch extends RefCounted:
	var asked: Dictionary = {}
	var kick := Callable()
	var back := Callable()
	var skip := Callable()
	func ask(req: Dictionary, on_kick: Callable, on_back: Callable,
			on_skip := Callable()) -> void:
		asked = req
		kick = on_kick
		back = on_back
		skip = on_skip
class StubLandingPages extends RefCounted:
	var landed := 0
	func land_hub() -> void:
		landed += 1
class StubLandingScreen extends RefCounted:
	var pages := StubLandingPages.new()
	var refreshed := 0
	func refresh() -> void:
		refreshed += 1
class StubWatchHost extends RefCounted:
	var game = null
	var season = null
	var layer = null
	var screen = null
func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var uefa := TestWorldCache.open("_uefa_caption", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(uefa, "the UEFA caption pristine was not created")
	TestSeasonMint.snapshot(uefa, SAVE_DIR, UEFA_SNAP)
	uefa.close()
	uefa_ready = true
	season = TestWorldCache.open("Briefing Season", "generated", "fixture_days", SEED)
	assert_not_null(season, "the briefing season was not created")
	briefing_slug = str(season.save.slug)
func after_all() -> void:
	if season != null:
		season.close()
	briefing_slug = ""
	uefa_ready = false
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
func _uefa(name: String) -> LeagueSeasonReport:
	assert_true(uefa_ready, "the UEFA caption pristine was never minted")
	var previous: LeagueSeasonReport = LeagueSeasonReport.active
	var restored := TestSeasonMint.restore(SAVE_DIR, name, UEFA_SNAP, previous)
	assert_not_null(restored, "%s was not restored" % name)
	return restored
func _reopen_briefing() -> void:
	if briefing_slug == "":
		return
	var previous: LeagueSeasonReport = LeagueSeasonReport.active
	if previous != null:
		previous.close()
	LeagueSeasonReport.active = null
	season = LeagueSeasonReport.open(briefing_slug)
	assert_not_null(season, "the briefing season could not reopen")
func _fixture() -> Dictionary:
	var rows := season.record.fixtures.all(-1, "PL")
	var table := season.record.standings.table("PL")
	var pos := {}
	for i in range(table.size()):
		pos[str((table[i] as Dictionary)["club_id"])] = i + 1
	for fx in rows:
		var hp := int(pos.get(str(fx["home_club_id"]), 0))
		var ap := int(pos.get(str(fx["away_club_id"]), 0))
		if hp > 4 and hp <= 15 and ap > 4 and ap <= 15:
			return fx
	return rows[0] if not rows.is_empty() else {}
func _pending_fixture() -> Dictionary:
	for fx in season.record.fixtures.all():
		if str(fx["status"]) != "played":
			return fx
	return {}
func test_the_briefing_carries_the_preferred_and_chosen_shape() -> void:
	var fx := _fixture()
	var view := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	for key in ["home", "away"]:
		var preferred := str(view[key + "_preferred"])
		var chosen := str(view[key + "_formation"])
		assert_true(Formations.is_catalogue(preferred), "%s preferred is off the catalogue" % key)
		assert_true(Formations.is_catalogue(chosen), "%s chosen is off the catalogue" % key)
		assert_eq(chosen, str((view[key] as Dictionary).get("formation", "")),
			"%s briefing chose a shape the club row does not carry" % key)
		assert_eq(str(view[key + "_xi"][0].get("shirt", 0)), "1",
			"%s XI lost its shirt index" % key)
func test_the_briefing_shape_is_the_shape_the_engine_fields() -> void:
	var fx := _fixture()
	var view := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	for t in range(2):
		var key := "home" if t == 0 else "away"
		var team: Dictionary = view[key]
		var club_id := str(team.get("id", ""))
		assert_eq(str(view[key + "_formation"]), str(team.get("formation", "")),
			"the %s briefing shape is not the shape the engine reads from the club row" % key)
		assert_eq(str(Tactics.from_team(team, ManagerData.profile(club_id)).formation),
			str(view[key + "_formation"]),
			"the %s live tactics lost the chosen shape" % key)
func test_a_cup_briefing_reads_its_own_chosen_shape_not_the_league_row() -> void:
	var cup_season := _uefa("Cup Shape")
	var leg := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-1';")
	assert_false(leg.is_empty(), "the UCL Q1 tie has no first leg")
	var home := str(leg["home_club_id"])
	var away := str(leg["away_club_id"])
	var competition_id := str(leg.get("competition_id", ""))
	var stage := str(leg.get("stage", ""))
	var league_shape := str(TeamData.get_team(home).get("formation", ""))
	var choice := LineupSelection.choose(TeamData.get_team(home), competition_id, stage)
	if str(choice["chosen"]) != league_shape:
		PLDatabase.execute("UPDATE club SET formation = ? WHERE id = ?;", [league_shape, home])
		PLDatabase.invalidate_caches()
		var pre := PreMatchModel.build(home, away, leg, cup_season)
		assert_eq(str(pre["home_formation"]), str(choice["chosen"]),
			"the cup briefing read the league row instead of its own chosen shape")
	assert_true(LineupSelection.apply(home, competition_id, stage), "the cup XI was not applied")
	PLDatabase.invalidate_caches()
	var view := PreMatchModel.build(home, away, leg, cup_season)
	assert_eq(str(view["home_formation"]),
		str(Tactics.from_team(TeamData.get_team(home), ManagerData.profile(home)).formation),
		"the cup briefing shape is not the shape the engine kicks off in")
	cup_season.close()
	_reopen_briefing()
func test_a_league_briefing_reads_the_fixture_and_the_season() -> void:
	var fx := _fixture()
	var view := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	assert_false(view.is_empty(), "the briefing came back empty")
	assert_eq((view["home_xi"] as Array).size(), 11, "the home XI is not eleven")
	assert_eq((view["away_xi"] as Array).size(), 11, "the away XI is not eleven")
	assert_eq(str(view["kick"]), "CONTINUE", "a league watch does not say CONTINUE")
	assert_false(bool(view.get("skip", false)), "a fixture with no watch offered SKIP")
	assert_true(str(view["caption"]).begins_with("PREMIER LEAGUE"), "the caption lost the competition")
	assert_true(str(view["date_label"]) != "", "the briefing has no date")
	assert_true(str((view["home_quote"] as Dictionary).get("line", "")) != "", "no home quote")
	assert_true(str((view["news"] as Dictionary).get("line", "")) != "", "no desk blurb")
	assert_true(str(view["home_captain"]) != "", "no captain was marked")
func test_a_briefing_with_unset_interest_stores_reads_empty_lists() -> void:
	var fx := _fixture()
	var record: LeagueRecord = season.record
	var interest: LeagueInterest = record.interest
	var player_interest: LeaguePlayerInterest = record.player_interest
	record.interest = null
	record.player_interest = null
	var view := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	record.interest = interest
	record.player_interest = player_interest
	assert_eq((view.get("followed_clubs", []) as Array).size(), 0,
		"a briefing without an interest store followed a club")
	assert_eq((view.get("starred_players", []) as Array).size(), 0,
		"a briefing without a player store starred a player")
func test_a_single_match_briefing_says_kick_off_and_has_no_absences() -> void:
	var view := PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_eq(str(view["kick"]), "KICK OFF", "a single match does not say KICK OFF")
	assert_false(bool(view.get("skip", false)), "a single match offered SKIP")
	assert_eq(str(view["caption"]), MatchBilling.FRIENDLY_CAPTION,
		"a single match is not a league fixture")
	assert_eq((view["home_absences"] as Array).size(), 0, "a friendly has season absences")
	assert_eq(str(view["date_label"]), "", "a friendly carries a league date")
func test_the_briefing_names_who_is_out_and_drops_them_from_the_xi() -> void:
	var club := str(_fixture()["home_club_id"])
	var player: Dictionary = TeamData.get_team(club)["starters"][0]
	var id := str(player["id"])
	SeasonAvailability.suspend(id, club, 2, "red", "2026-08-15")
	var view := PreMatchModel.build(club, "ENG-MCI1", _fixture(), season)
	var absences: Array = view["home_absences"]
	assert_eq(absences.size(), 1, "the briefing did not list the suspension")
	assert_eq(str((absences[0] as Dictionary)["label"]), "2 MATCHES", "the ban reads wrong")
	for p in view["home_xi"]:
		assert_ne(str(p["id"]), id, "a suspended player was named in the XI")
	PLDatabase.execute("DELETE FROM league_absence;")
func test_the_quotes_and_blurb_are_seeded_from_the_fixture() -> void:
	var fx := _fixture()
	var one := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	var two := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	assert_eq(str((one["home_quote"] as Dictionary)["line"]), str((two["home_quote"] as Dictionary)["line"]),
		"the same fixture read two different quotes")
	assert_eq(str((one["news"] as Dictionary)["line"]), str((two["news"] as Dictionary)["line"]),
		"the same fixture read two different blurbs")
func test_a_derby_reads_as_one() -> void:
	assert_true(PreMatchCopy.derby("ENG-MUN1", "ENG-MCI1"), "a derby is not recognised")
	assert_true(PreMatchCopy.derby("ENG-MCI1", "ENG-MUN1"), "the derby depends on the order")
	assert_true(PreMatchCopy.derby("ENG-MUN1", "ENG-LIV1"), "the shared catalogue lost the North-West derby")
	var ctx := {"derby": true, "matchday": 4, "home_position": 2, "away_position": 3}
	var news := PreMatchCopy.news(11, TeamData.get_team("ENG-MUN1"), TeamData.get_team("ENG-MCI1"), ctx)
	assert_eq(str(news["title"]), "DERBY DAY", "a derby blurb does not say derby")
func test_every_quote_pack_can_be_reached() -> void:
	var home := TeamData.get_team("ENG-MUN1")
	var away := TeamData.get_team("ENG-MCI1")
	var derby := PreMatchCopy.quote(3, home, away, {"derby": true, "form": "WWWWW", "position": 1})
	assert_true(str(derby["line"]) != "", "a derby quote is empty")
	var good := PreMatchCopy.quote(3, home, away, {"form": "WWWDW", "position": 2})
	assert_true(_in_pack(PreMatchCopy.FORM_GOOD_LINES, str(good["line"]), "{wins}", "4"),
		"a winning run did not read as form")
	var poor := PreMatchCopy.quote(3, home, away, {"form": "LLDLL", "position": 8})
	assert_true(_in_pack(PreMatchCopy.FORM_POOR_LINES, str(poor["line"]), "", ""),
		"a losing run did not read as a bad run")
	var pressure := PreMatchCopy.quote(3, home, away, {"form": "WDDWD", "position": 18})
	assert_true(_in_pack(PreMatchCopy.PRESSURE_LINES, str(pressure["line"]), "{position}", "18"),
		"table pressure did not name the place")
	var plain := PreMatchCopy.quote(3, home, away, {"form": "WDDWD", "position": 7})
	assert_true(_in_pack(PreMatchCopy.PLAIN_LINES, str(plain["line"]), "{opponent}", str(away["name"])),
		"the plain quote is empty")
	assert_eq(str(good["by"]), str(home["manager"]).to_upper(), "the quote is not the manager's")
func _in_pack(pack: Array, line: String, placeholder: String, value: String) -> bool:
	for template in pack:
		var filled := str(template) if placeholder == "" else str(template).replace(placeholder, value)
		if filled == line:
			return true
	return false
func test_every_blurb_pack_can_be_reached() -> void:
	var home := TeamData.get_team("ENG-MUN1")
	var away := TeamData.get_team("ENG-MCI1")
	var top := PreMatchCopy.news(1, home, away, {"home_position": 2, "away_position": 3, "matchday": 9})
	assert_eq(str(top["title"]), "TITLE RACE", "a top-four meeting is not a title-race blurb")
	var bottom := PreMatchCopy.news(1, home, away, {"home_position": 17, "away_position": 19})
	assert_eq(str(bottom["title"]), "SURVIVAL WATCH", "a relegation meeting is not survival watch")
	var plain := PreMatchCopy.news(1, home, away, {"home_position": 9, "away_position": 11, "matchday": 12})
	assert_eq(str(plain["title"]), "MATCHDAY BRIEFING", "an ordinary game is not a briefing")
	assert_true(str(plain["line"]).contains("matchday 12"), "the blurb lost its matchday")
func test_the_doors_lay_out_inside_the_window() -> void:
	var screen := PreMatchScreen.new()
	screen.setup(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null))
	screen.view["skip"] = true
	for vp in [Vector2(1280.0, 720.0), Vector2(390.0, 780.0), Vector2(1024.0, 600.0)]:
		var rects := screen.layout(vp)
		var buttons: Array = rects["buttons"]
		assert_eq(buttons.size(), 3, "the briefing is missing a door")
		for b in buttons:
			var r: Rect2 = b["rect"]
			assert_gte(r.position.x, 0.0, "a door left the window")
			assert_lte(r.end.x, vp.x + 0.01, "a door ran past the right edge")
			assert_lte(r.end.y, vp.y + 0.01, "a door ran past the bottom edge")
		var kick: Rect2 = (buttons[2] as Dictionary)["rect"]
		var skip: Rect2 = (buttons[1] as Dictionary)["rect"]
		assert_false(kick.intersects(skip), "CONTINUE and SKIP overlap")
		assert_almost_eq(skip.end.x + 12.0, kick.position.x, 0.01,
			"SKIP left no gutter before CONTINUE")
		var pitch: Rect2 = rects["home_pitch"]
		assert_gt(pitch.size.y, 40.0, "the pitch has no room on a small window")
		assert_lte(pitch.end.y, (rects["home_out"] as Rect2).position.y,
			"the pitch runs into the OUT list")
		assert_lte((rects["home_out"] as Rect2).end.y, (rects["home_quote"] as Rect2).position.y,
			"the OUT list runs into the quote")
		assert_lte((rects["home_quote"] as Rect2).end.y, (rects["news"] as Rect2).position.y,
			"the quote runs into the news strip")
	screen.free()
func test_a_press_reaches_its_door() -> void:
	var screen := PreMatchScreen.new()
	screen.setup(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null))
	screen.visible = true
	screen.size = Vector2(1280.0, 720.0)
	var rects := screen.layout(Vector2(1280.0, 720.0))
	for b in rects["buttons"]:
		var r: Rect2 = b["rect"]
		assert_eq(screen.button_at(r.get_center()), str(b["id"]), "a door is not under its own centre")
	assert_eq(screen.button_at(Vector2(4.0, 4.0)), "", "empty space answered a press")
	screen.free()
func test_skip_settles_the_watch_as_auto_once_and_clears_it() -> void:
	var rows: Array = []
	for fx in season.record.fixtures.all():
		if str(fx["status"]) != "played":
			rows.append(fx)
	assert_gte(rows.size(), 2, "the season has too few fixtures to settle")
	var held: Dictionary = rows[0]
	var other: Dictionary = rows[1]
	var fixture_id := str(held["id"])
	var other_id := str(other["id"])
	assert_true(season.set_watch(fixture_id, true), "the held fixture did not take a WATCH")
	season.set_watch(other_id, true)
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	var host := LeagueHost.new()
	host.attach(game)
	host.season = season
	var watch: Dictionary = season.start_watch(fixture_id)
	assert_false(watch.is_empty(), "the watch did not start")
	host.watch.on_match_requested(str(held["home_club_id"]), str(held["away_club_id"]),
		fixture_id)
	assert_true(bool(game.prematch.asked.get("skip", false)), "a watch briefing offered no SKIP")
	assert_true(game.prematch.skip.is_valid(), "the watch briefing wired no SKIP door")
	game.prematch.skip.call()
	var settled := season.record.fixtures.one(fixture_id)
	assert_eq(str(settled["status"]), "played", "SKIP did not record the fixture")
	assert_eq(season.watching_fixture, "", "SKIP left the season waiting for the fixture")
	assert_true(season.captured.is_empty(), "SKIP left captured clips behind")
	assert_false(game.match_started, "SKIP started the broadcast")
	assert_null(host.watch.engine, "SKIP started the match engine")
	assert_ne(str(season.record.fixtures.one(other_id)["status"]), "played",
		"SKIP settled another Watch fixture")
	var score := [int(settled["home_goals"]), int(settled["away_goals"])]
	host.watch.briefing = {"fixture": fixture_id}
	game.prematch.skip.call()
	var again := season.record.fixtures.one(fixture_id)
	assert_eq([int(again["home_goals"]), int(again["away_goals"])], score,
		"a second SKIP settled the fixture twice")
	season.watching_fixture = fixture_id
	assert_true(LeagueSeasonWatch.settle_as_auto(season, fixture_id).is_empty(),
		"a played fixture answered a SKIP again")
	assert_eq(season.watching_fixture, fixture_id, "a played fixture cleared the caller's watch")
	season.watching_fixture = ""
	game.free()
func test_skip_from_a_results_roundup_lands_on_todays_fixtures() -> void:
	var rows: Array = []
	for fx in season.record.fixtures.all():
		if str(fx["status"]) != "played":
			rows.append(fx)
	assert_gte(rows.size(), 2, "the season has too few pending fixtures to land a hub")
	var held: Dictionary = rows[0]
	var other: Dictionary = rows[1]
	var fixture_id := str(held["id"])
	var other_id := str(other["id"])
	season.set_watch(fixture_id, true)
	season.set_watch(other_id, true)
	var before := str(season.save.current_date())
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	var host := StubWatchHost.new()
	host.game = game
	host.season = season
	host.screen = StubLandingScreen.new()
	var watch := LeagueWatch.new(host)
	var started: Dictionary = season.start_watch(fixture_id)
	assert_false(started.is_empty(), "the watch did not start")
	watch.on_match_requested(str(held["home_club_id"]), str(held["away_club_id"]),
		fixture_id)
	game.prematch.skip.call()
	assert_eq(host.screen.pages.landed, 1,
		"SKIP did not ask the pages to land on Today's Fixtures")
	assert_eq(host.screen.refreshed, 0, "SKIP refreshed the stale sheet instead of the hub")
	assert_eq(str(season.save.current_date()), before, "SKIP moved the clock")
	assert_eq(str(season.record.fixtures.one(fixture_id)["status"]), "played",
		"SKIP did not settle the briefed fixture")
	assert_eq(season.watching_fixture, "", "SKIP left the season waiting for the fixture")
	assert_ne(str(season.record.fixtures.one(other_id)["status"]), "played",
		"SKIP settled another Watch fixture")
	game.free()
func test_back_from_a_results_roundup_lands_on_todays_fixtures() -> void:
	var fx := _pending_fixture()
	assert_false(fx.is_empty(), "the season has no pending fixture to brief")
	var fixture_id := str(fx["id"])
	season.set_watch(fixture_id, true)
	var before := str(season.save.current_date())
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	var host := StubWatchHost.new()
	host.game = game
	host.season = season
	host.screen = StubLandingScreen.new()
	var watch := LeagueWatch.new(host)
	var started: Dictionary = season.start_watch(fixture_id)
	assert_false(started.is_empty(), "the watch did not start")
	watch.on_match_requested(str(fx["home_club_id"]), str(fx["away_club_id"]), fixture_id)
	game.prematch.back.call()
	assert_eq(host.screen.pages.landed, 1,
		"BACK did not ask the pages to land on Today's Fixtures")
	assert_eq(host.screen.refreshed, 0, "BACK refreshed the stale sheet instead of the hub")
	assert_eq(str(season.record.fixtures.one(fixture_id)["status"]), "pending",
		"BACK settled the briefed fixture")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"BACK cleared the WATCH flag")
	assert_eq(season.watching_fixture, "", "BACK left the season waiting for the fixture")
	assert_eq(str(season.save.current_date()), before, "BACK moved the clock")
	game.free()
func test_the_briefing_never_advances_itself() -> void:
	var screen := PreMatchScreen.new()
	screen.setup({"skip": true, "kick": "CONTINUE"})
	var kicked := [0]
	screen.kick_off.connect(func(): kicked[0] += 1)
	screen._process(40.0)
	assert_eq(kicked[0], 0, "the briefing advanced on its own")
	assert_false(screen.key(KEY_ENTER) == false, "ENTER was not taken")
	assert_eq(kicked[0], 1, "ENTER did not start the match")
	screen.free()
func test_back_leaves_without_starting() -> void:
	var screen := PreMatchScreen.new()
	screen.setup({"skip": true, "kick": "CONTINUE"})
	var left := [0]
	screen.cancelled.connect(func(): left[0] += 1)
	assert_true(screen.key(KEY_ESCAPE), "ESC was not taken")
	assert_eq(left[0], 1, "ESC did not leave the briefing")
	screen.click("back")
	assert_eq(left[0], 2, "BACK did not leave the briefing")
	screen.free()
func test_the_short_name_is_the_last_word() -> void:
	assert_eq(PreMatchPitch.short_name("Bruno Fernandes"), "FERNANDES", "the pitch name is not the last word")
	assert_eq(PreMatchPitch.short_name("Rasmus"), "RASMUS", "a one-word name was cut")
func test_the_picker_asks_for_a_decided_match_only_when_chosen() -> void:
	var picker = load("res://scripts/ui/team_select.gd").new()
	assert_eq(str(picker.winner_mode), "draw", "a friendly does not default to a draw")
	var mode_ids: Array = []
	for spec in LeagueChromePicker.winner_rects(Vector2(1280, 720), 500.0):
		mode_ids.append(str(spec["id"]))
		assert_gt((spec["rect"] as Rect2).position.y, 500.0,
			"the winner control covers the club cards")
	assert_eq(mode_ids, ["draw", "extra"], "the winner control is missing a mode")
	picker.click("win:extra")
	assert_eq(str(picker.winner_mode), "extra", "the picker did not take extra time")
	picker.click("win:draw")
	assert_eq(str(picker.winner_mode), "draw", "the picker did not go back to a draw")

	for vp in [Vector2(411, 780), Vector2(914, 411)]:
		var last: Rect2 = LeagueChromePicker.winner_rects(vp, vp.y * 0.30)[1]["rect"]
		assert_lte(last.end.x, vp.x - 8.0, "the winner control runs off the sheet")
		assert_lte(last.end.y, vp.y - 128.0, "the winner control reaches into the doors")
func test_a_phone_picker_lays_its_chips_and_pills_for_a_finger() -> void:
	var rows: int = 1 + ActiveCompetitions.active().size()
	for vp in [Vector2(914, 411), Vector2(640, 360), Vector2(411, 914)]:
		var chips: Array = LeagueChromePicker.picker_chip_rects(vp, rows, true)
		assert_eq(chips.size(), rows, "the phone chip row lost a competition at %s" % vp)
		for i in range(chips.size()):
			var r: Rect2 = chips[i]
			assert_gte(r.size.y, UiTokens.TAP_H, "a phone chip is under a finger at %s" % vp)
			if i > 0:
				assert_gte(r.position.x, (chips[i - 1] as Rect2).end.x,
					"two phone chips overlap at %s" % vp)
		var head: Dictionary = LeagueChromePicker.picker_header(vp, true)
		var band: Rect2 = LeagueChromePicker.picker_chips_band(vp, true)
		assert_gt(band.position.y, float(head["wordmark_y"]) + 6.0,
			"the phone chips sit on the wordmark at %s" % vp)
		var back := Rect2(24.0, 12.0, 116.0, 44.0)
		var league := Rect2(vp.x - 24.0 - 138.0, 12.0, 138.0, 44.0)
		assert_false(band.intersects(back), "the MENU door covers the phone chips at %s" % vp)
		assert_false(band.intersects(league), "the LEAGUE door covers the phone chips at %s" % vp)
		var plan := LeagueChromePicker.picker_plan(vp, true, "1162 CLUBS · 62 COMPETITIONS",
			true, true)
		var cards: Array = plan["cards"]
		assert_lt(band.end.y, (cards[0] as Rect2).position.y,
			"the phone chips reach the club cards at %s" % vp)
		var pills: Array = plan["winner_specs"]
		var doors: Array = plan["door_specs"]
		var floor_y: float = plan["floor"]
		for spec in pills + doors:
			var r: Rect2 = spec["rect"]
			assert_gte(r.size.y, UiTokens.TAP_H,
				"the %s control is under a finger at %s" % [spec["id"], vp])
			assert_lte(r.end.y, floor_y + 0.01,
				"the %s control entered the reserved band at %s" % [spec["id"], vp])
		for pill in pills:
			for door in doors:
				assert_false((pill["rect"] as Rect2).intersects(door["rect"] as Rect2),
					"the %s door sits on the %s pill at %s" % [door["id"], pill["id"], vp])
		for spec in plan["arrow_specs"]:
			var a: Rect2 = spec["rect"]
			assert_gte(a.size.y, UiTokens.TAP_H, "an arrow is under a finger at %s" % vp)
			assert_gte(a.position.x, -0.01, "the %s arrow starts off-screen at %s" % [spec["id"], vp])
			assert_lte(a.end.x, vp.x + 0.01, "the %s arrow runs off-screen at %s" % [spec["id"], vp])
func test_the_picker_doors_never_cover_the_winner_control() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 800), Vector2(1024, 600),
			Vector2(913, 411), Vector2(800, 480), Vector2(640, 360), Vector2(640, 300),
			Vector2(411, 914), Vector2(375, 812)]:
		var card_bottom: float = vp.y * 0.42
		var chips: Array = LeagueChromePicker.winner_rects(vp, card_bottom)
		var doors: Array = LeagueChromePicker.picker_doors(vp, card_bottom)
		assert_eq(doors.size(), 2, "the picker lost a door at %s" % vp)
		for chip in chips:
			for door in doors:
				assert_false((chip["rect"] as Rect2).intersects(door["rect"] as Rect2),
					"%s sits under the %s door at %s" % [chip["id"], door["id"], vp])
		for door in doors:
			var r: Rect2 = door["rect"]
			assert_gte(r.size.y, 50.0, "a picker door shrank to fit at %s" % vp)
			assert_gte(r.position.y, LeagueChromePicker.winner_bottom(card_bottom),
				"a picker door rose into the control at %s" % vp)
			assert_lte(r.end.x, vp.x, "a picker door runs off the sheet at %s" % vp)
func test_the_picker_chips_never_cut_through_the_heading() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1096, 493),
			Vector2(914, 411), Vector2(640, 360), Vector2(411, 914)]:
		var head: Dictionary = LeagueChromePicker.picker_header(vp)
		var band: Rect2 = LeagueChromePicker.picker_chips_band(vp)
		var bold: FontFile = load("res://fonts/BarlowCondensed-SemiBold.ttf")

		if bool(head["title"]):
			var variation := &"TypeHeadline" if str(head["title_size"]) == "headline" \
				else &"TypeHero"
			var size: int = UiTheme.font_size(variation)
			var ink_h: float = bold.get_ascent(size) - bold.get_ascent(size) * 0.28
			var title_rect := Rect2(0.0, float(head["title_y"]) - ink_h, vp.x, ink_h)
			assert_false(title_rect.intersects(band),
				"the SELECT FIXTURE heading shares a band with the chips at %s" % vp)

		assert_gt(band.position.y, float(head["wordmark_y"]) + 6.0,
			"the chips sit on the wordmark at %s" % vp)
		var card_top: float = vp.y * 0.42 - minf(vp.y * 0.32, 250.0) * 0.5
		assert_lt(band.end.y, card_top, "the chips reach the club cards at %s" % vp)
		assert_eq(band.size.y, LeagueChromePicker.PICKER_CHIP_H, "the chip band changed height at %s" % vp)
func test_every_painted_chip_answers_a_press() -> void:
	for vp in [Vector2(1600, 900), Vector2(1096, 493), Vector2(914, 411), Vector2(640, 360)]:
		var rows: int = 1 + ActiveCompetitions.active().size()
		var rects: Array = LeagueChromePicker.picker_chip_rects(vp, rows)
		assert_eq(rects.size(), rows, "the chip row lost a competition at %s" % vp)
		var band: Rect2 = LeagueChromePicker.picker_chips_band(vp)
		for i in range(rects.size()):
			var r: Rect2 = rects[i]
			assert_gte(r.position.y, band.position.y - 0.5, "a chip rose out of its band at %s" % vp)
			assert_lte(r.end.y, band.end.y + 0.5, "a chip fell out of its band at %s" % vp)
			assert_gte(r.size.x, 40.0, "a chip shrank below a readable width at %s" % vp)
			assert_lte(r.end.x, vp.x - 24.0 + 0.5, "a chip ran off the sheet at %s" % vp)
			if i > 0:
				assert_gte(r.position.x, (rects[i - 1] as Rect2).end.x,
					"two chips overlap, so one press answers two doors at %s" % vp)
func test_a_crowded_chip_strip_pages_inside_the_sheet() -> void:
	var rows := 70
	for spec in [[Vector2(1600, 900), false], [Vector2(914, 411), true], [Vector2(411, 914), true],
			[Vector2(640, 360), false]]:
		var vp: Vector2 = spec[0]
		var touch: bool = spec[1]
		var page := LeagueChromePicker.picker_chip_page(vp, rows)
		assert_lt(page, rows, "seventy chips fit one row at %s" % vp)
		assert_gte(page, 1, "the strip shows no chip at %s" % vp)
		var steps: Array = LeagueChromePicker.picker_step_rects(vp, touch)
		var band: Rect2 = LeagueChromePicker.picker_chips_band(vp, touch)
		for step in steps:
			assert_true(band.encloses(step as Rect2), "a step door left the strip at %s" % vp)
			if touch:
				assert_gte((step as Rect2).size.y, UiTokens.TAP_H, "a step door is under a finger at %s" % vp)
		var seen := {}
		var first := 0
		while true:
			var rects: Array = LeagueChromePicker.picker_chip_rects(vp, rows, touch, first)
			assert_eq(rects.size(), rows, "the strip lost a competition at %s" % vp)
			var shown: Array = []
			for i in range(rects.size()):
				var r: Rect2 = rects[i]
				if r.size.x <= 0.0:
					continue
				seen[i] = true
				shown.append(r)
				assert_gte(r.size.x, LeagueChromePicker.PICKER_PAGE_MIN_W - 0.5,
					"a paged chip is too narrow to read at %s" % vp)
				assert_gte(r.position.x, (steps[0] as Rect2).end.x, "a chip slid under ‹ at %s" % vp)
				assert_lte(r.end.x, (steps[1] as Rect2).position.x, "a chip slid under › at %s" % vp)
				assert_lte(r.end.x, vp.x - 24.0 + 0.5, "a chip ran off the sheet at %s" % vp)
			assert_eq(shown.size(), mini(page, rows - first), "a page lost a chip at %s" % vp)
			for i in range(1, shown.size()):
				assert_gte((shown[i] as Rect2).position.x, (shown[i - 1] as Rect2).end.x,
					"two paged chips overlap at %s" % vp)
			var next := LeagueChromePicker.picker_chip_first(first + page, page, rows)
			if next == first:
				break
			first = next
		assert_eq(seen.size(), rows, "paging never reached every competition at %s" % vp)


func test_the_chip_window_follows_the_picked_competition() -> void:
	assert_eq(LeagueChromePicker.picker_chip_first(0, 10, 70, 25), 16, "a later pick stayed off the page")
	assert_eq(LeagueChromePicker.picker_chip_first(40, 10, 70, 3), 3, "an earlier pick stayed off the page")
	assert_eq(LeagueChromePicker.picker_chip_first(12, 10, 70, 15), 12, "a visible pick moved the page")
	assert_eq(LeagueChromePicker.picker_chip_first(90, 10, 70), 60, "the page ran past the last chip")
	assert_eq(LeagueChromePicker.picker_chip_first(-5, 10, 70), 0, "the page ran before the first chip")
	assert_eq(LeagueChromePicker.picker_chip_first(3, 10, 4), 0, "a short strip kept an offset")


func test_the_picker_hands_a_decided_match_to_the_engine() -> void:
	var game := StubGame.new()
	game.selector = StubSelector.new()
	game.selector.winner_mode = "extra"
	game.engine = StubEngine.new()
	FixtureSheet.new(game).start("ENG-MUN1", "ENG-MCI1")
	assert_true(game.engine.requires_winner, "the picker did not ask the engine for a winner")
	game.selector.winner_mode = "draw"
	game.engine = StubEngine.new()
	FixtureSheet.new(game).start("ENG-MUN1", "ENG-MCI1")
	assert_false(game.engine.requires_winner, "a friendly was forced to a winner")
	game.free()
class StubEngine extends RefCounted:
	var requires_winner := false
func test_the_picker_confirms_into_the_briefing_and_back_reopens_it() -> void:
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	game.selector = StubSelector.new()
	var sheet := FixtureSheet.new(game)
	sheet.confirm("ENG-MUN1", "ENG-MCI1")
	assert_false(game.prematch.asked.is_empty(), "KICK OFF skipped the briefing")
	assert_false(game.match_started, "the match started before the briefing")
	assert_eq(str(game.prematch.asked["kick"]), "KICK OFF", "a single match does not say KICK OFF")

	game.prematch.kick.call()
	assert_true(game.match_started, "the briefing's KICK OFF did not start the match")

	game.match_started = false
	sheet.confirm("ENG-MUN1", "ENG-MCI1")
	game.prematch.back.call()
	assert_false(game.match_started, "BACK from the briefing started the match")

	sheet.reopen()
	assert_true(game.select_open, "the picker did not come back")
	sheet.start("ENG-MUN1", "ENG-MCI1")
	assert_true(game.match_started, "the picker's start did not start the match")
	assert_false(game.select_open, "the picker stayed open over a match")
	game.free()
func test_a_league_watch_opens_the_briefing_first() -> void:
	var fx := _pending_fixture()
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	var host := LeagueHost.new()
	host.attach(game)
	host.season = season
	var held := str(fx["id"])
	season.set_watch(held, true)
	season.advance()
	season.start_watch(held)
	host.watch.on_match_requested(str(fx["home_club_id"]), str(fx["away_club_id"]), held)
	assert_false(game.prematch.asked.is_empty(), "a league watch skipped the briefing")
	assert_eq(str(game.prematch.asked["kick"]), "CONTINUE", "a league watch does not say CONTINUE")
	assert_true(bool(game.prematch.asked.get("skip", false)), "a league watch offered no SKIP")
	assert_false(game.match_started, "the watched match started before the briefing")
	game.prematch.back.call()
	assert_eq(season.watching_fixture, "", "BACK left the season waiting for the fixture")
	assert_false(game.match_started, "BACK started the watched match")
	season.start_watch(held)
	host.watch.on_match_requested(str(fx["home_club_id"]), str(fx["away_club_id"]), held)
	game.prematch.kick.call()
	assert_true(game.match_started, "CONTINUE did not start the watched match")
	game.free()
func test_the_host_shows_and_hides_its_layer() -> void:
	var game := StubGame.new()
	var host := PreMatchHost.new()
	host.attach(game)
	host.build()
	assert_false(host.is_open(), "the briefing opened on its own")
	host.ask(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null), Callable(), Callable())
	assert_true(host.is_open(), "the briefing did not open")
	assert_true(game.paused, "the scene was not paused under the briefing")
	host.close()
	assert_false(host.is_open(), "the briefing did not close")
	assert_false(host.handle_input(InputEventKey.new(), Vector2.ZERO), "a closed briefing took an event")
	game.free()
func test_the_host_runs_one_callback_per_press() -> void:
	var game := StubGame.new()
	var host := PreMatchHost.new()
	host.attach(game)
	host.build()
	var calls := [0, 0, 0]
	var req := PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null)
	host.ask(req, func(): calls[0] += 1, func(): calls[1] += 1, func(): calls[2] += 1)
	host.sync(Transform2D.IDENTITY, 1.5, true)
	assert_eq(host.screen.ui_scale, 1.5, "the host did not hand its scale to the briefing")
	assert_true(host.screen.touch, "the host did not hand touch to the briefing")
	host.screen.click("kick")
	assert_eq(calls[0], 1, "KICK OFF did not run its callback once")
	assert_false(host.is_open(), "the briefing stayed up after a kick")
	host.ask(req, func(): calls[0] += 1, func(): calls[1] += 1, func(): calls[2] += 1)
	host.screen.click("back")
	assert_eq(calls[1], 1, "BACK did not run its callback once")
	assert_eq(calls[0], 1, "BACK ran the kick callback")
	req["skip"] = true
	host.ask(req, func(): calls[0] += 1, func(): calls[1] += 1, func(): calls[2] += 1)
	host.screen.click("skip")
	assert_eq(calls[2], 1, "SKIP did not run its callback once")
	assert_false(host.is_open(), "the briefing stayed up after a SKIP")
	assert_eq(calls[1], 1, "SKIP ran the back callback")
	game.free()
func _event_key(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev
func _event_motion(at: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	return ev
func _event_click(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	return ev
func test_the_host_answers_mouse_and_keys_while_open() -> void:
	var game := StubGame.new()
	var host := PreMatchHost.new()
	host.attach(game)
	host.build()
	var calls := [0, 0]
	host.ask(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null),
		func(): calls[0] += 1, func(): calls[1] += 1)
	assert_true(host.handle_input(_event_motion(Vector2(10.0, 10.0)), Vector2(10.0, 10.0)),
		"the briefing did not take a hover")
	assert_false(host.screen.key(KEY_S), "S was taken by a friendly briefing")
	assert_true(host.handle_input(_event_key(KEY_ESCAPE), Vector2.ZERO), "the briefing did not take ESC")
	assert_eq(calls[1], 1, "ESC did not leave the briefing")
	host.ask(PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null),
		func(): calls[0] += 1, func(): calls[1] += 1)
	host.screen.layout(host.screen.design_vp())
	var kick: Rect2 = host.screen.rect_for("kick")
	host.handle_input(_event_click(kick.get_center(), true), kick.get_center())
	host.handle_input(_event_click(kick.get_center(), false), kick.get_center())
	assert_eq(calls[0], 1, "a tap on CONTINUE did not start the match")

	var kicked := [0]
	host.ask({}, func(): kicked[0] += 1, Callable())
	assert_eq(kicked[0], 1, "an empty briefing did not hand straight over")
	assert_false(host.is_open(), "an empty briefing stayed up")
	game.free()
func test_the_briefing_reads_form_and_places_once_results_are_in() -> void:
	var played: Dictionary = {}
	for fx in season.record.fixtures.all(-1, "PL"):
		if str(fx["status"]) != "played":
			played = fx
			break
	assert_false(played.is_empty(), "no fixture was available to play")
	LeagueSeasonSim.fixture(season, played)
	played = season.record.fixtures.one(str(played["id"]))
	assert_eq(str(played.get("status", "")), "played", "the fixture did not settle")
	var view := PreMatchModel.build(str(played["home_club_id"]), str(played["away_club_id"]), {}, season)
	assert_true(str(view["home_form"]).length() > 0, "the briefing has no form line")
	assert_gte(int(view["home_position"]), 1, "the home place is missing")
	assert_lte(int(view["home_position"]), 20, "the home place is out of the table")
func test_a_table_place_reads_as_a_real_ordinal() -> void:
	var want := {
		1: "1st", 2: "2nd", 3: "3rd", 4: "4th", 9: "9th", 10: "10th",
		11: "11th", 12: "12th", 13: "13th", 14: "14th", 20: "20th",
		21: "21st", 22: "22nd", 23: "23rd", 101: "101st", 111: "111th",
	}
	for n in want:
		assert_eq(PreMatchCopy.place(int(n)), str(want[n]), "%d reads wrong" % int(n))
	assert_eq(PreMatchCopy.place(0), "", "an unplaced club was given a place")


	assert_eq(PreMatchScreen.strip_line({"formation": "4-2-3-1"}, 2, "W D L W W"),
		"PREFERRED 4-2-3-1 · 2ND · W D L W W", "the club strip lost its ordinal place")
	assert_eq(PreMatchScreen.strip_line({"formation": "4-2-3-1"}, 0, ""), "PREFERRED 4-2-3-1",
		"an unplaced club grew a place out of nothing")
	assert_eq(PreMatchScreen.shape_line("4-3-3", "4-1-4-1", 7, ""),
		"PREFERRED 4-3-3 · TODAY 4-1-4-1 · 7TH", "a changed shape lost its TODAY line")
	assert_eq(PreMatchScreen.shape_line("4-3-3", "4-3-3", 7, ""), "PREFERRED 4-3-3 · 7TH",
		"a matching shape repeated itself")
	assert_eq(PreMatchScreen.strip_line({}, 11, ""), "11TH", "a place needs its shape to print")
func test_the_briefing_strip_never_prints_a_hard_coded_suffix() -> void:
	for n in [1, 2, 3, 4, 7]:
		var line := PreMatchScreen.strip_line({"formation": "4-2-3-1"}, n, "")
		assert_false(line.ends_with("TH") and n <= 3, "place %d still reads TH" % n)
	assert_eq(PreMatchScreen.strip_line({"formation": "4-2-3-1"}, 1, ""), "PREFERRED 4-2-3-1 · 1ST",
		"first place did not read 1ST")
	assert_eq(PreMatchScreen.strip_line({"formation": "4-2-3-1"}, 2, ""), "PREFERRED 4-2-3-1 · 2ND",
		"second place did not read 2ND")
func test_a_narrow_strip_drops_the_word_preferred_and_keeps_both_shapes() -> void:
	var bold := UiTheme.bold()
	var wide := bold.get_string_size("PREFERRED 4-3-3 · TODAY 4-1-4-1 · 7TH · W D L W W",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 1.0
	assert_eq(
		PreMatchScreen.strip_fit("4-3-3", "4-1-4-1", 7, "W D L W W", bold, 10, wide),
		"PREFERRED 4-3-3 · TODAY 4-1-4-1 · 7TH · W D L W W",
		"a strip with room turned its back on the full line"
	)
	var narrow := bold.get_string_size("4-3-3 · TODAY 4-1-4-1", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var shown := PreMatchScreen.strip_fit("4-3-3", "4-1-4-1", 7, "W D L W W", bold, 10, narrow)
	assert_eq(shown, "4-3-3 · TODAY 4-1-4-1",
		"a narrow strip lost the word PREFERRED but must keep both shapes")
	assert_false(shown.contains("PREFERRED"), "a narrow strip still printed PREFERRED")
	assert_true(shown.contains("4-3-3") and shown.contains("4-1-4-1"),
		"a narrow strip dropped a shape: %s" % shown)
	var same := PreMatchScreen.strip_fit("4-3-3", "4-3-3", 7, "W D L W W", bold, 10, narrow)
	assert_eq(same, "4-3-3 · 7TH", "a narrow matching strip repeated the shape")
	assert_false(same.contains("TODAY"), "a narrow matching strip grew a TODAY tag")
	assert_lte(bold.get_string_size(same, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, narrow,
		"the narrow strip still runs past its lane")
func test_a_cup_watch_briefing_offers_skip_only_for_its_own_fixture() -> void:
	var cup_season := _uefa("Skip Cup")
	var leg := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-1';")
	assert_false(leg.is_empty(), "the UCL Q1 tie has no first leg")
	var home := str(leg["home_club_id"])
	var away := str(leg["away_club_id"])
	var view := PreMatchModel.build(home, away, leg, cup_season)
	assert_false(bool(view.get("skip", false)), "a cup briefing with no watch offered SKIP")
	cup_season.watching_fixture = str(leg["id"])
	view = PreMatchModel.build(home, away, leg, cup_season)
	assert_true(bool(view.get("skip", false)), "a cup watch briefing offered no SKIP")
	cup_season.watching_fixture = ""
	cup_season.close()
	_reopen_briefing()
func test_a_league_match_names_its_competition_everywhere() -> void:
	var fx := _fixture()
	var view := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season)
	var billing := MatchBilling.new()
	billing.bind_fixture(str(fx["home_club_id"]), fx)
	assert_false(billing.friendly, "a league fixture was billed as a friendly")
	assert_eq(str(view["caption"]), "%s · %s" % [billing.chrome_name(), MatchBilling.matchday_label(int(fx["matchday"]))],
		"the caption does not name the fixture's own competition and round")
	assert_eq(str(view["competition"]), billing.chrome_name(), "the briefing lost its competition")
	var blurb := str((view["news"] as Dictionary).get("line", ""))
	assert_true(blurb.contains(billing.full_name), "the desk blurb does not name the competition")
	assert_false(blurb.to_lower().contains("friendly"), "a league game was called a friendly")
func test_a_single_match_names_one_competition_on_every_surface() -> void:

	var view := PreMatchModel.build("ENG-ARS1", "ENG-CHE1", {}, null)
	assert_eq(str(view["caption"]), MatchBilling.FRIENDLY_CAPTION, "the caption changed shape")
	assert_eq(str(view["competition"]), MatchBilling.FRIENDLY, "the briefing claims a league")
	assert_eq(int(view["matchday"]), 0, "a friendly was given a matchday")
	assert_true(bool(view["friendly"]), "a single match is not marked a friendly")
	var news: Dictionary = view["news"]
	assert_false(str(news.get("line", "")).contains("matchday"), "a friendly's blurb announces a matchday")
	assert_false(str(news.get("line", "")).contains("Premier League"), "a friendly's blurb names a league")
	assert_eq(str(news.get("title", "")), PreMatchCopy.NEWS_TITLE_FRIENDLY,
		"a friendly's blurb is not filed as a friendly")
func test_a_friendly_derby_promises_no_points() -> void:
	var news := PreMatchCopy.news(5, TeamData.get_team("ENG-MUN1"), TeamData.get_team("ENG-MCI1"),
		{"derby": true, "friendly": true})
	assert_eq(str(news["title"]), PreMatchCopy.NEWS_TITLE_DERBY, "a derby lost its title in a friendly")
	assert_false(str(news["line"]).contains("three points"), "a friendly promised league points")
	assert_true(str(news["line"]).contains("friendly"), "a friendly derby does not say friendly")
func test_a_friendly_briefing_speaks_as_a_friendly() -> void:
	var home := TeamData.get_team("ENG-MUN1")
	var away := TeamData.get_team("ENG-MCI1")
	var view := PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null)
	var quote := str((view["home_quote"] as Dictionary).get("line", ""))
	assert_true(quote != "", "a friendly's manager said nothing")
	assert_false(quote.contains("no friendly"), "a friendly's manager denied it is a friendly")
	assert_true(PreMatchCopy.FRIENDLY_LINES.has(quote), "a friendly took a league quote pack")

	var again := PreMatchCopy.quote(3, home, away, {"friendly": true})
	var twice := PreMatchCopy.quote(3, home, away, {"friendly": true})
	assert_eq(str(again["line"]), str(twice["line"]), "a friendly quote is not seeded")
	assert_eq(str(again["by"]), str(home["manager"]).to_upper(), "a friendly quote is not the manager's")
func test_the_scene_binding_is_the_one_answer_every_surface_reads() -> void:
	var game := StubScene.new()
	assert_eq(game.billing.chrome_name(), MatchBilling.FRIENDLY, "the scene started billed as a league")
	MatchBilling.bind_scene(game, "ENG-MUN1", {"matchday": 5})
	assert_eq(game.billing.chrome_name(), "PREMIER LEAGUE", "the league was not bound")
	assert_eq(game.billing.caption(), "PREMIER LEAGUE · GW 5", "the caption lost its round")

	var bare := MatchBilling.bind_scene(null, "ENG-MUN1", {})
	assert_true(bare.friendly, "a bare scene is not a friendly")
	assert_eq(MatchBilling.bind_scene(null, "ENG-MUN1", {"matchday": 2}).matchday, 2,
		"a bare scene dropped its round")
func test_a_league_watch_binds_the_competition_it_plays_in() -> void:
	var fx := _fixture()
	var game := StubScene.new()
	game.prematch = StubPreMatch.new()
	var host := LeagueHost.new()
	host.attach(game)
	host.season = season
	var held := str(fx["id"])
	assert_eq(game.billing.chrome_name(), MatchBilling.FRIENDLY, "the scene started billed as a league")
	host.watch.on_match_requested(str(fx["home_club_id"]), str(fx["away_club_id"]), held)
	assert_false(game.billing.friendly, "a league watch left the match a friendly")
	assert_eq(str(game.prematch.asked["caption"]), game.billing.caption(),
		"the briefing and the scene disagree about the competition")
	assert_eq(str(game.prematch.asked["competition"]), game.billing.chrome_name(),
		"the briefing and the broadcast disagree about the competition")
	game.free()
func test_the_picker_rebinds_the_scene_to_a_friendly() -> void:
	var game := StubScene.new()
	game.prematch = StubPreMatch.new()
	game.selector = StubSelector.new()
	MatchBilling.bind_scene(game, "ENG-MUN1", {"matchday": 7})
	assert_false(game.billing.friendly, "the scene did not start on a league")
	var sheet := FixtureSheet.new(game)
	sheet.confirm("ENG-MUN1", "ENG-MCI1")
	assert_true(game.billing.friendly, "the picker kept the season's competition")
	assert_eq(str(game.prematch.asked["caption"]), MatchBilling.FRIENDLY_CAPTION,
		"the picker's briefing still names a league")
	game.free()
func test_the_picker_footer_names_the_file_s_competition() -> void:
	var picker := load("res://scripts/ui/team_select.gd")
	assert_eq(picker.clubs_line(20, "Premier League"), "20 CLUBS · PREMIER LEAGUE",
		"the picker footer lost its league")
	assert_eq(picker.clubs_line(20, ""), "20 CLUBS",
		"a file with no competition still claimed one")
	assert_eq(picker.clubs_line(18, "La Liga"), "18 CLUBS · LA LIGA",
		"the picker footer is hard-coded to one league")
	assert_eq(picker.clubs_line(20, "Premier League").split(" · ")[0], "20 CLUBS",
		"the count's unit is not the first thing a cut line keeps")
	assert_eq(picker.all_line(1162, 62), "1162 CLUBS · 62 COMPETITIONS",
		"the all-competitions header drifted")
	assert_eq(picker.all_line(20, 1), "20 CLUBS · 1 COMPETITION",
		"the header pluralised a single competition wrong")
	assert_eq(picker.all_line(1, 1), "1 CLUB · 1 COMPETITION",
		"the header pluralised a single club wrong")
	assert_eq(picker.clubs_line(1, "Premier League"), "1 CLUB · PREMIER LEAGUE",
		"a one-club competition lost its singular unit")
	var all_count: int = TeamData.team_ids().size()
	var comp_count: int = ActiveCompetitions.active().size()
	var sheet = picker.new()
	sheet.ids = TeamData.team_ids()
	sheet.league_filter = ""
	assert_eq(sheet.header_line(), picker.all_line(all_count, comp_count),
		"the picker header lost the all-competitions count")
	sheet.league_filter = "PL"
	sheet.ids = TeamData.team_ids("PL")
	assert_eq(sheet.header_line(), "20 CLUBS · PREMIER LEAGUE",
		"the picker header lost the chosen competition")
	sheet.free()


func test_a_phone_picker_caption_keeps_the_unit_when_it_is_cut() -> void:
	var med: FontFile = load("res://fonts/BarlowCondensed-Medium.ttf")
	var picker := load("res://scripts/ui/team_select.gd")
	var names: Array = []
	for row in ActiveCompetitions.active():
		names.append(str(row.get("name", "")))
	var line: String = picker.clubs_line(234, " + ".join(PackedStringArray(names)))
	assert_true(line.begins_with("234 CLUBS · "), "the caption no longer leads with the unit")
	for vp in [Vector2(914, 411), Vector2(640, 360)]:
		var room: float = (vp.x - 24.0 - 138.0 - 16.0) - 156.0
		var fit := LeagueColumns.fit_name(line, med, 10, room)
		assert_true(fit.begins_with("234 CLUBS"),
			"a cut phone caption lost the count's unit at %s: %s" % [vp, fit])
		assert_lte(med.get_string_size(fit, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, room,
			"the cut caption still runs off its lane at %s" % vp)
func test_a_cup_tie_is_captioned_with_its_round_and_leg() -> void:
	var cup_season := _uefa("Cup Caption")
	var leg_one := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-1';")
	var leg_two := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-2';")
	assert_false(leg_one.is_empty(), "the UCL Q1 tie has no first leg")
	var view := PreMatchModel.build(str(leg_one["home_club_id"]),
		str(leg_one["away_club_id"]), leg_one, cup_season)
	var billing := MatchBilling.new()
	billing.bind_fixture(str(leg_one["home_club_id"]), leg_one)
	assert_eq(str(view["caption"]), "CHAMPIONS LEAGUE · Q1 · 1ST LEG",
		"a UEFA first leg is still captioned as a matchday")
	assert_eq(int(view["matchday"]), 1, "the fixture's own matchday was lost")
	assert_eq(str(view["round"]), "first qualifying round, 1st leg",
		"the briefing lost its round")
	assert_false(str((view["news"] as Dictionary).get("line", "")).to_lower().contains("matchday"),
		"the desk blurb still calls a two-legged tie a matchday")
	billing.bind_fixture(str(leg_two["home_club_id"]), leg_two)
	assert_eq(billing.caption(), "CHAMPIONS LEAGUE · Q1 · 2ND LEG",
		"the second leg does not read as the second leg")
	var cup := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage <> '' LIMIT 1;")
	if not cup.is_empty():
		var cup_billing := MatchBilling.new()
		cup_billing.bind_fixture(str(cup["home_club_id"]), cup)
		assert_eq(cup_billing.caption(),
			"%s · %s" % [cup_billing.chrome_name(), cup_billing.round_label()],
			"a domestic cup tie does not name its round")
		assert_false(cup_billing.caption().contains("MATCHDAY"),
			"a domestic cup tie is still captioned as a matchday")
	cup_season.close()
	_reopen_briefing()
func test_a_league_fixture_keeps_its_matchday_caption() -> void:
	var fx := _fixture()
	var billing := MatchBilling.new()
	billing.bind_fixture(str(fx["home_club_id"]), fx)
	assert_eq(billing.round_label(), MatchBilling.matchday_label(int(fx["matchday"])),
		"a league fixture grew a cup round")
	assert_eq(billing.caption(), "%s · %s" % [billing.chrome_name(), MatchBilling.matchday_label(int(fx["matchday"]))],
		"a league fixture lost its matchday caption")
func test_a_single_leg_cup_tie_captions_its_round_without_a_leg() -> void:
	var billing := MatchBilling.new()
	billing.bind_fixture("ENG-MUN1", {"competition_id": "FAC", "stage": "R3",
		"leg": 1, "matchday": 4})
	assert_eq(billing.competition_id, "FAC", "the tie kept the club's league")
	assert_eq(int(billing.legs), 1, "an FA Cup round is not one leg")
	assert_eq(billing.round_label(), "THIRD ROUND", "the single-leg round label changed shape")
	assert_eq(billing.round_prose(), "third round", "the prose round lost its name")
	assert_eq(billing.caption(), "FA CUP · THIRD ROUND", "a single-leg cup tie named a leg")
func test_a_uefa_league_phase_fixture_keeps_its_matchday() -> void:
	var billing := MatchBilling.new()
	billing.bind_fixture("ENG-MUN1", {"competition_id": "UCL",
		"stage": LeagueUefa.LEAGUE_STAGE, "matchday": 3})
	assert_eq(billing.competition_id, "UCL", "the league phase kept the club's league")
	assert_eq(billing.round_label(), "GW 3", "the league phase grew a cup round")
	assert_eq(billing.round_prose(), "", "the league phase grew a prose round")
	assert_eq(billing.caption(), "CHAMPIONS LEAGUE · GW 3",
		"a league-phase fixture lost its matchday")
func test_a_stage_less_fixture_keeps_its_matchday_caption() -> void:
	var billing := MatchBilling.new()
	billing.bind_fixture("ENG-MUN1", {"matchday": 4})
	assert_eq(billing.round_label(), "GW 4", "a stage-less match grew a round")
	assert_eq(billing.round_prose(), "", "a stage-less match grew a prose round")
	assert_eq(billing.caption(), "PREMIER LEAGUE · GW 4",
		"a stage-less fixture lost its matchday")
func test_two_legged_cup_rounds_number_their_legs() -> void:
	var europe := _uefa("Two Leg Caption")
	var leg_two := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE id = 'uefa-UCL-Q1-00-2';")
	assert_false(leg_two.is_empty(), "the UCL Q1 tie has no second leg")
	var billing := MatchBilling.new()
	billing.bind_fixture(str(leg_two["home_club_id"]), leg_two)
	assert_eq(billing.round_label(), "Q1 · 2ND LEG", "a two-legged tie lost its leg number")
	assert_eq(billing.round_prose(), "first qualifying round, 2nd leg",
		"the prose round lost its leg number")
	europe.close()
	_reopen_briefing()
func test_the_leg_ordinal_counts_past_the_teens() -> void:
	assert_eq(MatchBilling._ordinal(1), "1ST", "the first leg is not 1ST")
	assert_eq(MatchBilling._ordinal(2), "2ND", "the second leg is not 2ND")
	assert_eq(MatchBilling._ordinal(3), "3RD", "the third leg is not 3RD")
	assert_eq(MatchBilling._ordinal(11), "11TH", "the eleventh leg is not 11TH")
	assert_eq(MatchBilling._ordinal(12), "12TH", "the twelfth leg is not 12TH")
	assert_eq(MatchBilling._ordinal(21), "21ST", "the twenty-first leg is not 21ST")
func test_the_league_watch_answer_is_the_binding_and_nothing_else() -> void:
	assert_false(MatchBilling.league_watch(null), "a bare scene reads as a league watch")
	var game := StubScene.new()
	assert_false(MatchBilling.league_watch(game), "a fresh scene reads as a league watch")
	MatchBilling.bind_scene(game, "ENG-MUN1", {"matchday": 5})
	assert_true(MatchBilling.league_watch(game), "a fixture-bound scene does not read as a league watch")
	game.billing.bind_friendly("ENG-MUN1", "ENG-MCI1")
	assert_false(MatchBilling.league_watch(game), "a friendly still reads as a league watch")
	assert_false(MatchBilling.league_watch({"paused": false}), "a host with no binding reads as a league watch")
	game.free()
class StubScene extends Node:
	var billing := MatchBilling.new()
	var prematch = null
	var selector = null
	var paused := false
	var select_open := false
	var select_from_menu := false
	var home_id := "ENG-MUN1"
	var away_id := "ENG-MCI1"
	var seeded := 1000
	var match_started := false
	var hud_layer = null
	var sel_layer = null
	var menus = null
	func new_match(seed: int) -> void:
		seeded = seed
		match_started = true
func test_a_short_side_briefing_names_the_forfeit() -> void:
	var fx := _fixture()
	var club := str(fx["away_club_id"])
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY ord;", [club]):
		ids.append(str(row["id"]))
	for i in range(ids.size() - 1, 5, -1):
		PLDatabase.execute("UPDATE player SET club_id = 'ENG-NOPE1' WHERE id = ?;", [ids[i]])
	PLDatabase.invalidate_caches()
	var view := PreMatchModel.build(str(fx["home_club_id"]), club, fx, season)
	assert_true(bool(view.get("away_short", false)), "the short side was not marked")
	assert_true(str(view.get("floor_notice", "")).contains("forfeit"),
		"the briefing did not name the forfeit: %s" % str(view.get("floor_notice", "")))
	for id in ids:
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, str(id)])
	PLDatabase.invalidate_caches()
func test_a_nine_fit_side_briefing_shows_the_short_label() -> void:
	var fx := _fixture()
	var club := str(fx["away_club_id"])
	var team := TeamData.get_team(club)
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	var competition_id := str(fx.get("competition_id", ""))
	var ineligible := LineupEligibility.ineligible(club, competition_id, "")
	var unavailable := SeasonAvailability.unavailable(club, competition_id)
	var eligible: Array = []
	for p in pool:
		var pid := str(p.get("id", ""))
		if pid != "" and not ineligible.has(pid) and not unavailable.has(pid):
			eligible.append(p)
	var keep := {}
	for p in eligible:
		if str(p.get("role", "")) == "GK" and keep.is_empty():
			keep[str(p["id"])] = true
			break
	for p in eligible:
		if keep.size() >= 9:
			break
		if keep.has(str(p.get("id", ""))) or str(p.get("role", "")) == "GK":
			continue
		keep[str(p["id"])] = true
	var moved: Array = []
	for p in pool:
		var id := str(p.get("id", ""))
		if keep.has(id):
			continue
		PLDatabase.execute("UPDATE player SET club_id = 'ENG-NOPE1' WHERE id = ?;", [id])
		moved.append(id)
	PLDatabase.invalidate_caches()
	var view := PreMatchModel.build(str(fx["home_club_id"]), club, fx, season)
	assert_false(bool(view.get("away_short", false)), "a 7-10 side read as a forfeit")
	assert_eq(str(view.get("away_short_label", "")), "SHORT · 9/11",
		"a 7-10 side did not show its short label")
	assert_eq((view["away_xi"] as Array).size(), 9, "a 7-10 side named another XI size")
	for id in moved:
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, str(id)])
	PLDatabase.invalidate_caches()
func test_both_sides_short_reads_as_a_void() -> void:
	var fx := _fixture()
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var kept: Dictionary = {}
	for club in [home, away]:
		var ids: Array = []
		for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY ord;", [club]):
			ids.append(str(row["id"]))
		kept[club] = ids
		for i in range(ids.size() - 1, 5, -1):
			PLDatabase.execute("UPDATE player SET club_id = 'ENG-NOPE1' WHERE id = ?;", [ids[i]])
	PLDatabase.invalidate_caches()
	var view := PreMatchModel.build(home, away, fx, season)
	assert_true(str(view.get("floor_notice", "")).contains("void"),
		"two short sides did not read as a void: %s" % str(view.get("floor_notice", "")))
	for club in kept.keys():
		for id in kept[club]:
			PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [str(club), str(id)])
	PLDatabase.invalidate_caches()
func test_the_briefing_publishes_player_name_zones_and_holds_a_star() -> void:
	var previous = LeagueSeasonReport.active
	LeagueSeasonReport.active = season
	var screen := PreMatchScreen.new()
	add_child(screen)
	var fx := _fixture()
	screen.setup(PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]), fx, season))
	screen.visible = true
	screen.size = Vector2(1280.0, 720.0)
	screen.layout(Vector2(1280.0, 720.0))
	assert_gt(screen.names.zones.size(), 8, "the briefing published too few player names")
	var zone: Dictionary = screen.names.zones[0]
	var at: Vector2 = (zone["rect"] as Rect2).get_center()
	assert_eq(str(screen.names.entity_at(at).get("id", "")), str(zone["id"]),
		"the briefing name zone did not read back")
	screen.interest.press_at(at)
	screen._process(0.5)
	assert_true(screen.interest.is_open(), "a held briefing name opened no card")
	assert_eq(screen.interest.menu.kind, InterestNames.PLAYER, "the briefing card is not a player")
	var player_id := str(zone["id"])
	screen.interest.click(InterestMenu.TOGGLE)
	assert_true(season.record.player_interest.is_starred(player_id),
		"the briefing card did not star the player")
	season.set_player_interest(player_id, false)
	screen.interest.close()
	screen.free()
	LeagueSeasonReport.active = previous
func _narr_invalidate_repo() -> void:
	var script: Script = load("res://scripts/data/" + "pl_repository.gd")
	script.shared().invalidate()
func _narr_fixture(comp: String = "PL", max_matchday: int = 38) -> Dictionary:
	for raw in season.record.fixtures.all(-1, comp):
		var fx: Dictionary = raw
		if str(fx.get("status", "")) == "played":
			continue
		if str(fx.get("stage", "")) != "":
			continue
		if int(fx.get("matchday", 0)) > max_matchday:
			continue
		return fx
	return {}
func _sides(fx: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var cid := str(fx.get("competition_id", ""))
	var stage := str(fx.get("stage", ""))
	var home := TeamData.get_team(str(fx["home_club_id"]))
	var away := TeamData.get_team(str(fx["away_club_id"]))
	var hc := LineupSelection.choose(home, cid, stage)
	var ac := LineupSelection.choose(away, cid, stage)
	var out := {
		"home_xi": hc.get("xi", []), "away_xi": ac.get("xi", []),
		"home_absences": [], "away_absences": [],
		"home_stand_in": "", "away_stand_in": "",
	}
	out.merge(extra, true)
	return out
func _build(fx: Dictionary, sides: Dictionary = {}) -> Dictionary:
	return MatchNarrativeContext.build(str(fx["home_club_id"]),
		str(fx["away_club_id"]), fx, season, sides)
func _narr_priority_ctx() -> Dictionary:
	var players := {
		"p1": {"player_id": "p1", "name": "Striker", "club_id": "H1",
			"club_name": "Home Club", "team_abbr": "HOM", "goals": 9, "assists": 2},
		"p2": {"player_id": "p2", "name": "Rival", "club_id": "A1",
			"club_name": "Away Club", "team_abbr": "AWY", "goals": 9, "assists": 1},
	}
	var ranked := [players["p1"], players["p2"]]
	return {
		"friendly": false,
		"competition_id": "PL", "competition_kind": "league",
		"league": true, "league_stage": true, "knockout": false,
		"stage": "", "final": false, "matchday": 10, "date": "2026-12-20",
		"home_id": "H1", "away_id": "A1",
		"home_name": "Home Club", "away_name": "Away Club",
		"home_abbr": "HOM", "away_abbr": "AWY",
		"home_short": "HOM", "away_short": "AWY",
		"derby": false,
		"table": {
			"rows": [
				{"club_id": "OTH", "club_name": "Other", "club_abbr": "OTH",
					"played": 10, "won": 3, "drawn": 2, "lost": 5, "gf": 10,
					"ga": 10, "points": 11, "position": 1},
				{"club_id": "H1", "club_name": "Home Club", "club_abbr": "HOM",
					"played": 10, "won": 3, "drawn": 0, "lost": 7, "gf": 8,
					"ga": 6, "points": 9, "position": 2},
				{"club_id": "A1", "club_name": "Away Club", "club_abbr": "AWY",
					"played": 10, "won": 3, "drawn": 0, "lost": 7, "gf": 7,
					"ga": 9, "points": 9, "position": 3},
			],
			"by_club": {"OTH": {"position": 1}, "H1": {"position": 2},
				"A1": {"position": 3}},
			"wins_first": false, "competition_id": "PL",
		},
		"home_position": 2, "away_position": 3,
		"win_points": 3, "draw_points": 1, "relegation_places": 3,
		"aggregate": {
			"tie_home": "H1", "tie_away": "A1",
			"tie_home_name": "Home Club", "tie_away_name": "Away Club",
			"tie_home_abbr": "HOM", "tie_away_abbr": "AWY",
			"home_goals": 1, "away_goals": 1, "leg": 2, "legs": 2,
			"level": true, "has_aggregate": true,
			"fixture_home": "H1", "fixture_away": "A1", "final": false,
		},
		"streaks": {"home": {}, "away": {}},
		"pressure": {
			"home": {"club_id": "H1", "club_name": "Home Club", "club_abbr": "HOM",
				"manager": "M. Boss", "band": "under_pressure", "pressure": 0.7,
				"played": 10},
			"away": {"club_id": "A1", "club_name": "Away Club", "club_abbr": "AWY",
				"manager": "A. Other", "band": "secure", "pressure": 0.0,
				"played": 10},
		},
		"scoring": {"players": players, "ranked": ranked, "leader": players["p1"],
			"clear": 0},
		"race_totals": {"HOM|Striker": 9, "AWY|Rival": 9},
		"squad_by_key": {
			"HOM|Striker": {"player_id": "p1", "name": "Striker",
				"team_short": "HOM", "goals": 9, "assists": 2,
				"reunion": {"former_club_id": "A1", "former_club_name": "Away Club",
					"former_club_abbr": "AWY"}},
		},
		"reunion_by_key": {
			"HOM|Striker": {"former_club_id": "A1", "former_club_name": "Away Club",
				"former_club_abbr": "AWY"},
		},
		"discipline": {
			"Striker": {"player_id": "p1", "yellows": 4, "yellow_mark": 0,
				"club_id": "H1", "team_short": "HOM"},
		},
		"cutoffs": [
			{"cards": 5, "stated": 19, "by": 19, "ban": 1, "last": 38},
			{"cards": 10, "stated": 32, "by": 32, "ban": 2, "last": 38},
			{"cards": 15, "stated": 0, "by": 38, "ban": 3, "last": 38},
		],
		"last_matchday": 38, "milestones": [10, 20, 30, 40],
		"home_starters": [], "away_starters": [],
		"news_tag": "", "news_detail": "", "stakes_line": "", "subplots": [],
	}
func _narr_goal_fields(hg: int = 1, ag: int = 0) -> Dictionary:
	return {"player": "Striker", "assist": "", "own_goal": false, "penalty": false,
		"team_short": "HOM", "other_short": "AWY", "home_short": "HOM",
		"away_short": "AWY", "home_goals": hg, "away_goals": ag, "minute": 30}
func _narr_starter(pid: String, name: String, club: String, abbr: String,
		extra: Dictionary = {}) -> Dictionary:
	var out := {"player_id": pid, "name": name, "club_id": club,
		"team_short": abbr, "eligible": true, "goals": 0, "assists": 0,
		"hot_last5": 0, "reunion": {}, "tightrope": {}}
	out.merge(extra, true)
	return out
func test_a_standalone_friendly_is_an_exhibition_context() -> void:
	var ctx := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_true(bool(ctx.get("friendly", false)), "a standalone friendly is not an exhibition")
	assert_eq(str(ctx.get("stakes_line", "")), "", "a friendly carried stakes copy")
	assert_true((ctx.get("subplots", []) as Array).is_empty(), "a friendly carried subplots")
	assert_eq(str(ctx.get("news_tag", "")), "", "a friendly carried a competitive news tag")
	var fields := {"team_name": "Manchester United", "a_short": "MUN", "a_score": 1,
		"b_short": "MCI", "b_score": 0}
	var narrator := CommentaryContext.narrator(ctx)
	for kind in ["kickoff", "goal", "card", "half_time", "full_time"]:
		assert_eq(str(narrator.call(kind, 5, fields)),
			CommentaryRender.render(kind, 5, fields),
			"a friendly changed its %s line" % kind)
	for phase in ["half_time", "et_break", "full_time"]:
		assert_eq(CommentaryContext.break_line(ctx, phase,
			{"home_goals": 1, "away_goals": 0, "abandoned": false}), "",
			"a friendly printed a %s consequence" % phase)
func test_a_season_friendly_degrades_like_a_standalone_friendly() -> void:
	PLDatabase.execute(
		"INSERT INTO competition (id, name, short_name, season_label, country, rules) "
		+ "VALUES ('FRT', 'Friendly', 'FRT', '', 'ENG', '{\"kind\":\"friendly\"}') "
		+ "ON CONFLICT(id) DO UPDATE SET rules = excluded.rules;")
	_narr_invalidate_repo()
	var fx := {"id": "FRT-test", "competition_id": "FRT", "matchday": 0,
		"kickoff": "2026-08-01", "home_club_id": "ENG-MUN1",
		"away_club_id": "ENG-MCI1", "stage": "", "leg": 1}
	var ctx := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", fx, season, {})
	assert_true(bool(ctx.get("friendly", false)), "a season friendly is not an exhibition")
	assert_eq(str(ctx.get("stakes_line", "")), "", "a season friendly carried stakes copy")
	assert_true((ctx.get("subplots", []) as Array).is_empty(),
		"a season friendly carried subplots")
	assert_eq(CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 2, "away_goals": 1, "abandoned": false}), "",
		"a season friendly printed a full-time consequence")
	PLDatabase.execute("DELETE FROM competition WHERE id = 'FRT';")
	_narr_invalidate_repo()
func test_a_league_context_carries_the_snapshot_and_subplots() -> void:
	var fx := _narr_fixture("PL")
	assert_false(fx.is_empty(), "the season has no pending league fixture")
	var sides := _sides(fx)
	var ctx := _build(fx, sides)
	assert_false(bool(ctx.get("friendly", true)), "a league context read as a friendly")
	assert_eq(str(ctx.get("competition_id", "")), "PL", "the context lost its competition")
	assert_true(bool(ctx.get("league", false)), "a league fixture is not a league context")
	assert_gte((ctx.get("table", {}).get("rows", []) as Array).size(), 10,
		"the table snapshot is missing")
	assert_gt(int(ctx.get("home_position", 0)), 0, "the home place is missing")
	var again := _build(fx, sides)
	assert_eq(var_to_str(ctx), var_to_str(again),
		"two reads of the same briefing built different contexts")
	var tag := str(ctx.get("news_tag", ""))
	assert_true(tag in ["DERBY", "TITLE RACE", "RELEGATION", "HOT SEAT", "STREAK", ""],
		"a league news tag is off the priority list: %s" % tag)
func test_the_table_projection_follows_the_league_tiebreak() -> void:
	var ctx := _narr_priority_ctx()
	var win := CommentaryConsequences.project_positions(ctx, 1, 0)
	assert_eq(int(win.get("H1", 0)), 1, "a home win did not take the top spot")
	assert_eq(int(win.get("OTH", 0)), 2, "the home win did not push the leader down")
	assert_eq(int(win.get("A1", 0)), 3, "a home loss did not keep the away side third")
	var draw := CommentaryConsequences.project_positions(ctx, 0, 0)
	assert_eq(int(draw.get("H1", 0)), 2, "a draw moved the home side")
	assert_eq(int(draw.get("A1", 0)), 3, "a draw moved the away side")
	var away := CommentaryConsequences.project_positions(ctx, 0, 2)
	assert_eq(int(away.get("A1", 0)), 1, "an away win did not lift the away side to the top")
	assert_eq(int(away.get("OTH", 0)), 2, "an away win did not push the old leader down")
	assert_eq(int(away.get("H1", 0)), 3, "an away defeat did not drop the home side")
func test_a_player_one_yellow_from_a_ban_reads_in_the_briefing_and_card() -> void:
	var fx := _narr_fixture("PL", 19)
	assert_false(fx.is_empty(), "no early league fixture was available")
	var sides := _sides(fx)
	var xi: Array = sides["home_xi"]
	var starter: Dictionary = xi[0]
	var pid := str(starter["id"])
	var name := str(starter["name"])
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;",
		[pid, str(fx["home_club_id"])])
	var ctx := _build(fx, sides)
	var tight: Dictionary = (ctx.get("discipline", {}) as Dictionary).get(name, {})
	assert_eq(int(tight.get("yellows", 0)), 4, "the context missed the booking count")
	var found := false
	for raw in ctx.get("subplots", []):
		var item: Dictionary = raw
		if str(item.get("category", "")) == "BAN RISK":
			found = str(item.get("entity_id", "")) == pid
	assert_true(found, "a player one yellow from a ban did not read in the briefing")
	var cc := CommentaryContext.new(ctx)
	var line := cc.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_true(line.contains("5TH BOOKING, MISSES NEXT LEAGUE MATCH"),
		"a ban-triggering booking read wrong: " + line)
	var cc_two := CommentaryContext.new(ctx)
	var plain := cc_two.narrate("card", 3, {"player": name, "card": "red_second"})
	assert_false(plain.contains("BOOKING"), "a second-yellow red triggered a ban line")
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';",
		[pid])
func test_booking_lines_follow_the_cutoff_law_per_threshold() -> void:
	var fx := _narr_fixture("PL", 19)
	var sides := _sides(fx)
	var starter: Dictionary = sides["home_xi"][0]
	var pid := str(starter["id"])
	var name := str(starter["name"])
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;",
		[pid, str(fx["home_club_id"])])
	var late := fx.duplicate(true)
	late["matchday"] = 20
	var late_ctx := _build(late, sides)
	var cc_late := CommentaryContext.new(late_ctx)
	var late_line := cc_late.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_false(late_line.contains("BOOKING"),
		"a booking after the cut-off triggered a ban line: " + late_line)
	PLDatabase.execute(
		"UPDATE league_discipline SET yellows = 9, yellow_mark = 5 WHERE player_id = ? "
		+ "AND competition_id = 'PL';", [pid])
	var ctx := _build(fx, sides)
	var cc := CommentaryContext.new(ctx)
	var tenth := cc.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_true(tenth.contains("10TH BOOKING, MISSES NEXT LEAGUE MATCH"),
		"the tenth booking did not read as the next cut-off: " + tenth)
	PLDatabase.execute(
		"UPDATE league_discipline SET yellows = 4, yellow_mark = 5 WHERE player_id = ? "
		+ "AND competition_id = 'PL';", [pid])
	var marked_ctx := _build(fx, sides)
	var marked := CommentaryContext.new(marked_ctx)
	var marked_line := marked.narrate("card", 3, {"player": name, "card": "yellow"})
	assert_false(marked_line.contains("BOOKING"),
		"a threshold already marked triggered a ban line: " + marked_line)
	PLDatabase.execute("DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';",
		[pid])
func test_context_facts_match_the_save_league_and_player_rows() -> void:
	var fx := _narr_fixture("PL")
	var sides := _sides(fx)
	var starter: Dictionary = sides["home_xi"][0]
	var pid := str(starter["id"])
	var name := str(starter["name"])
	var home_id := str(fx["home_club_id"])
	var away_id := str(fx["away_club_id"])
	assert_ne(home_id, away_id, "the fixture used the same club twice")
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 1, 12, 12, 3, 4, 0) "
		+ "ON CONFLICT(player_id, competition_id, club_id) DO UPDATE SET "
		+ "goals = 12, assists = 3, apps = 12;", [pid, home_id])
	for i in range(3):
		PLDatabase.execute(
			"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
			+ "goals, assists, yellow, red, own_goal, result) VALUES "
			+ "(?, ?, ?, 1, 7.0, 1, 0, 0, 0, 0, 'W') ON CONFLICT(player_id, fixture_id) "
			+ "DO UPDATE SET goals = 1;",
			[pid, "form-%d" % i, "2026-12-0%d" % (i + 1)])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 1, ?, 'PL', 'spell', '2020-01-01', '2021-06-30') "
		+ "ON CONFLICT(player_id, season_index, club_id, kind) DO NOTHING;",
		[pid, away_id])
	var ctx := _build(fx, sides)
	var entry := {}
	for raw in ctx.get("home_starters", []):
		var item: Dictionary = raw
		if str(item.get("player_id", "")) == pid:
			entry = item
	assert_false(entry.is_empty(), "the starting XI missed the loaded player")
	assert_eq(int(entry.get("goals", 0)), 12, "the context missed the player's season goals")
	assert_eq(int(entry.get("hot_last5", 0)), 3, "the context missed the player's hot form")
	assert_eq(str((entry.get("reunion", {}) as Dictionary).get("former_club_id", "")),
		away_id, "the context missed the former-club reunion")
	var leader: Dictionary = ctx.get("scoring", {}).get("leader", {})
	if str(leader.get("player_id", "")) == pid:
		assert_eq(int(leader.get("goals", 0)), 12, "the scoring leader lost its goals")
	var golden := false
	for raw in ctx.get("subplots", []):
		var item: Dictionary = raw
		if str(item.get("category", "")) == "GOLDEN BOOT" \
				and str(item.get("entity_id", "")) == pid:
			golden = true
	assert_true(golden, "the scoring leader did not read in the briefing subplots")
	PLDatabase.execute(
		"DELETE FROM league_player_stat WHERE player_id = ? AND competition_id = 'PL';", [pid])
	PLDatabase.execute("DELETE FROM player_form WHERE player_id = ?;", [pid])
	PLDatabase.execute(
		"DELETE FROM player_history WHERE player_id = ? AND club_id = ?;", [pid, away_id])
func test_live_goal_priority_is_a_total_order() -> void:
	var fields := _narr_goal_fields(1, 0)
	var full := CommentaryContext.new(_narr_priority_ctx()).narrate("goal", 7, fields)
	assert_true(full.contains("AGG 2–1, HOM AHEAD"),
		"the aggregate swing did not outrank the other stakes: " + full)
	var no_agg := _narr_priority_ctx()
	no_agg["aggregate"] = {}
	var table_line := CommentaryContext.new(no_agg).narrate("goal", 7, fields)
	assert_true(table_line.contains("HOM UP TO 1ST AS IT STANDS"),
		"the live table swing did not rank second: " + table_line)
	var no_table := no_agg.duplicate(true)
	(no_table["table"] as Dictionary)["rows"] = []
	var milestone := CommentaryContext.new(no_table).narrate("goal", 7, fields)
	assert_true(milestone.contains("10TH GOAL OF THE SEASON"),
		"the milestone did not rank third: " + milestone)
	var no_milestone := no_table.duplicate(true)
	no_milestone["milestones"] = []
	var golden := CommentaryContext.new(no_milestone).narrate("goal", 7, fields)
	assert_true(golden.contains("GOLDEN BOOT LEAD (10 GOALS)"),
		"the Golden Boot change did not rank fourth: " + golden)
	var no_scoring := no_milestone.duplicate(true)
	(no_scoring["scoring"] as Dictionary)["ranked"] = []
	var reunion := CommentaryContext.new(no_scoring).narrate("goal", 7, fields)
	assert_true(reunion.contains("AGAINST FORMER CLUB AWY"),
		"the former-club reunion did not rank fifth: " + reunion)
	var no_reunion := no_scoring.duplicate(true)
	no_reunion["reunion_by_key"] = {}
	var lifeline := CommentaryContext.new(no_reunion).narrate("goal", 7, fields)
	assert_true(lifeline.contains("LIFELINE FOR M. BOSS"),
		"the manager lifeline did not rank sixth: " + lifeline)
	var no_lifeline := no_reunion.duplicate(true)
	((no_lifeline["pressure"] as Dictionary)["home"] as Dictionary)["band"] = "secure"
	var plain := CommentaryContext.new(no_lifeline).narrate("goal", 7, fields)
	assert_eq(plain, CommentaryRender.render("goal", 7, fields),
		"a goal with no stake did not fall back to the plain line")
func test_a_booking_ranks_after_goals_and_only_when_it_bans() -> void:
	var ctx := _narr_priority_ctx()
	var ban := CommentaryContext.new(ctx).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_true(ban.contains("5TH BOOKING, MISSES NEXT LEAGUE MATCH"),
		"the ban-triggering booking line read wrong: " + ban)
	var safe := _narr_priority_ctx()
	((safe["discipline"] as Dictionary)["Striker"] as Dictionary)["yellows"] = 2
	var quiet := CommentaryContext.new(safe).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_eq(quiet, CommentaryRender.render("card", 2,
		{"player": "Striker", "card": "yellow"}),
		"a booking that does not ban changed the line")
	var cup := _narr_priority_ctx()
	cup["league"] = false
	var cup_line := CommentaryContext.new(cup).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_false(cup_line.contains("BOOKING"),
		"a cup booking claimed a league ban: " + cup_line)
func test_break_lines_frame_provisional_and_settled_claims() -> void:
	var ctx := _narr_priority_ctx()
	var half := CommentaryContext.break_line(ctx, "half_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(half, "AS IT STANDS: HOM LEAD 2–1 ON AGG",
		"the half-time aggregate line is not framed as provisional: " + half)
	assert_false(half.contains("UNBEATEN") or half.contains("THROUGH"),
		"Half-Time printed a settled claim")
	var level := CommentaryContext.break_line(ctx, "half_time",
		{"home_goals": 0, "away_goals": 0, "abandoned": false})
	assert_eq(level, "LEVEL ON AGGREGATE", "a level aggregate did not read level")
	var et := CommentaryContext.break_line(ctx, "et_break",
		{"home_goals": 0, "away_goals": 0, "abandoned": false})
	assert_eq(et, "AGG 1–1 · EXTRA TIME DECIDES IT",
		"the extra-time break lost the aggregate state: " + et)
	var knockout := ctx.duplicate(true)
	knockout["knockout"] = true
	var through_120 := CommentaryContext.break_line(knockout, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false})
	assert_eq(through_120, "HOM THROUGH · AWY OUT",
		"the full-time knockout line read wrong: " + through_120)
	var home_pens := CommentaryContext.break_line(knockout, "full_time",
		{"home_goals": 0, "away_goals": 0, "pens_home": 3, "pens_away": 2,
		"shootout_done": true, "abandoned": false})
	assert_eq(home_pens, "HOM THROUGH · AWY OUT",
		"the shootout winner did not decide the tie: " + home_pens)
	var away_pens := CommentaryContext.break_line(knockout, "full_time",
		{"home_goals": 0, "away_goals": 0, "pens_home": 2, "pens_away": 3,
		"shootout_done": true, "abandoned": false})
	assert_eq(away_pens, "AWY THROUGH · HOM OUT",
		"the level 120-minute score won over the shootout: " + away_pens)
	var final_ctx := knockout.duplicate(true)
	final_ctx["final"] = true
	var trophy := CommentaryContext.break_line(final_ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false})
	assert_eq(trophy, "HOM WIN THE TROPHY", "the final did not read as a cup win")
	assert_eq(CommentaryContext.break_line(ctx, "shootout",
		{"home_goals": 1, "away_goals": 0, "abandoned": false}), "",
		"a live shootout printed a consequence")
	assert_eq(CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": true}), "",
		"an abandoned match printed a consequence")
func test_a_settled_streak_and_provisional_table_read_at_full_time() -> void:
	var ctx := _narr_priority_ctx()
	ctx["aggregate"] = {}
	ctx["knockout"] = false
	ctx["streaks"] = {"home": {"kind": "unbeaten", "run": 5, "club_abbr": "HOM",
		"club_name": "Home Club", "club_id": "H1"}, "away": {}}
	var win := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(win, "HOM UNBEATEN IN 6", "the settled streak read wrong: " + win)
	var lost := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 0, "away_goals": 1, "abandoned": false})
	assert_false(lost.contains("UNBEATEN"), "a beaten side extended its unbeaten streak")
	ctx["streaks"] = {"home": {}, "away": {}}
	var table := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(table, "AS IT STANDS: HOM 1ST",
		"a same-day league place was not framed as provisional: " + table)
	var half := CommentaryContext.break_line(ctx, "half_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_eq(half, "AS IT STANDS: HOM 1ST", "the half-time table line read wrong: " + half)
func test_the_kickoff_stakes_opener_replaces_only_the_first_whistle() -> void:
	var ctx := _narr_priority_ctx()
	ctx["stakes_line"] = "2ND v 3RD · LEVEL ON AGGREGATE"
	var cc := CommentaryContext.new(ctx)
	var fields := {"team_name": "Home Club"}
	var first := cc.narrate("kickoff", 4, fields)
	assert_eq(first, "KICK-OFF: 2ND v 3RD · LEVEL ON AGGREGATE",
		"the kick-off opener lost the stakes line: " + first)
	var second := cc.narrate("kickoff", 4, fields)
	assert_eq(second, CommentaryRender.render("kickoff", 4, fields),
		"a later kickoff repeated the stakes opener")
	assert_eq(str(cc.narrate("half_time", 4,
		{"a_short": "HOM", "a_score": 1, "b_short": "AWY", "b_score": 0})),
		"AS IT STANDS: HOM LEAD 2–1 ON AGG", "the half-time ticker lost its consequence")
func test_pre_match_news_stakes_and_subplots_follow_priority() -> void:
	var ctx := _narr_priority_ctx()
	ctx["derby"] = true
	ctx["home_position"] = 2
	ctx["away_position"] = 3
	ctx["stakes_line"] = ""
	ctx["news_tag"] = ""
	ctx["news_detail"] = ""
	ctx["subplots"] = []
	ctx["knockout"] = true
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "KNOCKOUT", "a knockout tie lost the news headline")
	ctx["knockout"] = false
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "DERBY", "a derby lost the news headline to the table")
	assert_true(str(ctx["stakes_line"]).contains("LEVEL ON AGGREGATE"),
		"the stakes line dropped the aggregate hook first: %s" % str(ctx["stakes_line"]))
	ctx["aggregate"] = {}
	MatchNarrativeLines.apply(ctx)
	assert_true(str(ctx["stakes_line"]).contains("DERBY DAY"),
		"the stakes line lost the derby hook: %s" % str(ctx["stakes_line"]))
	ctx["derby"] = false
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "TITLE RACE", "a top-four meeting lost the headline")
	ctx["home_position"] = 18
	ctx["away_position"] = 19
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "RELEGATION", "a bottom meeting lost the headline")
	ctx["home_position"] = 8
	ctx["away_position"] = 11
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "HOT SEAT", "board pressure lost the headline")
	ctx["pressure"] = {"home": {"band": "secure", "club_name": "Home Club",
		"club_abbr": "HOM"}, "away": {"band": "secure", "club_name": "Away Club",
		"club_abbr": "AWY"}}
	ctx["streaks"] = {"home": {"kind": "unbeaten", "run": 6, "club_abbr": "HOM",
		"club_name": "Home Club", "club_id": "H1"}, "away": {}}
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "STREAK", "a club streak lost the headline")
	assert_true(str(ctx["stakes_line"]).contains("HOM UNBEATEN IN 6"),
		"the stakes line lost the streak: %s" % str(ctx["stakes_line"]))
func test_subplots_de_dup_news_categories_players_and_unavailable_starters() -> void:
	var p1 := _narr_starter("p1", "Striker", "H1", "HOM", {"goals": 9})
	var p2 := _narr_starter("p2", "Rival", "A1", "AWY", {"goals": 5, "hot_last5": 4})
	var p3 := _narr_starter("p3", "Winger", "H1", "HOM", {"reunion": {
		"former_club_id": "A1", "former_club_name": "Away Club",
		"former_club_abbr": "AWY"}})
	var p4 := _narr_starter("p4", "Anchor", "H1", "HOM", {"tightrope": {"cards": 5,
		"ban": 1, "by": 19, "last": 38}})
	var p5 := _narr_starter("p5", "Ghost", "H1", "HOM", {"goals": 9,
		"tightrope": {"cards": 5, "ban": 1, "by": 19, "last": 38}})
	p5["eligible"] = false
	var ctx := _narr_priority_ctx()
	ctx["scoring"] = {"players": {
		"p1": {"player_id": "p1", "name": "Striker", "club_id": "H1",
			"team_abbr": "HOM", "goals": 9, "assists": 0},
		"p2": {"player_id": "p2", "name": "Rival", "club_id": "A1",
			"team_abbr": "AWY", "goals": 5, "assists": 0}},
		"ranked": [
			{"player_id": "p1", "name": "Striker", "club_id": "H1",
				"team_abbr": "HOM", "goals": 9, "assists": 0},
			{"player_id": "p2", "name": "Rival", "club_id": "A1",
				"team_abbr": "AWY", "goals": 5, "assists": 0}],
		"leader": {"player_id": "p1", "goals": 9}, "clear": 4}
	ctx["home_starters"] = [p1, p3, p4, p5]
	ctx["away_starters"] = [p2]
	ctx["derby"] = false
	ctx["knockout"] = false
	ctx["aggregate"] = {"has_aggregate": true, "home_goals": 1, "away_goals": 1,
		"tie_home_abbr": "HOM", "tie_away_abbr": "AWY",
		"tie_home_name": "Home Club", "tie_away_name": "Away Club"}
	ctx["news_tag"] = ""
	ctx["subplots"] = []
	ctx["stakes_line"] = ""
	MatchNarrativeLines.apply(ctx)
	var cats: Array = []
	var ids: Array = []
	for raw in ctx["subplots"]:
		var item: Dictionary = raw
		cats.append(str(item.get("category", "")))
		if str(item.get("entity_id", "")) != "":
			ids.append(str(item.get("entity_id", "")))
	assert_true(cats.has("AGGREGATE"), "a 2nd-leg aggregate did not read in the subplots")
	assert_true(cats.has("GOLDEN BOOT"), "the scoring leader did not read in the subplots")
	assert_true(cats.has("HOT FORM"), "a hot-form starter did not read in the subplots")
	assert_true(cats.has("REUNION"), "a former-club starter did not read in the subplots")
	assert_true(cats.has("BAN RISK"), "a ban-risk starter did not read in the subplots")
	assert_false(ids.has("p5"), "an ineligible player read in the subplots")
	assert_eq(cats.size(), ids.size() + 1, "a player was duplicated across subplots")
	var order := ["AGGREGATE", "GOLDEN BOOT", "MILESTONE", "HOT FORM", "REUNION",
		"BAN RISK", "HOT SEAT", "STREAK"]
	var last := -1
	for cat in cats:
		var idx := order.find(str(cat))
		assert_true(idx >= 0, "an unknown subplot category landed: %s" % str(cat))
		assert_gte(idx, last, "subplot %s read out of priority order" % str(cat))
		last = idx
	ctx["knockout"] = true
	ctx["subplots"] = []
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "KNOCKOUT", "a knockout tie lost the News headline")
	for raw in ctx["subplots"]:
		assert_ne(str((raw as Dictionary).get("category", "")), "AGGREGATE",
			"an aggregate subplot repeated the knockout News headline")
func test_built_claims_match_the_league_ledger() -> void:
	var fx := _narr_fixture("PL", 19)
	var sides := _sides(fx)
	var ctx := _build(fx, sides)
	var table: Array = season.record.standings.table("PL")
	var ledger := {}
	for raw in table:
		var row: Dictionary = raw
		ledger[str(row.get("club_id", ""))] = row
	var by_club: Dictionary = ctx.get("table", {}).get("by_club", {})
	assert_eq(by_club.size(), ledger.size(), "the snapshot lost league clubs")
	for club in ledger.keys():
		var want: Dictionary = ledger[club]
		var got: Dictionary = by_club.get(club, {})
		assert_eq(int(got.get("position", 0)), int(want.get("position", 0)),
			"%s position disagrees with the ledger" % club)
		assert_eq(int(got.get("points", 0)), int(want.get("points", 0)),
			"%s points disagree with the ledger" % club)
		assert_eq(int(got.get("played", 0)), int(want.get("played", 0)),
			"%s played disagrees with the ledger" % club)
	var cuts: Array = ctx.get("cutoffs", [])
	assert_eq(cuts.size(), 3, "the league cut-off table lost a threshold")
	var last := YellowCards.last_matchday("PL")
	for i in range(cuts.size()):
		var want_cut: Dictionary = YellowCards.cutoffs_for(last)[i]
		var got_cut: Dictionary = cuts[i]
		assert_eq(int(got_cut.get("by", 0)), int(want_cut.get("by", 0)),
			"threshold %d disagrees with the cut-off law" % i)
	var pressure: Dictionary = ctx.get("pressure", {})
	var details := JobPressure.batch([str(fx["home_club_id"]), str(fx["away_club_id"])])
	for key in ["home", "away"]:
		var club := str(fx["home_club_id"]) if key == "home" else str(fx["away_club_id"])
		var info: Dictionary = pressure.get(key, {})
		assert_almost_eq(float(info.get("pressure", 0.0)),
			float((details.get(club, {}) as Dictionary).get("pressure", 0.0)), 0.0001,
			"%s manager pressure disagrees with the job ledger" % key)
class NarrativeSeasonStub:
	var record = null
	var save = null
func test_narrative_facts_cover_edge_shapes() -> void:
	assert_true((MatchNarrativeFacts.load_table(NarrativeSeasonStub.new(), "PL").get("rows", []) as Array).is_empty(),
		"a season stub grew a table")
	assert_true((MatchNarrativeFacts.load_table(season, "").get("rows", []) as Array).is_empty(),
		"an empty competition grew a table")
	var billing := MatchBilling.new()
	assert_true(MatchNarrativeFacts.load_tie({}, billing, "A", "B").is_empty(),
		"an empty fixture produced a tie")
	assert_true(MatchNarrativeFacts.load_tie({"competition_id": "PL", "stage": "R3"},
		billing, "A", "B").is_empty(), "a league produced a cup tie")
	assert_true(MatchNarrativeFacts.load_tie({"competition_id": "UCL", "stage": "LP"},
		billing, "A", "B").is_empty(), "a league stage produced a tie")
	assert_true(MatchNarrativeFacts.load_tie({"competition_id": "FAC", "stage": "R3",
		"id": "bad"}, billing, "A", "B").is_empty(), "a short fixture id produced a tie")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES "
		+ "('FAC', 'R3', 0, 'ENG-MUN1', 'ENG-MCI1', '', 1, 1);")
	var cup := MatchBilling.new()
	cup.bind_fixture("ENG-MUN1", {"competition_id": "FAC", "stage": "R3", "leg": 1,
		"matchday": 4, "id": "FAC-R3-0-1"})
	var tie := MatchNarrativeFacts.load_tie({"competition_id": "FAC", "stage": "R3",
		"leg": 1, "id": "FAC-R3-0-1"}, cup, "ENG-MUN1", "ENG-MCI1")
	assert_eq(str(tie.get("tie_home", "")), "ENG-MUN1", "the cup tie lost its home side")
	assert_true(bool(tie.get("has_aggregate", false)), "a level cup tie lost its aggregate")
	var bare := MatchNarrativeFacts.load_tie({"competition_id": "FAC", "stage": "R3",
		"leg": 2, "id": "FAC-R3-0-2"}, MatchBilling.new(), "ENG-MCI1", "ENG-MUN1")
	assert_eq(int(bare.get("legs", 0)), 2, "the tie did not fall back to its leg count")
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R3';")
	assert_true((MatchNarrativeFacts.load_streaks("ENG-MUN1", "ENG-MCI1", "PL", "PL", "")
		.get("home", {}) as Dictionary).is_empty(), "an undated streak read a table")
	assert_true((MatchNarrativeFacts.load_streaks("ENG-MUN1", "ENG-MCI1", "FAC", "FAC",
		"2026-12-20").get("home", {}) as Dictionary).is_empty(),
		"a cup produced a league streak")
	for i in range(5):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
			+ "home_club_id, away_club_id, home_goals, away_goals, status, stage) "
			+ "VALUES (?, 'PL', ?, ?, 'ENG-MUN1', 'ENG-MCI1', 2, 0, 'played', '');",
			["NARR-STK-%d" % i, i + 1, "2026-08-0%d" % (i + 1)])
	var streaks := MatchNarrativeFacts.load_streaks("ENG-MUN1", "ENG-MCI1", "PL", "PL",
		"2026-12-20")
	assert_eq(str((streaks.get("home", {}) as Dictionary).get("kind", "")), "unbeaten",
		"the home win run did not read unbeaten")
	assert_eq(int((streaks.get("home", {}) as Dictionary).get("run", 0)), 5,
		"the home win run lost a match")
	assert_eq(str((streaks.get("away", {}) as Dictionary).get("kind", "")), "winless",
		"the away losing run did not read winless")
	assert_eq(str(MatchNarrativeFacts._trailing(["D", "D", "D", "D", "D"]).get("kind", "")),
		"unbeaten", "an all-draw run did not read unbeaten")
	assert_true(MatchNarrativeFacts._trailing(["W", "D"]).is_empty(),
		"a short run read as a streak")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id LIKE 'NARR-STK-%';")
	assert_true((MatchNarrativeFacts.load_pressure("", "", {}, {}, "").get("home", {}) as Dictionary).is_empty(),
		"an empty pressure read produced a side")
	assert_true((MatchNarrativeFacts.load_scoring("").get("ranked", []) as Array).is_empty(),
		"an empty competition produced scorers")
	var picked: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
			+ "LEFT JOIN league_player_stat s ON s.player_id = p.id AND s.competition_id = 'PL' "
			+ "WHERE c.competition_id = 'PL' AND s.player_id IS NULL ORDER BY p.id LIMIT 3;"):
		picked.append(row)
	if picked.size() == 3:
		var goals := [5, 5, 6]
		for i in range(3):
			var row: Dictionary = picked[i]
			PLDatabase.execute(
				"INSERT INTO league_player_stat (player_id, competition_id, club_id, "
				+ "season_index, apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 1, 5, ?, 1, 0, 0);",
				[str(row["id"]), str(row["club_id"]), int(goals[i])])
		var ranking := MatchNarrativeFacts.load_scoring("PL")
		assert_gte((ranking.get("ranked", []) as Array).size(), 3, "the scorer table lost its rows")
		for row in picked:
			PLDatabase.execute("DELETE FROM league_player_stat WHERE player_id = ? AND competition_id = 'PL';",
				[str((row as Dictionary)["id"])])
	assert_true((MatchNarrativeFacts.load_form([]).keys() as Array).is_empty(),
		"an empty form read produced hot players")
	assert_true(MatchNarrativeFacts.load_form(["no-such-player"]).is_empty(),
		"an unknown player grew hot form")
	assert_true(MatchNarrativeFacts.load_reunions([], [], "", "", "", "", "", "").is_empty(),
		"an empty reunion read produced a player")
	assert_false(bool(MatchNarrativeFacts.load_discipline("", [], 0).get("league", true)),
		"an empty competition read as a league")
	assert_false(bool(MatchNarrativeFacts.load_discipline("FAC", [], 0).get("league", true)),
		"a cup read as a league")
func test_narrative_lines_cover_remaining_paths() -> void:
	var base := _narr_priority_ctx()
	var line_ctx := base.duplicate(true)
	line_ctx["news_tag"] = "KNOCKOUT"
	line_ctx["aggregate"] = {"has_aggregate": true, "home_goals": 1, "away_goals": 1,
		"tie_home_name": "Home Club", "tie_away_name": "Away Club",
		"tie_home_abbr": "HOM", "tie_away_abbr": "AWY"}
	assert_true(MatchNarrativeLines.news_detail(line_ctx).contains("level at 1–1"),
		"a level knockout detail read wrong")
	(line_ctx["aggregate"] as Dictionary)["away_goals"] = 0
	assert_true(MatchNarrativeLines.news_detail(line_ctx).contains("Home Club lead 1–0"),
		"an away knockout detail read wrong")
	(line_ctx["aggregate"] as Dictionary)["has_aggregate"] = false
	assert_eq(MatchNarrativeLines.news_detail(line_ctx), "",
		"a single-leg knockout detail invented an aggregate")
	line_ctx["news_tag"] = "HOT SEAT"
	assert_true(MatchNarrativeLines.news_detail(line_ctx).contains("M. Boss"),
		"a hot-seat detail lost its manager")
	((line_ctx["pressure"] as Dictionary)["home"] as Dictionary)["manager"] = ""
	assert_true(MatchNarrativeLines.news_detail(line_ctx).contains("board pressure"),
		"a managerless hot-seat detail read wrong")
	line_ctx["pressure"] = {"home": {"band": "secure"}, "away": {"band": "secure"}}
	assert_eq(MatchNarrativeLines.news_detail(line_ctx), "",
		"a calm hot-seat detail invented pressure")
	line_ctx["news_tag"] = "STREAK"
	line_ctx["streaks"] = {"home": {}, "away": {"kind": "winless", "run": 6,
		"club_name": "Away Club", "club_abbr": "AWY", "club_id": "A1"}}
	assert_true(MatchNarrativeLines.news_detail(line_ctx).contains("winless in 6"),
		"a streak detail read wrong")
	line_ctx["streaks"] = {"home": {}, "away": {}}
	assert_eq(MatchNarrativeLines.news_detail(line_ctx), "",
		"a calm streak detail invented a run")
	assert_eq(MatchNarrativeLines.news_tag({"friendly": true}), "",
		"a friendly carried a news tag")
	var stakes := base.duplicate(true)
	stakes["aggregate"] = {"has_aggregate": false, "final": false}
	assert_true(str(MatchNarrativeLines.stakes_line(stakes)).contains("KNOCKOUT TIE"),
		"a single-leg tie lost its knockout stake")
	stakes["aggregate"] = {"has_aggregate": false, "final": true}
	assert_true(str(MatchNarrativeLines.stakes_line(stakes)).contains("FINAL"),
		"a single-leg final lost its final stake")
	stakes["aggregate"] = {"has_aggregate": true, "home_goals": 2, "away_goals": 1,
		"tie_home_abbr": "HOM", "tie_away_abbr": "AWY", "final": false}
	assert_true(str(MatchNarrativeLines.stakes_line(stakes)).contains("HOM LEAD 2–1 ON AGG"),
		"a leading aggregate read wrong: " + str(MatchNarrativeLines.stakes_line(stakes)))
	stakes["aggregate"] = {}
	stakes["derby"] = false
	stakes["home_position"] = 18
	stakes["away_position"] = 19
	stakes["pressure"] = {"home": {"band": "secure"}, "away": {"band": "secure"}}
	stakes["streaks"] = {"home": {}, "away": {}}
	assert_true(str(MatchNarrativeLines.stakes_line(stakes)).contains("SURVIVAL SIX-POINTER"),
		"a relegation meeting lost its stake")
	stakes["home_position"] = 8
	stakes["away_position"] = 11
	stakes["pressure"] = {"home": {"band": "secure"}, "away": {"band": "on_the_brink",
		"club_abbr": "AWY", "club_name": "Away Club", "club_id": "A1"}}
	assert_true(str(MatchNarrativeLines.stakes_line(stakes)).contains("AWY UNDER PRESSURE"),
		"an away pressure stake read wrong")
	stakes["pressure"] = {"home": {"band": "secure"}, "away": {"band": "secure"}}
	stakes["streaks"] = {"home": {}, "away": {"kind": "winless", "run": 5,
		"club_abbr": "AWY", "club_name": "Away Club", "club_id": "A1"}}
	assert_true(str(MatchNarrativeLines.stakes_line(stakes)).contains("AWY WINLESS IN 5"),
		"an away streak stake read wrong")
	stakes["streaks"] = {"home": {}, "away": {}}
	assert_eq(MatchNarrativeLines.stakes_line(stakes), "",
		"a plain match invented stakes copy")
	var hook_ctx := base.duplicate(true)
	hook_ctx["scoring"] = {"players": {
		"p1": {"player_id": "p1", "name": "Rival", "club_id": "A1", "team_abbr": "AWY",
			"goals": 12, "assists": 0},
		"p2": {"player_id": "p2", "name": "Chaser", "club_id": "H1", "team_abbr": "HOM",
			"goals": 9, "assists": 0}},
		"ranked": [
			{"player_id": "p1", "name": "Rival", "club_id": "A1", "team_abbr": "AWY",
				"goals": 12, "assists": 0},
			{"player_id": "p2", "name": "Chaser", "club_id": "H1", "team_abbr": "HOM",
				"goals": 9, "assists": 0}],
		"leader": {"player_id": "p1", "name": "Rival", "goals": 12}, "clear": 3}
	hook_ctx["home_starters"] = [_narr_starter("p2", "Chaser", "H1", "HOM", {"goals": 9,
		"hot_last5": 4})]
	hook_ctx["away_starters"] = []
	hook_ctx["aggregate"] = {}
	hook_ctx["knockout"] = false
	hook_ctx["pressure"] = {"home": {"band": "secure"}, "away": {"band": "secure"}}
	hook_ctx["streaks"] = {"home": {}, "away": {}}
	MatchNarrativeLines.apply(hook_ctx)
	var golden := str((hook_ctx["subplots"] as Array)[0].get("fact", ""))
	assert_true(golden.contains("3 behind"), "a chasing scorer read wrong: " + golden)
	var level_ctx := hook_ctx.duplicate(true)
	(level_ctx["scoring"] as Dictionary)["leader"] = {"player_id": "p2", "name": "Chaser", "goals": 9}
	(level_ctx["scoring"] as Dictionary)["clear"] = 0
	(level_ctx["home_starters"] as Array)[0] = _narr_starter("p2", "Chaser", "H1", "HOM", {
		"goals": 9})
	(level_ctx["home_starters"] as Array)[0]["hot_last5"] = 4
	level_ctx["subplots"] = []
	MatchNarrativeLines.apply(level_ctx)
	assert_true(str((level_ctx["subplots"] as Array)[0].get("fact", "")).contains("level on 9"),
		"a level top scorer read wrong")
	var milestone_ctx := level_ctx.duplicate(true)
	milestone_ctx["scoring"] = {"players": {}, "ranked": [], "leader": {}, "clear": 0}
	milestone_ctx["home_starters"] = [_narr_starter("p3", "Nineteen", "H1", "HOM", {"goals": 19})]
	milestone_ctx["subplots"] = []
	MatchNarrativeLines.apply(milestone_ctx)
	assert_eq(str((milestone_ctx["subplots"] as Array)[0].get("category", "")), "MILESTONE",
		"a milestone chaser lost the milestone hook")
	assert_true(str((milestone_ctx["subplots"] as Array)[0].get("fact", "")).contains("one goal from 20"),
		"a milestone chaser read wrong")
	var pressed := MatchNarrativeLines._pressure_hook(base)
	assert_eq(str(pressed.get("category", "")), "HOT SEAT",
		"an under-pressure board produced no pressure hook")
	var calm := base.duplicate(true)
	calm["pressure"] = {"home": {"band": "secure"}, "away": {"band": "secure"}}
	assert_true(MatchNarrativeLines._pressure_hook(calm).is_empty(),
		"a calm board produced a pressure hook")
	calm["streaks"] = {"home": {}, "away": {}}
	assert_true(MatchNarrativeLines._streak_hook(calm).is_empty(),
		"a streakless context produced a streak hook")
	var away_reunion := MatchNarrativeFacts.load_reunions([], ["p9"], "ENG-MUN1",
		"ENG-MCI1", "MUN", "MCI", "Manchester United", "Manchester City")
	assert_true(away_reunion.is_empty(), "an away reunion without history grew a hook")
func test_commentary_wrapper_remaining_events() -> void:
	var ctx := _narr_priority_ctx()
	ctx["stakes_line"] = "2ND v 3RD · TITLE SIX-POINTER"
	var narrator := CommentaryContext.narrator(ctx)
	assert_true(narrator.is_valid(), "a competitive context produced no narrator")
	var first := str(narrator.call("kickoff", 4, {"team_name": "Home"}))
	assert_true(first.begins_with("KICK-OFF:"), "the narrator lost its stakes opener: " + first)
	assert_eq(CommentaryContext.stakes_subtitle(ctx), "2ND v 3RD · TITLE SIX-POINTER",
		"the stakes subtitle helper lost its line")
	var friendly := CommentaryContext.narrator({"friendly": true})
	assert_eq(str(friendly.call("kickoff", 4, {"team_name": "Home"})),
		CommentaryRender.render("kickoff", 4, {"team_name": "Home"}),
		"a friendly narrator left the plain renderer")
	var cc := CommentaryContext.new(ctx)
	cc.narrate("kickoff", 1, {"team_name": "Home"})
	cc.narrate("kickoff", 1, {"team_name": "Home"})
	var own_fields := _narr_goal_fields()
	own_fields["own_goal"] = true
	var own := cc.narrate("goal", 2, own_fields)
	assert_true(own.contains("GOAL!") or own.contains("AGG") or own != "",
		"an own goal lost its line")
	cc.narrate("extra_time_start", 2, {"a_short": "HOM", "b_short": "AWY"})
	cc.narrate("extra_time_second", 2, {"a_short": "HOM", "b_short": "AWY"})
	var et := cc.narrate("extra_time", 2, {"a_short": "HOM", "b_short": "AWY"})
	assert_true(et.contains("AGG") or et.contains("EXTRA TIME"),
		"the extra-time break lost its stakes: " + et)
	cc.narrate("extra_time_break", 2, {})
	var ko := ctx.duplicate(true)
	ko["knockout"] = true
	ko["aggregate"] = {"has_aggregate": true, "home_goals": 1, "away_goals": 1,
		"tie_home": "H1", "tie_away": "A1", "tie_home_abbr": "HOM",
		"tie_away_abbr": "AWY", "leg": 2, "legs": 2, "level": true,
		"fixture_home": "H1", "fixture_away": "A1", "final": false}
	var shoot_cc := CommentaryContext.new(ko)
	shoot_cc.narrate("shootout_start", 2, {"team_short": "HOM"})
	shoot_cc.narrate("shootout_end", 2, {"team_short": "HOM", "pens_for": 3, "pens_against": 2})
	var pens_ft := shoot_cc.narrate("full_time_pens", 2, {"a_short": "HOM", "a_score": 1,
		"b_short": "AWY", "b_score": 1, "pens_a": 3, "pens_b": 2})
	assert_true(pens_ft.contains("THROUGH"), "the shootout full-time line lost the tie: " + pens_ft)
	var away_cc := CommentaryContext.new(ko)
	away_cc.narrate("shootout_end", 2, {"team_short": "AWY", "pens_for": 3, "pens_against": 2})
	var away_ft := away_cc.narrate("full_time_pens", 2, {"a_short": "HOM", "a_score": 1,
		"b_short": "AWY", "b_score": 1})
	assert_true(away_ft.contains("THROUGH"), "the away shootout lost its lesson: " + away_ft)
	var abandoned := CommentaryContext.new(ctx)
	abandoned.narrate("abandoned", 2, {"a_short": "HOM", "b_short": "AWY",
		"a_score": 1, "b_score": 0, "reason": "forfeit"})
	assert_eq(str(abandoned.narrate("half_time", 2, {"a_short": "HOM", "a_score": 1,
		"b_short": "AWY", "b_score": 0})),
		CommentaryRender.render("half_time", 2, {"a_short": "HOM", "a_score": 1,
			"b_short": "AWY", "b_score": 0}), "an abandoned match printed a consequence")
	var live_half := CommentaryContext.new(ctx).narrate("half_time", 2,
		{"a_short": "HOM", "a_score": 1, "b_short": "AWY", "b_score": 0})
	assert_eq(live_half, "AS IT STANDS: HOM LEAD 2–1 ON AGG",
		"a half-time line lost its aggregate framing")
	var empty_cc := CommentaryContext.new({})
	assert_eq(str(empty_cc.narrate("half_time", 2, {"a_short": "HOM", "a_score": 1,
		"b_short": "AWY", "b_score": 0})),
		CommentaryRender.render("half_time", 2, {"a_short": "HOM", "a_score": 1,
		"b_short": "AWY", "b_score": 0}), "an empty context did not fall back")
	var table_ctx := _narr_priority_ctx()
	table_ctx["aggregate"] = {}
	table_ctx["milestones"] = []
	table_ctx["reunion_by_key"] = {}
	(table_ctx["pressure"] as Dictionary)["home"] = {"band": "secure", "manager": ""}
	(table_ctx["scoring"] as Dictionary)["ranked"] = []
	var away_goal := CommentaryContext.new(table_ctx)
	var away_fields := _narr_goal_fields(0, 1)
	away_fields["team_short"] = "AWY"
	away_fields["player"] = "Rival"
	var away_line := away_goal.narrate("goal", 3, away_fields)
	assert_true(away_line.contains("AWY UP TO 1ST AS IT STANDS"),
		"an away table swing read wrong: " + away_line)
	var no_key := CommentaryContext.new(table_ctx)
	var blank_fields := _narr_goal_fields(1, 0)
	blank_fields["player"] = ""
	blank_fields["team_short"] = ""
	no_key.narrate("goal", 3, blank_fields)
	var no_manager := table_ctx.duplicate(true)
	no_manager["table"] = {"rows": [], "by_club": {}}
	(no_manager["pressure"] as Dictionary)["home"] = {"band": "under_pressure", "manager": ""}
	var lifeline_base := CommentaryContext.new(no_manager).narrate("goal", 3,
		_narr_goal_fields(1, 0))
	assert_eq(lifeline_base, CommentaryRender.render("goal", 3, _narr_goal_fields(1, 0)),
		"a managerless lifeline invented a line")
	var card_cc := CommentaryContext.new(ctx)
	assert_eq(card_cc.narrate("card", 2, {"player": "Striker", "card": "red"}),
		CommentaryRender.render("card", 2, {"player": "Striker", "card": "red"}),
		"a straight red triggered the booking line")
	assert_eq(card_cc.narrate("card", 2, {"player": "", "card": "yellow"}),
		CommentaryRender.render("card", 2, {"player": "", "card": "yellow"}),
		"a nameless booking triggered the booking line")
	var edge_card := _narr_priority_ctx()
	(edge_card["discipline"] as Dictionary)["Striker"] = {"yellows": 0, "yellow_mark": 0}
	(edge_card["cutoffs"] as Array).insert(0, {"cards": 0, "by": 5, "ban": 1})
	(edge_card["cutoffs"] as Array).insert(1, {"cards": 5, "by": 19, "ban": 1})
	var edge_line := CommentaryContext.new(edge_card).narrate("card", 2,
		{"player": "Striker", "card": "yellow"})
	assert_eq(edge_line, CommentaryRender.render("card", 2,
		{"player": "Striker", "card": "yellow"}), "a booking short of its cut-off banned")
	var unknown := CommentaryContext.new(ctx).narrate("mystery", 2, {})
	assert_eq(unknown, CommentaryRender.render("mystery", 2, {}),
		"an unknown event was rewritten")
func test_commentary_consequences_cover_remaining_paths() -> void:
	assert_eq(CommentaryConsequences.break_line({}, "half_time", {}), "",
		"an empty context printed a break line")
	var friendly := {"friendly": true}
	for phase in ["half_time", "et_break", "full_time"]:
		assert_eq(CommentaryConsequences.break_line(friendly, phase,
			{"home_goals": 1, "away_goals": 0, "abandoned": false}), "",
			"a friendly printed a %s line" % phase)
	var ctx := _narr_priority_ctx()
	var lift := CommentaryConsequences.break_line(ctx, "et_break",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_true(lift.contains("AGG 2–1 · HOM AHEAD"), "extra-time aggregate lead read wrong: " + lift)
	var single := ctx.duplicate(true)
	single["aggregate"] = {}
	single["table"]["rows"] = []
	assert_eq(CommentaryConsequences.break_line(single, "et_break",
		{"home_goals": 1, "away_goals": 0, "abandoned": false}),
		"EXTRA TIME · HOM LEAD 1–0", "single-leg extra time read wrong")
	assert_eq(CommentaryConsequences.break_line(single, "et_break",
		{"home_goals": 1, "away_goals": 1, "abandoned": false}),
		"LEVEL · EXTRA TIME DECIDES IT", "a level single-leg extra time read wrong")
	var ko := ctx.duplicate(true)
	ko["knockout"] = true
	ko["aggregate"] = {}
	ko["table"] = {"rows": [], "by_club": {}}
	assert_eq(CommentaryConsequences.break_line(ko, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false}), "HOM THROUGH · AWY OUT",
		"a decisive single-leg tie read wrong")
	assert_eq(CommentaryConsequences.break_line(ko, "full_time",
		{"home_goals": 0, "away_goals": 1, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false}), "AWY THROUGH · HOM OUT",
		"an away single-leg win read wrong")
	var early_leg := ctx.duplicate(true)
	early_leg["knockout"] = true
	(early_leg["aggregate"] as Dictionary)["leg"] = 1
	(early_leg["aggregate"] as Dictionary)["legs"] = 2
	early_leg["table"] = {"rows": [], "by_club": {}}
	assert_eq(CommentaryConsequences.break_line(early_leg, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false}), "",
		"a first leg claimed progression")
	var winless := ctx.duplicate(true)
	winless["knockout"] = false
	winless["aggregate"] = {}
	winless["breakers"] = []
	winless["streaks"] = {"home": {}, "away": {"kind": "winless", "run": 5,
		"club_abbr": "AWY", "club_name": "Away Club", "club_id": "A1"}}
	assert_eq(CommentaryConsequences.break_line(winless, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false}), "AWY WINLESS IN 6",
		"a winless run did not extend")
	var bottom := ctx.duplicate(true)
	bottom["knockout"] = false
	bottom["aggregate"] = {}
	bottom["streaks"] = {"home": {}, "away": {}}
	bottom["relegation_places"] = 1
	bottom["table"] = {
		"rows": [
			{"club_id": "OTH", "club_name": "Other", "club_abbr": "OTH", "played": 10,
				"won": 4, "drawn": 0, "lost": 6, "gf": 20, "ga": 10, "points": 12, "position": 1},
			{"club_id": "H1", "club_name": "Home", "club_abbr": "HOM", "played": 10,
				"won": 3, "drawn": 0, "lost": 7, "gf": 10, "ga": 5, "points": 9, "position": 2},
			{"club_id": "A1", "club_name": "Away", "club_abbr": "AWY", "played": 10,
				"won": 3, "drawn": 0, "lost": 7, "gf": 10, "ga": 6, "points": 9, "position": 3},
		],
		"by_club": {"OTH": {"position": 1}, "H1": {"position": 2}, "A1": {"position": 3}},
		"wins_first": false, "competition_id": "PL",
	}
	var drop := CommentaryConsequences.break_line(bottom, "half_time",
		{"home_goals": 0, "away_goals": 2, "abandoned": false})
	assert_true(drop.begins_with("AS IT STANDS:"), "a drop line was not provisional: " + drop)
	var top_rows := bottom.duplicate(true)
	top_rows["table"]["rows"] = [
		{"club_id": "OTH", "club_name": "Other", "club_abbr": "OTH", "played": 10,
			"won": 3, "drawn": 2, "lost": 5, "gf": 10, "ga": 10, "points": 11, "position": 1},
		{"club_id": "H1", "club_name": "Home", "club_abbr": "HOM", "played": 10,
			"won": 3, "drawn": 0, "lost": 7, "gf": 8, "ga": 6, "points": 9, "position": 2},
		{"club_id": "A1", "club_name": "Away", "club_abbr": "AWY", "played": 10,
			"won": 2, "drawn": 2, "lost": 6, "gf": 8, "ga": 12, "points": 8, "position": 3},
	]
	top_rows["table"]["by_club"] = {"OTH": {"position": 1}, "H1": {"position": 2},
		"A1": {"position": 3}}
	var top := CommentaryConsequences.break_line(top_rows, "half_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	assert_true(top.contains("HOM") or top.contains("AS IT STANDS:"),
		"an upward table move went missing: " + top)


func _narr_seed_state(fx: Dictionary, sides: Dictionary) -> void:
	var starter: Dictionary = sides["home_xi"][0]
	var pid := str(starter["id"])
	var home_id := str(fx["home_club_id"])
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red) VALUES (?, 'PL', ?, 1, 10, 12, 2, 3, 0) "
		+ "ON CONFLICT(player_id, competition_id, club_id) DO UPDATE SET goals = 12, "
		+ "assists = 2, apps = 10;", [pid, home_id])
	for i in range(3):
		PLDatabase.execute(
			"INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
			+ "goals, assists, yellow, red, own_goal, result) VALUES "
			+ "(?, ?, ?, 1, 7.0, 1, 0, 0, 0, 0, 'W') ON CONFLICT(player_id, fixture_id) "
			+ "DO UPDATE SET goals = 1;",
			[pid, "cf-%d" % i, "2026-12-0%d" % (i + 1)])
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;", [pid, home_id])
	PLDatabase.execute(
		"INSERT INTO player_history (player_id, season_index, club_id, competition_id, kind, "
		+ "from_date, to_date) VALUES (?, 1, ?, 'PL', 'spell', '2020-01-01', '2021-06-30') "
		+ "ON CONFLICT(player_id, season_index, club_id, kind) DO NOTHING;",
		[pid, str(fx["away_club_id"])])

func _narr_clean_state(fx: Dictionary, sides: Dictionary) -> void:
	var pid := str((sides["home_xi"][0] as Dictionary)["id"])
	PLDatabase.execute(
		"DELETE FROM league_player_stat WHERE player_id = ? AND competition_id = 'PL';", [pid])
	PLDatabase.execute("DELETE FROM player_form WHERE player_id = ?;", [pid])
	PLDatabase.execute(
		"DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';", [pid])
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [pid])

func test_friendly_abandon_and_shootout_boundaries_pass_the_oracle() -> void:
	var friendly := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_true(bool(CommentaryConstraints.scan("boundary", friendly).get("ok", false)),
		"a friendly context breached the boundary invariant")
	var ctx := _narr_priority_ctx()
	assert_true(bool(CommentaryConstraints.scan("boundary", ctx).get("ok", false)),
		"an abandoned or live-shootout consequence breached the boundary invariant")
	var truth := CommentaryConstraints.scan("truth", ctx)
	assert_true(bool(truth.get("ok", false)),
		"the break claims breached truth: %s" % str(truth.get("breaches", [])))
	var truth_knockout := ctx.duplicate(true)
	truth_knockout["knockout"] = true
	var truth2 := CommentaryConstraints.scan("truth", truth_knockout)
	assert_true(bool(truth2.get("ok", false)),
		"the knockout break claims breached truth: %s" % str(truth2.get("breaches", [])))
	var truth_final := truth_knockout.duplicate(true)
	truth_final["final"] = true
	var truth3 := CommentaryConstraints.scan("truth", truth_final)
	assert_true(bool(truth3.get("ok", false)),
		"the trophy break claims breached truth: %s" % str(truth3.get("breaches", [])))
	var truth_streak := ctx.duplicate(true)
	truth_streak["streaks"] = {"home": {"kind": "unbeaten", "run": 5,
		"club_abbr": "HOM"}, "away": {}}
	var truth4 := CommentaryConstraints.scan("truth", truth_streak)
	assert_true(bool(truth4.get("ok", false)),
		"the streak break claims breached truth: %s" % str(truth4.get("breaches", [])))

func test_the_narrative_context_keeps_the_same_match_seed() -> void:
	var fx := _narr_fixture("PL", 19)
	var sides := _sides(fx)
	var ctx := _build(fx, sides)
	_narr_clean_state(fx, sides)
	var payload := {
		"seed": 4242,
		"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
		"sides": {"home": sides["home_xi"], "away": sides["away_xi"]},
		"context": ctx,
	}
	var report := CommentaryConstraints.scan("rng", payload)
	assert_true(bool(report.get("ok", false)),
		"the narrative context changed the seeded match: %s" % str(report.get("breaches", [])))

func test_the_rng_invariant_holds_across_seeds_and_with_stakes() -> void:
	var fx := _narr_fixture("PL", 19)
	var sides := _sides(fx)
	var ctx := _build(fx, sides)
	ctx["stakes_line"] = "1ST v 2ND · TITLE SIX-POINTER"
	for seed_value in [31, 47]:
		var payload := {
			"seed": seed_value,
			"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
			"sides": {"home": sides["home_xi"], "away": sides["away_xi"]},
			"context": ctx,
		}
		var report := CommentaryConstraints.scan("rng", payload)
		assert_true(bool(report.get("ok", false)),
			"seed %d diverged under the narrative wrapper: %s"
			% [seed_value, str(report.get("breaches", []))])

func test_truth_and_priority_pass_on_a_built_context() -> void:
	var fx := _narr_fixture("PL", 19)
	var sides := _sides(fx)
	_narr_seed_state(fx, sides)
	var ctx := _build(fx, sides)
	var truth := CommentaryConstraints.scan("truth", ctx)
	assert_true(bool(truth.get("ok", false)),
		"a built league context broke a break-card claim: %s" % str(truth.get("breaches", [])))
	var priority := CommentaryConstraints.scan("priority", ctx)
	assert_true(bool(priority.get("ok", false)),
		"a built context broke subplot ordering: %s" % str(priority.get("breaches", [])))
	var knockout := ctx.duplicate(true)
	knockout["knockout"] = true
	knockout["table"]["rows"] = []
	knockout["aggregate"] = {
		"tie_home": str(fx["home_club_id"]), "tie_away": str(fx["away_club_id"]),
		"tie_home_name": str(TeamData.get_team(str(fx["home_club_id"])).get("name", "")),
		"tie_away_name": str(TeamData.get_team(str(fx["away_club_id"])).get("name", "")),
		"tie_home_abbr": str(ctx["home_abbr"]), "tie_away_abbr": str(ctx["away_abbr"]),
		"home_goals": 1, "away_goals": 1, "leg": 2, "legs": 2, "level": true,
		"has_aggregate": true, "fixture_home": str(fx["home_club_id"]),
		"fixture_away": str(fx["away_club_id"]), "final": false,
	}
	var truth_ko := CommentaryConstraints.scan("truth", knockout)
	assert_true(bool(truth_ko.get("ok", false)),
		"knockout break claims broke truth: %s" % str(truth_ko.get("breaches", [])))
	var final_ctx := knockout.duplicate(true)
	final_ctx["final"] = true
	var truth_final := CommentaryConstraints.scan("truth", final_ctx)
	assert_true(bool(truth_final.get("ok", false)),
		"trophy break claims broke truth: %s" % str(truth_final.get("breaches", [])))
	_narr_clean_state(fx, sides)

func test_boundary_and_priority_pass_on_friendlies_and_unavailable_players() -> void:
	var friendly := MatchNarrativeContext.build("ENG-MUN1", "ENG-MCI1", {}, null)
	var boundary := CommentaryConstraints.scan("boundary", friendly)
	assert_true(bool(boundary.get("ok", false)),
		"a friendly broke the boundary invariant: %s" % str(boundary.get("breaches", [])))
	var fx := _narr_fixture("PL", 19)
	var sides := _sides(fx)
	var starter: Dictionary = sides["home_xi"][0]
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;",
		[starter["id"], str(fx["home_club_id"])])
	var out_sides := sides.duplicate(true)
	(out_sides["home_absences"] as Array).append({"player_id": str(starter["id"]),
		"kind": "suspension", "name": str(starter["name"]), "label": "1 MATCH"})
	var ctx := _build(fx, out_sides)
	var priority := CommentaryConstraints.scan("priority", ctx)
	assert_true(bool(priority.get("ok", false)),
		"an unavailable starter read in the subplots: %s" % str(priority.get("breaches", [])))
	for raw in ctx.get("subplots", []):
		assert_ne(str((raw as Dictionary).get("entity_id", "")), str(starter["id"]),
			"a player already shown in OUT read in the subplots")
	var boundary_ctx := CommentaryConstraints.scan("boundary", ctx)
	assert_true(bool(boundary_ctx.get("ok", false)),
		"an abandoned or live shootout broke the boundary: %s"
		% str(boundary_ctx.get("breaches", [])))
	_narr_clean_state(fx, sides)

func test_constraints_oracle_cover_remaining_scans() -> void:
	var bad := CommentaryConstraints.scan("mystery", {})
	assert_false(bool(bad.get("ok", true)), "an unknown scope passed the oracle")
	assert_true(bool(CommentaryConstraints.scan("rng", {}).get("ok", false)),
		"an empty rng scan failed")
	assert_true(bool(CommentaryConstraints.scan("truth", {}).get("ok", false)),
		"an empty truth scan failed")
	assert_true(bool(CommentaryConstraints.scan("priority", {}).get("ok", false)),
		"an empty priority scan failed")
	assert_true(bool(CommentaryConstraints.scan("boundary", {}).get("ok", false)),
		"an empty boundary scan failed")
	var agg := _narr_priority_ctx()
	var agg_truth := CommentaryConstraints.scan("truth", agg)
	assert_true(bool(agg_truth.get("ok", false)),
		"an aggregate context broke truth: %s" % str(agg_truth.get("breaches", [])))
	var leader := agg.duplicate(true)
	(leader["aggregate"] as Dictionary)["home_goals"] = 3
	(leader["aggregate"] as Dictionary)["away_goals"] = 1
	var leader_truth := CommentaryConstraints.scan("truth", leader)
	assert_true(bool(leader_truth.get("ok", false)),
		"an aggregate leader broke truth: %s" % str(leader_truth.get("breaches", [])))
	var empty_agg := agg.duplicate(true)
	empty_agg["aggregate"] = {}
	empty_agg["table"] = {"rows": [], "by_club": {}}
	var et_truth := CommentaryConstraints.scan("truth", empty_agg)
	assert_true(bool(et_truth.get("ok", false)),
		"an extra-time line broke truth: %s" % str(et_truth.get("breaches", [])))
	var single_ko := agg.duplicate(true)
	single_ko["knockout"] = true
	single_ko["aggregate"] = {}
	single_ko["table"] = {"rows": [], "by_club": {}}
	single_ko["streaks"] = {"home": {}, "away": {}}
	var single_truth := CommentaryConstraints.scan("truth", single_ko)
	assert_true(bool(single_truth.get("ok", false)),
		"a single-leg tie broke truth: %s" % str(single_truth.get("breaches", [])))
	var table_ctx := agg.duplicate(true)
	table_ctx["aggregate"] = {}
	table_ctx["knockout"] = false
	table_ctx["streaks"] = {"home": {}, "away": {}}
	var table_truth := CommentaryConstraints.scan("truth", table_ctx)
	assert_true(bool(table_truth.get("ok", false)),
		"a table context broke truth: %s" % str(table_truth.get("breaches", [])))
	var winless := table_ctx.duplicate(true)
	winless["streaks"] = {"home": {}, "away": {"kind": "winless", "run": 5,
		"club_abbr": "AWY"}}
	var winless_truth := CommentaryConstraints.scan("truth", winless)
	assert_true(bool(winless_truth.get("ok", false)),
		"a winless streak broke truth: %s" % str(winless_truth.get("breaches", [])))
	var footer := CommentaryConstraints.scan("boundary", agg)
	assert_true(bool(footer.get("ok", false)),
		"an abandoned boundary broke: %s" % str(footer.get("breaches", [])))


func test_the_watch_builds_one_snapshot_and_discards_it_on_back_and_skip() -> void:
	var fx := _narr_fixture()
	assert_false(fx.is_empty(), "the season has no pending league fixture")
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	var host := LeagueHost.new()
	host.attach(game)
	host.season = season
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var fixture_id := str(fx["id"])
	var starter: Dictionary = LineupSelection.choose(TeamData.get_team(home), "PL", "").get(
		"xi", [])[0]
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, "
		+ "yellow_mark) VALUES (?, 'PL', ?, 4, 0) ON CONFLICT(player_id, competition_id) "
		+ "DO UPDATE SET yellows = 4, yellow_mark = 0;", [starter["id"], home])
	host.watch.on_match_requested(home, away, fixture_id)
	assert_false(game.narrative_context.is_empty(),
		"the watch briefing built no narrative snapshot")
	assert_false(bool(game.narrative_context.get("friendly", true)),
		"a league watch narrative read as a friendly")
	var asked: Dictionary = game.prematch.asked
	assert_eq(var_to_str(asked.get("narrative", {})), var_to_str(game.narrative_context),
		"the briefing and the live snapshot are not the same context")
	assert_gte((game.narrative_context.get("table", {}).get("rows", []) as Array).size(),
		10, "the watch snapshot lost the table")
	var banned := false
	for raw in game.narrative_context.get("subplots", []):
		var item: Dictionary = raw
		if str(item.get("category", "")) == "BAN RISK" \
				and str(item.get("entity_id", "")) == str(starter["id"]):
			banned = true
	assert_true(banned, "a league watch snapshot carried no live subplot")
	var before := PLDatabase.query_count
	var cc := CommentaryContext.new(game.narrative_context)
	cc.narrate("kickoff", 1, {"team_name": "Home"})
	cc.narrate("goal", 2, {"player": "Scorer", "own_goal": false, "penalty": false,
		"team_short": str(game.narrative_context.get("home_short", "")),
		"other_short": str(game.narrative_context.get("away_short", "")),
		"home_short": str(game.narrative_context.get("home_short", "")),
		"away_short": str(game.narrative_context.get("away_short", "")),
		"home_goals": 1, "away_goals": 0, "minute": 30})
	CommentaryContext.break_line(game.narrative_context, "full_time",
		{"home_goals": 1, "away_goals": 0, "abandoned": false})
	HudMatchContext.read_scene(game)
	assert_eq(PLDatabase.query_count, before,
		"a live frame touched SQLite after the briefing snapshot")
	host.watch.back_from_briefing()
	assert_true(game.narrative_context.is_empty(), "BACK kept the narrative snapshot")
	host.watch.on_match_requested(home, away, fixture_id)
	assert_false(game.narrative_context.is_empty(), "the second briefing built nothing")
	season.watching_fixture = "not-this-fixture"
	host.watch.skip_briefing()
	assert_true(game.narrative_context.is_empty(), "SKIP kept the narrative snapshot")
	season.watching_fixture = ""
	host.watch.on_match_requested(home, away, fixture_id)
	assert_false(game.narrative_context.is_empty(), "the third briefing built nothing")
	host.watch.clear()
	assert_true(game.narrative_context.is_empty(), "clearing the watch kept the snapshot")
	PLDatabase.execute(
		"DELETE FROM league_discipline WHERE player_id = ? AND competition_id = 'PL';",
		[starter["id"]])
	game.free()

func test_a_single_match_briefing_sets_and_clears_a_friendly_snapshot() -> void:
	var game := StubGame.new()
	game.prematch = StubPreMatch.new()
	var sheet := FixtureSheet.new(game)
	sheet.confirm("ENG-MUN1", "ENG-MCI1")
	assert_true(bool(game.narrative_context.get("friendly", false)),
		"a single-match briefing did not build a friendly snapshot")
	assert_true((game.narrative_context.get("subplots", []) as Array).is_empty(),
		"a single-match briefing carried subplots")
	assert_eq(str(game.narrative_context.get("stakes_line", "")), "",
		"a single-match briefing carried stakes copy")
	sheet.back_from_briefing()
	assert_true(game.narrative_context.is_empty(),
		"BACK from a single-match briefing kept the snapshot")
	game.selector = StubSelector.new()
	game.engine = StubEngine.new()
	sheet.confirm("ENG-MUN1", "ENG-MCI1")
	sheet.start_confirmed()
	assert_true(game.match_started, "KICK OFF did not start the single match")
	assert_true(bool(game.matched_narrative.get("friendly", false)),
		"the single match started without its friendly snapshot")
	game.free()

func test_pre_match_news_and_quotes_use_the_narrative_tags() -> void:
	var home := TeamData.get_team("ENG-ARS1")
	var away := TeamData.get_team("ENG-MCI1")
	var knockout := PreMatchCopy.news(5, home, away, {
		"storyline_tag": "KNOCKOUT", "round": "first qualifying round, 2nd leg",
		"storyline_detail": "The tie is level at 1–1 on aggregate.", "venue": "Emirates"})
	assert_eq(str(knockout["title"]), PreMatchCopy.NEWS_TITLE_CUP,
		"a knockout tie lost its news title")
	assert_true(str(knockout["line"]).contains("level at 1–1"),
		"the knockout blurb lost the aggregate detail: " + str(knockout["line"]))
	var pressure := PreMatchCopy.news(5, home, away, {
		"storyline_tag": "HOT SEAT",
		"storyline_detail": "Arsenal manager M. Arteta is under pressure.", "venue": "Emirates"})
	assert_eq(str(pressure["title"]), PreMatchCopy.NEWS_TITLE_PRESSURE,
		"a hot seat lost its news title")
	assert_eq(str(pressure["line"]), "Arsenal manager M. Arteta is under pressure.",
		"the pressure blurb lost its detail")
	var streak := PreMatchCopy.news(5, home, away, {
		"storyline_tag": "STREAK",
		"storyline_detail": "Manchester City are unbeaten in 6.", "venue": "Emirates"})
	assert_eq(str(streak["title"]), PreMatchCopy.NEWS_TITLE_STREAK,
		"a streak lost its news title")
	assert_eq(str(streak["line"]), "Manchester City are unbeaten in 6.",
		"the streak blurb lost its detail")
	var locker := PreMatchCopy.quote(4, home, away, {"knockout": true, "position": 2})
	assert_true(PreMatchCopy.KNOCKOUT_LINES.has(str(locker["line"])),
		"a knockout tie took an ordinary quote pack: " + str(locker["line"]))
	var seat := PreMatchCopy.quote(4, home, away, {"pressure": true, "position": 8})
	assert_true(PreMatchCopy.SEAT_PRESSURE_LINES.has(str(seat["line"])),
		"a manager under pressure took an ordinary quote pack: " + str(seat["line"]))
	var title := PreMatchCopy.quote(4, home, away, {"title_race": true, "position": 2})
	assert_true(PreMatchCopy.TITLE_LINES.has(str(title["line"])),
		"a top-four meeting took an ordinary quote pack: " + str(title["line"]))
	var unbeaten := PreMatchCopy.quote(4, home, away, {
		"form": "DDDDD", "unbeaten": 6, "position": 6})
	assert_true(PreMatchCopy.UNBEATEN_LINES.has(str(unbeaten["line"])),
		"an unbeaten run took an ordinary quote pack: " + str(unbeaten["line"]))

func test_the_briefing_model_returns_the_shared_narrative_and_positions() -> void:
	var fx := _narr_fixture()
	var view := PreMatchModel.build(str(fx["home_club_id"]), str(fx["away_club_id"]),
		fx, season)
	var narrative: Dictionary = view.get("narrative", {})
	assert_false(narrative.is_empty(), "the briefing model lost its narrative context")
	assert_false(bool(narrative.get("friendly", true)), "a league briefing read as friendly")
	var by_club: Dictionary = narrative.get("table", {}).get("by_club", {})
	if not by_club.is_empty():
		var home_id := str(fx["home_club_id"])
		var away_id := str(fx["away_club_id"])
		assert_eq(int(view["home_position"]),
			int((by_club.get(home_id, {}) as Dictionary).get("position", 0)),
			"the briefing read a different home place from the snapshot")
		assert_eq(int(view["away_position"]),
			int((by_club.get(away_id, {}) as Dictionary).get("position", 0)),
			"the briefing read a different away place from the snapshot")
	assert_true(str((view["news"] as Dictionary).get("line", "")) != "",
		"the briefing lost its news line")
	assert_true(str((view["home_quote"] as Dictionary).get("line", "")) != "",
		"the briefing lost its manager quote")
	var friendly := PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_true(bool(friendly.get("narrative", {}).get("friendly", false)),
		"a single match briefing did not degrade to a friendly snapshot")
	assert_true((friendly.get("narrative", {}).get("subplots", []) as Array).is_empty(),
		"a single match briefing carried subplots")

func test_giant_killing_news_outranks_knockout_and_keeps_aggregate_once() -> void:
	var facts := {"underdog_name": "Wrexham", "giant_name": "Arsenal",
		"underdog_side": "home", "reason": "tier_gap", "gap": 2, "gap_basis": "tier",
		"underdog_tier": 3, "giant_tier": 1}
	var ctx := {"friendly": false, "knockout": true, "final": false, "stage": "R3",
		"competition_id": "FAC", "giant_killing": facts,
		"aggregate": {"has_aggregate": true, "home_goals": 2, "away_goals": 1,
			"tie_home_name": "Wrexham", "tie_away_name": "Arsenal"},
		"subplots": []}
	MatchNarrativeLines.apply(ctx)
	assert_eq(str(ctx["news_tag"]), "GIANT-KILLING",
		"the giant-killing did not outrank generic knockout news")
	assert_eq(str(ctx["news_detail"]), "Wrexham lead 2–1 on aggregate.",
		"the giant-killing news lost the aggregate sentence")
	var aggregate_subplots := 0
	for raw in ctx["subplots"]:
		if str((raw as Dictionary).get("category", "")) == "AGGREGATE":
			aggregate_subplots += 1
	assert_eq(aggregate_subplots, 0, "the aggregate repeated as a subplot")
	for stage in ["SF", "F"]:
		var blocked := ctx.duplicate(true)
		blocked["stage"] = stage
		blocked["final"] = stage == "F"
		assert_eq(MatchNarrativeLines.news_tag(blocked), "KNOCKOUT",
			"a %s tie kept giant-killing news" % stage)
	var home := {"name": "Wrexham", "stadium": "Racecourse Ground"}
	var away := {"name": "Arsenal", "stadium": "Emirates"}
	var news := PreMatchCopy.news(5, home, away, {"friendly": false,
		"storyline_tag": "GIANT-KILLING", "storyline_detail": str(ctx["news_detail"]),
		"giant_killing": facts, "venue": "Racecourse Ground", "round": "FA Cup"})
	assert_eq(str(news["title"]), "GIANT-KILLING", "the news title is not GIANT-KILLING")
	assert_eq(str(news["line"]),
		"Tier-3 Wrexham host Tier-1 Arsenal at Racecourse Ground — Arsenal sit 2 divisions higher. Wrexham lead 2–1 on aggregate.",
		"the giant-killing news body drifted")
	var view := PreMatchModel.build("ENG-MUN1", "ENG-MCI1", {}, null)
	assert_true((view["narrative"] as Dictionary).has("giant_killing"),
		"the briefing narrative did not carry the giant-killing facts")


func test_the_narrator_falls_back_to_the_plain_renderer_for_friendlies() -> void:
	var fields := {"team_name": "Manchester United"}
	var plain := CommentaryRender.render("kickoff", 3, fields)
	for ctx in [{}, {"friendly": true, "stakes_line": "1ST v 2ND · DERBY DAY"}]:
		var narrator := CommentaryContext.narrator(ctx)
		assert_eq(str(narrator.call("kickoff", 3, fields)), plain,
			"a friendly narrator did not fall back to the plain line")
	var stakes := {"friendly": false, "stakes_line": "1ST v 2ND · TITLE SIX-POINTER"}
	var lively := CommentaryContext.narrator(stakes)
	assert_ne(str(lively.call("kickoff", 3, fields)), plain,
		"a competitive narrator did not use the stakes opener")


func test_the_briefing_pitch_seats_shirtless_rows_in_row_order() -> void:
	var formation := "3-4-2-1"
	var team := {"formation": formation, "color": Color(0.2, 0.2, 0.2)}
	var xi: Array = []
	var roles: Array = Formations.jobs(formation)
	for i in range(roles.size()):
		xi.append({"id": "row%d" % i, "name": "Row %d" % i, "number": i + 1,
			"role": str(roles[i])})
	var rect := Rect2(Vector2.ZERO, Vector2(420.0, 280.0))
	var slots: Array = PreMatchPitch._slots(rect, team, xi, false)
	assert_eq(slots.size(), xi.size(), "the briefing lost a player")
	for i in range(slots.size()):
		var at: Vector2 = (slots[i] as Dictionary)["at"]
		var want: Vector2 = Formations.slot_at(formation, i)
		assert_almost_eq(at.x, want.x * rect.size.x, 0.01,
			"briefing row %d left its row-order slot" % (i + 1))
		assert_almost_eq(at.y, want.y * rect.size.y, 0.01,
			"briefing row %d left its row-order slot" % (i + 1))


func test_the_briefing_pitch_keeps_explicit_shirts() -> void:
	var formation := "4-2-3-1"
	var team := {"formation": formation, "color": Color(0.2, 0.2, 0.2)}
	var xi: Array = []
	var roles: Array = Formations.jobs(formation)
	for i in range(roles.size()):
		xi.append({"id": "row%d" % i, "name": "Row %d" % i, "number": i + 1,
			"role": str(roles[i]), "shirt": ((i + 4) % 11) + 1})
	var rect := Rect2(Vector2.ZERO, Vector2(420.0, 280.0))
	var slots: Array = PreMatchPitch._slots(rect, team, xi, false)
	for i in range(slots.size()):
		var shirt := int((xi[i] as Dictionary)["shirt"])
		var at: Vector2 = (slots[i] as Dictionary)["at"]
		var want: Vector2 = Formations.slot_at(formation, shirt - 1)
		assert_almost_eq(at.x, want.x * rect.size.x, 0.01,
			"briefing shirt %d left its own slot" % shirt)
		assert_almost_eq(at.y, want.y * rect.size.y, 0.01,
			"briefing shirt %d left its own slot" % shirt)
