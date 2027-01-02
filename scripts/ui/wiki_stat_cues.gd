class_name WikiStatCues
extends RefCounted


const NARROW_CELL := 120.0
const CUE_LINE := 14.0
const CUE_GAP := 8.0
const CELL_PAD := 4.0


static func stat_for(metric: String, entity_id: String, scope: String = "",
		position: String = "") -> Dictionary:
	if metric == "" or entity_id == "":
		return {}
	var reading := StatCohortIndex.shared().reading(metric, entity_id, scope, position)
	if reading.is_empty():
		return {}
	var out := reading.duplicate()
	out["kind"] = StatMetrics.kind_of(metric)
	out["id"] = entity_id
	return out


static func kv_item(label: String, value: String, big: bool, desc: String,
		metric: String, entity_id: String) -> Array:
	var item: Array = [label, value, big]
	if desc != "":
		item.append(desc)
	var stat := stat_for(metric, entity_id)
	if not stat.is_empty():
		if item.size() < 4:
			item.append("")
		item.append(stat)
	return item


static func attach_kv(items: Array, metrics: Array, entity_id: String) -> Array:
	var out: Array = []
	for i in range(items.size()):
		var item: Array = (items[i] as Array).duplicate()
		var metric := str(metrics[i]) if i < metrics.size() and metrics[i] != null else ""
		if metric != "":
			var stat := stat_for(metric, entity_id)
			if not stat.is_empty():
				if item.size() < 3:
					item.append(false)
				if item.size() == 3:
					item.append("")
				if item.size() < 5:
					item.append(stat)
				else:
					item[4] = stat
		out.append(item)
	return out


static func attach_bar(item: Variant, metric: String, entity_id: String) -> Variant:
	var stat := stat_for(metric, entity_id)
	if stat.is_empty():
		return item
	if item is Dictionary:
		var out: Dictionary = (item as Dictionary).duplicate()
		out["metric"] = metric
		out["stat"] = stat
		out["meta"] = bar_meta(out, stat, "")
		return out
	var arr: Array = (item as Array).duplicate()
	while arr.size() < 3:
		arr.append({})
	var meta: Dictionary = {}
	if arr[2] is Dictionary:
		meta = (arr[2] as Dictionary).duplicate()
	meta["metric_id"] = metric
	meta["stat"] = stat
	arr[2] = meta
	return arr


static func attach_grid(groups: Array, entity_id: String) -> Array:
	var out: Array = []
	for raw_group in groups:
		var group: Dictionary = (raw_group as Dictionary).duplicate()
		var old_cells: Array = group.get("cells", [])
		var cells: Array = []
		for raw_cell in old_cells:
			var cell: Array = (raw_cell as Array).duplicate()
			var meta: Dictionary = {}
			if cell.size() > 3:
				if cell[3] is Dictionary:
					meta = (cell[3] as Dictionary).duplicate()
				elif cell[3] is String:
					meta = {"metric_id": str(cell[3])}
			var metric := str(meta.get("metric_id", ""))
			if metric == "":
				var key := str(meta.get("metric", ""))
				if key != "":
					metric = key if StatMetrics.has(key) else "player." + key
			var stat := stat_for(metric, entity_id) if metric != "" else {}
			if not stat.is_empty():
				meta["metric_id"] = metric
				meta["stat"] = stat
			if cell.size() > 3 or not meta.is_empty():
				while cell.size() < 4:
					cell.append({})
				cell[3] = meta
			cells.append(cell)
		group["cells"] = cells
		out.append(group)
	return out


static func kv_stat(item: Variant) -> Dictionary:
	if not (item is Array):
		return {}
	var parts: Array = item
	if parts.size() > 4 and parts[4] is Dictionary:
		return parts[4]
	return {}


static func cue_text(stat: Dictionary, open_metric: String = "") -> String:
	if stat.is_empty():
		return ""
	var metric := str(stat.get("metric", ""))
	var base := StatMetricCatalog.cue(metric, int(stat.get("percentile", -1)))
	if base == "":
		return ""
	if open_metric != "" and metric == open_metric:
		return base + " ▲"
	return base


static func cue_ink(open: bool) -> Color:
	if open:
		return UiTheme.color(&"gold")
	return UiTheme.color(&"dim")


static func cue_width(text: String) -> float:
	return WikiText.width(UiTheme.bold(), text, &"caption")


static func kv_spec(row: Dictionary, i: int, col_w: float) -> Dictionary:
	var items: Array = row.get("items", [])
	if i < 0 or i >= items.size():
		return {}
	var stat := kv_stat(items[i])
	if stat.is_empty():
		return {}
	var open_metric := str(row.get("open_metric", ""))
	var metric := str(stat.get("metric", ""))
	var open := open_metric != "" and metric == open_metric
	var text := cue_text(stat, open_metric)
	if text == "":
		return {}
	return {"stat": stat, "text": text, "ink": cue_ink(open), "open": open,
		"narrow": col_w < NARROW_CELL, "width": cue_width(text)}


static func kv_extra(item: Variant, col_w: float) -> float:
	if kv_stat(item).is_empty():
		return 0.0
	return CUE_LINE if col_w < NARROW_CELL else 0.0


static func kv_value_room(item: Variant, col_w: float,
		open_metric: String = "") -> float:
	var stat := kv_stat(item)
	if stat.is_empty() or col_w < NARROW_CELL:
		return col_w
	var w := cue_width(cue_text(stat, open_metric))
	return maxf(col_w - 12.0 - w, 1.0)


static func bar_stat(item: Variant) -> Dictionary:
	if item is Dictionary:
		var found: Variant = (item as Dictionary).get("stat", null)
		return found if found is Dictionary else {}
	if item is Array:
		var arr: Array = item
		if arr.size() > 2 and arr[2] is Dictionary:
			var found: Variant = (arr[2] as Dictionary).get("stat", null)
			return found if found is Dictionary else {}
	return {}


static func bar_meta(item: Variant, stat: Dictionary, open_stat: String) -> Dictionary:
	var meta: Dictionary = {}
	if item is Dictionary:
		var raw: Variant = (item as Dictionary).get("meta", null)
		if raw is Dictionary:
			meta = (raw as Dictionary).duplicate()
	elif item is Array:
		var arr: Array = item
		if arr.size() > 2 and arr[2] is Dictionary:
			meta = (arr[2] as Dictionary).duplicate()
	if not stat.is_empty():
		var cue := cue_text(stat, open_stat)
		if cue != "":
			meta["cue"] = cue
			meta["cue_open"] = open_stat != "" and str(stat.get("metric", "")) == open_stat
		meta["stat"] = stat
	return meta


static func prepare_bar(raw: Dictionary, open_stat: String) -> Dictionary:
	var out: Dictionary = raw.duplicate()
	var stat := bar_stat(out)
	if not stat.is_empty():
		out["meta"] = bar_meta(out, stat, open_stat)
	return out


static func plain_bar_row(item: Array, width: float, touch: bool, open_stat: String,
		y: float) -> Dictionary:
	var stat := bar_stat(item)
	var meta := bar_meta(item, stat, open_stat)
	var h: float = WikiBarLayout.plain_height()
	if touch and not stat.is_empty():
		h = maxf(WikiBodyLayout.TAP_ROW_H, h)
	var row := {"k": "bar", "rect": Rect2(0.0, y, width, h),
		"label": str(item[0]), "value": float(item[1])}
	if not meta.is_empty():
		row["meta"] = meta
	if not stat.is_empty():
		row["stat"] = stat
		row["stat_cells"] = bar_cells(row)
	return row


static func bar_cells(row: Dictionary) -> Array:
	var stat: Variant = row.get("stat", null)
	if not (stat is Dictionary) or (stat as Dictionary).is_empty():
		return []
	var rect: Rect2 = row["rect"]
	var local := Rect2(0.0, 0.0, rect.size.x, rect.size.y)
	if str(row.get("slot_key", "")) != "":
		local = Rect2(0.0, 0.0, rect.size.x * 0.5, rect.size.y)
	return [{"rect": local, "stat": stat}]


static func grid_stat(meta: Dictionary) -> Dictionary:
	var stat: Variant = meta.get("stat", null)
	return stat if stat is Dictionary else {}


static func grid_groups(groups: Array, open_stat: String) -> Array:
	var out: Array = []
	for raw_group in groups:
		var group: Dictionary = (raw_group as Dictionary).duplicate()
		var old_cells: Array = group.get("cells", [])
		var cells: Array = []
		for raw_cell in old_cells:
			var cell: Array = (raw_cell as Array).duplicate()
			while cell.size() < 4:
				cell.append({})
			var meta: Dictionary = {}
			if cell[3] is Dictionary:
				meta = (cell[3] as Dictionary).duplicate()
			elif cell[3] is String:
				meta = {"metric_id": str(cell[3])}
			var stat := grid_stat(meta)
			if not stat.is_empty():
				var cue := cue_text(stat, open_stat)
				if cue != "":
					meta["cue"] = cue
					meta["cue_open"] = open_stat != "" \
						and str(stat.get("metric", "")) == open_stat
				meta["stat"] = stat
			cell[3] = meta
			cells.append(cell)
		group["cells"] = cells
		out.append(group)
	return out


static func grid_cells(chunk: Array, cols: int, row_h: float, width: float) -> Array:
	var gutter := ResponsiveGrid.GUTTER
	var card_w: float = ResponsiveGrid.cell_width(width, maxi(cols, 1), gutter)
	var rows_top: float = WikiBodyLayout.GRID_CARD_PAD + WikiBodyLayout.GRID_HEAD \
		+ WikiBodyLayout.GRID_CARD_RULE + WikiBodyLayout.GRID_CARD_GAP
	var out: Array = []
	for i in range(chunk.size()):
		var group: Dictionary = chunk[i]
		var x: float = ResponsiveGrid.cell_x(i, maxi(cols, 1), card_w, gutter, 0.0)
		var cells: Array = group.get("cells", [])
		for j in range(cells.size()):
			var cell: Array = cells[j]
			var meta: Dictionary = cell[3] if cell.size() > 3 and cell[3] is Dictionary else {}
			var stat := grid_stat(meta)
			if stat.is_empty():
				continue
			out.append({
				"rect": Rect2(x + 12.0, rows_top + row_h * float(j),
					maxf(card_w - 24.0, 1.0), row_h),
				"stat": stat,
			})
	return out
