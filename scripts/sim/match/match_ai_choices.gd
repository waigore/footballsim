class_name MatchAIPlanning
extends RefCounted


const CADENCE_DEEP := 0.15
const CADENCE_OPEN := 0.68
const CADENCE_DEEP_SCALE := 2.08
const CADENCE_OPEN_SCALE := 2.4
const CADENCE_CLIP_OPEN_SCALE := 2.08
const CADENCE_FLOOR := 0.15
const CADENCE_TEMPO_SPAN := 0.90
const CADENCE_TEMPO_MIN := 0.55
const CADENCE_TEMPO_MAX := 1.60
const CADENCE_PRESSURE := 0.18
const CADENCE_JITTER := 0.12
const PASS_MIN_SCORE := 0.40
const PASS_DRIBBLE_MARGIN := 1.95
const PASS_PRESSURE_MARGIN := 0.00
const PASS_SINGLE_MARGIN := 1.65
const PASS_FINAL_THIRD_MARGIN := 0.00


var e = null
var pq = null
var intent = null
var decide_cd = {}
var last_progress := [-1.0, -1.0]
var last_progress_clock := [0.0, 0.0]
var shots: MatchAIShots = null
var passes: MatchAIPasses = null


func _init(brain) -> void:
	e = brain.e
	pq = brain.pq
	shots = MatchAIShots.new(self)
	passes = MatchAIPasses.new(self)


func reset_state() -> void:
	passes.reset()
	shots.reset()
	decide_cd.clear()

func update(dt: float) -> void:
	var owner = e.ball_owner()
	if owner == null:
		return
	if owner.is_gk:
		_gk_distribute(owner)
	else:
		decide(owner)

func _gk_distribute(gk) -> void:
	if gk.action_t > 0.0:
		return
	gk.action_t = 0.5
	var style: Dictionary = e.style_of(gk.team)
	var press: float = e.pressure_on(gk)
	var possession: float = float(style["possession"])
	var roll: bool = e.rng.randf() < 0.62
	var mate = e._best_short_outlet(gk.team, gk) if possession > 0.58 and press < 0.9 \
		and roll else null
	if mate != null:
		e.pass_ball(gk, mate.pos + Vector2(e.attacking_dir(gk.team) * 2.0, 0.0), false, mate)
		gk.state = "gk"
		e._audit_keeper_release(true, possession, press, roll, true)
		return
	e._audit_keeper_release(false, possession, press, roll, false)
	gk.hand_since = -1.0
	e.keeper_clear(gk, Vector2(e.L * 0.5 + e.attacking_dir(gk.team) * 10.0, 34.0 + e.rng.randf_range(-18.0, 18.0)))

func decide(p) -> void:
	if not _due(p):
		return
	if intent != null and intent.decide(p):
		return
	var pressure: float = e.pressure_on(p)
	var goal: Vector2 = e.target_goal_pos(p.team)
	var dist: float = p.pos.distance_to(goal)
	var angle: float = e.opponent_goal_angle(p)
	var style: Dictionary = e.style_of(p.team)
	var own_third: bool = e.attacking_x(p.team, p.pos) < e.L * 0.34
	var final_third: bool = e.attacking_x(p.team, p.pos) > e.L * 0.66

	if shots.try_shot(p, dist, angle, pressure, final_third):
		return
	if shots.try_long_shot(p, dist, pressure, angle):
		return
	var break_pt: Variant = passes.recycle_break(p, pressure, style)
	if break_pt != null:
		var target: Vector2 = break_pt
		if e.verbose:
			e._vlog("  decide-break %s away from pressure %.2f" % [p.name, pressure])
		passes.remember(p)
		e.pass_ball(p, target, false, null, "pass")
		return
	var best = passes.best_pass(p, style)
	var drib_score: float = _dribble_score(p, dist, pressure, style, own_third)
	var clear_score: float = _clear_score(p, pressure, own_third)
	var pass_margin: float = _pass_margin(pressure, final_third, str(best["kind"]))

	if clear_score > drib_score and clear_score > best["score"]:
		var aim: Vector2 = Vector2(e.L * 0.5 + e.attacking_dir(p.team) * 14.0, clampf(34.0 + e.rng.randf_range(-18.0, 18.0), 8.0, e.W - 8.0))
		e.clear_ball(p, aim)
		return
	if best["mate"] != null and best["score"] > drib_score + pass_margin \
			and best["score"] > PASS_MIN_SCORE:
		if e.verbose:
			e._vlog("  decide-pass %s score=%.2f vs dribble %.2f (%s %.0fm)" % [best["mate"].name, best["score"], drib_score, best["kind"], p.pos.distance_to(best["mate"].pos)])
		passes.remember(p)
		e.pass_ball(p, best["point"], best["loft"], best["mate"], best["kind"])
		return
	_dribble(p, goal, pressure)
	if e.trace_enabled:
		trace_dribble(p, pressure, drib_score, best["score"], clear_score)


func _pass_margin(_pressure: float, final_third: bool, kind: String) -> float:
	if final_third or kind in ["cross", "through"]:
		return PASS_FINAL_THIRD_MARGIN
	return PASS_DRIBBLE_MARGIN


func trace_dribble(p: Variant, pressure: float, drib_score: float, pass_score: float, clear_score: float) -> void:
	e._trace("dribble", {"player": p.id, "team": p.team, "pos": p.pos, "target": p.target,
		"pressure": pressure, "dribble_score": drib_score, "pass_score": pass_score,
		"clear_score": clear_score, "hold": maxf(0.0, float(decide_cd.get(p.id, e.clock)) - e.clock)})


func _due(p) -> bool:
	if p.action_t > 0.0:
		return false
	var cd: float = decide_cd.get(p.id, 0.0)
	if e.clock < cd:
		return false
	var pressure: float = e.pressure_on(p)
	decide_cd[p.id] = e.clock + _cadence(p, pressure) \
		+ e.rng.randf_range(0.0, CADENCE_JITTER)
	return true


func _cadence(p: Variant, pressure: float) -> float:
	var tempo: float = float(e.style_of(p.team).get("tempo", 0.5))
	var deep_attack: bool = e.attacking_x(p.team, p.pos) > e.L * 0.62
	var open_scale: float = CADENCE_CLIP_OPEN_SCALE if intent != null else CADENCE_OPEN_SCALE
	return decide_cadence(tempo, pressure, deep_attack, open_scale)


static func decide_cadence(tempo: float, pressure: float, deep_attack: bool,
		open_scale: float = CADENCE_OPEN_SCALE) -> float:
	var base: float = CADENCE_DEEP if deep_attack else CADENCE_OPEN
	base *= CADENCE_DEEP_SCALE if deep_attack else open_scale
	base *= clampf(1.0 + (0.5 - clampf(tempo, 0.0, 1.0)) * CADENCE_TEMPO_SPAN,
		CADENCE_TEMPO_MIN, CADENCE_TEMPO_MAX)
	base *= 1.0 - clampf(pressure, 0.0, 1.5) * CADENCE_PRESSURE
	return maxf(base, CADENCE_FLOOR)


func decision_eta(p: Variant) -> float:
	return float(decide_cd.get(p.id, e.clock)) - e.clock


func hold_after_receive(p: Variant) -> void:
	var pressure: float = e.pressure_on(p)
	decide_cd[p.id] = e.clock + _cadence(p, pressure)


func _dribble_score(p, dist: float, pressure: float, style: Dictionary, own_third: bool) -> float:
	var space: float = pq.space_ahead(p)
	var score: float = Attrs.dribble_decision(p) * 1.18 + minf(space, 14.0) * 0.10 - pressure * 0.45
	score += Attrs.escape_skill(p) * clampf(pressure - 0.5, 0.0, 1.5) * 0.45
	score += _urgency(p.team) * 0.55
	if dist < 16.0:
		score -= 0.45
	score += (1.0 - style["directness"]) * 0.10
	if own_third and pressure > 1.0:
		score -= 0.55
	return score

func _clear_score(p, pressure: float, own_third: bool) -> float:
	var score := -0.15
	if own_third and pressure > 0.55 and p.role != "ST":
		score = 0.95 + pressure * 0.55
	if e.attacking_x(p.team, p.pos) < e.L * 0.13:
		score += 0.55
	return score

func _dribble(p, goal: Vector2, pressure: float) -> void:
	var dirv: Vector2 = (goal - p.pos).normalized()
	var near = null
	var nd: float = 1e9
	for q in e.players:
		if q.team == p.team or q.sent_off:
			continue
		var dq: float = p.pos.distance_to(q.pos)
		if dq < nd:
			nd = dq
			near = q
	if near != null and nd < 9.0:
		var away: Vector2 = (p.pos - near.pos).normalized()
		var w: float = clampf(1.0 - nd / 9.0, 0.0, 1.0)
		dirv = (dirv * (1.0 - w * 0.55) + away * (w * 0.65)).normalized()

	if p.role in ["RW", "LW"] and absf(p.pos.y - 34.0) > 16.0:
		dirv = (dirv + Vector2(0, signf(p.pos.y - 34.0)) * 0.15).normalized()
	var rem: float = maxf(0.25, float(decide_cd.get(p.id, e.clock)) - e.clock)
	var dlen: float = maxf(MatchMovementParams.DRIBBLE_RUN_MIN,
		p.spd_max * rem * MatchMovementParams.DRIBBLE_RUN_SCALE)
	var inset: float = MatchMovementParams.DRIBBLE_TARGET_INSET
	var run_target: Vector2 = p.pos + dirv * dlen
	p.target = Vector2(clampf(run_target.x, inset, e.L - inset),
		clampf(run_target.y, inset, e.W - inset))
	p.speed_scale = 1.0
	p.state = "dribble"

	if intent == null and pressure > 1.0 and e.rng.randf() < 0.012:
		var loose_dir: Vector2 = dirv.rotated(e.rng.randf_range(-0.8, 0.8))
		e.ball.owner_id = -1
		e.ball.vel = loose_dir * e.rng.randf_range(2.0, 4.5)
		e.ball.last_touch_id = p.id
		e.ball.last_touch_team = p.team
		p.has_ball = false
		if e.trace_enabled:
			e._trace("dribble_loss", {"player": p.id, "team": p.team, "pos": p.pos,
				"vel": e.ball.vel, "pressure": pressure})


func _urgency(t: int) -> float:
	var ball_ax: float = e.attacking_x(t, e.ball.pos)
	if last_progress[t] < 0.0:
		last_progress[t] = ball_ax
		last_progress_clock[t] = e.clock
		return 0.0
	if ball_ax > last_progress[t] + 9.0:
		last_progress[t] = ball_ax
		last_progress_clock[t] = e.clock
		return 0.0
	if ball_ax < last_progress[t] - 14.0:
		last_progress[t] = ball_ax
		last_progress_clock[t] = e.clock
		return 0.0
	var stale: float = e.clock - last_progress_clock[t]
	return clampf((stale - 5.0) / 8.0, 0.0, 1.0)
