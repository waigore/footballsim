class_name MatchManagerSubs
extends RefCounted


const EARLIEST := 2700.0
const MIN_GAP := 200.0
const NEED_FLOOR := 0.10
const CHASE_NUDGE := 0.22
const BOOKED_NUDGE := 0.06
const CHASE_FROM := 3900.0
const LOSE_NEED := 0.18
const BREAK_NEED := 0.25
const RESERVE_UNTIL := 4800.0
const RESERVE_COUNT := 1
const MAX_BATCH := 3
const FOLLOW_NEED_FLOOR := 0.24
const FOLLOW_BASE := 0.18
const FOLLOW_SLOPE := 0.90
const FOLLOW_LOSE_BONUS := 0.12
const FOLLOW_BREAK_BONUS := 0.10
const FOLLOW_FINAL_BONUS := 0.15
const FOLLOW_STYLE_BASE := 0.70
const FOLLOW_STYLE_SCALE := 0.60
const FOLLOW_STEP_DECAY := 0.55
const ROLL_CAP := 0.85


static func available(m: MatchManager, t: int) -> int:
	var left := int(m.e.teams[t]["subs_left"])
	if m.e.clock >= RESERVE_UNTIL:
		return left
	return maxi(0, left - RESERVE_COUNT)


static func consider(m: MatchManager, t: int, at_half_time: bool, urgency: float,
		break_reason: String = "") -> bool:
	var avail := available(m, t)
	if avail <= 0:
		return false
	if not at_half_time:
		if m.e.clock < EARLIEST:
			return false
		if m.e.clock - float(m.last_sub[t]) < MIN_GAP:
			return false
		if not m.e.sub_window_available(t, false):
			return false
	var ranked := ranked_candidates(m, t)
	var unused_outfield: int = m.e._unused_outfield(t).size()
	var max_batch: int = mini(MAX_BATCH, mini(avail, mini(unused_outfield, ranked.size())))
	if max_batch <= 0:
		return false
	var plan := _plan_batch(m, t, at_half_time, urgency, ranked, max_batch)
	if plan.is_empty():
		return false
	var reason := break_reason if break_reason != "" else ("half_time" if at_half_time else "tired")
	var changed := _execute_batch(m, t, plan, at_half_time, reason)
	if changed == 0:
		return false
	m.last_sub[t] = m.e.clock
	var planned: Array = plan["changes"]
	SubstitutionsConstraints.audit("batch",
		SubstitutionsConstraints.state_of(m.e.teams[t], m.e.bench_rules, {
			"ordinary_batch_changes": planned.size(),
			"follow_on_below_floor": false,
			"ordinary_reserve_spent": int(m.e.teams[t]["subs_left"]) <= 0 \
				and m.e.clock < RESERVE_UNTIL,
			"final_window_batch_refused": bool(plan["on_final_window"]) \
				and planned.size() > 1 and changed < planned.size(),
		}))
	return true


static func _plan_batch(m: MatchManager, t: int, at_half_time: bool, urgency: float,
		ranked: Array, max_batch: int) -> Dictionary:
	var off_0: MatchPlayer = ranked[0]
	var need_0: float = 1.0 - float(off_0.stamina)
	if m._margin(t) < 0:
		need_0 += LOSE_NEED
	if at_half_time:
		need_0 += BREAK_NEED
	var p_1: float = clampf((0.02 + need_0 * 0.12) \
		* (0.60 + float(m.profiles[t].sub_style) * 0.80) + urgency, 0.0, ROLL_CAP)
	if m.e.rng.randf() >= p_1:
		return {}
	var on_final := false
	if not at_half_time:
		var spent_if_new: int = 0 \
			if int(m.e.teams[t]["window_token"]) == m.e.stoppage_seq else 1
		on_final = int(m.e.teams[t]["windows_used"]) + spent_if_new \
			>= int(m.e.teams[t]["window_limit"])
	var planned: Array = [off_0]
	var follow_over := false
	for k in range(1, max_batch):
		var off_k: MatchPlayer = ranked[k]
		var need_k: float = need_of(m, t, off_k)
		if need_k < FOLLOW_NEED_FLOOR:
			break
		var p_follow := _follow_probability(m, t, need_k, k, at_half_time, on_final)
		if p_follow > ROLL_CAP:
			follow_over = true
		if m.e.rng.randf() >= p_follow:
			break
		planned.append(off_k)
	return {
		"changes": planned,
		"on_final_window": on_final,
		"tired_roll_over_cap": p_1 > ROLL_CAP,
		"follow_roll_over_cap": follow_over,
	}


static func _follow_probability(m: MatchManager, t: int, need_k: float, k: int,
		at_half_time: bool, on_final_window: bool) -> float:
	var base: float = FOLLOW_BASE + (need_k - FOLLOW_NEED_FLOOR) * FOLLOW_SLOPE
	var bonus := 0.0
	if m._margin(t) < 0:
		bonus += FOLLOW_LOSE_BONUS
	if at_half_time:
		bonus += FOLLOW_BREAK_BONUS
	if on_final_window:
		bonus += FOLLOW_FINAL_BONUS
	var style_scale: float = FOLLOW_STYLE_BASE \
		+ float(m.profiles[t].sub_style) * FOLLOW_STYLE_SCALE
	var step_decay: float = 1.0 if k == 1 else FOLLOW_STEP_DECAY
	return clampf((base + bonus) * style_scale * step_decay, 0.0, ROLL_CAP)


static func _execute_batch(m: MatchManager, t: int, plan: Dictionary,
		at_half_time: bool, reason: String) -> int:
	var planned: Array = plan["changes"]
	var changed := 0
	for i in range(planned.size()):
		var meta := {
			"batch_size": planned.size(),
			"batch_index": i,
			"stoppage_seq": m.e.stoppage_seq,
			"tired_roll_over_cap": bool(plan.get("tired_roll_over_cap", false)),
			"follow_roll_over_cap": bool(plan.get("follow_roll_over_cap", false)),
		}
		if not do_sub(m, t, planned[i], at_half_time, reason, meta, false):
			break
		changed += 1
	return changed


static func need_of(m: MatchManager, t: int, p: MatchPlayer) -> float:
	var chasing: bool = m._margin(t) < 0 and m.e.clock > CHASE_FROM
	var score: float = 1.0 - float(p.stamina)
	if chasing and AttrRoles.is_defender(p.role):
		score += CHASE_NUDGE
	if p.yellow >= 1:
		score += BOOKED_NUDGE
	return score


static func ranked_candidates(m: MatchManager, t: int) -> Array:
	var ranked: Array = []
	for i in range(m.e.players.size()):
		var p = m.e.players[i]
		if p.team != t or p.is_gk or p.sent_off or p.celebrate > 0.0:
			continue
		if p.id >= 200:
			continue
		var score: float = need_of(m, t, p)
		if score < NEED_FLOOR:
			continue
		ranked.append({"player": p, "index": i, "need": score})
	ranked.sort_custom(func(a, b):
		if float(a["need"]) != float(b["need"]):
			return float(a["need"]) > float(b["need"])
		return int(a["index"]) < int(b["index"]))
	var out: Array = []
	for row in ranked:
		out.append(row["player"])
	return out


static func candidate(m: MatchManager, t: int):
	var ranked := ranked_candidates(m, t)
	return ranked[0] if not ranked.is_empty() else null


static func verify_off(m: MatchManager, t: int, off: MatchPlayer) -> Dictionary:
	var best_score := need_of(m, t, off)
	for p in m.e.players:
		if p.team != t or p.is_gk or p.sent_off or p.celebrate > 0.0:
			continue
		if p.id >= 200:
			continue
		if need_of(m, t, p) > best_score + 0.0001:
			return {"ok": false, "below_floor": best_score < NEED_FLOOR}
	return {"ok": true, "below_floor": best_score < NEED_FLOOR}


static func do_sub(m: MatchManager, t: int, off: Variant, at_half_time: bool,
		reason: String, meta: Dictionary = {}, mark_last: bool = true) -> bool:
	var full := {"reason": reason, "manager": m.manager_name(t)}
	for k in meta.keys():
		full[k] = meta[k]
	var too_early: bool = (not at_half_time) and m.e.clock < EARLIEST
	var gap_short: bool = (not at_half_time) and m.e.clock - float(m.last_sub[t]) < MIN_GAP
	var verdict := verify_off(m, t, off as MatchPlayer)
	var ok: bool = m.e._bring_on(t, off, false, at_half_time, full)
	if ok:
		if mark_last:
			m.last_sub[t] = m.e.clock
		m._record(t, "sub", "%s off (%s)" % [off.name, reason.replace("_", " ")], reason)
		if reason == "tired" or reason == "half_time" or reason == "extra_time":
			SubstitutionsConstraints.audit("tired_legs",
				SubstitutionsConstraints.state_of(m.e.teams[t], m.e.bench_rules, {
					"tired_fired": true,
					"tired_off_ok": bool(verdict.get("ok", false)),
					"tired_below_floor": bool(verdict.get("below_floor", false)),
					"tired_too_early": too_early,
					"tired_gap_short": gap_short,
					"tired_roll_over_cap": bool(meta.get("tired_roll_over_cap", false)),
					"follow_roll_over_cap": bool(meta.get("follow_roll_over_cap", false)),
				}))
	return ok



static func replace_injured(m: MatchManager, p: Variant) -> bool:
	if m == null or m.e == null or p == null or p.sent_off:
		return false
	m.e._injure(p)
	return bool(p.sent_off)
