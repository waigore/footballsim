class_name StorylineClaims
extends RefCounted


const STRENGTH_GAP := 9.0
const REPUTATION_GAP := 25


static func breaches(tag: String, fx: Dictionary, facts: Dictionary = {}) -> Array:
	if tag != "UPSET" and tag != "GIANT-KILLING":
		return []
	var verified: Dictionary = claim(fx, tag)
	if not bool(verified.get("ok", false)):
		return [_b(StorylineConstraints.ID_UPSET,
			"upset claim disagrees with recorded division, squad-strength and reputation gaps")]
	if facts.is_empty():
		return []
	return _fact_problems(tag, fx, facts, verified)


static func claim(fx: Dictionary, tag: String) -> Dictionary:
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	if home == "" or away == "" or home == away:
		return {}
	var info := _info(home, away)
	if not info.has(home) or not info.has(away):
		return {}
	var hi: Dictionary = info[home]
	var ai: Dictionary = info[away]
	var home_tier := int(hi.get("tier", 0))
	var away_tier := int(ai.get("tier", 0))
	var home_strength := float(hi.get("strength", 0.0))
	var away_strength := float(ai.get("strength", 0.0))
	var home_rep := int(hi.get("reputation", 0))
	var away_rep := int(ai.get("reputation", 0))
	if tag == "GIANT-KILLING":
		return _pre_claim(home, away, home_tier, away_tier,
			home_strength, away_strength, home_rep, away_rep)
	return _post_claim(fx, home, away, home_tier, away_tier,
		home_strength, away_strength, home_rep, away_rep)


static func _pre_claim(home: String, away: String, home_tier: int, away_tier: int,
		home_strength: float, away_strength: float, home_rep: int, away_rep: int) -> Dictionary:
	if home_tier > 0 and away_tier > 0 and home_tier != away_tier:
		var home_underdog := home_tier > away_tier
		return _row(home, away, home_underdog, "tier_gap",
			float(absi(home_tier - away_tier)), "tier",
			home_tier if home_underdog else away_tier,
			away_tier if home_underdog else home_tier,
			home_tier, away_tier)
	if home_strength > 0.0 and away_strength > 0.0:
		if absf(home_strength - away_strength) < STRENGTH_GAP:
			return {}
		return _row(home, away, home_strength < away_strength, "strength_gap",
			snappedf(absf(home_strength - away_strength), 0.1), "ovr",
			0, 0, home_tier, away_tier)
	if home_rep > 0 and away_rep > 0 and absi(home_rep - away_rep) >= REPUTATION_GAP:
		return _row(home, away, home_rep < away_rep, "strength_gap",
			float(absi(home_rep - away_rep)), "reputation",
			0, 0, home_tier, away_tier)
	return {}


static func _post_claim(fx: Dictionary, home: String, away: String,
		home_tier: int, away_tier: int, home_strength: float, away_strength: float,
		home_rep: int, away_rep: int) -> Dictionary:
	var home_goals := int(fx.get("home_goals", 0))
	var away_goals := int(fx.get("away_goals", 0))
	if home_goals == away_goals:
		return {}
	var winner_home := home_goals > away_goals
	var winner_tier := home_tier if winner_home else away_tier
	var loser_tier := away_tier if winner_home else home_tier
	var winner_strength := home_strength if winner_home else away_strength
	var loser_strength := away_strength if winner_home else home_strength
	var winner_rep := home_rep if winner_home else away_rep
	var loser_rep := away_rep if winner_home else home_rep
	var reason := ""
	var gap := 0.0
	var basis := ""
	if winner_tier > 0 and loser_tier > 0 and winner_tier > loser_tier:
		reason = "tier_gap"
		gap = float(winner_tier - loser_tier)
		basis = "tier"
	elif winner_tier > 0 and loser_tier > 0 and winner_tier < loser_tier:
		return {}
	elif winner_strength > 0.0 and loser_strength > 0.0:
		if loser_strength - winner_strength >= STRENGTH_GAP:
			reason = "strength_gap"
			gap = snappedf(loser_strength - winner_strength, 0.1)
			basis = "ovr"
	elif winner_rep > 0 and loser_rep > 0 and loser_rep - winner_rep >= REPUTATION_GAP:
		reason = "strength_gap"
		gap = float(loser_rep - winner_rep)
		basis = "reputation"
	if reason == "":
		return {}
	var underdog_tier := winner_tier if reason == "tier_gap" else 0
	var giant_tier := loser_tier if reason == "tier_gap" else 0
	return _row(home, away, winner_home, reason, gap, basis,
		underdog_tier, giant_tier, home_tier, away_tier)


static func _row(home: String, away: String, underdog_home: bool, reason: String,
		gap: float, basis: String, underdog_tier: int, giant_tier: int,
		home_tier: int, away_tier: int) -> Dictionary:
	return {
		"ok": true,
		"underdog_id": home if underdog_home else away,
		"underdog_side": "home" if underdog_home else "away",
		"giant_id": away if underdog_home else home,
		"reason": reason,
		"gap": gap,
		"gap_basis": basis,
		"underdog_tier": underdog_tier,
		"giant_tier": giant_tier,
		"home_tier": home_tier,
		"away_tier": away_tier,
	}


static func _fact_problems(tag: String, fx: Dictionary, facts: Dictionary,
		verified: Dictionary) -> Array:
	var out: Array = []
	var id := str(fx.get("id", ""))
	var required := ["underdog_id", "underdog_name", "underdog_side", "giant_id",
		"giant_name", "reason", "gap", "gap_basis"]
	for key in required:
		if not facts.has(key):
			out.append(_b(StorylineConstraints.ID_UPSET,
				"%s %s facts miss %s" % [tag, id, key]))
			continue
		if key != "gap" and str(facts.get(key, "")) == "":
			out.append(_b(StorylineConstraints.ID_UPSET,
				"%s %s facts carry an empty %s" % [tag, id, key]))
	if not out.is_empty():
		return out
	if str(facts.get("underdog_id", "")) != str(verified.get("underdog_id", "")) \
			or str(facts.get("giant_id", "")) != str(verified.get("giant_id", "")):
		out.append(_b(StorylineConstraints.ID_UPSET,
			"%s %s underdog or giant id disagrees with the recorded gap" % [tag, id]))
	if str(facts.get("underdog_side", "")) != str(verified.get("underdog_side", "")):
		out.append(_b(StorylineConstraints.ID_UPSET,
			"%s %s underdog side disagrees with the recorded gap" % [tag, id]))
	if str(facts.get("reason", "")) != str(verified.get("reason", "")) \
			or str(facts.get("gap_basis", "")) != str(verified.get("gap_basis", "")):
		out.append(_b(StorylineConstraints.ID_UPSET,
			"%s %s reason or gap_basis disagrees with the recorded gap" % [tag, id]))
	if absf(float(facts.get("gap", 0.0)) - float(verified.get("gap", 0.0))) > 0.0005:
		out.append(_b(StorylineConstraints.ID_UPSET,
			"%s %s gap disagrees with the recorded gap" % [tag, id]))
	_name_problem(tag, id, fx, facts, verified.get("underdog_id", ""),
		verified.get("underdog_side", ""), "underdog_name", out)
	_name_problem(tag, id, fx, facts, verified.get("giant_id", ""),
		"away" if str(verified.get("underdog_side", "")) == "home" else "home",
		"giant_name", out)
	if str(verified.get("reason", "")) == "tier_gap":
		if int(facts.get("underdog_tier", -1)) != int(verified.get("underdog_tier", 0)) \
				or int(facts.get("giant_tier", -1)) != int(verified.get("giant_tier", 0)):
			out.append(_b(StorylineConstraints.ID_UPSET,
				"%s %s underdog_tier or giant_tier disagrees with the recorded tiers" % [tag, id]))
		if int(facts.get("home_tier", -1)) != int(verified.get("home_tier", 0)) \
				or int(facts.get("away_tier", -1)) != int(verified.get("away_tier", 0)):
			out.append(_b(StorylineConstraints.ID_UPSET,
				"%s %s home_tier or away_tier disagrees with the recorded tiers" % [tag, id]))
	return out


static func _name_problem(tag: String, id: String, fx: Dictionary, facts: Dictionary,
		club_id: Variant, side: Variant, key: String, out: Array) -> void:
	var expected := str(fx.get("%s_name" % str(side), ""))
	if expected == "":
		expected = str(club_id)
	if str(facts.get(key, "")) != expected:
		out.append(_b(StorylineConstraints.ID_UPSET,
			"%s %s %s is not the recorded club name" % [tag, id, key]))


static func _info(home: String, away: String) -> Dictionary:
	var sql := "SELECT c.id AS id, c.competition_id AS competition_id, c.tier AS tier, "
	if PLDatabase.table_exists("club_finance"):
		sql += "COALESCE(f.reputation, 0) AS reputation FROM club c "
		sql += "LEFT JOIN club_finance f ON f.club_id = c.id "
	else:
		sql += "0 AS reputation FROM club c "
	sql += "WHERE c.id IN (?, ?);"
	var info := {}
	for raw in PLDatabase.rows(sql, [home, away]):
		var row: Dictionary = raw
		info[str(row.get("id", ""))] = {
			"tier": MatchStorylinesContext.resolve_tier(
				str(row.get("competition_id", "")), int(row.get("tier", 0))),
			"reputation": int(row.get("reputation", 0)),
		}
	var strengths := MatchStorylinesStature.strength_for([home, away])
	for club in info.keys():
		var row: Dictionary = info[club]
		row["strength"] = float(strengths.get(str(club), 0.0))
	return info


static func _b(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}
