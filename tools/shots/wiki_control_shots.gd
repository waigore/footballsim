extends "res://tools/shots/harness.gd"

## Evidence capture for #514: the encyclopedia is a Control tree now.
##
## Opens the real encyclopedia over a season and shoots the league table and a
## club page at the desktop sheet (1600 x 900) and the phone design space
## (1096 x 493). Writes a PNG per pose into `res://shots/`.
##
##   xvfb-run -a godot --path . --script res://tools/shots/wiki_control_shots.gd

func _initialize() -> void:
	boot()
	await _frames(3)
	scene.menus.close()
	await _frames(2)
	await _design(Vector2(1600.0, 900.0), false)
	scene.wiki_host.open_page(WikiModel.LEAGUE, "")
	await _frames(4)
	await _shot("issue514_wiki_league_1600")
	scene.wiki_host.screen.open(WikiModel.TEAM, "ENG-MUN1")
	await _frames(4)
	await _shot("issue514_wiki_club_1600")
	await _design(Vector2(1096.0, 493.0), true)
	scene.wiki_host.screen.open(WikiModel.LEAGUE, "")
	await _frames(4)
	await _shot("issue514_wiki_league_phone")
	print("EXIT done")
	quit()

func _design(vp: Vector2, touch: bool) -> void:
	root.size = Vector2i(roundi(vp.x), roundi(vp.y))
	await _frames(3)
	scene.dev.ui_scale = 0.0
	scene.hud_scale = 1.0
	scene.chrome_scale = 1.0
	scene.touch = touch
	scene.menus.sync(Transform2D.IDENTITY, 1.0, scene.touch)
	if scene.wiki_host != null:
		scene.wiki_host.screen.touch = scene.touch
		scene.wiki_host.sync_scale()
	await _frames(3)
