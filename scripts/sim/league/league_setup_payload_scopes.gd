class_name LeagueSetupPayloadScopes
extends RefCounted


static func regions(records: Array) -> Array:
	var found: Array = []
	var seen := {}
	for record in records:
		for country in ((record as Dictionary).get("countries", []) as Array):
			var name := str(country)
			if seen.has(name):
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_REGION, "%s is listed in %s and %s" % [name,
					str(seen[name]), str((record as Dictionary).get("id", ""))]))
				continue
			seen[name] = str((record as Dictionary).get("id", ""))
	for country in LeagueTiers.countries():
		if not seen.has(str(country)):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_REGION, "%s sits in no region" % str(country)))
	return found


static func payload(floors: Dictionary, competitions: Array, cups: Array) -> Array:
	var found: Array = []
	if floors.is_empty() and competitions.is_empty() and cups.is_empty():
		return found
	var derived := LeagueFloors.floor_set(floors)
	for cid in derived:
		if not (competitions as Array).has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s is in the close-up but not the payload" % str(cid)))
	for cid in competitions:
		if not derived.has(cid):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_FLOOR, "%s is in the payload but not the close-up" % str(cid)))
	for country in cups:
		if str(floors.get(str(country), LeagueFloors.OFF)) == LeagueFloors.OFF:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS, "%s runs cups with no floor" % str(country)))
	if (competitions as Array).is_empty():
		found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CUPS, "the payload carries no competition"))
	return found


static func season_start(ctx: Dictionary) -> Array:
	var found: Array = []
	if not ctx.has("europe_tiers") and not ctx.has("south_tiers"):
		return found
	var europe := int(ctx.get("europe_tiers", 0))
	var south := int(ctx.get("south_tiers", 0))
	var expected := "south_america" if south > europe else "europe"
	if ctx.has("start") and not bool(ctx.get("override", false)):
		if str(ctx["start"]) != expected:
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_START, "default start %s should be %s (EU %d, SA %d)"
				% [str(ctx["start"]), expected, europe, south]))
	return found


static func continental(ctx: Dictionary) -> Array:
	var found: Array = []
	var floors: Dictionary = ctx.get("floors", {})
	if floors.is_empty():
		return found
	for region in LeagueRegions.regions():
		var region_id := str((region as Dictionary).get("id", ""))
		var continental: Dictionary = (region as Dictionary).get("continental", {})
		if continental.is_empty():
			continue
		var live := _region_live(floors, region_id)
		if ctx.has("toggles"):
			var toggles: Dictionary = ctx.get("toggles", {})
			if bool(toggles.get(region_id, false)) and not live:
				found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_CONTINENTAL,
					"%s's continental toggle is live with no floor set" % region_id))
	return found


static func _region_live(floors: Dictionary, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		if str(floors.get(str(country), LeagueFloors.OFF)) != LeagueFloors.OFF:
			return true
	return false
