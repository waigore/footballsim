class_name MatchSummarySheet
extends RefCounted


static func summary(engine: MatchEngine) -> Dictionary:
	var lines: Array = []
	for p in engine.appeared:
		if str(p.key) == "":
			continue
		lines.append(player_line(p, str(engine.teams[p.team]["id"])))
	return {
		"home": str(engine.teams[0]["id"]),
		"away": str(engine.teams[1]["id"]),
		"score": [int(engine.score[0]), int(engine.score[1])],
		"players": lines,
	}


static func player_line(p: MatchPlayer, club_id: String) -> Dictionary:
	var stats: Dictionary = p.stats
	return {
		"player_id": str(p.key), "club_id": club_id, "team": int(p.team),
		"minutes": 90,
		"goals": int(stats.get("goals", 0)),
		"assists": int(stats.get("assists", 0)),
		"shots": int(stats.get("shots", 0)),
		"passes": int(stats.get("passes", 0)),
		"passes_ok": int(stats.get("passes_ok", 0)),
		"tackles": int(stats.get("tackles", 0)),
		"saves": int(stats.get("saves", 0)),
		"yellow": int(p.yellow),
		"red": 1 if p.red else 0,
		"rating": PLSimStats.rating(stats),
	}


static func abandoned_kind(engine: MatchEngine) -> String:
	return str(engine.abandon_reason) if bool(engine.abandoned) else ""
