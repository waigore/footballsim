class_name StatsTableRows
extends RefCounted


const HEAD_SIZE := &"label"
const CELL_SIZE := &"body"
const RANK_SIZE := &"caption"
const NAME_SIZE := &"body"
const CLUB_SIZE := &"caption"
const PIP_SIZE := &"caption"
const MARK_X := 6.0
const FLAG_LEAD := 6.0
const META_GAP := 6.0
const CELL_AIR := 4.0


static func make_head(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "StableHead%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = UiTheme.color(&"border")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rule)
	return {"root": root, "rule": rule, "cells": []}


static func make_row(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "StableRow%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	return {
		"root": root, "mark": BoardPool.make_mark(root, "Focus"),
		"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"meta": WikiText.label(root, "Meta", CLUB_SIZE, false, UiTheme.color(&"dim")),
		"sub": WikiText.label(root, "Sub", CLUB_SIZE, false, UiTheme.color(&"dim")),
		"cells": [],
	}


static func tone_color(tone: String) -> Color:
	match tone:
		"gold":
			return UiTheme.color(&"gold")
		"dim":
			return UiTheme.color(&"dim")
		"soft":
			return UiTheme.color(&"soft")
		"live":
			return UiTheme.color(&"live")
		"danger":
			return UiTheme.color(&"danger")
	return UiTheme.color(&"text")


static func head_at(head: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = head["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var rule: ColorRect = head["rule"]
	rule.position = Vector2(0.0, rect.size.y - 1.0)
	rule.size = Vector2(rect.size.x, 1.0)
	var cells: Array = item.get("cells", [])
	var pool: Array = head["cells"]
	while pool.size() < cells.size():
		pool.append(WikiText.label(root, "Head%d" % pool.size(), HEAD_SIZE, true,
			UiTheme.color(&"dim")))
	var font: Font = UiTypography.font(HEAD_SIZE)
	var base := ChromeRhythm.row_baseline(rect.size.y, font, HEAD_SIZE)
	for i in range(cells.size()):
		var cell: Dictionary = cells[i]
		var label: Label = pool[i]
		label.visible = true
		var text := str(cell.get("text", ""))
		var room := float(cell.get("w", 0.0))
		WikiText.fill_color(label, tone_color(str(cell.get("tone", "dim"))))
		if str(cell.get("align", "l")) == "r":
			WikiText.right(label, WikiText.fit(font, text, HEAD_SIZE, room),
				float(cell.get("x", 0.0)) + room, base)
		else:
			WikiText.fill(label, WikiText.fit(font, text, HEAD_SIZE, room),
				Vector2(float(cell.get("x", 0.0)), base), room)
	for i in range(cells.size(), pool.size()):
		(pool[i] as Label).visible = false


static func row_at(node: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = node["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var inner := Rect2(Vector2.ZERO, rect.size)
	var focus := bool(item.get("focus", false))
	var mark: Panel = node["mark"] as Panel
	mark.visible = focus
	if focus:
		BoardPool.mark_at(mark, Vector2(MARK_X, rect.size.y * 0.5), true)
	var cells: Array = item.get("cells", [])
	_fill_cells(root, node, cells, inner)
	_fill_entity(root, node, item, inner, focus)


static func _fill_cells(root: Control, node: Dictionary, cells: Array, inner: Rect2) -> void:
	var pool: Array = node["cells"]
	while pool.size() < cells.size():
		pool.append(WikiText.label(root, "Cell%d" % pool.size(), CELL_SIZE, false,
			UiTheme.color(&"text")))
	for i in range(cells.size()):
		var cell: Dictionary = cells[i]
		var label: Label = pool[i]
		label.visible = true
		var role := StringName(str(cell.get("role", &"body")))
		UiTypography.apply(label, role)
		var font: Font = UiTypography.font(role)
		var tone := str(cell.get("tone", "text"))
		WikiText.fill_color(label, tone_color(tone))
		var text := str(cell.get("text", ""))
		var room := float(cell.get("w", 0.0))
		var base := ChromeRhythm.row_baseline(inner.size.y, font, role)
		if str(cell.get("align", "r")) == "r":
			WikiText.right(label, text, float(cell.get("x", 0.0)) + room, base)
		else:
			WikiText.fill(label, WikiText.fit(font, text, role, room),
				Vector2(float(cell.get("x", 0.0)), base), room)
	for i in range(cells.size(), pool.size()):
		(pool[i] as Label).visible = false


static func _fill_entity(root: Control, node: Dictionary, item: Dictionary, inner: Rect2,
		focus: bool) -> void:
	var player := bool(item.get("player", false))
	var name_label: Label = node["name"] as Label
	var meta_label: Label = node["meta"] as Label
	var sub_label: Label = node["sub"] as Label
	var name_font: Font = UiTypography.font(NAME_SIZE)
	var ex := float(item.get("entity_x", 0.0))
	var ew := float(item.get("entity_w", 0.0))
	var ink: Color = UiTheme.color(&"gold") \
		if focus or bool(item.get("starred", false)) else UiTheme.color(&"text")
	var flag_h: float = clampf(float(UiTypography.size(CLUB_SIZE)), 9.0, 14.0)
	var used := 0
	var club_id := str(item.get("club_id", ""))
	if player:
		var pair := ChromeRhythm.stack_baselines(inner.size.y, CELL_AIR, name_font,
			NAME_SIZE, CLUB_SIZE, 3.0)
		var line1 := float(pair[0])
		var line2 := float(pair[1])
		WikiText.fill(name_label, WikiText.fit(name_font, str(item.get("name", "")),
			NAME_SIZE, ew), Vector2(ex, line1), ew)
		WikiText.fill_color(name_label, ink)
		meta_label.visible = false
		sub_label.visible = true
		var cursor := ex
		var meta_text := str(item.get("meta", ""))
		if meta_text != "":
			meta_label.visible = true
			var room := maxf(ew * 0.42, 0.0)
			WikiText.fill(meta_label, WikiText.fit(meta_label.get_theme_font("font"),
				meta_text, CLUB_SIZE, room), Vector2(cursor, line2), room)
			var used_meta: float = minf(WikiText.width(meta_label.get_theme_font("font"),
				meta_text, CLUB_SIZE), room)
			cursor += used_meta + META_GAP
		var tex: Texture2D = EntityLabel.club_flag(club_id)
		if tex != null:
			var flag_w: float = EntityLabel.flag_at(root, 0, Vector2(cursor,
				line2 - flag_h + 1.0), flag_h, tex)
			used = 1
			cursor += flag_w + FLAG_LEAD
		var club_room := maxf(ex + ew - cursor, 0.0)
		WikiText.fill(sub_label, WikiText.fit(sub_label.get_theme_font("font"),
			str(item.get("sub", "")), CLUB_SIZE, club_room), Vector2(cursor, line2),
			club_room)
	else:
		meta_label.visible = false
		sub_label.visible = false
		var base := ChromeRhythm.row_baseline(inner.size.y, name_font, NAME_SIZE)
		var cursor2 := ex
		if bool(item.get("flag", true)):
			var tex2: Texture2D = EntityLabel.club_flag(club_id)
			if tex2 != null:
				var flag_w2: float = EntityLabel.flag_at(root, 0, Vector2(cursor2,
					base - flag_h - 1.0), flag_h, tex2)
				used = 1
				cursor2 += flag_w2 + FLAG_LEAD
		var room2 := maxf(ex + ew - cursor2, 0.0)
		WikiText.fill(name_label, WikiText.fit(name_font, str(item.get("name", "")),
			NAME_SIZE, room2), Vector2(cursor2, base), room2)
		WikiText.fill_color(name_label, ink)
	EntityLabel.settle_flags(root, used)
