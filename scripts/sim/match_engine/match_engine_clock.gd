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
	_sub_short_at_kickoff = MatchFloor.any_short(int(team_players(0).size()),
		int(team_players(1).size()))
	for t in range(2):
		SubstitutionsConstraints.audit("kickoff",
			SubstitutionsConstraints.state_of(teams[t], bench_rules,
				{"keeper_on": _gk_of(t) != null}))
	manager = MatchManager.new(self)
	brain = MatchAI.new(self)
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
	condition_weather = str(conditions.get("weather", "clear"))
	condition_home = float(conditions.get("home", 1.0))
	condition_away = float(conditions.get("away", 1.0))
	condition_total = float(conditions.get("total", 1.0))
	condition_pass_sigma = FixtureConditions.pass_sigma_factor(condition_weather)
	condition_shot_sigma = FixtureConditions.shot_sigma_factor(condition_weather)
	condition_speed = FixtureConditions.speed_factor(condition_weather)
	condition_parry = FixtureConditions.parry_factor(condition_weather)


func short_at_kickoff() -> bool:
	return _sub_short_at_kickoff

func setup_kickoff(kicking_team: int, swap: bool) -> void:
	if swap:
		for t in range(2):
			teams[t]["dir"] *= -1
	kickoff_team = kicking_team
	possession_team = kicking_team
	possession_loose = false
	out_of_play = false
	out_state = {}
	ball.pos = CENTER
	ball.vel = Vector2.ZERO
	ball.z = 0.0
	ball.vz = 0.0
	ball.spin = 0.0
	ball.owner_id = -1
	ball.last_touch_id = -1
	ball.last_touch_team = -1
	_forget_touches()
	phase = "restart"
	restart = {"type": "kickoff", "team": kicking_team, "pos": CENTER,
		"timer": MatchRestarts.wait_for("kickoff"), "taker": -1,
		"base_delay": MatchRestarts.wait_for("kickoff"), "patience": 0.0}
	restart_timer = MatchRestarts.wait_for("kickoff")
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

func start() -> void:
	pass


func tick() -> void:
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
		_move_players(DT)
		if goal_timer <= 0.0:
			setup_kickoff(last_goal.get("conceded_by", 0), false)
		return

	if phase == "restart":
		_update_restart(DT)
		_move_players(DT)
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
		if half == 1:
			_add_first_half_board()
		else:
			_add_second_half_board()
		half_added = float(added[half - 1])
	if not MatchClockWindows.end_due(half, clock, half_added):
		return
	if _period_holds_open():
		_arm_period_extension()
		return
	_close_period()


func _close_period() -> void:
	if half == 1:
		_end_first_half()
	elif half == 2:
		_second_half_over()
	else:
		_tick_extra_time_period()


func _add_first_half_board() -> void:
	var jitter := rng.randf_range(0.0, AddedTimeConstraints.FIRST_RAND)
	added[0] = AddedTimeConstraints.board_of(1, stoppage_events, jitter)
	_audit_board(1, stoppage_events, jitter, added[0])


func _add_second_half_board() -> void:
	added[1] = AddedTimeConstraints.board_of(2, stoppage_events, second_half_jitter)
	_audit_board(2, stoppage_events, second_half_jitter, added[1])


func _audit_board(half_in: int, count: int, jitter: float, board: float) -> void:
	if not AddedTimeConstraints.enabled:
		return
	AddedTimeConstraints.audit("board",
		{"half": half_in, "count": count, "random": jitter, "added": board})

func _end_first_half() -> void:
	phase = "half_time"
	half_break_timer = 4.0
	_emit("half_time", _narrate("half_time", {"a_short": teams[0]["data"]["short"], "a_score": score[0], "b_short": teams[1]["data"]["short"], "b_score": score[1]}), -1, null)

	manager.on_half_time()
	blackout()
	MatchPhaseConstraints.audit("half_time", self)

func blackout() -> void:
	pass

func begin_second_half() -> void:
	if phase != "half_time":
		return
	second_half_jitter = rng.randf_range(0.0, AddedTimeConstraints.SECOND_RAND)
	added[1] = -1.0

	stoppage_events = 0
	injury_timer = 45.0
	for t in range(2):
		for p in players:
			if p.team == t:
				p.stamina = minf(1.0, p.stamina + 0.06)
	half = 2
	phase = "restart"
	_reset_period_tracking()
	setup_kickoff(1 - kickoff_team, true)
	manager.on_second_half()

func _abandon_award() -> void:
	_end_match()
	MatchPhaseConstraints.audit("abandoned", self)


func _end_match() -> void:
	phase = "full_time"
	finished = true
	for t in range(2):
		SubstitutionsConstraints.audit("full_time",
			SubstitutionsConstraints.state_of(teams[t], bench_rules,
				{"extra_time": et_grant_done, "keeper_on": _gk_of(t) != null}))
	if winner < 0 and int(score[0]) != int(score[1]):
		winner = 0 if int(score[0]) > int(score[1]) else 1


	for p in players:
		p.stats["rating"] = PLSimStats.rating(p.stats)
	var line: String = _full_time_text()
	_emit("full_time", line, -1, null)
	MatchPhaseConstraints.audit("full_time", self)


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

