class_name DoorButton
extends Button

const DANGER := "danger"
const PLAIN := "plain"

const RING_W := 2

var role := PLAIN
var hover := false
var focused := false


func _init() -> void:
	custom_minimum_size = Vector2(0.0, UiChrome.TAP_H)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = UiTheme.theme()


func setup(label: String, next_role: String = PLAIN) -> void:
	text = label
	role = next_role
	_paint()


func set_hover(on: bool) -> void:
	if hover == on:
		return
	hover = on
	_paint()


func set_focused(on: bool) -> void:
	if focused == on:
		return
	focused = on
	_paint()


func _paint() -> void:
	if role == DANGER:
		var base := UiTheme.box(&"Button", &"danger")
		if base != null:
			var lit := base.duplicate() as StyleBoxFlat
			lit.bg_color = base.bg_color.darkened(0.08 if hover else 0.0)
			var shown: StyleBox = _ringed(lit) if focused else lit
			_override(shown)
			add_theme_stylebox_override("hover", shown)
			add_theme_stylebox_override("pressed", shown)
		return
	var plain := UiTheme.style(&"Button", &"normal")
	var plain_lit := UiTheme.style(&"Button", &"hover")
	if plain != null:
		var shown := plain_lit if hover and plain_lit != null else plain
		_override(_ringed(shown) if focused else shown)
	if plain_lit != null:
		add_theme_stylebox_override("hover", _ringed(plain_lit) if focused else plain_lit)
		add_theme_stylebox_override("pressed", _ringed(plain_lit) if focused else plain_lit)


func _ringed(box: StyleBox) -> StyleBox:
	var out := box.duplicate() as StyleBoxFlat
	if out == null:
		return box
	out.border_color = UiTheme.color(&"gold")
	out.set_border_width_all(RING_W)
	return out


func _override(box: StyleBox) -> void:
	add_theme_stylebox_override("normal", box)
	add_theme_stylebox_override("focus", box)
	add_theme_stylebox_override("disabled", box)
