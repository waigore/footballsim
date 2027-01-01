class_name UiRobotDriver
extends RefCounted

const DRAG_STEPS := 8

var tree: SceneTree = null
var scene: Node = null
var viewport_name := "desktop"
var seed_value := 1400
var is_touch := false
var density_tag := "1x"


func _init(tree_in: SceneTree, scene_in: Node) -> void:
	tree = tree_in
	scene = scene_in


func frames(count: int = 2) -> void:
	for i in range(count):
		await tree.process_frame


func set_viewport(name_in: String, width: int, height: int, touch_in: bool, seed_in: int) -> Dictionary:
	viewport_name = name_in
	is_touch = touch_in
	seed_value = seed_in
	seed(seed_in)
	tree.root.size = Vector2i(width, height)
	scene.touch = touch_in
	if scene.get("dev") != null:
		scene.dev.ui_scale = 1.0 if touch_in else 0.0
	scene._sync_overlay_scale()
	await frames(3)
	var dvp := active_design_vp()
	var want_portrait := height > width
	var got_portrait := dvp.y > dvp.x
	if want_portrait != got_portrait:
		return {
			"ok": false,
			"detail": "design_vp %s does not match target %dx%d orientation" % [str(dvp), width, height],
		}
	return {"ok": true, "design_vp": dvp}


func active_scale() -> float:
	var where := DebugScreens.current(scene)
	if where == "prematch" and scene.get("prematch") != null and scene.prematch.screen != null:
		return maxf(float(scene.prematch.screen.get("ui_scale")), 0.001)
	if where == "wiki" and scene.get("wiki_host") != null and scene.wiki_host.screen != null:
		return maxf(float(scene.wiki_host.screen.get("ui_scale")), 0.001)
	if where == "fixture_select" and scene.get("selector") != null:
		return maxf(float(scene.selector.get("ui_scale")), 0.001)
	if where.begins_with("league:") and scene.get("menus") != null and scene.menus.league != null \
			and scene.menus.league.screen != null:
		return maxf(float(scene.menus.league.screen.get("ui_scale")), 0.001)
	if where.begins_with("shell:") and scene.get("menus") != null and scene.menus.shell != null:
		return maxf(float(scene.menus.shell.get("ui_scale")), 0.001)
	if where == "match" and scene.get("hud") != null:
		return maxf(float(scene.hud.get("ui_scale")), 0.001)
	if scene.get("overlay") != null:
		return maxf(float(scene.overlay.visible_scale()), 0.001)
	return maxf(float(scene.get("chrome_scale")), 0.001)


func active_design_vp() -> Vector2:
	if scene.get("menus") != null:
		var m = scene.menus
		if (m.league_active() or m.league_holding()) and m.league != null and m.league.screen != null:
			return m.league.screen.design_vp()
		if m.shell != null and m.shell.active():
			return m.shell.design_vp()
	return scene.get_viewport_rect().size / active_scale()


func to_screen(design_pos: Vector2, scale_override: float = -1.0) -> Vector2:
	var s := scale_override if scale_override > 0.0 else active_scale()
	return design_pos * s


func click_design(design_pos: Vector2, scale_override: float = -1.0) -> void:
	var sp := to_screen(design_pos, scale_override)
	_send_motion(sp, Vector2.ZERO, 0)
	_send_mouse_button(sp, MOUSE_BUTTON_LEFT, true)
	await frames(1)
	_send_mouse_button(sp, MOUSE_BUTTON_LEFT, false)
	await frames(2)


func wheel_design(design_pos: Vector2, clicks: int = 3, down: bool = true,
		scale_override: float = -1.0) -> void:
	var sp := to_screen(design_pos, scale_override)
	var btn := MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	for i in range(maxi(clicks, 1)):
		_send_mouse_button(sp, btn, true)
		_send_mouse_button(sp, btn, false)
		await frames(1)
	await frames(1)


func drag_design(from_design: Vector2, to_design: Vector2, steps: int = DRAG_STEPS,
		scale_override: float = -1.0) -> void:
	var s := scale_override if scale_override > 0.0 else active_scale()
	var a := from_design * s
	var b := to_design * s
	if a.distance_to(b) <= SheetPointer.DRAG_SLOP * s + 4.0:
		var dir := (b - a).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		b = a + dir * (SheetPointer.DRAG_SLOP * s + 16.0)
	_send_motion(a, Vector2.ZERO, 0)
	_send_mouse_button(a, MOUSE_BUTTON_LEFT, true)
	await frames(1)
	var prev := a
	var n := maxi(steps, 2)
	for i in range(1, n + 1):
		var cur := a.lerp(b, float(i) / float(n))
		_send_motion(cur, cur - prev, MOUSE_BUTTON_MASK_LEFT)
		prev = cur
		await frames(1)
	_send_mouse_button(b, MOUSE_BUTTON_LEFT, false)
	await frames(2)


func key_press(keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	scene._input(ev)
	await frames(1)
	var up := InputEventKey.new()
	up.keycode = keycode
	up.pressed = false
	scene._input(up)
	await frames(2)


func wait_not_busy(max_msec: int = 60000) -> bool:
	var deadline := Time.get_ticks_msec() + max_msec
	var ls = _league_screen()
	while ls != null and bool(ls.get("busy")):
		if Time.get_ticks_msec() >= deadline:
			return false
		await frames(1)
		ls = _league_screen()
	return true


func _league_screen():
	if scene.get("menus") != null and scene.menus.league != null:
		return scene.menus.league.screen
	return null


func _send_mouse_button(pos: Vector2, button_index: int, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = button_index
	ev.pressed = pressed
	scene._input(ev)


func _send_motion(pos: Vector2, relative: Vector2, mask: int) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.relative = relative
	ev.button_mask = mask
	scene._input(ev)
