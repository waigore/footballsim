class_name CustomClubSquadRow
extends Button

const CONTENT_PAD := 8.0
const FONT_PX := 12

var chosen := false
var hover := false
var _labels: Array = []


func _init() -> void:
	name = "SquadRow"
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(44.0, 44.0)
	clip_contents = true
	theme = UiTheme.theme()
	_paint()


func setup(cells: Array, is_chosen: bool) -> void:
	chosen = is_chosen
	for i in range(cells.size()):
		var label := Label.new()
		label.name = "C%d" % i
		label.text = str(cells[i])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
		label.add_theme_font_size_override("font_size", FONT_PX)
		label.add_theme_color_override("font_color",
			UiTheme.color(&"gold" if chosen else &"text"))
		add_child(label)
		_labels.append(label)
	_paint()


func lay(wide: float) -> void:
	var cols := CustomClubSquadTable.columns(wide)
	for i in range(_labels.size()):
		if i >= cols.size():
			break
		var col: Dictionary = cols[i]
		var label := _labels[i] as Label
		var left := float(col["x"]) + CONTENT_PAD
		var width := maxf(float(col["w"]) - CONTENT_PAD * 2.0, 1.0)
		label.position = Vector2(left, 0.0)
		label.size = Vector2(width, maxf(size.y, 44.0))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 1 \
			else HORIZONTAL_ALIGNMENT_CENTER


func set_hover(on: bool) -> void:
	if hover == on:
		return
	hover = on
	_paint()


func _paint() -> void:
	var gold := UiTheme.color(&"gold")
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(6)
	box.bg_color = Color(0.16, 0.13, 0.05, 0.96) if chosen else \
		(Color(0.10, 0.12, 0.14, 0.96) if hover else Color(0.045, 0.055, 0.065, 0.82))
	box.border_color = Color(gold.r, gold.g, gold.b, 0.5) if chosen else \
		Color(0.45, 0.5, 0.55, 0.22)
	box.set_border_width_all(1)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, box)
