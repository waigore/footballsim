extends SceneTree

## Evidence capture for issue #1252: the live-sim manager card shows a whole
## substitution or tactics announcement. Body lines word-wrap to the card's
## content width, the card grows with the wrapped rows, and it still clears the
## control bar and the fixture panel.
##
## Boots the real game scene, feeds the HUD the same events the match engines
## raise, and shoots:
##
##   * a desktop substitution with a line longer than the old 44-character cut,
##   * a desktop tactics card whose changes each wrap,
##   * the same substitution in the phone design space.
##
## Writes a PNG per pose into `res://shots/` and prints the card box, the
## wrapped rows and the control-bar rect it shot.
## Run it on a display; a headless run has no frame to read back.
##
##   godot --path . --script res://tools/manager_card_shots.gd

const SUB_TEXT := "Rúben Amorim makes his move — Mason Mount replaces Bruno Fernandes."
const SUB_MANAGER := "R. Amorim"
const TACTICS := [
	"Mentality switched from balanced to very attacking",
	"Defensive line pushed up by six metres",
	"Width widened to the touchline",
]

var scene = null

func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	scene.menus.close()
	scene.hud_layer.visible = true
	scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	await _frames(4)
	if scene.prematch != null and scene.prematch.is_open():
		scene.prematch.screen.click("kick")
		await _frames(2)
	scene.paused = true
	scene.engine.clock = 61.0 * 60.0
	scene.engine.half = 2
	scene.engine.score[0] = 1
	scene.engine.score[1] = 1
	scene.hud.set_hud_visible(true, true)
	await _card(9101, {
		"type": "substitution", "team": 0, "minute": 61, "manager": SUB_MANAGER,
		"text": SUB_TEXT, "window": 1, "at_half_time": false,
	})
	await _shot("issue1252_desktop_substitution")
	_print_card("desktop substitution")
	await _card(9102, {
		"type": "tactics", "team": 0, "minute": 67, "manager": SUB_MANAGER,
		"changes": TACTICS, "formation": "4-3-3", "mentality": "very_attacking",
	})
	await _shot("issue1252_desktop_tactics")
	_print_card("desktop tactics")
	scene.dev.ui_scale = 2.2
	scene._sync_overlay_scale()
	scene.hud.set_hud_visible(true, true)
	await _card(9103, {
		"type": "substitution", "team": 0, "minute": 61, "manager": SUB_MANAGER,
		"text": SUB_TEXT, "window": 1, "at_half_time": false,
	})
	await _shot("issue1252_phone_substitution")
	_print_card("phone substitution")
	scene.hud.manager_card.dismiss()
	print("EXIT touch=", scene.hud.touch, " scale=", scene.hud_scale)
	quit()

func _card(id: int, ev: Dictionary) -> void:
	var card = scene.hud.manager_card
	card.ev_id = -1
	card.card = {}
	card.hold = 0.0
	var wire: Dictionary = ev.duplicate(true)
	wire["id"] = id
	scene.engine.events.append(wire)
	card.tick(0.1, scene.engine, scene.hud.game)
	scene.hud.queue_redraw()
	await _frames(2)

func _print_card(label: String) -> void:
	var card = scene.hud.manager_card
	var vp: Vector2 = scene.hud.design_vp()
	var bar: Rect2 = HudLayout.controls_rect(vp)
	print("%s: design vp=%s card=%s bar=%s" % [label, vp, card.box, bar])
	print("  clears bar=%s clears fixture=%s" % [
		not card.box.intersects(bar), not card.box.intersects(Rect2(0, 0, 300, 120))])
	var rows: Array = card.wrapped_rows(scene.engine, scene.hud.f_med, vp)
	for i in range(rows.size()):
		print("  row %d: %s" % [i, str(rows[i])])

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
	print("SHOT ", name, " ", img.get_size())