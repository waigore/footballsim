extends "res://tools/shots/harness.gd"

## Evidence capture for the Players of Interest sheet and the season brief
## (#1377 / #1380). Boots the real game scene, stars a player, and writes the
## desktop sheet, the search holding focus, and the same sheet at handheld
## scale. Then rolls the season and captures the post-retirement brief when a
## starred player retires. Prints the strip geometry so the evidence page
## carries numbers too.
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/player_interest_shots.gd

const SEED := 2044
const CLUB := "ENG-MUN1"
const QUERY := "mar"

var league: LeagueHost = null

func _initialize() -> void:
	boot()
	await _frames(3)
	league = scene.menus.league
	var season := LeagueSeason.create("Players of Interest", "generated", "fixture_days", SEED)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	season.advance()
	season.advance()
	league.show_season(season)
	var player_id := _top_player(CLUB)
	season.set_player_interest(player_id, true)
	league.screen.refresh()
	LeaguePanelDoors.nav(league.screen, "player_interest")
	league.screen.refresh()
	await _shot("ui1380_player_interest_desk", 4)
	_print_strip("desk")
	_type_query()
	await _shot("ui1380_player_interest_focus", 4)
	league.screen.focus.blur()
	league.screen.state.player_interest_query = ""
	league.screen.refresh()
	await scale_phone(func() -> void: _refresh())
	await _shot("ui1380_player_interest_phone", 4)
	_print_strip("phone")
	await scale_desktop(func() -> void: _refresh())
	await _brief(season, player_id)
	print("EXIT season=", season.save.slug, " starred=",
		season.record.player_interest.list())
	quit()

func _refresh() -> void:
	if league.screen.mode == LeagueScreen.MODE_PLAYER_INTEREST:
		league.screen.refresh()

func _type_query() -> void:
	league.screen.state.player_interest_query = QUERY
	league.screen.focus.take(LeagueFieldFocus.PLAYER_INTEREST,
		LeagueFieldFocus.field_rect(league.screen, LeagueFieldFocus.PLAYER_INTEREST),
		QUERY, float(league.screen.ui_scale))
	league.screen.refresh()

func _brief(season: LeagueSeason, player_id: String) -> void:
	season.record.player_interest.note_retired(player_id,
		"Marcus Rashford", "Manchester United", 34, season.save.season_label())
	season.record.player_interest.set_starred(player_id, false)
	SeasonRollover.apply(season)
	if not LeaguePlayerBrief.has_updates(season):
		print("BRIEF skipped (no pending update)")
		return
	league.screen.mode = LeagueScreen.MODE_PLAYER_BRIEF
	league.screen.refresh()
	await _shot("ui1380_player_interest_brief", 4)

func _top_player(club_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [club_id])
	return str(row.get("id", ""))

func _print_strip(label: String) -> void:
	var strip: InterestBoard = league.screen.sheet_player_interest.strip
	var shown := 0
	for node in strip._players:
		if (node as Control).visible:
			shown += 1
	print("STRIP ", label, " query=", league.screen.state.player_interest_query,
		" size=", strip.size, " players=", shown,
		" results=", strip._results.size(), " removes=", strip._removes.size(),
		" field=", strip._field.get_rect(), " caret=", strip._caret.visible)
