class_name SubstitutionPicker
extends RefCounted


const CONDITION_PENALTY := 30.0
const CONDITION_FLOOR := 0.40
const FLOOR_PENALTY := 1000.0
const EPSILON := 0.0001


static func role_family(role: String) -> String:
	match role:
		"RCB", "LCB":
			return "CB"
		"RDM", "LDM":
			return "CDM"
		"RWB":
			return "RB"
		"LWB":
			return "LB"
	return role


static func condition_of(conditions: Dictionary, player_id: String) -> float:
	if conditions.has(player_id):
		return clampf(float(conditions[player_id]), 0.0, 1.0)
	return 1.0


static func score(player: Dictionary, conditions: Dictionary) -> float:
	var condition := condition_of(conditions, str(player.get("id", "")))
	var out := float(player.get("ovr", 0)) - (1.0 - condition) * CONDITION_PENALTY
	if condition < CONDITION_FLOOR:
		out -= FLOOR_PENALTY
	return out


static func pool(bench: Array, for_gk: bool, appeared: Dictionary) -> Array:
	var out: Array = []
	for b in bench:
		if appeared.has(str(b.get("id", ""))):
			continue
		var keeper := str(b.get("role", "")) == "GK"
		if keeper != for_gk:
			continue
		out.append(b)
	return out


static func pick(bench: Array, want_role: String, for_gk: bool, appeared: Dictionary,
		conditions: Dictionary) -> Dictionary:
	var candidates := pool(bench, for_gk, appeared)
	if candidates.is_empty():
		return {}
	var want := role_family(want_role)
	var group: Array = []
	for b in candidates:
		if role_family(str(b.get("role", ""))) == want:
			group.append(b)
	var source: Array = group if not group.is_empty() else candidates
	var chosen: Dictionary = {}
	var chosen_score := -INF
	for b in source:
		var sc := score(b, conditions)
		if chosen.is_empty() or better(b, sc, chosen, chosen_score):
			chosen = b
			chosen_score = sc
	return {
		"player": chosen, "score": chosen_score, "source": source.duplicate(),
		"family_matched": not group.is_empty(), "reentered": false,
	}


static func better(candidate: Dictionary, candidate_score: float,
		chosen: Dictionary, chosen_score: float) -> bool:
	if absf(candidate_score - chosen_score) > EPSILON:
		return candidate_score > chosen_score
	return int(candidate.get("number", 0)) < int(chosen.get("number", 0))


static func verify(chosen: Dictionary, source: Array, conditions: Dictionary,
		appeared: Dictionary) -> Dictionary:
	if chosen.is_empty() or not source.has(chosen):
		return {"ok": false, "reason": "the pick is not on its source list"}
	if appeared.has(str(chosen.get("id", ""))):
		return {"ok": false, "reason": "the pick already appeared in this match"}
	var chosen_score := score(chosen, conditions)
	for b in source:
		if b == chosen:
			continue
		var sc := score(b, conditions)
		if sc > chosen_score + EPSILON:
			return {"ok": false, "reason": "a higher-rated bench body was passed over"}
		if absf(sc - chosen_score) <= EPSILON \
				and int(b.get("number", 0)) < int(chosen.get("number", 0)):
			return {"ok": false, "reason": "a tie was broken against the shirt number"}
	return {"ok": true, "reason": ""}
