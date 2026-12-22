class_name LeagueSetupConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league_setup", "season_start", "continental", "custom_club"]
const DOMAIN := "league_setup"

const ID_REGION := "C-SETUP-01"
const ID_FLOOR := "C-SETUP-02"
const ID_CUPS := "C-SETUP-03"
const ID_START := "C-SETUP-04"
const ID_CONTINENTAL := "C-SETUP-05"
const ID_CUSTOM := "C-SETUP-06"

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_regions(LeagueRegions.regions()))
	found.append_array(_payload(ctx.get("floors", {}), ctx.get("competitions", []),
		ctx.get("cups", [])))
	found.append_array(_season_start(ctx))
	found.append_array(_continental(ctx))
	found.append_array(_custom_clubs(ctx.get("custom_clubs", [])))
	return _finish(scope, found)


static func _custom_clubs(files: Array) -> Array:
	var found: Array = []
	var ids := {}
	for raw in files:
		var entry: Dictionary = raw if raw is Dictionary else {}
		var stem := str(entry.get("file", "")).get_basename()
		var checked := CustomClubSchema.validate(entry.get("doc"), stem)
		for error in checked["errors"]:
			found.append(breach(ID_CUSTOM, "%s: %s" % [stem, str(error)]))
		var id := str((checked["club"] as Dictionary).get("id", ""))
		if id != "" and ids.has(id):
			found.append(breach(ID_CUSTOM, "%s: id %s is used by two files" % [stem, id]))
		ids[id] = true
	return found


static func _season_start(ctx: Dictionary) -> Array:
	var found: Array = []
	if not ctx.has("europe_tiers") and not ctx.has("south_tiers"):
		return found
	var europe := int(ctx.get("europe_tiers", 0))
	var south := int(ctx.get("south_tiers", 0))
	var expected := "south_america" if south > europe else "europe"
	if ctx.has("start") and not bool(ctx.get("override", false)):
		if str(ctx["start"]) != expected:
			found.append(breach(ID_START, "default start %s should be %s (EU %d, SA %d)"
				% [str(ctx["start"]), expected, europe, south]))
	return found


static func _continental(ctx: Dictionary) -> Array:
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
				found.append(breach(ID_CONTINENTAL,
					"%s's continental toggle is live with no floor set" % region_id))
	return found


static func _region_live(floors: Dictionary, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		if str(floors.get(str(country), LeagueFloors.OFF)) != LeagueFloors.OFF:
			return true
	return false


static func _regions(records: Array) -> Array:
	var found: Array = []
	var seen := {}
	for record in records:
		for country in ((record as Dictionary).get("countries", []) as Array):
			var name := str(country)
			if seen.has(name):
				found.append(breach(ID_REGION, "%s is listed in %s and %s" % [name,
					str(seen[name]), str((record as Dictionary).get("id", ""))]))
				continue
			seen[name] = str((record as Dictionary).get("id", ""))
	for country in LeagueTiers.countries():
		if not seen.has(str(country)):
			found.append(breach(ID_REGION, "%s sits in no region" % str(country)))
	return found


static func _payload(floors: Dictionary, competitions: Array, cups: Array) -> Array:
	var found: Array = []
	if floors.is_empty() and competitions.is_empty() and cups.is_empty():
		return found
	var derived := LeagueFloors.floor_set(floors)
	for cid in derived:
		if not (competitions as Array).has(cid):
			found.append(breach(ID_FLOOR, "%s is in the close-up but not the payload" % str(cid)))
	for cid in competitions:
		if not derived.has(cid):
			found.append(breach(ID_FLOOR, "%s is in the payload but not the close-up" % str(cid)))
	for country in cups:
		if str(floors.get(str(country), LeagueFloors.OFF)) == LeagueFloors.OFF:
			found.append(breach(ID_CUPS, "%s runs cups with no floor" % str(country)))
	if (competitions as Array).is_empty():
		found.append(breach(ID_CUPS, "the payload carries no competition"))
	return found


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("league_setup")


static func checked_ids() -> Array:
	return [ID_REGION, ID_FLOOR, ID_CUPS, ID_START, ID_CONTINENTAL, ID_CUSTOM]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish_unique(DOMAIN, scope, ConstraintBreaches.unique(found), assert_on_breach,
		registry_counts(), false)
