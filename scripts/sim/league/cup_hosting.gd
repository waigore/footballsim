class_name CupHosting
extends RefCounted


static func host_order(competition_id: String, round_id: String, a: String, b: String) -> Array:
	var host := str(LeagueCup.round_rule(competition_id, round_id).get("host", "draw"))
	if host == "lower":
		var tier_a := LeagueCup.tier_of(a)
		var tier_b := LeagueCup.tier_of(b)
		if tier_a != tier_b:
			return [b, a] if tier_a < tier_b else [a, b]
	if host == "lower_two":
		if LeagueCup.tier_of(b) - LeagueCup.tier_of(a) >= 2:
			return [b, a]
	return [a, b]


static func is_neutral(competition_id: String, round_id: String) -> bool:
	return str(LeagueCup.round_rule(competition_id, round_id).get("host", "draw")) == "neutral"


static func venue_of(competition_id: String, round_id: String) -> String:
	return str(LeagueCup.round_rule(competition_id, round_id).get("venue", ""))
