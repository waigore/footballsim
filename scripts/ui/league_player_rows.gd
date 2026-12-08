class_name LeaguePlayerRows
extends RefCounted


const RESULT_NAME_SIZE := 12
const RESULT_META_SIZE := 9
const RESULT_DOOR_SIZE := 10
const ROW_NAME_SIZE := 12
const ROW_META_SIZE := 9
const ROW_STATUS_SIZE := 9
const REMOVE_SIZE := 9
const RESULT_RADIUS := 6
const ROW_RADIUS := 6
const REMOVE_RADIUS := 5
const SWATCH_W := 3.0
const RESULT_EDGE := 0.35
const NAME_INSET := 18.0
const RESULT_DOOR_W := 60.0

var _results: Array = []
var _rows: Array = []
var _removes: Array = []


func controls(kind: String) -> Array:
	match kind:
		"result":
			return _results
		"row":
			return _rows
		"remove":
			return _removes
	return []


func result_at(parent: Node, index: int, rect: Rect2, player: Dictionary) -> void:
	var panel := _result(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, player)
	var lead := _flag_lead(panel, rect, player)
	var name := panel.get_node("Name") as Label
	var line := "%s · %s · %s" % [str(player.get("name", "")), str(player.get("pos", "")),
		str(player.get("ovr", ""))]
	WikiText.fill(name, line, Vector2(NAME_INSET + lead, rect.size.y * 0.5 + 5.0),
		maxf(rect.size.x - NAME_INSET - lead - RESULT_DOOR_W, 0.0))
	var door := panel.get_node("Door") as Label
	WikiText.right(door, "ADD  +", rect.size.x - 12.0, rect.size.y * 0.5 + 4.0)


func row_at(parent: Node, index: int, rect: Rect2, player: Dictionary) -> void:
	var panel := _row(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, player)
	var status := panel.get_node("Status") as Label
	WikiText.right(status, str(player.get("status", "")), rect.size.x - 100.0,
		rect.size.y * 0.5 + 4.0)
	var name := panel.get_node("Name") as Label
	var lead := _flag_lead(panel, rect, player)
	var head := "%s · %s · %s" % [str(player.get("name", "")), str(player.get("pos", "")),
		str(player.get("ovr", ""))]
	WikiText.fill(name, head, Vector2(NAME_INSET + lead, 19.0),
		maxf(rect.size.x - NAME_INSET - lead - 100.0, 0.0))
	var meta := panel.get_node("Meta") as Label
	var tail := "%s · %s" % [str(player.get("club", "")), str(player.get("next", ""))]
	WikiText.fill(meta, tail, Vector2(NAME_INSET + lead, rect.size.y - 8.0),
		maxf(rect.size.x - NAME_INSET - lead - 12.0, 0.0))


func remove_at(parent: Node, index: int, rect: Rect2) -> void:
	var panel := _remove(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var label := panel.get_node("Text") as Label
	label.text = "REMOVE"
	label.position = Vector2.ZERO
	label.size = rect.size
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(REMOVE_SIZE))


func _result(parent: Node, index: int) -> Panel:
	while _results.size() <= index:
		var panel := _plate(parent, "Result%d" % _results.size(), RESULT_RADIUS, _gold_edge())
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO,
			Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", RESULT_NAME_SIZE, true, UiTheme.color(&"text"))
		WikiText.label(panel, "Door", RESULT_DOOR_SIZE, true, UiTheme.color(&"gold"))
		_results.append(panel)
	return _results[index] as Panel


func _row(parent: Node, index: int) -> Panel:
	while _rows.size() <= index:
		var panel := _plate(parent, "Row%d" % _rows.size(), ROW_RADIUS,
			UiTheme.color(&"border"))
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO,
			Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", ROW_NAME_SIZE, true, UiTheme.color(&"gold"))
		WikiText.label(panel, "Meta", ROW_META_SIZE, false, UiTheme.color(&"dim"))
		var status := WikiText.label(panel, "Status", ROW_STATUS_SIZE, true,
			UiTheme.color(&"gold"))
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rows.append(panel)
	return _rows[index] as Panel


func _remove(parent: Node, index: int) -> Panel:
	while _removes.size() <= index:
		var panel := _plate(parent, "Remove%d" % _removes.size(), REMOVE_RADIUS,
			UiTheme.color(&"border"), &"panel_light")
		var label := WikiText.label(panel, "Text", REMOVE_SIZE, true, UiTheme.color(&"soft"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_removes.append(panel)
	return _removes[index] as Panel


static func _plate(parent: Node, node_name: String, radius: int, edge: Color,
		fill: StringName = &"panel") -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(fill), radius, edge))
	parent.add_child(panel)
	return panel


func _flag_lead(panel: Panel, rect: Rect2, player: Dictionary) -> float:
	var club_id := str(player.get("club_id", ""))
	var flag: Texture2D = EntityLabel.club_flag(club_id) if club_id != "" else null
	var box := EntityLabel.icon_size(rect.size.y)
	var lead: float = EntityLabel.flag_at(panel, 0, Vector2(NAME_INSET,
		rect.size.y * 0.5 - box.y * 0.5), box.y, flag)
	EntityLabel.settle_flags(panel, 1 if flag != null else 0)
	return lead + (6.0 if lead > 0.0 else 0.0)


func _swatch(panel: Panel, rect: Rect2, player: Dictionary) -> void:
	var stripe := panel.get_node("Swatch") as ColorRect
	var club_id := str(player.get("club_id", ""))
	var club := PLRepository.shared().club(club_id) if club_id != "" else {}
	stripe.color = club.get("color", UiTheme.color(&"gold"))
	stripe.position = Vector2(0.0, 4.0)
	stripe.size = Vector2(SWATCH_W, maxf(rect.size.y - 8.0, 0.0))


static func _gold_edge() -> Color:
	var gold := UiTheme.color(&"gold")
	return Color(gold.r, gold.g, gold.b, RESULT_EDGE)
