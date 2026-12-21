class_name MatchTrace
extends RefCounted


const FRAME_EVERY := 6
const SKIP_EVENTS := ["shot", "save", "cross", "woodwork"]
const RESTART_EVENTS := ["throw_in", "corner", "free_kick", "goal_kick", "penalty"]
const RENAMED := {"kind": "variant", "clock": "event_clock", "phase": "event_phase",
	"half": "event_half", "sim_tick": "event_tick", "seq": "event_seq"}
const EVENT_KEYS := {"id": "event_id", "player": "player_name", "player_id": "player"}


static func r2(v: float) -> float:
	return snappedf(v, 0.01)


static func v2(v: Vector2) -> Array:
	return [r2(v.x), r2(v.y)]


static func pid(p: Variant) -> int:
	return -1 if p == null else int(p.id)


static func entry(e: Object, kind: String, fields: Dictionary) -> Dictionary:
	var out := {
		"seq": int(e.trace_seq), "sim_tick": int(e.sim_tick), "clock": r2(float(e.clock)),
		"display_clock": e.display_clock(), "half": int(e.half), "phase": str(e.phase),
		"kind": kind,
	}
	for key in fields.keys():
		out[RENAMED.get(key, key) if out.has(key) else key] = clean(fields[key])
	return out


static func clean(value: Variant) -> Variant:
	if value is Vector2:
		return v2(value)
	if value is float:
		return r2(value)
	if value is Array:
		var out: Array = []
		for item in value:
			out.append(clean(item))
		return out
	if value is Dictionary:
		var copy := {}
		for key in (value as Dictionary).keys():
			copy[key] = clean(value[key])
		return copy
	return value


static func from_event(e: Dictionary) -> Dictionary:
	var fields := {}
	if RESTART_EVENTS.has(str(e.get("type", ""))):
		fields["variant"] = str(e["type"])
	for key in e.keys():
		if key == "type" or key == "clock":
			continue
		fields[EVENT_KEYS.get(key, key)] = e[key]
	return fields


static func traced_event(kind: String) -> bool:
	return not SKIP_EVENTS.has(kind)


static func event_kind(kind: String) -> String:
	return "restart_set" if RESTART_EVENTS.has(kind) else kind


static func pass_fields(p: Variant, kind: String, lofted: bool, aim: Vector2,
		receiver: Variant, dist: float, pressure: float, sigma: float, ball: Variant) -> Dictionary:
	return {"variant": "through" if kind == "through" else kind, "player": pid(p),
		"team": int(p.team), "lofted": lofted, "from": p.pos, "aim": aim,
		"receiver": pid(receiver), "dist": dist, "vel": ball.vel, "vz": float(ball.vz),
		"pressure": pressure, "sigma": sigma}


static func shot_fields(p: Variant, kind: String, xg: float, ball: Variant) -> Dictionary:
	return {"variant": kind, "player": pid(p), "team": int(p.team), "pos": p.pos, "xg": xg,
		"branch": str(ball.shot_branch), "planned_goal": bool(ball.planned_goal),
		"save_p": float(ball.shot_save_p), "vel": ball.vel, "vz": float(ball.vz)}


static func save_fields(gk: Variant, variant: String, ball: Variant) -> Dictionary:
	return {"variant": variant, "player": pid(gk), "team": int(gk.team), "pos": gk.pos,
		"vel": ball.vel}


static func claim_fields(p: Variant, ledger: Dictionary, speed: float) -> Dictionary:
	return {"player": pid(p), "team": int(p.team), "pos": p.pos,
		"completed_pass": bool(ledger.get("completed_pass", false)),
		"intercepted": bool(ledger.get("intercepted", false)),
		"passer": int(ledger.get("passer_id", -1)), "speed": speed}


static func tackle_fields(d: Variant, carrier: Variant, outcome: String, chance: float,
		roll: float) -> Dictionary:
	return {"variant": outcome, "player": pid(d), "team": int(d.team), "carrier": pid(carrier),
		"pos": d.pos, "chance": chance, "roll": roll}


static func restart_fields(kind: String, team: int, pos: Vector2, taker: Variant) -> Dictionary:
	return {"variant": kind, "team": team, "pos": pos, "taker": pid(taker)}


static func meta(e: Object) -> Dictionary:
	var dirs: Array = []
	for t in range(2):
		dirs.append(int(e.teams[t].get("dir", 1)))
	return {
		"pitch": {"length": float(e.L), "width": float(e.W), "goal_w": float(e.GOAL_W),
			"goal_h": float(e.GOAL_H)},
		"attacking_dir": dirs, "seed": int(e.seed_value),
		"home_id": str(e.teams[0].get("id", "")), "away_id": str(e.teams[1].get("id", "")),
		"weather": str(e.condition_weather), "venue": e.venue(),
		"frame_every_ticks": FRAME_EVERY, "tick_seconds": float(e.DT),
	}


static func roster(e: Object) -> Dictionary:
	var out := {}
	for p in e.players:
		var team: Dictionary = e.teams[int(p.team)]
		out[str(p.id)] = {
			"key": str(p.key), "name": str(p.name), "team": int(p.team),
			"team_short": str(team.get("data", {}).get("short", team.get("id", ""))),
			"number": int(p.number), "shirt": int(p.shirt),
			"role": str(p.role), "is_gk": bool(p.is_gk),
			"attrs": (p.attr as Dictionary).duplicate(),
		}
	return out


static func player_state(p: Variant) -> Dictionary:
	return {
		"id": int(p.id), "team": int(p.team), "pos": v2(p.pos), "vel": v2(p.vel),
		"target": v2(p.target), "state": str(p.state), "has_ball": bool(p.has_ball),
		"stamina": r2(float(p.stamina)), "cooldown": r2(float(p.cooldown)),
		"offside_flag": bool(p.offside_flag), "run_kind": str(p.run_kind),
		"run_to": v2(p.run_to), "mark_id": int(p.mark_id), "yellow": int(p.yellow),
		"red": bool(p.red), "sent_off": bool(p.sent_off),
	}
