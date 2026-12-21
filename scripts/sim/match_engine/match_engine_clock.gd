extends "res://scripts/sim/match_engine/match_engine_period_penalty.gd"


func _init(seed_in: int = 4242, home_id: String = "ENG-MUN1", away_id: String = "ENG-MCI1",
		narrator_in: Callable = Callable(), rules_in: Dictionary = {},
		sides_in: Dictionary = {}, directed_in: bool = false) -> void:
	seed_value = seed_in
	rng.seed = seed_in
	narrator = narrator_in
	squad_sides = sides_in.duplicate(true)
	directed = directed_in
	bench_rules = rules_in.duplicate(true)
	var changes := int(bench_rules.get("changes", SUB_LIMIT))
	var stoppages := int(bench_rules.get("stoppages", SUB_WINDOWS))
	var named := int(bench_rules.get("named", 0))
	teams = [
		{
			"id": home_id, "data": TeamData.get_team(home_id), "dir": 1, "score": 0,
			"subs_left": changes, "subs_made": 0, "windows_used": 0, "window_token": -1,
			"sub_limit": changes, "window_limit": stoppages, "bench_named": named,
		},
		{
			"id": away_id, "data": TeamData.get_team(away_id), "dir": -1, "score": 0,
			"subs_left": changes, "subs_made": 0, "windows_used": 0, "window_token": -1,
			"sub_limit": changes, "window_limit": stoppages, "bench_named": named,
		},
	]
	Kits.assign(teams)
	stats = [_blank_stats(), _blank_stats()]
	home_team = 0
	if bool(bench_rules.get("neutral", false)):
		home_advantage = 0.0
		neutral_venue = true
		venue_name = str(bench_rules.get("venue", ""))
	_apply_conditions(bench_rules.get("conditions", {}))
	_calibrate_finishing()
	_build_squads()
	for t in range(2):
		teams[t]["bench_named"] = _named_bench(t).size()
	_sub_short_at_kickoff = MatchFloor.any_short(int(team_players(0).size()),
		int(team_players(1).size()))
	for t in range(2):
		SubstitutionsConstraints.audit("kickoff",
			SubstitutionsConstraints.state_of(teams[t], bench_rules,
				{"keeper_on": _gk_of(t) != null,
				"bench_out": int(teams[t].get("bench_out", 0))}))
	manager = MatchManager.new(self)
	brain = MatchAI.new(self)
	brain.on_ball = MatchPressurePlanning.new(brain)
	if _sub_short_at_kickoff:
		if directed:
			abandoned = true
			abandon_count = on_pitch_counts()
			abandon_side = MatchFloor.offender(abandon_count)
			abandon_reason = MatchFloor.reason(abandon_count)
			abandon_live = [0, 0]
			score = MatchFloor.void_score()
			if abandon_reason == MatchFloor.REASON_SIDE:
				score = MatchFloor.award([0, 0], abandon_side)
			phase = "full_time"
			finished = true
			return
		check_floor()
		return
	setup_kickoff(0 if rng.randf() < 0.5 else 1, false)


func _apply_conditions(raw: Variant) -> void:
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return
	var conditions: Dictionary = raw
	var resolved := MatchPricingSheet.conditions_of(conditions)
	condition_weather = str(resolved["weather"])
	condition_home = float(resolved["home"])
	condition_away = float(resolved["away"])
	condition_total = float(resolved["total"])
	condition_pass_sigma = float(resolved["pass_sigma"])
	condition_shot_sigma = float(resolved["shot_sigma"])
	condition_speed = float(resolved["speed"])
	condition_parry = float(resolved["parry"])


func short_at_kickoff() -> bool:
	return _sub_short_at_kickoff

func setup_kickoff(kicking_team: int, swap: bool) -> void:
	_reset_duel()
	if swap:
		for t in range(2):
			teams[t]["dir"] *= -1
	kickoff_team = kicking_team
	possession_team = kicking_team
	possession_loose = false
	out_of_play = false
	out_state = {}
	_centre_ball()
	phase = "restart"
	MatchKickoffSheet.open(self, kicking_team)
	_place_kickoff_bodies(kicking_team)

	var taker = _nearest_teammate_to(CENTER, kicking_team, true)
	if taker != null:
		taker.pos = CENTER + Vector2(-0.7 * attacking_dir(kicking_team), 0.0)
		ball.owner_id = taker.id
		ball.last_touch_id = taker.id
		ball.last_touch_team = kicking_team
		_note_touch(taker)
		taker.has_ball = true
	brain.on_kickoff()
	_emit("kickoff", _narrate("kickoff", {"team_name": teams[kicking_team]["data"]["name"]}), kicking_team, taker)
	_credit_stoppage("kickoff")
	MatchPhaseConstraints.audit("kickoff", self)

func _centre_ball() -> void:
	ball.pos = CENTER
	ball.vel = Vector2.ZERO
	ball.z = 0.0
	ball.vz = 0.0
	ball.spin = 0.0
	ball.owner_id = -1
	ball.last_touch_id = -1
	ball.last_touch_team = -1
	ball.last_touch_fair = true
	ball.fair_touch_id = -1
	ball.fair_touch_team = -1
	_forget_touches()

func _place_kickoff_bodies(kicking_team: int) -> void:
	for p in players:
		p.pos = to_world(p.team, p.base)
		p.pos.x = pitch_x(p.team, minf(attacking_x(p.team, p.pos), L * 0.5 - 1.0))
		p.vel = Vector2.ZERO
		p.target = p.pos
		p.facing = Vector2(attacking_dir(p.team), 0)
		p.has_ball = false
		p.cooldown = 0.0
		p.state = "idle"
		p.offside_flag = false
		p.mark_id = -1

	for p in players:
		if p.team != kicking_team:
			var dc: float = p.pos.distance_to(CENTER)
			if dc < 9.15:
				var away: Vector2 = (p.pos - CENTER).normalized()
				if away.length() < 0.1:
					away = Vector2(-attacking_dir(p.team), 0.0)
				p.pos = CENTER + away * 9.6

func start() -> void:
	pass


func tick() -> void:
	if trace_enabled and sim_tick % MatchTrace.FRAME_EVERY == 0:
		trace_frame.emit(sim_tick)
	if phase == "shootout":
		_tick_shootout(DT)
		return
	if phase == "full_time" or phase == "half_time" or phase == "et_break":
		return
	sim_tick += 1
	clock += DT
	flash = maxf(0.0, flash - DT * 2.0)
	_update_referee(DT)
	if phase == "restart" or phase == "goal" or phase == "half_time" \
			or phase == "et_break" or phase == "shootout":
		for t in range(2):
			_cover_goal(t)
	if not directed:
		manager.tick(DT)

	if end_of_period_kick:
		_tick_period_penalty(DT)
		return

	if penalty_double_pending:
		_flush_penalty_double_touch()

	if phase != "goal":
		if not directed:
			_tick_clock_end()

		if (phase == "half_time" or phase == "full_time" or phase == "et_break"
				or phase == "shootout"):
			return

	if phase == "goal":
		goal_timer -= DT
		_ball_physics(DT, true)
		MatchPhaseConstraints.audit("goal_net", self)
		_move_players(DT)
		if goal_timer <= 0.0:
			setup_kickoff(last_goal.get("conceded_by", 0), false)
		return

	if phase == "restart":
		_update_restart(DT)
		_move_players(DT)
		if phase == "restart":
			_hold_restart_after_move()
			MatchPhaseConstraints.audit("restart", self)
		_ball_physics(DT)
		_update_trails(DT)
		_tick_injuries(DT)
		return


	if not directed or clip_ai:
		brain.update(DT)
		MatchShapeConstraints.audit(self, "shape")
		MatchMovementConstraints.audit(self, "open")
	_move_players(DT)
	_ball_physics(DT)
	_ball_interactions(DT)
	_check_rules()
	if out_of_play:
		_update_out(DT)
	else:
		_check_offside_involvement()
		_update_possession(DT)
		_tick_duel()
	_update_trails(DT)
	if not directed:
		_tick_substitutions()
		_tick_injuries(DT)

func _tick_clock_end() -> void:
	if half != 1 and half != 2:
		_tick_extra_time_period()
		return
	var half_added: float = float(added[half - 1])
	if MatchClockWindows.board_due(half, clock, half_added):
		_add_board(half)
		half_added = float(added[half - 1])
	if not MatchClockWindows.end_due(half, clock, half_added):
		return
	if _period_holds_open():
		_arm_period_extension()
		return
	MatchPeriodSheet.close(self)


func _add_board(for_half: int) -> void:
	var jitter: float = second_half_jitter if for_half == 2 \
		else MatchClockSheet.board_jitter(rng, for_half)
	added[for_half - 1] = MatchClockSheet.board(for_half, stoppage_events, jitter)
	MatchClockSheet.audit(for_half, stoppage_events, jitter, added[for_half - 1],
		AddedTimeConstraints.enabled)

func _end_first_half() -> void:
	MatchHalfTimeSheet.enter_first_break(self)

func blackout() -> void:
	pass

func begin_second_half() -> void:
	if not MatchHalfTimeSheet.ready_for_second_half(self):
		return
	MatchHalfTimeSheet.enter_second_half(self)

func _abandon_award() -> void:
	_end_match()
	MatchPhaseConstraints.audit("abandoned", self)


func _end_match() -> void:
	_reset_duel()
	phase = "full_time"
	finished = true
	for t in range(2):
		SubstitutionsConstraints.audit("full_time",
			SubstitutionsConstraints.state_of(teams[t], bench_rules,
				{"extra_time": et_grant_done, "keeper_on": _gk_of(t) != null}))
	if winner < 0 and int(score[0]) != int(score[1]):
		winner = 0 if int(score[0]) > int(score[1]) else 1


	var player_stats: Array = []
	for p in players:
		player_stats.append(p.stats)
	MatchStatsSheet.finalize_ratings(player_stats)
	var line: String = _full_time_text()
	_emit("full_time", line, -1, null)
	MatchPhaseConstraints.audit("full_time", self)
	PassVolumeConstraints.audit(self, "full_time")


func _full_time_text() -> String:
	return _narrate("full_time", {"a_short": teams[0]["data"]["short"], "a_score": score[0],
		"b_short": teams[1]["data"]["short"], "b_score": score[1]}, 0)


func _second_half_over() -> void:
	_end_match()

func _tick_extra_time_period() -> void:
	pass

func _tick_shootout(_dt: float) -> void:
	pass


func resume_after_break() -> void:
	pass


func run_to_full_time(budget_usec: int = -1) -> bool:
	var started := Time.get_ticks_usec()
	var guard := 0
	var keep_trails := record_trails
	record_trails = false
	while phase != "full_time" and guard < FAST_FORWARD_TICKS:
		if phase == "half_time":
			begin_second_half()
		elif phase == "et_break":
			resume_after_break()
		tick()
		guard += 1
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	record_trails = keep_trails
	return phase == "full_time"

