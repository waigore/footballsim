class_name MatchStorylinesMismatch
extends RefCounted


const STRENGTH_GAP := 9.0
const REPUTATION_GAP := 25


static func pre(fixture: Dictionary, ctx: Dictionary) -> Dictionary:
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var home_info := _club(ctx, home)
	var away_info := _club(ctx, away)
	var home_tier := int(home_info.get("tier", 0))
	var away_tier := int(away_info.get("tier", 0))
	if home_tier > 0 and away_tier > 0 and home_tier != away_tier:
		var home_underdog := home_tier > away_tier
		return _tier_facts(fixture, home, away, home_tier, away_tier, home_underdog)
	var home_strength := float(home_info.get("strength", 0.0))
	var away_strength := float(away_info.get("strength", 0.0))
	if home_strength > 0.0 and away_strength > 0.0:
		if absf(home_strength - away_strength) < STRENGTH_GAP:
			return {}
		var home_weaker := home_strength < away_strength
		return _gap_facts(fixture, home, away, home_weaker, "strength_gap",
			snappedf(absf(home_strength - away_strength), 0.1), "ovr")
	var reps: Dictionary = ctx.get("reps", {})
	var home_rep := int(reps.get(home, 0))
	var away_rep := int(reps.get(away, 0))
	if home_rep > 0 and away_rep > 0 and absi(home_rep - away_rep) >= REPUTATION_GAP:
		var home_low := home_rep < away_rep
		return _gap_facts(fixture, home, away, home_low, "strength_gap",
			float(absi(home_rep - away_rep)), "reputation")
	return {}


static func post(fixture: Dictionary, ctx: Dictionary, base: Dictionary) -> Dictionary:
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var home_goals := int(fixture.get("home_goals", 0))
	var away_goals := int(fixture.get("away_goals", 0))
	if home_goals == away_goals:
		return {}
	var winner_home := home_goals > away_goals
	var winner := home if winner_home else away
	var loser := away if winner_home else home
	var winner_info := _club(ctx, winner)
	var loser_info := _club(ctx, loser)
	var winner_tier := int(winner_info.get("tier", 0))
	var loser_tier := int(loser_info.get("tier", 0))
	var reason := ""
	var gap := 0.0
	var basis := ""
	if winner_tier > 0 and loser_tier > 0 and winner_tier > loser_tier:
		reason = "tier_gap"
		gap = float(winner_tier - loser_tier)
		basis = "tier"
	else:
		if winner_tier > 0 and loser_tier > 0 and winner_tier < loser_tier:
			return {}
		var winner_strength := float(winner_info.get("strength", 0.0))
		var loser_strength := float(loser_info.get("strength", 0.0))
		if winner_strength > 0.0 and loser_strength > 0.0:
			if loser_strength - winner_strength >= STRENGTH_GAP:
				reason = "strength_gap"
				gap = snappedf(loser_strength - winner_strength, 0.1)
				basis = "ovr"
		else:
			var reps: Dictionary = ctx.get("reps", {})
			var winner_rep := int(reps.get(winner, 0))
			var loser_rep := int(reps.get(loser, 0))
			if winner_rep > 0 and loser_rep > 0 \
					and loser_rep - winner_rep >= REPUTATION_GAP:
				reason = "strength_gap"
				gap = float(loser_rep - winner_rep)
				basis = "reputation"
	if reason == "":
		return {}
	var facts: Dictionary = base.duplicate()
	facts["underdog_id"] = winner
	facts["underdog_name"] = _name(fixture, winner, "home_name" if winner_home else "away_name")
	facts["underdog_side"] = "home" if winner_home else "away"
	facts["giant_id"] = loser
	facts["giant_name"] = _name(fixture, loser, "away_name" if winner_home else "home_name")
	facts["reason"] = reason
	facts["gap"] = gap
	facts["gap_basis"] = basis
	if reason == "tier_gap":
		facts["underdog_tier"] = winner_tier
		facts["giant_tier"] = loser_tier
		facts["home_tier"] = int(_club(ctx, home).get("tier", 0))
		facts["away_tier"] = int(_club(ctx, away).get("tier", 0))
	return facts


static func _tier_facts(fixture: Dictionary, home: String, away: String,
		home_tier: int, away_tier: int, home_underdog: bool) -> Dictionary:
	var underdog_id := home if home_underdog else away
	var giant_id := away if home_underdog else home
	var underdog_side := "home" if home_underdog else "away"
	var giant_side := "away" if home_underdog else "home"
	return {
		"underdog_id": underdog_id,
		"underdog_name": _name(fixture, underdog_id, underdog_side + "_name"),
		"underdog_side": underdog_side,
		"giant_id": giant_id,
		"giant_name": _name(fixture, giant_id, giant_side + "_name"),
		"reason": "tier_gap",
		"gap": absi(home_tier - away_tier),
		"gap_basis": "tier",
		"underdog_tier": home_tier if home_underdog else away_tier,
		"giant_tier": away_tier if home_underdog else home_tier,
		"home_tier": home_tier,
		"away_tier": away_tier,
	}


static func _gap_facts(fixture: Dictionary, home: String, away: String,
		home_underdog: bool, reason: String, gap: float, basis: String) -> Dictionary:
	var underdog_id := home if home_underdog else away
	var giant_id := away if home_underdog else home
	var underdog_side := "home" if home_underdog else "away"
	var giant_side := "away" if home_underdog else "home"
	return {
		"underdog_id": underdog_id,
		"underdog_name": _name(fixture, underdog_id, underdog_side + "_name"),
		"underdog_side": underdog_side,
		"giant_id": giant_id,
		"giant_name": _name(fixture, giant_id, giant_side + "_name"),
		"reason": reason,
		"gap": gap,
		"gap_basis": basis,
	}


static func _name(fixture: Dictionary, club_id: String, key: String) -> String:
	var value := str(fixture.get(key, ""))
	return value if value != "" else club_id


static func _club(ctx: Dictionary, club_id: String) -> Dictionary:
	var clubs: Dictionary = ctx.get("clubs", {})
	return clubs.get(club_id, {})
