extends SceneTree

## Evidence capture for the Spanish four-tier pyramid (#1227, DR-20261206-02).
##
## Boots the real game scene, opens a generated season running the whole Spanish
## chain, and shoots: the New League floor dropdown (through Segunda Federación),
## the Primera Federación group table (Group A / Group B), the Segunda Federación
## table with its filial markers, and the podium. Writes
## `res://shots/spain_lower_<pose>.png`.
##
##   godot --path . --resolution 1600x900 --script res://tools/spain_lower_shots.gd

const SEED := 12270
const CHAIN := ["LL", "LL2", "LL3", "LL4"]

var scene = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	scene.menus.close()
	await _frames(2)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("Spain Lower Evidence", "generated", "fixture_days", SEED,
		CHAIN)
	if season == null:
		print("SKIP no season")
		quit()
		return
	_play_some(season)
	league.show_season(season)
	await _frames(3)
	await _desktop(league.screen)
	await _phone(league.screen)
	league.close()
	await _frames(2)
	print("EXIT")
	quit()


func _play_some(season: LeagueSeason) -> void:
	for i in range(6):
		var step: Dictionary = season.advance()
		if bool(step.get("complete", false)):
			break


func _desktop(screen) -> void:
	await _scale(0.0)
	await _table(screen)
	await _shot("spain_lower_ll3_group_a_1600")
	await _select(screen, "LL3", "B")
	await _shot("spain_lower_ll3_group_b_1600")
	await _select(screen, "LL4", "A")
	await _shot("spain_lower_ll4_group_a_1600")


func _table(screen) -> void:
	LeagueDoors.open_table(screen)
	await _frames(3)
	_select(screen, "LL3", "A")
	await _frames(3)


func _select(screen, league: String, group: String) -> void:
	screen.book.table.league_tab = league
	screen.book.table.group_tab = group
	screen.refresh()
	await _frames(3)


func _phone(screen) -> void:
	await _scale(maxf(scene.get_viewport().get_visible_rect().size.y / 411.0, 1.0))
	await _table(screen)
	await _shot("spain_lower_ll3_phone")


func _scale(ui_scale: float) -> void:
	scene.dev.ui_scale = ui_scale
	scene._sync_overlay_scale()
	await _frames(3)
	var screen = scene.menus.league.screen
	if screen != null and screen.is_open():
		screen.refresh()
		await _frames(3)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	await _frames(4)
	RenderingServer.force_draw(false)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped (no renderer)" % name)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped (no image)" % name)
		return
	img.save_png("res://shots/%s.png" % name)
	print("SHOT shots/%s.png %s" % [name, str(img.get_size())])
