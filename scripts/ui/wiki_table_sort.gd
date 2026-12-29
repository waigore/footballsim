class_name WikiTableSort
extends RefCounted


const DIR_ASC := "asc"
const DIR_DESC := "desc"
const EMPTY_DASH := "—"
const EMPTY_TO_PLAY := "TO PLAY"
const ARROW_UP := "▲"
const ARROW_DOWN := "▼"
const POS_GROUP_RANK := {"GK": 0, "DEF": 1, "MID": 2, "FWD": 3}
const POS_UNKNOWN_GROUP := 9
const POS_UNKNOWN_ROLE := 99


static func is_empty(key: Variant) -> bool:
	if key == null:
		return true
	if typeof(key) != TYPE_STRING:
		return false
	var text := str(key).strip_edges()
	return text == "" or text == EMPTY_DASH or text == EMPTY_TO_PLAY


static func is_iso_date(text: String) -> bool:
	if text.length() < 10:
		return false
	if text[4] != "-" or text[7] != "-":
		return false
	for index in [0, 1, 2, 3, 5, 6, 8, 9]:
		var code := text.unicode_at(int(index))
		if code < 48 or code > 57:
			return false
	return true


static func compare_keys(a: Variant, b: Variant) -> int:
	if _is_number(a) and _is_number(b):
		var fa := float(a)
		var fb := float(b)
		if fa < fb:
			return -1
		return 1 if fa > fb else 0
	if typeof(a) == TYPE_STRING and typeof(b) == TYPE_STRING:
		var sa := str(a)
		var sb := str(b)
		if is_iso_date(sa) and is_iso_date(sb):
			return _cmp_text(sa.substr(0, 10), sb.substr(0, 10))
		return _cmp_text(sa.to_lower(), sb.to_lower())
	return _cmp_text(str(a).to_lower(), str(b).to_lower())


static func pos_rank(role: String) -> Variant:
	var text := role.strip_edges().to_upper()
	if text == "":
		return null
	var probe := "ST" if text == "ATT" or text == "FWD" else text
	var group := MarketNeeds.group_of(probe)
	if group == "ATT":
		group = "FWD"
	var rank := int(POS_GROUP_RANK.get(group, POS_UNKNOWN_GROUP))
	var order := Formations.CANONICAL_ROLES.find(text)
	return rank * 100 + (order if order >= 0 else POS_UNKNOWN_ROLE)


static func column_index(block: Dictionary, col_id: String) -> int:
	if col_id.strip_edges() == "":
		return -1
	var ids: Variant = block.get("col_ids", null)
	if not (ids is Array):
		return -1
	var index := (ids as Array).find(col_id)
	if index < 0:
		return -1
	var flags: Variant = block.get("sortable", null)
	if not (flags is Array) or index >= (flags as Array).size():
		return -1
	if not bool((flags as Array)[index]):
		return -1
	return index


static func find_block(blocks: Array, table_id: String) -> Dictionary:
	if table_id == "":
		return {}
	for raw in blocks:
		var block: Dictionary = raw
		if str(block.get("k", "")) != "table":
			continue
		if str(block.get("table_id", "")) == table_id:
			return block
	return {}


static func natural_dir(block: Dictionary, col_id: String, index: int) -> String:
	var dirs: Variant = block.get("sort_dirs", {})
	if dirs is Dictionary:
		var explicit := str((dirs as Dictionary).get(col_id, ""))
		if explicit == DIR_ASC or explicit == DIR_DESC:
			return explicit
	for raw in block.get("rows", []):
		var key := row_key(raw, index)
		if is_empty(key):
			continue
		if _is_number(key):
			return DIR_DESC
		if typeof(key) == TYPE_STRING:
			return DIR_DESC if is_iso_date(str(key)) else DIR_ASC
		return DIR_ASC
	return DIR_ASC


static func next(sorts: Dictionary, blocks: Array, table_id: String,
		col_id: String) -> Dictionary:
	var block := find_block(blocks, table_id)
	if block.is_empty():
		return {}
	var index := column_index(block, col_id)
	if index < 0:
		return {}
	var dir := ""
	var saved: Variant = sorts.get(table_id, null)
	if saved is Dictionary:
		var entry: Dictionary = saved
		if str(entry.get("col", "")) == col_id:
			var prior := str(entry.get("dir", ""))
			if prior == DIR_ASC:
				dir = DIR_DESC
			elif prior == DIR_DESC:
				dir = DIR_ASC
	if dir == "":
		dir = natural_dir(block, col_id, index)
	return {"col": col_id, "dir": dir}


static func apply_blocks(blocks: Array, sorts: Dictionary) -> void:
	for raw in blocks:
		var block: Dictionary = raw
		if str(block.get("k", "")) != "table":
			continue
		var table_id := str(block.get("table_id", ""))
		if table_id == "":
			continue
		if not block.has("_builder_rows"):
			block["_builder_rows"] = (block.get("rows", []) as Array).duplicate()
		var base: Array = block["_builder_rows"]
		var entry: Variant = sorts.get(table_id, null)
		var col := ""
		var dir := ""
		if entry is Dictionary:
			col = str((entry as Dictionary).get("col", ""))
			dir = str((entry as Dictionary).get("dir", ""))
		var index := column_index(block, col)
		if index < 0 or (dir != DIR_ASC and dir != DIR_DESC):
			block["rows"] = base.duplicate()
			block["sort_col"] = ""
			block["sort_dir"] = ""
			continue
		block["rows"] = _sorted_rows(base, index, dir)
		block["sort_col"] = col
		block["sort_dir"] = dir


static func row_key(row: Variant, index: int) -> Variant:
	if not (row is Dictionary):
		return null
	var keys: Variant = (row as Dictionary).get("sort_keys", null)
	if not (keys is Array):
		return null
	if index < 0 or index >= (keys as Array).size():
		return null
	return (keys as Array)[index]


static func _sorted_rows(base: Array, index: int, dir: String) -> Array:
	var order: Array = []
	for i in range(base.size()):
		order.append([base[i], i, row_key(base[i], index)])
	var sign := 1 if dir == DIR_ASC else -1
	order.sort_custom(func(a: Array, b: Array) -> bool:
		var empty_a := is_empty(a[2])
		var empty_b := is_empty(b[2])
		if empty_a != empty_b:
			return not empty_a
		if not empty_a:
			var cmp := compare_keys(a[2], b[2])
			if cmp != 0:
				return cmp < 0 if sign > 0 else cmp > 0
		return int(a[1]) < int(b[1])
	)
	var out: Array = []
	for item in order:
		out.append(item[0])
	return out


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


static func _cmp_text(a: String, b: String) -> int:
	if a == b:
		return 0
	return -1 if a < b else 1
