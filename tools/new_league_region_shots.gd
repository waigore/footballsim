extends SceneTree


var scene = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	scene.menus.league.open_wizard()
	await _refresh()
	_report("desktop")
	await _shot("n1027_wizard_desktop")
	scene.menus.league.screen.start.wizard_layout(scene.menus.league.screen.design_vp(),
		scene.menus.league.screen.current_view())
	LeagueDoors.press(scene.menus.league.screen, "wfloor:England")
	await _frames(3)
	_report("list")
	await _shot("n1027_wizard_list_open")
	LeagueDoors.press(scene.menus.league.screen, "wlist:close")
	await _frames(2)
	await _phone()
	_report("phone")
	await _shot("n1027_wizard_phone")
	await _phone_list()
	_report("phone_list")
	await _shot("n1027_wizard_phone_list")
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


func _phone_list() -> void:
	LeagueDoors.press(scene.menus.league.screen, "wfloor:England")
	await _frames(3)


func _report(label: String) -> void:
	var screen = scene.menus.league.screen
	var vp: Vector2 = screen.design_vp()
	var body: LeagueBody = screen.body
	var parts: Array = []
	for item in screen.buttons:
		var id := str(item["id"])
		if id == "" or not (id.begins_with("wfloor:") or id.begins_with("wcups:")
				or id.begins_with("wpick:") or id == "wuefa" or id == "create"):
			continue
		var rect: Rect2 = item["rect"]
		parts.append("%s=%.0fx%.0f@%.0f,%.0f%s" % [id, rect.size.x, rect.size.y,
			rect.position.x, rect.position.y, " D" if bool(item.get("disabled", false)) else ""])
	print("N1027 %s vp=%s body=%s scroll=%.1f pinned=%d list=%s %s" % [label, str(vp),
		str(Rect2(body.position, body.size)), body.scroll, body.pinned.size(),
		str(screen.pinned.list_open()), " ".join(PackedStringArray(parts))])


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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	img.save_png("res://shots/%s.png" % name)
	print("SHOT shots/%s.png %s" % [name, img.get_size()])
