class_name MatchGoalLineSheet
extends RefCounted


static func verdict(cross: Vector2, goal_y: float, goal_w: float, goal_h: float,
		shot_branch: String, planned_goal: bool) -> String:
	var in_mouth: bool = absf(cross.x - goal_y) <= goal_w * 0.5 and cross.y <= goal_h
	if in_mouth and shot_branch != "miss" and shot_branch != "frame":
		return "goal_mouth"
	if planned_goal or shot_branch == "miss":
		return "out"
	var frame: String = MatchStats.frame_hit(goal_y, goal_w, goal_h, cross.x, cross.y)
	if frame == "":
		return "out"
	return frame


static func woodwork_credit(side_stats: Dictionary, shooting: int,
		last_touch_team: int) -> Dictionary:
	if last_touch_team != shooting:
		return {"credited": false, "event": ""}
	side_stats["woodwork"] = int(side_stats.get("woodwork", 0)) + 1
	return {"credited": true, "event": "woodwork"}


static func woodwork_rebound(frame: String, exit_ball_y: float, velocity: Vector2,
		z: float, vz: float, goal_line: float, pitch_l: float, pitch_w: float,
		goal_h: float, back_x: float, across_roll: float) -> Dictionary:
	var into_play: float = -signf(goal_line - pitch_l * 0.5)
	var pos := Vector2(back_x, clampf(exit_ball_y, 1.0, pitch_w - 1.0))
	if frame == "bar":
		return {
			"pos": pos, "z": maxf(z, goal_h * 0.5),
			"vz": -absf(vz) * 0.45 - 1.2,
			"vel": Vector2(into_play * absf(velocity.x) * 0.45, velocity.y * 0.45),
		}
	var across: float = 1.0 if pos.y >= pitch_w * 0.5 else -1.0
	return {
		"pos": pos, "z": minf(z, 1.2), "vz": 0.5,
		"vel": Vector2(into_play * absf(velocity.x) * 0.55, across * across_roll),
	}


static func shot_cleared_state() -> Dictionary:
	return {
		"shot_team": -1, "shot_saved": false, "shot_save_p": -1.0,
		"shot_branch": "", "planned_goal": false, "loose_t": 0.0,
	}


static func goal_line_restart(defender: int, last_touch_team: int) -> Dictionary:
	if last_touch_team == defender:
		return {"kind": "corner", "team": 1 - defender}
	return {"kind": "goal_kick", "team": defender}
