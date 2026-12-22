class_name StartSaveRows
extends RefCounted


const SAVE_NAME_SIZE := 14
const SAVE_LINE_SIZE := 10
const CAPTION_SIZE := 10
const FIELD_SIZE := 15
const ROW_INSET := 12.0
const ROW_RISE := 5.0

var _rows: Array = []
var _deletes: Array = []
var _inline: Array = []


static func owns(kind: String) -> bool:
	return kind in ["save_row", "delete", "inline"]


func controls(kind: String) -> Array:
	match kind:
		"save_row":
			return _rows
		"delete":
			return _deletes
		"inline":
			return _inline
	return []


func settle(items: Array, extras: Array, parent: Node, hints: DateHints) -> void:
	var used := {"inline": 0, "save_row": 0, "delete": 0}
	for item in extras:
		_inline_at(parent, used["inline"], item["rect"], item)
		used["inline"] += 1
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		if kind == "save_row":
			_save_at(parent, used["save_row"], rect, item, hints)
			used["save_row"] += 1
		elif kind == "delete":
			_delete_at(parent, used["delete"], rect, item)
			used["delete"] += 1
		elif kind == "inline":
			_inline_at(parent, used["inline"], rect, item)
			used["inline"] += 1
	BoardPool.hide_tail(_rows, used["save_row"])
	BoardPool.hide_tail(_deletes, used["delete"])
	BoardPool.hide_tail(_inline, used["inline"])


func _save_at(parent: Node, index: int, rect: Rect2, item: Dictionary,
		hints: DateHints) -> void:
	var panel := BoardPool.at(BoardPool.pool(_rows, parent, index, "Save", _build_save),
		rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"))
	var save: Dictionary = item["save"]
	var name := panel.get_node("Name") as Label
	WikiText.fill_color(name, UiTheme.color(&"text"))
	WikiText.fill(name, str(save["name"]),
		Vector2(ROW_INSET, rect.size.y * 0.5 - 3.0), maxf(rect.size.x - ROW_INSET * 2.0, 0.0))
	var current := str(save.get("current_date", ""))
	var dated: String = FixtureCalendar.day_label(current)
	var leagues := LeagueLoadSheet.league_badges(str(save.get("competitions", "PL")),
		str(save.get("uefa", "off")))
	var status := LeagueLoadSheet.status_label(str(save.get("status", "")))
	if bool(item.get("current", false)):
		status = "CURRENT · %s" % status
	var played := str(item.get("played", ""))
	var parts: Array = [status, leagues]
	if dated != "":
		parts.push_front(dated)
	if played != "":
		parts.append(played)
	var line: String = " · ".join(PackedStringArray(parts))
	var sub := panel.get_node("Line") as Label
	WikiText.fill_color(sub, UiTheme.color(&"dim"))
	WikiText.fill(sub, line, Vector2(ROW_INSET, rect.size.y * 0.5 + 12.0),
		maxf(rect.size.x - ROW_INSET * 2.0, 0.0))
	if current != "" and hints != null:
		hints.add(DateHints.strip(UiTheme.medium(), dated,
			Vector2(rect.position.x + ROW_INSET, rect.position.y + rect.size.y * 0.5 + 12.0),
			SAVE_LINE_SIZE), current)


func _delete_at(parent: Node, index: int, rect: Rect2, _item: Dictionary) -> void:
	var panel := BoardPool.at(BoardPool.texted(_deletes, parent, index, "Delete",
		ChromeDensity.read_size(FIELD_SIZE), true, &"text"), rect,
		UiTheme.color(&"danger").darkened(0.35), 5, UiTheme.color(&"danger"))
	var x := panel.get_node("Text") as Label
	WikiText.fill_color(x, UiTheme.color(&"text"))
	WikiText.center(x, "X", rect.size.x * 0.5, rect.size.y * 0.5 + ROW_RISE)
	x.visible = true


func _inline_at(parent: Node, index: int, rect: Rect2, item: Dictionary) -> void:
	var label := BoardPool.leaf(_inline, parent, index, "Inline",
		ChromeDensity.read_size(CAPTION_SIZE), true, &"dim")
	label.text = str(item.get("label", ""))
	WikiText.fill_color(label, UiTheme.color(StringName(str(item.get("tone", "dim")))))
	label.position = rect.position
	label.size = Vector2(maxf(rect.size.x, 0.0),
		float(label.get_theme_font_size("font_size")) * 1.4)


func _build_save(panel: Panel) -> void:
	WikiText.label(panel, "Name", ChromeDensity.read_size(SAVE_NAME_SIZE), true,
		UiTheme.color(&"text"))
	WikiText.label(panel, "Line", ChromeDensity.read_size(SAVE_LINE_SIZE), false,
		UiTheme.color(&"dim"))
