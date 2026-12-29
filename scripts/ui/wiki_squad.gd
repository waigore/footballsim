class_name WikiSquad
extends RefCounted


const NOTE_JOIN := " · "


static func append(out: Dictionary, club_id: String, _club: Dictionary,
		state_in: Dictionary = {}) -> void:
	out["blocks"].append({"k": "section", "text": "SQUAD"})
	var state: Dictionary = state_in if not state_in.is_empty() else WikiSquadColumns.load()
	var data := WikiTeamRoster.summary_data(club_id)
	for block in WikiTeamRoster.summary_blocks(club_id, data):
		out["blocks"].append(block)
	var cache := _cache(club_id, data)
	out["squad_cache"] = cache
	out["blocks"].append({"k": "door", "squad_door": true, "items": [{
		"text": door_text(state), "id": "squadcols:open", "accent": "", "on": false}]})
	out["blocks"].append(_table_block(cache, state))


static func door_text(state: Dictionary) -> String:
	return "COLUMNS  ·  %s  ▾" % WikiSquadColumns.preset_of(state)


static func _cache(club_id: String, data: Dictionary) -> Dictionary:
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


static func _visible_columns(cache: Dictionary, state: Dictionary) -> Array:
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
		if _cell_text(id, raw, cache) != "":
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


static func _ensure_batches(cache: Dictionary, columns: Array) -> void:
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


static func _table_block(cache: Dictionary, state: Dictionary) -> Dictionary:
	_ensure_batches(cache, state.get("columns", []))
	var columns := _visible_columns(cache, state)
	var heads: Array = []
	var widths: Array = []
	var text_cols: Array = []
	var flag_col := -1
	for id in columns:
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
		var built := _cells(player, cache, columns)
		rows.append({
			"cells": built["cells"],
			"target": {"page": WikiModel.PLAYER, "id": str(player.get("id", ""))},
			"club_cell": 1, "flag": built["flag"],
		})
	return {
		"k": "table", "squad_table": true, "fixed": true,
		"pinned": WikiSquadColumns.PINNED.size(), "cols": heads, "min_widths": widths,
		"text_cols": text_cols, "flag_col": flag_col, "rows": rows,
	}


static func _cells(player: Dictionary, cache: Dictionary, columns: Array) -> Dictionary:
	var out: Array = []
	for id in columns:
		out.append(_cell_text(str(id), player, cache))
	return {"cells": out, "flag": _nat_code(player)}


static func _cell_text(id: String, raw: Variant, cache: Dictionary) -> String:
	var player: Dictionary = raw
	var pid := str(player.get("id", ""))
	match id:
		"num":
			return str(int(player.get("number", 0)))
		"player":
			return str(player.get("name", ""))
		"pos":
			if pid == str(cache.get("stand_in", "")):
				return "GK"
			return str(player.get("pos", ""))
		"nat":
			var code := _nat_code(player)
			return "—" if code == "" else code
		"age":
			return str(int(player.get("age", 0)))
		"ovr":
			return str(int(player.get("ovr", 0)))
		"cond":
			if not bool(cache.get("show_condition", false)):
				return "—"
			var batches: Dictionary = cache.get("batches", {})
			var conditions: Dictionary = batches.get("cond", {})
			return SeasonCondition.band(SeasonCondition.read_in(conditions, pid))
		"avg5":
			var averages: Dictionary = cache["batches"].get("avg5", {})
			if not averages.has(pid):
				return "—"
			return "%.1f" % float(averages[pid])
		"reg":
			return _reg_state(cache, pid).to_upper()
		"note":
			return _note_text(player, cache)
		"status":
			return _status_text(cache, pid)
		"wage", "expires":
			return _contract_text(id, cache, pid)
		"apps", "gls", "ast", "yc", "rc":
			return _season_text(id, cache, pid)
		"pot", "wf", "sm", "rep":
			var extras: Dictionary = player.get("extras", {})
			var value := int(extras.get(str(WikiSquadColumns.EXTRA_FIELDS[id]), 0))
			return "—" if value <= 0 else str(value)
	return _attribute_text(id, player)


static func _attribute_text(id: String, player: Dictionary) -> String:
	var spec := WikiSquadColumns.spec(id)
	var role := str(spec.get("role", "both"))
	var keeper := str(player.get("role", "")) == "GK"
	if role == "out" and keeper:
		return ""
	if role == "gk" and not keeper:
		return ""
	match str(spec.get("source", "")):
		"face":
			return str(int(player.get(id, 0)))
		"glove":
			var glove: Dictionary = player.get("gk", {})
			return str(int(glove.get(id, 0)))
		"sub":
			var subs: Dictionary = player.get("subs", {})
			return str(int(subs.get(id, 0)))
	return ""


static func _season_text(id: String, cache: Dictionary, pid: String) -> String:
	if not bool(cache.get("save", false)):
		return "—"
	var stats: Dictionary = cache["batches"].get("stats", {})
	if not stats.has(pid):
		return "0"
	var line: Dictionary = stats[pid]
	return str(int(line.get(str(WikiSquadColumns.SEASON_FIELDS[id]), 0)))


static func _contract_text(id: String, cache: Dictionary, pid: String) -> String:
	if not bool(cache.get("save", false)):
		return "—"
	var contracts: Dictionary = cache["batches"].get("contract", {})
	if not contracts.has(pid):
		return "—"
	var contract: Dictionary = contracts[pid]
	if id == "wage":
		return MarketWages.weekly(int(contract.get("wage", 0)))
	var label := FixtureCalendar.day_label(str(contract.get("end_date", "")))
	return label if label != "" else "—"


static func _nat_code(player: Dictionary) -> String:
	return MarketNationalities.code_of(str(player.get("nationality", ""))).to_upper()


static func _state_raw(cache: Dictionary, pid: String) -> String:
	var roster: Dictionary = cache.get("roster", {})
	if not roster.has(pid):
		return MarketRegistration.REGISTERED
	var row: Dictionary = roster[pid]
	var value: Variant = row.get("state", "")
	var state := "" if value == null else str(value)
	return state if state != "" else MarketRegistration.REGISTERED


static func _reg_state(cache: Dictionary, pid: String) -> String:
	return _state_raw(cache, pid).to_upper()


static func _note_text(player: Dictionary, cache: Dictionary) -> String:
	if not bool(cache.get("registration", false)):
		return ""
	var pid := str(player.get("id", ""))
	var roster: Dictionary = cache.get("roster", {})
	if not roster.has(pid):
		return ""
	var row: Dictionary = roster[pid]
	var parts: Array = []
	var permit_raw: Variant = row.get("permit_state", "")
	var permit_state := "" if permit_raw == null else str(permit_raw)
	if permit_state == MarketRegistration.INELIGIBLE:
		parts.append(_permit_label(row, cache.get("summary", {}), int(player.get("ovr", 0))))
	else:
		var reason_raw: Variant = row.get("reason", "")
		var reason := "" if reason_raw == null else str(reason_raw)
		if reason != "" and reason != _state_raw(cache, pid):
			parts.append(MarketDealCopy.reason(reason))
	var exempt_raw: Variant = row.get("u21_exempt", 0)
	if exempt_raw != null and int(exempt_raw) == 1:
		parts.append("U21 EXEMPT")
	if MarketJapan.applies(str(cache.get("competition_id", ""))):
		var nationality := str(player.get("nationality", ""))
		if MarketJapan.is_partner(nationality):
			parts.append(WikiRegistration.PARTNER_TAG)
		elif MarketJapan.is_foreign(nationality):
			parts.append(WikiRegistration.FOREIGN_TAG)
	return NOTE_JOIN.join(PackedStringArray(parts))


static func _permit_label(row: Dictionary, summary: Dictionary, ovr: int) -> String:
	var floor_value := int(summary.get("permit_floor", 0))
	if floor_value > 0:
		return MarketDealCopy.permit(ovr, floor_value)
	var stored: Variant = row.get("permit_reason", "")
	var reason: String = str(stored) if stored != null and str(stored) != "" \
		else MarketRegistration.PERMIT
	return MarketDealCopy.reason(reason)


static func _status_text(cache: Dictionary, pid: String) -> String:
	var absences: Dictionary = cache.get("absences", {})
	var status := str(absences.get(pid, ""))
	if pid == str(cache.get("stand_in", "")):
		status = "STAND-IN" if status == "" else status + WikiAbsence.SEPARATOR + "STAND-IN"
	return status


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
		for key in ["cols", "min_widths", "text_cols", "flag_col", "rows"]:
			block[key] = table[key]
