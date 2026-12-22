extends GdToolsTest


var CACHE_DIR := TestScratch.dir("cache_test_engine_rules")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _eng(seed_in: int = 31) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng

func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null

func _outfielders(eng, t: int) -> Array:
	var found: Array = []
	for p in eng.players:
		if p.team == t and not p.is_gk:
			found.append(p)
	return found

func _park(eng) -> void:
	for p in eng.players:
		p.pos = Vector2(96.0, 6.0)
		p.cooldown = 1.0
		p.sent_off = false
		p.offside_flag = false
		p.has_ball = false

func _events(eng, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			n += 1
	return n

func _park_keepers_off_the_line(eng) -> void:
	for p in eng.players:
		if p.is_gk:
			p.pos = Vector2(52.5, 34.0)
			p.cooldown = 0.0


func _coast(eng) -> void:
	var guard := 0
	while eng.out_of_play and guard < 600:
		eng._update_out(1.0 / 60.0)
		guard += 1


func test_ball_over_the_line_between_the_posts_is_a_goal() -> void:
	var eng := _eng(41)
	_park_keepers_off_the_line(eng)
	var scorer = _outfield(eng, 0)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.4
	eng.ball.vz = 0.0
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng.ball.planned_goal = true
	eng._check_rules()
	assert_eq(eng.score[0], 1, "a ball over the line between the posts was not a goal")
	assert_eq(eng.phase, "goal", "the goal did not stop play")
	assert_eq(int(scorer.stats["goals"]), 1, "the scorer was not credited with the goal")
	assert_gte(_events(eng, "goal"), 1, "the goal produced no commentary")
	assert_eq(str(eng.last_goal["scorer"]), scorer.name, "the goal was credited to the wrong player")

func test_ball_over_the_line_outside_the_posts_earns_a_restart() -> void:
	var eng := _eng(42)
	_park_keepers_off_the_line(eng)
	eng.ball.pos = Vector2(eng.L, 5.0)
	eng.ball.z = 0.4
	eng.ball.last_touch_team = 0
	eng.ball.last_touch_id = -1
	var before: int = eng.score[0] + eng.score[1]
	eng._check_rules()
	assert_eq(eng.score[0] + eng.score[1], before, "a ball wide of the posts was given as a goal")
	assert_true(eng.out_of_play, "a ball out of play was not marked out")
	assert_eq(eng.phase, "play", "the out did not coast before the restart")
	_coast(eng)
	assert_eq(eng.phase, "restart", "a ball out of play did not stop play")
	assert_eq(str(eng.restart["type"]), "goal_kick", "a shot wide of the posts did not earn a goal kick")
	assert_eq(int(eng.restart["team"]), 1, "the goal kick went to the wrong side")

func test_last_touch_by_the_defender_earns_a_corner() -> void:
	var eng := _eng(43)
	_park_keepers_off_the_line(eng)
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 60.0)
	eng.ball.z = 0.4
	eng.ball.last_touch_team = 1
	eng.ball.last_touch_id = defender.id
	eng._check_rules()
	_coast(eng)
	assert_eq(str(eng.restart["type"]), "corner", "a defender's last touch over his own line is not a corner")
	assert_eq(int(eng.restart["team"]), 0, "the corner went to the wrong side")
	assert_gte(int(eng.stats[0]["corners"]), 1, "the corner was not counted")

func test_carrying_the_ball_over_the_line_scores_a_walk_in() -> void:
	var eng := _eng(44)
	_park_keepers_off_the_line(eng)
	var carrier = _outfield(eng, 0)
	carrier.pos = Vector2(eng.L, 34.0)
	eng.ball.owner_id = carrier.id
	eng.ball.pos = carrier.pos
	eng.ball.last_touch_id = carrier.id
	eng.ball.last_touch_team = 0
	eng.ball.z = 0.2
	var shots: int = int(eng.stats[0]["shots"])
	eng._check_rules()
	assert_eq(eng.score[0], 1, "a walked-in ball was not given")
	assert_eq(int(eng.stats[0]["shots"]), shots + 1, "the walk-in was not recorded as a shot")
	assert_gte(float(eng.stats[0]["xg"]), 0.85, "the walk-in carried no expected goal")

func test_defender_putting_it_in_his_own_net_is_an_own_goal() -> void:
	var eng := _eng(45)
	_park_keepers_off_the_line(eng)
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.3
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	eng._check_rules()
	assert_eq(eng.score[0], 1, "an own goal did not go to the other side")
	assert_true(bool(eng.last_goal["own_goal"]), "the own goal was credited as a normal goal")
	assert_eq(int(eng.stats[1]["goals"]), 0, "the conceding side was credited with the goal")


func _goal_for(eng, team: int) -> void:
	_park_keepers_off_the_line(eng)
	eng.phase = "play"
	eng.restart = {}
	var scorer = _outfield(eng, team)
	var goal: Vector2 = eng.target_goal_pos(team)
	eng.ball.pos = Vector2(goal.x, 34.0)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.4
	eng.ball.vz = 0.0
	eng.ball.owner_id = -1
	eng.ball.shot_team = team
	eng.ball.shot_time = eng.clock
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = team
	eng.ball.planned_goal = true
	eng._check_rules()

func test_the_whistle_sheet_lists_every_goal_in_order() -> void:
	var eng := _eng(70)
	eng.clock = 660.0
	_goal_for(eng, 0)
	assert_eq(eng.goal_sheet.size(), 1, "the goal never reached the whistle sheet")
	assert_eq(int(eng.goal_sheet[0]["team"]), 0, "the first goal went to the wrong side")
	assert_eq(int(eng.goal_sheet[0]["minute"]), 11, "the first goal's minute was not read")
	eng.clock = 2400.0
	_goal_for(eng, 1)
	assert_eq(eng.goal_sheet.size(), 2, "the sheet did not keep both goals")
	assert_eq(int(eng.goal_sheet[0]["team"]), 0, "the sheet reordered the goals")
	assert_eq(int(eng.goal_sheet[1]["team"]), 1, "the second goal went to the wrong side")
	assert_eq(int(eng.goal_sheet[1]["minute"]), 40, "the second goal's minute was not read")

func test_an_own_goal_lands_in_the_other_side_of_the_sheet() -> void:
	var eng := _eng(71)
	_park_keepers_off_the_line(eng)
	var defender = _outfield(eng, 1)
	var goal: Vector2 = eng.target_goal_pos(0)
	eng.ball.pos = Vector2(goal.x, 34.0)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.3
	eng.ball.owner_id = -1
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	eng._check_rules()
	assert_eq(eng.goal_sheet.size(), 1, "the own goal never reached the whistle sheet")
	assert_eq(int(eng.goal_sheet[0]["team"]), 0, "the own goal was credited to the wrong side")
	assert_true(bool(eng.goal_sheet[0]["own_goal"]), "the sheet dropped the own-goal mark")
	assert_eq(str(eng.goal_sheet[0]["scorer"]), defender.name, "the sheet named the wrong player")

func test_the_whistle_sheet_survives_a_snapshot() -> void:
	var eng := _eng(72)
	eng.clock = 900.0
	_goal_for(eng, 0)
	var other := MatchEngine.new(72)
	other.from_dict(eng.to_dict())
	assert_eq(other.goal_sheet.size(), 1, "the snapshot lost the goal sheet")
	assert_eq(str(other.goal_sheet[0]["scorer"]), str(eng.goal_sheet[0]["scorer"]), "the snapshot renamed the scorer")
	assert_eq(int(other.goal_sheet[0]["minute"]), 15, "the snapshot lost the goal's minute")

func test_the_snapshot_round_trips_the_whole_match() -> void:
	var eng := _eng(74)
	eng.clock = 1234.5
	eng.half = 2
	eng.phase = "play"
	_goal_for(eng, 0)
	var other := MatchEngine.new(74)
	other.from_dict(eng.to_dict())
	assert_eq(JSON.stringify(other.to_dict()), JSON.stringify(eng.to_dict()),
		"a snapshot round trip changed the match")


func test_a_goal_with_no_last_touch_is_still_on_the_sheet() -> void:


	var eng := _eng(73)
	_park_keepers_off_the_line(eng)
	var goal: Vector2 = eng.target_goal_pos(0)
	eng.ball.pos = Vector2(goal.x, 34.0)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.4
	eng.ball.owner_id = -1
	eng.ball.last_touch_id = -1
	eng.ball.last_touch_team = 0
	eng._check_rules()
	assert_eq(eng.goal_sheet.size(), 1, "an unattributed goal never reached the sheet")
	assert_eq(str(eng.goal_sheet[0]["scorer"]), "Unknown", "the sheet invented a scorer")

func test_goal_line_save_keeps_the_ball_out() -> void:
	var saved := 0
	for seed_in in range(30):
		var eng := _eng(seed_in + 500)
		var gk = eng._gk_of(0)
		gk.pos = Vector2(0.4, 34.0)
		gk.cooldown = 0.0
		eng.ball.pos = Vector2(0.0, 34.0)
		eng.ball.vel = Vector2(-14.0, 0.0)
		eng.ball.z = 0.4
		eng.ball.shot_team = 1
		eng.ball.shot_time = eng.clock
		eng.ball.shot_xg = 0.3
		eng.ball.shot_saved = false
		eng.ball.planned_goal = false
		eng._check_rules()
		if _events(eng, "save") > 0:
			saved += 1
			assert_eq(eng.score[1], 0, "a saved ball on the line was still given")
			assert_eq(int(eng.stats[0]["saves"]), 1, "the goal-line save was not counted")
	assert_gt(saved, 0, "the keeper never got a ball on his own line")


func test_ball_over_the_touchline_is_a_throw_in_for_the_other_side() -> void:
	var eng := _eng(46)
	eng.ball.pos = Vector2(60.0, -0.5)
	eng.ball.z = 0.1
	eng.ball.last_touch_team = 0
	eng._check_rules()
	_coast(eng)
	assert_eq(str(eng.restart["type"]), "throw_in", "a ball over the touchline is not a throw-in")
	assert_eq(int(eng.restart["team"]), 1, "the throw-in went to the wrong side")
	assert_eq((eng.restart["pos"] as Vector2).y, 0.0, "the throw was not taken from the touchline")

func test_ball_straight_into_touch_from_nobody_is_a_throw_for_the_away_side() -> void:
	var eng := _eng(47)
	eng.possession_loose = true
	eng.ball.pos = Vector2(30.0, eng.W + 0.5)
	eng.ball.last_touch_team = -1
	eng._check_rules()
	_coast(eng)
	assert_eq(str(eng.restart["type"]), "throw_in", "an untouched ball out of play is not a throw-in")
	assert_eq(int(eng.restart["team"]), 1, "the throw-in did not fall to the away side")


func test_runner_beyond_the_last_defender_is_flagged_at_the_pass() -> void:
	var eng := _eng(48)
	var passer = _outfield(eng, 0)
	var runner = _outfield(eng, 0)
	while runner != null and runner.id == passer.id:
		runner = null
	for p in eng.players:
		if p.team == 0 and p.id != passer.id and not p.is_gk:
			runner = p
			break
	passer.pos = Vector2(60.0, 34.0)
	runner.pos = Vector2(100.0, 34.0)
	eng.ball.pos = passer.pos
	for p in eng.players:
		if p.team == 1:
			p.pos = Vector2(70.0 + float(p.id % 5), 30.0 + float(p.id % 7))
	assert_true(eng.would_be_offside(runner), "a runner beyond the last defender is not read as offside")
	eng._mark_offside_at_pass(passer)
	assert_true(runner.offside_flag, "the runner was not flagged at the pass")
	assert_eq(runner.run_until, 0.0, "a flagged runner kept chasing the pass")

func test_flagged_runner_losing_the_ball_gives_a_free_kick() -> void:
	var eng := _eng(49)
	var runner = _outfield(eng, 0)
	runner.offside_flag = true
	runner.pos = Vector2(90.0, 34.0)
	eng.ball.pos = runner.pos
	eng.ball.vel = Vector2(2.0, 0.0)
	eng._try_control(runner, 0.4)
	assert_eq(str(eng.restart["type"]), "free_kick", "an offside runner was not punished with a free kick")
	assert_eq(int(eng.restart["team"]), 1, "the offside free kick went to the wrong side")
	assert_eq(int(eng.stats[0]["offsides"]), 1, "the offside was not counted")
	assert_gte(_events(eng, "offside"), 1, "the offside produced no call")
	assert_false(runner.offside_flag, "the flag survived the whistle")

func test_a_defender_touch_clears_the_offside_stage() -> void:
	var eng := _eng(50)
	var defender = _outfield(eng, 1)
	var attacker = _outfield(eng, 0)
	attacker.offside_flag = true
	eng.offside_phase_team = 0
	defender.pos = Vector2(50.0, 34.0)
	eng.ball.pos = defender.pos
	eng.ball.vel = Vector2.ZERO
	eng._claim_ball(defender)
	assert_false(attacker.offside_flag, "a defender's touch did not reset the offside stage")
	assert_eq(eng.offside_phase_team, -1, "the phase team survived the reset")


func test_throw_in_is_taken_and_play_resumes() -> void:
	var eng := _eng(51)
	eng._start_restart("throw_in", 0, Vector2(60.0, 0.0))
	assert_eq(eng.phase, "restart", "the throw-in did not stop play")
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the throw-in did not restart play")
	assert_eq(eng.ball.last_touch_team, 0, "the throw-in was taken by the wrong side")

func test_goal_kick_gets_the_ball_away() -> void:
	var eng := _eng(52)
	eng._start_restart("goal_kick", 0, Vector2(0.5, 34.0))
	assert_almost_eq((eng.restart["pos"] as Vector2).x, 5.5, 0.01)
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the goal kick did not restart play")
	assert_gt(eng.ball.vel.length(), 0.0, "the goal kick left the ball on the spot")

func test_corner_is_crossed_into_the_box() -> void:
	var eng := _eng(53)
	eng._start_restart("corner", 0, Vector2(eng.L, 0.0))
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the corner did not restart play")
	assert_gte(int(eng.stats[0]["crosses"]), 1, "the corner was not recorded as a cross")

func test_penalty_is_struck_at_goal() -> void:
	var eng := _eng(54)
	var shots: int = int(eng.stats[0]["shots"])
	eng._start_restart("penalty", 0, Vector2(eng.L - 11.0, 34.0))
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the penalty did not restart play")
	assert_gte(int(eng.stats[0]["shots"]), shots + 1, "the penalty was not recorded as a shot")
	assert_gte(float(eng.stats[0]["xg"]), 0.76, "the penalty carried no expected goal")
	assert_gte(_events(eng, "penalty_taken"), 1, "the penalty produced no call")

func test_free_kick_from_range_is_struck_at_goal() -> void:
	var eng := _eng(55)
	eng._start_restart("free_kick", 0, Vector2(eng.L - 20.0, 34.0))
	var shots: int = int(eng.stats[0]["shots"])
	eng._execute_restart()
	assert_eq(eng.phase, "play", "the free kick did not restart play")
	assert_gte(int(eng.stats[0]["shots"]), shots, "the free kick lost its shot count")

func test_opponents_are_pushed_off_the_free_kick() -> void:
	var eng := _eng(56)
	var spot := Vector2(70.0, 34.0)
	for p in eng.players:
		if p.team == 1:
			p.pos = spot + Vector2(1.0, 0.5)
	eng._start_restart("free_kick", 0, spot)
	for p in eng.players:
		if p.team == 1 and not p.sent_off:
			assert_gte(p.pos.distance_to(spot), 9.0, "an opponent stood inside the free-kick wall distance")


func test_possession_clock_follows_the_side_in_control() -> void:
	var eng := _eng(57)
	var p = _outfield(eng, 0)
	eng.ball.owner_id = p.id
	var before: float = float(eng.stats[0]["possession"])
	eng._update_possession(0.5)
	assert_almost_eq(float(eng.stats[0]["possession"]), before + 0.5, 0.001, "the home side was not credited possession")
	assert_false(eng.possession_loose, "controlled possession was read as loose")

func test_loose_ball_still_credits_the_side_that_touched_it_last() -> void:
	var eng := _eng(58)
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2(2.0, 0.0)
	eng.ball.last_touch_team = 1
	var before: float = float(eng.stats[1]["possession"])
	eng._update_possession(0.5)
	assert_almost_eq(float(eng.stats[1]["possession"]), before + 0.5, 0.001, "a loose ball credited nobody")
	assert_true(eng.possession_loose, "a loose ball was read as controlled")


func test_side_without_a_keeper_brings_one_on() -> void:
	var eng := _eng(59)
	var gk = eng._gk_of(0)
	eng._send_off_or_book(gk, "red")
	assert_null(eng._gk_of(0), "the keeper did not leave the pitch")
	var left: int = int(eng.teams[0]["subs_left"])
	eng._tick_substitutions()
	assert_not_null(eng._gk_of(0), "an outfield side was left without a keeper")
	assert_eq(int(eng.teams[0]["subs_left"]), left - 1, "the emergency keeper did not cost a change")

func test_injured_player_with_no_changes_left_is_lost() -> void:
	var eng := _eng(60)
	var p = _outfield(eng, 0)
	eng.teams[0]["subs_left"] = 0
	eng._injure(p)
	assert_true(p.sent_off, "an injured player with no change left stayed on")
	assert_eq(int(eng.stats[0]["injuries"]), 1, "the injury was not counted")
	assert_true(eng.players.has(p), "the injured player was dropped from the squad list")

func test_the_most_tired_outfield_player_is_the_one_changed() -> void:
	var eng := _eng(61)
	var tired = _outfield(eng, 0)
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			q.stamina = 0.9
	tired.stamina = 0.3
	var pick = eng._most_tired_outfield(0)
	assert_eq(pick.id, tired.id, "the freshest player was picked to come off")
	assert_null(eng._most_tired_outfield(5), "an empty side still produced a player")

func test_bench_keeper_is_only_used_for_the_gloves() -> void:
	var eng := _eng(62)
	var bench: Dictionary = eng._bench_keeper(0)
	assert_false(bench.is_empty(), "no keeper on the bench")
	assert_eq(str(bench["role"]), "GK", "the emergency keeper is not a keeper")
	var chosen: Dictionary = eng._pick_bench(0, "GK", true)
	assert_false(chosen.is_empty(), "no keeper was offered for the gloves")
	var outfield_pick: Dictionary = eng._pick_bench(0, "ST", false)
	assert_false(outfield_pick.is_empty(), "no striker was offered from the bench")
	assert_ne(str(outfield_pick["role"]), "GK", "a keeper was offered for an outfield role")

func test_sided_roles_share_a_bench_family() -> void:
	var eng := _eng(63)
	assert_eq(eng._role_family("RCB"), "CB", "a right centre-back is not read as a centre-back")
	assert_eq(eng._role_family("LCB"), "CB", "a left centre-back is not read as a centre-back")
	assert_eq(eng._role_family("RDM"), "CDM", "a right holding mid is not read as a holding mid")
	assert_eq(eng._role_family("RWB"), "RB", "a wing-back is not read as a full-back")
	assert_eq(eng._role_family("ST"), "ST", "a plain role was rewritten")


func test_settling_possession_reads_the_owner() -> void:
	var eng := _eng(70)
	var owner = _outfield(eng, 0)
	for q in eng.players:
		if q.id != owner.id:
			q.pos = Vector2(85.0, 5.0)
	owner.pos = Vector2(40.0, 34.0)
	eng.ball.pos = owner.pos
	eng.ball.owner_id = owner.id
	eng.ball.loose_t = 5.0
	assert_true(eng._settle_possession(0.016), "a held ball did not settle as owned")
	assert_eq(int(eng.ball.owner_id), owner.id, "settling dropped a live carrier")
	assert_eq(eng.ball.loose_t, 0.0, "a held ball kept its loose timer")
	eng.ball.owner_id = -1
	eng.ball.loose_t = 0.0
	assert_false(eng._settle_possession(0.5), "an unowned ball settled as owned")
	assert_almost_eq(eng.ball.loose_t, 0.5, 0.0001, "the loose timer did not advance")

func test_a_shot_in_flight_skips_loose_control() -> void:
	var eng := _eng(71)
	var runner = _outfield(eng, 0)
	eng.ball.owner_id = -1
	eng.ball.pos = runner.pos
	eng.ball.z = 0.0
	eng.ball.vel = Vector2(20.0, 0.0)
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock - 1.0
	eng._ball_interactions(0.016)
	assert_eq(int(eng.ball.owner_id), -1, "a ball in flight was controlled")

func test_a_loose_crowd_scatters_the_ball() -> void:
	var eng := _eng(72)
	eng.ball.owner_id = -1
	eng.ball.loose_t = 2.0
	eng.ball.pos = Vector2(50.0, 34.0)
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.0
	var near := 0
	var marked := false
	for p in eng.players:
		if p.sent_off:
			continue
		if near < 3:
			p.pos = eng.ball.pos + Vector2(0.5, 0.0)
			p.cooldown = 1.0
			near += 1
		else:
			p.pos = Vector2(95.0, 5.0)
			if not marked:
				p.sent_off = true
				marked = true
	eng._scatter_loose_crowd()
	assert_eq(eng.ball.loose_t, 0.0, "a loose crowd left the timer running")
	assert_gt(eng.ball.vel.length(), 4.0, "a loose crowd did not knock the ball clear")

func test_an_aerial_ball_goes_to_a_header() -> void:
	var eng := _eng(73)
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(50.0, 34.0)
	eng.ball.z = 1.5
	eng.ball.vz = 0.0
	eng.ball.vel = Vector2.ZERO
	var winner = _outfield(eng, 0)
	for p in eng.players:
		if p.sent_off:
			continue
		p.pos = Vector2(95.0, 5.0)
		p.cooldown = 1.0
	winner.pos = eng.ball.pos + Vector2(0.5, 0.0)
	winner.cooldown = 0.0
	var banned = _outfield(eng, 1)
	banned.sent_off = true
	banned.cooldown = 0.0
	banned.pos = eng.ball.pos
	banned.attr["height"] = 210
	banned.attr["phy"] = 99
	eng._resolve_aerial()
	assert_eq(int(eng.ball.last_touch_id), winner.id, "the aerial ball was not headed")
	assert_true(winner.jump_t > 0.0, "the header never left the ground")
	eng.ball.owner_id = -1
	eng.ball.pos = Vector2(50.0, 34.0)
	eng.ball.z = 1.5
	eng.ball.vel = Vector2.ZERO
	eng.clip_guard = 0
	winner.cooldown = 0.0
	winner.pos = eng.ball.pos + Vector2(0.4, 0.0)
	winner.attr["height"] = 165
	winner.attr["phy"] = 30
	banned.sent_off = false
	banned.cooldown = 0.0
	banned.pos = eng.ball.pos
	eng._resolve_aerial()
	assert_eq(int(eng.ball.last_touch_id), winner.id, "a guarded rival won the header")
	eng.clip_guard = -1

func _offer_loose(eng, p, spot: Vector2) -> void:
	eng.ball.owner_id = -1
	eng.ball.pos = spot
	eng.ball.z = 0.0
	eng.ball.vel = Vector2.ZERO
	eng.ball.shot_team = -1
	eng.ball.last_touch_id = -1
	eng.ball.last_touch_team = -1
	p.pos = spot
	p.cooldown = 0.0
	p.sent_off = false
	p.offside_flag = false
	p.has_ball = false

func _took_the_loose_ball(eng, p) -> bool:
	return int(eng.ball.owner_id) == p.id or int(eng.ball.last_touch_id) == p.id

func test_loose_control_skips_a_guarded_touch() -> void:
	var eng := _eng(74)
	var mates: Array = _outfielders(eng, 1)
	var rival = mates[0]
	var ruled_out = mates[1]
	var spot := Vector2(40.0, 34.0)
	_park(eng)
	ruled_out.sent_off = true
	ruled_out.cooldown = 0.0
	_offer_loose(eng, rival, spot)
	eng.clip_guard = -1
	eng._try_loose_control(false)
	assert_true(_took_the_loose_ball(eng, rival), "an open loose ball was left")
	_offer_loose(eng, rival, spot)
	eng.clip_guard = rival.team
	eng.ball.last_touch_team = 0
	eng._try_loose_control(false)
	assert_true(_took_the_loose_ball(eng, rival), "a player on the guarded side could not take the ball")
	_offer_loose(eng, rival, spot)
	eng.clip_guard = 0
	eng.ball.last_touch_team = rival.team
	eng._try_loose_control(false)
	assert_true(_took_the_loose_ball(eng, rival), "a touch from the other side was still guarded")
	_offer_loose(eng, rival, spot)
	eng.clip_guard = 0
	eng.ball.last_touch_team = 0
	eng._try_loose_control(false)
	assert_lt(int(eng.ball.owner_id), 0, "a guarded opponent took the loose ball")
	assert_eq(rival.cooldown, 0.0, "a guarded opponent still reached for the ball")
	eng.clip_guard = -1

func _bunch_around(eng, at: Vector2) -> void:
	eng.ball.owner_id = -1
	eng.ball.loose_t = 2.0
	eng.ball.pos = at
	eng.ball.vel = Vector2.ZERO
	eng.ball.z = 0.0
	var near := 0
	var marked := false
	for p in eng.players:
		p.sent_off = false
		p.cooldown = 0.0
		if near < 3:
			p.pos = at + Vector2(0.4, 0.0)
			near += 1
		else:
			p.pos = Vector2(52.0, 2.0)
			if not marked:
				p.sent_off = true
				marked = true

func test_a_loose_crowd_leaves_both_touchlines() -> void:
	var eng := _eng(75)
	_bunch_around(eng, Vector2(6.0, 34.0))
	eng._scatter_loose_crowd()
	assert_gt(eng.ball.vel.x, 0.0, "a crowd on the left touchline did not play the ball infield")
	_bunch_around(eng, Vector2(100.0, 34.0))
	eng._scatter_loose_crowd()
	assert_lt(eng.ball.vel.x, 0.0, "a crowd on the right touchline did not play the ball infield")

func test_a_loose_ball_stays_when_it_is_held_or_the_crowd_is_thin() -> void:
	var eng := _eng(76)
	var holder = _outfield(eng, 0)
	_park(eng)
	eng.ball.owner_id = holder.id
	eng.ball.loose_t = 4.0
	eng.ball.pos = Vector2(50.0, 34.0)
	eng.ball.vel = Vector2.ZERO
	eng._scatter_loose_crowd()
	assert_eq(eng.ball.loose_t, 4.0, "a held ball was scattered")
	assert_eq(eng.ball.vel, Vector2.ZERO, "a held ball was kicked away")
	eng.ball.owner_id = -1
	eng.ball.loose_t = 3.0
	holder.pos = eng.ball.pos
	eng._scatter_loose_crowd()
	assert_eq(eng.ball.loose_t, 3.0, "a thin crowd still scattered the ball")
	assert_eq(eng.ball.vel, Vector2.ZERO, "a thin crowd still kicked the ball")

func _arm_shot(eng, blocker, at: Vector2) -> void:
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	eng.ball.planned_goal = false
	eng.ball.pos = at
	eng.ball.z = 0.4
	eng.ball.vz = 0.0
	eng.ball.vel = Vector2(24.0, 0.0)
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock
	eng.ball.last_touch_team = 0
	eng.ball.last_touch_id = -1
	blocker.pos = at
	blocker.cooldown = 0.0
	blocker.sent_off = false

func test_a_defender_blocks_a_shot_or_gives_a_handball() -> void:
	var eng := _eng(81)
	var mates: Array = _outfielders(eng, 1)
	var blocker = mates[0]
	var held = mates[1]
	var winded = mates[2]
	var handballs := 0
	var cleared := 0
	var midfield := 0
	for _i in range(160):
		if handballs > 0 and cleared > 0 and midfield > 0:
			break
		var at := Vector2(90.0, 34.0)
		if handballs > 0 and cleared > 0:
			at = Vector2(50.0, 34.0)
		for p in eng.players:
			p.pos = Vector2(8.0, 6.0)
			p.cooldown = 0.0
			p.sent_off = false
		held.sent_off = true
		winded.cooldown = 1.0
		_arm_shot(eng, blocker, at)
		var before_h: int = int(eng.stats[1]["handballs"])
		var before_b: int = _events(eng, "block")
		var audit := cleared == 0
		if audit:
			MatchPhaseOffside.enabled = true
			eng.offside_phase_team = 1
		eng._resolve_shot_block()
		if audit:
			MatchPhaseOffside.enabled = false
			eng.offside_phase_team = -1
		if int(eng.stats[1]["handballs"]) > before_h:
			handballs += 1
		elif _events(eng, "block") > before_b:
			if at.x > 80.0 and eng.ball.vel.x < 0.0:
				cleared += 1
			if at.x < 60.0:
				midfield += 1
	MatchPhaseOffside.enabled = false
	assert_gt(handballs, 0, "a defender in the shot lane never handled the ball")
	assert_gt(cleared, 0, "a block in front of goal never turned the ball away")
	assert_gt(midfield, 0, "a block in midfield never took the pace off the shot")

func test_auto_sim_skips_paint_trails() -> void:
	var painted := _eng(64)
	for _i in range(70):
		painted.tick()
	var painted_len := 0
	for p in painted.players:
		painted_len += p.trail.size()
	assert_gt(painted_len, 0, "a watched match never wrote player trails")
	var auto := _eng(64)
	auto.record_trails = false
	for _i in range(70):
		auto.tick()
	for p in auto.players:
		assert_eq(p.trail.size(), 0, "an auto tick still wrote trails for %s" % p.key)
	var leftover := MatchEngine.new(65)
	leftover.half = 2
	leftover.clock = 5399.5
	leftover.added[1] = 0.0
	leftover.phase = "play"
	assert_true(leftover.run_to_full_time(), "auto finish never reached full time")
	for p in leftover.players:
		assert_eq(p.trail.size(), 0, "run_to_full_time still wrote trails for %s" % p.key)



func _gk(eng, t: int):
	for p in eng.players:
		if p.team == t and p.is_gk:
			return p
	return null


func test_a_keepers_touch_in_his_own_net_is_an_own_goal_not_a_corner() -> void:
	var eng := _eng(90)
	_park_keepers_off_the_line(eng)
	var gk = _gk(eng, 1)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.4
	eng.ball.vel = Vector2.ZERO
	eng.ball.shot_team = -1
	eng.ball.last_touch_id = gk.id
	eng.ball.last_touch_team = 1
	eng._check_rules()
	assert_eq(eng.score[0], 1, "a keeper's touch in his own net was not given")
	assert_eq(eng.phase, "goal", "a keeper's touch in his own net did not stop play")
	assert_true(bool(eng.last_goal.get("own_goal", false)), "the keeper's own goal lost its mark")
	assert_eq(str(eng.last_goal.get("scorer", "")), gk.name, "the keeper was not named")


func test_a_keeper_carrying_the_ball_over_his_own_line_scores() -> void:
	var eng := _eng(91)
	var gk = _gk(eng, 1)
	eng.phase = "play"
	eng.restart = {}
	gk.pos = Vector2(eng.L, 34.0)
	gk.cooldown = 0.0
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.owner_id = gk.id
	eng.ball.last_touch_id = gk.id
	eng.ball.last_touch_team = 1
	eng._check_rules()
	assert_eq(eng.score[0], 1, "a keeper carrying the ball over his line was pushed back")
	assert_true(bool(eng.last_goal.get("own_goal", false)),
		"a keeper's carried own goal lost its mark")


func test_an_own_goal_helper_is_the_benefiting_sides_last_touch() -> void:
	var eng := _eng(92)
	var shooter = _outfield(eng, 0)
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.3
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	(eng.ball.last_touch_by_team as Array)[0] = shooter.id
	(eng.ball.last_touch_time_by_team as Array)[0] = eng.clock - 4.0
	var goals_before: int = int(defender.stats["goals"])
	eng._score_goal(1)
	assert_eq(str(eng.last_goal.get("assist", "")), shooter.name,
		"the benefiting side's last touch was not the helper")
	assert_eq(str(eng.last_goal.get("assist_key", "")), str(shooter.key),
		"the helper lost his key")
	assert_eq(int(defender.stats["goals"]), goals_before,
		"an own goal reached the defender's goals tally")
	assert_eq(int(defender.stats["own_goals"]), 1, "the own goal was not counted")


func test_an_own_goal_helper_outside_the_window_is_dropped() -> void:
	var eng := _eng(93)
	var shooter = _outfield(eng, 0)
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.3
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	(eng.ball.last_touch_by_team as Array)[0] = shooter.id
	(eng.ball.last_touch_time_by_team as Array)[0] = eng.clock - 20.0
	eng._score_goal(1)
	assert_eq(str(eng.last_goal.get("assist", "")), "",
		"an old touch was still given as the own-goal helper")


func test_a_defenders_clearance_into_his_own_net_has_no_helper() -> void:
	var eng := _eng(94)
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.3
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	(eng.ball.last_touch_by_team as Array)[0] = -1
	(eng.ball.last_touch_time_by_team as Array)[0] = -10.0
	eng._score_goal(1)
	assert_eq(str(eng.last_goal.get("assist", "")), "",
		"a clearance into his own net invented a helper")
	assert_true(bool(eng.last_goal.get("own_goal", false)), "the clearance was not an own goal")


func test_a_direct_penalty_goal_is_the_takers_and_marked() -> void:
	var eng := _eng(95)
	_park_keepers_off_the_line(eng)
	var taker = _outfield(eng, 0)
	eng.penalty_live = true
	eng.penalty_live_taker_id = taker.id
	eng.penalty_live_team = 0
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.4
	eng.ball.vel = Vector2.ZERO
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock
	eng.ball.last_touch_id = taker.id
	eng.ball.last_touch_team = 0
	eng._check_rules()
	assert_eq(eng.score[0], 1, "a penalty goal was not given")
	assert_true(bool(eng.last_goal.get("penalty", false)), "the penalty goal lost its mark")
	assert_false(bool(eng.last_goal.get("own_goal", false)), "a penalty goal was an own goal")
	assert_eq(str(eng.last_goal.get("scorer", "")), taker.name, "the taker was not named")
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_true(bool(rows[0].get("penalty", false)), "the report row lost the penalty mark")


func test_the_outfield_roster_owns_the_team_and_keeper_filter() -> void:
	var eng := _eng(97)
	var gk = eng._gk_of(0)
	var before: Array = eng.outfield_of(0)
	assert_eq(before.size(), 10, "the outfield list did not hold the ten home outfielders")
	for p in before:
		assert_eq(p.team, 0, "the outfield list leaked an away player")
		assert_false(p.is_gk, "the outfield list leaked a keeper")
	assert_false(before.has(gk), "the home keeper was listed as an outfielder")
	var dropped = before[0]
	dropped.sent_off = true
	eng._touch_squad()
	var after: Array = eng.outfield_of(0)
	assert_eq(after.size(), 9, "a sent-off outfielder survived the squad revision")
	assert_false(after.has(dropped), "the roster served the stale list after a revision")


func test_marking_leaves_the_shared_roster_order_alone() -> void:
	var eng := _eng(98)
	var before: Array = eng.outfield_of(0).duplicate()
	eng.brain.shapes.assign_marks()
	var after: Array = eng.outfield_of(0)
	assert_eq(after.size(), before.size(), "the marking pass changed the roster size")
	for i in before.size():
		assert_eq(after[i], before[i], "the marking pass reordered the shared roster")


func test_a_penalty_held_and_carried_in_is_an_own_goal() -> void:
	var eng := _eng(96)
	var taker = _outfield(eng, 0)
	var gk = _gk(eng, 1)
	eng.penalty_live = true
	eng.penalty_live_taker_id = taker.id
	eng.penalty_live_team = 0
	eng._note_touch(gk)
	assert_false(eng.penalty_live, "the keeper's hold kept the penalty tag")
	gk.pos = Vector2(eng.L, 34.0)
	eng.ball.pos = gk.pos
	eng.ball.owner_id = gk.id
	eng.ball.last_touch_id = gk.id
	eng.ball.last_touch_team = 1
	eng._check_rules()
	assert_eq(eng.score[0], 1, "the held penalty was not given")
	assert_true(bool(eng.last_goal.get("own_goal", false)),
		"a held penalty carried in was not an own goal")
	assert_false(bool(eng.last_goal.get("penalty", false)),
		"the carried-in penalty kept its penalty mark")


func _marks(ids: Array) -> String:
	var out: Array = []
	for _i in range(ids.size()):
		out.append("?")
	return ",".join(out)


func _aggression_bars(ids: Array) -> Array:
	return PLDatabase.rows(
		"SELECT id, COALESCE(style_aggression, 0.5) AS bar FROM club WHERE id IN (%s);"
		% _marks(ids), ids)


func _keeper_kicking_bars(ids: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT p.club_id AS club_id, p.gk_kic AS kic FROM player p "
			+ "WHERE p.role = 'GK' AND p.squad <> 'bench' AND p.gk_kic IS NOT NULL "
			+ "AND p.club_id IN (%s) ORDER BY p.ord;" % _marks(ids), ids):
		var club_id := str(row["club_id"])
		if not out.has(club_id):
			out[club_id] = float(row["kic"])
	return out


func _duel(level: float, trials: int, seed_in: int = 4242) -> Dictionary:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.possession_team = 0
	var def = null
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			def = q
			break
	var carrier = null
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			carrier = q
			break
	var style: Dictionary = eng.style_of(1).duplicate()
	style["aggression"] = level
	eng.live_style[1] = style
	var dir := float(eng.teams[0]["dir"])
	var spot: Vector2 = eng.own_goal_pos(0) + Vector2(dir * 25.0, 0.0)
	var won := 0
	var fouls := 0
	for i in range(trials):
		carrier.pos = spot
		carrier.vel = Vector2.ZERO
		carrier.has_ball = true
		carrier.cooldown = 0.0
		carrier.sent_off = false
		def.pos = spot - Vector2(dir * 1.2, 0.0)
		def.vel = Vector2.ZERO
		def.facing = Vector2(dir, 0.0)
		def.cooldown = 0.0
		def.sent_off = false
		def.yellow = 0
		eng.ball.pos = spot
		eng.ball.owner_id = carrier.id
		eng.ball.vel = Vector2.ZERO
		eng.ball.shot_team = -1
		var t0: int = int(def.stats["tackles"])
		var f0: int = int(eng.stats[1]["fouls"])
		eng._attempt_tackle(def, carrier)
		won += int(def.stats["tackles"]) - t0
		fouls += int(eng.stats[1]["fouls"]) - f0
	return {"won": won, "fouls": fouls}


func test_the_seed_ships_a_per_club_aggression_bar() -> void:
	var ids := PLRepositoryCatalogue.shared().club_ids()
	var rows := _aggression_bars(ids)
	assert_eq(rows.size(), ids.size(), "a club ships no aggression bar")
	var seen := {}
	for row in rows:
		var bar := float(row["bar"])
		assert_true(bar >= 0.0 and bar <= 1.0, "%s has an aggression bar outside 0..1 (%.2f)" % [row["id"], bar])
		seen[bar] = true
	assert_gt(seen.size(), 1, "every club ships the same aggression, so the bar cannot be a style")


func test_the_neutral_bar_changes_nothing() -> void:
	assert_almost_eq(MatchContact.tackle_bonus({"aggression": MatchContact.NEUTRAL}), 0.0, 1e-9,
		"the neutral bar moved the tackle chance")
	assert_almost_eq(MatchContact.foul_multiplier({"aggression": MatchContact.NEUTRAL}), 1.0, 1e-9,
		"the neutral bar moved the foul chance")


	assert_almost_eq(MatchContact.tackle_bonus({}), 0.0, 1e-9,
		"a style without an aggression bar did not fall back to neutral")
	assert_almost_eq(MatchContact.foul_multiplier({}), 1.0, 1e-9,
		"a style without an aggression bar changed the foul chance")


func test_aggression_leans_both_halves_of_a_challenge() -> void:
	var low: float = MatchContact.tackle_bonus({"aggression": 0.0})
	var mid: float = MatchContact.tackle_bonus({"aggression": MatchContact.NEUTRAL})
	var high: float = MatchContact.tackle_bonus({"aggression": 1.0})
	assert_lt(low, mid, "a passive side was given the same tackle chance")
	assert_gt(high, mid, "an aggressive side was given no more tackle chance")
	assert_lt(MatchContact.foul_multiplier({"aggression": 0.0}),
		MatchContact.foul_multiplier({"aggression": 1.0}),
		"aggression did not also raise the foul risk, so it is a free upgrade")


func test_the_shipped_spread_is_worth_something() -> void:
	var weakest: float = MatchContact.tackle_bonus({"aggression": 0.48})
	var strongest: float = MatchContact.tackle_bonus({"aggression": 0.62})
	assert_gt(strongest - weakest, 0.015,
		"the shipped clubs' own aggression spread is worth nothing (%0.3f)" % (strongest - weakest))
	var high_foul: float = MatchContact.foul_multiplier({"aggression": 0.62})
	var low_foul: float = MatchContact.foul_multiplier({"aggression": 0.48})
	assert_gt(high_foul - low_foul, 0.05,
		"the shipped aggression spread does not move the foul risk")


func test_the_whole_range_moves_a_challenge_plainly() -> void:
	var high: float = MatchContact.tackle_bonus({"aggression": 1.0})
	var low: float = MatchContact.tackle_bonus({"aggression": 0.0})
	var span: float = high - low
	assert_gt(span, 0.10, "the whole aggression range barely moves the tackle chance (%0.2f)" % span)
	assert_lt(span, 0.20, "the whole aggression range swamps a challenge (%0.2f)" % span)


func test_the_bar_reaches_the_staged_challenge() -> void:
	var passive: Dictionary = _duel(0.0, 4000)
	var aggressive: Dictionary = _duel(1.0, 4000)
	assert_gt(int(aggressive["won"]), int(passive["won"]),
		"an aggressive side won no more of the same challenges (%d vs %d)" % [
			int(aggressive["won"]), int(passive["won"])])
	assert_gt(int(aggressive["fouls"]), int(passive["fouls"]),
		"an aggressive side gave away no more of the same challenges (%d vs %d)" % [
			int(aggressive["fouls"]), int(passive["fouls"])])

func _staged(level, seed_in: int = 4242) -> Dictionary:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	var gk = eng._gk_of(0)
	var bars: Dictionary = gk.gk.duplicate()
	bars["kic"] = level
	gk.gk = bars
	var dir: float = float(eng.teams[0]["dir"])
	gk.pos = Vector2(5.5 if dir == 1 else eng.L - 5.5, eng.W * 0.5)
	return {"eng": eng, "gk": gk, "bars": bars,
		"aim": Vector2(eng.L * 0.5 + dir * 12.0, eng.W * 0.5)}


func test_the_seed_ships_a_per_keeper_kicking_bar() -> void:
	var seen := {}
	var ids := PLRepositoryCatalogue.shared().club_ids()
	var bars := _keeper_kicking_bars(ids)
	var n := 0
	for id in ids:
		assert_true(bars.has(id), "%s ships a keeper with no KICKING bar" % id)
		var bar := float(bars[id])
		assert_true(bar > 0.0 and bar <= 100.0, "%s has a KICKING bar outside 1..100 (%.0f)" % [id, bar])
		seen[bar] = true
		n += 1
	assert_gt(n, 100, "almost no clubs ship a starting keeper")
	assert_gt(seen.size(), 10, "every keeper ships the same KICKING, so the bar cannot be a rating")


func test_the_neutral_boot_lands_the_engines_own_ball() -> void:
	var staged := _staged(MatchKicking.NEUTRAL)
	var gk = staged["gk"]
	var aim: Vector2 = staged["aim"]
	var landed: Vector2 = MatchKicking.landing(staged["bars"], gk.pos, aim, 0.9, -0.7)
	assert_almost_eq(landed.x, aim.x, 0.01, "the mean boot moved the ball off its target in x")
	assert_almost_eq(landed.y, aim.y, 0.01, "the mean boot moved the ball off its target in y")
	assert_almost_eq(MatchKicking.scatter(staged["bars"]), 0.0, 1e-9,
		"the mean boot still sprays the ball")


	assert_almost_eq(MatchKicking.kick_of({}), MatchKicking.NEUTRAL, 1e-9,
		"a keeper with no bars did not read neutral")


	var at_feet: Vector2 = gk.pos + Vector2(0.1, 0.0)
	var kept: Vector2 = MatchKicking.aim_point(staged["bars"], gk.pos, at_feet)
	assert_almost_eq(kept.x, at_feet.x, 1e-6, "a zero-length long ball moved its own target in x")
	assert_almost_eq(kept.y, at_feet.y, 1e-6, "a zero-length long ball moved its own target in y")


func test_a_better_boot_carries_further() -> void:
	var line: Array = []
	for level in [49.0, 56.0, 64.75, 70.0, 79.0]:
		var staged := _staged(level)
		var gk = staged["gk"]
		var aim: Vector2 = staged["aim"]
		var travel: float = MatchKicking.aim_point(staged["bars"], gk.pos, aim).distance_to(gk.pos)
		line.append(travel)
	for i in range(1, line.size()):
		assert_gt(float(line[i]), float(line[i - 1]),
			"a stronger boot did not carry further: %s" % str(line))
	var shipped: float = float(line[4]) - float(line[0])
	assert_gt(shipped, 8.0, "the shipped KICKING spread is worth no ground (%.1f m)" % shipped)
	assert_lt(shipped, 20.0, "the shipped KICKING spread swamps a goal kick (%.1f m)" % shipped)


func test_a_weak_boot_sprays_the_ball() -> void:
	assert_gt(MatchKicking.scatter(_staged(49.0)["bars"]), 1.0,
		"the weakest starting keeper sprays the ball by less than a metre")
	assert_lt(MatchKicking.scatter(_staged(49.0)["bars"]), 4.0,
		"the weakest starting keeper's ball is a shank, not a punt")
	for level in [64.75, 70.0, 79.0]:
		assert_almost_eq(MatchKicking.scatter(_staged(level)["bars"]), 0.0, 1e-9,
			"a boot at or above the mean still sprays the ball")

	assert_lte(MatchKicking.scatter(_staged(0.0)["bars"]), MatchKicking.SCATTER_CAP,
		"the scatter escaped its cap")


func test_the_bar_reaches_the_struck_ball() -> void:
	var weak := _staged(49.0, 900)
	var strong := _staged(79.0, 900)
	var aim: Vector2 = weak["aim"]
	var weak_eng = weak["eng"]
	var strong_eng = strong["eng"]
	weak_eng.keeper_clear(weak["gk"], aim)
	strong_eng.keeper_clear(strong["gk"], aim)
	assert_eq(weak_eng.ball.owner_id, -1, "the keeper kept the ball after clearing it")
	assert_eq(strong_eng.ball.owner_id, -1, "the strong keeper kept the ball after clearing it")


	var weak_speed: float = weak_eng.ball.vel.length()
	var strong_speed: float = strong_eng.ball.vel.length()
	assert_gt(strong_speed, weak_speed,
		"the two boots struck the same goal kick identically (%.2f vs %.2f)" % [strong_speed, weak_speed])

	var again := _staged(49.0, 900)
	again["eng"].keeper_clear(again["gk"], aim)
	assert_almost_eq(again["eng"].ball.vel.x, weak_eng.ball.vel.x, 1e-9,
		"the same seed struck a different ball in x")
	assert_almost_eq(again["eng"].ball.vel.y, weak_eng.ball.vel.y, 1e-9,
		"the same seed struck a different ball in y")


func test_a_true_boot_adds_no_draws_to_the_match() -> void:
	var via_keeper := _staged(79.0, 77)
	var via_engine := _staged(79.0, 77)
	var aim: Vector2 = via_keeper["aim"]
	var s0: int = int(via_keeper["eng"].rng.state)
	via_keeper["eng"].keeper_clear(via_keeper["gk"], aim)
	var keeper_draws: int = s0 - int(via_keeper["eng"].rng.state)
	var e0: int = int(via_engine["eng"].rng.state)
	via_engine["eng"].clear_ball(via_engine["gk"], aim)
	var engine_draws: int = e0 - int(via_engine["eng"].rng.state)
	assert_eq(keeper_draws, engine_draws, "a true boot drew extra from the match RNG")

	var gk = via_keeper["gk"]
	var landed: Vector2 = MatchKicking.landing(via_keeper["bars"], gk.pos, aim, 0.9, -0.7)
	var line: Vector2 = (aim - gk.pos).normalized()
	assert_almost_eq((landed - gk.pos).cross(line), 0.0, 1e-6,
		"a true boot's landing point moved across its line with the draws")


func test_a_seeded_match_reproduces_its_bodies_ball_and_score() -> void:
	var a := MatchEngine.new(4242, "ENG-MUN1", "ENG-MCI1")
	var b := MatchEngine.new(4242, "ENG-MUN1", "ENG-MCI1")
	a.verbose = false
	b.verbose = false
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
	assert_true(seen.has("play"), "the seeded match never reached open play")
	for i in a.players.size():
		assert_eq(a.players[i].pos, b.players[i].pos,
			"the same seed drifted player %d's position" % i)
	assert_eq(a.ball.pos, b.ball.pos, "the same seed drifted the ball")
	assert_eq(a.score, b.score, "the same seed drifted the score")


func test_a_neutral_rule_turns_off_the_home_edge() -> void:
	var rules := {"neutral": true, "venue": "Wembley Stadium"}
	var neutral := MatchEngine.new(4702, "ENG-MUN1", "ENG-MCI1", Callable(), rules)
	var plain := MatchEngine.new(4702, "ENG-MUN1", "ENG-MCI1")
	assert_almost_eq(float(neutral.home_advantage), 0.0, 0.0001,
		"a neutral final still gave the home side a 5% edge")
	assert_true(bool(neutral.neutral_venue), "the engine did not mark the venue neutral")
	assert_eq(neutral.venue(), "Wembley Stadium",
		"the engine did not carry the neutral venue")
	assert_almost_eq(float(plain.home_advantage), 0.05, 0.0001,
		"a friendly still lost its home advantage")


func test_goal_sheet_prefers_the_fair_touch_and_marks_own_goals() -> void:
	var eng := _eng(101)
	var attacker = _outfield(eng, 0)
	var defender = _outfield(eng, 1)
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	eng.ball.last_touch_fair = false
	eng.ball.fair_touch_id = attacker.id
	var credit := MatchGoalSheet.scorer_of(eng.ball, eng.by_id, 1)
	assert_eq(credit["scorer"], attacker, "the fair touch did not decide the scorer")
	assert_false(bool(credit["own_goal"]), "an attacker's fair touch was read as an own goal")
	eng.ball.last_touch_fair = true
	credit = MatchGoalSheet.scorer_of(eng.ball, eng.by_id, 1)
	assert_eq(credit["scorer"], defender, "the last touch did not decide the scorer")
	assert_true(bool(credit["own_goal"]), "a defender's touch was not read as an own goal")


func test_goal_sheet_assister_requires_same_team_and_window() -> void:
	var eng := _eng(102)
	var mates := _outfielders(eng, 0)
	var scorer = mates[0]
	var helper = mates[1]
	assert_eq(MatchGoalSheet.assister_for(scorer, helper, 0, 5.0), helper,
		"a recent teammate was not read as the helper")
	assert_eq(MatchGoalSheet.assister_for(scorer, helper, 0, MatchGoalSheet.ASSIST_WINDOW),
		null, "a helper outside the window was still accepted")
	assert_eq(MatchGoalSheet.assister_for(scorer, helper, 1, 1.0), null,
		"an opponent was read as the helper")
	assert_eq(MatchGoalSheet.assister_for(scorer, scorer, 0, 1.0), null,
		"the scorer was read as his own helper")
	assert_eq(MatchGoalSheet.assister_for(null, helper, 0, 1.0), null,
		"a helper was accepted without a scorer")


func test_goal_sheet_builds_the_record_and_event_extra() -> void:
	var eng := _eng(103)
	var mates := _outfielders(eng, 0)
	var scorer = mates[0]
	var helper = mates[1]
	var rec := MatchGoalSheet.goal_record(0, 1, scorer.name, helper, false, true, 63)
	assert_eq(int(rec["team"]), 0, "the scoring side was lost")
	assert_eq(int(rec["conceded_by"]), 1, "the conceding side was lost")
	assert_eq(str(rec["scorer"]), scorer.name, "the scorer was lost")
	assert_eq(str(rec["assist"]), helper.name, "the helper was lost")
	assert_eq(str(rec["assist_key"]), str(helper.key), "the helper key was lost")
	assert_eq(int(rec["minute"]), 63, "the minute was lost")
	assert_true(bool(rec["penalty"]), "the penalty mark was lost")
	var without := MatchGoalSheet.goal_record(1, 0, "Unknown", null, true, false, 12)
	assert_eq(str(without["assist"]), "", "a helperless goal invented an assist")
	assert_eq(str(without["assist_key"]), "", "a helperless goal invented an assist key")
	var extra := MatchGoalSheet.goal_extra(false, true, helper)
	assert_eq(str(extra["assist_key"]), str(helper.key), "the extra lost the helper key")
	assert_eq(str(extra["assist_name"]), str(helper.name), "the extra lost the helper name")
	assert_almost_eq(float(extra["xg"]), 0.0, 0.001, "the extra invented xG")
	var bare := MatchGoalSheet.goal_extra(true, false, null)
	assert_false(bare.has("assist_key"), "a helperless extra carried an assist key")
	assert_true(bool(bare["own_goal"]), "a helperless extra lost the own-goal mark")


func test_goal_sheet_celebration_sends_the_scorers_to_the_hub() -> void:
	var eng := _eng(104)
	var mates := _outfielders(eng, 0)
	var scorer = mates[0]
	var mate = mates[1]
	var opp = _outfield(eng, 1)
	var gk = eng._gk_of(0)
	var hub := Vector2(80.0, 34.0)
	scorer.pos = hub
	scorer.celebrate = 0.0
	mate.pos = Vector2(70.0, 20.0)
	mate.celebrate = 0.0
	opp.pos = Vector2(60.0, 30.0)
	opp.vel = Vector2(4.0, 0.0)
	gk.pos = Vector2(10.0, 34.0)
	MatchGoalSheet.celebration(eng.players, 0, scorer.id, hub)
	assert_eq(scorer.target, hub, "the scorer did not run to the hub")
	assert_almost_eq(scorer.celebrate, 3.0, 0.001, "the scorer lost his celebration")
	assert_almost_eq(mate.celebrate, 2.6, 0.001, "a teammate lost his celebration")
	assert_almost_eq(mate.speed_scale, 0.58, 0.001, "a teammate kept his sprint")
	assert_gt(mate.target.distance_to(hub), 0.0, "a teammate did not jog toward the hub")
	assert_eq(opp.target, opp.pos, "an opponent kept chasing during the celebration")
	assert_almost_eq(opp.vel.x, 0.8, 0.001, "an opponent kept his running speed")
	assert_eq(gk.target, gk.pos, "the keeper left his line to celebrate")
	assert_almost_eq(gk.celebrate, 2.6, 0.001, "the keeper lost his celebration")
