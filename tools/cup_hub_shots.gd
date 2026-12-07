extends "res://tools/shots/harness.gd"

const SEED := 4591

func _initialize() -> void:
	boot()
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Cup Evidence", "generated", "fixture_days", SEED, ["PL"],
		true, ["England"])
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	league.show_season(season)
	var screen: LeagueScreen = league.screen
	await _shot_pose("cup_wizard", _wizard_pose.bind(league), 5)
	league.show_season(season)
	screen.click("panel")
	screen.panel.settle()
	await _shot_pose("cup_panel", _plain.bind(screen), 5)
	screen.click("nav:cups")
	await _shot_pose("cup_hub", _plain.bind(screen), 5)
	screen.click("cup:FAC")
	await _shot_pose("cup_rounds", _plain.bind(screen), 5)
	screen.click("cupbracket:FAC:R1")
	await _shot_pose("cup_bracket", _plain.bind(screen), 5)
	screen.click("cupround:FAC:QF")
	await _shot_pose("cup_bracket_qf", _plain.bind(screen), 5)
	screen.click("back")
	LeagueBusy.tick(screen)
	screen.click("cupdraw:FAC:R1")
	await _frames(30)
	await _shot_pose("cup_draw", _plain.bind(screen), 5)
	screen.click("skiptodraw")
	await _shot_pose("cup_draw_settled", _plain.bind(screen), 5)
	screen.click("back")
	LeagueBusy.tick(screen)
	await _shot_pose("cup_revealed", _plain.bind(screen), 5)
	_play_round(screen, "FAC", "R1")
	screen.pages.open_season(season)
	screen.click("panel")
	screen.panel.settle()
	screen.click("nav:cups")
	await _shot_pose("cup_hub_settled", _plain.bind(screen), 5)
	screen.click("calendar")
	await _shot_pose("cup_calendar", _calendar.bind(screen), 5)
	screen.click("back")
	LeagueBusy.tick(screen)
	var guard := 0
	while season.matches_remaining() > 0 and guard < 200:
		season.advance()
		guard += 1
	league.show_season(season)
	await _shot_pose("cup_podium", _plain.bind(screen), 5)
	_encyclopedia()
	await _shot_pose("cup_encyclopedia", _enc.bind(), 5)
	print("EXIT done")
	quit()

func _play_round(screen: LeagueScreen, competition_id: String, round_id: String) -> void:
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ?;",
			[competition_id, round_id]):
		LeagueSeasonSim.fixture(LeagueSeason.active, row)
	LeagueSeason.active.record.standings.recompute()
	screen.refresh()

func _encyclopedia() -> void:
	scene.wiki_host.open_page_over_league(WikiModel.CUP, "FAC")

func _wizard_pose(league: LeagueHost) -> void:
	scene.menus.open_menu()
	league.open_wizard()

func _calendar(screen: LeagueScreen) -> void:
	var day := ""
	for date in (screen.state.days_cache as Dictionary).keys():
		var info: Dictionary = screen.state.days_cache[date]
		var by: Dictionary = info.get("by_league", {})
		if by.has("CS") or by.has("EFLC") or by.has("FAC"):
			day = str(date)
			break
	if day != "":
		LeagueCalendar.pick(screen, day)
	screen.refresh()

func _plain(_screen: LeagueScreen) -> void:
	pass

func _enc() -> void:
	pass
