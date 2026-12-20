class_name MatchOutSheet
extends RefCounted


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
