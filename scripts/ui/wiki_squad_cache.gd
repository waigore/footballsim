class_name WikiSquadCache
extends RefCounted


static func build(club_id: String, data: Dictionary) -> Dictionary:
	var competition_id := str(data.get("competition_id", ""))
	if competition_id == "":
		competition_id = PLRepository.competition_of(club_id)
	var summary: Dictionary = data.get("summary", {})
	var squad := WikiModel.repo().squad(club_id)
	var roster := {}
	if not summary.is_empty():
		for raw in MarketRegistration.roster(club_id, competition_id):
			var row: Dictionary = raw
			roster[str(row.get("id", ""))] = row
	return {
		"club_id": club_id, "competition_id": competition_id, "squad": squad,
		"stand_in": WikiTeamRoster.stand_in_id(club_id),
		"absences": _merged_absences(club_id),
		"show_condition": SeasonCondition.enabled(), "summary": summary, "roster": roster,
		"registration": not summary.is_empty(), "save": LeagueLedger.bound(),
		"batches": {},
	}


static func _merged_absences(club_id: String) -> Dictionary:
	var absences := WikiAbsence.statuses(club_id)
	var tied := CupTied.club_labels(club_id)
	for player_id in tied:
		var parts: Array = []
		var existing := str(absences.get(player_id, ""))
		if existing != "":
			parts.append_array(Array(existing.split(WikiAbsence.SEPARATOR)))
		for label in tied[player_id]:
			if not parts.has(label):
				parts.append(label)
		absences[player_id] = WikiAbsence.SEPARATOR.join(PackedStringArray(parts))
	return absences


static func visible_columns(cache: Dictionary, state: Dictionary) -> Array:
	var wanted: Dictionary = {}
	for id in state.get("columns", []):
		wanted[str(id)] = true
	for pin in WikiSquadColumns.PINNED:
		wanted[pin] = true
	for id in ["cond", "reg", "note", "status"]:
		if not wanted.has(id):
			continue
		if id == "cond" and not bool(cache.get("show_condition", false)):
			wanted.erase(id)
		elif id != "cond" and not bool(cache.get("registration", false)):
			wanted.erase(id)
	var forced: Array = state.get("forced", [])
	for id in ["note", "status"]:
		if not wanted.has(id) or forced.has(id):
			continue
		if not _any_cell(id, cache):
			wanted.erase(id)
	var out: Array = []
	for id in WikiSquadColumns.all_ids():
		if wanted.has(str(id)):
			out.append(str(id))
	return out


static func _any_cell(id: String, cache: Dictionary) -> bool:
	for raw in cache.get("squad", []):
		if WikiSquadCells.cell_text(id, raw, cache) != "":
			return true
	return false


static func hint_of(id: String, cache: Dictionary, state: Dictionary) -> String:
	if id == "cond":
		var bound := bool(cache["show_condition"]) if cache.has("show_condition") \
			else SeasonCondition.enabled()
		return "" if bound else "SEASON ONLY"
	if id == "note" or id == "status":
		return "SHOWN WHEN PRESENT" if _auto_hidden(id, cache, state) else ""
	return ""


static func _auto_hidden(id: String, cache: Dictionary, state: Dictionary) -> bool:
	if not bool(cache.get("registration", false)):
		return false
	if not (state.get("columns", []) as Array).has(id):
		return false
	if (state.get("forced", []) as Array).has(id):
		return false
	return not _any_cell(id, cache)


static func _needed(columns: Array) -> Dictionary:
	var need := {"avg5": false, "stats": false, "contract": false, "cond": false}
	for id in columns:
		var key := str(id)
		if key == "avg5":
			need["avg5"] = true
		elif key == "cond":
			need["cond"] = true
		elif WikiSquadColumns.SEASON_IDS.has(key):
			need["stats"] = true
		elif WikiSquadColumns.CONTRACT_IDS.has(key):
			need["contract"] = true
	return need


static func ensure_batches(cache: Dictionary, columns: Array) -> void:
	var batches: Dictionary = cache["batches"]
	var need := _needed(columns)
	var club_id := str(cache.get("club_id", ""))
	var saved := bool(cache.get("save", false))
	if bool(need["avg5"]) and not batches.has("avg5"):
		batches["avg5"] = PlayerForm.club_averages(club_id)
	if bool(need["stats"]) and not batches.has("stats"):
		if saved:
			var index := 0
			if LeagueSave.current != null:
				index = LeagueSave.current.season_index()
			batches["stats"] = LeagueLedger.club_stats(club_id, index)
		else:
			batches["stats"] = {}
	if bool(need["contract"]) and not batches.has("contract"):
		batches["contract"] = MarketContracts.active_by_player(club_id) if saved else {}
	if bool(need["cond"]) and bool(cache.get("show_condition", false)) \
			and not batches.has("cond"):
		batches["cond"] = SeasonCondition.map_all()
