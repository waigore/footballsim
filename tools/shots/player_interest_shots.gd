extends "res://tools/shots/harness.gd"

## Evidence capture for the Players of Interest sheet and the season brief
## (#1377 / #1380). Boots the real game scene, stars a player, and writes the
## desktop sheet, the search holding focus, and the same sheet at handheld
## scale. Prints the strip geometry so the evidence page carries numbers too.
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
	var player_id := _first_player(CLUB)
	season.set_player_interest(player_id, true)
	league.screen.refresh()
	LeaguePanelDoors.nav(league.screen, "player_interest")
	league.screen.refresh()
	await _shot("ui1380_player_interest_desk", 4)
	_print_strip("desk")
	league.screen.state.player_interest_query = QUERY
	league.screen.focus.take(LeagueFieldFocus.PLAYER_INTEREST,
		LeagueFieldFocus.field_rect(league.screen, LeagueFieldFocus.PLAYER_INTEREST),
		QUERY, float(league.screen.ui_scale))
	league.screen.refresh()
	await _shot("ui1380_player_interest_focus", 4)
	league.screen.focus.blur()
	league.screen.state.player_interest_query = ""
	league.screen.refresh()
	await _phone()
	await _shot("ui1380_player_interest_phone", 4)
	_print_strip("phone")
	await _desktop()
	print("EXIT season=", season.save.slug, " starred=",
		season.record.player_interest.list())
	quit()

func _first_player(club_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [club_id])
	return str(row.get("id", ""))

func _desktop() -> void:
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()
	await _frames(2)
	if league.screen.mode == LeagueScreen.MODE_PLAYER_INTEREST:
		league.screen.refresh()

func _phone() -> void:
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	await _frames(2)
	if league.screen.mode == LeagueScreen.MODE_PLAYER_INTEREST:
		league.screen.refresh()
	await _frames(2)

func _print_strip(label: String) -> void:
	var strip: LeaguePlayerBoard = league.screen.sheet_player_interest.strip
	var shown := 0
	for node in strip._players:
		if (node as Control).visible:
			shown += 1
	print("STRIP ", label, " query=", league.screen.state.player_interest_query,
		" size=", strip.size, " players=", shown,
		" results=", strip._results.size(), " removes=", strip._removes.size(),
		" field=", strip._field.get_rect(), " caret=", strip._caret.visible)
