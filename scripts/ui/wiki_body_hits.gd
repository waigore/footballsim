class_name WikiBodyHits
extends RefCounted


const ACTION_PAD := 4.0


static func content_point(p: Vector2, origin: Vector2, area: Vector2,
		scroll: float) -> Vector2:
	var local := p - origin
	if not Rect2(Vector2.ZERO, area).has_point(local):
		return Vector2(-1.0, -1.0)
	local.y += scroll
	return local


static func head_rect(row: Dictionary, scroll: float) -> Rect2:
	var rect: Rect2 = row["rect"]
	var top: float = rect.position.y - scroll
	var body_end: float = float(row.get("table_end", rect.end.y)) - scroll
	var floor_y: float = maxf(body_end - rect.size.y, 0.0)
	return Rect2(rect.position.x, clampf(top, 0.0, maxf(floor_y, top)),
		rect.size.x, rect.size.y)


static func hit(rows: Array, p: Vector2, origin: Vector2, area: Vector2,
		scroll: float) -> Dictionary:
	var local := content_point(p, origin, area, scroll)
	if local.x < 0.0:
		return {}
	for row in rows:
		var rect: Rect2 = row["rect"]
		if rect.has_point(local) and not (row.get("target", {}) as Dictionary).is_empty():
			return row["target"]
	return {}


static func stat_at(rows: Array, p: Vector2, origin: Vector2, area: Vector2,
		scroll: float) -> Dictionary:
	return WikiStatBlock.stat_at(rows, content_point(p, origin, area, scroll))


static func button_id(rows: Array, p: Vector2, origin: Vector2, area: Vector2,
		scroll: float) -> String:
	var head := head_door(rows, p - origin, area, scroll)
	if head != "":
		return head
	var local := content_point(p, origin, area, scroll)
	if local.x < 0.0:
		return ""
	for row in rows:
		var kind := str(row.get("k", ""))
		if kind == "door":
			if (row["rect"] as Rect2).has_point(local):
				return str(row.get("id", ""))
			continue
		if kind == "bar":
			if str(row.get("slot_key", "")) != "" and (row["rect"] as Rect2).has_point(local):
				return "bar:toggle:%s" % str(row.get("slot_key", ""))
			continue
		if kind == "drawer":
			var close: Rect2 = row["close"]
			var close_area := Rect2((row["rect"] as Rect2).position + close.position, close.size)
			if close_area.has_point(local):
				return "bar:close:%s" % str(row.get("slot_key", ""))
			continue
		if kind == "section":
			var button: Dictionary = row.get("action", {})
			if button.is_empty():
				continue
			var button_rect: Rect2 = button["rect"]
			var hit_area := Rect2((row["rect"] as Rect2).position + button_rect.position,
				button_rect.size)
			if hit_area.has_point(local):
				return str(button.get("id", ""))
			continue
		if kind != "trow":
			continue
		var action: Dictionary = row.get("action", {})
		if action.is_empty() or not bool(action.get("enabled", false)):
			continue
		if (row["rect"] as Rect2).has_point(local) and action_hit(row, local):
			return str(action.get("id", ""))
	return ""


static func head_door(rows: Array, local: Vector2, area: Vector2, scroll: float) -> String:
	if not Rect2(Vector2.ZERO, area).has_point(local):
		return ""
	for i in range(rows.size() - 1, -1, -1):
		var row: Dictionary = rows[i]
		if not bool(row.get("sticky", false)):
			continue
		var table_id := str(row.get("table_id", ""))
		if table_id == "":
			continue
		var head := head_rect(row, scroll)
		if head.end.y <= 0.0 or head.position.y > area.y:
			continue
		if not head.has_point(local):
			continue
		var col := WikiTableLayout.head_column(row, local.x)
		var cols: Array = row.get("col_ids", [])
		var col_id := str(cols[col]) if col >= 0 and col < cols.size() else ""
		return "wikisort:%s:%s" % [table_id, col_id]
	return ""


static func action_hit(row: Dictionary, local: Vector2) -> bool:
	var widths: Array = row.get("widths", [])
	if widths.is_empty():
		return false
	var rect: Rect2 = row["rect"]
	var left := WikiTableLayout.cell_start(row, widths.size() - 1, rect)
	var right := rect.position.x + rect.size.x
	return local.x >= left - ACTION_PAD and local.x <= right


static func row_at(rows: Array, p: Vector2, origin: Vector2, area: Vector2,
		scroll: float) -> int:
	var local := content_point(p, origin, area, scroll)
	if local.x < 0.0:
		return -1
	for i in range(rows.size()):
		if (rows[i]["rect"] as Rect2).has_point(local):
			return i
	return -1


static func club_at(names: InterestNames, p: Vector2, origin: Vector2,
		area: Vector2) -> String:
	var local := p - origin
	if not Rect2(Vector2.ZERO, area).has_point(local):
		return ""
	return names.at(local)


static func entity_at(names: InterestNames, p: Vector2, origin: Vector2,
		area: Vector2) -> Dictionary:
	var local := p - origin
	if not Rect2(Vector2.ZERO, area).has_point(local):
		return {}
	return names.entity_at(local)
