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


static func same_stoppage(m: MatchManager, t: int) -> bool:
	if m.e.phase == "half_time" or m.e.phase == "et_break":
		return true
	return int(m.e.teams[t]["window_token"]) == int(m.e.stoppage_seq)


static func reserve_holds(m: MatchManager, t: int) -> bool:
	if m.e.clock >= RESERVE_UNTIL:
		return false
	return int(m.e.teams[t]["subs_left"]) <= 1


static func consider(m: MatchManager, t: int, at_half_time: bool, urgency: float,
		break_reason: String = "") -> bool:
	if int(m.e.teams[t]["subs_left"]) <= 0:
		return false
	if not at_half_time and m.e.clock < EARLIEST:
		return false
	if not at_half_time and not same_stoppage(m, t) \
			and m.e.clock - float(m.last_sub[t]) < MIN_GAP:
		return false
	if not at_half_time and not m.e.sub_window_available(t, false):
		return false
	var made := false
	while int(m.e.teams[t]["subs_left"]) > 0:
		if reserve_holds(m, t):
			break
		var off = candidate(m, t)
		if off == null:
			break
		var need: float = 1.0 - float(off.stamina)
		if m._margin(t) < 0:
			need += LOSE_NEED
		if at_half_time:
			need += BREAK_NEED
		var p: float = clampf((0.02 + need * 0.12) \
			* (0.60 + float(m.profiles[t].sub_style) * 0.80) + urgency, 0.0, 0.85)
		if m.e.rng.randf() >= p:
			break
		var reason := break_reason if break_reason != "" else ("half_time" if at_half_time else "tired")
		if not do_sub(m, t, off, at_half_time, reason):
			break
		made = true
	return made


static func need_of(m: MatchManager, t: int, p: MatchPlayer) -> float:
	var chasing: bool = m._margin(t) < 0 and m.e.clock > CHASE_FROM
	var score: float = 1.0 - float(p.stamina)
	if chasing and AttrRoles.is_defender(p.role):
		score += CHASE_NUDGE
	if p.yellow >= 1:
		score += BOOKED_NUDGE
	return score


static func candidate(m: MatchManager, t: int):
	var best = null
	var best_score := 0.0
	for p in m.e.players:
		if p.team != t or p.is_gk or p.sent_off or p.celebrate > 0.0:
			continue
		if p.id >= 200:
			continue
		var score: float = need_of(m, t, p)
		if score > best_score:
			best_score = score
			best = p
	if best_score < NEED_FLOOR:
		return null
	return best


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


static func do_sub(m: MatchManager, t: int, off: Variant, at_half_time: bool, reason: String) -> bool:
	var meta := {"reason": reason, "manager": m.manager_name(t)}
	var too_early: bool = (not at_half_time) and m.e.clock < EARLIEST
	var gap_short: bool = (not at_half_time) and not same_stoppage(m, t) \
		and m.e.clock - float(m.last_sub[t]) < MIN_GAP
	var verdict := verify_off(m, t, off as MatchPlayer)
	var ok: bool = m.e._bring_on(t, off, false, at_half_time, meta)
	if ok:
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
				}))
	return ok



static func replace_injured(m: MatchManager, p: Variant) -> bool:
	if m == null or m.e == null or p == null or p.sent_off:
		return false
	m.e._injure(p)
	return bool(p.sent_off)
