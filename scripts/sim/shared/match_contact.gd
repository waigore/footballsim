class_name MatchContact
extends RefCounted


const NEUTRAL := 0.535


const TACKLE_SPAN := 0.16
const FOUL_SPAN := 1.20

const PLAY_ON_INSET := 0.35


static func tackle_bonus(style: Dictionary) -> float:
	return (bar(style) - NEUTRAL) * TACKLE_SPAN


static func foul_multiplier(style: Dictionary) -> float:
	return 1.0 + (bar(style) - NEUTRAL) * FOUL_SPAN


static func bar(style: Dictionary) -> float:
	return clampf(float(style.get("aggression", NEUTRAL)), 0.0, 1.0)


static func reachable_point(body: Vector2, target: Vector2, stretch: float) -> Vector2:
	var gap: Vector2 = target - body
	var gap_len: float = gap.length()
	if gap_len <= stretch or gap_len < 0.0001:
		return target
	return body + gap / gap_len * stretch


static func deflect(incoming: Vector2, normal: Vector2, inward: Vector2,
		speed: float) -> Vector2:
	var axis: Vector2 = normal
	if axis.length() < 0.0001:
		axis = inward
	if axis.length() < 0.0001:
		return incoming.normalized() * speed
	var out: Vector2 = incoming.bounce(axis.normalized())
	if out.length() < 0.0001 or out.dot(inward) < 0.0:
		out = inward
	return out.normalized() * speed
