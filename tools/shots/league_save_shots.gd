extends "res://tools/shots/harness.gd"

## Evidence capture for the LOAD LEAGUE row and the OVERWRITE SAVE? question
## (#1340). Boots the real game, builds two saves in a scratch folder - a
## three-tier pyramid and a UEFA run - then shoots:
##
##   * LOAD LEAGUE with the id badge, the last-saved clock and CURRENT,
##   * the System sheet's OVERWRITE SAVE? for a copy that would take the open
##     save's name from another save,
##   * the wizard's OVERWRITE SAVE? for a create that would take a saved name.
##
## Writes a PNG per pose into `res://shots/` and prints the rows it painted.
## Run it on a display; a headless run has no frame to read back.
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/league_save_shots.gd

const DIR := "user://saves_shots_evidence"
const SEED := 4242

var league: LeagueHost = null

func _initialize() -> void:
	boot()
	await _frames(3)
	LeagueSave.dir = DIR
	_wipe_saves()
	league = scene.menus.league
	var first := LeagueSeason.create("Pyramid Run", "generated", "fixture_days", SEED,
		["PL", "CH", "L1"], false)
	var second := LeagueSeason.create("Europe Run", "generated", "fixture_days", SEED + 1,
		["PL"], false, [], true)
	if first == null or second == null:
		print("EXIT could not create the evidence saves")
		quit()
		return
	second.close()
	league.show_season(first)
	await _frames(3)
	league.screen.pages.open_load()
	league.screen.state.saves = LeagueSaveCatalog.list()
	league.screen.refresh()
	var target := ""
	for row in LeagueSaveCatalog.list():
		if str(row.get("name", "")) == "Europe Run":
			target = str(row.get("slug", ""))
	await _shot("issue1340_load_rows", 4)
	_print_rows(league)
	league.screen.pages.close()
	league.show_season(first)
	await _frames(3)
	league.screen.mode = LeagueScreen.MODE_SYSTEM
	league.screen.state.sys["naming"] = true
	league.screen.state.sys["name"] = "Europe Run"
	LeagueSystemActions.save_as(league.screen)
	await _shot("issue1340_save_as_question", 4)
	print("SAVE AS asked=", league.screen.overwrite.is_open(), " target=", target)
	league.screen.overwrite.cancel(league.screen)
	league.screen.pages.open_wizard()
	league.screen.state.wizard["name"] = "Europe Run"
	league.screen.refresh()
	LeagueDoors.press(league.screen, "create")
	await _shot("issue1340_create_question", 4)
	print("CREATE asked=", league.screen.overwrite.is_open())
	print("EXIT dir=", DIR)
	quit()

func _wipe_saves() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for name in DirAccess.get_files_at(DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR.path_join(name)))

func _print_rows(host: LeagueHost) -> void:
	var rows: Array = []
	for panel in host.screen.load_sheet.board.controls("save_row"):
		if not (panel as Control).visible:
			continue
		var painted := panel as Control
		rows.append("%s | %s" % [(painted.get_node("Name") as Label).text,
			(painted.get_node("Line") as Label).text])
	print("ROWS ", " ; ".join(PackedStringArray(rows)))
