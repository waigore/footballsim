class_name LeagueHeadHover
extends RefCounted


static func place(parent: Control, pool: Array, index: int, rect: Rect2,
		clickable: bool, hits: Array) -> Panel:
	var make := func() -> Control:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel",
			BoardPool.plate(UiTheme.color(&"panel_light"), 4, Color(0, 0, 0, 0), 0))
		return panel
	var out := WikiNodePool.borrow(pool, parent, "HeadHover", index, make, true) as Panel
	out.visible = false
	out.position = rect.position
	out.size = rect.size
	if clickable:
		hits.append({"rect": rect, "hover": out})
	return out


static func move(hits: Array, p: Vector2) -> void:
	for raw in hits:
		var data: Dictionary = raw
		var hover := data["hover"] as Control
		hover.visible = (data["rect"] as Rect2).has_point(p)
