extends SceneTree

## Evidence capture for #899: the New League pinned bar.
##
## Boots the real game scene, opens NEW LEAGUE, and shoots the sheet unscrolled
## and scrolled at a desktop window, printing every visible row the scrolling
## board paints inside the pinned bar band.
##
##   xvfb-run -a godot --path . --resolution 1600x900 --script res://tools/new_league_bar_shots.gd

var scene = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	scene.menus.league.open_wizard()
	await _refresh()
	_report("top")
	await _shot("n899_new_league_top")
	var screen = scene.menus.league.screen
	screen.body.scroll_to(minf(400.0, screen.body.max_scroll()))
	await _frames(2)
	_report("scrolled")
	await _shot("n899_new_league_scrolled")
	screen.body.scroll_to(screen.body.max_scroll())
	await _frames(2)
	_report("bottom")
	await _shot("n899_new_league_bottom")
	await _phone()
	_report("phone")
	await _shot("n899_new_league_phone")
	await _phone_bottom()
	await _shot("n899_new_league_phone_bottom")
	print("EXIT vp=%s" % scene.get_viewport().get_visible_rect().size)
	quit()


func _phone() -> void:
	var vp: Vector2 = scene.get_viewport().get_visible_rect().size
	scene.dev.ui_scale = maxf(vp.y / 411.0, 1.0)
	scene.touch = true
	scene._sync_overlay_scale()
	await _refresh()
	scene.menus.league.screen.body.scroll_to(0.0)
	await _frames(2)


func _phone_bottom() -> void:
	var body: LeagueBody = scene.menus.league.screen.body
	body.scroll_to(body.max_scroll())
	await _frames(2)


func _report(label: String) -> void:
	var screen = scene.menus.league.screen
	var vp: Vector2 = screen.design_vp()
	var body: LeagueBody = screen.body
	var bar := vp.y - body.position.y - body.size.y
	var layer: Control = body.content_layer
	var stray: Array = []
	if layer != null:
		for node in layer.get_children():
			var panel := node as Control
			if panel == null or not panel.visible or panel.size.y <= 0.0:
				continue
			var at: Vector2 = panel.position + layer.position + body.position
			if at.y + panel.size.y <= 0.0:
				continue
			if at.y >= vp.y - bar - 0.5:
				stray.append("%s@%.0f,%.0f" % [panel.name, at.x, at.y])
	print("N899 %s vp=%s body=%s bar=%.0f scroll=%.0f pinned=%d layer_strays=%d %s" % [
		label, str(vp), str(Rect2(body.position, body.size)), bar, body.scroll,
		body.pinned.size(), stray.size(), ",".join(PackedStringArray(stray.slice(0, 6)))])
	var rows: Array = []
	for item in screen.buttons:
		var id := str(item["id"])
		if not id.begins_with("wleague:"):
			continue
		var rect: Rect2 = item["rect"]
		rows.append("%s@%.0f..%.0f" % [id.substr(8), rect.position.y, rect.end.y])
	print("N899 %s leagues %s" % [label, ",".join(PackedStringArray(rows))])
	var board: StartBoard = screen.start.wizard_board
	var shown := 0
	for node in board._choices:
		if (node as Control).visible:
			shown += 1
	var loose := 0
	for node in board._buttons:
		if (node as Control).visible:
			loose += 1
	print("N899 %s board_choices=%d board_buttons=%d items=%s" % [label, shown, loose,
		str(screen.buttons.size())])


func _refresh() -> void:
	await _frames(2)
	var league: LeagueHost = scene.menus.league
	if league.screen != null and league.screen.is_open():
		league.sync(Transform2D.IDENTITY.scaled(Vector2(scene.chrome_scale, scene.chrome_scale)),
			scene.chrome_scale, scene.touch)
		league.screen.refresh()
	await _frames(2)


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
	print("SHOT shots/%s.png %s" % [name, img.get_size()])
