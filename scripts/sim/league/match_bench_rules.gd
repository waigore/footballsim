class_name MatchBenchRules
extends RefCounted


const DEFAULT := {
	"named": 9,
	"changes": 5,
	"stoppages": 3,
	"et_extra_sub": false,
	"et_extra_opportunity": false,
}


static func for_fixture(competition_id: String, round_id: String, leg: int = 1) -> Dictionary:
	var out: Dictionary = DEFAULT.duplicate(true)
	var rules: Dictionary = LeagueCup.rules(competition_id)
	var bench: Variant = rules.get("bench", {})
	if bench is Dictionary:
		_merge(out, bench)
	var round := LeagueCup.round_rule(competition_id, round_id)
	var round_bench: Variant = round.get("bench", {})
	if round_bench is Dictionary:
		_merge(out, round_bench)
	out["extra_time"] = _plays_extra_time(round, leg)
	return out


static func for_watch(competition_id: String, round_id: String, leg: int = 1,
		tie_carry: Array = [0, 0]) -> Dictionary:
	var out := for_fixture(competition_id, round_id, leg)
	var cup := LeagueCup.is_cup(competition_id)
	var uefa := LeagueUefa.is_continental(competition_id) and round_id != LeagueUefa.LEAGUE_STAGE
	var rule := LeagueCup.round_rule(competition_id, round_id)
	var deciding := cup or uefa
	var last := leg >= maxi(int(rule.get("legs", 1)), 1)
	var decider := "none"
	if deciding and last:
		decider = "extra" if _plays_extra_time(rule, leg) else "kicks"
	out["cup_tie"] = deciding
	out["decider"] = decider
	out["tie_carry"] = tie_carry.duplicate()
	out["extra_time"] = decider == "extra"
	return out


static func _merge(into: Dictionary, from: Dictionary) -> void:
	for key in from.keys():
		into[key] = from[key]


static func _plays_extra_time(round: Dictionary, leg: int) -> bool:
	if round.is_empty():
		return false
	var raw_legs := int(round.get("legs", 1))
	if raw_legs <= 0:
		return false
	var legs := maxi(raw_legs, 1)
	if int(leg) < legs:
		return false
	if round.has("extra_time"):
		return bool(round.get("extra_time"))
	return true
