class_name MatchGoalSheet
extends RefCounted


const ASSIST_WINDOW := 16.0


static func scorer_of(ball: MatchBall, by_id: Dictionary,
		conceding_team: int) -> Dictionary:
	var scorer_id := int(ball.last_touch_id)
	if not ball.last_touch_fair and ball.fair_touch_id >= 0:
		scorer_id = int(ball.fair_touch_id)
	var scorer = by_id.get(scorer_id, null)
	return {"scorer": scorer, "own_goal": scorer != null and scorer.team == conceding_team}


static func assister_for(scorer: Variant, helper: Variant, scoring_team: int,
		age: float) -> Variant:
	if helper == null or scorer == null:
		return null
	if helper.team != scoring_team or helper.id == scorer.id:
		return null
	if age >= ASSIST_WINDOW:
		return null
	return helper


static func goal_record(scoring_team: int, conceding_team: int, scorer_name: String,
		assister: Variant, own_goal: bool, penalty: bool, minute: int) -> Dictionary:
	return {
		"team": scoring_team, "conceded_by": conceding_team,
		"scorer": scorer_name, "minute": minute, "own_goal": own_goal,
		"penalty": penalty,
		"assist": assister.name if assister != null else "",
		"assist_key": str(assister.key) if assister != null else "",
	}


static func goal_extra(own_goal: bool, penalty: bool, assister: Variant) -> Dictionary:
	var extra := {"xg": 0.0, "own_goal": own_goal, "penalty": penalty}
	if assister != null:
		extra["assist_key"] = str(assister.key)
		extra["assist_name"] = str(assister.name)
	return extra


static func celebration(players: Array, scoring_team: int, scorer_id: int,
		hub: Vector2) -> void:
	for p in players:
		if p.sent_off:
			continue
		if p.team != scoring_team:
			p.target = p.pos
			p.vel *= 0.2
			p.run_until = 0.0
			continue
		var is_scorer: bool = scorer_id >= 0 and p.id == scorer_id
		p.celebrate = 3.0 if is_scorer else 2.6
		p.speed_scale = 0.58
		if p.is_gk:
			p.target = p.pos
			p.vel *= 0.35
			continue
		if is_scorer:
			p.target = hub
			continue
		var ang := float((p.id * 47) % 360) * TAU / 360.0
		var rad := 1.8 + float(p.id % 5) * 0.65
		p.target = hub + Vector2(cos(ang), sin(ang)) * rad
		p.run_until = 0.0
