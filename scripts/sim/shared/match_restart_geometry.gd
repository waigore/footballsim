class_name MatchRestartGeometry
extends RefCounted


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


static func ring_radius(kind: String) -> float:
	if kind == "throw_in":
		return THROW_STANDOFF
	if kind == "corner" or kind == "free_kick":
		return RING
	return 0.0


static func ring_margin(kind: String) -> float:
	return THROW_MARGIN if kind == "throw_in" else RING_MARGIN


static func past_goal_line(x: float, own_x: float) -> bool:
	return x < own_x if own_x <= 0.0 else x > own_x


static func goal_line_stand(own_x: float, y: float) -> Vector2:
	return Vector2(own_x, clampf(y, W * 0.5 - GOAL_W * 0.5, W * 0.5 + GOAL_W * 0.5))


static func _ring_point(spot: Vector2, current: Vector2, radius: float, margin: float,
		escape: float) -> Vector2:
	var off: Vector2 = current - spot
	var gap: float = off.length()
	if gap >= escape - 0.001:
		return current
	if gap < 0.1:
		off = Vector2(0.0, -1.0 if spot.y < W * 0.5 else 1.0)
	return spot + off.normalized() * (radius + margin)


static func _ring_target_point(spot: Vector2, current: Vector2, target: Vector2,
		radius: float, margin: float) -> Vector2:
	var floor_r: float = maxf(current.distance_to(spot), radius + margin)
	var aim: Vector2 = target - spot
	if aim.length() >= floor_r:
		return target
	if aim.length() < 0.1:
		aim = current - spot
		if aim.length() < 0.1:
			aim = Vector2(0.0, -1.0 if spot.y < W * 0.5 else 1.0)
	return spot + aim.normalized() * floor_r


static func ring_aim(spot: Vector2, current: Vector2, kind: String, own_x: float) -> Vector2:
	var radius := ring_radius(kind)
	if radius <= 0.0:
		return current
	var aim: Vector2 = _ring_point(spot, current, radius, ring_margin(kind), radius)
	if aim == current:
		return current
	if kind == "free_kick" and past_goal_line(aim.x, own_x):
		return goal_line_stand(own_x, aim.y)
	return aim


static func ring_target(spot: Vector2, current: Vector2, target: Vector2, kind: String,
		own_x: float) -> Vector2:
	var radius := ring_radius(kind)
	if radius <= 0.0:
		return target
	var point: Vector2 = _ring_target_point(spot, current, target, radius, ring_margin(kind))
	if point == target:
		return target
	if kind == "free_kick" and past_goal_line(point.x, own_x):
		return goal_line_stand(own_x, point.y)
	return point


static func team_standoff_radius(kind: String) -> float:
	return TEAM_STANDOFF if TEAM_KINDS.has(kind) else 0.0


static func team_ring_aim(spot: Vector2, current: Vector2, kind: String) -> Vector2:
	var radius := team_standoff_radius(kind)
	if radius <= 0.0:
		return current
	return _ring_point(spot, current, radius, RING_MARGIN, radius + RING_MARGIN)


static func team_ring_target(spot: Vector2, current: Vector2, target: Vector2,
		kind: String) -> Vector2:
	var radius := team_standoff_radius(kind)
	if radius <= 0.0:
		return target
	return _ring_target_point(spot, current, target, radius, RING_MARGIN)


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
