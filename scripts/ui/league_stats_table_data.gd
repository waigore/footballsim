class_name LeagueStatsTableData
extends RefCounted


static func collect(fetch: Callable) -> Dictionary:
	var first: Dictionary = fetch.call(1)
	var rows: Array = (first.get("rows", []) as Array).duplicate()
	var pages := int(first.get("total_pages", 1))
	for page in range(2, pages + 1):
		var next: Dictionary = fetch.call(page)
		rows.append_array(next.get("rows", []) as Array)
	return {"rows": rows, "total": int(first.get("total", rows.size())),
		"played": int(first.get("played_matches", 0))}


static func filtered(rows: Array, query: String, position: String) -> Array:
	var q := query.strip_edges().to_lower()
	if q == "" and position == "":
		return rows
	var out: Array = []
	for raw in rows:
		var row: Dictionary = raw
		if position != "" and str(row.get("position_group", "")) != position:
			continue
		if q != "" and not matches(row, q):
			continue
		out.append(row)
	return out


static func matches(row: Dictionary, lower: String) -> bool:
	for key in ["name", "club_name", "club_abbr", "abbr"]:
		if str(row.get(key, "")).to_lower().contains(lower):
			return true
	return false


static func paged(rows: Array, page: int, played: int) -> Dictionary:
	return StatHubReads.slice(rows, page + 1, played)


static func sort_rows(rows: Array, col_id: String, desc: bool) -> Array:
	if col_id == "":
		return rows
	var out: Array = rows.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var av := number_of(a, col_id)
		var bv := number_of(b, col_id)
		if av != bv:
			return av > bv if desc else av < bv
		return StatHubReads.compare_name(a, b) < 0
	)
	return out


static func number_of(row: Dictionary, col_id: String) -> float:
	var cells: Dictionary = row.get("cells", {})
	var cell: Variant = cells.get(col_id, null)
	if cell is Dictionary:
		var value: Variant = (cell as Dictionary).get("value", null)
		if value != null:
			return float(value)
		return 0.0
	if cell != null:
		return float(cell)
	var direct: Variant = row.get(col_id, 0.0)
	return float(direct) if direct != null else 0.0


static func played(scope: String, scope_id: String) -> int:
	var bounds := StatHubReads.resolve(scope, scope_id)
	if not StatHubReads.valid_scope(str(bounds[0]), str(bounds[1])):
		return 0
	var store := StatHubStore.shared()
	store.sync()
	return int(store._played_matches(str(bounds[0]), str(bounds[1])))


static func scope_block(state: Dictionary, scope: String) -> Dictionary:
	var index := StatCohortIndex.shared()
	var available_scope := index.available()
	var ids: Array = []
	if available_scope and scope != StatMetrics.WORLD:
		ids = index.scope_ids(scope)
	var scope_id := str(state.get("scope_id", ""))
	if scope == StatMetrics.WORLD or ids.is_empty():
		scope_id = ""
	elif scope_id == "" or not ids.has(scope_id):
		scope_id = str(ids[0])
	state["scope_id"] = scope_id
	var label := str(StatMetricCatalog.SCOPE_LABELS.get(scope, scope.to_upper()))
	if available_scope and scope != StatMetrics.WORLD:
		var computed := index.scope_label("", scope, scope_id)
		if computed != "":
			label = computed
	if scope == StatMetrics.WORLD:
		label = "WORLD"
	return {"scope_id": scope_id, "ids": ids, "label": label}


static func fill_scope(view: Dictionary, scope: String, block: Dictionary) -> void:
	var ids: Array = block.get("ids", [])
	var scope_id := str(block.get("scope_id", ""))
	view["hub_scopes"] = scope_items(scope)
	view["hub_scope"] = scope
	view["hub_scope_id"] = scope_id
	view["hub_scope_ids"] = ids
	view["hub_scope_index"] = ids.find(scope_id)
	view["hub_scope_label"] = str(block.get("label", ""))


static func scope_items(scope: String) -> Array:
	var out: Array = []
	for raw in StatCohortIndex.SCOPES:
		var key := str(raw)
		out.append({"id": key,
			"label": str(StatMetricCatalog.SCOPE_LABELS.get(key, key.to_upper())),
			"selected": key == scope})
	return out


static func position_items(position: String) -> Array:
	var out: Array = []
	for raw in StatMetricCatalog.POSITION_GROUPS:
		var key := str(raw)
		out.append({"id": key, "label": "ALL" if key == "" else key,
			"selected": key == position})
	return out


static func text_cell(text: String, tone: String = "text",
		value: Variant = null) -> Dictionary:
	return {"text": text, "tone": tone, "value": value}


static func int_cell(value: Variant, tone: String = "text") -> Dictionary:
	var number := int(round(float(value)))
	return {"text": str(number), "tone": tone, "value": float(number)}


static func money_cell(value: Variant, tone: String = "text") -> Dictionary:
	var number := int(round(float(value)))
	return {"text": MarketCurrency.format(number), "tone": tone, "value": float(number)}
