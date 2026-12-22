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
	if host == "champion":
		if is_champion(competition_id, b) and not is_champion(competition_id, a):
			return [b, a]
	return [a, b]


static func is_champion(competition_id: String, club_id: String) -> bool:
	var row: Variant = LeagueCupPools.reading(LeagueSave.current, competition_id).get(club_id, {})
	return row is Dictionary and str((row as Dictionary).get("source", "")).ends_with(" 1ST")


static func venue_for(competition_id: String, round_id: String, tie_index: int = 0) -> String:
	var rule := LeagueCup.round_rule(competition_id, round_id)
	if str(rule.get("host", "draw")) != "neutral":
		return ""
	if tie_index > 0 and str(rule.get("second_venue", "")) != "":
		return str(rule.get("second_venue", ""))
	return str(rule.get("venue", ""))
