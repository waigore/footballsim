class_name TestMatchEnvelope
extends RefCounted


static func settle_watch(record: LeagueRecord, engine_seed: int, home: String, away: String,
		date: String, matchday: int, competition_id: String = "", settle_seed: int = -1,
		fixture_id: String = "") -> Dictionary:
	var eng := MatchEngine.new(engine_seed, home, away)
	eng.verbose = false
	eng.tick()
	var hurt = null
	var booked = null
	for p in eng.players:
		if int(p.team) != 0:
			continue
		if hurt == null:
			hurt = p
		elif booked == null:
			booked = p
			break
	if hurt == null or booked == null:
		return {"found": false}
	hurt.injured = true
	booked.yellow = 2
	LeagueSettle.watch(record, eng, [], engine_seed if settle_seed < 0 else settle_seed,
		date, matchday, competition_id, fixture_id)
	return {
		"found": true,
		"home_club": str(eng.teams[0]["id"]),
		"away_club": str(eng.teams[1]["id"]),
		"hurt_id": str(hurt.key),
		"booked_id": str(booked.key),
	}


static func finish_active(seed_in: int, home: String, away: String,
		home_goals: int, away_goals: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.score = [home_goals, away_goals]
	eng.phase = "full_time"
	LeagueSeason.engine_finished(eng)
	return {"score": [int(eng.score[0]), int(eng.score[1])]}


static func finish_late(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.half = 2
	eng.clock = 5399.5
	eng.added[1] = 0.0
	var zero_budget := eng.run_to_full_time(0)
	var completed := eng.run_to_full_time()
	var facts := {
		"zero_budget": zero_budget,
		"completed": completed,
		"phase": str(eng.phase),
		"score": [int(eng.score[0]), int(eng.score[1])],
	}
	PLSimStats.record_match(eng)
	return facts


static func finish_substituted_goals(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	var scorer := _outfield(eng, 0)
	var away_scorer := _outfield(eng, 1)
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	eng.ball.last_touch_id = away_scorer.id
	eng.ball.last_touch_team = 1
	eng._score_goal(0)
	var facts := {
		"score": [int(eng.score[0]), int(eng.score[1])],
		"bench": eng._bring_on(0, scorer, false, false, {}),
		"scorer_key": str(scorer.key),
		"away_key": str(away_scorer.key),
		"before_line": LeagueLedger.player_line(str(scorer.key)),
	}
	LeagueSeason.engine_finished(eng)
	return facts


static func finish_skipped_goal(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.half = 2
	eng.clock = 5399.5
	eng.added[1] = 0.0
	var scorer := _outfield(eng, 0)
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	var bench := eng._bring_on(0, scorer, false, false, {})
	for i in range(650):
		eng._emit("pass", "pass %d" % i, 0, eng.players[0])
	var completed := eng.run_to_full_time()
	PLSimStats.record_match(eng)
	return {"completed": completed, "bench": bench, "scorer_key": str(scorer.key)}


static func finish_assisted_goal(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	var scorer: MatchPlayer = null
	var helper: MatchPlayer = null
	for p in eng.players:
		if p.team != 0 or p.is_gk:
			continue
		if scorer == null:
			scorer = p
		else:
			helper = p
			break
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng.ball.assist_id = helper.id
	eng.ball.assist_time = eng.clock
	eng._score_goal(1)
	eng.phase = "full_time"
	LeagueSeason.engine_finished(eng)
	return {"helper_key": str(helper.key), "helper_name": str(helper.name)}


static func finish_shootout(season: LeagueSeason, seed_in: int, home: String, away: String,
		pens_home: int, pens_away: int, winner: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.score = [1, 1]
	eng.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	eng.shootout_score = [pens_home, pens_away]
	eng.winner = winner
	eng.phase = "full_time"
	season.record_engine(eng)
	return {"pens": [int(eng.shootout_score[0]), int(eng.shootout_score[1])]}


static func finish_recorded(season: LeagueSeason, seed_in: int, home: String, away: String,
		home_goals: int, away_goals: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.score = [home_goals, away_goals]
	eng.phase = "full_time"
	season.record_engine(eng)
	return {"score": [int(eng.score[0]), int(eng.score[1])]}


static func finish_friendly(season: LeagueSeason, seed_in: int, home: String, away: String,
		pens_home: int, pens_away: int, winner: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.tick()
	var hurt = eng.players[0]
	hurt.injured = true
	eng.requires_winner = true
	eng.extra_time_allowed = false
	eng.score = [1, 1]
	eng.shootout = [{"team": 0, "scored": true}, {"team": 1, "scored": false}]
	eng.shootout_score = [pens_home, pens_away]
	eng.winner = winner
	eng.phase = "full_time"
	season.record_engine(eng)
	return {"hurt_key": str(hurt.key)}


static func _engine(seed_in: int, home: String, away: String) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, home, away)
	eng.verbose = false
	return eng


static func _outfield(eng: MatchEngine, team: int) -> MatchPlayer:
	for p in eng.players:
		if p.team == team and not p.is_gk:
			return p
	return null


static func injury_outcome(engine_seed: int, home: String, away: String) -> Dictionary:
	var eng := MatchEngine.new(engine_seed, home, away)
	eng.verbose = false
	var hurt = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			hurt = p
			break
	if hurt == null:
		return {"found": false}
	var player_id := int(hurt.id)
	eng._injure(hurt)
	return {
		"found": true,
		"injured": bool(hurt.injured),
		"sent_off": bool(hurt.sent_off),
		"still_named": eng.by_id.has(player_id),
	}


static func bench_facts(seed_in: int, home: String, away: String,
		rules: Dictionary) -> Dictionary:
	var eng := MatchEngine.new(seed_in, home, away, Callable(), rules)
	eng.verbose = false
	var named: Array = []
	for p in eng._named_bench(0):
		named.append(str((p as Dictionary).get("id", "")))
	return {
		"bench_named": int(eng.teams[0]["bench_named"]),
		"named_bench": named,
		"team_players": eng.team_players(0).size(),
	}


static func cadence_holds(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	var carrier: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	if carrier == null:
		return {"found": false}
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.live_style[0]["tempo"] = 0.9
	eng.brain.on_ball.hold_after_receive(carrier)
	var fast: float = float(eng.brain.on_ball.decide_cd[carrier.id]) - eng.clock
	eng.clock += 10.0
	eng.live_style[0]["tempo"] = 0.1
	eng.brain.on_ball.hold_after_receive(carrier)
	var slow: float = float(eng.brain.on_ball.decide_cd[carrier.id]) - eng.clock
	return {"found": true, "fast": fast, "slow": slow}


static func dugout_board_run(seed_in: int, script: Array) -> Dictionary:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	for raw in script:
		var step: Dictionary = raw
		eng.clock = float(int(step["minute"])) * 60.0
		for raw_event in step.get("events", []):
			var event: Dictionary = raw_event
			eng.manager.on_event(str(event["kind"]), event.get("data", {}))
		eng.manager.tick(60.0)
	var styles: Array = []
	var boards: Array = []
	var changes: Array = []
	for t in range(2):
		styles.append(eng.style_of(t))
		boards.append(eng.manager.tactics_for(t).to_dict())
		changes.append(int(eng.manager.changes[t]))
	return {"styles": styles, "boards": boards, "changes": changes}


static func pass_volume_reports(seed_in: int, home: String, away: String) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	eng.stats[0]["passes"] = 300
	eng.stats[0]["passes_ok"] = 240
	eng.stats[1]["passes"] = 280
	eng.stats[1]["passes_ok"] = 220
	var half := PassVolumeConstraints.audit(eng, "half_time")
	eng.stats[0]["passes"] = 460
	eng.stats[0]["passes_ok"] = 370
	eng.stats[1]["passes"] = 430
	eng.stats[1]["passes_ok"] = 340
	var full := PassVolumeConstraints.audit(eng, "full_time")
	return {"half_time": half, "full_time": full}


static func contact_line_save(seed_in: int, gk_spot: Vector2) -> Dictionary:
	var eng := _contact_engine(seed_in)
	MatchContactConstraints.clear()
	eng.ball.pos = Vector2(0.0, 34.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.ball.z = 0.5
	eng.ball.vz = 0.0
	eng.ball.shot_team = 1
	eng.ball.shot_time = eng.clock
	eng.ball.shot_saved = false
	eng.ball.shot_save_p = 1.0
	eng.ball.shot_xg = 0.3
	eng.ball.planned_goal = false
	var gk: MatchPlayer = eng._gk_of(0)
	gk.pos = gk_spot
	gk.cooldown = 0.0
	eng._check_rules()
	return {
		"save_events": _event_count(eng, "save"),
		"gk_stretch": AttrKeeper.stretch(gk),
		"gk_to_spot": gk.pos.distance_to(gk_spot),
		"ball_to_spot": eng.ball.pos.distance_to(gk_spot),
		"ball_to_crossing": eng.ball.pos.distance_to(Vector2(0.0, 34.0)),
		"ball_vel_x": float(eng.ball.vel.x),
		"score": [int(eng.score[0]), int(eng.score[1])],
		"breaches": MatchContactConstraints.breaches().duplicate(true),
	}


static func contact_save_rebound(path: String, seed_in: int, shot_speed: float = 24.0,
		han: int = 70) -> Dictionary:
	var tries := 80 if path == "claim_parry" else 1
	for offset in range(tries):
		var eng := _contact_engine(seed_in + offset)
		MatchContactConstraints.clear()
		var gk: MatchPlayer = eng._gk_of(0)
		var gk_dict: Dictionary = gk.gk.duplicate()
		gk_dict["han"] = han
		gk.gk = gk_dict
		gk.cooldown = 0.0
		gk.sent_off = false
		var gk_spot := Vector2(0.9, 35.5)
		var crossing := Vector2(0.0, 34.0)
		eng.ball.z = 0.5
		eng.ball.vz = 0.0
		eng.ball.shot_team = 1
		eng.ball.shot_time = eng.clock
		eng.ball.shot_saved = false
		eng.ball.shot_save_p = 1.0
		eng.ball.shot_xg = 0.3
		eng.ball.planned_goal = false
		var saved := false
		if path == "line_save":
			gk.pos = gk_spot
			eng.ball.pos = crossing
			eng.ball.vel = Vector2(-shot_speed, 0.0)
			eng._check_rules()
			saved = _event_count(eng, "save") >= 1
		elif path == "period_penalty":
			gk.pos = gk_spot
			eng.ball.pos = crossing
			eng.ball.vel = Vector2(-shot_speed, 0.0)
			saved = eng._parry_period_kick(0, eng.own_goal_pos(0).x)
		elif path == "claim_parry":
			gk_spot = Vector2(6.0, 34.0)
			gk.pos = gk_spot
			eng.ball.pos = gk_spot + Vector2(0.6, 0.0)
			eng.ball.vel = Vector2(shot_speed, 0.0)
			eng.ball.last_play_team = 1
			eng.ball.last_play_kind = "kick"
			eng.ball.last_play_id = 900
			eng._gk_claim(gk, 0.6)
			saved = eng.ball.owner_id < 0
		if not saved:
			continue
		var save_pos: Vector2 = eng.ball.pos
		var ball_vel: Vector2 = eng.ball.vel
		var outgoing_speed: float = ball_vel.length()
		var ball_z: float = eng.ball.z
		var ball_vz: float = eng.ball.vz
		var gk_to_spot: float = gk.pos.distance_to(gk_spot)
		var ball_to_crossing: float = save_pos.distance_to(crossing)
		var gk_stretch: float = AttrKeeper.stretch(gk)
		var breaches: Array = MatchContactConstraints.breaches().duplicate(true)
		var ticks := 0
		while ticks < 600:
			eng._ball_physics(MatchEngine.DT)
			ticks += 1
			if eng.ball.vel.length() <= 0.01 and eng.ball.z <= 0.001 and absf(eng.ball.vz) <= 0.01:
				break
		return {
			"saved": true,
			"path": path,
			"seed_used": seed_in + offset,
			"incoming_speed": shot_speed,
			"outgoing_speed": outgoing_speed,
			"save_pos": save_pos,
			"ball_vel": ball_vel,
			"ball_z": ball_z,
			"ball_vz": ball_vz,
			"gk_to_spot": gk_to_spot,
			"ball_to_crossing": ball_to_crossing,
			"gk_stretch": gk_stretch,
			"settle_distance": eng.ball.pos.distance_to(save_pos),
			"settle_ticks": ticks,
			"breaches": breaches,
		}
	return {"saved": false, "path": path, "breaches": []}


static func contact_block_run(seed_start: int, blocker_offset: Vector2 = Vector2(-0.6, 0.0),
		seed_count: int = 80) -> Dictionary:
	var at := Vector2(90.0, 34.0)
	for seed_in in range(seed_start, seed_start + seed_count):
		var eng := _contact_engine(seed_in)
		MatchContactConstraints.clear()
		eng.ball.planned_goal = false
		eng.ball.pos = at
		eng.ball.z = 0.4
		eng.ball.vz = 0.0
		eng.ball.vel = Vector2(24.0, 0.0)
		eng.ball.shot_team = 0
		eng.ball.shot_time = eng.clock
		eng.ball.shot_saved = false
		var blocker: MatchPlayer = null
		for p in eng.players:
			if p.team == 1 and not p.is_gk:
				blocker = p
				break
		blocker.pos = at + blocker_offset
		blocker.cooldown = 0.0
		blocker.sent_off = false
		var body: Vector2 = blocker.pos
		var vel_before: Vector2 = eng.ball.vel
		eng._resolve_shot_block()
		var blocked := _event_count(eng, "block") > 0
		if seed_count == 1 or blocked:
			return {
				"blocked": blocked,
				"body": body,
				"blocker_to_body": blocker.pos.distance_to(body),
				"stretch": Attrs.outfield_stretch(blocker),
				"ball_to_body": eng.ball.pos.distance_to(body),
				"ball_dot": float(eng.ball.vel.dot(Vector2(eng.attacking_dir(1), 0.0))),
				"ball_moved": bool(eng.ball.vel != vel_before),
				"breaches": MatchContactConstraints.breaches().duplicate(true),
			}
	return {"blocked": false, "breaches": []}


static func _contact_engine(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


static func _event_count(eng: MatchEngine, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str((e as Dictionary).get("type", "")) == kind:
			n += 1
	return n


static func restart_kickoff(seed_in: int, lone_taker: bool = false) -> Dictionary:
	var eng := _restart_engine(seed_in)
	eng._start_restart("kickoff", 0, Vector2(eng.L * 0.5, eng.W * 0.5))
	var taker: MatchPlayer = eng.by_id.get(int(eng.restart["taker"]), null)
	if lone_taker:
		for p in eng.players:
			if p.team == 0 and p.id != taker.id:
				p.sent_off = true
	var before := int(taker.stats["passes"])
	eng._execute_restart()
	return {
		"phase": str(eng.phase),
		"passes_delta": int(taker.stats["passes"]) - before,
		"ball_owner_id": int(eng.ball.owner_id),
		"taker_id": int(taker.id),
	}


static func restart_throw_in(seed_in: int, spot: Vector2) -> Dictionary:
	var eng := _restart_engine(seed_in)
	eng._start_restart("throw_in", 0, spot)
	var taker: MatchPlayer = eng.by_id.get(int(eng.restart["taker"]), null)
	var mate := _restart_outfield(eng, 0, int(taker.id))
	mate.pos = spot + Vector2(8.0, 0.0)
	mate.target = mate.pos
	eng._execute_restart()
	return {
		"phase": str(eng.phase),
		"play_kind": str(eng.ball.last_play_kind),
	}


static func restart_goal_kick(seed_in: int, possession: float,
		short_outlet: bool = false) -> Dictionary:
	var eng := _restart_engine(seed_in)
	eng._start_restart("goal_kick", 0, Vector2(0.0, 0.0))
	var gk: MatchPlayer = eng.by_id.get(int(eng.restart["taker"]), null)
	var before := int(gk.stats["passes"])
	if short_outlet:
		var mate := _restart_outfield(eng, 0)
		mate.pos = Vector2(gk.pos.x + 12.0, gk.pos.y)
		mate.target = mate.pos
	eng.live_style[0]["possession"] = possession
	eng._execute_restart()
	return {
		"phase": str(eng.phase),
		"ball_speed": float(eng.ball.vel.length()),
		"passes_delta": int(gk.stats["passes"]) - before,
	}


static func restart_corner(seed_in: int, short_routine: bool = false) -> Dictionary:
	var eng := _restart_engine(seed_in)
	if short_routine:
		MatchManagerTactics.apply(eng.manager, 0, {"corner": "short"}, "test")
	var flag := Vector2(eng.L, 0.0)
	eng._start_restart("corner", 0, flag)
	var taker: MatchPlayer = eng.by_id.get(int(eng.restart["taker"]), null)
	if short_routine:
		var runner := _restart_outfield(eng, 0, int(taker.id))
		runner.pos = flag + Vector2(-float(eng.attacking_dir(0)) * 6.0, 0.0)
		runner.target = runner.pos
	var before := int(eng.stats[0].get("crosses", 0))
	eng._execute_restart()
	return {
		"kind": str(eng.restart["kick"]["kind"]),
		"routine": str(eng.restart["kick"].get("routine", "")),
		"crosses_delta": int(eng.stats[0].get("crosses", 0)) - before,
	}


static func restart_penalty(seed_in: int) -> Dictionary:
	var eng := _restart_engine(seed_in)
	eng._start_restart("penalty", 0, eng.penalty_spot_pos(0))
	eng._execute_restart()
	return {
		"kind": str(eng.restart["kick"]["kind"]),
		"announced": _event_count(eng, "penalty_taken") > 0,
		"phase": str(eng.phase),
	}


static func _restart_engine(seed_in: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	return eng


static func _restart_outfield(eng: MatchEngine, team: int, skip_id: int = -1) -> MatchPlayer:
	for p in eng.players:
		if p.team == team and not p.is_gk and not p.sent_off and p.id != skip_id:
			return p
	return null


static func dugout_choose(seed_in: int, minute: float, score: Array, team: int,
		trigger: String, levers: Array, risk: float = -1.0) -> Dictionary:
	var eng := _dugout_engine(seed_in, minute, score)
	eng.manager.profiles[team]["levers"] = levers.duplicate()
	if risk >= 0.0:
		eng.manager.profiles[team]["risk"] = risk
	return MatchManagerTactics.choose(eng.manager, team, trigger)


static func dugout_card(seed_in: int, minute: float, team: int, red: bool) -> Dictionary:
	var eng := _dugout_engine(seed_in, minute, [0, 0])
	var before := int(eng.manager.changes[team])
	eng.manager.on_event("card", {"team": team, "red": red})
	var after := int(eng.manager.changes[team])
	var decisions: Array = eng.manager.decisions
	var reason := ""
	if not decisions.is_empty():
		reason = str((decisions[decisions.size() - 1] as Dictionary).get("reason", ""))
	return {"changes_before": before, "changes_after": after, "reason": reason}


static func dugout_poll(seed_in: int, minute: float, score: Array, stamina: float,
		ticks: int, step: float = 120.0) -> Array:
	var eng := _dugout_engine(seed_in, minute, score)
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			p.stamina = stamina
	for _i in range(ticks):
		eng.manager.tick(step)
	var reasons: Array = []
	for row in eng.manager.decisions:
		reasons.append(str((row as Dictionary).get("reason", "")))
	return reasons


static func dugout_snapshot(seed_in: int, other_seed: int, minute: float,
		press_delta: float, reason: String) -> Dictionary:
	var eng := _dugout_engine(seed_in, minute, [0, 0])
	MatchManagerTactics.apply(eng.manager, 0, {"press_delta": press_delta}, reason)
	var snap: Dictionary = eng.manager.to_dict()
	var other := MatchEngine.new(other_seed, "ENG-MUN1", "ENG-MCI1")
	other.verbose = false
	other.from_dict(eng.to_dict())
	var decisions: Array = other.manager.decisions
	return {
		"before": snap,
		"after": other.manager.to_dict(),
		"decisions_equal": str(decisions) == str(eng.manager.decisions),
		"reason": str((decisions[0] as Dictionary).get("reason", ""))
			if not decisions.is_empty() else "",
	}


static func dugout_momentum_pair(seed_in: int, minute: float, score: Array,
		momentum_a: Array, momentum_b: Array, stamina: float) -> Dictionary:
	var a := _dugout_engine(seed_in, minute, score)
	var b := _dugout_engine(seed_in, minute, score)
	a.momentum = momentum_a.duplicate()
	b.momentum = momentum_b.duplicate()
	for eng in [a, b]:
		for p in eng.players:
			if not p.is_gk:
				p.stamina = stamina
		eng.manager.eval_timer = 0.0
		eng.manager.tick(0.0)
	return {
		"decisions_equal": str(a.manager.decisions) == str(b.manager.decisions),
		"tactics_equal": str(a.manager.tactics_for(0).to_dict())
			== str(b.manager.tactics_for(0).to_dict()),
	}


static func _dugout_engine(seed_in: int, minute: float, score: Array) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.clock = minute * 60.0
	for t in range(2):
		eng.score[t] = int(score[t]) if score.size() > t else 0
	return eng


static func _stats_engine(seed_in: int) -> MatchEngine:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


static func _stats_outfield(eng: MatchEngine, team: int) -> MatchPlayer:
	for p in eng.players:
		if p.team == team and not p.is_gk:
			return p
	return null


static func _park_keepers(eng: MatchEngine) -> void:
	for p in eng.players:
		if p.is_gk:
			p.pos = Vector2(52.5, 34.0)
			p.cooldown = 0.0


static func stats_frame_shot(seed_in: int, y: float, z: float,
		planned_goal: bool = false) -> Dictionary:
	var eng := _stats_engine(seed_in)
	_park_keepers(eng)
	var shooter := _stats_outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	var line_x: float = eng.L if goal.x > 1.0 else 0.0
	eng.ball.pos = Vector2(line_x + (0.10 if line_x > 1.0 else -0.10), y)
	eng.ball.z = z
	eng.ball.vz = 0.0
	eng.ball.vel = Vector2(-22.0 if line_x > 1.0 else 22.0, 0.0)
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock
	eng.ball.shot_saved = false
	eng.ball.last_touch_id = shooter.id
	eng.ball.last_touch_team = 0
	eng.ball.planned_goal = planned_goal
	eng._check_rules()
	var facts := {
		"score": int(eng.score[0]) + int(eng.score[1]),
		"woodwork_0": int(eng.stats[0]["woodwork"]),
		"woodwork_1": int(eng.stats[1]["woodwork"]),
		"ball_x": float(eng.ball.pos.x),
		"length": float(eng.L),
		"phase": str(eng.phase),
		"woodwork_events": _event_count(eng, "woodwork"),
		"shooter_goals": int(shooter.stats["goals"]),
		"out_of_play": bool(eng.out_of_play),
	}
	if eng.out_of_play:
		var guard := 0
		while eng.out_of_play and guard < 600:
			eng._update_out(1.0 / 60.0)
			guard += 1
	facts["coasted_phase"] = str(eng.phase)
	return facts


static func stats_interception(seed_in: int, mode: String) -> Dictionary:
	var eng := _stats_engine(seed_in)
	var passer := _stats_outfield(eng, 0)
	var rival := _stats_outfield(eng, 1)
	var mate: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk and p.id != passer.id:
			mate = p
			break
	var claimant := rival
	if mode == "mate":
		claimant = mate
	passer.pos = Vector2(52.0, 34.0)
	eng.ball.owner_id = passer.id
	passer.has_ball = true
	if mode == "clearance":
		eng.clear_ball(passer, Vector2(30.0, 34.0))
	else:
		eng.pass_ball(passer, Vector2(60.0, 34.0))
	if mode == "late":
		eng.clock += MatchStats.INTERCEPTION_WINDOW + 1.0
	eng._claim_ball(claimant)
	return {
		"claimant_interceptions": int(claimant.stats["interceptions"]),
		"side_interceptions": int(eng.stats[claimant.team]["interceptions"]),
		"passer_passes_ok": int(passer.stats["passes_ok"]),
		"owner_is_claimant": int(eng.ball.owner_id) == int(claimant.id),
		"passer_dispossessions": int(passer.stats["dispossessions"]),
		"claimant_dispossessions": int(claimant.stats["dispossessions"]),
	}


static func stats_tackle(seed_in: int) -> Dictionary:
	var eng := _stats_engine(seed_in)
	var defender := _stats_outfield(eng, 1)
	var carrier := _stats_outfield(eng, 0)
	defender.pos = Vector2(52.0, 34.0)
	defender.facing = Vector2.RIGHT
	carrier.pos = Vector2(52.6, 34.0)
	defender.attr["def"] = 100
	carrier.attr["dri"] = 1
	var won := 0
	var errors: Array = []
	for i in range(40):
		carrier.has_ball = true
		eng.ball.owner_id = carrier.id
		defender.cooldown = 0.0
		var tackles_before: int = int(defender.stats["tackles"])
		var stripped_before: int = int(carrier.stats["dispossessions"])
		eng._attempt_tackle(defender, carrier)
		var tackles_after: int = int(defender.stats["tackles"])
		var stripped_after: int = int(carrier.stats["dispossessions"])
		if tackles_after > tackles_before:
			won += 1
			if tackles_after != tackles_before + 1:
				errors.append("a won tackle counted twice")
			if stripped_after != stripped_before + 1:
				errors.append("a won tackle did not count one dispossession on the carrier (loop %d)" % i)
			if bool(carrier.has_ball):
				errors.append("a won tackle left the carrier with the ball")
		elif stripped_after != stripped_before:
			errors.append("a failed tackle or foul counted a dispossession (loop %d)" % i)
	return {
		"won": won,
		"errors": errors,
		"defender_tackles": int(defender.stats["tackles"]),
	}


static func stats_dispossessions_snapshot(seed_in: int) -> Dictionary:
	var eng := _stats_engine(seed_in)
	var carrier := _stats_outfield(eng, 0)
	carrier.stats["dispossessions"] = 3
	var copy := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	copy.from_dict(eng.to_dict())
	var restored = copy.by_id.get(carrier.id, null)
	if restored == null:
		return {"found": false, "dispossessions": -1}
	return {"found": true, "dispossessions": int(restored.stats.get("dispossessions", -1))}


static func stats_momentum(seed_in: int, emits: int, xg: float) -> Dictionary:
	var eng := _stats_engine(seed_in)
	for _i in range(emits):
		eng._emit("shot", "Chance!", 0, null, {"xg": xg})
	var summary: Dictionary = eng.summary()
	var summary_m: Vector2 = summary.get("momentum", Vector2.ZERO)
	return {
		"has_momentum": summary.has("momentum"),
		"summary": summary_m,
		"live": eng.momentum_level(),
	}


static func stats_rating(seed_in: int) -> Dictionary:
	var eng := _stats_engine(seed_in)
	var p := _stats_outfield(eng, 0)
	p.stats["goals"] = 2
	p.stats["shots"] = 3
	p.stats["passes_ok"] = 40
	eng._end_match()
	return {
		"stored": float(p.stats["rating"]),
		"expected": PLSimStats.rating(p.stats),
	}


static func stats_priced_out_chances(seed_in: int, n: int, goal_w: float) -> Dictionary:
	var eng := _stats_engine(seed_in)
	var p := _stats_outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	p.pos = goal + Vector2(-9.0, 0.0)
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(goal.x - 9.0, 4.0)
		elif q.is_gk:
			q.pos = goal + Vector2(-0.6, 0.0)
			q.cooldown = 0.0
	var at_frame := 0
	var inside := 0
	for i in range(n):
		eng.rng.seed = 30000 + i
		eng.shoot_ball(p, 0.0, 0.5, 1.0)
		if eng.ball.planned_goal:
			continue
		var t: float = (goal.x - p.pos.x) / maxf(absf(eng.ball.vel.x), 0.1)
		var y_at: float = p.pos.y + eng.ball.vel.y * t
		var dy: float = absf(y_at - goal.y)
		if dy <= goal_w * 0.5:
			inside += 1
		elif dy <= goal_w * 0.5 + MatchStats.FRAME_R:
			at_frame += 1
	return {"at_frame": at_frame, "inside": inside, "n": n}


static func stats_forced_goal(seed_in: int) -> Dictionary:
	var eng := _stats_engine(seed_in)
	var p := _stats_outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	p.pos = goal + Vector2(-9.0, 0.0)
	eng.shoot_ball(p, 0.0, 0.5, 1.0, "shot", true)
	return {
		"planned_goal": bool(eng.ball.planned_goal),
		"shot_branch": str(eng.ball.shot_branch),
		"shot_save_p": float(eng.ball.shot_save_p),
		"shooter_state": str(p.state),
		"shot_team": int(eng.ball.shot_team),
		"shooter_team": int(p.team),
	}


static func pitch_restart_positions(seed_in: int) -> Dictionary:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng._start_restart("penalty", 0, Vector2.ZERO)
	var penalty_x: float = Vector2(eng.restart["pos"]).x
	eng.phase = "play"
	eng._start_restart("goal_kick", 1, Vector2.ZERO)
	return {"penalty_x": penalty_x, "goal_kick_x": Vector2(eng.restart["pos"]).x}


static func _pitch_engine(seed_in: int) -> MatchEngine:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.possession_team = 0
	return eng


static func _walk_reach(eng: MatchEngine, p: MatchPlayer) -> float:
	var bp: Vector2 = eng.ball.pos
	var bv: Vector2 = eng.ball.vel
	var spd: float = Attrs.max_speed(p) * (0.72 + 0.28 * p.stamina)
	var t := 0.0
	while t < 3.6:
		if p.pos.distance_to(bp) <= spd * t + 1.35:
			return t
		bp += bv * 0.12
		var dec: float = 0.95 + 0.055 * bv.length()
		bv = bv.move_toward(Vector2.ZERO, dec * 0.12)
		t += 0.12
	return 9.0


static func _walk_intercept(eng: MatchEngine, p: MatchPlayer) -> Vector2:
	var bp: Vector2 = eng.ball.pos
	var bv: Vector2 = eng.ball.vel
	var spd: float = Attrs.max_speed(p) * (0.72 + 0.28 * p.stamina)
	var t := 0.0
	var last := bp
	while t < 3.6:
		last = bp
		if p.pos.distance_to(bp) <= spd * t + 1.35:
			return bp
		bp += bv * 0.12
		var dec: float = 0.95 + 0.055 * bv.length()
		bv = bv.move_toward(Vector2.ZERO, dec * 0.12)
		t += 0.12
	return last


static func pitch_in_flight_queries() -> Dictionary:
	var eng := _pitch_engine(31)
	eng.ball.pos = eng.to_world(0, Vector2(0.55, 0.5))
	eng.ball.vel = Vector2(12.0, 2.5)
	eng.ball.owner_id = -1
	var pq := PitchQueries.new(eng)
	var path: Dictionary = pq.ball_trajectory()
	var rows: Array = []
	for p in eng.players:
		if p.sent_off:
			continue
		rows.append({
			"key": str(p.key),
			"shared_reach": pq.reach_time_on(p, path),
			"walk_reach": _walk_reach(eng, p),
			"shared_intercept": pq.intercept_on(p, path),
			"walk_intercept": _walk_intercept(eng, p),
			"wrapper_reach": pq.ball_reach_time(p),
			"wrapper_intercept": pq.intercept_point(p),
		})
	return {"path_points": (path["points"] as PackedVector2Array).size(), "rows": rows}


static func pitch_ball_queries(seed_in: int, index: int, offset: Vector2) -> Dictionary:
	var eng := _pitch_engine(seed_in)
	var pq := PitchQueries.new(eng)
	var p: MatchPlayer = eng.players[index]
	eng.ball.pos = p.pos + offset
	eng.ball.vel = Vector2.ZERO
	var path: Dictionary = pq.ball_trajectory()
	return {
		"key": str(p.key),
		"reach_time": pq.reach_time_on(p, path),
		"unreachable": PitchQueries.UNREACHABLE,
		"intercept": pq.intercept_on(p, path),
		"ball_pos": eng.ball.pos,
	}


static func pitch_defensive_line_deepest(seed_in: int) -> Dictionary:
	var eng := _pitch_engine(seed_in)
	var pq := PitchQueries.new(eng)
	var rows: Array = []
	for t in range(2):
		var deepest: MatchPlayer = null
		var deepest_ax := 1.0e9
		for p in eng.players:
			if p.team != t or p.sent_off or p.is_gk or not AttrRoles.is_defender(p.role):
				continue
			var ax: float = eng.attacking_x(t, p.pos)
			if ax < deepest_ax:
				deepest_ax = ax
				deepest = p
		rows.append({
			"team": t,
			"found": deepest != null,
			"line": pq.defensive_line(t),
			"deepest": deepest.pos if deepest != null else Vector2.ZERO,
		})
	return {"rows": rows}


static func pitch_defensive_line_shared(seed_in: int) -> Dictionary:
	var eng := _pitch_engine(seed_in)
	var pq := PitchQueries.new(eng)
	var shared := {}
	var rows: Array = []
	for p in eng.players:
		if p.team != 0 or p.sent_off or p.is_gk or not AttrRoles.is_defender(p.role):
			continue
		if not shared.has(p.team):
			shared[p.team] = pq.defensive_line(p.team)
		rows.append({
			"key": str(p.key),
			"shared": shared[p.team],
			"read": pq.defensive_line(p.team),
		})
	return {"rows": rows}


static func pitch_defensive_line_moves(seed_in: int) -> Dictionary:
	var eng := _pitch_engine(seed_in)
	var pq := PitchQueries.new(eng)
	var before: Vector2 = pq.defensive_line(1)
	var backs: Array = []
	for p in eng.players:
		if p.team == 1 and not p.sent_off and not p.is_gk and AttrRoles.is_defender(p.role):
			backs.append(p)
	var facts := {"back_count": backs.size(), "before": before,
		"after": before, "deepest_pos": before}
	if backs.is_empty():
		return facts
	var spot: Vector2 = eng.to_world(1, Vector2(0.30, 0.5))
	for i in backs.size():
		backs[i].pos = spot + Vector2(0.0, 3.0 * float(i))
	backs[0].pos = eng.to_world(1, Vector2(0.22, 0.5))
	facts["after"] = pq.defensive_line(1)
	facts["deepest_pos"] = backs[0].pos
	return facts


static func pitch_seeded_reproducible(seed_in: int) -> Dictionary:
	var a := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	var b := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	var seen: Array = []
	var after_play := 0
	for _i in 140:
		if a.phase == "half_time":
			a.begin_second_half()
			b.begin_second_half()
		a.tick()
		b.tick()
		if not seen.has(a.phase):
			seen.append(a.phase)
		if seen.has("play"):
			after_play += 1
			if after_play >= 36:
				break
	var positions_match := true
	for i in a.players.size():
		if a.players[i].pos != b.players[i].pos:
			positions_match = false
	return {
		"saw_play": seen.has("play"),
		"positions_match": positions_match,
		"ball_match": a.ball.pos == b.ball.pos,
		"score_match": a.score == b.score,
	}


static func _stamina_spot(eng: MatchEngine, p: MatchPlayer, frac: float) -> Vector2:
	return eng.to_world(p.team, Vector2(eng.L * frac, eng.W * 0.5))


static func stamina_exertion_facts(seed_in: int) -> Dictionary:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	var jogger: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and p.is_gk:
			jogger = p
			break
	var runner: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			runner = p
			break
	if jogger == null or runner == null:
		return {"found": false, "keeper": jogger != null, "runner": runner != null}
	var left := _stamina_spot(eng, runner, 0.15)
	var right := _stamina_spot(eng, runner, 0.85)
	runner.target = right
	for _i in range(2400):
		if runner.pos.distance_to(runner.target) < 4.0:
			runner.target = left if runner.target.is_equal_approx(right) else right
		jogger.target = jogger.base
		eng._move_players(1.0 / 60.0)
	return {
		"found": true,
		"keeper_stamina": float(jogger.stamina),
		"runner_stamina": float(runner.stamina),
	}


static func stamina_carried_start(seed_in: int, club: String, away: String,
		player_id: String, condition: float) -> Dictionary:
	var eng := MatchEngine.new(seed_in, club, away, Callable(),
		{"stamina": {player_id: condition}})
	eng.verbose = false
	for p in eng.players:
		if str(p.key) == player_id:
			return {"found": true, "stamina": float(p.stamina)}
	return {"found": false, "stamina": -1.0}


static func stamina_substitute_entry(seed_in: int, condition: float) -> Dictionary:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.restart = {}
	var off: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			off = p
			break
	if off == null:
		return {"bench": false, "off_removed": false, "entered": false, "stamina": -1.0}
	var bench_data: Array = eng.teams[0]["data"]["bench"]
	var squad_now := {}
	for p in eng.players:
		squad_now[str(p.name)] = true
	var candidate := {}
	for b in bench_data:
		if not squad_now.has(str(b.get("name", ""))):
			candidate = b
			break
	if candidate.is_empty():
		return {"bench": false, "off_removed": false, "entered": false, "stamina": -1.0}
	eng.bench_rules["stamina"] = {str(candidate["id"]): condition}
	eng._bring_on(0, off, false, false, {"reason": "test"})
	var off_removed := not eng.players.has(off)
	var brought: MatchPlayer = null
	for p in eng.players:
		if str(p.key) == str(candidate["id"]):
			brought = p
	return {
		"bench": true,
		"off_removed": off_removed,
		"entered": brought != null,
		"stamina": float(brought.stamina) if brought != null else -1.0,
	}


static func stamina_half_time_cap(seed_in: int, start_stamina: float) -> Dictionary:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "half_time"
	eng.half = 1
	for p in eng.players:
		p.stamina = start_stamina
	eng.begin_second_half()
	var low := 2.0
	var high := -1.0
	for p in eng.players:
		low = minf(low, float(p.stamina))
		high = maxf(high, float(p.stamina))
	return {"low": low, "high": high}


static func stamina_most_tired(seed_in: int) -> Dictionary:
	var eng := _engine(seed_in, "ENG-MUN1", "ENG-MCI1")
	var tired: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk and not p.sent_off:
			p.stamina = 0.9
			if tired == null:
				tired = p
	if tired == null:
		return {"found": false, "picked_id": -1, "tired_id": -1}
	tired.stamina = 0.40
	var picked: MatchPlayer = eng._most_tired_outfield(0)
	return {
		"found": true,
		"picked_id": int(picked.id) if picked != null else -1,
		"tired_id": int(tired.id),
	}


static func stamina_watched_carry(seed_in: int, home: String, away: String,
		ticks: int) -> Dictionary:
	var eng := _engine(seed_in, home, away)
	for _i in range(ticks):
		eng.tick()
	var tired: MatchPlayer = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			tired = p
			break
	if tired == null:
		return {"found": false}
	SeasonCondition.apply_engine(eng)
	return {
		"found": true,
		"end_stamina": float(tired.stamina),
		"condition": float(SeasonCondition.read(str(tired.key))),
	}


static func stamina_seeded_bounds(seed_in: int, carried: Dictionary,
		ticks: int) -> Dictionary:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1", Callable(),
		{"stamina": carried})
	eng.verbose = false
	var low := 1.0
	var high := 0.0
	for _tick in range(ticks):
		eng.tick()
		for p in eng.players:
			if p.sent_off:
				continue
			low = minf(low, float(p.stamina))
			high = maxf(high, float(p.stamina))
	return {"low": low, "high": high}


static func contact_tackle_run(seed_start: int, tries: int,
		in_box_mode: String = "") -> Dictionary:
	var clean := 0
	var loose := 0
	var misses := 0
	var errors: Array = []
	for i in range(tries):
		var eng := _contact_engine(seed_start + i)
		var carrier := _stats_outfield(eng, 0)
		var d := _stats_outfield(eng, 1)
		carrier.attr["dri"] = 1
		d.attr["def"] = 100
		var spot := Vector2(60.0, 34.0)
		if in_box_mode == "defending":
			spot = eng.own_goal_pos(1) + Vector2(float(eng.attacking_dir(1)) * 4.0, 0.0)
		carrier.pos = spot
		carrier.target = spot
		carrier.vel = Vector2.ZERO
		carrier.has_ball = true
		carrier.cooldown = 0.0
		d.pos = spot - Vector2(float(eng.attacking_dir(1)) * 0.7, 0.0)
		d.target = d.pos
		d.vel = Vector2.ZERO
		d.facing = Vector2(float(eng.attacking_dir(1)), 0.0)
		d.cooldown = 0.0
		eng.ball.pos = spot
		eng.ball.owner_id = carrier.id
		eng.ball.vel = Vector2.ZERO
		eng.ball.shot_team = -1
		var t0: int = int(d.stats["tackles"])
		var disp0: int = int(carrier.stats["dispossessions"])
		var f0: int = int(eng.stats[1]["fouls"])
		eng._attempt_tackle(d, carrier)
		var won: bool = int(d.stats["tackles"]) > t0
		if won:
			if int(carrier.stats["dispossessions"]) != disp0 + 1:
				errors.append("a won tackle did not count one dispossession")
			if carrier.cooldown < MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001:
				errors.append("the beaten carrier lockout was under 0.95 s")
			if int(eng.ball.owner_id) == int(d.id):
				clean += 1
				if d.cooldown > 0.001:
					errors.append("a clean win gave the tackler a lockout")
				if absf(d.action_t - MatchContact.CLEAN_ACTION_TIME) > 0.001:
					errors.append("a clean win did not set 0.25 s action time")
			else:
				loose += 1
				var speed: float = eng.ball.vel.length()
				var away: Vector2 = (d.pos - carrier.pos).normalized()
				if absf(d.cooldown - MatchContact.KNOCK_LOOSE_LOCKOUT) > 0.001:
					errors.append("a knock-loose tackler lockout was not 0.28 s")
				if speed < MatchContact.KNOCK_SPEED_MIN - 0.001 \
						or speed > MatchContact.KNOCK_SPEED_MAX + 0.001:
					errors.append("a knock-loose speed left 4.5 to 7.0 m/s")
				if eng.ball.vel.normalized().dot(away) < -0.001:
					errors.append("a knock-loose went back through the carrier")
				if absf(eng.ball.z) > 0.001 or absf(eng.ball.vz) > 0.001:
					errors.append("a knock-loose left the ground")
				if in_box_mode == "defending" and eng.in_penalty_box(d.pos, d.team):
					var own_away: Vector2 = d.pos - eng.own_goal_pos(d.team)
					if eng.ball.vel.normalized().dot(own_away.normalized()) < -0.001:
						errors.append("a knock-loose in the defending box went toward goal")
		elif int(eng.stats[1]["fouls"]) == f0:
			misses += 1
			if absf(d.cooldown - MatchContact.MISSED_TACKLE_LOCKOUT) > 0.001:
				errors.append("a missed tackle lockout was not 0.75 s")
	return {"clean": clean, "loose": loose, "misses": misses, "errors": errors}


static func contact_tackle_lockout(seed_start: int, tries: int = 400) -> Dictionary:
	var found := false
	var carrier = null
	var d = null
	var eng: MatchEngine = null
	var lockout := 0.0
	for i in range(tries):
		eng = _contact_engine(seed_start + i)
		carrier = _stats_outfield(eng, 0)
		d = _stats_outfield(eng, 1)
		carrier.attr["dri"] = 1
		d.attr["def"] = 100
		carrier.pos = Vector2(60.0, 34.0)
		carrier.target = carrier.pos
		carrier.vel = Vector2.ZERO
		carrier.has_ball = true
		carrier.cooldown = 0.0
		d.pos = Vector2(59.3, 34.0)
		d.target = d.pos
		d.vel = Vector2.ZERO
		d.facing = Vector2.RIGHT
		d.cooldown = 0.0
		eng.ball.pos = carrier.pos
		eng.ball.owner_id = carrier.id
		eng.ball.vel = Vector2.ZERO
		for p in eng.players:
			if p != d and p != carrier:
				p.sent_off = true
		eng._attempt_tackle(d, carrier)
		if int(eng.ball.owner_id) != int(carrier.id) and int(d.stats["tackles"]) > 0:
			found = true
			lockout = float(carrier.cooldown)
			break
	if not found:
		return {"found": false}
	for p in eng.players:
		if p != d and p != carrier:
			p.pos = Vector2(10.0, 10.0)
	eng.ball.owner_id = -1
	eng.ball.pos = carrier.pos
	eng.ball.vel = Vector2(4.0, 0.0)
	d.pos = Vector2(90.0, 34.0)
	eng._try_loose_control(false)
	var claimed_on_pickup: bool = int(eng.ball.owner_id) == int(carrier.id)
	carrier.cooldown = 0.0
	d.has_ball = true
	eng.ball.owner_id = d.id
	eng.ball.pos = d.pos
	carrier.pos = d.pos + Vector2(0.8, 0.0)
	carrier.cooldown = lockout
	eng._settle_possession(1.0 / 60.0)
	var takeback: bool = int(eng.ball.owner_id) == int(carrier.id)
	return {
		"found": true,
		"carrier_lockout": lockout,
		"claimed_during_window": claimed_on_pickup,
		"tackled_back_during_window": takeback,
	}


static func contact_duel_run(seed_start: int, tries: int) -> Dictionary:
	var fouls := 0
	var clears := 0
	var errors: Array = []
	for i in range(tries):
		var eng := _contact_engine(seed_start + i)
		var a := _stats_outfield(eng, 0)
		var b := _stats_outfield(eng, 1)
		for p in eng.players:
			if p != a and p != b:
				p.pos = Vector2(10.0, 10.0)
		var spot := Vector2(60.0, 34.0)
		a.pos = spot
		b.pos = spot + Vector2(1.0, 0.0)
		a.vel = Vector2.ZERO
		b.vel = Vector2.ZERO
		eng.ball.pos = spot
		eng.ball.owner_id = a.id
		eng.ball.vel = Vector2.ZERO
		eng.clock = 50.0
		eng._note_touch(a)
		eng.clock = 50.1
		eng._note_touch(b)
		eng.clock = 53.1
		eng._note_touch(a)
		eng.clock = 53.2
		var tackles0: Array = [int(eng.stats[0]["tackles"]), int(eng.stats[1]["tackles"])]
		var fouls0: Array = [int(eng.stats[0]["fouls"]), int(eng.stats[1]["fouls"])]
		var disps0: Array = [int(a.stats["dispossessions"]), int(b.stats["dispossessions"])]
		eng._tick_duel()
		var stats_same: bool = tackles0 == [int(eng.stats[0]["tackles"]), int(eng.stats[1]["tackles"])] \
			and fouls0 == [int(eng.stats[0]["fouls"]), int(eng.stats[1]["fouls"])] \
			and disps0 == [int(a.stats["dispossessions"]), int(b.stats["dispossessions"])]
		if eng.phase == "restart":
			fouls += 1
			if int(eng.stats[0]["tackles"]) != int(tackles0[0]) \
					or int(eng.stats[1]["tackles"]) != int(tackles0[1]):
				errors.append("a backstop foul counted a tackle")
			if int(a.stats["dispossessions"]) != int(disps0[0]) \
					or int(b.stats["dispossessions"]) != int(disps0[1]):
				errors.append("a backstop foul counted a dispossession")
			if int(eng.stats[0]["fouls"]) + int(eng.stats[1]["fouls"]) == int(fouls0[0]) + int(fouls0[1]):
				errors.append("a backstop foul did not record a foul")
		else:
			clears += 1
			var speed: float = eng.ball.vel.length()
			if int(eng.ball.owner_id) >= 0:
				errors.append("a forced clearance left an owner")
			if speed < MatchContact.DUEL_CLEAR_SPEED_MIN - 0.001 \
					or speed > MatchContact.DUEL_CLEAR_SPEED_MAX + 0.001:
				errors.append("a forced clearance speed left 8.0 to 11.5 m/s")
			if eng.ball.vz < MatchContact.DUEL_CLEAR_VZ_MIN - 0.001 \
					or eng.ball.vz > MatchContact.DUEL_CLEAR_VZ_MAX + 0.001:
				errors.append("a forced clearance vz left 0.8 to 1.8")
			if absf(eng.ball.z - MatchContact.DUEL_CLEAR_Z) > 0.001:
				errors.append("a forced clearance z was not 0.2")
			if a.cooldown < MatchContact.DUEL_CLEAR_LOCKOUT - 0.001 \
					or b.cooldown < MatchContact.DUEL_CLEAR_LOCKOUT - 0.001:
				errors.append("a forced clearance did not lock both players out for 0.85 s")
			if not stats_same:
				errors.append("a forced clearance moved tackle or foul counters")
		if not bool(eng.duel_state.is_empty()):
			errors.append("the duel state survived its backstop resolution")
	return {"fouls": fouls, "clears": clears, "errors": errors}


static func contact_duel_state(seed_in: int, mode: String) -> Dictionary:
	var eng := _contact_engine(seed_in)
	var a := _stats_outfield(eng, 0)
	var b := _stats_outfield(eng, 1)
	var third = null
	for p in eng.players:
		if p.team == 1 and not p.is_gk and p.id != b.id:
			third = p
			break
	for p in eng.players:
		if p != a and p != b:
			p.pos = Vector2(10.0, 10.0)
	a.pos = Vector2(60.0, 34.0)
	b.pos = Vector2(61.0, 34.0)
	eng.ball.pos = Vector2(60.5, 34.0)
	eng.ball.owner_id = a.id
	eng.clock = 40.0
	eng._note_touch(a)
	eng.clock = 40.2
	eng._note_touch(b)
	var started: Dictionary = eng.duel_state.duplicate(true)
	if mode == "snapshot":
		eng.clock = 43.3
		eng._note_touch(a)
		started = eng.duel_state.duplicate(true)
		var copy := _contact_engine(seed_in + 99)
		copy.from_dict(eng.to_dict())
		var restored: Dictionary = copy.duel_state.duplicate(true)
		copy.clock = 43.4
		copy._tick_duel()
		return {
			"same": str(restored) == str(started),
			"resolved": copy.duel_state.is_empty(),
			"started": started,
		}
	if mode == "separation":
		b.pos = Vector2(66.0, 34.0)
		eng._tick_duel()
		return {"empty": eng.duel_state.is_empty(), "resolved": str(eng.restart.get("type", ""))}
	if mode == "hold":
		eng.clock = 40.4
		eng._note_touch(a)
		eng.clock = 41.8
		var fouls0: int = int(eng.stats[0]["fouls"]) + int(eng.stats[1]["fouls"])
		eng._tick_duel()
		return {"empty": eng.duel_state.is_empty(),
			"restart": str(eng.restart.get("type", "")),
			"owner_kept": int(eng.ball.owner_id) == int(a.id),
			"fouls_same": int(eng.stats[0]["fouls"]) + int(eng.stats[1]["fouls"]) == fouls0,
			"locked": a.cooldown >= MatchContact.DUEL_CLEAR_LOCKOUT - 0.001,
			"speed": float(eng.ball.vel.length())}
	if mode == "third":
		if third == null:
			return {"pair_changed": false, "complete": false}
		third.pos = Vector2(80.0, 34.0)
		eng._note_touch(third)
		return {"pair_changed": int(eng.duel_state.get("a", -1)) == int(third.id),
			"complete": int(eng.duel_state.get("b", -1)) >= 0}
	if mode == "ceiling":
		eng.duel_state["transfers"] = 1
		eng.ball.owner_id = -1
		eng.ball.pos = Vector2(60.5, 34.0)
		eng.clock = 43.8
		eng._tick_duel()
		return {"resolved": eng.duel_state.is_empty(),
			"speed": float(eng.ball.vel.length()),
			"locked": a.cooldown >= MatchContact.DUEL_CLEAR_LOCKOUT - 0.001
				and b.cooldown >= MatchContact.DUEL_CLEAR_LOCKOUT - 0.001}
	if mode == "pressure_receipt":
		var carrier := a
		var opponent := b
		carrier.pos = Vector2(60.0, 34.0)
		opponent.pos = carrier.pos + Vector2(1.0, 0.0)
		eng.ball.pos = carrier.pos
		eng.ball.owner_id = carrier.id
		eng.live_style[0]["tempo"] = 0.1
		eng.clock = 100.0
		var pressure: float = eng.pressure_on(carrier)
		eng.brain.on_ball.hold_after_receive(carrier)
		var capped: float = float(eng.brain.on_ball.decide_cd[carrier.id]) - eng.clock
		opponent.pos = carrier.pos + Vector2(10.0, 0.0)
		eng.clock = 200.0
		eng.brain.on_ball.hold_after_receive(carrier)
		var open_wait: float = float(eng.brain.on_ball.decide_cd[carrier.id]) - eng.clock
		opponent.pos = carrier.pos + Vector2(1.0, 0.0)
		eng.clock = 200.3
		var early: bool = eng.brain.on_ball._due(carrier)
		eng.clock = 200.36
		var late: bool = eng.brain.on_ball._due(carrier)
		return {"pressure": pressure, "capped": capped, "open": open_wait,
			"early": early, "late": late}
	if mode == "recovery_refill":
		for i in range(400):
			if i > 0:
				eng = _contact_engine(seed_in + i)
				a = _stats_outfield(eng, 0)
				b = _stats_outfield(eng, 1)
			a.attr["dri"] = 1
			b.attr["def"] = 100
			for p in eng.players:
				if p != a and p != b:
					p.sent_off = true
			a.pos = Vector2(60.0, 34.0)
			b.pos = Vector2(59.3, 34.0)
			b.facing = Vector2(float(eng.attacking_dir(1)), 0.0)
			eng.ball.owner_id = a.id
			eng.ball.pos = a.pos
			a.has_ball = true
			a.cooldown = 0.0
			b.cooldown = 0.0
			eng._attempt_tackle(b, a)
			if int(b.stats["tackles"]) > 0:
				break
		var lock: float = float(a.cooldown)
		var breaches0: int = int(eng.recovery_breaches)
		eng._note_touch(a)
		var note_breached: bool = int(eng.recovery_breaches) > breaches0
		b.pos = Vector2(90.0, 34.0)
		eng.ball.owner_id = -1
		eng.ball.pos = a.pos
		eng.ball.vel = Vector2(4.0, 0.0)
		eng._try_loose_control(false)
		var claimed: bool = int(eng.ball.owner_id) == int(a.id)
		b.has_ball = true
		eng.ball.owner_id = b.id
		eng.ball.pos = b.pos
		a.pos = b.pos + Vector2(0.8, 0.0)
		a.cooldown = lock
		eng._attempt_tackle(a, b)
		var tackle_breached: bool = int(eng.recovery_breaches) > breaches0 + int(note_breached)
		return {"won": int(b.stats["tackles"]) > 0, "lockout": lock,
			"note_breached": note_breached, "claimed": claimed,
			"tackle_breached": tackle_breached}
	return {}
