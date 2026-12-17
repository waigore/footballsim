class_name CommentaryLiveEngine
extends RefCounted


static func facts_of(e: MatchEngine) -> Dictionary:
	var t: int = int(e.possession_team)
	var owner = e.ball_owner()
	return {
		"phase": str(e.phase),
		"restart": str(e.restart.get("type", "")),
		"team_short": str(e.teams[t]["data"]["short"]),
		"other_short": str(e.teams[1 - t]["data"]["short"]),
		"home_short": str(e.teams[0]["data"]["short"]),
		"away_short": str(e.teams[1]["data"]["short"]),
		"home_goals": int(e.score[0]),
		"away_goals": int(e.score[1]),
		"clock": float(e.clock),
		"attacking_x": float(e.attacking_x(t, e.ball.pos)),
		"ball_pos": e.ball.pos,
		"owner": owner != null,
		"owner_name": "" if owner == null else str(owner.name),
		"owner_is_gk": owner != null and bool(owner.is_gk),
		"pressure": 0.0 if owner == null else float(e.pressure_on(owner)),
	}


static func live(e: MatchEngine) -> String:
	return CommentaryLive.line(facts_of(e))
