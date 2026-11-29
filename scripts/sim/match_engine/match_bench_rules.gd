class_name MatchBenchRules
extends RefCounted


const DEFAULT := {
	"named": 9,
	"changes": 5,
	"stoppages": 3,
	"et_extra_sub": 0,
	"et_extra_opportunity": 0,
	"plays_extra_time": false,
}

const CATALOG := {
	"FAC": {"named": 9, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"EFLC": {"named": 9, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"CS": {"named": 9, "changes": 5, "stoppages": 3, "et_extra_sub": 0, "et_extra_opportunity": 0},
	"CDR": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"SCE": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"DFBP": {"named": 9, "changes": 5, "stoppages": 3, "et_extra_sub": 0, "et_extra_opportunity": 1},
	"DFLS": {"named": 9, "changes": 5, "stoppages": 3, "et_extra_sub": 0, "et_extra_opportunity": 0},
	"CI": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"SCI": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"UCL": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"UEL": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
	"UECL": {"named": 12, "changes": 5, "stoppages": 3, "et_extra_sub": 1, "et_extra_opportunity": 1},
}


static func league_default() -> Dictionary:
	return DEFAULT.duplicate()


static func fac_style() -> Dictionary:
	return _with_et(CATALOG["FAC"], true)


static func dfbp_style() -> Dictionary:
	return _with_et(CATALOG["DFBP"], true)


static func bundle(named: int, changes: int, stoppages: int, et_sub: int, et_opp: int,
		plays_et: bool = false) -> Dictionary:
	return {
		"named": named, "changes": changes, "stoppages": stoppages,
		"et_extra_sub": et_sub, "et_extra_opportunity": et_opp,
		"plays_extra_time": plays_et,
	}


static func for_fixture(fx: Dictionary) -> Dictionary:
	var cid := str(fx.get("competition_id", ""))
	var round_id := str(fx.get("stage", ""))
	var leg := int(fx.get("leg", 1))
	return for_competition(cid, round_id, leg)


static func for_competition(competition_id: String, round_id: String = "",
		leg: int = 1) -> Dictionary:
	return from_rules(_rules_of(competition_id), competition_id, round_id, leg)


static func from_rules(rules: Dictionary, competition_id: String = "",
		round_id: String = "", leg: int = 1) -> Dictionary:
	var base: Dictionary = league_default()
	if CATALOG.has(competition_id):
		base = (CATALOG[competition_id] as Dictionary).duplicate()
	var seeded: Variant = rules.get("bench", {})
	if seeded is Dictionary and not (seeded as Dictionary).is_empty():
		base = _merge(base, seeded as Dictionary)
	var round := _round_of(rules, round_id)
	var round_bench: Variant = round.get("bench", {})
	if round_bench is Dictionary and not (round_bench as Dictionary).is_empty():
		base = _merge(base, round_bench as Dictionary)
	var plays := _plays_extra_time(rules, round_id, round, leg)
	if not plays:
		base["et_extra_sub"] = 0
		base["et_extra_opportunity"] = 0
	base["plays_extra_time"] = plays
	return base


static func _rules_of(competition_id: String) -> Dictionary:
	if competition_id == "":
		return {}
	var row := PLRepository.shared().competition(competition_id)
	var data: Variant = row.get("rules", {})
	return data if data is Dictionary else {}


static func _round_of(rules: Dictionary, round_id: String) -> Dictionary:
	if round_id == "":
		return {}
	for row in rules.get("rounds", []):
		if row is Dictionary and str((row as Dictionary).get("id", "")) == round_id:
			return row
	return {}


static func _plays_extra_time(rules: Dictionary, round_id: String, round: Dictionary,
		leg: int) -> bool:
	if round.is_empty():
		return false
	var kind := str(rules.get("kind", "league"))
	var legs := int(round.get("legs", 1))
	if kind == "continental":
		if round_id == "LP" or legs <= 0:
			return false
		if leg < legs:
			return false
		return bool(round.get("extra_time", true))
	if leg < legs:
		return false
	return bool(round.get("extra_time", false))


static func _merge(base: Dictionary, overlay: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for key in ["named", "changes", "stoppages", "et_extra_sub", "et_extra_opportunity"]:
		if overlay.has(key):
			out[key] = int(overlay[key])
	return out


static func _with_et(row: Dictionary, plays: bool) -> Dictionary:
	var out := row.duplicate()
	out["plays_extra_time"] = plays
	return out
