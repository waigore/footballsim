class_name MatchOutSheet
extends RefCounted


const FADE_OUT := 0.25
const HIDDEN_END := 0.75
const PLACE_TOTAL := 1.00
const OUT_KINDS := ["goal_kick", "corner", "throw_in"]


static func is_out_kind(kind: String) -> bool:
	return OUT_KINDS.has(kind)


static func place_state(restart: Dictionary) -> Dictionary:
	var spot: Vector2 = restart.get("pos", Vector2.ZERO)
	var kind := str(restart.get("type", ""))
	var out: Dictionary = restart.get("out", {})
	if not OUT_KINDS.has(kind) or out.is_empty():
		return {"pos": spot, "z": 0.0, "alpha": 1.0, "placed": true}
	var end_pos: Vector2 = out.get("end_pos", spot)
	var end_z := float(out.get("end_z", 0.0))
	var elapsed := maxf(0.0, float(restart.get("place_elapsed", 0.0)))
	if elapsed < FADE_OUT:
		return {
			"pos": end_pos, "z": end_z,
			"alpha": clampf(1.0 - elapsed / FADE_OUT, 0.0, 1.0), "placed": false,
		}
	if elapsed < HIDDEN_END:
		return {"pos": end_pos, "z": end_z, "alpha": 0.0, "placed": false}
	if elapsed < PLACE_TOTAL:
		return {
			"pos": spot, "z": 0.0,
			"alpha": clampf((elapsed - HIDDEN_END) / (PLACE_TOTAL - HIDDEN_END), 0.0, 1.0),
			"placed": false,
		}
	return {"pos": spot, "z": 0.0, "alpha": 1.0, "placed": true}


static func camera_pos(restart: Dictionary) -> Vector2:
	var spot: Vector2 = restart.get("pos", Vector2.ZERO)
	var kind := str(restart.get("type", ""))
	var out: Dictionary = restart.get("out", {})
	if not OUT_KINDS.has(kind) or out.is_empty():
		return spot
	var elapsed := maxf(0.0, float(restart.get("place_elapsed", 0.0)))
	if elapsed < FADE_OUT:
		return out.get("end_pos", spot)
	return spot


static func coast_step(ball_pos: Vector2, ball_vel: Vector2, out_state: Dictionary,
		pitch_l: float, pitch_w: float, runoff: float, stop_speed: float) -> Dictionary:
	var axis := str(out_state.get("axis", ""))
	var side := float(out_state.get("side", 0.0))
	var pos := ball_pos
	var vel := ball_vel
	if axis == "x":
		if side <= 0.0:
			pos.x = clampf(pos.x, -runoff, 0.0)
			if vel.x > 0.0:
				vel.x = 0.0
		else:
			pos.x = clampf(pos.x, pitch_l, pitch_l + runoff)
			if vel.x < 0.0:
				vel.x = 0.0
	else:
		if side <= 0.0:
			pos.y = clampf(pos.y, -runoff, 0.0)
			if vel.y > 0.0:
				vel.y = 0.0
		else:
			pos.y = clampf(pos.y, pitch_w, pitch_w + runoff)
			if vel.y < 0.0:
				vel.y = 0.0
	var at: float = pos.x if axis == "x" else pos.y
	var distance: float = maxf(0.0, side - at) if side <= 0.0 else maxf(0.0, at - side)
	var speed: float = vel.length()
	return {
		"pos": pos, "vel": vel, "distance": distance, "speed": speed,
		"finish": distance >= runoff - 0.001 or speed <= stop_speed,
	}
