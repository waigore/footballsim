class_name LeagueSetupDetailScopes
extends RefCounted


static func world_cups(ctx: Dictionary) -> Array:
	var found: Array = []
	var raw: Variant = ctx.get("cup_details", null)
	if not (raw is Dictionary):
		return found
	var details: Dictionary = raw
	var full := LeagueSetupPayloadScopes._as_ids(ctx.get("full", []))
	var cups_on := bool(ctx.get("cups_on", false))
	var off := LeagueSetupPayloadScopes._as_ids(ctx.get("cups_off", []))
	var customs := LeagueSetupPayloadScopes._as_ids(ctx.get("custom_cups", []))
	var shipped: Array = []
	for row in PLRepository.shared().cups():
		var cid := str((row as Dictionary).get("id", ""))
		if CustomCompetitionSchema.custom_id(cid) == "":
			shipped.append(cid)
	for cid in shipped:
		if not details.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS,
				"a world save does not activate shipped cup %s" % cid))
	for cid in customs:
		if not details.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS,
				"a world save does not activate custom cup %s" % cid))
	for raw_key in details.keys():
		var cid := str(raw_key)
		var custom := CustomCompetitionSchema.custom_id(cid) != "" or customs.has(cid)
		if not custom and not shipped.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS,
				"cup %s is active without being shipped or installed" % cid))
			continue
		var detail := str(details[raw_key])
		if detail != CompetitionDetail.DETAIL_FULL and detail != CompetitionDetail.DETAIL_FAST:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS,
				"cup %s has invalid detail %s" % [cid, detail]))
			continue
		var wanted := CompetitionDetail.DETAIL_FULL if custom \
			else _cup_detail(cid, full, cups_on, off)
		if detail != wanted:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS,
				"cup %s carries detail %s but belongs in %s" % [cid, detail, wanted]))
	return found


static func _cup_detail(cid: String, full: Array, cups_on: bool, off: Array) -> String:
	if not cups_on:
		return CompetitionDetail.DETAIL_FAST
	var row: Dictionary = PLRepository.shared().competition(cid)
	var country := str(row.get("country", ""))
	if country == "" or off.has(country):
		return CompetitionDetail.DETAIL_FAST
	for raw in LeagueTiers.chain(country):
		if full.has(str(raw)):
			return CompetitionDetail.DETAIL_FULL
	return CompetitionDetail.DETAIL_FAST


static func world_continental(ctx: Dictionary) -> Array:
	var found: Array = []
	var raw: Variant = ctx.get("continental_details", null)
	if not (raw is Dictionary):
		return found
	var details: Dictionary = raw
	var full := LeagueSetupPayloadScopes._as_ids(ctx.get("full", []))
	var toggles: Dictionary = ctx.get("toggles", {})
	var shipped: Array = []
	for row in PLRepository.shared().continentals():
		shipped.append(str((row as Dictionary).get("id", "")))
	for cid in shipped:
		if not details.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
				"a world save does not activate continental competition %s" % cid))
	for raw_key in details.keys():
		var cid := str(raw_key)
		if not shipped.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
				"%s is active without being a shipped continental competition" % cid))
			continue
		var detail := str(details[raw_key])
		if detail != CompetitionDetail.DETAIL_FULL and detail != CompetitionDetail.DETAIL_FAST:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
				"%s carries invalid detail %s" % [cid, detail]))
			continue
		var region := _region_of(CompetitionRules.confederation(cid))
		var wanted := CompetitionDetail.DETAIL_FAST
		if region != "" and bool(toggles.get(region, false)) \
				and _region_full(full, region):
			wanted = CompetitionDetail.DETAIL_FULL
		if detail != wanted:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
				"%s carries detail %s but belongs in %s" % [cid, detail, wanted]))
	return found


static func _region_of(confederation: String) -> String:
	for raw in LeagueRegions.regions():
		var record: Dictionary = raw
		var continental: Variant = record.get("continental", {})
		if continental is Dictionary \
				and str((continental as Dictionary).get("id", "")) == confederation:
			return str(record.get("id", ""))
	return ""


static func _region_full(full: Array, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		for raw in LeagueTiers.chain(str(country)):
			if full.has(str(raw)):
				return true
	return false


static func legacy_cups(ctx: Dictionary) -> Array:
	var found: Array = []
	var raw: Variant = ctx.get("cup_details", null)
	if not (raw is Dictionary):
		return found
	var details: Dictionary = raw
	for raw_key in details.keys():
		if str(details[raw_key]) != CompetitionDetail.DETAIL_FULL:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS,
				"a legacy save's cup %s is not in Full detail" % str(raw_key)))
	return found


static func legacy_continental(ctx: Dictionary) -> Array:
	var found: Array = []
	var raw: Variant = ctx.get("continental_details", null)
	if not (raw is Dictionary):
		return found
	var details: Dictionary = raw
	for raw_key in details.keys():
		if str(details[raw_key]) != CompetitionDetail.DETAIL_FULL:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
				"a legacy save's continental competition %s is not in Full detail"
				% str(raw_key)))
	return found


static func cases(cases: Array) -> Array:
	var found: Array = []
	for raw in cases:
		found.append_array(_case(raw if raw is Dictionary else {}))
	return found


static func _case(case: Dictionary) -> Array:
	var state := _state(case)
	var request: Dictionary = case.get("request", {}) if case.get("request") is Dictionary else {}
	var result: Dictionary = case.get("result", {}) if case.get("result") is Dictionary else {}
	var expected := _expected(state, request)
	var code := str(expected.get("code", ""))
	var okay := code == ""
	var found: Array = []
	if bool(result.get("ok", false)) != okay:
		found.append(_breach("queued transition reported ok=%s but should be ok=%s"
			% [str(bool(result.get("ok", false))), str(okay)]))
	if str(result.get("code", "")) != code:
		found.append(_breach("queued transition code %s should be %s"
			% [str(result.get("code", "")), code]))
	if not okay and str(result.get("reason", "")) == "":
		found.append(_breach("a refused transition carries no plain-English reason"))
	var after := _after_pending(case)
	found.append_array(_pending_checks(state, after, expected.get("pending", {})))
	found.append_array(_invariants(state, after))
	return found


static func _state(case: Dictionary) -> Dictionary:
	var actives: Array = []
	var raw_actives: Variant = case.get("actives", [])
	if raw_actives is Array:
		for raw in raw_actives:
			if not actives.has(str(raw)):
				actives.append(str(raw))
	return {
		"actives": actives,
		"details": case.get("details", {}) if case.get("details") is Dictionary else {},
		"pending": case.get("pending", {}) if case.get("pending") is Dictionary else {},
		"hosts": case.get("hosts", {}) if case.get("hosts") is Dictionary else {},
	}


static func _after_pending(case: Dictionary) -> Dictionary:
	var after: Dictionary = case.get("after", {}) if case.get("after") is Dictionary else {}
	var raw: Variant = after.get("pending", {})
	var out := {}
	if raw is Dictionary:
		for key in raw.keys():
			out[str(key)] = str(raw[key])
	return out


static func _stored(state: Dictionary, cid: String) -> String:
	var details: Dictionary = state["details"]
	var value := str(details.get(cid, "full"))
	return "fast" if value == "fast" else "full"


static func _pending_value(state: Dictionary, cid: String) -> String:
	var pending: Dictionary = state["pending"]
	var value := str(pending.get(cid, ""))
	return value if value == "full" or value == "fast" else ""


static func _effective(state: Dictionary, cid: String) -> String:
	var pending := _pending_value(state, cid)
	return pending if pending != "" else _stored(state, cid)


static func _base(state: Dictionary) -> Dictionary:
	var out := {}
	for raw in state["actives"]:
		var cid := str(raw)
		out[cid] = _effective(state, cid)
	return out


static func _expected(state: Dictionary, request: Dictionary) -> Dictionary:
	var kind := str(request.get("kind", ""))
	if kind == "nation_floor":
		return _expect_floor(state, str(request.get("country", "")), str(request.get("floor_id", "")))
	if kind == "competition":
		return _expect_competition(state, str(request.get("competition_id", "")),
			str(request.get("detail", "")))
	if kind == "cancel_nation":
		return _expect_cancel_nation(state, str(request.get("country", "")))
	if kind == "cancel_competition":
		return _expect_cancel_competition(state, str(request.get("competition_id", "")))
	if kind == "cancel_all":
		return _expect_cancel_all(state)
	return _settle(state, {"code": "bad_request", "desired": _base(state)})


static func _expect_floor(state: Dictionary, country: String, floor_id: String) -> Dictionary:
	var actives: Array = state["actives"]
	var chain: Array = []
	for raw in LeagueTiers.chain(country):
		var cid := str(raw)
		if actives.has(cid):
			chain.append(cid)
	if chain.is_empty():
		return _settle(state, {"code": SimulationDetailQueue.CODE_UNKNOWN_COUNTRY})
	var floor_index := -1
	if floor_id != "":
		floor_index = chain.find(floor_id)
		if floor_index < 0:
			return _settle(state, {"code": SimulationDetailQueue.CODE_INVALID_FLOOR})
	var desired := _base(state)
	for i in range(chain.size()):
		desired[str(chain[i])] = "full" if i <= floor_index else "fast"
	return _settle(state, _verdict(state, desired))


static func _expect_competition(state: Dictionary, cid: String, detail: String) -> Dictionary:
	if detail != "full" and detail != "fast":
		return _settle(state, {"code": SimulationDetailQueue.CODE_INVALID_DETAIL})
	var actives: Array = state["actives"]
	if not actives.has(cid):
		return _settle(state, {"code": SimulationDetailQueue.CODE_UNKNOWN_COMPETITION})
	var full: Array = []
	for raw in actives:
		var id := str(raw)
		if _effective(state, id) == "full":
			full.append(id)
	var next_full: Array = LeagueTiers.cascading_on(full, cid)
	if detail == "fast":
		next_full = LeagueTiers.cascading_off(full, cid)
	var desired := {}
	for raw in actives:
		var id := str(raw)
		desired[id] = "full" if next_full.has(id) else "fast"
	return _settle(state, _verdict(state, desired))


static func _expect_cancel_nation(state: Dictionary, country: String) -> Dictionary:
	var ids: Array = []
	for raw in state["actives"]:
		var cid := str(raw)
		if LeagueTiers.country_of(cid) == country:
			ids.append(cid)
	if ids.is_empty():
		return _settle(state, {"code": SimulationDetailQueue.CODE_UNKNOWN_COUNTRY})
	var desired := _base(state)
	for raw in ids:
		var cid := str(raw)
		desired[cid] = _stored(state, cid)
	return _settle(state, _verdict(state, desired))


static func _expect_cancel_competition(state: Dictionary, cid: String) -> Dictionary:
	if not (state["actives"] as Array).has(cid):
		return _settle(state, {"code": SimulationDetailQueue.CODE_UNKNOWN_COMPETITION})
	var desired := _base(state)
	desired[cid] = _stored(state, cid)
	return _settle(state, _verdict(state, desired))


static func _expect_cancel_all(state: Dictionary) -> Dictionary:
	var desired := {}
	for raw in state["actives"]:
		var cid := str(raw)
		desired[cid] = _stored(state, cid)
	return _settle(state, _verdict(state, desired))


static func _verdict(state: Dictionary, desired: Dictionary) -> Dictionary:
	var full_count := 0
	for raw in state["actives"]:
		var cid := str(raw)
		var target := str(desired.get(cid, _effective(state, cid)))
		if target == "full":
			full_count += 1
			continue
		var held := SimulationDetailReads.lock_against(cid, state["hosts"])
		if bool(held["locked"]):
			return {"code": str(held["code"]), "desired": desired}
	if full_count == 0:
		return {"code": SimulationDetailQueue.CODE_LAST_FULL, "desired": desired}
	return {"code": "", "desired": desired}


static func _settle(state: Dictionary, verdict: Dictionary) -> Dictionary:
	var code := str(verdict.get("code", ""))
	if code != "":
		var unchanged: Dictionary = (state["pending"] as Dictionary).duplicate()
		return {"code": code, "pending": unchanged}
	var out := {}
	var desired: Dictionary = verdict.get("desired", {})
	for raw in state["actives"]:
		var cid := str(raw)
		var target := str(desired.get(cid, _effective(state, cid)))
		out[cid] = target if target != _stored(state, cid) else ""
	return {"code": "", "pending": out}


static func _pending_checks(state: Dictionary, after: Dictionary, want: Dictionary) -> Array:
	var found: Array = []
	for raw in state["actives"]:
		var cid := str(raw)
		var got := str(after.get(cid, ""))
		var expected := str(want.get(cid, ""))
		if got != expected:
			found.append(_breach("%s pending detail should be '%s' but is '%s'"
				% [cid, expected, got]))
		if got == _stored(state, cid) and got != "":
			found.append(_breach("no-op target for %s was not normalized to an empty pending value" % cid))
	for key in after.keys():
		if str(after[key]) != "" and not (state["actives"] as Array).has(str(key)):
			found.append(_breach("%s is not an active league but carries a pending detail" % str(key)))
	return found


static func _invariants(state: Dictionary, after: Dictionary) -> Array:
	var found: Array = []
	var effective := {}
	var full_count := 0
	for raw in state["actives"]:
		var cid := str(raw)
		var pending := str(after.get(cid, ""))
		if pending != "" and pending != "full" and pending != "fast":
			found.append(_breach("%s has an invalid pending detail '%s'" % [cid, pending]))
		var value := pending if pending == "full" or pending == "fast" else _stored(state, cid)
		effective[cid] = value
		if value == "full":
			full_count += 1
			continue
		var held := SimulationDetailReads.lock_against(cid, state["hosts"])
		if bool(held["locked"]):
			found.append(_breach("%s must stay Full (%s) but its effective detail is Fast"
				% [cid, str(held["reason"])]))
	if full_count == 0:
		found.append(_breach("no league stays in Full Simulation across the save"))
	found.append_array(_close_up(state, effective))
	return found


static func _close_up(state: Dictionary, effective: Dictionary) -> Array:
	var found: Array = []
	var actives: Array = state["actives"]
	var seen := {}
	for raw in actives:
		var country := LeagueTiers.country_of(str(raw))
		if country == "" or seen.has(country):
			continue
		seen[country] = true
		var saw_fast := false
		for tier in LeagueTiers.chain(country):
			var cid := str(tier)
			if not actives.has(cid):
				continue
			var value := str(effective.get(cid, "full"))
			if value == "fast":
				saw_fast = true
			elif saw_fast:
				found.append(_breach("%s stays Full below a Fast tier in %s; the nation floor close-up is broken"
					% [cid, country]))
	return found


static func _breach(text: String) -> Dictionary:
	return LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_DETAIL, text)
