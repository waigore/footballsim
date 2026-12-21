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
	p.shirt = 1
	p.base = TeamData.slot_at(_live_formation(t), 0)
	p.target = p.base
	_touch_squad()
	LineupSeating.audit("stand_in", self)
	_emit("stand_in_keeper", "STAND-IN KEEPER · %s ON THE GLOVES" % p.name, t, p,
		{"reason": "stand_in"})
	return true


func _live_formation(t: int) -> String:
	if manager != null:
		var live: String = str(manager.tactics[t].formation)
		if TeamData.is_catalogue(live):
			return live
	return str(teams[t]["data"].get("formation", TeamData.DEFAULT_FORMATION))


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
	if stoppage_seq > 0 and int(teams[t]["window_token"]) == stoppage_seq:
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
	var data: Dictionary = teams[t].get("data", {})
	var result := MatchBenchSheet.named_bench(str(teams[t].get("id", "")), data, bench_rules)
	teams[t]["bench_out"] = int(result.get("bench_out", 0))
	var named: Array = result.get("named", [])
	return named


func _on_pitch_keys(t: int) -> Array:
	var out: Array = []
	for p in team_players(t):
		out.append(str(p.key))
	return out


func _turkey_on_pitch_bench(t: int, bench: Array, leaving: Dictionary) -> Array:
	var data: Dictionary = teams[t].get("data", {})
	return MatchBenchSheet.turkey_on_pitch_bench(str(teams[t].get("id", "")), data, bench,
		leaving, bench_rules, _on_pitch_keys(t))

func _appeared_keys(t: int) -> Dictionary:
	var out := {}
	for p in appeared:
		if p.team == t:
			out[str(p.key)] = true
	return out

func _conditions() -> Dictionary:
	return MatchBenchSheet.conditions(bench_rules)

func _bench_keeper(t: int) -> Dictionary:
	var played := _appeared_keys(t)
	for b in _named_bench(t):
		if str(b.get("role", "")) == "GK" and not played.has(str(b.get("id", ""))):
			return b
	return {}

func _unused_outfield(t: int) -> Array:
	var data: Dictionary = teams[t].get("data", {})
	return MatchBenchSheet.unused_outfield(str(teams[t].get("id", "")), data, bench_rules,
		_appeared_keys(t))

func _stand_in_body(t: int):
	var on_field: Array = []
	for p in players:
		if p.team == t and not p.is_gk and not p.sent_off:
			on_field.append(p)
	return KeeperNomination.stand_in(on_field)

func _role_family(role: String) -> String:
	return SubstitutionPicker.role_family(role)

func _pick_info(t: int, want_role: String, for_gk: bool,
		leaving: Dictionary = {}) -> Dictionary:
	var data: Dictionary = teams[t].get("data", {})
	return MatchBenchSheet.pick_info(str(teams[t].get("id", "")), data, bench_rules,
		_on_pitch_keys(t), _appeared_keys(t), want_role, for_gk, leaving)

func _pick_bench(t: int, want_role: String, for_gk: bool,
		_slot: Vector2 = Vector2.ZERO) -> Dictionary:
	var info := _pick_info(t, want_role, for_gk)
	return info.get("player", {})

func _plan_substitution(t: int, off: MatchPlayer, for_gk: bool, at_half_time: bool) -> Dictionary:
	if off == null:
		return {}
	var data: Dictionary = teams[t].get("data", {})
	return MatchBenchSheet.plan_substitution(str(teams[t].get("id", "")), data, bench_rules,
		int(teams[t]["subs_left"]), sub_window_available(t, at_half_time),
		_on_pitch_keys(t), _appeared_keys(t),
		{"id": str(off.key), "role": str(off.role), "is_gk": bool(off.is_gk)}, for_gk)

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
	var is_break: bool = at_half_time or phase == "half_time" or phase == "et_break"
	var opened_window: bool = (not for_gk) and not is_break \
		and int(teams[t]["window_token"]) != stoppage_seq
	if not for_gk and not _use_sub_window(t, at_half_time):
		return false
	var candidate: Dictionary = plan.get("player", {})
	if candidate.is_empty():
		return false
	_audit_selection(t, off, for_gk or off.is_gk, plan)
	var expected := MatchStaminaSheet.substitute_stamina(bench_rules,
		str(candidate.get("id", "")))
	var np = _make_player(candidate, t, 200 + t * 40 + int(teams[t]["subs_made"]))

	np.role = off.role
	np.is_gk = off.is_gk
	np.shirt = off.shirt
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
	info["on_name"] = np.name
	info["off_name"] = off.name
	info["stoppage_seq"] = stoppage_seq
	var narrated: Dictionary = {
		"team_short": teams[t]["data"]["short"], "on_name": np.name,
		"off_name": off.name, "manager": str(meta.get("manager", "")),
		"reason": str(meta.get("reason", "")),
		"batch_size": int(meta.get("batch_size", 1)),
		"batch_index": int(meta.get("batch_index", 0))}
	if str(meta.get("reason", "")) == "injury":
		narrated["injury"] = true
	_emit("substitution", _narrate("substitution", narrated), t, np, info)
	_add_involvement(np, "sub", "On for %s" % off.name, np.pos)
	if opened_window and str(meta.get("reason", "")) != "injury":
		_credit_stoppage("substitution")
	SubstitutionsConstraints.audit("full_time",
		SubstitutionsConstraints.state_of(teams[t], bench_rules, {
			"stoppage_token_stale": false,
			"window_reused_across_stoppages": not is_break and not for_gk \
				and int(teams[t]["window_token"]) != stoppage_seq,
			"final_window_batch_refused": false,
		}))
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
	LineupSeating.audit("sub", self)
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
