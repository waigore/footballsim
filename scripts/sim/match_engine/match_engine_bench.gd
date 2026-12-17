extends "res://scripts/sim/match_engine/match_engine_out_of_play.gd"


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
	var club_id := str(teams[t].get("id", ""))
	var blocked := {}
	for id in (bench_rules.get("bench_blocked", {}) as Dictionary).get(club_id, []):
		blocked[str(id)] = true
	var data: Dictionary = teams[t].get("data", {})
	var available: Array = []
	for b in data.get("bench", []):
		var bid := str((b as Dictionary).get("id", ""))
		if bid == "" or blocked.has(bid):
			continue
		available.append(b)
	var cap := int(bench_rules.get("named", 0))
	var named: Array = available
	if cap > 0 and cap < available.size():
		named = available.slice(0, cap)
	var bad := 0
	for b in named:
		if blocked.has(str((b as Dictionary).get("id", ""))):
			bad += 1
	teams[t]["bench_out"] = bad
	return named

func _appeared_keys(t: int) -> Dictionary:
	var out := {}
	for p in appeared:
		if p.team == t:
			out[str(p.key)] = true
	return out

func _conditions() -> Dictionary:
	var carried: Variant = bench_rules.get("stamina", {})
	return carried if carried is Dictionary else {}

func _bench_keeper(t: int) -> Dictionary:
	var played := _appeared_keys(t)
	for b in _named_bench(t):
		if str(b.get("role", "")) == "GK" and not played.has(str(b.get("id", ""))):
			return b
	return {}

func _unused_outfield(t: int) -> Array:
	return SubstitutionPicker.pool(_named_bench(t), false, _appeared_keys(t))

func _stand_in_body(t: int):
	var on_field: Array = []
	for p in players:
		if p.team == t and not p.is_gk and not p.sent_off:
			on_field.append(p)
	return KeeperNomination.stand_in(on_field)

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
	return SubstitutionPicker.role_family(role)

func _pick_info(t: int, want_role: String, for_gk: bool, leaving: Dictionary = {}) -> Dictionary:
	var bench := OnPitchNonEu.filter_entries(_named_bench(t), _on_pitch_dicts(t), leaving,
		str(bench_rules.get("competition_id", "")))
	return SubstitutionPicker.pick(bench, want_role, for_gk, _appeared_keys(t), _conditions())

func _pick_bench(t: int, want_role: String, for_gk: bool,
		_slot: Vector2 = Vector2.ZERO) -> Dictionary:
	var info := _pick_info(t, want_role, for_gk)
	return info.get("player", {})

func _plan_substitution(t: int, off: MatchPlayer, for_gk: bool, at_half_time: bool) -> Dictionary:
	if off == null or int(teams[t]["subs_left"]) <= 0:
		return {}
	if not for_gk and not sub_window_available(t, at_half_time):
		return {}
	var leaving := {"id": str(off.key), "key": str(off.key),
		"nationality": _nationality_of(t, str(off.key))}
	return _pick_info(t, off.role, for_gk or off.is_gk, leaving)

func _on_pitch_dicts(t: int) -> Array:
	var out: Array = []
	for p in team_players(t):
		out.append({"id": str(p.key), "key": str(p.key),
			"nationality": _nationality_of(t, str(p.key))})
	return out

func _nationality_of(t: int, player_id: String) -> String:
	if player_id == "":
		return ""
	var data: Dictionary = teams[t].get("data", {})
	for bucket in ["starters", "bench"]:
		for row in data.get(bucket, []):
			if str((row as Dictionary).get("id", "")) == player_id:
				return str((row as Dictionary).get("nationality", ""))
	return ""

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


func _bring_on(t: int, off, for_gk: bool = false, at_half_time: bool = false,
		meta: Dictionary = {}, plan: Dictionary = {}) -> bool:
	if off == null:
		return false
	if plan.is_empty():
		plan = _plan_substitution(t, off, for_gk or off.is_gk, at_half_time)
	if plan.is_empty():
		return false
	if not for_gk and not _use_sub_window(t, at_half_time):
		return false
	var candidate: Dictionary = plan.get("player", {})
	if candidate.is_empty():
		return false
	_audit_selection(t, off, for_gk or off.is_gk, plan)
	var expected := clampf(_carried_condition(str(candidate.get("id", ""))), 0.25, 1.0)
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
		_note_touch(np)
	teams[t]["subs_made"] = int(teams[t]["subs_made"]) + 1
	teams[t]["subs_left"] = int(teams[t]["subs_left"]) - 1
	var info := {"window": int(teams[t]["windows_used"]), "at_half_time": at_half_time}
	for k in meta.keys():
		info[k] = meta[k]
	var narrated: Dictionary = {
		"team_short": teams[t]["data"]["short"], "on_name": np.name,
		"off_name": off.name, "manager": str(meta.get("manager", "")),
		"reason": str(meta.get("reason", ""))}
	if str(meta.get("reason", "")) == "injury":
		narrated["injury"] = true
	_emit("substitution", _narrate("substitution", narrated), t, np, info)
	_add_involvement(np, "sub", "On for %s" % off.name, np.pos)
	if not at_half_time and str(meta.get("reason", "")) != "injury":
		_credit_stoppage("substitution")
	var entry_blocked := {}
	for id in (bench_rules.get("bench_blocked", {}) as Dictionary).get(
			str(teams[t].get("id", "")), []):
		entry_blocked[str(id)] = true
	SubstitutionsConstraints.audit("entry",
		SubstitutionsConstraints.state_of(teams[t], bench_rules, {
			"entry_fresh_wrong": absf(float(np.stamina) - expected) > 0.0001 \
				or (float(np.stamina) >= 1.0 - 0.0001 and expected < 1.0 - 0.0001),
			"entry_out": entry_blocked.has(str(candidate.get("id", ""))),
		}))
	return true


func _audit_selection(t: int, off: MatchPlayer, for_gk: bool, plan: Dictionary) -> void:
	var chosen: Dictionary = plan.get("player", {})
	var source: Array = plan.get("source", [])
	var verdict := SubstitutionPicker.verify(chosen, source, _conditions(),
		_appeared_keys(t))
	var extra := {
		"pick_for_gk": for_gk,
		"pick_family_matched": bool(plan.get("family_matched", false)),
		"pick_rank_ok": bool(verdict.get("ok", false)),
		"pick_reentered": str(verdict.get("reason", "")) == "the pick already appeared in this match",
		"pick_unused_outfield": not _unused_outfield(t).is_empty(),
		"pick_off_role": off.role,
	}
	SubstitutionsConstraints.audit("selection",
		SubstitutionsConstraints.state_of(teams[t], bench_rules, extra))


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

		if rng.randf() < 0.25 + (1.0 - cand.stamina) * 0.55 \
				and phase == "play" and not out_of_play:
			_injure(cand, "fatigue")


func _injury_reason(t: int, keeper: bool, at_half_time: bool) -> String:
	if int(teams[t]["subs_left"]) <= 0:
		return "no_change"
	if not keeper and not sub_window_available(t, at_half_time):
		return "no_window"
	return "no_bench"


func _injure(p, cause: String = "") -> void:
	if p == null or p.sent_off or p.injured:
		return
	p.injured = true
	var t: int = p.team
	stats[t]["injuries"] += 1
	p.stats["injuries"] = int(p.stats.get("injuries", 0)) + 1
	_flash(0.5)
	_credit_stoppage("injury")
	var open_play: bool = phase == "play" and not out_of_play
	var seq_before := stoppage_seq
	if open_play:
		stoppage_seq += 1
	var keeper: bool = bool(p.is_gk)
	var at_break: bool = phase == "half_time" or phase == "et_break"
	var before_subs := int(teams[t]["subs_made"])
	var before_windows := int(teams[t]["windows_used"])
	var headcount: int = maxi(team_players(t).size() - 1, 0)
	var outfield_pool := _unused_outfield(t)
	var family := SubstitutionPicker.role_family(str(p.role))
	var same_group := false
	for b in outfield_pool:
		if SubstitutionPicker.role_family(str(b.get("role", ""))) == family:
			same_group = true
	var plan := _plan_substitution(t, p, keeper, at_break)
	var replaced := false
	var cover_kind := ""
	if not plan.is_empty():
		_emit("injury", _narrate("injury", {"player": p.name, "continues": false,
			"reason": "replaced", "headcount": team_players(t).size()}), t, p,
			{"reason": "replaced", "headcount": team_players(t).size()})
		if _bring_on(t, p, keeper, at_break,
				{"reason": "injury", "injury": true, "cause": cause}, plan):
			replaced = true
			cover_kind = "bench_keeper" if keeper else "outfield"
	if not replaced:
		var reason := _injury_reason(t, keeper, at_break)
		_emit("injury", _narrate("injury", {"player": p.name, "continues": false,
			"reason": reason, "headcount": headcount}), t, p,
			{"reason": reason, "headcount": headcount})
		_send_off_injured(p)
		if keeper and _stand_in_body(t) != null:
			cover_kind = "stand_in"
	var injury_extra := {
		"injury_can_replace": sub_window_available(t, at_break),
		"injury_cause": cause,
		"injury_replaced": replaced,
		"injury_changes": int(teams[t]["subs_made"]) - before_subs,
		"injury_windows": int(teams[t]["windows_used"]) - before_windows,
		"injury_open_play": open_play,
		"injury_token_advanced": stoppage_seq > seq_before,
		"injury_keeper": keeper,
		"injury_cover_kind": cover_kind,
		"injury_same_group_empty": not keeper and not same_group,
		"injury_unused_outfield": not outfield_pool.is_empty(),
		"injury_played_short": not replaced,
		"injury_stand_in_possible": _stand_in_body(t) != null,
		"keeper_on": _gk_of(t) != null or cover_kind != "",
	}
	SubstitutionsConstraints.audit("injury",
		SubstitutionsConstraints.state_of(teams[t], bench_rules, injury_extra))
	if cause != "":
		SubstitutionsConstraints.audit("injury_cause",
			SubstitutionsConstraints.state_of(teams[t], bench_rules, {
				"injury_cause": cause,
				"fatigue_open_play": open_play,
				"fatigue_picked_keeper": keeper,
				"foul_victim_matches": true,
			}))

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
