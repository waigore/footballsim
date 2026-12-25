class_name CompactDoorButton
extends DoorButton

const COMPACT_MARGIN := 10.0
const STATES := ["normal", "hover", "pressed", "focus", "disabled"]

var compact := false


func set_compact(on: bool) -> void:
	if compact == on:
		return
	compact = on
	_paint()


func _paint() -> void:
	super._paint()
	if not compact:
		return
	for state in STATES:
		var box := get_theme_stylebox(state)
		if box == null:
			continue
		var out := box.duplicate() as StyleBoxFlat
		if out == null:
			continue
		out.content_margin_left = COMPACT_MARGIN
		out.content_margin_right = COMPACT_MARGIN
		add_theme_stylebox_override(state, out)
