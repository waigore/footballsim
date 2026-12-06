class_name MatchPressBudget
extends RefCounted


const ANTI_SWARM := 2
const HIGH_PRESS := 0.65
const LOW_PRESS := 0.35
const DEEP_ZONE := 35.0
const CHAIN_TRIGGER := 2
const FLANK_BAND := 24.0


static func triggered(engine: Variant, t: int) -> bool:
	var owner = engine.ball_owner()
	if owner == null or owner.team == t:
		return false
	if absf(engine.ball.pos.y - engine.W * 0.5) > FLANK_BAND:
		return true
	if engine.brain != null and engine.brain.on_ball != null:
		var chain: Array = engine.brain.on_ball.passes.pass_chain[owner.team]
		if chain.size() >= CHAIN_TRIGGER:
			return true
	return false


static func of(style: Dictionary, ball_depth: float, is_triggered: bool) -> int:
	var press := float(style.get("press", 0.5))
	var trig := str(style.get("press_trigger", "standard"))
	if press < LOW_PRESS and trig != "high":
		return 1
	if press > HIGH_PRESS or trig == "high":
		return ANTI_SWARM if ball_depth >= DEEP_ZONE else 1
	return ANTI_SWARM if is_triggered else 1
