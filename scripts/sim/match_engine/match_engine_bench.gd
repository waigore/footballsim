extends "res://scripts/sim/match_engine/match_engine_rules.gd"


func _grant_extra_time_bench() -> void:
	if et_grant_done:
		return
	et_grant_done = true
	var extra_sub := bool(bench_rules.get("et_extra_sub", false))
	var extra_window := bool(bench_rules.get("et_extra_opportunity", false))
	for t in range(2):
		if extra_sub:
			teams[t]["subs_left"] = int(teams[t]["subs_left"]) + 1
			teams[t]["sub_limit"] = int(teams[t]["sub_limit"]) + 1
		if extra_window:
			teams[t]["window_limit"] = int(teams[t]["window_limit"]) + 1
		SubstitutionsConstraints.audit("et_start",
			SubstitutionsConstraints.state_of(teams[t], bench_rules,
				{"extra_time": true, "keeper_on": _gk_of(t) != null}))


func _tick_substitutions() -> void:


	for t in range(2):
		if int(teams[t]["subs_left"]) <= 0:
			continue
		if _gk_of(t) == null and not _bench_keeper(t).is_empty():
			_make_substitution(t, true)


func _cover_goal(t: int) -> bool:
	if _gk_of(t) != null:
		return false
	var before_subs := int(teams[t]["subs_made"])
	var before_windows := int(teams[t]["windows_used"])
	if int(teams[t]["subs_left"]) > 0 and not _bench_keeper(t).is_empty():
		if _make_substitution(t, true):
			_audit_cover(t, "bench_keeper", before_subs, before_windows)
			return true
	if _promote_stand_in(t):
		_audit_cover(t, "stand_in", before_subs, before_windows)
		return true
	return false


func _promote_stand_in(t: int) -> bool:
	var on_field: Array = []
	for p in players:
		if p.team == t and not p.is_gk and not p.sent_off:
			on_field.append(p)
	var chosen: Variant = KeeperNomination.stand_in(on_field)
	if chosen == null:
		return false
	var p = chosen
	p.is_gk = true
	p.pos_label = "GK"
	p.base = TeamData.formation_slot(teams[t]["data"], "GK")
	p.target = p.base
	_touch_squad()
	_emit("stand_in_keeper", "STAND-IN KEEPER · %s ON THE GLOVES" % p.name, t, p,
		{"reason": "stand_in"})
	return true


func _audit_cover(t: int, kind: String, before_subs: int, before_windows: int) -> void:
	var extra := {
		"keeper_on": _gk_of(t) != null,
		"cover_kind": kind,
		"cover_changes": int(teams[t]["subs_made"]) - before_subs,
		"cover_windows": int(teams[t]["windows_used"]) - before_windows,
	}
	SubstitutionsConstraints.audit("removal",
		SubstitutionsConstraints.state_of(teams[t], bench_rules, extra))


func sub_window_available(t: int, at_half_time: bool = false) -> bool:
	if int(teams[t]["subs_left"]) <= 0:
		return false
	if at_half_time or phase == "half_time" or phase == "et_break":
		return true
	return int(teams[t]["windows_used"]) < int(teams[t]["window_limit"])

func _use_sub_window(t: int, at_half_time: bool) -> bool:
	if at_half_time or phase == "half_time" or phase == "et_break":
		return true
	if not sub_window_available(t, false):
		return false
	if int(teams[t]["window_token"]) != stoppage_seq:
		teams[t]["windows_used"] = int(teams[t]["windows_used"]) + 1
		teams[t]["window_token"] = stoppage_seq
	return true

func _named_bench(t: int) -> Array:
	var bench: Array = teams[t]["data"]["bench"]
	var cap := int(teams[t].get("bench_named", 0))
	if cap <= 0 or cap >= bench.size():
		return bench
	return bench.slice(0, cap)

func _bench_keeper(t: int) -> Dictionary:
	var on_field := {}
	for p in players:
		if p.team == t:
			on_field[p.name] = true
	for b in _named_bench(t):
		if b["role"] == "GK" and not on_field.has(b["name"]):
			return b
	return {}

func _most_tired_outfield(t: int):
	var worst = null
	var worst_stamina = 1e9
	var worst_distance = -1.0
	for p in players:
		if p.team != t or p.is_gk or p.sent_off or p.celebrate > 0.0:
			continue
		var distance: float = p.pos.distance_to(to_world(t, p.base))
		if p.stamina < worst_stamina - 0.0001 \
				or (absf(p.stamina - worst_stamina) <= 0.0001 and distance > worst_distance):
			worst_stamina = p.stamina
			worst_distance = distance
			worst = p
	return worst


func _role_family(role: String) -> String:

	if role == "RCB" or role == "LCB":
		return "CB"
	if role == "RDM" or role == "LDM":
		return "CDM"
	if role == "RWB" or role == "LWB":
		return "RB"
	return role

func _bench_score(t: int, b: Dictionary, slot: Vector2) -> float:
	var condition: float = 1.0
	var carried: Variant = bench_rules.get("stamina", {})
	if carried is Dictionary:
		condition = float((carried as Dictionary).get(str(b.get("id", "")), 1.0))
	var home := TeamData.formation_slot(teams[t]["data"], _role_family(str(b.get("role", ""))))
	var distance: float = home.distance_to(slot)
	return condition * 100.0 - 0.05 * distance

func _pick_bench(t: int, want_role: String, for_gk: bool, slot: Vector2 = Vector2.ZERO) -> Dictionary:
	var on_field := {}
	for p in players:
		if p.team == t:
			on_field[p.name] = true
	var fallback := {}
	var want: String = _role_family(want_role)
	var best_match := {}
	var best_match_score := -1e9
	var best_fallback := {}
	var best_fallback_score := -1e9
	for b in _named_bench(t):
		if on_field.has(b["name"]):
			continue
		if (b["role"] == "GK") != for_gk:
			continue
		var sc: float = _bench_score(t, b, slot)
		if _role_family(b["role"]) == want:
			if sc > best_match_score:
				best_match_score = sc
				best_match = b
		elif sc > best_fallback_score:
			best_fallback_score = sc
			best_fallback = b
	if not best_match.is_empty():
		return best_match
	return best_fallback

func _make_substitution(t: int, for_gk: bool = false) -> bool:
	var worst = null
	if for_gk:
		for p in players:
			if p.team == t and p.is_gk and p.sent_off:
				worst = p
				break
	if worst == null:
		return false
	return _bring_on(t, worst, true, false, {"reason": "emergency_keeper"})


func _bring_on(t: int, off, for_gk: bool = false, at_half_time: bool = false, meta: Dictionary = {}) -> bool:
	if off == null or int(teams[t]["subs_left"]) <= 0:
		return false
	if not for_gk and not _use_sub_window(t, at_half_time):
		return false
	var candidate: Dictionary = _pick_bench(t, off.role, for_gk or off.is_gk, off.base)
	if candidate.is_empty():
		return false
	var np = _make_player(candidate, t, 200 + t * 40 + int(teams[t]["subs_made"]))

	np.role = off.role
	np.is_gk = off.is_gk
	np.base = off.base
	np.pos = off.pos
	np.target = off.target
	var idx = players.find(off)
	players[idx] = np
	appeared.append(np)
	by_id.erase(off.id)
	by_id[np.id] = np
	_touch_squad()
	if ball.owner_id == off.id:
		ball.owner_id = np.id
		ball.last_touch_id = np.id
	teams[t]["subs_made"] = int(teams[t]["subs_made"]) + 1
	teams[t]["subs_left"] = int(teams[t]["subs_left"]) - 1
	var info := {"window": int(teams[t]["windows_used"]), "at_half_time": at_half_time}
	for k in meta.keys():
		info[k] = meta[k]
	_emit("substitution", _narrate("substitution", {"team_short": teams[t]["data"]["short"],
		"on_name": np.name, "off_name": off.name, "manager": str(meta.get("manager", ""))}), t, np, info)
	_add_involvement(np, "sub", "On for %s" % off.name, np.pos)
	if not at_half_time and str(meta.get("reason", "")) != "injury":
		_credit_stoppage("substitution")
	return true


func _tick_injuries(dt: float) -> void:
	injury_timer -= dt
	if injury_timer > 0.0:
		return
	injury_timer = 45.0
	for t in range(2):
		if rng.randf() >= 0.006:
			continue
		var cand = _most_tired_outfield(t)
		if cand == null:
			continue

		if rng.randf() < 0.25 + (1.0 - cand.stamina) * 0.55:
			_injure(cand)

func _injure(p) -> void:
	if p == null or p.sent_off or p.injured:
		return
	p.injured = true
	var t: int = p.team
	stats[t]["injuries"] += 1
	p.stats["injuries"] = int(p.stats.get("injuries", 0)) + 1
	_flash(0.5)
	_credit_stoppage("injury")


	if manager != null and manager.replace_injured(p):
		return
	_emit("injury", _narrate("injury", {"player": p.name, "continues": false}), t, p)
	_send_off_injured(p)

func _send_off_injured(p) -> void:
	p.sent_off = true
	_touch_squad()
	p.vel = Vector2.ZERO
	p.has_ball = false
	if ball.owner_id == p.id:
		ball.owner_id = -1
	p.mark_id = -1
	_add_involvement(p, "injury", "Injured — off", p.pos)
	check_floor()
