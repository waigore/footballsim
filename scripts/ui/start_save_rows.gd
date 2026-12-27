class_name StartSaveRows
extends RefCounted


const SAVE_NAME_SIZE := 14
const SAVE_LINE_SIZE := 10
const CAPTION_SIZE := 10
const FIELD_SIZE := 15
const ROW_INSET := 12.0
const ROW_PAD := ChromeRhythm.INSET_Y
const ROW_GAP := 6.0
const TEXT_GAP := ChromeRhythm.CLEAR
const SAVE_ROW_H := 40.0
const DELETE_W := 40.0
const DELETE_MIN_H := 32.0

var _rows: Array = []
var _deletes: Array = []
var _inline: Array = []


static func owns(kind: String) -> bool:
	return kind in ["save_row", "delete", "inline"]


static func delete_w(touch: bool) -> float:
	return UiChrome.tap_h(DELETE_W, touch)


static func delete_min_h(touch: bool) -> float:
	return UiChrome.tap_h(DELETE_MIN_H, touch)


static func row_height(touch: bool) -> float:
	return maxf(ChromeRhythm.stack_pitch(SAVE_ROW_H, ROW_PAD, UiTheme.bold(),
		SAVE_NAME_SIZE, SAVE_LINE_SIZE), delete_min_h(touch) + ROW_PAD * 2.0)


static func delete_rect(row: Rect2, touch: bool) -> Rect2:
	var w := delete_w(touch)
	return Rect2(row.end.x - ROW_PAD - w, row.position.y + ROW_PAD, w,
		row.size.y - ROW_PAD * 2.0)


static func text_room(row: Rect2, delete: Rect2) -> float:
	return maxf(delete.position.x - TEXT_GAP - (row.position.x + ROW_INSET), 0.0)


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
	var delete: Rect2 = item["delete_rect"]
	var room := text_room(rect, delete)
	var bold := UiTheme.bold()
	var bases: Array = ChromeRhythm.stack_baselines(rect.size.y, ROW_PAD, bold,
		SAVE_NAME_SIZE, SAVE_LINE_SIZE, ChromeRhythm.CLEAR)
	var name := panel.get_node("Name") as Label
	name.add_theme_font_size_override("font_size", ChromeDensity.read_size(SAVE_NAME_SIZE))
	WikiText.fill_color(name, UiTheme.color(&"text"))
	WikiText.fill(name, ChromeRhythm.fit(str(save["name"]), bold, SAVE_NAME_SIZE, room),
		Vector2(ROW_INSET, float(bases[0])), room)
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
	sub.add_theme_font_size_override("font_size", ChromeDensity.read_size(SAVE_LINE_SIZE))
	WikiText.fill_color(sub, UiTheme.color(&"dim"))
	var medium := UiTheme.medium()
	WikiText.fill(sub, ChromeRhythm.fit(line, medium, SAVE_LINE_SIZE, room),
		Vector2(ROW_INSET, float(bases[1])), room)
	if current != "" and hints != null:
		hints.add(DateHints.strip(medium, dated,
			Vector2(rect.position.x + ROW_INSET, rect.position.y + float(bases[1])),
			SAVE_LINE_SIZE), current)


func _delete_at(parent: Node, index: int, rect: Rect2, _item: Dictionary) -> void:
	var panel := BoardPool.at(BoardPool.texted(_deletes, parent, index, "Delete",
		ChromeDensity.read_size(FIELD_SIZE), true, &"text"), rect,
		UiTheme.color(&"danger").darkened(0.35), 5, UiTheme.color(&"danger"))
	var x := panel.get_node("Text") as Label
	x.add_theme_font_size_override("font_size", ChromeDensity.read_size(FIELD_SIZE))
	WikiText.fill_color(x, UiTheme.color(&"text"))
	WikiText.center(x, "X", rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), FIELD_SIZE))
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
