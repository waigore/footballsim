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
