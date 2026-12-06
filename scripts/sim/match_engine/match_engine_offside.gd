extends "res://scripts/sim/match_engine/match_engine_presentation.gd"


func _check_offside_involvement() -> void:
	if phase != "play" or not offside_active:
		return
	if clip_guard >= 0 and ball.planned_goal:
		return
	var t := offside_phase_team
	var flagged: Array = []
	for p in players:
		if p.offside_flag and p.team == t and not p.sent_off:
			flagged.append(p)
	if flagged.is_empty():
		offside_active = false
		return
	var carrier = by_id.get(ball.owner_id, null)
	var keeper = _gk_of(1 - t)
	var sight_live: bool = keeper != null and not keeper.sent_off and is_attacking_third(t, ball.pos)
	for p in flagged:
		if _offside_challenges(p, carrier):
			_offside(p, "challenge")
			return
		if _offside_blocks_sight(p, keeper, sight_live):
			_offside(p, "sight")
			return
		if _offside_blocks_run(p, t):
			_offside(p, "run")
			return


func _offside_challenges(p: MatchPlayer, carrier: MatchPlayer) -> bool:
	if carrier == null or carrier.team == p.team or carrier.sent_off:
		return false
	if p.pos.distance_to(carrier.pos) > 1.9:
		return false
	return _closing_speed(p, carrier) >= 0.5


func _offside_blocks_sight(p: MatchPlayer, keeper: MatchPlayer, sight_live: bool) -> bool:
	if not sight_live:
		return false
	if ball.pos.distance_to(keeper.pos) < 0.5:
		return false
	if not _on_segment(p.pos, ball.pos, keeper.pos):
		return false
	return _segment_distance(p.pos, ball.pos, keeper.pos) <= 1.0


func _offside_blocks_run(p: MatchPlayer, t: int) -> bool:
	for q in players:
		if q.team == t or q.sent_off:
			continue
		if q.pos.distance_to(p.pos) > 1.0:
			continue
		if q.target.distance_to(ball.pos) > q.pos.distance_to(ball.pos):
			continue
		if not _on_segment(q.pos, p.pos, ball.pos):
			continue
		if _segment_distance(q.pos, p.pos, ball.pos) <= 1.0:
			return true
	return false
