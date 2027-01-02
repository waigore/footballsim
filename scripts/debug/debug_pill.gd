class_name DebugPill
extends PanelContainer


signal tapped

const SIDE := 48.0
const INSET := 8.0
const SLOP := 10.0

static var saved := Vector2(-1.0, -1.0)

var down := false
var dragged := false
var press_at := Vector2.ZERO
var origin := Vector2.ZERO


func _init() -> void:
	name = "DebugPill"
	theme = UiTheme.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(SIDE, SIDE)
	add_theme_stylebox_override("panel", UiTheme.style(&"Panel", &"chip"))
	var text := DebugChromeKit.label("DBG", &"lead")
	text.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(text)


func place(vp: Vector2) -> void:
	var area := DisplayCaps.safe_rect(vp)
	var start := area.position + Vector2(INSET, area.size.y * 0.5 - SIDE * 0.5)
	var want: Vector2 = saved if saved.x >= 0.0 else start
	position = clamp_to(want, vp, area)


static func clamp_to(p: Vector2, vp: Vector2, area: Rect2 = Rect2()) -> Vector2:
	var usable: Rect2 = area if area.size.x > 0.0 and area.size.y > 0.0 else Rect2(Vector2.ZERO, vp)
	var lo: Vector2 = usable.position
	var hi: Vector2 = Vector2(maxf(usable.end.x - SIDE, lo.x), maxf(usable.end.y - SIDE, lo.y))
	return Vector2(clampf(p.x, lo.x, hi.x), clampf(p.y, lo.y, hi.y))


func owns(event: InputEvent) -> bool:
	if down:
		return true
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		return get_global_rect().has_point((event as InputEventMouseButton).position)
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			down = true
			dragged = false
			press_at = event.global_position
			origin = position
		else:
			release()
		accept_event()
	elif event is InputEventMouseMotion and down:
		move_by(event.global_position - press_at)
		accept_event()


func move_by(delta: Vector2) -> void:
	if delta.length() > SLOP:
		dragged = true
	if dragged:
		var vp := get_viewport_rect().size
		position = clamp_to(origin + delta, vp, DisplayCaps.safe_rect(vp))


func release() -> void:
	down = false
	if dragged:
		saved = position
	else:
		tapped.emit()
