extends SceneTree

## Evidence capture for the Teams of Interest sheet as a Control tree (#514).
##
## Boots the real game scene, builds a generated season, follows a club, types a
## search, and writes the poses the sheet shows: the desktop form, the search
## holding focus with its caret, and the same sheet at handheld scale. Prints
## each pose's strip geometry so the evidence page carries numbers too.
##
##   godot --path . --resolution 1600x900 --script res://tools/interest_board_shots.gd

const SEED := 2030
const CLUB := "ENG-MUN1"
const QUERY := "man"

var scene = null
var league: LeagueHost = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	league = scene.menus.league
	var season := LeagueSeason.create("Interest Board", "generated", "fixture_days", SEED)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	season.advance()
	season.advance()
	league.show_season(season)
	season.set_interest(CLUB, true)
	league.screen.refresh()
	await _shot("ui514_interest_hub")
	LeaguePanelDoors.nav(league.screen, "interest")
	league.screen.state.interest_query = QUERY
	league.screen.refresh()
	await _shot("ui514_interest_desk")
	_print_strip("desk")
	league.screen.focus.take(LeagueFieldFocus.INTEREST,
		LeagueFieldFocus.field_rect(league.screen, LeagueFieldFocus.INTEREST),
		QUERY, float(league.screen.ui_scale))
	league.screen.refresh()
	await _shot("ui514_interest_desk_focus")
	league.screen.focus.blur()
	league.screen.refresh()
	await _phone()
	await _shot("ui514_interest_phone")
	_print_strip("phone")
	await _desktop()
	print("EXIT season=", season.save.slug, " interests=", season.record.interest.interests())
	quit()

func _desktop() -> void:
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()
	await _frames(2)
	if league.screen.mode == LeagueScreen.MODE_INTEREST:
		league.screen.refresh()

func _phone() -> void:
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	await _frames(2)
	if league.screen.mode == LeagueScreen.MODE_INTEREST:
		league.screen.refresh()
	await _frames(2)

func _print_strip(label: String) -> void:
	var strip: InterestBoard = league.screen.sheet_interest.strip
	var shown := 0
	for node in strip._results:
		if (node as Control).visible:
			shown += 1
	print("STRIP ", label, " query=", league.screen.state.interest_query,
		" size=", strip.size, " results=", shown,
		" clubs=", strip._clubs.size(), " removes=", strip._removes.size(),
		" field=", strip._field.get_rect(), " caret=", strip._caret.visible)

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

func _shot(name: String) -> void:
	await _frames(4)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	print("SHOT ", name)
