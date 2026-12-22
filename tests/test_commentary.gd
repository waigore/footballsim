extends GdToolsTest


const MAX_LEN := 92

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	return r

func test_shot_names_shooter_and_varies() -> void:
	var rng := _rng()
	var seen := {}
	for i in range(40):
		var line: String = Commentary.shot(rng, "B. Šeško", 26.0 - float(i % 8) * 3.0,
			0.05 + float(i % 10) * 0.08, float(i % 5) * 0.15, "shot")
		assert_true(line.contains("Šeško"), "shot line lost the shooter: " + line)
		assert_lte(line.length(), MAX_LEN, "shot line too long: " + line)
		seen[line] = true
	assert_gte(seen.size(), 4, "shot commentary does not vary")

func test_header_reads_as_a_header() -> void:
	var line: String = Commentary.shot(_rng(), "E. Haaland", 9.0, 0.2, 0.2, "header")
	assert_true(line.contains("head"), "header line does not read as a header: " + line)

func test_save_names_keeper() -> void:
	for how in ["hold", "parry", "goal_line"]:
		var line: String = Commentary.save(_rng(), "S. Lammens", "E. Haaland", how, 0.45)
		assert_true(line.contains("Lammens"), "save line lost the keeper: " + line)
		assert_lte(line.length(), MAX_LEN, "save line too long: " + line)

func test_goal_carries_score_and_context() -> void:
	var level: String = Commentary.goal(_rng(), "B. Fernandes", "Amad", false, "MUN", "MUN", "MCI", 1, 1, 30)
	assert_true(level.contains("Fernandes"), "goal line lost the scorer: " + level)
	assert_true(level.contains("MUN 1-1 MCI"), "goal line lost the score: " + level)
	assert_true(level.contains("Level"), "equaliser not read as a leveller: " + level)
	var late: String = Commentary.goal(_rng(), "B. Šeško", "", false, "MUN", "MUN", "MCI", 2, 0, 89)
	assert_true(late.contains("Late drama"), "89th-minute goal not called late: " + late)
	var og: String = Commentary.goal(_rng(), "D. Dalot", "", true, "MUN", "MUN", "MCI", 2, 1, 55)
	assert_true(og.begins_with("OWN GOAL!"), "own goal line wrong: " + og)

func test_a_goal_reads_the_score_home_first() -> void:
	var away: String = Commentary.goal(_rng(), "G. Evans", "Z. Scutt", false, "BUR", "MKD", "BUR", 1, 2, 60)
	assert_true(away.contains("MKD 1-2 BUR"),
		"an away goal printed the score the other way round: " + away)
	assert_true(away.contains("BUR lead"), "an away lead named the wrong club: " + away)
	var home: String = Commentary.goal(_rng(), "R. Silver", "", false, "MKD", "MKD", "BUR", 1, 0, 20)
	assert_true(home.contains("MKD 1-0 BUR"), "a home goal lost the fixture order: " + home)
	assert_true(home.contains("MKD lead"), "a home lead named the wrong club: " + home)

func test_block_names_both_players() -> void:
	var line: String = Commentary.block(_rng(), "L. Yoro", "E. Haaland")
	assert_true(line.contains("Yoro") and line.contains("Haaland"), "block line lost a name: " + line)

func test_restart_wait_names_team() -> void:
	var line: String = CommentaryRestarts.restart(_rng(), "corner", "NFO", "", true)
	assert_true(line.contains("NFO"), "restart wait line lost the team: " + line)
	assert_lte(line.length(), MAX_LEN, "restart line too long: " + line)

func test_restart_delay_reads_as_a_referee_watch_cue() -> void:
	for kind in ["throw_in", "corner", "goal_kick", "free_kick"]:
		_each(func(i): return CommentaryRestarts.restart_delay(_rng(), kind, "NFO", "B. Johnson"), 8, "referee")
	var rendered: String = CommentaryRender.render("restart_delay", 3,
		{"restart": "corner", "team_short": "NFO", "taker": "B. Johnson"})
	assert_true(rendered.contains("referee"), "the restart delay cue lost the referee: " + rendered)
	assert_lte(rendered.length(), MAX_LEN, "restart delay cue too long: " + rendered)

func test_live_line_describes_state() -> void:
	var carrier := {"name": "A. Garnacho", "pressure": 0.2}
	var line: String = CommentaryLive.line({
		"phase": "play", "team_short": "MUN", "other_short": "MCI",
		"home_short": "MUN", "away_short": "MCI", "home_goals": 0, "away_goals": 0,
		"clock": 1200.0, "attacking_x": 62.0, "ball_pos": Vector2(62.0, 34.0),
		"owner": true, "owner_name": str(carrier["name"]), "owner_is_gk": false,
		"pressure": float(carrier["pressure"]),
	})
	assert_ne(line, "", "live line is empty")
	assert_true(line.contains(str(carrier["name"])) or line.contains("MUN"),
		"live line lost the side in possession: " + line)
	assert_lte(line.length(), MAX_LEN, "live line too long: " + line)


func _each(builder: Callable, count: int, must_contain: String) -> void:

	for i in range(count):
		var line: String = builder.call(i)
		assert_true(line.contains(must_contain), "a line lost \"%s\": %s" % [must_contain, line])
		assert_lte(line.length(), MAX_LEN, "line too long: " + line)

func test_save_lines_cover_hold_parry_and_the_goal_line() -> void:
	for how in ["hold", "parry", "goal_line"]:
		_each(func(i): return Commentary.save(_rng(), "A. Onana", "E. Haaland", how, 0.05 + 0.1 * i), 12, "Onana")
	_each(func(i): return Commentary.save(_rng(), "A. Onana", "", "hold", 0.5), 6, "Onana")

func test_goal_lines_read_leads_assists_and_late_winners() -> void:
	_each(func(i): return Commentary.goal(_rng(), "B. Šeško", "Bruno", false, "MUN", "MUN", "MCI", 2, 0, 30), 8, "Šeško")


	var assisted: String = Commentary.goal(_rng(), "B. Šeško", "Bruno", false, "MUN", "MUN", "MCI", 1, 2, 30)
	assert_true(assisted.to_lower().contains("bruno"), "an assist was dropped from the goal line: " + assisted)
	var lead: String = Commentary.goal(_rng(), "B. Šeško", "", false, "MUN", "MUN", "MCI", 2, 1, 30)
	assert_true(lead.contains("MUN lead"), "a goal that puts a side ahead was not read as a lead: " + lead)

func test_foul_lines_read_penalties_and_free_kicks() -> void:
	_each(func(i): return Commentary.foul(_rng(), "D. Dalot", "E. Haaland", true), 8, "Haaland")
	_each(func(i): return Commentary.foul(_rng(), "D. Dalot", "E. Haaland", false), 8, "Dalot")

func test_card_lines_cover_every_kind() -> void:
	for kind in ["yellow", "red", "red_second"]:
		_each(func(i): return Commentary.card(_rng(), "L. Yoro", kind), 8, "Yoro")

func test_clearance_lines_read_headed_or_hoofed() -> void:
	_each(func(i): return Commentary.clearance(_rng(), "M. Škriniar", true), 6, "Škriniar")
	_each(func(i): return Commentary.clearance(_rng(), "M. Škriniar", false), 6, "Škriniar")

func test_handball_lines_read_the_box() -> void:
	_each(func(i): return Commentary.handball(_rng(), "D. Dalot", true), 6, "Dalot")
	_each(func(i): return Commentary.handball(_rng(), "D. Dalot", false), 6, "Dalot")

func test_injury_lines_read_whether_a_change_is_left() -> void:
	_each(func(i): return CommentaryBench.injury(_rng(), "L. Martínez", true), 6, "Martínez")
	_each(func(i): return CommentaryBench.injury(_rng(), "L. Martínez", false), 6, "Martínez")

func test_substitution_lines_name_manager_or_team() -> void:
	_each(func(i): return CommentaryBench.substitution(_rng(), "MUN", "R. Højlund", "C. Eriksen", "R. Amorim"),
		6, "Højlund")
	_each(func(i): return CommentaryBench.substitution(_rng(), "MUN", "R. Højlund", "C. Eriksen"), 6, "Højlund")


func test_substitution_batch_lines_read_double_triple_and_follow_on() -> void:
	for size in [2, 3]:
		var word := "double" if size == 2 else "triple"
		var line: String = CommentaryBench.substitution(_rng(), "MUN", "P. Foden",
			"B. Silva", "P. Guardiola", "tired", size, 0)
		assert_true(line.to_lower().contains(word),
			"a %s change lost its batch word: %s" % [word, line])
		assert_true(line.contains("Foden") and line.contains("Silva"),
			"a batch headline lost a player: " + line)
		assert_lte(line.length(), MAX_LEN, "batch headline too long: " + line)
		var fallback: String = CommentaryBench.substitution(_rng(), "MUN", "P. Foden",
			"B. Silva", "", "tired", size, 0)
		assert_true(fallback.contains("MUN"), "a nameless batch lost the team: " + fallback)
		assert_lte(fallback.length(), MAX_LEN, "team batch headline too long: " + fallback)
	for i in range(6):
		var follow: String = CommentaryBench.substitution(_rng(), "MUN", "J. Doku",
			"M. Kovačić", "P. Guardiola", "tired", 3, 1)
		assert_true(follow.contains("Doku") and follow.contains("Kovačić"),
			"a follow-on line lost a player: " + follow)
		assert_lte(follow.length(), MAX_LEN, "follow-on line too long: " + follow)

func test_restart_lines_cover_every_kind_and_the_wait() -> void:
	for kind in ["throw_in", "corner", "free_kick", "penalty", "kickoff"]:
		_each(func(i): return CommentaryRestarts.restart(_rng(), kind, "NFO", "M. Sels", false), 6, "NFO")

	_each(func(i): return CommentaryRestarts.restart(_rng(), "goal_kick", "NFO", "M. Sels", false), 6, "Sels")
	_each(func(i): return CommentaryRestarts.restart(_rng(), "goal_kick", "NFO", "", false), 6, "NFO")
	for kind in ["corner", "free_kick", "throw_in"]:
		_each(func(i): return CommentaryRestarts.restart(_rng(), kind, "NFO", "M. Sels", true), 6, "NFO")
	assert_true(CommentaryRestarts.restart(_rng(), "goal_kick", "NFO", "", false).begins_with("Goal kick"),
		"a goal kick with no named taker was not read as one")

func test_kickoff_cross_offside_and_penalty_lines_name_the_actor() -> void:
	_each(func(i): return CommentaryRestarts.kickoff(_rng(), "Manchester United"), 6, "Manchester United")
	_each(func(i): return Commentary.cross(_rng(), "A. Garnacho"), 8, "Garnacho")
	_each(func(i): return Commentary.offside(_rng(), "A. Garnacho"), 6, "Garnacho")
	_each(func(i): return CommentaryRestarts.penalty_taken(_rng(), "B. Fernandes"), 6, "Fernandes")

func test_half_time_and_full_time_read_the_score() -> void:
	var half: String = CommentaryRestarts.half_time(_rng(), "MUN", 2, "MCI", 1)
	assert_true(half.contains("MUN") and half.contains("MCI"), "half-time line lost a side: " + half)
	var draw: String = CommentaryRestarts.full_time(_rng(), "MUN", 1, "MCI", 1)
	assert_true(draw.contains("Honours even"), "a draw was not read as honours even: " + draw)
	var home: String = CommentaryRestarts.full_time(_rng(), "MUN", 3, "MCI", 1)
	assert_true(home.contains("MUN take it"), "a home win was not credited to the home side: " + home)
	var away: String = CommentaryRestarts.full_time(_rng(), "MUN", 1, "MCI", 2)
	assert_true(away.contains("MCI take it"), "an away win was not credited to the away side: " + away)

func test_tactics_line_names_the_manager_and_the_change() -> void:
	var line: String = CommentaryBench.tactics(_rng(), "R. Amorim", "MUN", ["press higher", "narrower"])
	assert_true(line.contains("Amorim"), "tactics line lost the manager: " + line)
	assert_true(line.contains("press higher"), "tactics line lost the change: " + line)
	var nothing: String = CommentaryBench.tactics(_rng(), "R. Amorim", "MUN", [])
	assert_true(nothing.contains("shape change"), "an empty change list was not described: " + nothing)

func test_live_line_reads_the_zone_and_the_scoreline() -> void:
	var base := {
		"phase": "play", "team_short": "MUN", "other_short": "MCI",
		"home_short": "MUN", "away_short": "MCI", "home_goals": 2, "away_goals": 0,
		"clock": 4700.0, "owner": true, "owner_name": "B. Fernandes",
		"owner_is_gk": false, "pressure": 0.1,
	}
	for pos in [Vector2(10.0, 34.0), Vector2(50.0, 34.0), Vector2(75.0, 34.0), Vector2(92.0, 5.0)]:
		var facts := base.duplicate()
		facts["ball_pos"] = pos
		facts["attacking_x"] = pos.x
		var line: String = CommentaryLive.line(facts)
		assert_true(line.contains("MUN 2-0 MCI"), "a late live line dropped the score: " + line)
	for kind in ["penalty", "corner", "throw_in", "goal_kick", "kickoff", "free_kick"]:
		var facts := base.duplicate()
		facts["phase"] = "restart"
		facts["restart"] = kind
		assert_ne(CommentaryLive.line(facts), "", "no live line for a " + kind)
	var loose := base.duplicate()
	loose["owner"] = false
	loose["ball_pos"] = Vector2(52.0, 34.0)
	loose["attacking_x"] = 52.0
	assert_ne(CommentaryLive.line(loose), "", "no live line for a loose ball")
	var gk := base.duplicate()
	gk["owner_is_gk"] = true
	assert_true(CommentaryLive.line(gk).contains("keeper"),
		"a keeper on the ball was not read as building from the back")


func test_render_rebuilds_every_engine_event_line() -> void:
	var pick := 1234
	var p := CommentaryPick.new(pick)
	var cases := [
		["shot", {"player": "E. Haaland", "dist": 12.0, "xg": 0.4, "pressure": 0.2, "shot_kind": "shot"}, Commentary.shot(p, "E. Haaland", 12.0, 0.4, 0.2, "shot")],
		["header", {"player": "B. Šeško", "dist": 8.0, "xg": 0.2, "pressure": 0.5}, Commentary.shot(p, "B. Šeško", 8.0, 0.2, 0.5, "header")],
		["save", {"player": "S. Lammens", "credit": "E. Haaland", "how": "hold", "xg": 0.4}, Commentary.save(p, "S. Lammens", "E. Haaland", "hold", 0.4)],
		["cross", {"player": "A. Garnacho"}, Commentary.cross(p, "A. Garnacho")],
		["clearance", {"player": "L. Shaw", "headed": false}, Commentary.clearance(p, "L. Shaw", false)],
		["block", {"player": "L. Yoro", "shooter": "E. Haaland"}, Commentary.block(p, "L. Yoro", "E. Haaland")],
		["woodwork", {"player": "J. Doku", "frame": "post"}, Commentary.woodwork(p, "J. Doku", "post")],
		["foul", {"fouler": "D. Dalot", "victim": "E. Haaland", "penalty": false}, Commentary.foul(p, "D. Dalot", "E. Haaland", false)],
		["handball", {"player": "D. Dalot", "penalty": true}, Commentary.handball(p, "D. Dalot", true)],
		["offside", {"player": "B. Šeško"}, Commentary.offside(p, "B. Šeško")],
		["card", {"player": "L. Yoro", "card": "yellow"}, Commentary.card(p, "L. Yoro", "yellow")],
		["goal", {"player": "B. Fernandes", "assist": "", "own_goal": false, "team_short": "MUN", "home_short": "MUN", "away_short": "MCI", "home_goals": 1, "away_goals": 1, "minute": 30}, Commentary.goal(p, "B. Fernandes", "", false, "MUN", "MUN", "MCI", 1, 1, 30)],
	]
	for case in cases:
		var line: String = CommentaryRender.render(str(case[0]), pick, case[1])
		assert_eq(line, str(case[2]), "render drifted from the helper for " + str(case[0]))


func test_a_stored_goal_event_without_fixture_fields_still_renders() -> void:
	var line: String = CommentaryRender.render("goal", 5,
		{"player": "R. Silver", "assist": "", "own_goal": false, "team_short": "MKD",
			"other_short": "BUR", "before_for": 0, "before_against": 0, "minute": 12})
	assert_true(line.contains("MKD 1-0 BUR"), "a legacy goal event lost its stored shape: " + line)


func test_render_covers_restarts_bench_and_extra_time() -> void:
	var pick := 99
	var p := CommentaryPick.new(pick)
	var cases := [
		["kickoff", {"team_name": "Manchester United"}, CommentaryRestarts.kickoff(p, "Manchester United")],
		["restart", {"restart": "corner", "team_short": "MUN", "taker": ""}, CommentaryRestarts.restart(p, "corner", "MUN", "", false)],
		["restart_wait", {"restart": "free_kick", "team_short": "MCI", "taker": ""}, CommentaryRestarts.restart(p, "free_kick", "MCI", "", true)],
		["penalty_taken", {"player": "B. Fernandes"}, CommentaryRestarts.penalty_taken(p, "B. Fernandes")],
		["half_time", {"a_short": "MUN", "a_score": 1, "b_short": "MCI", "b_score": 0}, CommentaryRestarts.half_time(p, "MUN", 1, "MCI", 0)],
		["full_time", {"a_short": "MUN", "a_score": 2, "b_short": "MCI", "b_score": 1}, CommentaryRestarts.full_time(p, "MUN", 2, "MCI", 1)],
		["substitution", {"team_short": "MUN", "on_name": "H. Højlund", "off_name": "C. Eriksen", "manager": "R. Amorim"}, CommentaryBench.substitution(p, "MUN", "H. Højlund", "C. Eriksen", "R. Amorim")],
		["substitution", {"team_short": "MUN", "on_name": "P. Foden", "off_name": "B. Silva", "manager": "P. Guardiola", "reason": "tired", "batch_size": 2, "batch_index": 0}, CommentaryBench.substitution(p, "MUN", "P. Foden", "B. Silva", "P. Guardiola", "tired", 2, 0)],
		["substitution", {"team_short": "MUN", "on_name": "J. Doku", "off_name": "M. Kovačić", "manager": "P. Guardiola", "reason": "tired", "batch_size": 2, "batch_index": 1}, CommentaryBench.substitution(p, "MUN", "J. Doku", "M. Kovačić", "P. Guardiola", "tired", 2, 1)],
		["injury", {"player": "L. Martínez", "continues": true}, CommentaryBench.injury(p, "L. Martínez", true)],
		["tactics", {"manager": "R. Amorim", "team_short": "MUN", "changes": ["press higher"]}, CommentaryBench.tactics(p, "R. Amorim", "MUN", ["press higher"])],
		["extra_time", {"a_short": "MUN", "b_short": "MCI"}, CommentaryExtraTime.extra_time(p, "MUN", "MCI")],
		["extra_time_start", {"a_short": "MUN", "b_short": "MCI"}, CommentaryExtraTime.extra_time_start(p, "MUN", "MCI")],
		["extra_time_second", {"a_short": "MUN", "b_short": "MCI"}, CommentaryExtraTime.extra_time_second(p, "MUN", "MCI")],
		["extra_time_break", {}, CommentaryExtraTime.extra_time_break()],
		["shootout_start", {"team_short": "MUN"}, CommentaryExtraTime.shootout_start(p, "MUN")],
		["penalty_scored", {"player": "E. Haaland"}, CommentaryExtraTime.shootout_kick(p, "E. Haaland", true)],
		["penalty_missed", {"player": "E. Haaland"}, CommentaryExtraTime.shootout_kick(p, "E. Haaland", false)],
		["shootout_end", {"team_short": "MUN", "pens_for": 4, "pens_against": 3}, CommentaryExtraTime.shootout_end("MUN", 4, 3)],
		["full_time_pens", {"a_short": "MUN", "a_score": 1, "b_short": "MCI", "b_score": 1, "pens_a": 4, "pens_b": 3}, CommentaryExtraTime.full_time_pens(p, "MUN", 1, "MCI", 1, 4, 3)],
	]
	for case in cases:
		var line: String = CommentaryRender.render(str(case[0]), pick, case[1])
		assert_eq(line, str(case[2]), "render drifted from the helper for " + str(case[0]))
	assert_eq(CommentaryRender.render("unknown_kind", pick, {}), "", "an unknown kind invented a line")


func test_pick_stands_in_for_a_seeded_rng() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var stepped: int = rng.randi()
	var pick := CommentaryPick.new(4242)
	assert_eq(pick.randi_range(0, stepped % 3 + 1), stepped % (stepped % 3 + 1),
		"the pick does not mirror randi_range")
	assert_eq(pick.randi_range(0, 0), 0, "a single-line list should pick index zero")



func test_abandoned_lines_name_the_reason() -> void:
	var rng := _rng()
	var forfeit := CommentaryExtraTime.abandoned(rng, "MUN", "MCI", 3, 0, "forfeit")
	assert_true(forfeit.contains("FORFEIT"), "a forfeit line lost its name")
	assert_true(forfeit.contains("3-0"), "a forfeit line lost the awarded score")
	var blank := CommentaryExtraTime.abandoned(rng, "MUN", "MCI", 0, 0, "void")
	assert_true(blank.contains("VOID"), "a void line lost its name")
	assert_true(blank.contains("no points"), "a void line did not say no points")


func test_the_narrator_renders_an_abandoned_line() -> void:
	var text := CommentaryRender.render("abandoned", 7,
		{"a_short": "MUN", "b_short": "MCI", "a_score": 3, "b_score": 0, "reason": "forfeit"})
	assert_true(text.contains("FORFEIT"), "the narrator lost the abandon line")
