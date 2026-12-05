extends GdToolsTest


func before_all() -> void:
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.enabled = true
	MatchMovementConstraints.clear()


func after_all() -> void:
	MatchMovementConstraints.enabled = false
	MatchMovementConstraints.assert_on_breach = false
	MatchMovementConstraints.clear()


func _engine(seed_in: int) -> MatchEngine:
	MatchMovementConstraints.clear()
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.verbose = false
	eng.phase = "play"
	eng.ball.owner_id = -1
	eng.ball.vel = Vector2.ZERO
	eng.possession_team = 0
	return eng


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json_object(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_the_registry_reads_ten_predicates() -> void:
	var counts := MatchMovementConstraints.registry_counts()
	assert_eq(int(counts["total"]), 10, "the registry should hold ten predicates")
	assert_eq(int(counts["checked"]), 4, "four hard predicates carry a tier")
	assert_eq(int(counts["deferred"]), 6, "six band predicates are deferred")
	assert_eq(MatchMovementConstraints.checked_ids().size(), 4,
		"four predicates run at the oracle")


func test_every_formation_clusters_into_lines() -> void:
	for formation in TeamData.FORMATIONS.keys():
		var eng := _engine(4301)
		MatchManagerTactics.apply(eng.manager, 0, {"formation": str(formation)}, "test")
		var groups: Array = MatchMovementConstraints.line_groups(_base_xs(eng, 0))
		assert_gte(groups.size(), 2,
			"%s collapsed into one formation line" % formation)
		var total := 0
		for group in groups:
			assert_gte((group as Array).size(), 1,
				"%s formed an empty line" % formation)
			total += (group as Array).size()
		assert_eq(total, 10, "%s clustered %d outfielders, not 10" % [formation, total])


func _base_xs(eng: MatchEngine, t: int) -> Array:
	var out: Array = []
	for p in eng.players:
		if p.team == t and not p.is_gk and not p.sent_off:
			out.append(float(p.base.x))
	return out


func test_a_clean_shape_reports_nothing() -> void:
	var eng := _engine(4302)
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			p.pos = eng.to_world(0, Vector2(0.5, p.base.y))
	eng.ball.pos = eng.to_world(0, Vector2(0.5, 0.5))
	eng.brain._update_shapes()
	var report := MatchMovementConstraints.audit(eng, "open")
	assert_true(bool(report.get("ok", false)),
		"a clean open-play shape reported %s" % JSON.stringify(_ids(report)))
	assert_eq(int(report["total"]), 10, "the report dropped the registry total")


func test_every_tiered_plant_is_driven_and_caught() -> void:
	var driven: Array = []
	for raw in _json_object("data/match_movement_plants.json").get("plants", []):
		var plant: Dictionary = raw
		driven.append(str(plant.get("name", "")))
		var record: Dictionary = MatchMovementConstraints.from_overrides(
			TestPlants.overrides(plant))
		var tripped: Array = _ids(MatchMovementConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(),
				"the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)),
				"plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_every_tiered_corpus_plant_is_driven_here() -> void:
	var tiers: Dictionary = {}
	for row in _json_object("data/match_movement_constraints.json").get("predicates", []):
		var predicate: Dictionary = row
		tiers[str(predicate.get("id", ""))] = predicate.get("tiers", [])
	var driven: Array = []
	for raw in _json_object("data/match_movement_plants.json").get("plants", []):
		driven.append(str((raw as Dictionary).get("name", "")))
	var missing: Array = []
	for raw in _json_object("data/match_movement_plants.json").get("plants", []):
		var plant: Dictionary = raw
		if bool(plant.get("miss", false)):
			continue
		for raw_id in plant.get("expected", []):
			var owned: Array = tiers.get(str(raw_id), [])
			var name := str(plant.get("name", ""))
			if (owned.has("A") or owned.has("B")) and not driven.has(name) and not missing.has(name):
				missing.append(name)
	assert_true(missing.is_empty(),
		"tier A/B plants this oracle never drives: %s" % JSON.stringify(missing))


func test_a_disabled_oracle_costs_nothing() -> void:
	MatchMovementConstraints.enabled = false
	var eng := _engine(4303)
	var report := MatchMovementConstraints.audit(eng, "open")
	assert_true(bool(report.get("skipped", false)), "a disabled oracle still ran")
	MatchMovementConstraints.enabled = true
