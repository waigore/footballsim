extends GdToolsTest


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null

func _on_pitch(eng, t: int) -> int:
	var n := 0
	for p in eng.players:
		if p.team == t and not p.sent_off:
			n += 1
	return n

func _has_event(eng, kind: String) -> bool:
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			return true
	return false


func test_first_half_plays_added_time() -> void:
	var eng := MatchEngine.new(11)
	eng.phase = "play"
	eng.clock = 2701.0
	eng.tick()
	assert_gt(float(eng.added[0]), 0.0, "no first-half added time was set")
	assert_eq(eng.phase, "play", "the half ended at 45:00 with no added time")
	assert_true(eng.display_clock().contains("+"), "clock does not show added time: " + eng.display_clock())

func test_first_half_ends_after_added_time() -> void:
	var eng := MatchEngine.new(12)
	eng.phase = "play"
	eng.clock = 2701.0
	eng.tick()
	eng.clock = 2700.0 + float(eng.added[0]) + 1.0
	eng.tick()
	assert_eq(eng.phase, "half_time", "the half did not end after its added time")


func test_handball_outside_the_box_is_a_free_kick() -> void:
	var eng := MatchEngine.new(13)
	eng.phase = "play"
	var d = _outfield(eng, 0)
	d.pos = Vector2(60.0, 34.0)
	eng._award_handball(d)
	assert_eq(eng.phase, "restart", "a handball did not stop play")
	assert_eq(str(eng.restart["type"]), "free_kick", "handball outside the box should be a free kick")
	assert_eq(int(eng.restart["team"]), 1, "the free kick went to the wrong side")
	assert_eq(int(eng.stats[0]["handballs"]), 1, "the handball was not recorded")

func test_handball_inside_the_box_is_a_penalty_on_the_mark() -> void:
	var eng := MatchEngine.new(14)
	eng.phase = "play"
	var d = _outfield(eng, 0)
	var own: Vector2 = eng.own_goal_pos(0)
	d.pos = Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), 34.0)
	assert_true(eng.in_penalty_box(d.pos, 0), "fixture did not place the defender in his own box")
	eng._award_handball(d)
	assert_eq(str(eng.restart["type"]), "penalty", "handball in the box should be a penalty")
	assert_eq(int(eng.restart["team"]), 1, "the penalty went to the wrong side")
	var mark := Vector2(eng.L - eng.PEN_D if eng.teams[1]["dir"] == 1 else eng.PEN_D, eng.W * 0.5)
	assert_almost_eq(Vector2(eng.restart["pos"]).x, mark.x, 0.01,
		"the penalty was not placed on the mark")
	assert_almost_eq(Vector2(eng.restart["pos"]).y, mark.y, 0.01,
		"the penalty was not placed on the mark")


func test_handball_in_the_box_books_the_offender() -> void:
	var eng := MatchEngine.new(140)
	eng.phase = "play"
	var d = _outfield(eng, 0)
	var own: Vector2 = eng.own_goal_pos(0)
	d.pos = Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), 34.0)
	eng._award_handball(d)
	assert_eq(int(d.yellow), 1, "the box handball did not book the offender")
	assert_eq(int(eng.stats[0]["yellow"]), 1, "the card did not reach the team book")
	assert_false(d.red, "a first handball booking was a red")
	assert_false(d.sent_off, "a first handball booking sent the man off")


func test_a_second_handball_yellow_sends_the_offender_off() -> void:
	var eng := MatchEngine.new(141)
	eng.phase = "play"
	var d = _outfield(eng, 0)
	d.yellow = 1
	var own: Vector2 = eng.own_goal_pos(0)
	d.pos = Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), 34.0)
	eng._award_handball(d)
	assert_true(d.sent_off, "a second handball yellow did not send the offender off")
	assert_true(d.red, "a second handball yellow was not a red")
	assert_eq(str(eng.restart["type"]), "penalty", "the send-off lost the penalty")


func test_handball_outside_the_box_shows_no_card() -> void:
	var eng := MatchEngine.new(142)
	eng.phase = "play"
	var d = _outfield(eng, 0)
	d.pos = Vector2(60.0, 34.0)
	eng._award_handball(d)
	assert_eq(int(d.yellow), 0, "an outside-box handball booked the offender")
	assert_eq(str(eng.restart["type"]), "free_kick", "an outside-box handball should be a free kick")


func test_a_keeper_handling_in_his_own_area_is_not_a_handball() -> void:
	var eng := MatchEngine.new(143)
	eng.phase = "play"
	var gk = null
	for p in eng.players:
		if p.team == 0 and p.is_gk:
			gk = p
			break
	assert_not_null(gk, "the fixture has no keeper")
	var own: Vector2 = eng.own_goal_pos(0)
	gk.pos = Vector2(own.x + (8.0 if own.x < eng.L * 0.5 else -8.0), 34.0)
	assert_true(eng.in_penalty_box(gk.pos, 0), "fixture did not place the keeper in his own box")
	eng._award_handball(gk)
	assert_eq(eng.phase, "play", "a keeper's own-area handling stopped play")
	assert_eq(int(gk.yellow), 0, "a keeper's own-area handling booked him")
	assert_eq(int(eng.stats[0]["handballs"]), 0, "a keeper's own-area handling was counted")


func test_a_last_man_foul_outside_the_box_is_a_straight_red() -> void:
	var eng := MatchEngine.new(144)
	eng.phase = "play"
	var fouler = _outfield(eng, 0)
	var victim = _outfield(eng, 1)
	var dir: int = eng.teams[1]["dir"]
	victim.pos = Vector2(eng.L * 0.80 if dir == 1 else eng.L * 0.20, eng.W * 0.5)
	fouler.pos = victim.pos - Vector2(float(dir) * 0.8, 0.0)
	for p in eng.players:
		if p.team != 0 or p == fouler:
			continue
		p.pos = victim.pos - Vector2(float(dir) * 8.0, 0.0) if not p.is_gk \
			else victim.pos + Vector2(float(dir) * 2.0, 0.0)
	assert_false(eng.in_penalty_box(victim.pos, 0), "fixture placed the foul in the box")
	eng._award_foul(fouler, victim)
	assert_true(fouler.red, "a last-man foul outside the box was not a straight red")
	assert_true(fouler.sent_off, "a last-man straight red did not send the man off")
	assert_eq(str(eng.restart["type"]), "free_kick", "a last-man foul outside the box was not a free kick")
	assert_eq(int(eng.stats[0]["red"]), 1, "the straight red did not reach the team book")


func test_a_last_man_foul_inside_the_box_is_a_yellow_and_a_penalty() -> void:
	var eng := MatchEngine.new(145)
	eng.phase = "play"
	var fouler = _outfield(eng, 0)
	var victim = _outfield(eng, 1)
	var own: Vector2 = eng.own_goal_pos(0)
	victim.pos = Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), 34.0)
	fouler.pos = victim.pos - Vector2(float(eng.teams[1]["dir"]) * 0.8, 0.0)
	for p in eng.players:
		if p.team != 0 or p == fouler:
			continue
		if p.is_gk:
			p.pos = victim.pos + Vector2(float(eng.teams[1]["dir"]) * 2.0, 0.0)
		else:
			p.pos = victim.pos - Vector2(float(eng.teams[1]["dir"]) * 8.0, 0.0)
	assert_true(eng.in_penalty_box(victim.pos, 0), "fixture did not place the foul in the box")
	eng._award_foul(fouler, victim)
	assert_eq(int(fouler.yellow), 1, "a box last-man foul did not book a yellow")
	assert_false(fouler.sent_off, "a first box last-man yellow sent the man off")
	assert_eq(str(eng.restart["type"]), "penalty", "a box last-man foul did not give a penalty")


func test_a_second_box_last_man_foul_sends_the_man_off() -> void:
	var eng := MatchEngine.new(146)
	eng.phase = "play"
	var fouler = _outfield(eng, 0)
	fouler.yellow = 1
	var victim = _outfield(eng, 1)
	var own: Vector2 = eng.own_goal_pos(0)
	victim.pos = Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), 34.0)
	fouler.pos = victim.pos - Vector2(float(eng.teams[1]["dir"]) * 0.8, 0.0)
	for p in eng.players:
		if p.team != 0 or p == fouler:
			continue
		if p.is_gk:
			p.pos = victim.pos + Vector2(float(eng.teams[1]["dir"]) * 2.0, 0.0)
		else:
			p.pos = victim.pos - Vector2(float(eng.teams[1]["dir"]) * 8.0, 0.0)
	eng._award_foul(fouler, victim)
	assert_true(fouler.sent_off, "a second box last-man yellow did not send the man off")
	assert_eq(str(eng.restart["type"]), "penalty", "the send-off lost the penalty")


func test_injury_costs_a_change_and_is_replaced() -> void:
	var eng := MatchEngine.new(15)
	var p = _outfield(eng, 0)
	var before: int = int(eng.teams[0]["subs_left"])
	var role: String = p.role
	eng._injure(p)
	assert_true(p.injured, "the player was not marked injured")
	assert_eq(int(eng.teams[0]["subs_left"]), before - 1, "the injury did not cost a substitution")
	assert_false(eng.players.has(p), "the injured player is still in the line-up")
	assert_eq(_on_pitch(eng, 0), 11, "the injured side was not made back up to eleven")
	var slot = null
	for q in eng.players:
		if q.team == 0 and q.role == role and not q.is_gk:
			slot = q
			break
	assert_not_null(slot, "no replacement filled the injured player's slot")
	assert_true(_has_event(eng, "injury"), "no injury line reached the event log")

func test_injury_without_changes_leaves_ten() -> void:
	var eng := MatchEngine.new(16)
	eng.teams[0]["subs_left"] = 0
	var p = _outfield(eng, 0)
	var before := _on_pitch(eng, 0)
	eng._injure(p)
	assert_true(p.sent_off, "an injured player stayed on with no change available")
	assert_eq(_on_pitch(eng, 0), before - 1, "the side did not go down to ten")


func test_referee_stays_on_the_pitch_and_whistles() -> void:
	var eng := MatchEngine.new(17)
	assert_eq(eng.referee_name, TeamData.REFEREE, "the official is not named from squad data")
	for i in range(48):
		eng.tick()
	var r = eng.referee
	assert_between(r.pos.x, 3.0, eng.L - 3.0, "the referee left the pitch: %s" % r.pos)
	assert_between(r.pos.y, 3.0, eng.W - 3.0, "the referee left the pitch: %s" % r.pos)
	eng._emit("foul", "Foul.", 0, _outfield(eng, 0))
	assert_gt(float(r.whistle), 0.0, "the referee did not whistle a foul")
	for i in range(60):
		eng.tick()
	assert_eq(float(r.whistle), 0.0, "the whistle never cleared")

func test_a_report_keeps_a_goal_the_scorer_left_behind() -> void:
	var eng := MatchEngine.new(41)
	var scorer = _outfield(eng, 0)
	eng._emit("goal", "GOAL!", 0, scorer)
	eng.score[0] = 1
	assert_true(eng._bring_on(0, scorer, false, false, {}), "the bench refused the change")
	assert_false(eng.by_id.has(scorer.id), "the scorer is still on the pitch")
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 1, "the goal left the report with its scorer")
	assert_eq(str(rows[0]["kind"]), "goal", "the row is not a goal")
	assert_eq(str(rows[0]["player_id"]), str(scorer.key), "the goal lost its scorer")
	assert_eq(str(rows[0]["club_id"]), "ENG-MUN1", "the goal lost its club")

func test_the_live_ring_trimming_never_takes_a_goal_off_the_report() -> void:
	var eng := MatchEngine.new(42)
	var p = _outfield(eng, 0)
	eng._emit("goal", "GOAL!", 0, p)
	for i in range(650):
		eng._emit("pass", "pass %d" % i, 0, p)
	assert_eq(eng.events.size(), 600, "the live ring grew past its cap")
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 1, "the trimmed live ring took the goal with it")
	assert_eq(int(rows[0]["minute"]), 1, "the goal lost its minute")

func test_each_booking_keeps_the_colour_it_was_shown() -> void:
	var eng := MatchEngine.new(43)
	var p = _outfield(eng, 0)
	p.yellow = 1
	eng._send_off_or_book(p, "yellow")
	p.yellow = 2
	eng._send_off_or_book(p, "red_second")
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 2, "a booking left the report")
	assert_eq(str(rows[0]["kind"]), "yellow", "the first yellow was recorded as a red")
	assert_eq(str(rows[1]["kind"]), "red", "the second yellow was not a red")

func test_a_snapshot_carries_the_report_log() -> void:
	var eng := MatchEngine.new(44)
	var p = _outfield(eng, 0)
	eng._emit("goal", "GOAL!", 0, p)
	var other := MatchEngine.new(45)
	other.from_dict(eng.to_dict())
	var rows := LeagueHighlights.engine_events(other, "fx")
	assert_eq(rows.size(), 1, "the restored engine lost its report")

func test_an_older_snapshot_rebuilds_its_report_from_its_events() -> void:
	var eng := MatchEngine.new(46)
	var p = _outfield(eng, 0)
	eng._emit("pass", "a pass", 0, p)
	eng._emit("goal", "GOAL!", 0, p)
	var snap: Dictionary = eng.to_dict()
	snap.erase("report_log")
	for e in snap["events"]:
		(e as Dictionary).erase("player_key")
	var other := MatchEngine.new(47)
	other.from_dict(snap)
	var rows := LeagueHighlights.engine_events(other, "fx")
	assert_eq(rows.size(), 1, "the older snapshot lost its goal")
	assert_eq(str(rows[0]["player_id"]), str(p.key), "the older snapshot lost its scorer")
	assert_eq(str(rows[0]["detail"]), str(p.name), "the older snapshot lost his name")

func test_an_older_snapshot_card_reads_its_colour_and_skips_a_missing_man() -> void:
	var eng := MatchEngine.new(48)
	var booked = _outfield(eng, 0)
	eng._send_off_or_book(booked, "yellow")
	var sent_off = _outfield(eng, 1)
	eng._send_off_or_book(sent_off, "red")
	var snap: Dictionary = eng.to_dict()
	snap.erase("report_log")
	for e in snap["events"]:
		(e as Dictionary).erase("player_key")
		(e as Dictionary).erase("card")
	var kept: Array = []
	for pd in snap["players"]:
		if str(pd["key"]) != str(sent_off.key):
			kept.append(pd)
	snap["players"] = kept
	var other := MatchEngine.new(49)
	other.from_dict(snap)
	var rows := LeagueHighlights.engine_events(other, "fx")
	assert_eq(rows.size(), 1, "a booking with no man on the pitch invented a row")
	assert_eq(str(rows[0]["player_id"]), str(booked.key), "the older booking lost its man")
	assert_eq(str(rows[0]["kind"]), "yellow", "the older booking lost its colour")

func test_snapshot_carries_official_and_injury_state() -> void:
	var eng := MatchEngine.new(18)
	eng.teams[0]["subs_left"] = 0
	var p = _outfield(eng, 0)
	eng._injure(p)
	for i in range(5):
		eng.tick()
	var snap: Dictionary = eng.to_dict()
	var other := MatchEngine.new(19)
	other.from_dict(snap)
	assert_almost_eq(other.referee.pos.x, eng.referee.pos.x, 0.001, "referee position was not restored")
	assert_almost_eq(float(other.injury_timer), float(eng.injury_timer), 0.001, "injury timer was not restored")
	var got = other.by_id.get(p.id, null)
	assert_not_null(got, "the injured player vanished from the restored squad")
	assert_true(got.injured, "the injured flag was not restored")


func _assisted_goal(eng: Variant, seed_off: int) -> Array:
	var scorer = null
	var helper = null
	for p in eng.players:
		if p.team != 0 or p.is_gk or p.sent_off:
			continue
		if scorer == null:
			scorer = p
		else:
			helper = p
			break
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng.ball.assist_id = helper.id
	eng.ball.assist_time = eng.clock - float(seed_off)
	eng._score_goal(1)
	return [scorer, helper]


func test_a_goal_names_the_assister_it_was_given() -> void:
	var eng := MatchEngine.new(51)
	var pair := _assisted_goal(eng, 0)
	assert_eq(str(eng.last_goal.get("assist", "")), str(pair[1].name),
		"the goal card lost the assister")
	assert_eq(int(pair[1].stats["assists"]), 1, "the assister was not credited")

func test_an_assist_older_than_the_window_is_not_given() -> void:
	var eng := MatchEngine.new(52)
	var pair := _assisted_goal(eng, 20)
	assert_eq(str(eng.last_goal.get("assist", "")), "", "an old pass still counted as an assist")
	assert_eq(int(pair[1].stats["assists"]), 0, "an old pass credited the wrong man")

func test_a_report_row_carries_the_assist_beside_its_goal() -> void:
	var eng := MatchEngine.new(53)
	var pair := _assisted_goal(eng, 0)
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 2, "the report does not carry the assist beside the goal")
	assert_eq(str(rows[0]["kind"]), "goal", "the goal is not the first row")
	assert_eq(str(rows[1]["kind"]), "assist", "the assist is not filed as an assist")
	assert_eq(str(rows[1]["player_id"]), str(pair[1].key), "the assist names the wrong man")
	assert_eq(str(rows[1]["club_id"]), str(eng.teams[0]["id"]),
		"the assist was given to the wrong club")
	assert_eq(str(rows[1]["club_id"]), str(rows[0]["club_id"]),
		"the assist does not ride its goal's own club")
	assert_eq(int(rows[1]["minute"]), int(rows[0]["minute"]),
		"the assist is not on the goal's own minute")

func test_a_penalty_share_goal_with_no_pass_gets_no_assist_row() -> void:
	var eng := MatchEngine.new(54)
	var p = _outfield(eng, 0)
	eng.ball.assist_id = -1
	eng.ball.last_touch_id = p.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 1, "an unassisted goal invented a helper")
	assert_eq(str(rows[0]["kind"]), "goal", "the goal left the report")


func test_a_helper_on_the_other_side_is_not_credited() -> void:
	var eng := MatchEngine.new(55)
	var scorer = _outfield(eng, 0)
	var rival = _outfield(eng, 1)
	eng.ball.assist_id = rival.id
	eng.ball.assist_time = eng.clock
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	assert_eq(str(eng.last_goal.get("assist", "")), "",
		"an opponent was credited with the assist")
	assert_eq(int(rival.stats["assists"]), 0, "an opponent earned an assist")

func test_the_scorer_cannot_assist_himself() -> void:
	var eng := MatchEngine.new(56)
	var scorer = _outfield(eng, 0)
	eng.ball.assist_id = scorer.id
	eng.ball.assist_time = eng.clock
	eng.ball.last_touch_id = scorer.id
	eng.ball.last_touch_team = 0
	eng._score_goal(1)
	assert_eq(str(eng.last_goal.get("assist", "")), "",
		"a solo goal credited the scorer with his own assist")
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 1, "a solo goal grew an assist row")


func test_a_booked_foul_credits_the_board_once() -> void:
	var eng := MatchEngine.new(61)
	eng.stoppage_events = 0
	var fouler = _outfield(eng, 0)
	eng._send_off_or_book(fouler, "yellow", "free_kick")
	eng._start_restart("free_kick", 1, Vector2(60.0, 34.0))
	assert_eq(int(eng.stoppage_events), 1,
		"a booked foul credited the card and its free kick separately")


func test_a_routine_restart_never_credits_the_board() -> void:
	var eng := MatchEngine.new(62)
	eng.stoppage_events = 0
	eng._start_restart("throw_in", 1, Vector2(30.0, 0.0))
	eng._start_restart("corner", 1, Vector2(eng.L, 0.0))
	eng._start_restart("goal_kick", 1, Vector2(5.5, eng.W * 0.5))
	assert_eq(int(eng.stoppage_events), 0, "a routine restart moved the board")


func test_a_goal_credits_once_and_its_kickoff_none() -> void:
	var eng := MatchEngine.new(63)
	eng.stoppage_events = 0
	eng.phase = "play"
	eng._score_goal(0)
	eng.setup_kickoff(1, false)
	assert_eq(int(eng.stoppage_events), 1, "a goal and its kickoff earned more than one credit")


func test_an_injury_credits_the_board_once() -> void:
	var eng := MatchEngine.new(64)
	eng.stoppage_events = 0
	eng._injure(_outfield(eng, 1))
	assert_eq(int(eng.stoppage_events), 1, "an injury did not credit exactly once")


func test_a_substitution_credits_the_board_once() -> void:
	var eng := MatchEngine.new(65)
	eng.stoppage_events = 0
	var off = eng._most_tired_outfield(0)
	assert_true(eng._bring_on(0, off, false, false, {"reason": "tired"}),
		"the fixture could not make a substitution")
	assert_eq(int(eng.stoppage_events), 1, "a substitution did not credit exactly once")


func test_the_first_half_board_uses_the_credit_count_and_cap() -> void:
	var eng := MatchEngine.new(66)
	eng.phase = "play"
	eng.stoppage_events = 100
	eng.clock = 2701.0
	eng.tick()
	var board := float(eng.added[0])
	assert_true(board >= 120.0 and board <= 170.0,
		"a busy half put the board at %.2f, outside the capped band" % board)


func test_the_second_half_board_uses_only_its_own_credits() -> void:
	var quiet := MatchEngine.new(67)
	quiet.half = 2
	quiet.phase = "play"
	quiet.stoppage_events = 0
	quiet.added[1] = -1.0
	quiet.clock = 5401.0
	quiet.tick()
	assert_true(float(quiet.added[1]) >= 90.0 and float(quiet.added[1]) <= 180.0,
		"a quiet second half put the board at %.2f" % float(quiet.added[1]))

	var busy := MatchEngine.new(68)
	busy.half = 2
	busy.phase = "play"
	busy.stoppage_events = 100
	busy.added[1] = -1.0
	busy.clock = 5401.0
	busy.tick()
	assert_true(float(busy.added[1]) >= 210.0 and float(busy.added[1]) <= 300.0,
		"a busy second half put the board at %.2f" % float(busy.added[1]))



func test_a_watched_penalty_goal_reaches_the_report_with_its_mark() -> void:
	var eng := _offside_engine(6030)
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
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 1, "the penalty goal wrote more than one row")
	assert_true(bool(rows[0].get("penalty", false)), "the watched penalty goal lost its mark")
	assert_false(bool(rows[0].get("own_goal", false)), "a penalty goal was stored as an own goal")


func test_a_watched_own_goal_reaches_the_report_with_its_helper() -> void:
	var eng := _offside_engine(6031)
	var shooter = _outfield(eng, 0)
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.3
	eng.ball.last_touch_id = defender.id
	eng.ball.last_touch_team = 1
	(eng.ball.last_touch_by_team as Array)[0] = shooter.id
	(eng.ball.last_touch_time_by_team as Array)[0] = eng.clock - 5.0
	eng._score_goal(1)
	var rows := LeagueHighlights.engine_events(eng, "fx")
	assert_eq(rows.size(), 2, "the own goal did not write its goal and assist rows")
	assert_eq(str(rows[0].get("kind", "")), "goal", "the own goal is not a goal row")
	assert_true(bool(rows[0].get("own_goal", false)), "the stored own goal lost its flag")
	assert_eq(str(rows[0].get("player_id", "")), str(defender.key),
		"the stored own goal names the wrong man")
	assert_eq(str(rows[0].get("club_id", "")), str(eng.teams[0]["id"]),
		"the stored own goal sits under the wrong club")
	assert_eq(str(rows[1].get("kind", "")), "assist", "the own goal lost its assist row")
	assert_eq(str(rows[1].get("player_id", "")), str(shooter.key),
		"the own goal's assist names the wrong man")
	assert_eq(int(rows[1].get("minute", -1)), int(rows[0].get("minute", -2)),
		"the own goal's assist sits on another minute")


func _park_keepers_off_the_line(eng) -> void:
	for p in eng.players:
		if p.is_gk:
			p.pos = Vector2(52.5, 34.0)
			p.cooldown = 0.0


func _offside_engine(seed_in: int = 61) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	eng.offside_phase_team = -1
	eng.offside_active = false
	eng.offside_phases = 0
	eng.offside_whistles = 0
	for p in eng.players:
		p.offside_flag = false
	return eng


func test_an_outfielder_never_stands_past_the_touchline() -> void:
	var eng := MatchEngine.new(66)
	eng.phase = "play"
	var p = _outfield(eng, 0)
	for target in [Vector2(-40.0, -30.0), Vector2(eng.L + 45.0, eng.W + 40.0)]:
		p.pos = target
		p.vel = Vector2.ZERO
		p.target = target
		eng.ball.owner_id = -1
		eng._move_players(1.0 / 60.0)
		assert_between(p.pos.x, -2.0, eng.L + 2.0,
			"a body spawned off the pitch was left at x=%.2f" % p.pos.x)
		assert_between(p.pos.y, 0.0, eng.W,
			"a body spawned off the pitch was left at y=%.2f" % p.pos.y)
		p.pos = Vector2(eng.L * 0.5, eng.W * 0.5)
		p.target = target
		for _i in range(90):
			eng._move_players(1.0 / 60.0)
		assert_between(p.pos.y, 0.0, eng.W,
			"a body chasing an off-pitch target stood off the pitch at y=%.2f" % p.pos.y)


func test_a_carried_ball_may_cross_the_touchline() -> void:
	var eng := MatchEngine.new(67)
	eng.phase = "play"
	var carrier = _outfield(eng, 0)
	carrier.pos = Vector2(eng.L * 0.5, eng.W + 0.4)
	carrier.facing = Vector2(0.0, 1.0)
	carrier.vel = Vector2.ZERO
	eng.ball.owner_id = carrier.id
	eng.ball.pos = carrier.pos
	eng._lock_ball_out()
	assert_true(eng.out_of_play, "a carried ball over the touchline was not out")
	assert_eq(eng.ball.owner_id, -1, "the carrier kept the ball after it went out")
	assert_eq(str(eng.out_state.get("line", "")), "touchline", "the carried ball left by the wrong line")


func test_the_out_ball_coasts_before_the_restart_snaps() -> void:
	var eng := MatchEngine.new(68)
	eng.phase = "play"
	var watcher = _outfield(eng, 1)
	eng.ball.pos = Vector2(30.0, -0.05)
	eng.ball.vel = Vector2(0.0, -8.0)
	eng.ball.last_touch_team = 0
	eng.ball.last_touch_id = watcher.id
	eng._lock_ball_out()
	assert_true(eng.out_of_play, "a ball past the touchline was not out")
	watcher.pos = eng.ball.pos
	var lowest: float = eng.ball.pos.y
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._ball_interactions(1.0 / 60.0)
		if eng.out_of_play:
			lowest = minf(lowest, eng.ball.pos.y)
		eng._update_out(1.0 / 60.0)
		ticks += 1
	assert_eq(eng.phase, "restart", "the out ball never reached its restart")
	assert_lt(lowest, -0.2, "the ball did not coast into the run-off")
	assert_eq(eng.ball.owner_id, -1, "a player claimed the ball while it was out")
	assert_eq(str(eng.restart["type"]), "throw_in", "the touchline exit did not give a throw-in")
	assert_eq(int(eng.restart["team"]), 1, "the throw-in went to the wrong side")
	var out: Dictionary = eng.restart.get("out", {})
	assert_true(float(out.get("distance", 0.0)) >= eng.OUT_RUNOFF_M - 0.01
		or float(out.get("speed", 9.0)) <= eng.OUT_STOP_SPEED + 0.01,
		"the restart snapped before the run-off ended")
	assert_eq((eng.restart["pos"] as Vector2).y, 0.0, "the throw-in was not on the touchline")
	assert_between((eng.restart["pos"] as Vector2).x, 0.5, eng.L - 0.5,
		"the throw-in spot was not clamped off the flag")


func test_a_ball_that_nearly_stops_ends_the_coast_early() -> void:
	var eng := MatchEngine.new(69)
	eng.phase = "play"
	eng.ball.pos = Vector2(40.0, -0.2)
	eng.ball.vel = Vector2(0.0, -0.06)
	eng.ball.last_touch_team = 1
	eng._lock_ball_out()
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._update_out(1.0 / 60.0)
		ticks += 1
	var out: Dictionary = eng.restart.get("out", {})
	assert_true(float(out.get("distance", 9.0)) < 1.0,
		"a near stop did not end the coast inside the run-off")
	assert_eq(str(eng.restart["type"]), "throw_in", "the early coast lost its restart")


func test_a_corner_is_placed_on_the_crossed_goal_line() -> void:
	var eng := MatchEngine.new(70)
	eng.phase = "play"
	var defender = _outfield(eng, 1)
	eng.ball.pos = Vector2(eng.L, 10.0)
	eng.ball.last_touch_team = 1
	eng.ball.last_touch_id = defender.id
	eng._lock_ball_out()
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._update_out(1.0 / 60.0)
		ticks += 1
	assert_eq(str(eng.restart["type"]), "corner", "the defender's last touch was not a corner")
	assert_eq(int(eng.restart["team"]), 0, "the corner went to the wrong side")
	assert_eq(eng.restart["pos"], Vector2(eng.L, 0.0), "the corner was not at the crossed flag")


func test_a_goal_kick_is_placed_on_the_defending_six_yard_line() -> void:
	var eng := MatchEngine.new(71)
	eng.phase = "play"
	eng.ball.pos = Vector2(0.0, 20.0)
	eng.ball.last_touch_team = 1
	eng._lock_ball_out()
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._update_out(1.0 / 60.0)
		ticks += 1
	assert_eq(str(eng.restart["type"]), "goal_kick", "an attacker's last touch was not a goal kick")
	assert_eq(int(eng.restart["team"]), 0, "the goal kick went to the wrong side")
	assert_eq(eng.restart["pos"], eng.goal_kick_pos(0), "the goal kick was off the six-yard line")


func test_a_snapshot_keeps_the_ball_mid_coast() -> void:
	var eng := MatchEngine.new(72)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.2)
	eng.ball.vel = Vector2(0.0, -6.0)
	eng.ball.last_touch_team = 0
	eng._lock_ball_out()
	eng._ball_physics(1.0 / 60.0)
	var saved: Dictionary = eng.to_dict()
	var other := MatchEngine.new(72)
	other.from_dict(saved)
	assert_true(other.out_of_play, "the snapshot dropped the out of play state")
	assert_eq(str(other.out_state.get("line", "")), "touchline", "the snapshot moved the exit line")
	var ticks := 0
	while other.out_of_play and ticks < 600:
		other._ball_physics(1.0 / 60.0)
		other._update_out(1.0 / 60.0)
		ticks += 1
	assert_eq(other.phase, "restart", "the restored coast never reached its restart")
	assert_eq(str(other.restart["type"]), "throw_in", "the restored coast lost its restart")


func test_a_goal_mouth_crossing_is_not_locked_early() -> void:
	var eng := MatchEngine.new(73)
	eng.phase = "play"
	eng.ball.pos = Vector2(eng.L, 34.0)
	eng.ball.z = 0.5
	eng.ball.planned_goal = true
	assert_false(eng._lock_ball_out(), "a goal-mouth crossing was locked out early")
	assert_false(eng.out_of_play, "a goal-mouth crossing stopped in the out")
	var post := MatchEngine.new(730)
	post.phase = "play"
	post.ball.pos = Vector2(post.L, post.W * 0.5 + post.GOAL_W * 0.5 + 0.07)
	post.ball.z = 1.0
	assert_false(post._lock_ball_out(), "a post-band crossing was locked out early")
	var angled := MatchEngine.new(731)
	angled.phase = "play"
	angled.ball.pos = Vector2(angled.L + 0.3, angled.W * 0.5 + 4.0)
	angled.ball.vel = Vector2(30.0, 20.0)
	angled.ball.z = 1.0
	assert_false(angled._lock_ball_out(),
		"an angled crossing interpolating inside the band was locked out early")
	var wide := MatchEngine.new(732)
	wide.phase = "play"
	wide.ball.pos = Vector2(wide.L, wide.W * 0.5 + wide.GOAL_W * 0.5 + 0.30)
	wide.ball.z = 1.0
	assert_true(wide._lock_ball_out(), "a wide crossing outside the frame band was not locked out")


func test_a_second_half_goal_line_exit_coasts_behind_the_crossed_line() -> void:
	var eng := MatchEngine.new(76)
	eng.half = 2
	eng.teams[0]["dir"] = -1
	eng.teams[1]["dir"] = 1
	eng.phase = "play"
	eng.ball.pos = Vector2(-0.1, 34.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.ball.z = 2.8
	eng.ball.vz = 0.0
	eng.ball.last_touch_team = 0
	eng.ball.last_touch_id = -1
	eng.ball.shot_team = 0
	eng.ball.shot_branch = "miss"
	eng.ball.planned_goal = false
	eng._check_rules()
	assert_true(eng.out_of_play, "the second-half exit was not locked")
	assert_almost_eq(float(eng.out_state.get("side", 999.0)), 0.0, 0.01,
		"the second-half exit snapped to the far end")
	var lowest := 0.0
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._update_out(1.0 / 60.0)
		lowest = minf(lowest, eng.ball.pos.x)
		ticks += 1
	assert_lt(lowest, -0.2, "the ball did not run out behind the crossed line")
	assert_gte(lowest, -eng.OUT_RUNOFF_M - 0.01, "the ball ran past the 3 m runoff")
	assert_eq(str(eng.restart["type"]), "goal_kick",
		"the exit gave a %s" % str(eng.restart["type"]))
	assert_eq(int(eng.restart["team"]), 1, "the goal kick went to the wrong side")
	assert_almost_eq((eng.restart["pos"] as Vector2).x, 5.5, 0.01,
		"the goal kick sat at the wrong end")


func test_an_out_lock_is_idempotent() -> void:
	var eng := MatchEngine.new(74)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.4)
	eng.ball.last_touch_team = 0
	assert_true(eng._lock_ball_out(), "the first crossing was not locked")
	assert_false(eng._lock_ball_out(), "a second crossing re-locked the out")
	eng.phase = "restart"
	assert_false(eng._lock_ball_out(), "a restart phase locked a new out")


func test_an_untouched_throw_in_goes_to_the_side_without_the_ball() -> void:
	var eng := MatchEngine.new(75)
	eng.phase = "play"
	eng.ball.pos = Vector2(30.0, -0.1)
	eng.ball.last_touch_team = -1
	eng.ball.last_touch_id = -1
	eng.possession_team = 1
	eng.possession_loose = false
	eng._lock_ball_out()
	var ticks := 0
	while eng.out_of_play and ticks < 600:
		eng._ball_physics(1.0 / 60.0)
		eng._update_out(1.0 / 60.0)
		ticks += 1
	assert_eq(int(eng.restart["team"]), 0, "the untouched throw-in went to the side in possession")


func _eng(seed_in: int = 61) -> MatchEngine:
	var eng := MatchEngine.new(seed_in)
	eng.phase = "restart"
	eng.restart = {"type": "throw_in", "team": 0, "pos": Vector2(60.0, 0.0), "wait": 0.0, "patience": 3.0}
	return eng

func _taker(eng) -> Object:
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			return p
	return null


func _reader(pas: int, ovr: int) -> Object:
	var p = MatchEngine.new(62).players[1]
	p.attr = p.attr.duplicate()
	p.attr["pas"] = pas
	p.attr["ovr"] = ovr
	return p


func _set_side(eng, taker, offset: Vector2, speed: float) -> void:
	var anchor := Vector2.ZERO
	for q in eng.players:
		if q.team != 0 or q.sent_off or q.is_gk:
			continue
		q.target = q.base
		q.pos = q.base + offset
		q.vel = Vector2(speed, 0.0)
		if q.id == taker.id:
			anchor = q.pos
	taker.pos = anchor
	taker.target = anchor

func test_a_side_on_its_slots_reads_as_set() -> void:
	var eng := _eng()
	var taker = _taker(eng)
	_set_side(eng, taker, Vector2.ZERO, 0.0)
	var pic := MatchRestarts.picture(eng, 0, taker, taker.pos)
	assert_almost_eq(pic.x, 1.0, 0.001, "a settled side was not read as set")
	assert_almost_eq(pic.y, 0.0, 0.001, "a settled side still reported an error")

func test_a_side_still_sprinting_is_not_set() -> void:
	var eng := _eng()
	var taker = _taker(eng)
	_set_side(eng, taker, Vector2.ZERO, 9.0)
	var pic := MatchRestarts.picture(eng, 0, taker, taker.pos)
	assert_almost_eq(pic.x, 0.0, 0.001, "players still sprinting counted as ready")

func test_a_better_reader_wants_a_cleaner_picture() -> void:
	var eng := _eng()
	var sharp = _reader(95, 95)
	var blunt = _reader(40, 40)
	var rich: float = MatchRestarts.read(eng, sharp)
	var poor: float = MatchRestarts.read(eng, blunt)
	assert_gt(rich, poor, "reading the picture did not follow the technical profile")
	assert_gt(MatchRestarts.ready_needed(eng, sharp), MatchRestarts.ready_needed(eng, blunt),
		"the better reader did not wait for a cleaner picture")

func test_patience_is_bounded_and_kind_aware() -> void:
	var eng := _eng()
	var taker = _taker(eng)
	var throw_in: float = MatchRestarts.patience(eng, taker, "throw_in", 0)
	var corner: float = MatchRestarts.patience(eng, taker, "corner", 0)
	assert_gt(corner, throw_in, "a corner is held up longer than a throw-in")
	assert_lte(corner, 4.5, "patience ran past the four-and-a-half second bound")
	assert_eq(MatchRestarts.patience(eng, null, "corner", 0), 0.0, "a restart without a taker waited")

func test_the_wait_ends_on_patience_and_on_a_stalled_picture() -> void:
	var eng := _eng()
	var taker = _taker(eng)
	eng.restart["patience"] = 0.9
	assert_true(MatchRestarts.should_wait(eng, eng.restart, 0.2, taker), "a set-poor side was not held up")
	eng.restart["wait"] = 1.2
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 0.2, taker), "patience ran out and play did not resume")
	eng.restart["wait"] = 0.0
	eng.restart["still"] = 1.5
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 0.2, taker),
		"a picture that stopped improving kept the ball waiting")

func test_a_penalty_is_never_held_up() -> void:
	var eng := _eng()
	eng.restart["type"] = "penalty"
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 0.0, _taker(eng)),
		"the spot kick was held up like a throw-in")

func test_a_stalled_picture_stops_counting_up() -> void:
	var restart := {"err": 2.0, "best_ready": 0.4, "still": 0.0}
	MatchRestarts.note_picture(restart, Vector2(0.4, 2.0))
	assert_almost_eq(float(restart["still"]), MatchRestarts.WAIT_STEP, 0.0001,
		"an unchanged picture did not count as stalled")
	MatchRestarts.note_picture(restart, Vector2(0.7, 1.0))
	assert_almost_eq(float(restart["still"]), 0.0, 0.0001, "an improving picture kept counting as stalled")

func test_trailing_side_takes_quick_restarts_late() -> void:
	var eng := _eng()
	eng.half = 2
	eng.clock = 5200.0
	var taker = _taker(eng)
	var early: float = MatchRestarts.patience(eng, taker, "throw_in", 0)
	eng.score[1] = 1
	var chasing: float = MatchRestarts.patience(eng, taker, "throw_in", 0)
	assert_lt(chasing, early, "a side chasing the game did not quicken its restarts")
	eng.clock = 5400.0
	assert_eq(MatchRestarts.patience(eng, taker, "corner", 0), 0.0,
		"the taker held the ball past the end of the half")

func test_a_sent_off_taker_does_not_hold_play_up() -> void:
	var eng := _eng()
	var taker = _taker(eng)
	taker.sent_off = true
	assert_false(MatchRestarts.should_wait(eng, {"patience": 3.0, "wait": 0.0}, 0.1, taker),
		"a sent-off taker held play up")

func test_a_restart_with_no_side_near_it_is_taken() -> void:
	var eng := _eng()
	var taker = _taker(eng)
	for q in eng.players:
		if q.team != 0 or q.sent_off or q.is_gk:
			continue
		q.pos = Vector2(5.0, 5.0)
		q.target = q.pos
	var pic := MatchRestarts.picture(eng, 0, taker, Vector2(100.0, 66.0))
	assert_almost_eq(pic.x, 1.0, 0.001, "a restart nobody is near was still judged unsettled")
	assert_eq(MatchRestarts.read(eng, null), 0.5, "a restart without a taker had no reading")


func _unsettle(eng, team: int, spot: Vector2) -> void:
	for q in eng.players:
		if q.team != team or q.sent_off or q.is_gk:
			continue
		q.pos = spot + Vector2(10.0, 6.0)
		q.target = spot + Vector2(20.0, 6.0)
		q.vel = Vector2(6.0, 0.0)


func _hold_engine(seed: int, half: int, clock_s: float, kind: String,
		team: int = 0) -> MatchEngine:
	var eng := MatchEngine.new(seed)
	eng.directed = true
	eng.phase = "play"
	eng.half = half
	eng.clock = clock_s
	eng.added = [-1.0, -1.0, 0.0, 0.0]
	eng.live_style[team]["time_wasting"] = 0.0
	var spot := Vector2(30.0, 0.0)
	if kind == "corner":
		spot = Vector2(eng.L, 0.0)
	elif kind == "goal_kick":
		spot = Vector2(5.5, eng.W * 0.5)
	elif kind == "free_kick":
		spot = Vector2(60.0, 34.0)
	eng._start_restart(kind, team, spot)
	eng.stoppage_events = 0
	eng.restart["credited"] = false
	eng.restart["patience"] = 4.5
	_unsettle(eng, team, spot)
	return eng


func _drive_hold(eng, steps: int) -> void:
	for _i in range(steps):
		eng.restart["still"] = 0.0
		eng.restart_timer = 0.0
		eng._update_restart(0.0)


func _event_count(eng, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			n += 1
	return n


func test_a_short_hold_earns_no_significant_restart_credit() -> void:
	for kind in ["throw_in", "corner", "goal_kick", "free_kick"]:
		var eng := _hold_engine(900 + kind.length(), 1, 600.0, kind)
		_drive_hold(eng, 7)
		assert_almost_eq(float(eng.restart["wait"]), 2.1, 0.0001,
			"the %s fixture did not reach 2.1 s" % kind)
		assert_eq(int(eng.stoppage_events), 0,
			"a %s hold under 2.4 s credited the board" % kind)
		assert_eq(_event_count(eng, "restart_delay"), 0,
			"a %s hold under 2.4 s emitted the delay cue" % kind)


func test_a_significant_hold_credits_once_in_either_half() -> void:
	for half in [1, 2]:
		for kind in ["throw_in", "corner", "goal_kick", "free_kick"]:
			var eng := _hold_engine(910 + half * 10 + kind.length(), half,
				600.0 if half == 1 else 3600.0, kind)
			_drive_hold(eng, 8)
			assert_almost_eq(float(eng.restart["wait"]), 2.4, 0.0001,
				"the %s fixture did not reach 2.4 s" % kind)
			assert_eq(int(eng.stoppage_events), 1,
				"half %d %s hold at 2.4 s did not credit once" % [half, kind])
			assert_true(bool(eng.restart.get("credited", false)),
				"half %d %s hold did not mark the stoppage credited" % [half, kind])
			assert_eq(_event_count(eng, "restart_delay"), 1,
				"half %d %s hold emitted %d delay cues" % [
					half, kind, _event_count(eng, "restart_delay")])
			_drive_hold(eng, 3)
			assert_eq(int(eng.stoppage_events), 1,
				"half %d %s hold credited the same restart twice" % [half, kind])
			assert_eq(_event_count(eng, "restart_delay"), 1,
				"half %d %s hold repeated the delay cue" % [half, kind])


func test_a_post_board_or_extra_time_hold_earns_no_credit() -> void:
	for row in [[1, 2700.0, 30.0], [2, 5400.0, 90.0], [3, 5600.0, 0.0],
			[4, 6500.0, 0.0]]:
		var half := int(row[0])
		var eng := _hold_engine(940 + half, half, float(row[1]), "goal_kick")
		eng.added[half - 1] = float(row[2])
		_drive_hold(eng, 8)
		assert_eq(int(eng.stoppage_events), 0,
			"half %d hold with a posted or extra-time board credited" % half)
		assert_eq(_event_count(eng, "restart_delay"), 0,
			"half %d hold emitted a delay cue outside regulation" % half)


func test_kickoffs_and_penalties_earn_no_significant_restart_credit() -> void:
	for kind in ["kickoff", "penalty"]:
		assert_false(MatchRestartPace.earns_significant_restart(1, [-1.0, -1.0, 0.0, 0.0],
			kind, 2.7, false), "a %s hold qualified for a significant credit" % kind)
		var eng := MatchEngine.new(950 + kind.length())
		eng.directed = true
		eng.phase = "play"
		eng.added[0] = -1.0
		var spot := Vector2(eng.L * 0.5, eng.W * 0.5) if kind == "kickoff" else eng.penalty_spot_pos(0)
		eng._start_restart(kind, 0, spot)
		eng.stoppage_events = 0
		eng.restart["patience"] = 4.5
		eng.restart["wait"] = 2.4
		eng.restart_timer = 0.0
		eng._update_restart(0.0)
		assert_eq(int(eng.stoppage_events), 0,
			"a %s credited a significant restart" % kind)
		assert_eq(_event_count(eng, "restart_delay"), 0,
			"a %s emitted the delay cue" % kind)


func test_a_card_injury_or_sub_stoppage_adds_no_hold_credit() -> void:
	var card_eng := MatchEngine.new(960)
	card_eng.directed = true
	card_eng.phase = "play"
	card_eng.half = 2
	card_eng.clock = 3600.0
	card_eng.added[1] = -1.0
	card_eng.stoppage_events = 0
	card_eng._send_off_or_book(_outfield(card_eng, 0), "yellow", "free_kick")
	assert_eq(int(card_eng.stoppage_events), 1, "the card did not credit")
	var foul_spot := Vector2(60.0, 34.0)
	card_eng._start_restart("free_kick", 1, foul_spot, false, {}, true)
	card_eng.restart["patience"] = 4.5
	card_eng.restart["credited"] = true
	_unsettle(card_eng, 1, foul_spot)
	_drive_hold(card_eng, 8)
	assert_eq(int(card_eng.stoppage_events), 1, "a booked foul plus a long hold double-credited")
	assert_eq(_event_count(card_eng, "restart_delay"), 0, "a booked foul emitted a delay cue")

	var inj_eng := MatchEngine.new(961)
	inj_eng.directed = true
	inj_eng.phase = "play"
	inj_eng.half = 2
	inj_eng.clock = 3600.0
	inj_eng.added[1] = -1.0
	var gk_spot := Vector2(5.5, inj_eng.W * 0.5)
	inj_eng._start_restart("goal_kick", 0, gk_spot)
	inj_eng.stoppage_events = 0
	inj_eng.restart["credited"] = false
	inj_eng.restart["patience"] = 4.5
	_unsettle(inj_eng, 0, gk_spot)
	inj_eng._injure(_outfield(inj_eng, 1), "foul")
	assert_eq(int(inj_eng.stoppage_events), 1, "the injury did not credit")
	assert_true(bool(inj_eng.restart.get("credited", false)),
		"the injury did not mark the stoppage credited")
	_drive_hold(inj_eng, 8)
	assert_eq(int(inj_eng.stoppage_events), 1, "an injury plus a long hold double-credited")

	var sub_eng := MatchEngine.new(962)
	sub_eng.directed = true
	sub_eng.phase = "play"
	sub_eng.half = 2
	sub_eng.clock = 3600.0
	sub_eng.added[1] = -1.0
	var corner := Vector2(sub_eng.L, 0.0)
	sub_eng._start_restart("corner", 0, corner)
	sub_eng.stoppage_events = 0
	sub_eng.restart["credited"] = false
	sub_eng.restart["patience"] = 4.5
	_unsettle(sub_eng, 0, corner)
	var off = sub_eng._most_tired_outfield(0)
	assert_true(sub_eng._bring_on(0, off, false, false, {"reason": "tired"}),
		"the fixture could not make a substitution")
	assert_eq(int(sub_eng.stoppage_events), 1, "the substitution did not credit")
	assert_true(bool(sub_eng.restart.get("credited", false)),
		"the substitution did not mark the stoppage credited")
	_drive_hold(sub_eng, 8)
	assert_eq(int(sub_eng.stoppage_events), 1, "a substitution plus a long hold double-credited")
	assert_eq(_event_count(sub_eng, "restart_delay"), 0, "a substituted stoppage emitted a delay cue")


func test_a_leading_side_late_holds_past_a_set_picture() -> void:
	var eng := _eng()
	eng.half = 2
	eng.clock = 4500.0
	eng.score = [1, 0]
	eng.live_style[0]["time_wasting"] = 0.6
	var taker = _taker(eng)
	eng.restart = {"type": "goal_kick", "team": 0, "pos": Vector2(5.5, 34.0),
		"wait": 2.4, "patience": 4.5, "still": 1.5}
	assert_true(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"a leading side left its time-wasting floor early")
	eng.restart["wait"] = 2.7
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"the hold did not end at the time-wasting floor")
	eng.restart["wait"] = 2.4
	eng.live_style[0]["time_wasting"] = 0.25
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"time-wasting at the announce threshold still forced a hold")
	eng.live_style[0]["time_wasting"] = 0.6
	eng.score = [0, 1]
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"a trailing side forced a time-wasting hold")
	eng.score = [1, 0]
	eng.clock = 4200.0
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"the hold floor ran before the 70th minute")
	eng.clock = 4500.0
	eng.restart["type"] = "throw_in"
	eng.restart["patience"] = 2.0
	eng.restart["wait"] = 1.0
	assert_true(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"a throw-in floor did not hold")
	eng.restart["wait"] = 1.2
	assert_false(MatchRestarts.should_wait(eng, eng.restart, 1.0, taker),
		"the throw-in floor ran too long")


const HOME := "ENG-MUN1"
const AWAY := "ENG-MCI1"
const SIDES := ["home", "away"]


func _outfield_xi(club_id: String) -> Array:
	var team := TeamData.get_team(club_id)
	var pool: Array = []
	pool.append_array(team.get("starters", []))
	pool.append_array(team.get("bench", []))
	var out: Array = []
	for p in pool:
		if str(p.get("role", "")) != "GK":
			out.append(p)
	return out.slice(0, 11)


func _keeperless_sides() -> Dictionary:
	return {"home": _outfield_xi(HOME), "away": _outfield_xi(AWAY)}


func test_a_keeperless_kickoff_puts_a_named_stand_in_in_goal() -> void:
	var eng := MatchEngine.new(77, HOME, AWAY, Callable(), {}, _keeperless_sides())
	var keeper = eng._gk_of(0)
	assert_not_null(keeper, "the goal was left unguarded at kick-off")
	assert_ne(str(keeper.role), "GK", "a card keeper appeared with no keeper in the squad")
	assert_eq(str(keeper.pos_label), "GK", "the match card did not read the stand-in as a keeper")
	var markers := 0
	for p in eng.players:
		if p.team == 0 and p.is_gk:
			markers += 1
	assert_eq(markers, 1, "the engine marked %d keepers" % markers)


func test_the_stand_in_is_the_highest_defender_in_the_xi() -> void:
	var eng := MatchEngine.new(78, HOME, AWAY, Callable(), {}, _keeperless_sides())
	var keeper = eng._gk_of(0)
	var best_def := 0
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			assert_gte(int(keeper.attr["def"]), int(p.attr["def"]),
				"%s has more def than the stand-in" % p.name)
			best_def = maxi(best_def, int(p.attr["def"]))
	assert_gte(int(keeper.attr["def"]), best_def, "the stand-in is not the best defender")


func test_the_stand_in_order_is_def_then_phy_then_overall_then_shirt() -> void:
	var pool: Array = [
		{"id": "a", "role": "ST", "def": 40, "phy": 90, "ovr": 80, "number": 9},
		{"id": "b", "role": "CB", "def": 70, "phy": 60, "ovr": 70, "number": 5},
		{"id": "c", "role": "RCB", "def": 70, "phy": 80, "ovr": 60, "number": 4},
		{"id": "d", "role": "LCB", "def": 70, "phy": 80, "ovr": 75, "number": 6},
		{"id": "e", "role": "CB", "def": 70, "phy": 80, "ovr": 75, "number": 3},
		{"id": "f", "role": "GK", "def": 90, "phy": 90, "ovr": 90, "number": 1},
	]
	var named: Variant = KeeperNomination.stand_in(pool)
	assert_not_null(named, "the nomination named nobody")
	assert_eq(str((named as Dictionary)["id"]), "e",
		"the nomination order did not break the tie by shirt number")
	var first_three := pool.slice(0, 3)
	assert_eq(str((KeeperNomination.stand_in(first_three) as Dictionary)["id"]), "c",
		"the nomination order did not break the tie by overall")


func test_a_no_change_injury_is_covered_by_a_stand_in() -> void:
	var eng := MatchEngine.new(79, HOME, AWAY, Callable(), {})
	var before = eng._gk_of(0)
	assert_not_null(before, "the match started with no keeper")
	eng._send_off_injured(before)
	eng.teams[0]["subs_left"] = 0
	assert_null(eng._gk_of(0), "the injured keeper stayed in goal")
	var subs_before := int(eng.teams[0]["subs_made"])
	var windows_before := int(eng.teams[0]["windows_used"])
	assert_true(eng._cover_goal(0), "the goal was left unguarded with no change left")
	var after = eng._gk_of(0)
	assert_not_null(after, "no body reached the keeper slot")
	assert_ne(str(after.key), str(before.key), "the injured keeper kept the gloves")
	assert_eq(int(eng.teams[0]["subs_made"]), subs_before, "the promotion spent a change")
	assert_eq(int(eng.teams[0]["windows_used"]), windows_before, "the promotion spent a window")
	var found := false
	for e in eng.events:
		if str(e.get("type", "")) == "stand_in_keeper" \
				and str(e.get("text", "")).find("ON THE GLOVES") >= 0:
			found = true
	assert_true(found, "the promotion wrote no typed event")


func test_a_no_bench_keeper_injury_is_covered_by_a_stand_in() -> void:
	var eng := MatchEngine.new(80, HOME, AWAY, Callable(), {})
	var data: Dictionary = eng.teams[0]["data"].duplicate(true)
	var bench: Array = []
	for b in data["bench"]:
		if str(b.get("role", "")) != "GK":
			bench.append(b)
	data["bench"] = bench
	eng.teams[0]["data"] = data
	var before = eng._gk_of(0)
	eng._send_off_injured(before)
	assert_true(eng._cover_goal(0), "the bench-less side left the goal open")
	var after = eng._gk_of(0)
	assert_not_null(after, "no stand-in reached the keeper slot")
	assert_ne(str(after.role), "GK", "a card keeper was fielded from nowhere")
	assert_eq(int(eng.teams[0]["subs_made"]), 0, "the promotion spent a change")


func test_a_bench_keeper_costs_one_change_and_no_window() -> void:
	var eng := MatchEngine.new(81, HOME, AWAY, Callable(), {})
	var before = eng._gk_of(0)
	eng._send_off_injured(before)
	assert_true(eng._cover_goal(0), "the bench keeper was never brought on")
	var after = eng._gk_of(0)
	assert_not_null(after, "the goal stayed open")
	assert_eq(str(after.role), "GK", "the bench keeper did not take the gloves")
	assert_ne(str(after.key), str(before.key), "the sent-off keeper kept the gloves")
	assert_eq(int(eng.teams[0]["subs_made"]), 1, "the bench keeper did not spend one change")
	assert_eq(int(eng.teams[0]["windows_used"]), 0, "the bench keeper spent a window")


func test_the_briefing_names_a_stand_in_only_when_no_card_keeper_starts() -> void:
	assert_ne(PreMatchModel._stand_in(_outfield_xi(HOME)), "",
		"the briefing did not name a stand-in")
	var normal: Array = TeamData.get_team(HOME)["starters"]
	assert_eq(PreMatchModel._stand_in(normal), "",
		"the briefing named a stand-in while the club's own keeper started")


func test_the_auto_path_prices_a_stand_in_as_the_outfielder_he_is() -> void:
	var team := TeamData.get_team(HOME)
	var xi: Array = []
	for p in team.get("starters", []):
		if str(p.get("role", "")) != "GK":
			xi.append(p)
	xi = xi.slice(0, 11)
	var plain := PoissonModel.team_strength({"starters": xi})
	var masked: Array = []
	for p in xi:
		var copy: Dictionary = (p as Dictionary).duplicate(true)
		copy["gk"] = {}
		masked.append(copy)
	var masked_strength := PoissonModel.team_strength({"starters": masked})
	assert_almost_eq(float(plain["defence"]), float(masked_strength["defence"]), 0.0001,
		"the Poisson path read a stand-in's keeper bars")
	var with_keeper := PoissonModel.team_strength(team)
	assert_ne(float(with_keeper["defence"]), float(plain["defence"]),
		"losing the keeper did not change the defensive weight")

func test_the_nearest_outfielder_takes_a_corner() -> void:
	var eng := MatchEngine.new(301)
	eng.phase = "play"
	var spot := Vector2(60.0, 34.0)
	var near = null
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			q.pos = Vector2(90.0, 5.0)
			if near == null:
				near = q
	near.pos = spot + Vector2(1.0, 0.0)
	eng._start_restart("corner", 0, spot)
	assert_eq(int(eng.restart["taker"]), int(near.id),
		"the nearest outfielder did not take the corner")


func test_the_lower_shirt_number_breaks_a_taker_tie() -> void:
	var eng := MatchEngine.new(302)
	eng.phase = "play"
	var spot := Vector2(60.0, 34.0)
	var a = null
	var b = null
	for q in eng.players:
		if q.team != 0 or q.is_gk:
			continue
		q.pos = Vector2(20.0, 60.0)
		if a == null:
			a = q
		elif b == null:
			b = q
	var low = a if int(a.number) < int(b.number) else b
	var high = b if low == a else a
	low.pos = spot + Vector2(2.0, 0.0)
	high.pos = spot + Vector2(0.0, 2.0)
	eng._start_restart("free_kick", 0, spot)
	assert_eq(int(eng.restart["taker"]), int(low.id),
		"the higher shirt number took a tied restart")


func test_the_keeper_never_takes_a_corner_free_kick_or_throw_in() -> void:
	var eng := MatchEngine.new(303)
	eng.phase = "play"
	var gk = eng._gk_of(0)
	gk.pos = Vector2(60.5, 34.0)
	for kind in ["corner", "free_kick", "throw_in"]:
		eng._start_restart(kind, 0, Vector2(60.0, 34.0))
		assert_ne(int(eng.restart["taker"]), int(gk.id), "the keeper took a %s" % kind)


func test_the_corner_ring_is_held_on_every_restart_tick() -> void:
	var eng := MatchEngine.new(304)
	eng.phase = "play"
	var spot := Vector2(eng.L, 0.0)
	eng._start_restart("corner", 0, spot)
	var opponent = null
	for q in eng.players:
		if q.team == 1 and not q.sent_off:
			q.pos = Vector2(60.0, 60.0)
			if opponent == null:
				opponent = q
	opponent.pos = spot + Vector2(-1.0, 1.0)
	opponent.target = spot
	eng._update_restart(0.05)
	assert_gte(opponent.pos.distance_to(spot), 9.15 - 0.001,
		"an opponent crowded the corner on a restart tick")
	assert_gte(opponent.target.distance_to(spot), 9.15 - 0.001,
		"a target inside the corner ring was not clamped")


func test_a_free_kick_walks_a_defender_onto_his_own_goal_line() -> void:
	var eng := MatchEngine.new(305)
	eng.phase = "play"
	var spot := Vector2(4.0, 34.0)
	var side: int = eng.defending_team(spot)
	var own: Vector2 = eng.own_goal_pos(side)
	var defender = null
	for q in eng.players:
		if q.team == side and not q.sent_off and not q.is_gk:
			q.pos = Vector2(60.0, 60.0)
			if defender == null:
				defender = q
	defender.pos = spot + Vector2(0.5 if own.x > spot.x else -0.5, 0.0)
	eng._start_restart("free_kick", 1 - side, spot)
	assert_almost_eq(defender.pos.x, own.x, 0.01,
		"a walked-out defender did not stand on his own goal line")
	assert_lte(absf(defender.pos.y - eng.W * 0.5), 3.66 + 0.01,
		"the goal-line stand was outside the posts")


func test_a_corner_has_no_goal_line_exception() -> void:
	var eng := MatchEngine.new(306)
	eng.phase = "play"
	var spot := Vector2(eng.L, 0.0)
	var side: int = eng.defending_team(spot)
	var own: Vector2 = eng.own_goal_pos(side)
	var defender = null
	for q in eng.players:
		if q.team == side and not q.sent_off and not q.is_gk:
			q.pos = Vector2(60.0, 60.0)
			if defender == null:
				defender = q
	defender.pos = spot + Vector2(0.5 if own.x < spot.x else -0.5, 0.5)
	eng._start_restart("corner", 1 - side, spot)
	assert_gte(defender.pos.distance_to(spot), 9.15 - 0.001,
		"a corner kept the free-kick goal-line exception")


func test_a_near_post_corner_aims_at_the_flag_it_was_taken_from() -> void:
	var eng := MatchEngine.new(307)
	MatchManagerTactics.apply(eng.manager, 0, {"corner": "near_post"}, "test")
	assert_lt(eng._corner_aim(0, Vector2(eng.L, 0.0)), eng.W * 0.5,
		"a near-post corner at the top flag aimed at the far post")
	assert_gt(eng._corner_aim(0, Vector2(eng.L, eng.W)), eng.W * 0.5,
		"a near-post corner at the bottom flag aimed at the far post")
	MatchManagerTactics.apply(eng.manager, 0, {"corner": "far_post"}, "test")
	assert_gt(eng._corner_aim(0, Vector2(eng.L, 0.0)), eng.W * 0.5,
		"a far-post corner at the top flag aimed at the near post")
	assert_lt(eng._corner_aim(0, Vector2(eng.L, eng.W)), eng.W * 0.5,
		"a far-post corner at the bottom flag aimed at the near post")


func test_a_short_corner_with_nobody_there_crosses_to_the_far_post() -> void:
	var eng := MatchEngine.new(308)
	MatchManagerTactics.apply(eng.manager, 0, {"corner": "short"}, "test")
	for q in eng.players:
		if q.team == 0 and not q.is_gk:
			q.pos = Vector2(40.0, 50.0)
	eng._start_restart("corner", 0, Vector2(eng.L, 0.0))
	eng._execute_restart()
	assert_eq(str(eng.restart["kick"]["kind"]), "cross",
		"a short corner with nobody near the flag did not cross")
	assert_eq(str(eng.restart["kick"]["routine"]), "far_post",
		"the short-corner fallback did not use the far post")


func test_a_corner_sends_the_four_nearest_box_roles_to_the_six_yard_box() -> void:
	var eng := MatchEngine.new(311)
	eng.phase = "play"
	var flag := Vector2(eng.L, 0.0)
	var mouth := Vector2(eng.L, eng.W * 0.5)
	var spots: Array = [Vector2(eng.L - 4.2, eng.W * 0.5 - 5.4),
		Vector2(eng.L - 4.2, eng.W * 0.5 + 5.4),
		Vector2(eng.L - 2.6, eng.W * 0.5 - 1.7),
		Vector2(eng.L - 2.6, eng.W * 0.5 + 1.7)]
	var lined := _line_up_for_a_corner(eng, 0, flag, mouth.x)
	var runners: Array = lined["runners"]
	var others: Array = lined["others"]
	eng._start_restart("corner", 0, flag)
	eng._update_restart(0.05)
	assert_gte(runners.size(), 4, "the squad has fewer than four box roles")
	for i in range(4):
		assert_eq(runners[i].target, spots[i],
			"the corner box did not send its %d-closest runner to spot %d" % [i + 1, i])
		assert_false(runners[i].pos in spots, "corner-box runner %d was placed, not sent" % i)
		assert_lte(eng.L - spots[i].x, 5.5, "a corner-box spot stood deeper than the six-yard line")
		assert_lte(absf(spots[i].y - eng.W * 0.5), 9.16, "a corner-box spot stood outside the six-yard box")
	for q in others:
		assert_false(spots.has(q.target), "%s was sent into the corner box" % q.name)
	for i in range(4, runners.size()):
		assert_false(spots.has(runners[i].target),
			"a fifth runner %s was sent into the corner box" % runners[i].name)


func test_the_corner_box_mirrors_to_the_left_goal() -> void:
	var eng := MatchEngine.new(312)
	eng.phase = "play"
	var flag := Vector2(0.0, 0.0)
	var spots: Array = [Vector2(4.2, eng.W * 0.5 - 5.4), Vector2(4.2, eng.W * 0.5 + 5.4),
		Vector2(2.6, eng.W * 0.5 - 1.7), Vector2(2.6, eng.W * 0.5 + 1.7)]
	var mouth := Vector2(0.0, eng.W * 0.5)
	var lined := _line_up_for_a_corner(eng, 1, flag, mouth.x)
	var runners: Array = lined["runners"]
	eng._start_restart("corner", 1, flag)
	eng._update_restart(0.05)
	for i in range(4):
		assert_eq(runners[i].target, spots[i],
			"the corner box did not mirror to the left goal at spot %d" % i)


func _line_up_for_a_corner(eng, team: int, flag: Vector2, mouth_x: float) -> Dictionary:
	var dir := 1.0 if flag.x > eng.L * 0.5 else -1.0
	var mouth := Vector2(mouth_x, eng.W * 0.5)
	var box_roles: Array = ["ST", "RCB", "LCB", "CAM", "RW", "LW", "RDM", "LDM"]
	var runners: Array = []
	var others: Array = []
	for q in eng.players:
		if q.team != team or q.sent_off:
			continue
		q.pos = Vector2(20.0, q.pos.y)
		q.target = q.pos
		if q.is_gk or not box_roles.has(str(q.role)):
			others.append(q)
		else:
			runners.append(q)
	runners.sort_custom(func(a, b): return int(a.number) < int(b.number))
	assert_gte(runners.size(), 4, "the side has fewer than four box roles")
	for i in range(runners.size()):
		runners[i].pos = mouth - Vector2(dir * (5.0 + float(i)), 0.0)
		runners[i].target = runners[i].pos
	for i in range(others.size()):
		others[i].pos = mouth - Vector2(dir * (1.0 + float(i) * 0.1), 0.0)
		others[i].target = others[i].pos
	return {"runners": runners, "others": others}


func test_every_restart_kind_keeps_its_own_wait() -> void:
	assert_almost_eq(MatchRestartPace.wait_for("kickoff"), 1.6, 0.001, "kickoff wait drifted")
	assert_almost_eq(MatchRestartPace.wait_for("throw_in"), 1.5, 0.001, "throw-in wait drifted")
	assert_almost_eq(MatchRestartPace.wait_for("goal_kick"), 2.4, 0.001, "goal-kick wait drifted")
	assert_almost_eq(MatchRestartPace.wait_for("corner"), 3.2, 0.001, "corner wait drifted")
	assert_almost_eq(MatchRestartPace.wait_for("free_kick"), 2.8, 0.001, "free-kick wait drifted")
	assert_almost_eq(MatchRestartPace.wait_for("penalty"), 3.6, 0.001, "penalty wait drifted")
	var eng := MatchEngine.new(309)
	eng.phase = "play"
	eng._start_restart("free_kick", 0, Vector2(60.0, 34.0))
	assert_almost_eq(float(eng.restart["base_delay"]), 2.8, 0.001,
		"a foul free kick did not wait its own 2.8 s")
	assert_almost_eq(eng.restart_timer, 2.8, 0.001, "the free-kick timer was shortened")


func test_an_indirect_free_kick_is_never_shot_by_the_taker() -> void:
	for seed in range(1, 30):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng._start_restart("free_kick", 0, Vector2(eng.L - 20.0, 34.0), true)
		eng._execute_restart()
		assert_ne(str(eng.restart["kick"]["kind"]), "shoot",
			"seed %d shot an indirect free kick" % seed)


func test_a_lead_lengthens_the_hold_with_time_wasting_from_the_70th() -> void:
	var eng := _eng()
	eng.half = 2
	eng.clock = 4199.0
	var taker = _taker(eng)
	eng.score[0] = 1
	MatchManagerTactics.apply(eng.manager, 0, {"time_wasting": 0.0}, "test")
	var early: float = MatchRestarts.patience(eng, taker, "throw_in", 0)
	eng.clock = 4201.0
	var plain: float = MatchRestarts.patience(eng, taker, "throw_in", 0)
	MatchManagerTactics.apply(eng.manager, 0, {"time_wasting": 0.9}, "test")
	var managed: float = MatchRestarts.patience(eng, taker, "throw_in", 0)
	assert_gt(managed, plain, "a leading side's time-wasting did not lengthen the hold")
	assert_gt(plain, early, "the 70th-minute window did not change a level-margin hold")
	assert_eq(MatchRestarts.patience(eng, taker, "kickoff", 0), 0.0,
		"a kickoff carried a hold")



const SEAT_SEED := 2094
const SEAT_SHAPE := "3-4-2-1"
const SEAT_ROLES := ["GK", "RCB", "LCB", "LCB", "RB", "RDM", "LDM", "LB", "CAM", "RW", "ST"]


func _side(eng, t: int) -> Array:
	var out: Array = []
	for q in eng.players:
		if q.team == t and not q.sent_off:
			out.append(q)
	return out


func _seat_keeper(side: Array):
	for q in side:
		if q.is_gk:
			return q
	return null


func _seat_furth(eng, shape: String = SEAT_SHAPE) -> void:
	var data: Dictionary = (eng.teams[0]["data"] as Dictionary).duplicate(true)
	data["formation"] = shape
	var starters: Array = data["starters"]
	for i in range(starters.size()):
		(starters[i] as Dictionary).erase("shirt")
		(starters[i] as Dictionary)["role"] = SEAT_ROLES[i]
	eng.teams[0]["data"] = data
	eng._build_squads()


func _assert_seated(side: Array, formation: String) -> void:
	var seen := {}
	for q in side:
		var shirt := int(q.shirt)
		assert_between(shirt, 1, side.size(),
			"shirt %d is off the 1..%d board" % [shirt, side.size()])
		assert_false(seen.has(shirt), "two players hold shirt %d" % shirt)
		seen[shirt] = true
		assert_eq(q.base, Formations.slot_at(formation, shirt - 1),
			"shirt %d does not stand in his own slot" % shirt)
	assert_eq(seen.size(), side.size(), "the side does not fill shirts 1..%d" % side.size())
	var keeper = _seat_keeper(side)
	assert_not_null(keeper, "the side lost its keeper")
	if keeper != null:
		assert_eq(int(keeper.shirt), 1, "the keeper is not in shirt 1")


func test_kickoff_seats_a_duplicated_xi_by_shirt() -> void:
	var eng := MatchEngine.new(SEAT_SEED, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	var side := _side(eng, 0)
	assert_eq(side.size(), 11, "the Fürth side did not field eleven")
	_assert_seated(side, SEAT_SHAPE)
	var lcb_bases: Array = []
	for q in side:
		if str(q.role) == "LCB":
			lcb_bases.append(q.base)
	assert_eq(lcb_bases.size(), 2, "the XI lost a second LCB")
	assert_true(lcb_bases[0].distance_to(lcb_bases[1]) > 0.05,
		"two centre-backs stack on one spot")
	for q in side:
		if str(q.role) == "RW":
			assert_eq(q.base, Formations.slot_at(SEAT_SHAPE, 9),
				"the RW left the second CAM shirt for a fallback spot")


func test_saved_starters_carry_their_row_order_shirt() -> void:
	var team := TeamData.get_team("GER-SGF1")
	var starters: Array = team["starters"]
	assert_eq(starters.size(), 11, "the club row does not list eleven starters")
	for i in range(starters.size()):
		assert_eq(int((starters[i] as Dictionary).get("shirt", 0)), i + 1,
			"starter row %d lost its slot-order shirt" % (i + 1))


func test_explicit_shirts_survive_and_the_keeper_takes_shirt_one() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 1, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	var data: Dictionary = (eng.teams[0]["data"] as Dictionary).duplicate(true)
	var starters: Array = data["starters"]
	for i in range(starters.size()):
		(starters[i] as Dictionary)["shirt"] = i + 1
	(starters[0] as Dictionary)["shirt"] = 5
	(starters[4] as Dictionary)["shirt"] = 1
	(starters[0] as Dictionary)["role"] = "RCB"
	(starters[1] as Dictionary)["role"] = "GK"
	eng.teams[0]["data"] = data
	eng._build_squads()
	_assert_seated(_side(eng, 0), SEAT_SHAPE)


func test_duplicated_shirt_input_falls_back_to_row_order() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 2, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	var data: Dictionary = (eng.teams[0]["data"] as Dictionary).duplicate(true)
	var starters: Array = data["starters"]
	for i in range(starters.size()):
		(starters[i] as Dictionary)["shirt"] = i + 1
	(starters[2] as Dictionary)["shirt"] = 2
	eng.teams[0]["data"] = data
	eng._build_squads()
	_assert_seated(_side(eng, 0), SEAT_SHAPE)


func test_a_shape_change_reseats_into_contiguous_slots() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 3)
	MatchManagerTactics.apply(eng.manager, 0, {"formation": "4-4-2"}, "test")
	_assert_seated(_side(eng, 0), "4-4-2")
	assert_eq(str(eng.manager.tactics_for(0).formation), "4-4-2",
		"the live formation was not stored")


func test_a_furth_switch_keeps_both_centre_backs_apart() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 4, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	MatchManagerTactics.apply(eng.manager, 0, {"formation": "5-3-2"}, "test")
	var side := _side(eng, 0)
	_assert_seated(side, "5-3-2")
	var back := 0
	for q in side:
		if int(q.shirt) in [2, 3, 4, 5, 6] and str(q.role) in ["RCB", "CB", "LCB"]:
			back += 1
	assert_gte(back, 2, "the back line lost its centre-backs")


func test_a_red_card_leaves_a_short_side_contiguous() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 5, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	for q in _side(eng, 0):
		if int(q.shirt) == 11:
			q.sent_off = true
			break
	MatchManagerTactics.apply(eng.manager, 0, {"formation": "5-3-2"}, "test")
	_assert_seated(_side(eng, 0), "5-3-2")
	assert_eq(_side(eng, 0).size(), 10, "the sent-off player stayed on the pitch")


func test_a_substitute_inherits_the_shirt() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 6)
	var off = _outfield(eng, 0)
	var before_shirt: int = off.shirt
	var before_base: Vector2 = off.base
	assert_true(eng._bring_on(0, off, false, true, {}),
		"the half-time substitution was refused")
	var on = null
	for q in eng.players:
		if q.team == 0 and q.id >= 200:
			on = q
			break
	assert_not_null(on, "no substitute came on")
	assert_eq(int(on.shirt), before_shirt, "the substitute lost the outgoing shirt")
	assert_eq(on.base, before_base, "the substitute lost the outgoing base")


func test_a_stand_in_keeper_takes_shirt_one() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 7)
	var keeper = _seat_keeper(_side(eng, 0))
	keeper.sent_off = true
	assert_true(eng._promote_stand_in(0), "no outfielder took the gloves")
	var gloves = _seat_keeper(_side(eng, 0))
	assert_not_null(gloves, "the stand-in did not stay in goal")
	assert_ne(str(gloves.key), str(keeper.key), "the sent-off keeper still stands in goal")
	assert_eq(int(gloves.shirt), 1, "the stand-in keeper did not take shirt 1")
	assert_eq(gloves.base, Formations.slot_at("4-2-3-1", 0),
		"the stand-in keeper did not take the keeper slot")


func test_snapshots_and_exported_sides_keep_the_shirt() -> void:
	var eng := MatchEngine.new(SEAT_SEED + 8, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	var q = _side(eng, 0)[3]
	var twin = MatchPlayer.new()
	twin.restore(q.snapshot())
	assert_eq(int(twin.shirt), int(q.shirt), "the restore dropped the shirt")
	var rows: Array = eng.sides_dict()["home"]
	assert_eq(rows.size(), 11, "sides_dict lost a starter")
	for i in range(rows.size()):
		assert_eq(int((rows[i] as Dictionary).get("shirt", 0)), i + 1,
			"sides_dict row %d dropped its shirt" % (i + 1))


func test_the_engine_seating_audit_stays_green_and_trips_sharing() -> void:
	LineupSeating.enabled = true
	LineupSeating.assert_on_breach = false
	var eng := MatchEngine.new(SEAT_SEED + 9, "GER-SGF1", "GER-FCN1")
	_seat_furth(eng)
	var kickoff: Dictionary = LineupSeating.audit("kickoff", eng)
	assert_true(bool(kickoff.get("ok", false)),
		"kick-off seating audit tripped: %s" % str(kickoff.get("breaches", [])))
	MatchManagerTactics.apply(eng.manager, 0, {"formation": "4-3-3"}, "test")
	var reseat: Dictionary = LineupSeating.audit("reseat", eng, 0)
	assert_true(bool(reseat.get("ok", false)),
		"reseat seating audit tripped: %s" % str(reseat.get("breaches", [])))
	var side := _side(eng, 0)
	side[3].shirt = side[2].shirt
	var report: Dictionary = LineupSeating.audit("sub", eng)
	assert_false(bool(report.get("ok", true)), "two players sharing a shirt passed the audit")
	var ids: Array = []
	for b in (report.get("breaches", []) as Array):
		ids.append(str((b as Dictionary).get("id", "")))
	assert_true(ids.has("C-LINEUP-07"), "the breach did not name C-LINEUP-07")
	LineupSeating.enabled = false


func test_the_seated_corpus_holds_across_catalogue_shapes() -> void:
	var shapes: Array = Formations.FORMATIONS.keys()
	assert_gte(shapes.size(), 12, "the shape catalogue shrank")
	var fuzz := RandomNumberGenerator.new()
	fuzz.seed = SEAT_SEED
	for shape in shapes:
		var eng := MatchEngine.new(SEAT_SEED + int(fuzz.randi() % 1000),
			"GER-SGF1", "GER-FCN1")
		var data: Dictionary = (eng.teams[0]["data"] as Dictionary).duplicate(true)
		data["formation"] = str(shape)
		eng.teams[0]["data"] = data
		eng._build_squads()
		_assert_seated(_side(eng, 0), str(shape))
		MatchManagerTactics.apply(eng.manager, 0, {"formation": "5-3-2"}, "test")
		_assert_seated(_side(eng, 0), "5-3-2")
		LineupSeating.enabled = true
		LineupSeating.assert_on_breach = false
		var report: Dictionary = LineupSeating.audit("reseat", eng, 0)
		assert_true(bool(report.get("ok", false)),
			"%s reseating tripped the audit: %s" % [shape, str(report.get("breaches", []))])
		LineupSeating.enabled = false


func test_the_off_shape_corpus_survives_short_sides_subs_and_stand_ins() -> void:
	var shapes: Array = Formations.FORMATIONS.keys()
	var fuzz := RandomNumberGenerator.new()
	fuzz.seed = SEAT_SEED + 11
	for i in range(shapes.size()):
		var from_shape: String = str(shapes[i])
		var to_shape: String = str(shapes[(i + 1) % shapes.size()])
		if to_shape == from_shape:
			continue
		LineupSeating.enabled = true
		LineupSeating.assert_on_breach = false
		var eng := MatchEngine.new(SEAT_SEED + 100 + i, "GER-SGF1", "GER-FCN1")
		_seat_furth(eng, from_shape)
		eng.manager.tactics[0].formation = from_shape
		_assert_seated(_side(eng, 0), from_shape)
		for q in _side(eng, 0):
			if int(q.shirt) in [10, 11]:
				q.sent_off = true
		MatchManagerTactics.apply(eng.manager, 0, {"formation": to_shape}, "test")
		_assert_seated(_side(eng, 0), to_shape)
		var audit: Dictionary = LineupSeating.audit("reseat", eng, 0)
		assert_true(bool(audit.get("ok", false)),
			"%s to %s with a short side tripped the audit: %s"
				% [from_shape, to_shape, str(audit.get("breaches", []))])
		var off = null
		for q in _side(eng, 0):
			if not q.is_gk and int(q.shirt) == 2:
				off = q
				break
		assert_not_null(off, "the back line lost its second shirt")
		var shirt: int = off.shirt
		assert_true(eng._bring_on(0, off, false, true, {}),
			"the half-time substitution was refused")
		var on = null
		for q in eng.players:
			if q.team == 0 and q.id >= 200:
				on = q
				break
		assert_eq(int(on.shirt), shirt, "the substitute lost the outgoing shirt")
		var keeper = _seat_keeper(_side(eng, 0))
		keeper.sent_off = true
		assert_true(eng._promote_stand_in(0), "no outfielder took the gloves")
		var gloves = _seat_keeper(_side(eng, 0))
		assert_eq(int(gloves.shirt), 1, "the stand-in keeper did not take shirt 1")
		var live: Dictionary = LineupSeating.audit("stand_in", eng)
		assert_true(bool(live.get("ok", false)),
			"%s stand-in tripped the audit: %s" % [to_shape, str(live.get("breaches", []))])
		LineupSeating.enabled = false
