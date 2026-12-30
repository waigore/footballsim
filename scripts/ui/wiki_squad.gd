class_name WikiSquad
extends RefCounted


static func append(out: Dictionary, club_id: String, _club: Dictionary,
		state_in: Dictionary = {}) -> void:
	out["blocks"].append({"k": "section", "text": "SQUAD"})
	var state: Dictionary = state_in if not state_in.is_empty() else WikiSquadColumns.load()
	var data := WikiTeamRoster.summary_data(club_id)
	for block in WikiTeamRoster.summary_blocks(club_id, data):
		out["blocks"].append(block)
	var cache := WikiSquadCache.build(club_id, data)
	out["squad_cache"] = cache
	out["blocks"].append({"k": "door", "squad_door": true, "items": [{
		"text": door_text(state), "id": "squadcols:open", "accent": "", "on": false}]})
	out["blocks"].append(_table_block(cache, state))


static func door_text(state: Dictionary) -> String:
	return "COLUMNS  ·  %s  ▾" % WikiSquadColumns.preset_of(state)


static func _table_block(cache: Dictionary, state: Dictionary) -> Dictionary:
	WikiSquadCache.ensure_batches(cache, state.get("columns", []))
	var columns := WikiSquadCache.visible_columns(cache, state)
	var col_ids: Array = []
	var sortable: Array = []
	var heads: Array = []
	var widths: Array = []
	var text_cols: Array = []
	var flag_col := -1
	for id in columns:
		col_ids.append(str(id))
		sortable.append(true)
		var spec := WikiSquadColumns.spec(str(id))
		heads.append(str(spec.get("head", "")))
		widths.append(float(spec.get("width", 44.0)))
		var kind := str(spec.get("kind", ""))
		if kind == "text" or kind == "nat":
			text_cols.append(heads.size() - 1)
		if str(id) == "nat":
			flag_col = heads.size() - 1
	var rows: Array = []
	for raw in cache.get("squad", []):
		var player: Dictionary = raw
		var built := WikiSquadCells.cells(player, cache, columns)
		rows.append({
			"cells": built["cells"],
			"sort_keys": WikiSquadCells.sort_keys(player, cache, columns),
			"target": {"page": WikiModel.PLAYER, "id": str(player.get("id", ""))},
			"club_cell": 1, "flag": built["flag"],
		})
	return {
		"k": "table", "squad_table": true, "fixed": true, "table_id": "team.squad",
		"col_ids": col_ids, "sortable": sortable,
		"sort_dirs": {"num": "asc", "pos": "asc", "expires": "asc"},
		"pinned": WikiSquadColumns.PINNED.size(), "cols": heads, "min_widths": widths,
		"text_cols": text_cols, "flag_col": flag_col, "rows": rows,
	}


static func refresh(page: Dictionary, state: Dictionary) -> void:
	var cache: Variant = page.get("squad_cache", {})
	if not (cache is Dictionary) or (cache as Dictionary).is_empty():
		return
	var table := _table_block(cache, state)
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if bool(block.get("squad_door", false)):
			var items: Array = block.get("items", [])
			if not items.is_empty():
				(items[0] as Dictionary)["text"] = door_text(state)
			continue
		if not bool(block.get("squad_table", false)):
			continue
		for key in ["table_id", "cols", "col_ids", "sortable", "sort_dirs", "min_widths",
				"text_cols", "flag_col", "rows"]:
			block[key] = table[key]
		block.erase("_builder_rows")
