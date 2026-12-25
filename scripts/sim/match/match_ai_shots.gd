class_name MatchAIShots
extends RefCounted


const SHOOT_XG_WEIGHT := 6.5
const SHOOT_THRESHOLD := 1.025
const CLOSE_SHOT_M := 16.0


var owner: MatchAIPlanning = null
var e = null
var last_shot := [-10.0, -10.0]


func _init(plan: MatchAIPlanning) -> void:
	owner = plan
	e = plan.e


func reset() -> void:
	last_shot = [-10.0, -10.0]


static func read_skill(p: Variant, dist: float) -> float:
	if dist < CLOSE_SHOT_M:
		return Attrs.shooting_skill(p)
	return Attrs.long_shot_skill(p)


func skill(p: Variant, dist: float) -> float:
	return read_skill(p, dist)


func score(sho: float, xg: float, pressure: float, blocked: float) -> float:
	var out: float = (sho / 100.0) * 1.05 + xg * SHOOT_XG_WEIGHT - pressure * 0.26 - blocked * 0.40
	if sho < 55.0:
		out -= 0.30
	return out


func try_shot(p: Variant, dist: float, angle: float, pressure: float,
		final_third: bool) -> bool:
	if owner.intent != null:
		return false
	var finishing: float = skill(p, dist)
	if not (dist < 27.0 and angle > 0.04 and p.cooldown <= 0.0 and finishing >= 40.0 \
			and e.clock - last_shot[p.team] > 5.0):
		return false
	var goal: Vector2 = e.target_goal_pos(p.team)
	var blocked: float = blocked_lanes(p, goal)
	var xg: float = e.expected_goals(p.pos, 0.0, p.team, p)
	var shoot_score: float = score(finishing, xg, pressure, blocked)
	if final_third and e.rng.randf() < 0.05:
		shoot_score += 0.35

	var to_goal: Vector2 = (goal - p.pos).normalized()
	var facing_goal: float = p.facing.dot(to_goal)
	if dist < 12.5 and blocked < 0.35 and facing_goal > 0.25 and e.rng.randf() < 0.38:
		finish(p, dist)
		return true
	if shoot_score > SHOOT_THRESHOLD + pressure * 0.18:
		finish(p, dist)
		return true
	return false


func blocked_lanes(p: Variant, goal: Vector2) -> float:
	return e.shot_block_share(p.pos, goal, p.team)


func try_long_shot(p: Variant, dist: float, pressure: float, angle: float) -> bool:
	if owner.intent != null:
		return false
	if not (dist >= 19.0 and dist < 30.0 and pressure < 0.55 and angle > 0.10 \
			and p.cooldown <= 0.0):
		return false
	if Attrs.long_shot_skill(p) > 68.0 and e.rng.randf() < 0.010:
		var lside: float = 1.0 if e.rng.randf() < 0.5 else -1.0
		e.shoot_ball(p, lside * e.rng.randf_range(1.8, 3.0), e.rng.randf_range(0.4, 1.8), 1.0)
		return true
	return false


func finish(p: Variant, dist: float) -> void:
	last_shot[p.team] = e.clock
	var gk = e._gk_of(1 - p.team)
	var gk_y: float = 34.0 if gk == null else gk.pos.y
	var side: float = 1.0 if gk_y >= 34.0 else -1.0
	var aim_y: float = 0.0
	var roll: float = e.rng.randf()
	if roll < 0.45:
		aim_y = side * e.rng.randf_range(2.4, 3.3)
	elif roll < 0.70:
		aim_y = -side * e.rng.randf_range(2.2, 3.2)
	else:
		aim_y = e.rng.randf_range(-1.2, 1.2)
	var aim_z: float = e.rng.randf_range(0.25, 1.5) if dist > 12.0 else e.rng.randf_range(0.2, 1.1)
	var power: float = clampf(0.88 + dist * 0.005, 0.85, 1.06)
	e.shoot_ball(p, aim_y, aim_z, power)
