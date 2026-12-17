class_name OnPitchNonEu
extends RefCounted


const ASSOCIATION := {
	"CZ1": "CZE", "CZ2": "CZE", "CZC": "CZE",
}
const CAPS := {
	"CZ1": 5, "CZ2": 5, "CZC": 5,
}


static func association_for(competition_id: String) -> String:
	return str(ASSOCIATION.get(competition_id, ""))


static func cap_for(competition_id: String) -> int:
	if competition_id == "":
		return -1
	var rules: Dictionary = {}
	if LeagueCup.is_cup(competition_id):
		rules = LeagueCup.rules(competition_id)
	else:
		rules = LeagueRules.template(competition_id)
	var from_rules := int(rules.get("on_pitch_non_eu_cap", -1))
	if from_rules >= 0:
		return from_rules
	return int(CAPS.get(competition_id, -1))


static func applies(competition_id: String) -> bool:
	return cap_for(competition_id) >= 0 and association_for(competition_id) != ""


static func is_non_eu_player(player: Dictionary, association: String) -> bool:
	if association == "":
		return false
	return MarketEligibility.is_non_eu(str(player.get("nationality", "")), association)


static func should_enforce(fit: Array, association: String, cap: int) -> bool:
	if cap < 0 or association == "":
		return false
	var eu := 0
	var non := 0
	for p in fit:
		if is_non_eu_player(p as Dictionary, association):
			non += 1
		else:
			eu += 1
	return eu + mini(non, cap) >= MatchFloor.MIN_PLAYERS


static func count_non_eu(players: Array, association: String) -> int:
	var n := 0
	for p in players:
		if is_non_eu_player(p as Dictionary, association):
			n += 1
	return n


static func eu_only(players: Array, association: String) -> Array:
	var out: Array = []
	for p in players:
		if not is_non_eu_player(p as Dictionary, association):
			out.append(p)
	return out


static func filter_entries(bench: Array, on_pitch: Array, leaving: Dictionary,
		competition_id: String) -> Array:
	if not applies(competition_id):
		return bench
	var association := association_for(competition_id)
	var cap := cap_for(competition_id)
	var staying: Array = []
	var leave_id := str(leaving.get("id", leaving.get("key", "")))
	for p in on_pitch:
		var pid := str((p as Dictionary).get("id", (p as Dictionary).get("key", "")))
		if leave_id != "" and pid == leave_id:
			continue
		staying.append(p)
	var current := count_non_eu(staying, association)
	if current < cap:
		return bench
	var out: Array = []
	for b in bench:
		if not is_non_eu_player(b as Dictionary, association):
			out.append(b)
	return out
