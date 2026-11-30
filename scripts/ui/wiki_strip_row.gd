class_name WikiStripRow
extends Control


var _pool: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func settle(rects: Array, chips: Array, short: bool, scroll: float, view_w: float,
		followed: Dictionary, mouse: Vector2) -> void:
	var font: Font = UiTheme.bold()
	var used := 0
	for i in range(mini(rects.size(), chips.size())):
		var local: Rect2 = rects[i]
		var left: float = local.position.x - scroll
		if view_w >= 0.0 and (left + local.size.x <= 0.0 or left >= view_w):
			continue
		var node := _node(used)
		used += 1
		var rect := Rect2(left, local.position.y, local.size.x, local.size.y)
		var chip: Dictionary = chips[i]
		var accent := Color(str(chip["accent"])) if str(chip.get("accent", "")) != "" \
			else Color(0.35, 0.45, 0.5)
		var inside: bool = view_w < 0.0 or (left >= 0.0 and left + local.size.x <= view_w)
		var label := WikiChrome.fit(font, str(chip.get("short" if short else "text", "")),
			WikiPageStrip.SIZE, rect.size.x - WikiPageStrip.PAD + 4.0)
		node.show_chip(rect, label, accent,
			followed.has(str((chip.get("target", {}) as Dictionary).get("id", ""))),
			inside and rect.has_point(mouse))
	for i in range(used, _pool.size()):
		(_pool[i] as Control).visible = false


func _node(index: int) -> WikiStripChip:
	while _pool.size() <= index:
		var node := WikiStripChip.new()
		node.name = "Chip%d" % _pool.size()
		add_child(node)
		_pool.append(node)
	return _pool[index]
