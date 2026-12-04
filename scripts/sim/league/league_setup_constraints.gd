class_name LeagueSetupConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league_setup"]
const DOMAIN := "league_setup"

const ID_REGION := "C-SETUP-01"
const ID_FLOOR := "C-SETUP-02"
const ID_CUPS := "C-SETUP-03"

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_regions(LeagueRegions.regions()))
	found.append_array(_payload(ctx.get("floors", {}), ctx.get("competitions", []),
		ctx.get("cups", [])))
	return _finish(scope, found)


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
	return [ID_REGION, ID_FLOOR, ID_CUPS]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if assert_on_breach and not unique.is_empty() and OS.is_debug_build():
		assert(false, "league setup constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())
