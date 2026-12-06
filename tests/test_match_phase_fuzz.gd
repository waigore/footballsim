extends GdToolsTest


const SEEDS := 200
const PLANTS := "data/match_phase_plants.json"
const REGISTRY := "data/match_phase_constraints.json"


func before_all() -> void:
	MatchPhaseConstraints.assert_on_breach = false


func after_all() -> void:
	MatchPhaseConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _kickoff(score: Array, half: int, team: int, conceded: int) -> Dictionary:
	return {"phase": "restart", "scope": "kickoff", "half": half, "score": score.duplicate(),
		"kickoff_team": team, "goal_conceded_by": conceded,
		"restart": {"type": "kickoff", "team": team,
			"pos": Vector2(52.5, 34.0), "last_touch": -1}}


func _spot(kind: String, team: int) -> Vector2:
	match kind:
		"throw_in":
			return Vector2(30.0, 0.0)
		"corner":
			return Vector2(105.0, 0.0)
		"goal_kick":
			return Vector2(5.5, 34.0)
		"penalty":
			return Vector2(94.0, 34.0)
	return Vector2(52.5, 34.0)


func _sequence(seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var score := [0, 0]
	var half := 1
	var steps: Array = []
	steps.append(_kickoff(score, half, rng.randi_range(0, 1), -1))
	steps.append({"phase": "play", "half": half, "score": score.duplicate()})
	var actions := rng.randi_range(4, 14)
	for _i in range(actions):
		var roll := rng.randi_range(0, 9)
		if roll < 5:
			var kind: String = ["throw_in", "corner", "goal_kick", "free_kick", "penalty"][
				rng.randi_range(0, 4)]
			var last_touch := rng.randi_range(0, 1)
			var team := 1 - last_touch
			var spot := _spot(kind, team)
			var restart := {"type": kind, "team": team, "pos": spot,
				"last_touch": last_touch, "fresh": true,
				"base_delay": MatchRestarts.wait_for(kind),
				"timer": MatchRestarts.wait_for(kind)}
			restart["taker"] = {"id": 7, "team": team, "gk": kind == "goal_kick",
				"sent_off": false, "number": 5, "dist": 1.0}
			restart["outfield"] = [{"id": 7, "number": 5, "dist": 1.0},
				{"id": 8, "number": 9, "dist": 3.0}]
			if kind == "throw_in":
				restart["opponents"] = [rng.randf_range(2.0, 12.0), rng.randf_range(2.0, 20.0)]
			if kind == "corner" or kind == "free_kick":
				restart["gaps"] = [{"gap": rng.randf_range(9.2, 20.0), "x": 50.0,
					"y": 10.0, "own_x": 0.0}]
			if kind == "corner":
				var sign_y := -1.0 if spot.y <= 34.0 else 1.0
				restart["kick"] = {"kind": "cross", "routine": "far_post",
					"aim": Vector2(99.5, 34.0 - sign_y * 5.5)}
			if kind == "free_kick":
				restart["kick"] = {"kind": "pass", "routine": "worked",
					"indirect": false, "distance": 40.0, "aim": spot}
			if kind == "kickoff":
				restart["hold"] = {"clock": 0.0, "margin": 0, "wasting": 0.0,
					"read": 0.5, "limit": 2700.0, "taker": true, "value": 0.0}
			steps.append({"phase": "restart", "half": half, "score": score.duplicate(),
				"restart": restart})
			steps.append({"phase": "play", "half": half, "score": score.duplicate()})
		elif roll < 8:
			var conceding := rng.randi_range(0, 1)
			score[1 - conceding] = int(score[1 - conceding]) + 1
			steps.append({"phase": "goal", "half": half, "score": score.duplicate(),
				"goal": true, "goal_conceded_by": conceding})
			steps.append(_kickoff(score, half, conceding, conceding))
			steps.append({"phase": "play", "half": half, "score": score.duplicate()})
		else:
			steps.append({"phase": "play", "half": half, "score": score.duplicate()})
	steps.append({"phase": "half_time", "half": half, "score": score.duplicate()})
	half += 1
	steps.append(_kickoff(score, half, 0, -1))
	steps.append({"phase": "play", "half": half, "score": score.duplicate()})
	steps.append({"phase": "full_time", "half": half, "score": score.duplicate(),
		"finished": true})
	return steps


func test_generated_sequences_keep_the_phase_facts() -> void:
	for seed in range(1, SEEDS + 1):
		var report := MatchPhaseConstraints.replay(_sequence(seed))
		assert_true(bool(report.get("ok", false)),
			"seed %d reported %s" % [seed, JSON.stringify(_ids(report))])


func _json_object(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


func _plant_cases() -> Array:
	var illegal := [_kickoff([0, 0], 1, 0, -1), {"phase": "goal", "half": 1,
		"score": [0, 1], "goal": true, "goal_conceded_by": 0}]
	var wrong_kickoff := [{"phase": "goal", "half": 1, "score": [0, 1], "goal": true,
		"goal_conceded_by": 0}, _kickoff([0, 1], 1, 1, 0)]
	var open_gate := [{"phase": "et_break", "half": 2, "score": [0, 0]},
		_kickoff([0, 0], 3, 0, -1)]
	open_gate[1]["requires_winner"] = false
	var wrong_restart := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "throw_in", "team": 0, "pos": Vector2(30.0, 0.0),
			"last_touch": 0}}]
	var score_drift := [{"phase": "play", "half": 1, "score": [2, 0], "goals_home": 0}]
	var returned := [{"phase": "play", "half": 1, "score": [0, 0], "sent_off": [1]},
		{"phase": "play", "half": 1, "score": [0, 0], "sent_off": []}]
	var goal_then_play := [{"phase": "goal", "half": 1, "score": [0, 1], "goal": true,
		"goal_conceded_by": 0}, {"phase": "play", "half": 1, "score": [0, 1]}]
	var wrong_half_gate := [{"phase": "play", "half": 2, "score": [0, 0]},
		{"phase": "half_time", "half": 2, "score": [0, 0]}]
	var possession_drift := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "kickoff", "team": 1, "pos": Vector2(52.5, 34.0),
			"last_touch": -1}, "possession_team": 0}]
	var short_plays_on := [{"phase": "play", "half": 1, "score": [0, 0],
		"on_pitch": [6, 11], "abandoned": false}]
	var wrong_award := [{"phase": "full_time", "half": 2, "score": [2, 1],
		"finished": true, "on_pitch": [6, 11], "abandoned": true,
		"abandon_reason": "forfeit", "abandon_live": [2, 1]}]
	var keeper_corner := [{"phase": "goal", "half": 1, "score": [1, 0], "goal": true,
		"goal_conceded_by": 1, "own_goal": false, "last_touch_team": 1,
		"last_touch_keeper": true, "scorer_team": 0}]
	var penalty_own := [{"phase": "goal", "half": 1, "score": [1, 0], "goal": true,
		"goal_conceded_by": 1, "own_goal": true, "penalty": true,
		"last_touch_team": 1, "scorer_team": 1, "taker_id": 7, "last_touch_id": 7}]
	var throw_in_crowd := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "throw_in", "team": 0, "pos": Vector2(30.0, 0.0),
			"last_touch": 1, "opponents": [1.2, 6.0]}}]
	var wrong_taker := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "corner", "team": 0, "pos": Vector2(105.0, 0.0),
			"last_touch": 1, "fresh": true,
			"taker": {"id": 9, "team": 0, "gk": false, "sent_off": false, "number": 3,
				"dist": 20.0},
			"outfield": [{"id": 8, "number": 2, "dist": 1.0},
				{"id": 9, "number": 3, "dist": 20.0}]}}]
	var ring_crowd := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "corner", "team": 0, "pos": Vector2(105.0, 0.0),
			"last_touch": 1,
			"gaps": [{"gap": 5.0, "x": 100.0, "y": 3.0, "own_x": 0.0}]}}]
	var near_post_wrong := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "corner", "team": 0, "pos": Vector2(105.0, 0.0),
			"last_touch": 1, "kick": {"kind": "cross", "routine": "near_post",
				"aim": Vector2(99.5, 39.5)}}}]
	var short_foul_wait := [{"phase": "restart", "half": 1, "score": [0, 0],
		"restart": {"type": "free_kick", "team": 0, "pos": Vector2(60.0, 34.0),
			"base_delay": 1.0, "timer": 1.0}}]
	var lead_hold_short := [{"phase": "restart", "half": 2, "score": [1, 0],
		"restart": {"type": "free_kick", "team": 0, "pos": Vector2(60.0, 34.0),
			"hold": {"clock": 4400.0, "margin": 1, "wasting": 0.9, "read": 0.5,
				"limit": 5400.0, "taker": true, "value": 0.5}}}]
	return [
		{"name": "illegal_phase_transition", "id": MatchPhaseConstraints.ID_TRANSITION,
			"steps": illegal},
		{"name": "goal_wrong_kickoff", "id": MatchPhaseConstraints.ID_GOAL,
			"steps": wrong_kickoff},
		{"name": "goal_before_its_kickoff", "id": MatchPhaseConstraints.ID_GOAL,
			"steps": goal_then_play},
		{"name": "open_period_gate", "id": MatchPhaseConstraints.ID_GATE,
			"steps": open_gate},
		{"name": "half_gate_closes_wrong_half", "id": MatchPhaseConstraints.ID_GATE,
			"steps": wrong_half_gate},
		{"name": "restart_wrong_cause", "id": MatchPhaseConstraints.ID_RESTART,
			"steps": wrong_restart},
		{"name": "possession_kept_after_restart", "id": MatchPhaseConstraints.ID_RESTART,
			"steps": possession_drift},
		{"name": "score_drift", "id": MatchPhaseConstraints.ID_SCORE,
			"steps": score_drift},
		{"name": "sendoff_returns", "id": MatchPhaseConstraints.ID_SENDOFF,
			"steps": returned},
		{"name": "short_side_plays_on", "id": MatchPhaseConstraints.ID_FLOOR,
			"steps": short_plays_on},
		{"name": "abandon_keeps_short_lead", "id": MatchPhaseConstraints.ID_AWARD,
			"steps": wrong_award},
		{"name": "keeper_last_touch_not_an_own_goal", "id": MatchPhaseConstraints.ID_GOAL_CREDIT,
			"steps": keeper_corner},
		{"name": "penalty_held_and_carried_in", "id": MatchPhaseConstraints.ID_PENALTY_GOAL,
			"steps": penalty_own},
		{"name": "throw_in_crowd", "id": MatchPhaseConstraints.ID_STANDOFF,
			"steps": throw_in_crowd},
		{"name": "nearest_outfielder_took_the_corner", "id": MatchPhaseConstraints.ID_TAKER,
			"steps": wrong_taker},
		{"name": "ring_opponent_inside_the_corner", "id": MatchPhaseConstraints.ID_RING,
			"steps": ring_crowd},
		{"name": "near_post_aimed_the_other_way", "id": MatchPhaseConstraints.ID_KICK,
			"steps": near_post_wrong},
		{"name": "foul_free_kick_waited_1s", "id": MatchPhaseConstraints.ID_WAIT,
			"steps": short_foul_wait},
		{"name": "leading_side_ignored_time_wasting", "id": MatchPhaseConstraints.ID_HOLD,
			"steps": lead_hold_short},
		{"name": "keeper_caught_outside_his_box", "id": MatchKeeperChecks.ID_AREA,
			"oracle": "keeper"},
		{"name": "keeper_caught_a_back_pass", "id": MatchKeeperChecks.ID_BAN,
			"oracle": "keeper"},
		{"name": "keeper_caught_a_throw_in", "id": MatchKeeperChecks.ID_BAN,
			"oracle": "keeper"},
		{"name": "keeper_re_handled_his_release", "id": MatchKeeperChecks.ID_REHANDLE,
			"oracle": "keeper"},
		{"name": "keeper_held_past_eight_seconds", "id": MatchKeeperChecks.ID_EIGHT,
			"oracle": "keeper"},
		{"name": "keeper_ai_elected_a_banned_claim", "id": MatchKeeperChecks.ID_AVOID,
			"oracle": "keeper"},
		{"name": "keeper_held_ball_stripped", "id": MatchKeeperChecks.ID_HOLD,
			"oracle": "keeper"},
		{"name": "keeper_short_kick_without_gates", "id": MatchKeeperChecks.ID_SHORT,
			"oracle": "keeper"},
		{"name": "out_touched_after_crossing", "id": MatchPhaseConstraints.ID_OUT,
			"oracle": "out"},
		{"name": "out_past_the_runoff", "id": MatchPhaseConstraints.ID_COAST,
			"oracle": "out"},
		{"name": "out_snapped_mid_coast", "id": MatchPhaseConstraints.ID_OUT_SNAP,
			"oracle": "out"},
		{"name": "out_goal_line_kind", "id": MatchPhaseConstraints.ID_OUT_KIND,
			"oracle": "out"},
		{"name": "out_spot_line", "id": MatchPhaseConstraints.ID_OUT_SPOT,
			"oracle": "out"},
		{"name": "offside_misplaced", "id": MatchPhaseOffside.ID_POSITION,
			"oracle": "offside"},
		{"name": "offside_position_only", "id": MatchPhaseOffside.ID_INVOLVEMENT,
			"oracle": "offside"},
		{"name": "offside_reset_missed", "id": MatchPhaseOffside.ID_RESET,
			"oracle": "offside"},
		{"name": "offside_from_restart", "id": MatchPhaseOffside.ID_RESTART,
			"oracle": "offside"},
		{"name": "two_whistles", "id": MatchPhaseOffside.ID_ONE_WHISTLE,
			"oracle": "offside"},
		{"name": "offside_whistle_no_involvement", "id": MatchPhaseOffside.ID_INVOLVEMENT,
			"oracle": "offside"},
		{"name": "offside_block_reset", "id": MatchPhaseOffside.ID_RESET,
			"oracle": "offside"},
		{"name": "offside_direct_restart", "id": MatchPhaseOffside.ID_RESTART,
			"oracle": "offside"},
	]


func _offside_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseOffside.clear()
	var eng := _probe()
	var passer = null
	var runner = null
	var defender = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			if passer == null:
				passer = p
			elif runner == null:
				runner = p
		elif p.team == 1 and not p.is_gk and defender == null:
			defender = p
	var found: Array = []
	match name:
		"offside_misplaced":
			passer.pos = Vector2(60.0, 34.0)
			eng.ball.pos = passer.pos
			for p in eng.players:
				if p.team == 1:
					p.pos = Vector2(72.0, 34.0)
			runner.pos = Vector2(40.0, 34.0)
			runner.offside_flag = true
			eng.offside_phase_team = 0
			found = MatchPhaseOffside.audit(eng, "mark", {"kicker": passer.id})
		"offside_position_only":
			found = MatchPhaseOffside.position_only_whistle(false)
		"offside_reset_missed":
			eng.offside_phase_team = 0
			found = MatchPhaseOffside.audit(eng, "claim",
				{"claimant": defender.id, "phase_team": 0})
		"offside_from_restart":
			runner.offside_flag = true
			eng.offside_phase_team = 0
			found = MatchPhaseOffside.audit(eng, "restart", {"kind": "free_kick"})
		"two_whistles":
			runner.offside_flag = true
			found = MatchPhaseOffside.audit(eng, "whistle", {"reason": "challenge",
				"player": passer.id})
		"offside_whistle_no_involvement":
			found = MatchPhaseOffside.position_only_whistle(false)
		"offside_block_reset":
			runner.offside_flag = true
			eng.offside_phase_team = 0
			var before: int = int(eng.offside_phases)
			eng.offside_phase_team = -1
			found = MatchPhaseOffside.audit(eng, "keep", {"phase_team": 0,
				"flags": [int(runner.id)]})
			eng.offside_phases = before
		"offside_direct_restart":
			var phases: int = int(eng.offside_phases)
			eng.offside_phases = phases + 1
			found = MatchPhaseOffside.audit(eng, "exempt", {"kind": "corner",
				"phases": phases})
			eng.offside_phases = phases
	MatchPhaseConstraints.enabled = false
	var out: Array = []
	for item in found:
		var id := str(Dictionary(item).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out


func _out_plant_ids(name: String) -> Array:
	MatchPhaseConstraints.enabled = true
	MatchPhaseConstraints.clear()
	var eng := _probe()
	eng.ball.last_touch_team = 0
	var found: Array = []
	match name:
		"out_touched_after_crossing":
			eng.ball.pos = Vector2(30.0, -0.4)
			eng._lock_ball_out()
			MatchPhaseConstraints.clear()
			eng.ball.last_touch_id += 1
			found = MatchPhaseConstraints.audit("out", eng).get("breaches", [])
		"out_past_the_runoff":
			eng.ball.pos = Vector2(30.0, -0.4)
			eng._lock_ball_out()
			MatchPhaseConstraints.clear()
			eng.ball.pos.y = -3.2
			found = MatchPhaseConstraints.audit("out", eng).get("breaches", [])
		"out_snapped_mid_coast":
			var facts := _throw_in_facts(0.5, 5.0)
			eng._start_restart("throw_in", 1, Vector2(30.0, 0.0), false, facts)
			found = MatchPhaseConstraints.breaches()
		"out_goal_line_kind":
			var wrong := _throw_in_facts(3.0, 0.0)
			wrong["line"] = "goal_line"
			wrong["axis"] = "x"
			wrong["side"] = 105.0
			wrong["cross"] = Vector2(105.0, 10.0)
			wrong["kind"] = "goal_kick"
			wrong["defender"] = 1
			eng.ball.last_touch_team = 0
			eng._start_restart("corner", 0, Vector2(105.0, 0.0), false, wrong)
			found = MatchPhaseConstraints.breaches()
		"out_spot_line":
			var moved := _throw_in_facts(3.0, 0.0)
			moved["line"] = "goal_line"
			moved["axis"] = "x"
			moved["side"] = 105.0
			moved["cross"] = Vector2(105.0, 30.0)
			moved["kind"] = "corner"
			moved["team"] = 0
			moved["defender"] = 1
			moved["last_touch"] = 1
			eng.ball.last_touch_team = 1
			eng._start_restart("corner", 0, Vector2(105.0, 60.0), false, moved)
			found = MatchPhaseConstraints.breaches()
	MatchPhaseConstraints.enabled = false
	return _out_ids(found)


func _keeper_plant_ids(name: String) -> Array:
	MatchKeeperChecks.enabled = true
	MatchKeeperChecks.clear()
	var found: Array = []
	match name:
		"keeper_caught_outside_his_box":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": false,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 1, "keeper_team": 0, "last_kind": "kick", "last_id": 7,
				"keeper_id": 0}).get("breaches", [])
		"keeper_caught_a_back_pass":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 0, "keeper_team": 0, "last_kind": "kick", "last_id": 3,
				"keeper_id": 0}).get("breaches", [])
		"keeper_caught_a_throw_in":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 0, "keeper_team": 0, "last_kind": "throw_in", "last_id": 3,
				"keeper_id": 0}).get("breaches", [])
		"keeper_re_handled_his_release":
			found = MatchKeeperChecks.audit("claim", {"hands_used": true, "in_box": true,
				"saved": true, "restart": "", "indirect": false,
				"last_team": 0, "keeper_team": 0, "last_kind": "parry", "last_id": 0,
				"keeper_id": 0}).get("breaches", [])
		"keeper_held_past_eight_seconds":
			found = MatchKeeperChecks.audit("eight", {"hands_used": true,
				"hand_seconds": 9.0, "restart": "throw_in", "corner_side_ok": false}).get("breaches", [])
		"keeper_ai_elected_a_banned_claim":
			found = MatchKeeperChecks.audit("decide", {"attempted_illegal": true}).get("breaches", [])
		"keeper_held_ball_stripped":
			found = MatchKeeperChecks.audit("hold", {"holding": true, "stripped": true}).get("breaches", [])
		"keeper_short_kick_without_gates":
			found = MatchKeeperChecks.audit("release", {"short": true, "possession": 0.5,
				"pressure": 0.9, "roll": false, "mate_near": true}).get("breaches", [])
	MatchKeeperChecks.enabled = false
	var out: Array = []
	for item in found:
		var id := str(Dictionary(item).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out
	var clean := _sequence(7)
	assert_true(bool(MatchPhaseConstraints.replay(clean).get("ok", false)), "a clean sequence failed")
	for item in _plant_cases():
		var plant_case: Dictionary = item
		var tripped: Array
		if str(plant_case.get("oracle", "")) == "offside":
			tripped = _offside_plant_ids(str(plant_case["name"]))
		elif str(plant_case.get("oracle", "")) == "out":
			tripped = _out_plant_ids(str(plant_case["name"]))
		elif str(plant_case.get("oracle", "")) == "keeper":
			tripped = _keeper_plant_ids(str(plant_case["name"]))
		else:
			tripped = _ids(MatchPhaseConstraints.replay(plant_case["steps"]))
		assert_true(tripped.has(plant_case["id"]),
			"plant %s slipped: %s" % [plant_case["name"], JSON.stringify(tripped)])


func test_every_tiered_corpus_plant_is_driven_here() -> void:
	var driven: Array = []
	for item in _plant_cases():
		driven.append(str(Dictionary(item).get("name", "")))
	var tiers: Dictionary = {}
	for row in _json_object(REGISTRY).get("predicates", []):
		var predicate: Dictionary = row
		tiers[str(predicate.get("id", ""))] = predicate.get("tiers", [])
	var missing: Array = []
	for entry in _json_object(PLANTS).get("plants", []):
		var plant: Dictionary = entry
		if bool(plant.get("miss", false)):
			continue
		for raw_id in plant.get("expected", []):
			var owned: Array = tiers.get(str(raw_id), [])
			var name := str(plant.get("name", ""))
			if (owned.has("A") or owned.has("B")) and not driven.has(name) and not missing.has(name):
				missing.append(name)
	assert_true(missing.is_empty(),
		"tier A/B plants this fuzz never drives: %s" % JSON.stringify(missing))


func test_seeded_out_coasts_finish_with_a_clean_restart() -> void:
	for seed in range(1, 201):
		var eng := _probe()
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		if seed % 2 == 0:
			eng.ball.pos = Vector2(rng.randf_range(1.0, 104.0),
				-0.2 if seed % 4 == 0 else 68.2)
		else:
			eng.ball.pos = Vector2(105.0 if seed % 3 == 0 else 0.0,
				rng.randf_range(1.0, 67.0))
		eng.ball.vel = Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-6.0, 6.0))
		eng.ball.last_touch_team = rng.randi_range(-1, 1)
		eng._lock_ball_out()
		if not eng.out_of_play:
			continue
		var ticks := 0
		while eng.out_of_play and ticks < 600:
			eng._ball_physics(1.0 / 60.0)
			eng._update_out(1.0 / 60.0)
			ticks += 1
		assert_false(eng.restart.is_empty(), "seed %d never reached a restart" % seed)
		var out: Dictionary = eng.restart.get("out", {})
		var found := MatchPhaseOutConstraints.restart_checks(str(eng.restart["type"]),
			int(eng.restart["team"]), eng.restart["pos"], out)
		assert_true(found.is_empty(),
			"seed %d reported %s" % [seed, JSON.stringify(found)])


func _throw_in_facts(distance: float, speed: float) -> Dictionary:
	return {"line": "touchline", "axis": "y", "side": 0.0, "cross": Vector2(30.0, 0.0),
		"kind": "throw_in", "team": 1, "defender": -1, "last_touch": 0,
		"possession": 0, "loose": false, "distance": distance, "speed": speed}


func _out_ids(found: Array) -> Array:
	var ids: Array = []
	for item in found:
		var id := str(Dictionary(item).get("id", ""))
		if not ids.has(id):
			ids.append(id)
	return ids


func test_seeded_coast_bands_trip_only_past_the_runoff_or_a_near_stop() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, 201):
		rng.seed = seed
		var distance := rng.randf_range(0.0, 3.5)
		var speed := rng.randf_range(0.0, 0.2)
		var facts := _throw_in_facts(distance, speed)
		var found := MatchPhaseOutConstraints.restart_checks("throw_in", 1, Vector2(30.0, 0.0), facts)
		var ids := _out_ids(found)
		var should_snap := distance < MatchPhaseOutConstraints.OUT_RUNOFF_M - 0.01 \
			and speed > MatchPhaseOutConstraints.OUT_STOP_SPEED + 0.01
		assert_eq(ids.has(MatchPhaseOutConstraints.ID_OUT_SNAP), should_snap,
			"seed %d read %.2f m / %.2f m/s as %s" % [seed, distance, speed, ids])


func test_a_corrupt_out_restart_is_caught() -> void:
	var facts := _throw_in_facts(3.0, 0.0)
	var wrong_kind := MatchPhaseOutConstraints.restart_checks("corner", 1,
		Vector2(30.0, 0.0), facts)
	assert_true(_out_ids(wrong_kind).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"a throw-in wearing a corner's name slipped")
	var wrong_team := MatchPhaseOutConstraints.restart_checks("throw_in", 0,
		Vector2(30.0, 0.0), facts)
	assert_true(_out_ids(wrong_team).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"a throw-in to the touching side slipped")
	var wrong_spot := MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(31.0, 0.0), facts)
	assert_true(_out_ids(wrong_spot).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a throw-in off the crossing length slipped")
	var early := MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(30.0, 0.0), _throw_in_facts(0.8, 4.0))
	assert_true(_out_ids(early).has(MatchPhaseOutConstraints.ID_OUT_SNAP),
		"a snap inside the run-off slipped")


func test_the_out_oracle_reads_every_exit_shape() -> void:
	var corner := _throw_in_facts(3.0, 0.0)
	corner["line"] = "goal_line"
	corner["axis"] = "x"
	corner["side"] = 105.0
	corner["cross"] = Vector2(105.0, 10.0)
	corner["kind"] = "corner"
	corner["team"] = 0
	corner["defender"] = 1
	corner["last_touch"] = 1
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("corner", 0,
		Vector2(105.0, 60.0), corner)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a corner on the wrong flag slipped")
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("corner", 0,
		Vector2(104.0, 0.0), corner)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a corner off the crossed line slipped")
	var goal_kick := _throw_in_facts(3.0, 0.0)
	goal_kick["line"] = "goal_line"
	goal_kick["axis"] = "x"
	goal_kick["side"] = 0.0
	goal_kick["cross"] = Vector2(0.0, 20.0)
	goal_kick["kind"] = "goal_kick"
	goal_kick["team"] = 0
	goal_kick["defender"] = 0
	goal_kick["last_touch"] = 1
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("goal_kick", 0,
		Vector2(10.0, 10.0), goal_kick)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a goal kick off the six-yard line slipped")
	var wide := goal_kick.duplicate(true)
	wide["defender"] = -1
	wide["last_touch"] = -1
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("goal_kick", 0,
		Vector2(5.5, 34.0), wide)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"a goal-line exit with no defending side slipped")
	var unknown := _throw_in_facts(3.0, 0.0)
	unknown["line"] = "sideline"
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(30.0, 0.0), unknown)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an unknown exit line slipped")
	var aside := _throw_in_facts(3.0, 0.0)
	aside["last_touch"] = -1
	aside["loose"] = true
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 0,
		Vector2(30.0, 0.0), aside)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an untouched throw-in to the home side slipped")
	aside["loose"] = false
	aside["possession"] = 1
	assert_false(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 0,
		Vector2(30.0, 0.0), aside)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an untouched throw-in to the side without the ball was faulted")
	assert_true(_out_ids(MatchPhaseOutConstraints.restart_checks("throw_in", 1,
		Vector2(30.0, 0.0), aside)).has(MatchPhaseOutConstraints.ID_OUT_KIND),
		"an untouched throw-in to the side in possession slipped")
	corner["cross"] = Vector2(105.0, 0.0)
	assert_false(_out_ids(MatchPhaseOutConstraints.restart_checks("corner", 0,
		Vector2(105.0, 0.0), corner)).has(MatchPhaseOutConstraints.ID_OUT_SPOT),
		"a corner on its own flag was faulted")


func test_a_clean_sequence_over_extra_time_and_shootout_stays_green() -> void:
	var steps: Array = [
		_kickoff([0, 0], 1, 0, -1),
		{"phase": "play", "half": 1, "score": [0, 0]},
		{"phase": "half_time", "half": 1, "score": [0, 0]},
		_kickoff([0, 0], 2, 0, -1),
		{"phase": "play", "half": 2, "score": [0, 0]},
		{"phase": "et_break", "half": 2, "score": [0, 0]},
		{"phase": "restart", "scope": "kickoff", "half": 3, "score": [0, 0],
			"requires_winner": true, "extra_time_allowed": true, "kickoff_team": 0,
			"restart": {"type": "kickoff", "team": 0, "pos": Vector2(52.5, 34.0),
				"last_touch": -1}},
		{"phase": "play", "half": 3, "score": [0, 0], "requires_winner": true},
		{"phase": "et_break", "half": 3, "score": [0, 0], "requires_winner": true},
		{"phase": "restart", "scope": "kickoff", "half": 4, "score": [0, 0],
			"requires_winner": true, "extra_time_allowed": true, "kickoff_team": 0,
			"restart": {"type": "kickoff", "team": 0, "pos": Vector2(52.5, 34.0),
				"last_touch": -1}},
		{"phase": "play", "half": 4, "score": [0, 0], "requires_winner": true},
		{"phase": "shootout", "half": 4, "score": [0, 0], "requires_winner": true},
		{"phase": "full_time", "half": 4, "score": [0, 0], "requires_winner": true,
			"finished": true},
	]
	var report := MatchPhaseConstraints.replay(steps)
	assert_true(bool(report.get("ok", false)),
		"a clean extra-time sequence reported %s" % JSON.stringify(_ids(report)))


func test_seeded_offside_positions_match_the_order_of_the_three_inputs() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, 201):
		rng.seed = seed
		var ball := rng.randf_range(-5.0, 110.0)
		var second := rng.randf_range(-5.0, 110.0)
		var runner := rng.randf_range(-5.0, 110.0)
		var expected: bool = runner > ball + 0.35 and runner > 52.5 and runner > second + 0.45
		var got := MatchPhaseOffside.position_of(_probe(), 0, Vector2(runner, 34.0),
			Vector2(ball, 34.0), second)
		assert_eq(got, expected, "seed %d read position %s, not %s" % [seed, str(got), str(expected)])


func test_a_whistle_only_follows_defined_involvement() -> void:
	for seed in range(1, 201):
		var involved := seed % 2 == 0
		var found := MatchPhaseOffside.position_only_whistle(involved)
		assert_eq(found.is_empty(), involved,
			"seed %d judged involvement %s wrongly" % [seed, str(involved)])


func _probe() -> MatchEngine:
	var eng := MatchEngine.new(1)
	eng.phase = "play"
	eng.ball.owner_id = -1
	return eng

