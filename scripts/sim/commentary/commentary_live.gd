class_name CommentaryLive
extends RefCounted


static func _pick(rng: Variant, lines: Array, i: int = -1) -> String:
	if i >= 0:
		return lines[i % lines.size()]
	return lines[(rng as RandomNumberGenerator).randi_range(0, lines.size() - 1)]


static func _lane(ax: float, pos: Vector2) -> String:
	if absf(pos.y - 34.0) > 17.0:
		if ax > 60.0:
			return "out wide in the final third"
		return "out on the flank"
	if ax > 88.0:
		return "right on the edge of the box"
	if ax > 70.0:
		return "in the final third"
	if ax > 45.0:
		return "in midfield"
	if ax > 24.0:
		return "in their own half"
	return "deep"


static func _scoreline(home_short: String, home_goals: int, away_goals: int, away_short: String) -> String:
	return "%s %d-%d %s" % [home_short, home_goals, away_goals, away_short]


static func line(facts: Dictionary) -> String:
	var team_short: String = str(facts.get("team_short", ""))
	var other_short: String = str(facts.get("other_short", ""))
	if str(facts.get("phase", "")) == "restart":
		var k: String = str(facts.get("restart", ""))
		if k == "penalty":
			return "Penalty for %s. The ground holds its breath." % team_short
		if k == "corner":
			return "Corner for %s — bodies arriving in the box." % team_short
		if k == "throw_in":
			return "%s to restart from the touchline." % team_short
		if k == "goal_kick":
			return "Goal kick for %s." % team_short
		if k == "kickoff":
			return "%s lined up to get us going." % team_short
		return "%s over a free kick." % team_short
	var where: String = _lane(float(facts.get("attacking_x", 0.0)), facts.get("ball_pos", Vector2.ZERO))
	var i: int = int(float(facts.get("clock", 0.0)) * 0.4) % 3
	var tail := ""
	if float(facts.get("clock", 0.0)) > 4500.0 and int(facts.get("home_goals", 0)) != int(facts.get("away_goals", 0)):
		tail = "  %s." % _scoreline(str(facts.get("home_short", "")), int(facts.get("home_goals", 0)),
			int(facts.get("away_goals", 0)), str(facts.get("away_short", "")))
	var owner_name: String = str(facts.get("owner_name", ""))
	if bool(facts.get("owner_is_gk", false)):
		return "%s work it out from the back through the keeper." % team_short
	if bool(facts.get("owner", false)):
		if float(facts.get("pressure", 0.0)) >= 0.6:
			return _pick(null, [
				"%s snap at %s %s." % [other_short, owner_name, where],
				"%s is hounded %s by %s." % [owner_name, where, other_short],
				"%s press hard and %s has nowhere to go." % [other_short, owner_name],
			], i) + tail
		return _pick(null, [
			"%s carries it %s for %s." % [owner_name, where, team_short],
			"%s keep it patient %s." % [team_short, where],
			"%s build %s through %s." % [team_short, where, owner_name],
		], i) + tail
	return _pick(null, [
		"Loose ball %s — both sides scrapping for it." % where,
		"Scrappy stuff %s — nobody in control." % where,
		"It's pinball %s." % where,
	], i) + tail
