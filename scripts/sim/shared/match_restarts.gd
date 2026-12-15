class_name MatchRestarts
extends RefCounted


const READY_RADIUS := 8.5
const SETTLED_SPEED := 3.0
const WAIT_STEP := 0.3
const L := 105.0
const W := 68.0
const GOAL_W := 7.32
const RING := 9.15
const RING_MARGIN := 0.4
const BOX_D := 16.5
const BOX_W := 40.32
const THROW_STANDOFF := 2.0
const THROW_MARGIN := 0.35
const TEAM_STANDOFF := 3.0
const TEAM_KINDS := ["throw_in", "goal_kick", "corner", "free_kick"]
const HOLD_MAX := 4.5
const LATE_CLOCK := 4200.0
const WASTE_ANNOUNCE := 0.25
const SIGNIFICANT_WAIT := 2.4
const SIGNIFICANT_KINDS := ["throw_in", "goal_kick", "corner", "free_kick"]
const WAITS := {
	"kickoff": 1.6, "throw_in": 1.5, "goal_kick": 2.4,
	"corner": 3.2, "free_kick": 2.8, "penalty": 3.6,
}
const HOLD_KIND := {
	"kickoff": 0.0, "throw_in": 0.35, "goal_kick": 0.7,
	"corner": 1.2, "free_kick": 1.0, "penalty": 0.0,
}


static func wait_for(kind: String) -> float:
	return float(WAITS.get(kind, 2.2))


static func hold_kind(kind: String) -> float:
	return float(HOLD_KIND.get(kind, 1.0))


static func hold_scale(margin: int, wasting: float) -> float:
	if margin < 0:
		return 0.5
	if margin > 0:
		return 1.6 + clampf(wasting, 0.0, 1.0) * 0.9
	return 1.0


static func hold_value(read_value: float, kind: String, clock: float, margin: int,
		wasting: float, limit: float) -> float:
	var want: float = (0.8 + read_value * 2.8) * hold_kind(kind)
	if clock > LATE_CLOCK:
		want *= hold_scale(margin, wasting)
	return clampf(minf(want, limit - clock - 1.5), 0.0, HOLD_MAX)


static func ring_radius(kind: String) -> float:
	if kind == "throw_in":
		return THROW_STANDOFF
	if kind == "corner" or kind == "free_kick":
		return RING
	return 0.0


static func ring_margin(kind: String) -> float:
	return THROW_MARGIN if kind == "throw_in" else RING_MARGIN


static func team_standoff_radius(kind: String) -> float:
	return TEAM_STANDOFF if TEAM_KINDS.has(kind) else 0.0


static func team_ring_aim(spot: Vector2, current: Vector2, radius: float) -> Vector2:
	if radius <= 0.0:
		return current
	var off: Vector2 = current - spot
	var gap: float = off.length()
	if gap >= radius + RING_MARGIN - 0.001:
		return current
	if gap < 0.1:
		off = Vector2(0.0, -1.0 if spot.y < W * 0.5 else 1.0)
	return spot + off.normalized() * (radius + RING_MARGIN)


static func team_ring_target(spot: Vector2, current: Vector2, target: Vector2,
		radius: float) -> Vector2:
	if radius <= 0.0:
		return target
	var floor_r: float = maxf(current.distance_to(spot), radius + RING_MARGIN)
	var aim: Vector2 = target - spot
	if aim.length() >= floor_r:
		return target
	if aim.length() < 0.1:
		aim = current - spot
		if aim.length() < 0.1:
			aim = Vector2(0.0, -1.0 if spot.y < W * 0.5 else 1.0)
	return spot + aim.normalized() * floor_r


static func strip_inward_ring(spot: Vector2, pos: Vector2, vel: Vector2,
		radius: float, margin: float) -> Vector2:
	if radius <= 0.0:
		return vel
	var off: Vector2 = pos - spot
	var gap: float = off.length()
	if gap > radius + margin + 0.001 or gap < 0.001:
		return vel
	var dir: Vector2 = off / gap
	var radial: float = vel.dot(dir)
	if radial >= 0.0:
		return vel
	return vel - dir * radial


static func strip_inward_box(own_x: float, pos: Vector2, vel: Vector2) -> Vector2:
	if absf(pos.y - W * 0.5) > BOX_W * 0.5:
		return vel
	var depth: float = pos.x - own_x if own_x <= 0.0 else own_x - pos.x
	if depth > BOX_D + RING_MARGIN:
		return vel
	var inward: float = -vel.x if own_x <= 0.0 else vel.x
	if inward <= 0.0:
		return vel
	return Vector2(0.0, vel.y)


static func past_goal_line(x: float, own_x: float) -> bool:
	return x < own_x if own_x <= 0.0 else x > own_x


static func goal_line_stand(own_x: float, y: float) -> Vector2:
	return Vector2(own_x, clampf(y, W * 0.5 - GOAL_W * 0.5, W * 0.5 + GOAL_W * 0.5))


static func ring_aim(spot: Vector2, current: Vector2, kind: String, own_x: float) -> Vector2:
	var radius := ring_radius(kind)
	if radius <= 0.0:
		return current
	var off: Vector2 = current - spot
	var gap: float = off.length()
	if gap >= radius - 0.001:
		return current
	if gap < 0.1:
		off = Vector2(0.0, -1.0 if spot.y < W * 0.5 else 1.0)
	var aim: Vector2 = spot + off.normalized() * (radius + ring_margin(kind))
	if kind == "free_kick" and past_goal_line(aim.x, own_x):
		return goal_line_stand(own_x, aim.y)
	return aim


static func ring_target(spot: Vector2, current: Vector2, target: Vector2, kind: String,
		own_x: float) -> Vector2:
	var radius := ring_radius(kind)
	if radius <= 0.0:
		return target
	var floor_r: float = maxf(current.distance_to(spot), radius + ring_margin(kind))
	var aim: Vector2 = target - spot
	if aim.length() >= floor_r:
		return target
	if aim.length() < 0.1:
		aim = current - spot
		if aim.length() < 0.1:
			aim = Vector2(0.0, -1.0 if spot.y < W * 0.5 else 1.0)
	var point: Vector2 = spot + aim.normalized() * floor_r
	if kind == "free_kick" and past_goal_line(point.x, own_x):
		return goal_line_stand(own_x, point.y)
	return point


static func box_front_x(own_x: float) -> float:
	return own_x + BOX_D if own_x <= 0.0 else own_x - BOX_D


static func box_stand(point: Vector2, own_x: float) -> Vector2:
	return Vector2(box_front_x(own_x), point.y)


static func box_inside(point: Vector2, own_x: float) -> bool:
	if absf(point.y - W * 0.5) > BOX_W * 0.5:
		return false
	var depth: float = point.x - own_x if own_x <= 0.0 else own_x - point.x
	return depth < BOX_D - 0.001


static func corner_target(routine: String, corner: Vector2) -> Vector2:
	var toward := -1.0 if corner.y <= W * 0.5 else 1.0
	var post_y: float = W * 0.5 + toward * 5.5
	if routine != "near_post":
		post_y = W * 0.5 - toward * 5.5
	var x: float = 5.5 if corner.x <= L * 0.5 else L - 5.5
	return Vector2(x, post_y)


static func _board(value: Variant, clock: float, end: float) -> float:
	var amount := float(value)
	if amount >= 0.0:
		return amount
	return 99999.0 if clock < end else 0.0


static func picture(eng, team: int, taker, pos: Vector2) -> Vector2:
	var set_count := 0
	var outfield := 0
	var err_sum := 0.0
	for q in eng.players:
		if q.team != team or q.sent_off or q.is_gk:
			continue
		if taker != null and q.id == taker.id:
			continue
		if q.pos.distance_to(pos) > 42.0:
			continue
		var err: float = q.pos.distance_to(q.target)
		err_sum += err
		outfield += 1
		if err <= READY_RADIUS and q.vel.length() <= SETTLED_SPEED:
			set_count += 1
	if outfield == 0:
		return Vector2(1.0, 0.0)
	return Vector2(float(set_count) / float(outfield), err_sum / float(outfield))


static func read(eng, taker) -> float:
	if taker == null:
		return 0.5
	var pas: float = float(taker.attr.get("pas", 60)) / 100.0
	var ovr: float = float(taker.attr.get("ovr", 60)) / 100.0
	return clampf((pas * 0.6 + ovr * 0.4) * eng.home_factor(taker), 0.0, 1.0)


static func ready_needed(eng, taker) -> float:
	return 0.45 + read(eng, taker) * 0.35


static func patience(eng, taker, kind: String, team: int) -> float:
	if taker == null:
		return 0.0
	var margin: int = eng.score[team] - eng.score[1 - team]
	var wasting := float(eng.style_of(team)["time_wasting"])
	return hold_value(read(eng, taker), kind, eng.clock, margin, wasting,
		period_limit(eng.half, eng.added, eng.clock))


static func period_limit(half: int, added: Array, clock: float) -> float:
	match half:
		1:
			return 2700.0 + _board(added[0], clock, 2700.0)
		2:
			return 5400.0 + _board(added[1], clock, 5400.0)
		3:
			return 6300.0 + float(added[2])
	return 7200.0 + float(added[3])


static func deliberate_hold(eng: Variant, restart: Dictionary, taker: Variant) -> bool:
	var kind: String = str(restart.get("type", ""))
	if kind == "kickoff" or kind == "penalty":
		return false
	if taker == null or taker.sent_off:
		return false
	var team := int(restart.get("team", -1))
	if team != 0 and team != 1:
		return false
	if float(eng.clock) <= LATE_CLOCK:
		return false
	var margin: int = int(eng.score[team]) - int(eng.score[1 - team])
	if margin <= 0:
		return false
	return float(eng.style_of(team)["time_wasting"]) > WASTE_ANNOUNCE


static func deliberate_floor(clock: float, margin: int, wasting: float, patience: float,
		limit: float, kind: String) -> float:
	if kind == "kickoff" or kind == "penalty":
		return 0.0
	if clock <= LATE_CLOCK or margin <= 0 or wasting <= WASTE_ANNOUNCE:
		return 0.0
	if patience <= 0.0:
		return 0.0
	return clampf(patience * wasting, 0.0, minf(HOLD_MAX, maxf(0.0, limit - clock - 1.5)))


static func earns_significant_restart(half: int, added: Array, kind: String, wait: float,
		already_credited: bool) -> bool:
	if already_credited:
		return false
	if not SIGNIFICANT_KINDS.has(kind):
		return false
	if half != 1 and half != 2:
		return false
	if float(added[half - 1]) >= 0.0:
		return false
	return wait >= SIGNIFICANT_WAIT - 0.0001


static func should_wait(eng, restart: Dictionary, ready: float, taker) -> bool:
	var kind: String = str(restart.get("type", ""))
	if kind == "kickoff" or kind == "penalty":
		return false
	if taker == null or taker.sent_off:
		return false
	var wait := float(restart.get("wait", 0.0))
	var patience := float(restart.get("patience", 0.0))
	if wait >= patience - 0.0001:
		return false
	if deliberate_hold(eng, restart, taker):
		var team := int(restart["team"])
		var wasting := float(eng.style_of(team)["time_wasting"])
		var margin: int = int(eng.score[team]) - int(eng.score[1 - team])
		var floor := deliberate_floor(float(eng.clock), margin, wasting, patience,
			period_limit(int(eng.half), eng.added, float(eng.clock)), kind)
		if wait < floor:
			return true
	if ready >= ready_needed(eng, taker):
		return false


	if float(restart.get("still", 0.0)) >= 1.2:
		return false
	return true


static func note_picture(restart: Dictionary, pic: Vector2) -> void:
	restart["ready"] = pic.x
	var err: float = pic.y
	var shrinking: bool = err < float(restart.get("err", 999.0)) - 0.08
	if pic.x > float(restart.get("best_ready", 0.0)) + 0.01 or shrinking:
		restart["best_ready"] = maxf(float(restart.get("best_ready", 0.0)), pic.x)
		restart["still"] = 0.0
	else:
		restart["still"] = float(restart.get("still", 0.0)) + WAIT_STEP
	restart["err"] = err
