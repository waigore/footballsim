class_name MatchAIAttack
extends RefCounted


const RUN_PUSH := MatchMovementParams.RUN_PUSH
const RUN_HALF := MatchMovementParams.RUN_HALF
const RUN_LINE_BEHIND_MIN := MatchMovementParams.RUN_LINE_BEHIND_MIN
const RUN_LINE_BEHIND_MAX := MatchMovementParams.RUN_LINE_BEHIND_MAX
const RUN_WIDE_BAND := MatchMovementParams.RUN_WIDE_BAND
const RUN_ST_Y_BLEND := MatchMovementParams.RUN_ST_Y_BLEND
const SUPPORT_DIST := MatchMovementParams.SUPPORT_DIST
const SUPPORT_PUSH := MatchMovementParams.SUPPORT_PUSH
const SUPPORT_LEAD := MatchMovementParams.SUPPORT_LEAD
const SUPPORT_BLEND := MatchMovementParams.SUPPORT_BLEND
const WIDE_OUT_BLEND := MatchMovementParams.WIDE_OUT_BLEND
const WIDE_OUT_Y := MatchMovementParams.WIDE_OUT_Y
const WIDE_OUT_Y_FAR := MatchMovementParams.WIDE_OUT_Y_FAR
const OFFSIDE_CAP_PUSH := MatchMovementParams.OFFSIDE_CAP_PUSH
const OFFSIDE_CAP_MARGIN := MatchMovementParams.OFFSIDE_CAP_MARGIN
const REST_DEFENCE_SHELF_MIN := MatchMovementParams.REST_DEFENCE_SHELF_MIN
const REST_DEFENCE_SHELF_MAX := MatchMovementParams.REST_DEFENCE_SHELF_MAX
const OPEN_SUPPORT_MIN := MatchMovementParams.OPEN_SUPPORT_MIN
const OPEN_SUPPORT_MAX := MatchMovementParams.OPEN_SUPPORT_MAX


var e = null
var pq = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq


func shape(p: Variant, fallback: Vector2) -> Vector2:
	var ball = e.ball
	var ax: float = e.attacking_x(p.team, ball.pos)
	var my_ax: float = e.attacking_x(p.team, p.pos)
	var target := fallback
	if _is_rest_defence(p) and ax > e.L * 0.5:
		return _rest_shelf(p, target, ball)
	if e.push_of(p) >= RUN_PUSH and ax > e.L * RUN_HALF:
		target = _runner(p, target, my_ax)
	var owner = e.ball_owner()
	if owner != null and owner.team == p.team and owner.id != p.id \
			and p.pos.distance_to(owner.pos) < SUPPORT_DIST and e.push_of(p) > SUPPORT_PUSH:
		target = _support(p, target, owner)
	if p.role in ["RW", "LW"] and absf(ball.pos.y - 34.0) < RUN_WIDE_BAND:
		target = _wide(p, target)
	if e.push_of(p) >= OFFSIDE_CAP_PUSH:
		target = _cap_at_offside(p, target, ball)
	return target


func _is_rest_defence(p: Variant) -> bool:
	if AttrRoles.is_defender(p.role):
		return true
	return p.role in ["RDM", "LDM", "CDM"]


func _rest_shelf(p: Variant, target: Vector2, ball: Variant) -> Vector2:
	var ball_ax: float = e.attacking_x(p.team, ball.pos)
	var target_ax: float = e.attacking_x(p.team, target)
	var ceiling: float = ball_ax - REST_DEFENCE_SHELF_MIN
	var floor_depth: float = ball_ax - REST_DEFENCE_SHELF_MAX
	var shelf: float = clampf(target_ax, floor_depth, ceiling)
	var out := target
	out.x = e.pitch_x(p.team, maxf(0.08, shelf))
	return out


func _runner(p: Variant, target: Vector2, my_ax: float) -> Vector2:
	var line: float = pq.offside_line(p.team)
	var run_x: float = line - e.rng.randf_range(RUN_LINE_BEHIND_MIN, RUN_LINE_BEHIND_MAX)
	if my_ax >= run_x:
		return target
	var world_y: float = p.pos.y
	if p.role == "ST":
		world_y = lerpf(world_y, 34.0, RUN_ST_Y_BLEND)
	return Vector2(e.pitch_x(p.team, run_x), world_y)


func _support(p: Variant, target: Vector2, owner: Variant) -> Vector2:
	var ball_ax: float = e.attacking_x(p.team, e.ball.pos)
	if ball_ax > e.L * 0.72:
		var ahead: Vector2 = target
		var line: float = pq.offside_line(p.team)
		var box_edge: float = e.L - 16.5
		var want_ax: float = minf(box_edge + 3.0, line - OFFSIDE_CAP_MARGIN)
		if want_ax > e.attacking_x(p.team, target):
			ahead.x = e.pitch_x(p.team, want_ax)
			var pull: float = clampf((34.0 - p.pos.y) * 0.25, -4.0, 4.0)
			ahead.y += pull
			return target.lerp(ahead, SUPPORT_BLEND)
	var want: float = clampf(SUPPORT_DIST - 6.0, OPEN_SUPPORT_MIN, OPEN_SUPPORT_MAX)
	var offset: Vector2 = p.pos - owner.pos
	if offset.length() < 0.1:
		offset = (target - owner.pos)
	if offset.length() < 0.1:
		return target
	var dir: Vector2 = offset.normalized()
	var forward: float = dir.x * float(e.attacking_dir(p.team))
	var behind: float = clampf(forward, -0.55, 0.15)
	var lateral: float = signf(dir.y) if absf(dir.y) > 0.01 else 1.0
	var shadow: Vector2 = _shadow_away(owner, lateral)
	var pocket: Vector2 = owner.pos + Vector2(behind, shadow.y) * want
	pocket.x = clampf(pocket.x, 0.5, e.L - 0.5)
	pocket.y = clampf(pocket.y, 2.0, e.W - 2.0)
	return target.lerp(pocket, 0.30)


func _shadow_away(owner: Variant, lateral: float) -> Vector2:
	var near = e.nearest_opponent(owner.pos, owner.team)
	var lane: float = 0.0
	if near != null:
		lane = signf(owner.pos.y - near.pos.y)
	var side: float = lateral if lane == 0.0 else lane
	return Vector2(0.0, clampf(side, -1.0, 1.0) * 0.75)


func _wide(p: Variant, target: Vector2) -> Vector2:
	var out := target
	out.y = lerpf(out.y, WIDE_OUT_Y if p.role == "RW" else WIDE_OUT_Y_FAR, WIDE_OUT_BLEND)
	return out


func _cap_at_offside(p: Variant, target: Vector2, ball: Variant) -> Vector2:
	var line: float = pq.offside_line(p.team)
	var cap: float = line - OFFSIDE_CAP_MARGIN
	var target_ax: float = e.attacking_x(p.team, target)
	var ball_ax: float = e.attacking_x(p.team, ball.pos)
	if target_ax <= cap or ball_ax >= cap:
		return target
	var capped: float = maxf(cap, ball_ax) if ball_ax > e.L * 0.5 else cap
	var out := target
	out.x = e.pitch_x(p.team, capped)
	return out
