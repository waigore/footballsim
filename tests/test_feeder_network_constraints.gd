extends GdToolsTest

const PLANTS := "res://data/feeder_network_plants.json"
const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("feeder_network_2255")


func after_all() -> void:
	FeederNetworkConstraints.clear()
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _plants() -> Array:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANTS))
	return (doc as Dictionary).get("plants", []) if doc is Dictionary else []


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _probe(spec: Dictionary) -> void:
	var name := str(spec.get("name", ""))
	_fresh("probe_" + name)
	PLDatabase.execute("DELETE FROM club_link;")
	var scope := str(spec.get("scope", "network"))
	var clean := FeederNetworkConstraints.scan(scope)
	assert_true(bool(clean.get("ok", false)), "%s: the clean save reported %s" % [name,
		str(_ids(clean))])
	for sql in spec.get("sql", []):
		PLDatabase.execute(str(sql))
	PLDatabase.invalidate_caches()
	var found := _ids(FeederNetworkConstraints.scan(scope))
	for raw_id in spec.get("expected", []):
		if bool(spec.get("miss", false)):
			assert_false(found.has(raw_id), "%s: the control plant reported %s" % [name, raw_id])
		else:
			assert_true(found.has(raw_id), "%s: missed %s (got %s)" % [name, raw_id, str(found)])


func test_every_plant_is_caught_and_the_control_is_missed() -> void:
	var specs := _plants()
	assert_gt(specs.size(), 5, "the plant corpus did not load")
	var controls := 0
	for spec in specs:
		if bool(spec.get("miss", false)):
			controls += 1
		_probe(spec)
	assert_gt(controls, 0, "the corpus holds no must-miss control")


func test_registry_matches_the_oracle() -> void:
	var counts := FeederNetworkConstraints.registry_counts()
	assert_eq(int(counts.get("total", 0)), 3, "the registry should hold three predicates")
	assert_eq(int(counts.get("deferred", -1)), 0, "no feeder predicate is model-ahead")
	assert_eq(FeederNetworkConstraints.checked_ids().size(), 3, "every predicate needs a check")
	var scope := FeederNetworkConstraints.scan("ghost")
	assert_eq(str(scope.get("reason", "")), "unknown_scope", "an unknown scope was scanned")


func test_the_seeded_network_is_clean_and_logs_nothing() -> void:
	_fresh("clean")
	FeederNetworkConstraints.clear()
	var report := FeederNetworkConstraints.scan("network")
	assert_true(bool(report.get("ok", false)),
		"the seeded save reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(FeederNetworkConstraints.breaches(), [], "a clean scan logged a breach")


func test_seeded_god_action_fuzz_keeps_the_network_green() -> void:
	var season = _fresh("fuzz")
	PLDatabase.execute("DELETE FROM club_link;")
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 8;"):
		clubs.append(str(row.get("id", "")))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2255
	var index: int = season.save.season_index()
	for step in range(60):
		var a := str(clubs[rng.randi_range(0, clubs.size() - 1)])
		var b := str(clubs[rng.randi_range(0, clubs.size() - 1)])
		var roll := rng.randi_range(0, 9)
		if roll < 6:
			ClubLinks.forge(a, b, ClubLinks.KINDS[rng.randi_range(0, 2)],
				{"max_pair_loans": rng.randi_range(0, 6), "annual_fee": rng.randi_range(0, 9) * 1000},
				DATE)
		elif roll < 8:
			var live := ClubLinks.active()
			if not live.is_empty():
				ClubLinks.end(str((live[rng.randi_range(0, live.size() - 1)] as Dictionary)["id"]),
					DATE)
		else:
			ClubLinkSeason.pay_retainers(index, DATE)
		var report := FeederNetworkConstraints.scan("network")
		assert_true(bool(report.get("ok", false)), "step %d breached %s" % [step,
			JSON.stringify(report.get("breaches"))])


func test_the_rollover_runs_the_feeder_oracle() -> void:
	assert_true((ConstraintOracles.REGISTRY.get("rollover", []) as Array).has(
		FeederNetworkConstraints.DOMAIN), "the rollover does not run the feeder-network oracle")
