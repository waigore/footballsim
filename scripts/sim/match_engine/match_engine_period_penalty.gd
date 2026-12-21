extends "res://scripts/sim/match_engine/match_engine_injuries.gd"


const PERIOD_STOP_SPEED := 0.45
const PERIOD_TOUCH_RADIUS := 1.6
const PERIOD_TOUCH_DELAY := 0.15


func _period_penalty_pending() -> bool:
	return phase == "restart" and str(restart.get("type", "")) == "penalty"


func _period_holds_open() -> bool:
	return end_of_period_kick or _period_penalty_pending()


func _reset_period_tracking() -> void:
	penalty_awarded_period = false
	penalty_taken_period = false
	period_extension = false
	period_extension_added = 0.0
	end_of_period_kick = false
	period_completion = ""
	period_penalty_take_clock = -1.0
	period_penalty_team = -1
	period_penalty_taker_id = -1
	period_goal_by_taker = false
	kickoff_after_period_goal = false
	taker_second_touch = false
	penalty_double_pending = false
	penalty_live = false
	penalty_live_taker_id = -1
	penalty_live_team = -1


func _note_penalty_award(taker: MatchPlayer, team: int) -> void:
	penalty_awarded_period = true
	period_penalty_team = team
	period_penalty_taker_id = taker.id if taker != null else -1
	period_penalty_take_clock = -1.0


func _note_penalty_clear() -> void:
	penalty_live = false


func _note_penalty_taken(taker: MatchPlayer, team: int) -> void:
	penalty_taken_period = true
	penalty_live = true
	penalty_live_taker_id = taker.id if taker != null else -1
	penalty_live_team = team
	period_penalty_team = team
	period_penalty_taker_id = penalty_live_taker_id
	period_penalty_take_clock = clock
	if clock >= _period_limit():
		_begin_end_of_period_penalty()


func _arm_period_extension() -> void:
	if period_extension:
		return
	period_extension = true
	period_extension_added = _period_added()


func _begin_end_of_period_penalty() -> void:
	end_of_period_kick = true
	period_completion = ""
	period_goal_by_taker = false
	kickoff_after_period_goal = false
	MatchClockConstraints.audit("penalty", self)


func _flush_penalty_double_touch() -> void:
	if not penalty_double_pending:
		return
	penalty_double_pending = false
	var taker = by_id.get(penalty_live_taker_id, null)
	if taker == null:
		return
	taker_second_touch = true
	taker.cooldown = 0.4
	_emit("penalty_double_touch",
		_narrate("penalty_double_touch", {"player": taker.name}), 1 - taker.team, taker)
	_start_restart("free_kick", 1 - taker.team, taker.pos, true)


func _tick_period_penalty(dt: float) -> void:
	_move_players(dt)
	_ball_physics(dt)
	_update_trails(dt)
	_resolve_period_penalty()


func _resolve_period_penalty() -> void:
	if clock - period_penalty_take_clock < PERIOD_TOUCH_DELAY:
		return
	if ball.pos.x <= 0.0 or ball.pos.x >= L:
		_resolve_period_goal_line()
		return
	if ball.pos.y <= 0.0 or ball.pos.y >= W:
		_complete_period_penalty("out")
		return
	if ball.owner_id >= 0:
		_resolve_period_owner()
		return
	if ball.vel.length() <= PERIOD_STOP_SPEED and ball.z <= 0.05:
		_complete_period_penalty("stopped")
		return
	if ball.z >= 2.1:
		return
	for q in players:
		if q.sent_off:
			continue
		if q.is_gk and q.team == 1 - period_penalty_team:
			continue
		if q.pos.distance_to(ball.pos) > PERIOD_TOUCH_RADIUS:
			continue
		if q.id == period_penalty_taker_id:
			taker_second_touch = true
		_complete_period_penalty("touch")
		return


func _resolve_period_owner() -> void:
	var holder = by_id.get(ball.owner_id, null)
	if holder == null:
		_complete_period_penalty("touch")
		return
	if holder.is_gk and holder.team == 1 - period_penalty_team:
		return
	if holder.id == period_penalty_taker_id:
		taker_second_touch = true
	_complete_period_penalty("touch")


func _resolve_period_goal_line() -> void:
	var goal_team: int = defending_team(ball.pos)
	if goal_team < 0:
		_complete_period_penalty("out")
		return
	var keeper_line: float = own_goal_pos(goal_team).x
	var cross: Vector2 = MatchStats.goal_plane_point(ball.pos, ball.vel, ball.z, ball.vz,
		keeper_line)
	if absf(cross.x - W * 0.5) <= GOAL_W * 0.5 and cross.y <= GOAL_H and cross.y >= -0.1 \
			and ball.shot_branch != "miss" and ball.shot_branch != "frame":
		if not ball.planned_goal and _parry_period_kick(goal_team, keeper_line):
			return
		period_goal_by_taker = ball.last_touch_id == period_penalty_taker_id
		period_completion = "goal"
		kickoff_after_period_goal = false
		_score_goal(goal_team, true)
		_close_period_after_penalty()
		return
	_complete_period_penalty("out")


func _parry_period_kick(goal_team: int, keeper_line: float) -> bool:
	var gk = _gk_of(goal_team)
	if gk == null or gk.sent_off:
		return false
	var cross_y: float = MatchStats.goal_plane_point(
		ball.pos, ball.vel, ball.z, ball.vz, keeper_line).x
	var save_p: float = ball.shot_save_p
	if save_p < 0.0:
		save_p = line_save_chance(gk, goal_team, cross_y, ball.vel.length())
	var contact := keeper_contact(gk, goal_team, cross_y)
	if save_p <= 0.0 or not bool(contact["reachable"]) or rng.randf() >= save_p:
		_audit_contact_save(contact, false)
		return false
	var was_shot: bool = ball.shot_team >= 0 and not ball.shot_saved
	var point: Vector2 = contact["contact"]
	var body: Vector2 = contact["body"]
	var incoming: Vector2 = ball.vel
	var incoming_speed: float = incoming.length()
	var out_speed: float = AttrKeeper.rebound_speed(gk, incoming_speed, rng.randf())
	gk.pos = point
	gk.target = point
	gk.vel = Vector2.ZERO
	ball.pos = point
	ball.vel = MatchContact.deflect(incoming, point - body,
		Vector2(attacking_dir(goal_team), 0.0), out_speed)
	ball.z = AttrKeeper.REBOUND_Z
	ball.vz = AttrKeeper.REBOUND_VZ
	ball.shot_team = -1
	ball.shot_saved = true
	ball.shot_save_p = -1.0
	ball.shot_branch = ""
	gk.cooldown = 0.5
	if was_shot:
		gk.stats["saves"] += 1
		stats[goal_team]["saves"] += 1
		if trace_enabled:
			_trace("save", MatchTrace.save_fields(gk, "period_penalty", ball))
		_emit("save", _narrate("save", {"player": gk.name, "credit": _shot_credit(gk),
			"how": "goal_line", "xg": ball.shot_xg}), goal_team, gk)
		_flash(1.0)
	_audit_contact_save(contact, true, incoming_speed, ball.vel.length())
	return true


func _complete_period_penalty(kind: String) -> void:
	period_completion = kind
	kickoff_after_period_goal = false
	_close_period_after_penalty()


func _close_period_after_penalty() -> void:
	end_of_period_kick = false
	penalty_live = false
	MatchPeriodSheet.close(self)
