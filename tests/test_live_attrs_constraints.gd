extends GdToolsTest


func before_all() -> void:
	AttrLiveConstraints.assert_on_breach = false
	AttrLiveConstraints.enabled = true
	AttrLiveConstraints.clear()


func after_all() -> void:
	AttrLiveConstraints.enabled = false
	AttrLiveConstraints.assert_on_breach = false
	AttrLiveConstraints.clear()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _record(subs: Dictionary) -> Dictionary:
	var dist := 12.0
	var shooter := 70.0
	var mean := 63.0
	return {
		"scope": "blend", "subs": subs, "face": LiveAttrs.face_blend(subs),
		"has_subs": true, "shooter": shooter, "mean": mean,
		"mult": LiveAttrs.specialist_multiplier(shooter, mean), "dist": dist,
		"skill": AttrLiveConstraints.gate_skill(subs, dist),
	}


func test_the_registry_reads_four_predicates() -> void:
	var counts := AttrLiveConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 4, "all four predicates carry a tier")
	assert_eq(int(counts["deferred"]), 0, "no live-attrs predicate is deferred")
	assert_eq(AttrLiveConstraints.checked_ids().size(), 4, "the oracle check list drifted")


func test_a_clean_record_passes_every_scope() -> void:
	var rec := _record(AttrLiveConstraints.SAMPLE_SUBS)
	for scope in AttrLiveConstraints.SCOPES:
		rec["scope"] = scope
		var report := AttrLiveConstraints.audit_record(rec)
		assert_true(bool(report.get("ok", false)),
			"a clean %s record reported %s" % [scope, JSON.stringify(_ids(report))])


func test_the_gate_splits_at_sixteen_metres() -> void:
	var subs := AttrLiveConstraints.SAMPLE_SUBS
	assert_almost_eq(AttrLiveConstraints.gate_skill(subs, 15.9),
		LiveAttrs.finishing_skill(subs), 0.0001, "a close chance read the long blend")
	assert_almost_eq(AttrLiveConstraints.gate_skill(subs, 16.0),
		LiveAttrs.long_shot_skill(subs), 0.0001, "a 16 m chance read the finishing blend")


func test_the_oracle_flags_each_bad_shape() -> void:
	assert_false(bool(AttrLiveConstraints.audit("moon", {})["ok"]),
		"an unknown scope was accepted")
	var drifted := _record(AttrLiveConstraints.SAMPLE_SUBS)
	drifted["face"] = (drifted["face"] as Dictionary).duplicate()
	drifted["face"]["sho"] = int(drifted["face"]["sho"]) + 6
	assert_false(bool(AttrLiveConstraints.audit("blend", drifted)["ok"]),
		"a drifted face bar was accepted")
	var escaped := _record(AttrLiveConstraints.SAMPLE_SUBS)
	escaped["face"] = (escaped["face"] as Dictionary).duplicate()
	escaped["face"]["phy"] = 99
	assert_false(bool(AttrLiveConstraints.audit("bounds", escaped)["ok"]),
		"a bar outside its envelope was accepted")
	assert_false(bool(AttrLiveConstraints.audit("specialist", {
		"shooter": 70.0, "mean": 70.0, "mult": 1.20})["ok"]),
		"a specialist multiplier out of band was accepted")
	assert_false(bool(AttrLiveConstraints.audit("gate", {
		"subs": AttrLiveConstraints.SAMPLE_SUBS, "dist": 18.0, "skill": 20.0})["ok"]),
		"a long chance reading the wrong blend was accepted")


func test_every_tiered_plant_is_driven_and_caught() -> void:
	for raw in _json("data/live_attrs_plants.json").get("plants", []):
		var plant: Dictionary = raw
		var overrides: Dictionary = TestPlants.overrides(plant).duplicate(true)
		overrides["scope"] = str(plant.get("scope", "blend"))
		var tripped := _ids(AttrLiveConstraints.audit_record(
			AttrLiveConstraints.from_overrides(overrides)))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(), "the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)), "plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_a_seeded_sheet_fuzz_stays_clean() -> void:
	var rng := RandomNumberGenerator.new()
	var keys := FCRatings.sub_stat_keys()
	for i in range(64):
		rng.seed = 4400 + i
		var subs := {}
		for key in keys:
			subs[str(key)] = rng.randi_range(25, 92)
		var rec := _record(subs)
		for scope in AttrLiveConstraints.SCOPES:
			rec["scope"] = scope
			var report := AttrLiveConstraints.audit_record(rec)
			assert_true(bool(report.get("ok", false)),
				"seed %d failed %s: %s" % [4400 + i, scope, JSON.stringify(_ids(report))])
