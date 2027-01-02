class_name WikiStatBlock
extends RefCounted


const PAD_X := 12.0
const PAD_Y := 10.0
const HEADER_H := 24.0
const GAP := 6.0
const MEANING_LINE := 16.0
const LINE_H := 14.0
const LABEL_ROLE := &"label"
const VALUE_ROLE := &"lead"
const MEANING_ROLE := &"meta"
const LINE_ROLE := &"label"


static func header_height() -> float:
	return ChromeRhythm.pitch(HEADER_H, UiTheme.bold(), VALUE_ROLE)


static func meaning_line_height() -> float:
	return ChromeRhythm.pitch(MEANING_LINE, UiTheme.medium(), MEANING_ROLE)


static func text_line_height() -> float:
	return ChromeRhythm.pitch(LINE_H, UiTheme.bold(), LINE_ROLE)


static func stat_at(rows: Array, point: Vector2) -> Dictionary:
	if point.x < 0.0:
		return {}
	for raw in rows:
		var row: Dictionary = raw
		var cells: Array = row.get("stat_cells", [])
		if cells.is_empty():
			continue
		var row_rect: Rect2 = row["rect"]
		for raw_cell in cells:
			var cell: Dictionary = raw_cell
			var local: Rect2 = cell["rect"]
			var box := Rect2(row_rect.position + local.position, local.size)
			if not box.has_point(point):
				continue
			var stat: Dictionary = cell.get("stat", {})
			return {"metric": str(stat.get("metric", "")),
				"kind": str(stat.get("kind", "")), "id": str(stat.get("id", "")),
				"scope": str(stat.get("scope", ""))}
	return {}


static func tap(screen: Object, p: Vector2) -> bool:
	if screen == null or screen.body == null:
		return false
	var found: Dictionary = screen.body.stat_at(p)
	if found.is_empty():
		return false
	if str(found.get("metric", "")) == "":
		return false
	var current: Dictionary = screen.state.stat_expanded
	var same := str(current.get("metric", "")) == str(found.get("metric", "")) \
		and str(current.get("id", "")) == str(found.get("id", ""))
	if same:
		screen.state.stat_expanded = {}
	else:
		var kind := str(found.get("kind", ""))
		var scope := str(found.get("scope", ""))
		if scope == "":
			scope = StatMetrics.default_scope(str(found.get("metric", "")))
		var position := position_for(kind, str(found.get("id", "")), scope)
		screen.state.open_bar = ""
		screen.state.stat_expanded = {"metric": str(found.get("metric", "")),
			"kind": kind, "id": str(found.get("id", "")), "scope": scope,
			"position": position}
	screen.sync.relayout(true)
	fit_view(screen, str(screen.state.stat_expanded.get("metric", "")))
	screen.queue_redraw()
	return true


static func fit_view(screen: Object, metric: String) -> void:
	if screen == null or screen.body == null or metric == "":
		return
	var anchor := Rect2()
	var card := Rect2()
	var rows: Array = screen.body.rows()
	var card_index := -1
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if str(row.get("k", "")) == "statcard" and str(row.get("metric", "")) == metric:
			card = row["rect"]
			card_index = i
			continue
		if anchor.size.y > 0.0:
			continue
		for raw_cell in row.get("stat_cells", []):
			var cell: Dictionary = raw_cell
			var stat: Dictionary = cell.get("stat", {})
			if str(stat.get("metric", "")) != metric:
				continue
			var local: Rect2 = cell["rect"]
			var base: Rect2 = row["rect"]
			anchor = Rect2(base.position + local.position, local.size)
			break
	if card_index >= 0:
		for i in range(card_index + 1, rows.size()):
			var row: Dictionary = rows[i]
			var door_id := str(row.get("id", ""))
			if str(row.get("k", "")) != "door":
				break
			if not door_id.begins_with("statscope:") and not door_id.begins_with("stathub:"):
				break
			card = card.expand((row["rect"] as Rect2).end)
	var view: float = screen.body.size.y
	if view <= 0.0:
		return
	var margin := 8.0
	var scroll: float = screen.body.scroll
	if anchor.size.y > 0.0:
		if anchor.position.y < scroll + margin:
			scroll = anchor.position.y - margin
		elif anchor.end.y > scroll + view - margin:
			scroll = anchor.end.y - view + margin
	if card.size.y > 0.0:
		if card.position.y < scroll + margin:
			scroll = card.position.y - margin
		elif card.end.y > scroll + view - margin:
			scroll = card.end.y - view + margin
	if anchor.size.y > 0.0:
		var lowest: float = anchor.end.y - view + margin
		var highest: float = anchor.position.y - margin
		scroll = clampf(scroll, lowest, highest) if lowest <= highest else highest
	if card.size.y > 0.0 and (card.position.y < scroll + margin \
			or card.end.y > scroll + view - margin):
		if card.size.y <= view - margin * 2.0:
			scroll = card.end.y - view + margin
		else:
			scroll = card.position.y - margin
	screen.body.scroll_to(maxf(scroll, 0.0))


static func set_scope(screen: Object, rest: String) -> bool:
	if screen == null or rest == "":
		return false
	var parts := rest.split(":")
	if parts.size() < 2:
		return false
	var metric := str(parts[0])
	var scope := str(parts[1])
	var state: Dictionary = screen.state.stat_expanded
	if state.is_empty() or str(state.get("metric", "")) != metric:
		return false
	if scope == str(state.get("scope", "")):
		return true
	state["scope"] = scope
	state["position"] = position_for(str(state.get("kind", "")), str(state.get("id", "")),
		scope)
	screen.state.stat_expanded = state
	screen.sync.relayout(true)
	screen.queue_redraw()
	return true


static func request_hub(screen: Object, rest: String) -> bool:
	if screen == null:
		return false
	var parts := rest.split(":")
	var metric := str(parts[0]) if parts.size() > 0 else ""
	var scope := str(parts[1]) if parts.size() > 1 else ""
	var position := str(parts[2]) if parts.size() > 2 else ""
	if metric == "":
		var state: Dictionary = screen.state.stat_expanded
		if state.is_empty():
			return false
		metric = str(state.get("metric", ""))
		scope = str(state.get("scope", ""))
		position = str(state.get("position", ""))
	if not screen.has_signal("stat_hub_requested"):
		return false
	screen.emit_signal("stat_hub_requested", metric, scope, position)
	return true


static func position_for(kind: String, entity_id: String, scope: String) -> String:
	if kind != StatMetrics.PLAYER or scope != StatMetrics.POSITION_LEAGUE:
		return ""
	var player := WikiModel.repo().player(entity_id)
	if player.is_empty():
		return ""
	var raw := str(player.get("pos", player.get("role", "")))
	return str(MarketValuation.FAMILY.get(raw, raw))


static func inject(blocks: Array, screen: Object) -> Array:
	if screen == null or blocks.is_empty():
		return blocks
	var state: Dictionary = screen.state.stat_expanded
	if state.is_empty():
		return blocks
	var card := card_block(screen)
	if card.is_empty():
		return blocks
	var metric := str(state.get("metric", ""))
	var at := -1
	for i in range(blocks.size()):
		if holds_stat(blocks[i] as Dictionary, metric):
			at = i
			break
	if at < 0:
		return blocks
	var out: Array = blocks.duplicate()
	out.insert(at + 1, card)
	return out


static func holds_stat(block: Dictionary, metric: String) -> bool:
	var kind := str(block.get("k", ""))
	if kind == "kv":
		for raw in block.get("items", []):
			if str(WikiStatCues.kv_stat(raw).get("metric", "")) == metric:
				return true
	elif kind == "bars":
		for raw in block.get("items", []):
			if str(WikiStatCues.bar_stat(raw).get("metric", "")) == metric:
				return true
	elif kind == "grid":
		for raw_group in block.get("groups", []):
			for raw_cell in (raw_group as Dictionary).get("cells", []):
				if raw_cell is Array and raw_cell.size() > 3 and raw_cell[3] is Dictionary:
					var stat := WikiStatCues.grid_stat(raw_cell[3])
					if str(stat.get("metric", "")) == metric:
						return true
	return false


static func card_block(screen: Object) -> Dictionary:
	if screen == null:
		return {}
	var state: Dictionary = screen.state.stat_expanded
	if state.is_empty():
		return {}
	var metric := str(state.get("metric", ""))
	var entity_id := str(state.get("id", ""))
	var kind := str(state.get("kind", ""))
	var scope := str(state.get("scope", ""))
	var position := str(state.get("position", ""))
	var entry := StatMetricCatalog.entry(metric)
	if entry.is_empty() or entity_id == "":
		return {}
	var reading := StatCohortIndex.shared().reading(metric, entity_id, scope, position)
	if reading.is_empty() and scope != "":
		reading = StatCohortIndex.shared().reading(metric, entity_id)
		if not reading.is_empty():
			scope = str(reading.get("scope", scope))
	if reading.is_empty():
		return {}
	scope = str(reading.get("scope", scope))
	var available := bool(screen.get("stat_hub_available"))
	var chips: Array = chips_for(entry, entity_id, kind, scope, position)
	return {
		"k": "statcard", "metric": metric, "kind": kind, "id": entity_id,
		"scope": scope, "position": position,
		"label": str(entry.get("label", "")),
		"value": StatMetricCatalog.format(metric, reading.get("value", 0.0)),
		"meaning": "%s %s" % [str(entry.get("meaning", "")), str(entry.get("drives", ""))],
		"compare": comparison_text(entry, reading),
		"distribution": distribution_text(entry, reading, metric),
		"chips": chips, "leaderboard": available,
		"door_id": "stathub:%s:%s:%s" % [metric, scope, position],
	}


static func comparison_text(entry: Dictionary, reading: Dictionary) -> String:
	var count := int(reading.get("count", 0))
	var noun := "CLUBS" if str(entry.get("kind", "")) == StatMetrics.CLUB else "PLAYERS"
	if count <= 1:
		return "RANK #1 OF 1 · NOT ENOUGH %s TO COMPARE" % noun
	var verb := "LOWER" if str(entry.get("direction", "")) == StatMetrics.LOWER else "HIGHER"
	return "RANK #%d OF %d · %s THAN %d%% OF %s" % [
		int(reading.get("rank", 1)), count, verb, int(reading.get("percentile", 0)),
		str(reading.get("cohort_label", ""))]


static func distribution_text(_entry: Dictionary, reading: Dictionary,
		metric: String) -> String:
	return "MEDIAN %s · AVERAGE %s" % [
		StatMetricCatalog.format(metric, reading.get("median", 0.0)),
		StatMetricCatalog.format(metric, reading.get("mean", 0.0))]


static func chips_for(entry: Dictionary, entity_id: String, kind: String,
		active_scope: String, _position: String) -> Array:
	var index := StatCohortIndex.shared()
	var metric := str(entry.get("id", ""))
	var candidates: Array = [StatMetrics.LEAGUE, StatMetrics.COUNTRY,
		StatMetrics.CONTINENT, StatMetrics.WORLD]
	if kind == StatMetrics.PLAYER:
		candidates = [StatMetrics.POSITION_LEAGUE, StatMetrics.LEAGUE,
			StatMetrics.COUNTRY, StatMetrics.CONTINENT, StatMetrics.WORLD]
	var out: Array = []
	for raw in candidates:
		var scope := str(raw)
		var available := scope == StatMetrics.WORLD
		if not available:
			available = index.scope_id_of(metric, entity_id, scope) != ""
		if not available:
			continue
		out.append({
			"text": str(StatMetricCatalog.SCOPE_LABELS.get(scope, scope.to_upper())),
			"scope": scope, "active": scope == active_scope,
			"id": "statscope:%s:%s" % [metric, scope],
		})
	return out


static func append_card(rows: Array, block: Dictionary, width: float, _compact: bool,
		touch: bool, y: float) -> float:
	var meaning := str(block.get("meaning", ""))
	var compare := str(block.get("compare", ""))
	var dist := str(block.get("distribution", ""))
	var text_w: float = maxf(width - PAD_X * 2.0, 20.0)
	var head_h: float = header_height()
	var meaning_line: float = meaning_line_height()
	var line_h: float = text_line_height()
	var meaning_h: float = float(WikiWrap.lines(UiTheme.medium(), meaning,
		MEANING_ROLE, text_w)) * meaning_line
	var compare_h: float = float(WikiWrap.lines(UiTheme.bold(), compare,
		LINE_ROLE, text_w)) * line_h
	var dist_h: float = float(WikiWrap.lines(UiTheme.bold(), dist,
		LINE_ROLE, text_w)) * line_h
	var h: float = PAD_Y + head_h + GAP + meaning_h + GAP + compare_h + GAP + dist_h + PAD_Y
	var row: Dictionary = block.duplicate(true)
	row["k"] = "statcard"
	row["rect"] = Rect2(0.0, y, width, h)
	row["pad_x"] = PAD_X
	row["pad_y"] = PAD_Y
	row["gap"] = GAP
	row["header_h"] = head_h
	row["meaning_h"] = meaning_h
	row["compare_h"] = compare_h
	row["dist_h"] = dist_h
	rows.append(row)
	y += h
	var chip_items: Array = []
	var chip_w := 0.0
	for raw_chip in block.get("chips", []):
		var chip: Dictionary = raw_chip
		var tw: float = WikiText.width(UiTheme.bold(), str(chip.get("text", "")),
			LABEL_ROLE) + 24.0
		if not chip_items.is_empty() and chip_w + tw > width:
			y = WikiBlockLayout.append_door(rows, {"k": "door", "items": chip_items},
				width, y, touch)
			y += 2.0
			chip_items = []
			chip_w = 0.0
		chip_items.append({"text": str(chip.get("text", "")),
			"id": str(chip.get("id", "")), "accent": "",
			"on": bool(chip.get("active", false)), "weight": tw})
		chip_w += tw
	if not chip_items.is_empty():
		y = WikiBlockLayout.append_door(rows, {"k": "door", "items": chip_items},
			width, y, touch)
		y += 2.0
	if bool(block.get("leaderboard", false)) and str(block.get("door_id", "")) != "":
		y = WikiBlockLayout.append_door(rows, {"k": "door", "items": [{
			"text": "VIEW LEADERBOARD", "id": str(block.get("door_id", "")),
			"accent": "", "on": false}]}, width, y, touch)
	return y
