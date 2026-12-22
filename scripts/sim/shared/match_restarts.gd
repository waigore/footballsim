class_name MatchRestarts
extends RefCounted


const READY_RADIUS := 8.5
const SETTLED_SPEED := 3.0
const WAIT_STEP := 0.3


static func picture(eng: Variant, team: int, taker: Variant, pos: Vector2) -> Vector2:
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


static func read(eng: Variant, taker: Variant) -> float:
	if taker == null:
		return 0.5
	var pas: float = float(taker.attr.get("pas", 60)) / 100.0
	var ovr: float = float(taker.attr.get("ovr", 60)) / 100.0
	return clampf((pas * 0.6 + ovr * 0.4) * eng.home_factor(taker), 0.0, 1.0)


static func ready_needed(eng: Variant, taker: Variant) -> float:
	return 0.45 + read(eng, taker) * 0.35


static func patience(eng: Variant, taker: Variant, kind: String, team: int) -> float:
	if taker == null:
		return 0.0
	var margin: int = eng.score[team] - eng.score[1 - team]
	var wasting := float(eng.style_of(team)["time_wasting"])
	return MatchRestartPace.hold_value(read(eng, taker), kind, eng.clock, margin, wasting,
		MatchRestartPace.period_limit(eng.half, eng.added, eng.clock))


static func should_wait(eng: Variant, restart: Dictionary, ready: float, taker: Variant) -> bool:
	var kind: String = str(restart.get("type", ""))
	if kind == "kickoff" or kind == "penalty":
		return false
	if taker == null or taker.sent_off:
		return false
	var wait := float(restart.get("wait", 0.0))
	var patience := float(restart.get("patience", 0.0))
	if wait >= patience - 0.0001:
		return false
	if MatchRestartPace.deliberate_hold(eng, restart, taker):
		var team := int(restart["team"])
		var wasting := float(eng.style_of(team)["time_wasting"])
		var margin: int = int(eng.score[team]) - int(eng.score[1 - team])
		var floor := MatchRestartPace.deliberate_floor(float(eng.clock), margin, wasting,
			patience, MatchRestartPace.period_limit(int(eng.half), eng.added, float(eng.clock)),
			kind)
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
