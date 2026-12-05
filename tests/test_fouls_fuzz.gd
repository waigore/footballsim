extends GdToolsTest


const SEEDS := 40
const HANDBALL_SEEDS := 200
const HANDBALL_REGISTRY := "res://data/handball_constraints.json"
const HANDBALL_DOMAIN := "handball"


func before_all() -> void:
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false


func after_all() -> void:
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


func _dir_of(eng, t: int) -> int:
	return int(eng.teams[t]["dir"])


func _advanced_x(eng, victim_team: int) -> float:
	return eng.L * 0.80 if _dir_of(eng, victim_team) == 1 else eng.L * 0.20


func _fouler_box_spot(eng, fouler_team: int) -> Vector2:
	var own: Vector2 = eng.own_goal_pos(fouler_team)
	return Vector2(own.x + (10.0 if own.x < eng.L * 0.5 else -10.0), eng.W * 0.5)


func _place(eng, fouler, victim, spot: Vector2, behind: int, keeper_behind: bool) -> void:
	var dir: int = _dir_of(eng, victim.team)
	victim.pos = spot
	victim.vel = Vector2.ZERO
	fouler.pos = spot - Vector2(float(dir) * 0.8, 0.0)
	fouler.vel = Vector2.ZERO
	var placed := 0
	for p in eng.players:
		if p == fouler or p.team != fouler.team:
			continue
		if p.is_gk:
			p.pos = spot + Vector2(float(dir) * 2.0, 0.0) if keeper_behind \
				else spot - Vector2(float(dir) * 10.0, 0.0)
			continue
		if placed < behind:
			p.pos = spot + Vector2(float(dir) * (3.0 + float(placed) * 2.0), 0.0)
			placed += 1
		else:
			p.pos = spot - Vector2(float(dir) * 6.0, 0.0)
		p.vel = Vector2.ZERO


func _handball_record(rng: RandomNumberGenerator) -> Dictionary:
	var in_box := rng.randf() < 0.6
	var keeper := rng.randf() < 0.2
	var already := rng.randf() < 0.3
	var defending_dir := rng.randi_range(0, 1)
	var mark := Vector2(HandballConstraints.mark_x(defending_dir), HandballConstraints.FIELD_W * 0.5)
	var card := ""
	var restart := "free_kick"
	var pos := Vector2(rng.randf_range(20.0, 85.0), rng.randf_range(5.0, 63.0))
	var sent := false
	if in_box and not keeper:
		card = "red_second" if already else "yellow"
		sent = already
		restart = "penalty"
		pos = mark
	return {
		"keeper": keeper, "in_box": in_box, "awarded": not (keeper and in_box),
		"restart": restart, "pos_x": pos.x, "pos_y": pos.y, "card": card,
		"already_booked": already, "sent_off": sent, "defending_dir": defending_dir,
	}


func _handball_legal(record: Dictionary) -> bool:
	if bool(record["keeper"]) and bool(record["in_box"]):
		return not bool(record["awarded"]) and str(record["card"]) == ""
	if not bool(record["in_box"]):
		return str(record["card"]) == ""
	if str(record["restart"]) != "penalty":
		return false
	var mark := Vector2(HandballConstraints.mark_x(int(record["defending_dir"])),
		HandballConstraints.FIELD_W * 0.5)
	if absf(float(record["pos_x"]) - mark.x) > 0.01 or absf(float(record["pos_y"]) - mark.y) > 0.01:
		return false
	if bool(record["already_booked"]):
		return str(record["card"]) == "red_second" and bool(record["sent_off"])
	return str(record["card"]) == "yellow" and not bool(record["sent_off"])


func test_outside_the_box_a_last_man_foul_is_always_red() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(_advanced_x(eng, 1), eng.W * 0.5), 0, true)
		assert_false(eng.in_penalty_box(victim.pos, 0),
			"seed %d: the fixture placed the victim in the box" % seed)
		eng._award_foul(fouler, victim)
		assert_true(fouler.red, "seed %d: an outside-box last-man foul was not a red" % seed)
		assert_eq(str(eng.restart.get("type", "")), "free_kick",
			"seed %d: an outside-box last-man foul was not a free kick" % seed)


func test_inside_the_box_a_last_man_foul_is_yellow_or_second_yellow() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, _fouler_box_spot(eng, 0), 0, true)
		assert_true(eng.in_penalty_box(victim.pos, 0),
			"seed %d: the fixture never placed the victim in the box" % seed)
		eng._award_foul(fouler, victim)
		assert_eq(str(eng.restart.get("type", "")), "penalty",
			"seed %d: a box last-man foul was not a penalty" % seed)
		assert_eq(int(fouler.yellow), 1, "seed %d: a box last-man foul booked no yellow" % seed)
		assert_false(fouler.sent_off, "seed %d: a first box last-man yellow sent him off" % seed)


func test_a_second_box_last_man_foul_sends_off() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		fouler.yellow = 1
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, _fouler_box_spot(eng, 0), 0, true)
		eng._award_foul(fouler, victim)
		assert_true(fouler.sent_off,
			"seed %d: a second box last-man yellow did not send him off" % seed)
		assert_eq(str(eng.restart.get("type", "")), "penalty",
			"seed %d: the send-off lost the penalty" % seed)


func test_one_outfielder_plus_the_keeper_is_not_a_last_man_foul() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(_advanced_x(eng, 1), eng.W * 0.5), 1, true)
		eng._award_foul(fouler, victim)
		assert_false(fouler.red,
			"seed %d: one outfielder plus the keeper was still a last-man red" % seed)


func test_the_keeper_alone_behind_is_a_last_man_foul() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(_advanced_x(eng, 1), eng.W * 0.5), 0, true)
		eng._award_foul(fouler, victim)
		assert_true(fouler.red,
			"seed %d: the keeper as the only man back was not a last-man red" % seed)


func test_an_ordinary_foul_never_takes_the_straight_red() -> void:
	for seed in range(1, SEEDS + 1):
		var eng := MatchEngine.new(seed)
		eng.phase = "play"
		eng.restart = {}
		var fouler = _outfield(eng, 0)
		var victim = _outfield(eng, 1)
		_place(eng, fouler, victim, Vector2(eng.L * 0.5, eng.W * 0.5), 3, false)
		eng._award_foul(fouler, victim)
		assert_false(fouler.red, "seed %d: an ordinary foul took the straight-red path" % seed)


func test_seeded_foul_records_match_the_law() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var cover_outfield := rng.randi_range(0, 3)
		var keeper_goal_side := rng.randf() < 0.5
		var advanced := rng.randf() < 0.6
		var in_box := rng.randf() < 0.4
		var already := rng.randf() < 0.3
		var cover := cover_outfield + (1 if keeper_goal_side else 0)
		var dogso: bool = advanced and cover <= 1
		var card := ""
		var restart := "free_kick"
		if dogso and not in_box:
			card = "red"
		elif dogso:
			card = "red_second" if already else "yellow"
			restart = "penalty"
		elif rng.randf() < 0.11:
			card = "yellow"
		var sent: bool = card in ["red", "red_second"]
		var record := {"advanced": advanced, "cover": cover,
			"cover_outfield": cover_outfield, "keeper_goal_side": keeper_goal_side,
			"in_box": in_box, "restart": restart, "pos_x": 11.0, "pos_y": 34.0,
			"card": card, "already_booked": already, "sent_off": sent, "defending_dir": 1}
		var report := FoulConstraints.audit("foul", record)
		assert_true(bool(report.get("ok", false)),
			"seed %d judged a legal record as %s" % [seed, JSON.stringify(_ids(report))])


func test_a_broken_variant_trips_its_predicate() -> void:
	var broken := {"advanced": true, "cover": 2, "cover_outfield": 2,
		"keeper_goal_side": false, "in_box": false, "restart": "free_kick",
		"pos_x": 70.0, "pos_y": 34.0, "card": "red", "already_booked": false,
		"sent_off": true, "defending_dir": -1}
	var ids := _ids(FoulConstraints.audit("foul", broken))
	assert_true(ids.has("C-FOUL-03"), "a red with two behind slipped: %s" % JSON.stringify(ids))


func test_every_predicate_is_covered_by_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all("res://data/fouls_plants.json"):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/fouls_constraints.json"))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))


func test_seeded_handball_records_match_the_law() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, HANDBALL_SEEDS + 1):
		rng.seed = seed
		var record := _handball_record(rng)
		var expected := _handball_legal(record)
		var report := HandballConstraints.audit(HANDBALL_DOMAIN, record)
		assert_eq(bool(report.get("ok", false)), expected,
			"seed %d judged %s as %s (got %s)" % [seed, JSON.stringify(record),
				str(expected), JSON.stringify(_ids(report))])


func test_generated_boxes_place_every_penalty_on_the_mark() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, HANDBALL_SEEDS + 1):
		rng.seed = seed
		var record := _handball_record(rng)
		if not bool(record["in_box"]) or bool(record["keeper"]):
			continue
		var report := HandballConstraints.audit(HANDBALL_DOMAIN, record)
		assert_false(_ids(report).has("C-HANDBALL-01"),
			"seed %d placed a penalty off the mark" % seed)


func test_a_broken_handball_variant_trips_its_predicate() -> void:
	var broken := _handball_record(RandomNumberGenerator.new())
	broken["keeper"] = false
	broken["in_box"] = true
	broken["awarded"] = true
	broken["restart"] = "penalty"
	broken["pos_x"] = 20.0
	broken["pos_y"] = 34.0
	broken["card"] = ""
	broken["already_booked"] = false
	broken["sent_off"] = false
	broken["defending_dir"] = 1
	var ids := _ids(HandballConstraints.audit(HANDBALL_DOMAIN, broken))
	assert_true(ids.has("C-HANDBALL-01"), "an off-mark penalty slipped: %s" % JSON.stringify(ids))
	assert_true(ids.has("C-HANDBALL-02"), "a missing box card slipped: %s" % JSON.stringify(ids))


func test_every_handball_predicate_is_covered_by_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all("res://data/handball_plants.json"):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HANDBALL_REGISTRY))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))
