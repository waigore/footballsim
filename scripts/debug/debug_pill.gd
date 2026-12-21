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
	var text := DebugChromeKit.label("DBG", &"Gold")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(text)


func place(vp: Vector2) -> void:
	var want: Vector2 = saved if saved.x >= 0.0 else Vector2(INSET, vp.y * 0.5 - SIDE * 0.5)
	position = clamp_to(want, vp)


static func clamp_to(p: Vector2, vp: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 0.0, maxf(vp.x - SIDE, 0.0)), clampf(p.y, 0.0, maxf(vp.y - SIDE, 0.0)))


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
		position = clamp_to(origin + delta, get_viewport_rect().size)


func release() -> void:
	down = false
	if dragged:
		saved = position
	else:
		tapped.emit()
