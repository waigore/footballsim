class_name LineupConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["xi"]
const DOMAIN := "lineup"
const WINDOW_MIN := 11

const ID_INELIGIBLE := "C-LINEUP-01"
const ID_UNAVAILABLE := "C-LINEUP-02"
const ID_KEEPER := "C-LINEUP-03"
const ID_SAVED := "C-LINEUP-04"
const ID_FLOOR := "C-LINEUP-05"
const ID_CATALOGUE := "C-LINEUP-08"
const ID_SHIRT := "C-LINEUP-06"
const ID_STAND := "C-LINEUP-07"
const ID_PREFERRED := "C-LINEUP-09"
const ID_PURE := "C-LINEUP-10"
const ID_ONE_SHAPE := "C-LINEUP-11"
const ID_TURKEY := "C-LINEUP-12"
const ID_SHEET := "C-LINEUP-13"
const MIN_PLAYERS := MatchFloor.MIN_PLAYERS

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String, club_id: String, competition_id: String = "",
		stage: String = "", overrides: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return {"ok": false, "reason": "no_club", "scope": scope, "breaches": [], "count": 0}
	var xi := saved_xi(team)
	var found := evaluate(team, competition_id, stage, xi, overrides)
	if bool(overrides.get("check_saved", false)):
		if not saved_matches(club_id, competition_id, stage):
			found.append(breach(ID_SAVED, "the saved XI is not the composed XI"))
		elif not LineupKeeperScopes.saved_names_keeper(team, competition_id, stage):
			found.append(breach(ID_SAVED, "the saved XI names a different keeper"))
	return _finish(scope, found)


static func evaluate(team: Dictionary, competition_id: String, stage: String,
		xi: Array, overrides: Dictionary = {}) -> Array:
	var club_id := str(team.get("id", ""))
	var pool := _pool(team)
	var ineligible := _ineligible(club_id, competition_id, stage)
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var fit := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if id != "" and not ineligible.has(id) and not unavailable.has(id):
			fit += 1
	var found: Array = []
	found.append_array(LineupShapeScopes.catalogue_breaches(team))
	found.append_array(LineupShapeScopes.shirt_breaches(team, competition_id, stage))
	found.append_array(LineupShapeScopes.selection_breaches(team, competition_id, stage))
	found.append_array(_turkey_limits(team, competition_id, stage, xi, pool, ineligible,
		unavailable))
	found.append_array(_sheet_limits(team, competition_id, stage, xi, pool, ineligible,
		unavailable))
	for p in xi:
		var id := str(p.get("id", ""))
		if id != "" and ineligible.has(id):
			found.append(breach(ID_INELIGIBLE, "%s is ineligible for %s" % [id, competition_id]))
	for p in xi:
		var other := str(p.get("id", ""))
		if other != "" and unavailable.has(other) and not ineligible.has(other):
			found.append(breach(ID_UNAVAILABLE, "%s is unavailable for %s" % [other, competition_id]))
	var keepers_fit := LineupKeeperScopes.keepers_fit(pool, ineligible, unavailable)
	if keepers_fit > 0 and LineupKeeperScopes.keepers_in(xi) != 1:
		found.append(breach(ID_KEEPER,
			"the XI holds %d keepers" % LineupKeeperScopes.keepers_in(xi)))
	elif keepers_fit == 0 and xi.size() >= MIN_PLAYERS \
			and not LineupKeeperScopes.nominated_first(xi, unavailable):
		found.append(breach(ID_KEEPER, "the keeper slot is not the nominated stand-in"))
	found.append_array(_floor(xi.size(), fit, bool(overrides.get("kicked_off", false))))
	return found


static func _floor(size: int, fit: int, kicked_off: bool) -> Array:
	if not kicked_off:
		return []
	var short := (size > 0 and size < MIN_PLAYERS) or (fit > 0 and fit < MIN_PLAYERS)
	if not short:
		return []
	return [breach(ID_FLOOR, "the side has %d fielded and %d fit bodies, below the floor of %d"
		% [size, fit, MIN_PLAYERS])]


static func _turkey_limits(team: Dictionary, competition_id: String, stage: String,
		xi: Array, pool: Array, ineligible: Dictionary, unavailable: Dictionary) -> Array:
	var club_id := str(team.get("id", ""))
	if club_id == "" or competition_id == "":
		return []
	if MarketWindows.country_of_club({
			"competition_id": PLRepository.competition_of(club_id),
			"country": PLRepository.shared().club_country(club_id),
		}) != MarketTurkey.ASSOCIATION:
		return []
	var details: Array = []
	details.append_array(TurkeyLineupLaw.pitch_breaches(club_id, competition_id, xi, pool,
		ineligible, unavailable))
	if competition_id == TurkeyLineupLaw.TURKEY_CUP:
		details.append_array(TurkeyLineupLaw.cup_breaches(club_id, stage, ineligible))
	var found: Array = []
	for detail in details:
		found.append(breach(ID_TURKEY, str(detail)))
	return found


static func _sheet_limits(team: Dictionary, competition_id: String, stage: String, xi: Array,
		pool: Array, ineligible: Dictionary, unavailable: Dictionary) -> Array:
	var association := MarketWindows.country_of_club(team)
	var club_id := str(team.get("id", ""))
	if xi.is_empty() or LineupSheetCap.cap_for(competition_id, association, club_id,
			stage) < 0:
		return []
	var blocked := ineligible.duplicate()
	blocked.merge(unavailable)
	var found: Array = []
	for detail in LineupSheetCap.sheet_breaches(competition_id, association, xi, pool,
			blocked, club_id, stage):
		found.append(breach(ID_SHEET, str(detail)))
	return found


static func saved_xi(team: Dictionary) -> Array:
	var club_id := str(team.get("id", ""))
	var by_id := {}
	for p in _pool(team):
		by_id[str(p.get("id", ""))] = p
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord;",
			[club_id]):
		var id := str(row.get("id", ""))
		if by_id.has(id):
			out.append(by_id[id])
	return out


static func saved_matches(club_id: String, competition_id: String = "",
		stage: String = "") -> bool:
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return true
	var picked := _ids(LineupSelection.pick(team, competition_id, stage))
	var saved := _ids(saved_xi(team))
	if saved.size() != picked.size():
		return false
	for id in saved:
		if not picked.has(str(id)):
			return false
	return true


static func after_xi(team: Dictionary, competition_id: String, stage: String,
		_xi: Array) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "xi"}
	return _finish("xi", evaluate(team, competition_id, stage, saved_xi(team)))


static func keeper_id(xi: Array) -> String:
	var picked: Variant = KeeperNomination.pick(xi)
	if picked is Dictionary:
		return str((picked as Dictionary).get("id", ""))
	return ""


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("lineup")


static func checked_ids() -> Array:
	return [ID_INELIGIBLE, ID_UNAVAILABLE, ID_KEEPER, ID_SAVED, ID_FLOOR, ID_CATALOGUE,
		ID_SHIRT, ID_STAND, ID_PREFERRED, ID_PURE, ID_ONE_SHAPE, ID_TURKEY, ID_SHEET]


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)


static func _pool(team: Dictionary) -> Array:
	var out: Array = []
	out.append_array(team.get("starters", []))
	out.append_array(team.get("bench", []))
	return out


static func _ineligible(club_id: String, competition_id: String,
		stage: String) -> Dictionary:
	return LineupEligibility.ineligible(club_id, competition_id, stage)


static func _ids(xi: Array) -> Dictionary:
	var out := {}
	for p in xi:
		out[str(p.get("id", ""))] = true
	return out
