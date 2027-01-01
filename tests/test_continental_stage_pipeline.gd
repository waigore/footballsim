extends GdToolsTest


class FakePipeline extends ContinentalStagePipeline:
	var ids: Array = []
	var active: Array = []
	var rounds: Dictionary = {}
	var rules: Dictionary = {}
	var drawn: Dictionary = {}
	var complete: Dictionary = {}
	var drop_rows: Dictionary = {}
	var entrants_by_stage: Dictionary = {}
	var pool_by_stage: Dictionary = {}
	var blocked := false
	var calls: Array = []

	func all_ids() -> Array:
		return ids

	func active_ids(_save: LeagueSave) -> Array:
		return active

	func pump_ids(_season: LeagueSeason) -> Array:
		return active

	func round_ids(competition_id: String) -> Array:
		return rounds.get(competition_id, [])

	func round_rule(competition_id: String, round_id: String) -> Dictionary:
		return rules.get(_key(competition_id, round_id), {})

	func has_stage(competition_id: String, round_id: String) -> bool:
		return drawn.has(_key(competition_id, round_id))

	func stage_complete(competition_id: String, round_id: String) -> bool:
		return complete.has(_key(competition_id, round_id))

	func drops(competition_id: String, round_id: String) -> Array:
		return drop_rows.get(_key(competition_id, round_id), [])

	func entrants(competition_id: String, round_id: String) -> Array:
		return entrants_by_stage.get(_key(competition_id, round_id), [])

	func pump_allowed() -> bool:
		return not blocked

	func pool_for(_season: LeagueSeason, competition_id: String, round_id: String) -> Array:
		return pool_by_stage.get(_key(competition_id, round_id), ["A", "B"])

	func draw_stage(_season: LeagueSeason, competition_id: String, round_id: String,
			pool: Array) -> bool:
		var key := _key(competition_id, round_id)
		calls.append([competition_id, round_id, pool])
		if drawn.has(key):
			return false
		drawn[key] = true
		return true

	func _key(competition_id: String, round_id: String) -> String:
		return "%s|%s" % [competition_id, round_id]


func _season() -> LeagueSeason:
	var season := LeagueSeason.new()
	season.save = LeagueSave.new()
	return season


func test_pump_draws_only_ready_rounds_and_stops() -> void:
	var pipe := FakePipeline.new()
	pipe.ids = ["A"]
	pipe.active = ["A"]
	pipe.rounds = {"A": ["R1", "R2"]}
	var season := _season()
	assert_eq(pipe.pump(season), 1, "the pump did not draw exactly the opening round")
	assert_eq(pipe.calls.size(), 1, "the pump drew more than the ready round")
	assert_eq(str((pipe.calls[0] as Array)[1]), "R1", "the pump drew a later round first")
	pipe.complete["A|R1"] = true
	assert_eq(pipe.pump(season), 1, "the next round did not open after the first completed")
	assert_eq(str((pipe.calls[1] as Array)[1]), "R2", "the pump drew the wrong second round")
	assert_eq(pipe.pump(season), 0, "the pump redrew a drawn round")


func test_feeders_and_drop_sources_gate_a_round() -> void:
	var pipe := FakePipeline.new()
	pipe.ids = ["X", "A"]
	pipe.active = ["A"]
	pipe.rounds = {"A": ["Q", "R"], "X": ["F"]}
	pipe.rules = {"A|R": {"feeds": ["Q"]}}
	pipe.drop_rows = {"X|F": [{"to": "A", "round": "R", "count": 1}]}
	var season := _season()
	assert_false(pipe.ready("A", "R"), "the round opened with its feeder undrawn")
	pipe.drawn["A|Q"] = true
	pipe.complete["A|Q"] = true
	assert_false(pipe.ready("A", "R"), "the round opened before its drop source finished")
	pipe.drawn["X|F"] = true
	pipe.complete["X|F"] = true
	assert_true(pipe.ready("A", "R"), "the round stayed shut after every source finished")
	assert_eq(pipe.drop_sources("A", "R"), [{"competition": "X", "round": "F"}],
		"the drop source lookup drifted")
	assert_eq(pipe.pump(season), 1, "the pump skipped the ready round")


func test_start_opens_the_first_round_only_for_active_competitions() -> void:
	var pipe := FakePipeline.new()
	pipe.ids = ["A", "B"]
	pipe.active = ["A"]
	pipe.rounds = {"A": ["R1", "R2"], "B": ["R1"]}
	pipe.entrants_by_stage = {"A|R1": ["a", "b"]}
	var season := _season()
	pipe.start(season)
	assert_eq(pipe.calls.size(), 1, "start drew more than the active first round")
	assert_eq(pipe.calls[0], ["A", "R1", ["a", "b"]], "start drew the wrong first round")
	assert_true(pipe.has_stage("A", "R1"), "start did not open the first round")
	assert_false(pipe.has_stage("B", "R1"), "start drew an inactive competition")
	assert_eq(pipe.pump(season), 0, "the next round opened before the first completed")


func test_pump_waits_for_a_blocked_draw_and_a_short_pool() -> void:
	var pipe := FakePipeline.new()
	pipe.ids = ["A"]
	pipe.active = ["A"]
	pipe.rounds = {"A": ["R1"]}
	var season := _season()
	pipe.blocked = true
	assert_eq(pipe.pump(season), 0, "a blocked draw still pumped")
	pipe.blocked = false
	pipe.pool_by_stage = {"A|R1": ["only"]}
	assert_eq(pipe.pump(season), 0, "a one-club pool was drawn")
	assert_eq(pipe.calls.size(), 0, "the blocked rounds reached the drawer")
	assert_eq(pipe.pump(null), 0, "a null season pumped")
	pipe.start(null)
	pipe.start(LeagueSeason.new())
	assert_eq(pipe.calls.size(), 0, "a missing season drew a cut")
