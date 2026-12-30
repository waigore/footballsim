class_name LeagueSaveDetails
extends RefCounted


const DETAIL_FULL := "full"
const DETAIL_FAST := "fast"

var actives: Array = []
var detail_by: Dictionary = {}
var pending_by: Dictionary = {}


func full_actives() -> Array:
	var out: Array = []
	for raw in actives:
		var cid := str(raw)
		if detail_of(cid) == DETAIL_FULL:
			out.append(cid)
	return out


func full_competition_ids() -> Array:
	return full_actives()


func fast_competition_ids() -> Array:
	var out: Array = []
	for raw in actives:
		var cid := str(raw)
		if detail_of(cid) == DETAIL_FAST:
			out.append(cid)
	return out


func detail_of(competition_id: String) -> String:
	var key := str(competition_id)
	if detail_by.has(key) and str(detail_by[key]) == DETAIL_FAST:
		return DETAIL_FAST
	return DETAIL_FULL


func is_full(competition_id: String) -> bool:
	return detail_of(competition_id) == DETAIL_FULL


func is_fast(competition_id: String) -> bool:
	return detail_of(competition_id) == DETAIL_FAST


func pending_detail_of(competition_id: String) -> String:
	var key := str(competition_id)
	if not pending_by.has(key):
		return ""
	var value := str(pending_by[key])
	if value == DETAIL_FULL or value == DETAIL_FAST:
		return value
	return ""


func load_details(rows: Dictionary = {}) -> void:
	var data := rows if not rows.is_empty() else LeagueSaveSchema.active_details()
	detail_by = data["detail"]
	pending_by = data["pending"]
