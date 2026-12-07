extends GdToolsTest


const TRIES := 60


func before_all() -> void:
	MatchPhaseConstraints.assert_on_breach = false
	MatchKeeperChecks.assert_on_breach = false
	MatchKeeperChecks.enabled = false


func after_all() -> void:
	MatchKeeperChecks.enabled = false
	MatchKeeperChecks.assert_on_breach = false
	MatchKeeperChecks.clear()


func _eng(seed_in: int = 21) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


func _gk(eng, t: int):
	return eng._gk_of(t)


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


func _put(p, pos: Vector2) -> void:
	p.pos = pos
	p.target = pos
	p.vel = Vector2.ZERO
	p.cooldown = 0.0


func _events(eng, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			n += 1
	return n


func test_a_legal_shot_inside_the_box_is_still_held() -> void:
	var held := 0
	for seed_in in range(TRIES):
		var eng := _eng(seed_in)
		var gk = _gk(eng, 0)
		_put(gk, eng.own_goal_pos(0) + Vector2(2.0, 0.0))
		eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
		eng.ball.vel = Vector2(14.0, 0.0)
		eng.ball.last_play_team = 1
		eng.ball.last_play_kind = "kick"
		eng.ball.last_play_id = 900
		eng.ball.shot_team = 1
		eng.ball.shot_time = eng.clock
		eng.ball.shot_saved = false
		eng._gk_claim(gk, 0.4)
		if eng.ball.owner_id == gk.id:
			held += 1
			assert_gte(gk.hand_since, 0.0, "a legal catch did not start the hand clock")
	assert_gt(held, 0, "the keeper never held a legal shot from inside his box")


func test_a_back_pass_is_an_indirect_free_kick_not_a_save() -> void:
	var eng := _eng(31)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
	var mate = _outfield(eng, 0)
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "kick"
	eng.ball.last_play_id = mate.id
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a teammate's back pass did not earn a free kick")
	assert_true(bool(eng.restart.get("indirect", false)),
		"a back-pass free kick was not indirect")
	assert_eq(int(eng.restart.get("team", -1)), 1, "the back-pass free kick went to the wrong side")
	assert_ne(eng.ball.owner_id, gk.id, "the keeper still held a back pass")
	assert_eq(int(gk.stats["saves"]), 0, "a back pass was counted as a save")


func test_a_teammate_throw_in_is_an_indirect_free_kick() -> void:
	var eng := _eng(32)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
	var mate = _outfield(eng, 0)
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(5.0, 0.0)
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "throw_in"
	eng.ball.last_play_id = mate.id
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a teammate's throw-in did not earn a free kick")
	assert_true(bool(eng.restart.get("indirect", false)),
		"a throw-in free kick was not indirect")
	assert_eq(int(gk.stats["saves"]), 0, "a throw-in was counted as a save")


func test_handling_outside_the_box_is_a_direct_free_kick() -> void:
	var eng := _eng(33)
	var gk = _gk(eng, 0)
	var own := eng.own_goal_pos(0)
	_put(gk, own + Vector2(20.0, 0.0))
	assert_false(eng.in_penalty_box(gk.pos, 0), "fixture placed the keeper inside his box")
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.last_play_team = 1
	eng.ball.last_play_kind = "kick"
	eng.ball.last_play_id = 900
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a keeper handling outside his box did not earn a free kick")
	assert_false(bool(eng.restart.get("indirect", false)),
		"a keeper's outside-the-box handle was made indirect")
	assert_eq(int(gk.stats["saves"]), 0, "an outside-the-box handle was counted as a save")


func test_a_re_handle_after_release_is_an_indirect_free_kick() -> void:
	var eng := _eng(34)
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
	eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
	eng.ball.vel = Vector2(6.0, 0.0)
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "parry"
	eng.ball.last_play_id = gk.id
	eng._gk_claim(gk, 0.4)
	assert_eq(str(eng.restart.get("type", "")), "free_kick",
		"a keeper re-handling his own release earned no free kick")
	assert_true(bool(eng.restart.get("indirect", false)),
		"a re-handle free kick was not indirect")


func test_holding_past_eight_seconds_is_a_corner_at_the_nearer_flag() -> void:
	var eng := _eng(35)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	var own := eng.own_goal_pos(0)
	_put(gk, Vector2(own.x + 6.0, 8.0))
	eng.ball.pos = gk.pos
	eng.ball.owner_id = gk.id
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = eng.clock - 8.5
	eng._check_keeper_eight()
	assert_eq(str(eng.restart.get("type", "")), "corner",
		"an eight-second hold did not earn a corner")
	assert_eq(int(eng.restart.get("team", -1)), 1, "the eight-second corner went to the wrong side")
	assert_almost_eq((eng.restart["pos"] as Vector2).y, 0.0, 0.01,
		"the corner did not go to the flag nearer the keeper")


func test_a_short_hold_is_released_before_eight_seconds() -> void:
	var eng := _eng(36)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	eng.ball.owner_id = gk.id
	gk.hand_since = eng.clock - 0.8
	eng._check_keeper_eight()
	assert_ne(str(eng.restart.get("type", "")), "corner",
		"a short hold was stopped for a corner")
	assert_gte(gk.hand_since, 0.0, "the hand clock was cleared inside the limit")


func test_a_held_ball_is_never_stripped() -> void:
	var eng := _eng(37)
	eng.clock = 20.0
	var gk = _gk(eng, 0)
	_put(gk, eng.own_goal_pos(0) + Vector2(4.0, 0.0))
	var opp = _outfield(eng, 1)
	_put(opp, gk.pos + Vector2(1.2, 0.0))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	eng.ball.vel = Vector2.ZERO
	gk.has_ball = true
	gk.hand_since = eng.clock - 0.3
	eng._settle_possession(1.0 / 60.0)
	assert_eq(eng.ball.owner_id, gk.id, "an opponent stripped a keeper holding a legal catch")
	assert_gte(gk.hand_since, 0.0, "the held catch lost its hand clock")


func test_a_caught_ball_is_released_after_the_short_hold() -> void:
	var eng := _eng(38)
	var gk = _gk(eng, 0)
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(eng.L - 2.0, 2.0 + float(q.id % 40))
	var mate = _outfield(eng, 0)
	mate.pos = gk.pos + Vector2(10.0, 0.0)
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	gk.has_ball = true
	gk.action_t = 0.0
	gk.hand_since = eng.clock - 0.8
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball._gk_distribute(gk)
	assert_ne(eng.ball.owner_id, gk.id, "the keeper never released a held ball")


func test_the_short_kick_needs_every_gate() -> void:
	assert_true(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": true, "mate_near": true}),
		"a short kick that met every gate was refused")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.5,
		"pressure": 0.5, "roll": true, "mate_near": true}),
		"a short kick passed below the possession gate")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 1.2, "roll": true, "mate_near": true}),
		"a short kick passed with too much pressure")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": false, "mate_near": true}),
		"a short kick passed with a failed roll")
	assert_false(MatchKeeperChecks._short_allowed({"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": true, "mate_near": false}),
		"a short kick passed with no outlet")


func test_a_back_pass_is_played_with_the_feet() -> void:
	var played := 0
	for seed_in in range(TRIES):
		var eng := _eng(seed_in + 500)
		var gk = _gk(eng, 0)
		_put(gk, eng.own_goal_pos(0) + Vector2(6.0, 0.0))
		var mate = _outfield(eng, 0)
		eng.ball.owner_id = -1
		eng.ball.pos = gk.pos + Vector2(0.5, 0.0)
		eng.ball.vel = Vector2(4.0, 0.0)
		eng.ball.last_play_team = 0
		eng.ball.last_play_kind = "kick"
		eng.ball.last_play_id = mate.id
		eng.ball.shot_team = -1
		eng._claim_keeper_window(false)
		if eng.ball.owner_id == gk.id:
			played += 1
			assert_lt(gk.hand_since, 0.0, "the keeper claimed a back pass with his hands")
			assert_ne(str(eng.restart.get("type", "")), "free_kick",
				"the AI whistle-fouled a back pass instead of playing it")
	assert_gt(played, 0, "the keeper never brought a back pass under control with his feet")


func test_the_short_kick_audit_is_clean_under_all_gates() -> void:
	assert_eq(MatchKeeperChecks.audit("release", {"short": true, "possession": 0.6,
		"pressure": 0.5, "roll": true, "mate_near": true}).get("breaches", []).size(), 0,
		"a fully-gated short kick was faulted")
	assert_eq(MatchKeeperChecks.audit("release", {"short": false}).get("breaches", []).size(), 0,
		"a punt was faulted")


func test_the_claim_oracle_is_clean_for_a_legal_catch() -> void:
	var clean := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": true, "restart": "", "indirect": false, "last_team": 1,
		"keeper_team": 0, "last_kind": "kick", "last_id": 900, "keeper_id": 0})
	assert_eq((clean["breaches"] as Array).size(), 0, "a legal catch was faulted")
	var no_hands := MatchKeeperChecks.audit("claim", {"hands_used": false})
	assert_eq((no_hands["breaches"] as Array).size(), 0, "a foot-only touch was faulted")


func test_the_claim_oracle_faults_every_offence() -> void:
	var outside := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": false,
		"saved": true, "restart": "", "indirect": false, "last_team": 1,
		"keeper_team": 0, "last_kind": "kick", "last_id": 900, "keeper_id": 0})
	assert_eq(str((outside["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_AREA,
		"an outside-the-box save was not faulted under the area rule")
	var direct := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": false,
		"saved": false, "restart": "free_kick", "indirect": false, "last_team": 1,
		"keeper_team": 0, "last_kind": "kick", "last_id": 900, "keeper_id": 0})
	assert_eq((direct["breaches"] as Array).size(), 0, "a direct free kick outside was faulted")
	var back := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": false, "restart": "free_kick", "indirect": true, "last_team": 0,
		"keeper_team": 0, "last_kind": "kick", "last_id": 3, "keeper_id": 0})
	assert_eq((back["breaches"] as Array).size(), 0, "a properly sanctioned back pass was faulted")
	var rehandle := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": false, "restart": "free_kick", "indirect": true, "last_team": 0,
		"keeper_team": 0, "last_kind": "parry", "last_id": 0, "keeper_id": 0})
	assert_eq((rehandle["breaches"] as Array).size(), 0, "a properly sanctioned re-handle was faulted")


func test_the_claim_oracle_faults_unsanctioned_teammate_touches() -> void:
	var ban := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": false, "restart": "", "indirect": false, "last_team": 0,
		"keeper_team": 0, "last_kind": "kick", "last_id": 3, "keeper_id": 0})
	assert_eq(str((ban["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_BAN,
		"a teammate's kick handled in the box was not faulted as a save")
	var rehandle := MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
		"saved": false, "restart": "", "indirect": false, "last_team": 0,
		"keeper_team": 0, "last_kind": "parry", "last_id": 0, "keeper_id": 0})
	assert_eq(str((rehandle["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_REHANDLE,
		"a keeper re-handling his own release was not faulted as a save")


func test_the_eight_hold_and_release_oracles_fault_each_offence() -> void:
	var eight := MatchKeeperChecks.audit("eight", {"hands_used": true, "hand_seconds": 9.0})
	assert_eq(str((eight["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_EIGHT,
		"a long hold without a nearer-flag corner was not faulted")
	var hold := MatchKeeperChecks.audit("hold", {"holding": true, "stripped": true})
	assert_eq(str((hold["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_HOLD,
		"a keeper stripped while holding the ball was not faulted")
	var short := MatchKeeperChecks.audit("release", {"short": true, "possession": 0.5,
		"pressure": 0.5, "roll": true, "mate_near": true})
	assert_eq(str((short["breaches"] as Array)[0]["id"]), MatchKeeperChecks.ID_SHORT,
		"a short kick under the possession gate was not faulted")


func test_the_decide_oracle_only_faults_an_elected_claim() -> void:
	assert_eq((MatchKeeperChecks.audit("decide", {"attempted_illegal": false}).get("breaches", []) as Array).size(),
		0, "a legal decision was faulted")
	assert_eq(str((MatchKeeperChecks.audit("decide", {"attempted_illegal": true}).get("breaches", []) as Array)[0]["id"]),
		MatchKeeperChecks.ID_AVOID, "an illegal elected claim slipped the decide rule")


func test_the_eight_oracle_passes_a_nearer_flag_corner() -> void:
	assert_eq((MatchKeeperChecks.audit("eight", {"hands_used": true, "hand_seconds": 9.0,
		"restart": "corner", "corner_side_ok": true}).get("breaches", []) as Array).size(),
		0, "a correct eight-second corner was faulted")
	assert_eq((MatchKeeperChecks.audit("eight", {"hands_used": false, "hand_seconds": 9.0}).get("breaches", []) as Array).size(),
		0, "a non-hand touch was faulted for time")


func test_the_hold_oracle_passes_a_clean_hold() -> void:
	assert_eq((MatchKeeperChecks.audit("hold", {"holding": true, "stripped": false}).get("breaches", []) as Array).size(),
		0, "a held catch that was not stripped was faulted")
	assert_eq((MatchKeeperChecks.audit("hold", {"holding": false, "stripped": true}).get("breaches", []) as Array).size(),
		0, "an unheld ball was faulted as a strip")


func test_the_keeper_audit_rejects_an_unknown_scope() -> void:
	var report := MatchKeeperChecks.audit("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope reported success")


func test_the_keeper_release_audit_rides_the_distribution() -> void:
	var eng := _eng(41)
	var gk = _gk(eng, 0)
	var style: Dictionary = eng.style_of(0).duplicate()
	style["possession"] = 0.2
	eng.live_style[0] = style
	for q in eng.players:
		if q.team == 1 and not q.is_gk:
			q.pos = Vector2(eng.L - 2.0, 2.0 + float(q.id % 40))
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			q.pos = gk.pos + Vector2(2.0, 1.0 + float(q.id % 5))
	eng.ball.owner_id = gk.id
	eng.ball.pos = gk.pos
	gk.has_ball = true
	gk.action_t = 0.0
	eng.brain.on_ball.reset_state()
	eng.brain.on_ball._gk_distribute(gk)
	assert_ne(eng.ball.owner_id, gk.id, "a low-possession keeper never punted")


func test_the_keeper_hand_offence_names_each_case() -> void:
	var eng := _eng(42)
	var gk = _gk(eng, 0)
	var mate = _outfield(eng, 0)
	gk.pos = eng.own_goal_pos(0) + Vector2(6.0, 0.0)
	eng.ball.pos = gk.pos
	eng.ball.last_play_team = 0
	eng.ball.last_play_kind = "kick"
	eng.ball.last_play_id = mate.id
	assert_eq(eng.keeper_hand_offence(gk), "back_pass", "a teammate's kick was not a back pass")
	eng.ball.last_play_kind = "throw_in"
	assert_eq(eng.keeper_hand_offence(gk), "throw_in", "a teammate's throw-in was not read")
	eng.ball.last_play_id = gk.id
	eng.ball.last_play_kind = "kick"
	assert_eq(eng.keeper_hand_offence(gk), "rehandle", "a re-handle was not read")
	eng.ball.last_play_team = 1
	assert_eq(eng.keeper_hand_offence(gk), "", "an opponent's kick was read as a back pass")
	gk.pos = eng.own_goal_pos(0) + Vector2(20.0, 0.0)
	eng.ball.pos = gk.pos
	assert_eq(eng.keeper_hand_offence(gk), "outside_box", "outside the area was not an offence")

