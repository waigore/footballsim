extends SceneTree

## Evidence capture for the dead-ball restart design (#904): the 9.15 m ring at
## a corner and a free kick, and the taker / wait / aim read out. Writes one PNG
## per pose into `res://shots/`.
##
##   godot --path . --resolution 1600x900 --script res://tools/restart_shots.gd

var scene = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(6)
	scene._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	await _frames(4)
	scene.prematch._on_kick()
	await _frames(10)
	scene.set_process(false)
	scene.actors.set_process(false)
	var eng = scene.engine
	eng.phase = "play"
	eng.clock = 1200.0
	_corner(eng)
	await _frames(20)
	_shot("restart_904_corner")
	_free_kick(eng)
	await _frames(20)
	_shot("restart_904_free_kick")
	quit()


func _corner(eng) -> void:
	var spot: Vector2 = Vector2(eng.L, 0.0)
	eng._start_restart("corner", 0, spot)
	var taker = eng.by_id.get(int(eng.restart["taker"]), null)
	print("CORNER taker=%s id=%s wait=%.1f base=%.1f" % [
		taker.name if taker != null else "?", eng.restart["taker"],
		float(eng.restart_timer), float(eng.restart["base_delay"])])
	var close := 999.0
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			close = minf(close, q.pos.distance_to(spot))
	print("CORNER nearest_opponent=%.2f m" % close)
	print("CORNER routine=%s aim_y=%.2f" % [
		eng.manager.tactics_for(0).corner_routine(), eng._corner_aim(0, spot)])
	scene.cam.position = Vector2(98.0, 12.0)
	scene.cam.zoom = Vector2(24.0, 24.0)


func _free_kick(eng) -> void:
	var spot: Vector2 = Vector2(84.0, 34.0)
	eng.phase = "play"
	eng._start_restart("free_kick", 0, spot)
	var taker = eng.by_id.get(int(eng.restart["taker"]), null)
	print("FREEKICK taker=%s id=%s wait=%.1f base=%.1f" % [
		taker.name if taker != null else "?", eng.restart["taker"],
		float(eng.restart_timer), float(eng.restart["base_delay"])])
	var close := 999.0
	var on_line := 0
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			close = minf(close, q.pos.distance_to(spot))
			if absf(q.pos.x - eng.own_goal_pos(1).x) < 0.01:
				on_line += 1
	print("FREEKICK nearest_opponent=%.2f m goal_line_stands=%d" % [close, on_line])
	scene.cam.position = Vector2(88.0, 34.0)
	scene.cam.zoom = Vector2(20.0, 20.0)


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	RenderingServer.force_draw(false)
	var img: Image = scene.get_viewport().get_texture().get_image()
	if img == null:
		print("SHOT %s skipped" % name)
		return
	var tag := ""
	if scene.dev != null and float(scene.dev.ui_scale) > 1.5:
		tag = "_phone"
	img.save_png(ProjectSettings.globalize_path("res://shots/%s%s.png" % [name, tag]))
	print("SHOT ", name, " hash=", hash(img.get_data()))
