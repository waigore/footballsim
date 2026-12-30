class_name WikiSquadCells
extends RefCounted


const NOTE_JOIN := " · "


static func cells(player: Dictionary, cache: Dictionary, columns: Array) -> Dictionary:
	var out: Array = []
	for id in columns:
		out.append(cell_text(str(id), player, cache))
	return {"cells": out, "flag": _nat_code(player)}


static func sort_keys(player: Dictionary, cache: Dictionary, columns: Array) -> Array:
	var out: Array = []
	for id in columns:
		out.append(sort_key(str(id), player, cache))
	return out


static func sort_key(id: String, raw: Variant, cache: Dictionary) -> Variant:
	var player: Dictionary = raw
	var pid := str(player.get("id", ""))
	match id:
		"num":
			return int(player.get("number", 0))
		"player":
			return str(player.get("name", ""))
		"pos":
			var role := "GK" if pid == str(cache.get("stand_in", "")) \
				else str(player.get("pos", ""))
			return WikiTableSort.pos_rank(role)
		"nat":
			var code := _nat_code(player)
			return null if code == "" else code
		"age":
			return int(player.get("age", 0))
		"ovr":
			return int(player.get("ovr", 0))
		"cond":
			if not bool(cache.get("show_condition", false)):
				return null
			var conditions: Dictionary = cache["batches"].get("cond", {})
			return SeasonCondition.read_in(conditions, pid)
		"avg5":
			var averages: Dictionary = cache["batches"].get("avg5", {})
			return float(averages[pid]) if averages.has(pid) else null
		"reg":
			return _state_raw(cache, pid)
		"note":
			var note := _note_text(player, cache)
			return null if note == "" else note
		"status":
			var status := _status_text(cache, pid)
			return null if status == "" else status
		"wage", "expires":
			return _contract_key(id, cache, pid)
		"apps", "gls", "ast", "yc", "rc":
			return _season_key(id, cache, pid)
		"pot", "wf", "sm", "rep":
			var extras: Dictionary = player.get("extras", {})
			var value := int(extras.get(str(WikiSquadColumns.EXTRA_FIELDS[id]), 0))
			return null if value <= 0 else value
	return _attribute_key(id, player)


static func _attribute_key(id: String, player: Dictionary) -> Variant:
	var spec := WikiSquadColumns.spec(id)
	var role := str(spec.get("role", "both"))
	var keeper := str(player.get("role", "")) == "GK"
	if role == "out" and keeper:
		return null
	if role == "gk" and not keeper:
		return null
	match str(spec.get("source", "")):
		"face":
			return int(player.get(id, 0))
		"glove":
			return int((player.get("gk", {}) as Dictionary).get(id, 0))
		"sub":
			return int((player.get("subs", {}) as Dictionary).get(id, 0))
	return null


static func _season_key(id: String, cache: Dictionary, pid: String) -> Variant:
	if not bool(cache.get("save", false)):
		return null
	var stats: Dictionary = cache["batches"].get("stats", {})
	if not stats.has(pid):
		return 0
	var line: Dictionary = stats[pid]
	return int(line.get(str(WikiSquadColumns.SEASON_FIELDS[id]), 0))


static func _contract_key(id: String, cache: Dictionary, pid: String) -> Variant:
	if not bool(cache.get("save", false)):
		return null
	var contracts: Dictionary = cache["batches"].get("contract", {})
	if not contracts.has(pid):
		return null
	var contract: Dictionary = contracts[pid]
	if id == "wage":
		return int(contract.get("wage", 0))
	var end := str(contract.get("end_date", ""))
	return null if end == "" else end


static func cell_text(id: String, raw: Variant, cache: Dictionary) -> String:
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
