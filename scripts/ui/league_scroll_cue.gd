class_name LeagueScrollCue
extends Control


const H := 30.0

var _fade: Array = []

var _rule: ColorRect = null

var _label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	visible = false
	for i in range(5):
		var band := ColorRect.new()
		band.name = "Fade%d" % i
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(band)
		_fade.append(band)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = Color(UiTheme.color(&"gold"), 0.85)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	_label = WikiText.label(self, "Label", ChromeDensity.read_size(10), true,
		UiTheme.color(&"gold"))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# gd-tools: no cover start


func paint(shown: bool, room: Vector2) -> void:
	visible = shown
	if not shown:
		return
	move_to_front()
	size = room
	var top := room.y - H
	for i in range(_fade.size()):
		var t := float(i) / 5.0
		var band := _fade[i] as ColorRect
		band.position = Vector2(0.0, top + float(i) * H / 5.0)
		band.size = Vector2(room.x, H / 5.0 + 1.0)
		band.color = Color(UiTheme.color(&"bg"), 0.94 * t)
	var rule_w := 22.0
	_rule.position = Vector2(room.x * 0.5 - rule_w * 0.5, room.y - 4.0)
	_rule.size = Vector2(rule_w, 2.0)
	WikiText.fill(_label, "MORE BELOW", Vector2(0.0, room.y - 8.0), room.x)

# gd-tools: no cover end
