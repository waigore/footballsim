class_name MatchManagerTactics
extends RefCounted


const PROTECT_TRIGGERS := ["goal_for", "fatigue", "half_time", "et_break"]
const PROACTIVE_TRIGGERS := ["goal_against", "red_for", "chasing", "opponent_change"]
const ATTACK_SHAPES := ["4-3-3", "4-4-2"]
const COMPACT_SHAPES := ["5-3-2", "4-1-4-1"]


static func consider(m: MatchManager, t: int, trigger: String, weight: float) -> bool:
	if m.e == null or t < 0 or t > 1:
		return false
	if m.changes[t] >= MatchManager.TACTICS_CAP:
		return false
	if m.e.clock < MatchManager.EARLIEST and trigger != "red_against":
		return false
	if not MatchCadence.may_change(m.profiles[t], m.e.clock - float(m.last_change[t])):
		return false
	if m.e.rng.randf() >= act_probability(m, t, weight):
		return false
	var change: Dictionary = choose(m, t, trigger)
	if change.is_empty():
		return false
	return apply(m, t, change, trigger)


static func act_probability(m: MatchManager, t: int, weight: float) -> float:
	var prof: Dictionary = m.profiles[t]
	var sit: float = 1.0 - 0.22 * float(m.changes[t])
	if m.e.clock > 4200.0 and m._margin(t) < 0:
		sit *= 1.20
	var p: float = weight * (0.55 + float(prof.reactive) * 0.9) * (1.15 - float(prof.stubborn) * 0.35) * sit * MatchManager.ACT_SCALE
	return clampf(p, 0.0, 0.80)


static func choose(m: MatchManager, t: int, trigger: String) -> Dictionary:
	var prof: Dictionary = m.profiles[t]
	var levers: Array = prof.get("levers", [])
	var risk: float = float(prof.risk)
	var late: bool = m.e.clock > 3900.0
	var margin: int = m._margin(t)
	var change: Dictionary = _base(m, t, trigger, margin, late, risk)
	if change.is_empty():
		return {}
	_add_defending(m, t, trigger, margin, late, risk, levers, change)
	_add_levers(m, t, trigger, margin, late, risk, levers, change)
	return change


static func _base(m: MatchManager, t: int, trigger: String, margin: int,
		late: bool, risk: float) -> Dictionary:
	match trigger:
		"goal_against":
			if margin > 1:
				return {}
			if margin > 0:
				return {"press_delta": 0.02}
			var change := {"mentality_shift": 1, "press_delta": 0.04}
			if late or risk > 0.55:
				change["line_delta"] = 0.04
			if risk > 0.62 and late:
				change["formation"] = "4-4-2"
			return change
		"goal_for":
			if margin < 0:
				return {}
			if late and margin > 0:
				return {"mentality_shift": -1, "line_delta": -0.05, "time_wasting": 0.55}
			return {"mentality_shift": -1}
		"red_against":
			return {"mentality_shift": -2, "formation": "5-3-2", "line_delta": -0.06}
		"red_for":
			return {"mentality_shift": 1, "press_delta": 0.04}
		"chasing":
			var chase := {"mentality_shift": 1, "press_delta": 0.04, "line_delta": 0.05}
			if risk > 0.55:
				chase["formation"] = "4-3-3"
			return chase
		"fatigue":
			if margin < 0:
				return {}
			return {"press_delta": -0.05, "tempo_delta": -0.03}
		"opponent_change":
			if risk > 0.45:
				return {"press_delta": 0.04, "line_delta": 0.03}
			return {"press_delta": -0.03, "line_delta": -0.03}
		"half_time", "et_break":
			if margin > 0:
				return {"mentality_shift": -1, "press_delta": -0.03}
			return {"mentality_shift": 1, "press_delta": 0.03}
		_:
			return {}


static func _add_defending(m: MatchManager, t: int, trigger: String, margin: int,
		late: bool, risk: float, levers: Array, change: Dictionary) -> void:
	var press := ""
	var marking := ""
	match trigger:
		"goal_against":
			if margin > 0:
				return
			press = "high" if late or risk > 0.55 else ""
			marking = "man" if risk > 0.55 else ""
		"goal_for":
			press = "standard"
			marking = "man" if late and margin > 0 else ""
		"red_against":
			press = "standard"
			marking = "man"
		"red_for":
			press = "high"
			marking = "man"
		"chasing":
			press = "high"
			marking = "zonal"
		"fatigue":
			press = "standard"
			marking = "zonal"
		"opponent_change":
			marking = "man" if risk > 0.45 else "zonal"
			press = "high" if risk > 0.55 else ""
		"half_time", "et_break":
			press = "standard" if margin > 0 else "high"
			marking = "man" if margin > 0 else "zonal"
	var opp := {}
	if press != "" and (levers.has("press_trigger") or press == "standard") \
			and press != m.tactics[t].active_press_trigger():
		opp["press"] = press
	if marking != "" and (levers.has("marking") or marking == "zonal") \
			and marking != m.tactics[t].active_marking():
		opp["marking"] = marking
	if not opp.is_empty():
		change["opposition"] = opp


static func _add_levers(m: MatchManager, t: int, trigger: String, margin: int,
		late: bool, risk: float, levers: Array, change: Dictionary) -> void:
	if levers.has("set_piece") and trigger in ["goal_against", "chasing"] and margin <= 0:
		change["corner"] = "near_post"
	if levers.has("width") and trigger == "chasing":
		change["width_delta"] = 0.05
	if levers.has("time_wasting") and late and margin > 0 and trigger in PROTECT_TRIGGERS:
		change["time_wasting"] = 0.6
	if levers.has("tempo") and trigger in ["fatigue", "goal_for"] and margin >= 0:
		change["tempo_delta"] = -0.05
	if levers.has("mentality") and change.has("mentality_shift"):
		var urgent := trigger == "chasing" or (trigger == "goal_against" and late and margin <= 0)
		if urgent and int(change["mentality_shift"]) > 0:
			change["mentality_shift"] = 2
	if levers.has("press"):
		if trigger == "fatigue":
			change["press_delta"] = float(change.get("press_delta", 0.0)) - 0.03
		elif trigger in PROACTIVE_TRIGGERS and (trigger != "opponent_change" or risk > 0.45):
			change["press_delta"] = float(change.get("press_delta", 0.0)) + 0.03
	if levers.has("line"):
		if trigger in ["chasing", "goal_against", "red_for"] and margin <= 0:
			change["line_delta"] = float(change.get("line_delta", 0.0)) + 0.04
		elif trigger in ["goal_for", "fatigue", "red_against"] or (trigger in ["half_time", "et_break"] and margin > 0):
			change["line_delta"] = float(change.get("line_delta", 0.0)) - 0.04
	if levers.has("formation"):
		_shape_gamble(change, trigger, margin, late, risk)


static func _shape_gamble(change: Dictionary, trigger: String, margin: int,
		late: bool, risk: float) -> void:
	if change.has("formation"):
		return
	var attack := trigger == "chasing" or (trigger == "goal_against" and late and margin <= 0) \
			or (trigger in ["half_time", "et_break"] and margin <= 0)
	var protect := (trigger in ["goal_for", "fatigue"] and late and margin > 0) \
			or (trigger in ["half_time", "et_break"] and margin > 0)
	if attack and risk > 0.40:
		change["formation"] = ATTACK_SHAPES[0 if risk > 0.55 else 1]
	elif protect and risk < 0.55:
		change["formation"] = COMPACT_SHAPES[0 if margin > 1 else 1]


static func apply(m: MatchManager, t: int, change: Dictionary, reason: String) -> bool:
	var labels: Array = m.tactics[t].apply(change)
	if labels.is_empty():
		_audit_noop(false)
		return false
	var prev_last: float = float(m.last_change[t])
	m.changes[t] += 1
	m.last_change[t] = m.e.clock
	if change.has("formation"):
		_reseat(m, t)
	m.e.live_style[t] = m.tactics[t].style()
	_audit_applied(m, t, reason, prev_last)
	_broadcast(m, t, labels, reason)
	react_to(m, t)
	_audit_reaction()
	return true


static func _audit_noop(mutated: bool) -> void:
	if not DugoutConstraints.enabled:
		return
	DugoutConstraints.audit("noop", {
		"mutated": mutated, "changes_delta": 0 if not mutated else 1,
		"emitted": mutated, "reacted": false})


static func _audit_applied(m: MatchManager, t: int, reason: String, prev_last: float) -> void:
	if MarkingConstraints.enabled:
		MarkingConstraints.audit("wiring", {"teams": [{
			"press_trigger": m.tactics[t].active_press_trigger(),
			"marking": m.tactics[t].active_marking(), "changes": m.changes[t]}]})
	if not DugoutConstraints.enabled:
		return
	DugoutConstraints.audit("cap", {
		"changes": m.changes[t], "clock": m.e.clock, "trigger": reason,
		"gap": MatchCadence.tactics_gap(m.profiles[t]),
		"since_prev": m.e.clock - prev_last,
	})
	_audit_noop(true)


static func _audit_reaction() -> void:
	if DugoutConstraints.enabled:
		DugoutConstraints.audit("reaction", {"cascade": false})


static func _broadcast(m: MatchManager, t: int, labels: Array, reason: String) -> void:
	var short: String = str(m.e.teams[t]["data"]["short"])
	var text: String = m.e._narrate("tactics", {
		"manager": m.manager_name(t), "team_short": short, "changes": labels, "reason": reason})
	m.e._emit("tactics", text, t, null, {
		"manager": m.manager_name(t), "changes": labels, "formation": m.tactics[t].formation,
		"mentality": m.tactics[t].mentality, "reason": reason, "count": m.changes[t],
		"press_trigger": m.tactics[t].active_press_trigger(),
		"marking": m.tactics[t].active_marking(),
	})
	m._record(t, "tactics", MatchManager._join(labels), reason)


static func _reseat(m: MatchManager, t: int) -> void:
	var formation: String = m.tactics[t].formation
	if not TeamData.is_catalogue(formation):
		return
	var active: Array = []
	for q in m.e.players:
		if q.team == t and not q.sent_off:
			active.append(q)
	var count := mini(active.size(), 11)
	if count == 0:
		return
	var keeper = null
	for q in active:
		if q.is_gk:
			keeper = q
			break
	var outfield: Array = []
	for q in active:
		if q != keeper:
			outfield.append(q)
	var seats: Array = []
	seats.resize(count)
	if keeper != null:
		seats[0] = keeper
	var jobs: Array = TeamData.jobs(formation)
	var open: Array = []
	for idx in range(1, count):
		open.append(idx)
	if keeper == null:
		open.insert(0, 0)
	var placed := {}
	for pass_kind in ["exact", "family", "rest"]:
		for idx in open:
			if seats[idx] != null:
				continue
			var job: String = str(jobs[idx])
			var best = null
			for q in outfield:
				if placed.has(q):
					continue
				if pass_kind == "exact" and str(q.role) != job:
					continue
				if pass_kind == "family" \
						and AttrRoles.role_family(str(q.role)) != AttrRoles.role_family(job):
					continue
				if best == null or _better_seat(q, best):
					best = q
			if best != null:
				seats[idx] = best
				placed[best] = true
	for idx in range(count):
		var q = seats[idx]
		if q == null:
			continue
		q.shirt = idx + 1
		q.base = TeamData.slot_at(formation, idx)
	LineupSeating.audit("reseat", m.e, t)


static func _better_seat(a: MatchPlayer, b: MatchPlayer) -> bool:
	var a_ovr := int(a.attr.get("ovr", 0))
	var b_ovr := int(b.attr.get("ovr", 0))
	if a_ovr != b_ovr:
		return a_ovr > b_ovr
	if a.number != b.number:
		return a.number < b.number
	return str(a.key) < str(b.key)


static func react_to(m: MatchManager, t: int) -> void:
	if m.reacting:
		return
	m.reacting = true
	consider(m, 1 - t, "opponent_change", 0.18)
	m.reacting = false
