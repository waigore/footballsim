class_name BoardPool
extends RefCounted


static func hide_tail(pool: Array, used: int) -> void:
	WikiNodePool.hide_tail(pool, used)


const MARK_SIZE := 10.0


static func make_mark(parent: Node, node_name: String = "Mark") -> Panel:
	var out := Panel.new()
	out.name = node_name
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.visible = false
	parent.add_child(out)
	return out


static func mark_at(mark: Panel, centre: Vector2, filled: bool) -> void:
	var gold := UiTheme.color(&"gold")
	mark.position = centre - Vector2(MARK_SIZE, MARK_SIZE) * 0.5
	mark.size = Vector2(MARK_SIZE, MARK_SIZE)
	var fill: Color = gold if filled else Color(gold.r, gold.g, gold.b, 0.0)
	mark.add_theme_stylebox_override("panel", plate(fill, 5,
		Color(gold.r, gold.g, gold.b, 0.85 if filled else 0.5), 1))


static func mark_lead(card: Dictionary, item: Dictionary, rect: Rect2, inset: float,
		filled: bool) -> float:
	var mark: Panel = card.get("mark", null) as Panel
	if mark == null:
		return 0.0
	var pickable := bool(item.get("pickable", false))
	mark.visible = pickable
	if not pickable:
		return 0.0
	mark_at(mark, Vector2(inset + MARK_SIZE * 0.5, rect.size.y * 0.5), filled)
	return MARK_SIZE + ChromeRhythm.CLEAR


static func plate(fill: Color, radius: int, edge: Color, width: int = 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if width > 0:
		box.border_color = edge
		box.set_border_width_all(width)
	return box


static func leaf(pool: Array, parent: Node, index: int, node_name: String, px: Variant,
		bold: bool, ink: StringName) -> Label:
	while pool.size() <= index:
		var label := WikiText.label(parent, "%s%d" % [node_name, pool.size()], px, bold,
			UiTheme.color(ink))
		pool.append(label)
	var out: Label = pool[index]
	out.visible = true
	return out


static func league_badges(csv: String, uefa: String = "off") -> String:
	var names: Array = []
	for cid in csv.split(",", false):
		if cid == "":
			continue
		names.append(PLRepository.shared().competition_name(str(cid)))
	if uefa == "on":
		for cid in LeagueUefa.IDS:
			names.append(str(cid))
	return " + ".join(PackedStringArray(names)) if not names.is_empty() else "PL"


static func chip(pool: Array, parent: Node, index: int, px: Variant, ink: StringName) -> Panel:
	while pool.size() <= index:
		var panel := Panel.new()
		panel.name = "Chip%d" % pool.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", px, true, UiTheme.color(ink))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		parent.add_child(panel)
		pool.append(panel)
	return pool[index] as Panel


static func chip_at(panel: Panel, rect: Rect2, text: String, on: bool, radius: int,
		disabled: bool = false) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var fill: Color = UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel")
	var edge: Color = UiTheme.color(&"gold") if on else UiTheme.color(&"border")
	var ink: Color = UiTheme.color(&"ink") if on else UiTheme.color(&"soft")
	if disabled:
		fill = UiTheme.color(&"panel")
		edge = UiTheme.color(&"border")
		ink = Color(UiTheme.color(&"dim"), 0.55)
	panel.add_theme_stylebox_override("panel", plate(fill, radius, edge))
	var label := panel.get_node("Text") as Label
	label.text = text
	label.position = Vector2.ZERO
	label.size = rect.size
	WikiText.fill_color(label, ink)


static func pool(pool: Array, parent: Node, index: int, node_name: String,
		build: Callable) -> Panel:
	while pool.size() <= index:
		var panel := Panel.new()
		panel.name = "%s%d" % [node_name, pool.size()]
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		build.call(panel)
		parent.add_child(panel)
		pool.append(panel)
	return pool[index] as Panel


static func texted(pool: Array, parent: Node, index: int, node_name: String, px: Variant,
		bold: bool, ink: StringName) -> Panel:
	return pool(pool, parent, index, node_name, func(panel: Panel) -> void:
		WikiText.label(panel, "Text", px, bold, UiTheme.color(ink)))


static func rule(pool: Array, parent: Node, index: int, node_name: String,
		colour: Color = Color(1, 1, 1, 0.10)) -> ColorRect:
	while pool.size() <= index:
		var line := ColorRect.new()
		line.name = "%s%d" % [node_name, pool.size()]
		line.color = colour
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(line)
		pool.append(line)
	return pool[index] as ColorRect


static func centred(panel: Panel, node_name: String, value: String, ink: Color,
		px: Variant) -> Label:
	var label := panel.get_node(node_name) as Label
	if px is StringName or px is String:
		UiTypography.apply(label, StringName(px))
	WikiText.fill_color(label, ink)
	WikiText.center(label, value, panel.size.x * 0.5,
		ChromeRhythm.row_baseline(panel.size.y, label.get_theme_font("font"), px))
	label.visible = true
	return label


static func at(panel: Panel, rect: Rect2, fill: Color, radius: int, edge: Color,
		width: int = 1) -> Panel:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	WikiText.style_panel(panel, fill, radius, edge, width)
	return panel


static func text(panel: Panel, node_name: String, value: String, ink: Color,
		centre: bool) -> Label:
	var label := panel.get_node(node_name) as Label
	WikiText.fill_color(label, ink)
	if centre:
		WikiText.center(label, value, panel.size.x * 0.5, panel.size.y * 0.5)
	else:
		WikiText.fill(label, value, Vector2.ZERO, panel.size.x)
	label.visible = true
	return label