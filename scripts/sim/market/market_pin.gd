class_name MarketPin
extends RefCounted


static func partition(rows: Array, starred: Dictionary, id_key: String = "player_id") -> Array:
	if starred.is_empty() or rows.is_empty():
		return rows.duplicate()
	var pinned: Array = []
	var rest: Array = []
	for row in rows:
		var raw: Dictionary = row
		var player_id := str(raw.get(id_key, ""))
		if player_id != "" and starred.has(player_id):
			pinned.append(row)
		else:
			rest.append(row)
	return pinned + rest


static func page(rows: Array, page_index: int, page_size: int) -> Dictionary:
	var size := maxi(page_size, 1)
	var total := rows.size()
	var pages := maxi(int(ceil(float(total) / float(size))), 1)
	var page := clampi(page_index, 0, pages - 1)
	var first := page * size
	var slice: Array = rows.slice(first, mini(first + size, total))
	return {"rows": slice, "page": page, "pages": pages, "total": total}


static func starred_set(player_ids: Array) -> Dictionary:
	var out := {}
	for player_id in player_ids:
		out[str(player_id)] = true
	return out
