class_name AfcAccessConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["entrants", "zones", "finals", "new_zealand", "regeneration", "prizes"]
const DOMAIN := "afc-access"

const ID_ELITE := "C-AFC-01"
const ID_TWO := "C-AFC-02"
const ID_ZONES := "C-AFC-03"
const ID_FINALS := "C-AFC-04"
const ID_NEW_ZEALAND := "C-AFC-05"
const ID_REGEN := "C-AFC-06"
const ID_PRIZES := "C-AFC-07"

const ELITE_TOTAL := 36
const TWO_TOTAL := 35
const ZONE_FIELD := 16
const DROPS_PER_ZONE := 2
const LOCAL_STAGES := {"ACLE": ["PS", "LS", "R16"], "ACL2": ["PS", "GS", "R16", "QF", "SF"]}
const CROSS_STAGES := {"ACLE": "QF", "ACL2": "F"}
const AUSTRALIA := "AUS"

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"entrants":
			found.append_array(AfcAccessEntrantScopes.entrants(ctx))
		"zones":
			found.append_array(AfcAccessDrawScopes.zones(ctx))
		"finals":
			found.append_array(AfcAccessDrawScopes.finals(ctx))
		"new_zealand":
			found.append_array(AfcAccessDrawScopes.new_zealand(ctx))
		"regeneration":
			found.append_array(AfcAccessRegen.check(_with_reads(ctx)))
		"prizes":
			found.append_array(AfcAccessPrizeScopes.prizes(ctx))
	return _finish(scope, found)


static func audit(ctx: Dictionary = {}) -> Dictionary:
	var full := _with_reads(ctx)
	var ids: Array = []
	for scope in SCOPES:
		for item in (scan(str(scope), full).get("breaches", []) as Array):
			var id := str((item as Dictionary).get("id", ""))
			if not ids.has(id):
				ids.append(id)
	ids.sort()
	return {"ok": ids.is_empty(), "breached": ids}


static func _with_reads(ctx: Dictionary) -> Dictionary:
	var full := ctx.duplicate()
	if not full.has("members"):
		full["members"] = AfcAccessReads.members()
	if not full.has("fixtures"):
		full["fixtures"] = AfcAccessReads.fixtures()
	if not full.has("groups"):
		full["groups"] = AfcAccessReads.groups()
	if not full.has("active"):
		full["active"] = AfcAccessReads.active()
	if not full.has("authored"):
		full["authored"] = AfcAccessReads.authored()
	if not full.has("holders"):
		full["holders"] = AfcAccessReads.holders(LeagueSave.current)
	if not full.has("prelim_done"):
		full["prelim_done"] = LeagueAfc.stage_complete(LeagueAfc.ELITE, LeagueAfc.PRELIM)
	return full


static func members(ctx: Dictionary) -> Array:
	return ctx["members"] if ctx.has("members") else AfcAccessReads.members()


static func fixtures(ctx: Dictionary) -> Array:
	return ctx["fixtures"] if ctx.has("fixtures") else AfcAccessReads.fixtures()


static func groups(ctx: Dictionary) -> Array:
	return ctx["groups"] if ctx.has("groups") else AfcAccessReads.groups()


static func checked_ids() -> Array:
	return [ID_ELITE, ID_TWO, ID_ZONES, ID_FINALS, ID_NEW_ZEALAND, ID_REGEN, ID_PRIZES]


static func context(_save: LeagueSave = null, _played_season: int = 0) -> Dictionary:
	return {}


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
