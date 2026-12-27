class_name MatchGestures
extends RefCounted


var game: Object = null
var input: Object = null
var drag_pressed := false
var drag_free := false
var drag_moved := false
var drag_last := Vector2.ZERO
var drag_total := Vector2.ZERO
var touches := {}
var pinching := false
var pinch_dist := 0.0
var touch_tracking := false
var touch_index := -1
var touch_origin := Vector2.ZERO
var touch_last := Vector2.ZERO
var touch_total := Vector2.ZERO
var touch_dragged := false
var suppress_emulated := false
var suppress_until := 0
var pan_acc := Vector2.ZERO
var pan_stamp := -1000


func _init(host: Object, router: Object) -> void:
	game = host
	input = router


func camera() -> Variant:
	return game.get("camera") if game != null else null


func scale() -> float:
	return maxf(float(game.hud_scale), 0.001)


func suppress_emulated_mouse() -> bool:
	if not suppress_emulated:
		return false
	if Time.get_ticks_msec() <= suppress_until:
		return true
	suppress_emulated = false
	return false


func begin_drag(pos: Vector2) -> void:
	drag_pressed = true
	drag_free = false
	drag_moved = false
	drag_last = pos
	drag_total = Vector2.ZERO


func drag_motion(pos: Vector2) -> bool:
	if not drag_pressed:
		return false
	var step: Vector2 = (pos - drag_last) / scale()
	drag_last = pos
	drag_total += step
	if drag_free:
		_pan(step)
		return true
	if drag_total.length() < MatchCamera.PAN_THRESHOLD:
		return true
	drag_moved = true
	var cam = camera()
	if cam == null or not cam.can_pan():
		return true
	cam.begin_free()
	cam.pan_by(drag_total)
	drag_free = true
	drag_total = Vector2.ZERO
	return true


func finish_drag() -> bool:
	var was_drag: bool = drag_moved or drag_free
	drag_pressed = false
	drag_free = false
	drag_moved = false
	drag_total = Vector2.ZERO
	return was_drag


func _pan(step: Vector2) -> void:
	var cam = camera()
	if cam != null:
		cam.pan_by(step)


func handle_pan(event: InputEventPanGesture) -> void:
	var now := Time.get_ticks_msec()
	if now - pan_stamp > 300:
		pan_acc = Vector2.ZERO
	pan_stamp = now
	var cam = camera()
	if cam == null or not cam.can_pan():
		return
	if cam.mode == "free":
		cam.pan_by(event.delta)
		return
	pan_acc += event.delta
	if pan_acc.length() < MatchCamera.PAN_THRESHOLD:
		return
	cam.begin_free()
	cam.pan_by(pan_acc)
	pan_acc = Vector2.ZERO


func handle_touch(event: InputEventScreenTouch) -> void:
	if game.menus != null and game.menus.active():
		return
	suppress_until = Time.get_ticks_msec() + 100
	if event.pressed:
		touches[event.index] = event.position
		if touches.size() == 1:
			touch_tracking = true
			touch_index = event.index
			touch_origin = event.position
			touch_last = event.position
			touch_total = Vector2.ZERO
			touch_dragged = false
			var design: Vector2 = game.view.design(event.position)
			if game.hud != null and game.hud.chrome_claims(design):
				touch_tracking = false
				suppress_emulated = false
				return
			suppress_emulated = true
		elif touches.size() == 2:
			_begin_pinch()
		return
	var was_tracked: bool = touch_tracking and touch_index == event.index
	touches.erase(event.index)
	if touches.size() < 2:
		pinching = false
		pinch_dist = 0.0
	if was_tracked and touches.is_empty():
		touch_tracking = false
		if not touch_dragged:
			input.call("_select_at", touch_origin)
		touch_total = Vector2.ZERO
		touch_dragged = false


func _begin_pinch() -> void:
	var keys: Array = touches.keys()
	pinch_dist = maxf((touches[keys[0]] as Vector2).distance_to(touches[keys[1]] as Vector2),
		0.001)
	pinching = true
	touch_tracking = false
	touch_dragged = false
	drag_pressed = false
	suppress_emulated = true


func handle_drag(event: InputEventScreenDrag) -> void:
	if not touches.has(event.index):
		return
	touches[event.index] = event.position
	if game.menus != null and game.menus.active():
		return
	suppress_until = Time.get_ticks_msec() + 100
	if touches.size() >= 2:
		if not pinching:
			_begin_pinch()
		var keys: Array = touches.keys()
		var d: float = (touches[keys[0]] as Vector2).distance_to(touches[keys[1]] as Vector2)
		if pinch_dist > 0.001 and d > 0.001:
			input.call("_zoom_camera", d / pinch_dist)
			pinch_dist = d
		return
	if not touch_tracking or touch_index != event.index:
		return
	_touch_drag_step(event.position)


func _touch_drag_step(pos: Vector2) -> void:
	var step_design: Vector2 = (pos - touch_last) / scale()
	touch_last = pos
	touch_total += step_design
	if touch_dragged:
		_pan(step_design)
		return
	if touch_total.length() < MatchCamera.PAN_THRESHOLD:
		return
	touch_dragged = true
	var cam = camera()
	if cam == null or not cam.can_pan():
		return
	cam.begin_free()
	cam.pan_by(touch_total)
	touch_total = Vector2.ZERO
