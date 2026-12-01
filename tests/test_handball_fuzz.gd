extends GdToolsTest


const SEEDS := 200
const REGISTRY := "res://data/handball_constraints.json"
const DOMAIN := "handball"


func before_all() -> void:
	HandballConstraints.assert_on_breach = false


func after_all() -> void:
	HandballConstraints.assert_on_breach = false


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _record(rng: RandomNumberGenerator) -> Dictionary:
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


func _legal(record: Dictionary) -> bool:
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


func test_seeded_handball_records_match_the_law() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var record := _record(rng)
		var expected := _legal(record)
		var report := HandballConstraints.audit(DOMAIN, record)
		assert_eq(bool(report.get("ok", false)), expected,
			"seed %d judged %s as %s (got %s)" % [seed, JSON.stringify(record),
				str(expected), JSON.stringify(_ids(report))])


func test_generated_boxes_place_every_penalty_on_the_mark() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, SEEDS + 1):
		rng.seed = seed
		var record := _record(rng)
		if not bool(record["in_box"]) or bool(record["keeper"]):
			continue
		var report := HandballConstraints.audit(DOMAIN, record)
		assert_false(_ids(report).has("C-HANDBALL-01"),
			"seed %d placed a penalty off the mark" % seed)


func test_a_broken_variant_trips_its_predicate() -> void:
	var broken := _record(RandomNumberGenerator.new())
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
	var ids := _ids(HandballConstraints.audit(DOMAIN, broken))
	assert_true(ids.has("C-HANDBALL-01"), "an off-mark penalty slipped: %s" % JSON.stringify(ids))
	assert_true(ids.has("C-HANDBALL-02"), "a missing box card slipped: %s" % JSON.stringify(ids))


func test_every_predicate_is_covered_by_a_plant() -> void:
	var covered: Array = []
	for spec in TestPlants.all("res://data/handball_plants.json"):
		if TestPlants.miss(spec):
			continue
		for raw_id in TestPlants.expected(spec):
			if not covered.has(str(raw_id)):
				covered.append(str(raw_id))
	var registry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY))
	var missing: Array = []
	for entry in registry.get("predicates", []):
		var raw_id := str((entry as Dictionary).get("id", ""))
		if not covered.has(raw_id):
			missing.append(raw_id)
	assert_true(missing.is_empty(), "tiered predicates with no plant: %s" % JSON.stringify(missing))
