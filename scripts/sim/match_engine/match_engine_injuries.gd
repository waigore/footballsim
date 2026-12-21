extends "res://scripts/sim/match_engine/match_engine_bench.gd"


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
	return MatchBenchSheet.injury_reason(int(teams[t]["subs_left"]), keeper,
		sub_window_available(t, at_half_time))


func _injure(p: MatchPlayer, cause: String = "") -> void:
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
	var data: Dictionary = teams[t].get("data", {})
	var outcome := MatchBenchSheet.injury_outcome(str(teams[t].get("id", "")), data,
		bench_rules, {"subs_left": int(teams[t]["subs_left"]),
		"window_available": sub_window_available(t, at_break)}, _on_pitch_keys(t),
		_appeared_keys(t), {"id": str(p.key), "role": str(p.role), "is_gk": keeper})
	var plan: Dictionary = outcome.get("plan", {})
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
		var reason := str(outcome.get("reason", ""))
		if not plan.is_empty():
			reason = _injury_reason(t, keeper, at_break)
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
		"stoppage_token_stale": open_play and stoppage_seq <= seq_before,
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


func _send_off_injured(p: MatchPlayer) -> void:
	p.sent_off = true
	_touch_squad()
	p.vel = Vector2.ZERO
	p.has_ball = false
	if ball.owner_id == p.id:
		ball.owner_id = -1
	p.mark_id = -1
	_add_involvement(p, "injury", "Injured — off", p.pos)
	check_floor()
