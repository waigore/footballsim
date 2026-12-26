extends GdToolsTest


const ENVELOPE := "data/pl_pass_volume_envelope.json"
const PLANTS := "data/pass_volume_plants.json"
const REGISTRY := "data/pass_volume_constraints.json"


func before_all() -> void:
	PassVolumeConstraints.enabled = true
	PassVolumeConstraints.assert_on_breach = false
	PassVolumeConstraints.clear()
	PassVolumeConstraints.reset()


func after_all() -> void:
	PassVolumeConstraints.enabled = false
	PassVolumeConstraints.assert_on_breach = false
	PassVolumeConstraints.clear()
	PassVolumeConstraints.reset()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json_object(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func test_the_registry_names_every_checked_predicate() -> void:
	var registered: Array = []
	for raw in _json_object(REGISTRY).get("predicates", []):
		registered.append(str((raw as Dictionary).get("id", "")))
	for raw_id in PassVolumeConstraints.checked_ids():
		assert_true(registered.has(str(raw_id)),
			"%s is checked but not in the registry" % str(raw_id))


func test_the_envelope_names_its_source_and_bands() -> void:
	var envelope := PassVolumeCalibration.load_envelope()
	assert_false(envelope.is_empty(), "the pass-volume envelope is missing")
	var source: Dictionary = envelope.get("source", {})
	assert_false(str(source.get("name", "")).strip_edges().is_empty(),
		"the envelope names no pass-count source")
	assert_false(str(source.get("url", "")).strip_edges().is_empty(),
		"the envelope carries no source link")
	var bands: Dictionary = envelope.get("bands", {}).get("combined_attempts", {})
	for key in ["p10", "p50", "p90"]:
		assert_true(bands.has(key), "the envelope has no %s band" % key)
		assert_true(float(bands[key]["min"]) <= float(bands[key]["max"]),
			"the %s band is inverted" % key)
	var reference: Dictionary = envelope.get("reference", {})
	assert_true(reference.has("completed_pooled") and reference.has("attempted_pooled"),
		"the envelope carries no pooled reference percentiles")


func test_the_envelope_is_clean_for_the_oracle() -> void:
	var report := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"passes_0": 420, "passes_ok_0": 330,
			"passes_1": 380, "passes_ok_1": 300}))
	assert_false(_ids(report).has(PassVolumeConstraints.ID_ENVELOPE),
		"a clean envelope tripped the envelope fact")


func test_the_cadence_shortens_with_tempo_and_pressure() -> void:
	var slow: float = MatchAIPlanning.decide_cadence(0.1, 0.0, false)
	var fast: float = MatchAIPlanning.decide_cadence(0.9, 0.0, false)
	assert_true(fast < slow, "tempo did not shorten the cadence")
	var free: float = MatchAIPlanning.decide_cadence(0.5, 0.0, false)
	var pressed: float = MatchAIPlanning.decide_cadence(0.5, 1.4, false)
	assert_true(pressed < free, "pressure did not shorten the cadence")
	var open: float = MatchAIPlanning.decide_cadence(0.5, 0.4, false)
	var deep: float = MatchAIPlanning.decide_cadence(0.5, 0.4, true)
	assert_lte(deep, open, "deep attack waited longer than open play")
	assert_true(slow >= PassVolumeConstraints.CADENCE_MIN
		and slow <= PassVolumeConstraints.CADENCE_MAX, "the cadence left its bounds")
	assert_between(free, 1.0, PassVolumeConstraints.CADENCE_MAX,
		"unpressed open play left the natural 1 to 2.5 s rhythm")
	assert_true(MatchAIPlanning.decide_cadence(0.0, 0.0, false)
		<= PassVolumeConstraints.CADENCE_MAX,
		"the slowest open cadence regressed past the upper bound")
	assert_almost_eq(MatchAIPlanning.CADENCE_CLIP_OPEN_SCALE, 2.08, 0.0001,
		"the goal-clip playback cadence drifted")


func test_the_pass_bar_is_steep_in_midfield_and_flat_in_the_final_third() -> void:
	assert_gte(MatchAIPlanning.PASS_DRIBBLE_MARGIN, 1.5,
		"the midfield pass bar dropped below the calibrated floor")
	assert_almost_eq(MatchAIPlanning.PASS_FINAL_THIRD_MARGIN, 0.0, 0.0001,
		"the final-third pass bar drifted from the pre-tuning value")


func test_the_heavy_pressure_exception_is_narrow() -> void:
	var release: float = MatchPressurePlanning.PRESSURE_RELEASE
	var hard: float = MatchPressurePlanning.HARD_PRESSURE_RELEASE
	var single_cap: float = MatchPressurePlanning.SINGLE_HOLD_CAP
	var hard_cap: float = MatchPressurePlanning.RECEIPT_HOLD_CAP
	assert_almost_eq(MatchPressurePlanning.receipt_wait(1.2, release - 0.01), 1.2, 0.0001,
		"an unpressed receipt changed its wait")
	assert_almost_eq(MatchPressurePlanning.receipt_wait(2.0, release), single_cap, 0.0001,
		"a single-defender receipt was not capped at the single control floor")
	assert_almost_eq(MatchPressurePlanning.receipt_wait(2.0, hard), hard_cap, 0.0001,
		"a hard-pressure receipt was not capped at the hard control floor")
	assert_almost_eq(MatchPressurePlanning.receipt_wait(0.2, release + 0.5), 0.2, 0.0001,
		"the pressure cap lengthened a short receipt wait")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(release - 0.01, false, "pass"),
		MatchAIPlanning.PASS_DRIBBLE_MARGIN, 0.0001,
		"unpressed midfield play lost its pass bar")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(release, false, "pass"),
		MatchAIPlanning.PASS_SINGLE_MARGIN, 0.0001,
		"single-defender pressure relief kept the steep pass bar")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(hard, false, "pass"),
		MatchAIPlanning.PASS_PRESSURE_MARGIN, 0.0001,
		"hard-pressure relief kept the single-tier pass bar")
	assert_lt(MatchAIPlanning.PASS_PRESSURE_MARGIN, MatchAIPlanning.PASS_SINGLE_MARGIN,
		"hard pressure did not lower the single-tier pass bar")
	assert_lt(MatchAIPlanning.PASS_SINGLE_MARGIN, MatchAIPlanning.PASS_DRIBBLE_MARGIN,
		"single pressure did not lower the free-play pass bar")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(0.0, true, "pass"),
		MatchAIPlanning.PASS_FINAL_THIRD_MARGIN, 0.0001,
		"the final third lost its flat pass bar")
	assert_between(release, 0.25, 0.50,
		"the pressure release threshold left the calibrated summed-pressure band")
	assert_between(single_cap, 0.20, 1.50,
		"the single-pressure control floor left its calibrated one-chance window")
	assert_lt(hard_cap, single_cap,
		"hard pressure lost its tighter control floor")
	assert_lt(single_cap, MatchAIPlanning.decide_cadence(0.5, release, false),
		"single-defender pressure no longer wakes the carrier before the free cadence")


func test_one_pressing_defender_releases_the_ball_at_three_to_four_metres() -> void:
	var release: float = MatchPressurePlanning.PRESSURE_RELEASE
	for dist in [3.0, 4.0]:
		var roster: Array = [_cadence_player(2, 1, Vector2(dist, 0.0))]
		var pressure: float = MatchCadenceSheet.pressure_on(Vector2.ZERO, 0, roster)
		assert_gte(pressure, release,
			"a single defender at %.1f m did not trigger pressure release" % dist)
		assert_almost_eq(MatchPressurePlanning.pass_margin_for(pressure, false, "pass"),
			MatchAIPlanning.PASS_SINGLE_MARGIN, 0.0001,
			"a single defender at %.1f m did not lower the midfield pass bar" % dist)
	var far: float = MatchCadenceSheet.pressure_on(Vector2.ZERO, 0,
		[_cadence_player(2, 1, Vector2(5.0, 0.0))])
	assert_lt(far, release, "a single defender 5 m away already triggered pressure release")


func _cadence_player(id_in: int, team: int, pos: Vector2) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.id = id_in
	p.team = team
	p.pos = pos
	p.target = pos
	return p


func test_the_pressured_receipt_timer_fires_at_the_claim_floor() -> void:
	var sheet := MatchCadenceSheet.new(4100)
	var carrier := _cadence_player(1, 0, Vector2(60.0, 34.0))
	var opponent := _cadence_player(2, 1, Vector2(61.0, 34.0))
	var helper := _cadence_player(3, 1, Vector2(61.0, 35.0))
	sheet.players = [carrier, opponent, helper]
	sheet.tempo = 0.1
	sheet.clock = 100.0
	var pressure := sheet.pressure(carrier)
	sheet.hold_after_receive(carrier)
	var capped := sheet.wait_left(carrier)
	opponent.pos = carrier.pos + Vector2(10.0, 0.0)
	helper.pos = carrier.pos + Vector2(10.0, 2.0)
	sheet.clock = 200.0
	sheet.hold_after_receive(carrier)
	var open_wait := sheet.wait_left(carrier)
	opponent.pos = carrier.pos + Vector2(1.0, 0.0)
	helper.pos = carrier.pos + Vector2(1.0, 0.5)
	var cap: float = MatchPressurePlanning.RECEIPT_HOLD_CAP
	sheet.clock = 200.0 + cap - 0.05
	var early: bool = sheet.due(carrier)
	sheet.clock = 200.0 + cap + 0.01
	var late: bool = sheet.due(carrier)
	assert_gte(float(pressure), MatchPressurePlanning.PRESSURE_RELEASE,
		"the fixture did not reach immediate pressure")
	assert_lte(float(capped), cap + 0.001,
		"a pressured claim waited past the control floor")
	assert_gt(float(open_wait), cap + 0.3,
		"an unpressed claim did not keep its normal wait")
	assert_false(early,
		"a carrier under pressure decided before the control floor since claiming")
	assert_true(late,
		"a carrier coming under pressure never got the decision floor")


func test_the_cadence_reads_the_live_style_tempo() -> void:
	var sheet := MatchCadenceSheet.new(4100)
	var carrier := _cadence_player(1, 0, Vector2(52.5, 34.0))
	sheet.players = [carrier]
	sheet.tempo = 0.9
	sheet.hold_after_receive(carrier)
	var fast := sheet.wait_left(carrier)
	sheet.clock += 10.0
	sheet.tempo = 0.1
	sheet.hold_after_receive(carrier)
	var slow := sheet.wait_left(carrier)
	assert_true(float(fast) < float(slow),
		"the receipt hold ignored the live tempo knob")


func test_the_counter_is_monotone_and_uncapped() -> void:
	var clean := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"passes_0": 5000, "passes_ok_0": 4000,
			"passes_1": 4800, "passes_ok_1": 3900}))
	assert_false(_ids(clean).has(PassVolumeConstraints.ID_COUNTER),
		"a high but valid count tripped the counter fact")
	var below := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"passes_0": 9, "passes_ok_0": 12}))
	assert_true(_ids(below).has(PassVolumeConstraints.ID_COUNTER),
		"a completion count above the attempts passed")
	var falling := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"previous": [420, 400],
			"passes_0": 400, "passes_ok_0": 320, "passes_1": 400, "passes_ok_1": 320}))
	assert_true(_ids(falling).has(PassVolumeConstraints.ID_COUNTER),
		"a falling attempt count passed")


func test_the_runtime_audit_tracks_the_real_counters() -> void:
	var sheet := MatchCadenceSheet.new(4200)
	sheet.stats[0]["passes"] = 300
	sheet.stats[0]["passes_ok"] = 240
	sheet.stats[1]["passes"] = 280
	sheet.stats[1]["passes_ok"] = 220
	var half := PassVolumeConstraints.audit(sheet, "half_time")
	assert_true(bool(half.get("ok", false)),
		"a clean half time reported %s" % JSON.stringify(_ids(half)))
	sheet.stats[0]["passes"] = 460
	sheet.stats[0]["passes_ok"] = 370
	sheet.stats[1]["passes"] = 430
	sheet.stats[1]["passes_ok"] = 340
	var full := PassVolumeConstraints.audit(sheet, "full_time")
	assert_true(bool(full.get("ok", false)),
		"a clean full time reported %s" % JSON.stringify(_ids(full)))


func test_every_tiered_plant_is_driven_and_caught() -> void:
	var driven: Array = []
	for raw in _json_object(PLANTS).get("plants", []):
		var plant: Dictionary = raw
		driven.append(str(plant.get("name", "")))
		var record: Dictionary = PassVolumeConstraints.from_overrides(
			plant.get("overrides", {}))
		var tripped: Array = _ids(PassVolumeConstraints.audit_record(record))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(),
				"the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in plant.get("expected", []):
			assert_true(tripped.has(str(raw_id)),
				"plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_percentiles_read_the_sample() -> void:
	assert_almost_eq(PassVolumeCalibration.percentile([100, 200, 300], 50.0), 200.0, 0.001,
		"the median of three read wrong")
	assert_almost_eq(PassVolumeCalibration.percentile([100, 200, 300], 10.0), 120.0, 0.001,
		"p10 interpolation read wrong")
	assert_almost_eq(PassVolumeCalibration.percentile([100, 200, 300], 90.0), 280.0, 0.001,
		"p90 interpolation read wrong")


func test_the_gate_reads_bands_and_the_tail() -> void:
	var envelope := PassVolumeCalibration.load_envelope()
	var rows: Array = []
	for i in range(40):
		var combined := 1200
		if i < 5:
			combined = 920
		elif i >= 34:
			combined = 1580
		rows.append({"combined": combined, "finished": true, "shots": 24, "goals": 3})
	var clean := PassVolumeCalibration.metrics(rows, 1600)
	assert_true(PassVolumeCalibration.passes(clean, envelope),
		"a centred sample failed the envelope: %s"
		% JSON.stringify(PassVolumeCalibration.checks(clean, envelope)))
	var tailed: Array = rows.duplicate(true)
	for i in range(4):
		tailed[i]["combined"] = 1700
	var burst := PassVolumeCalibration.metrics(tailed, 1600)
	assert_false(PassVolumeCalibration.passes(burst, envelope),
		"four high-tail matches passed the 3-of-40 cap")
	var flat: Array = []
	for i in range(40):
		flat.append({"combined": 1500 if i < 20 else 600, "finished": true})
	var u_shape := PassVolumeCalibration.metrics(flat, 1600)
	assert_false(PassVolumeCalibration.passes(u_shape, envelope),
		"a U-shaped sample passed on its centred median")
	var unfinished: Array = rows.duplicate(true)
	unfinished[0]["finished"] = false
	assert_false(PassVolumeCalibration.passes(
		PassVolumeCalibration.metrics(unfinished, 1600), envelope),
		"an unfinished match passed the sample gate")


func test_pressure_release_has_no_dead_zone_and_caps_a_carry() -> void:
	var sample := PassVolumeConstraints.pressure_sample()
	assert_almost_eq(float(sample["margin_at_wakeup"]),
		MatchAIPlanning.PASS_SINGLE_MARGIN, 0.0001,
		"waking up under pressure kept the free-play pass bar")
	assert_almost_eq(float(sample["hard_margin_at_wakeup"]),
		MatchAIPlanning.PASS_PRESSURE_MARGIN, 0.0001,
		"hard pressure kept the single-defender pass bar")
	assert_lt(float(sample["margin_at_wakeup"]), float(sample["free_margin"]),
		"waking up under pressure did not lower the pass bar")
	assert_lte(float(sample["claim_wait"]), MatchCadenceSheet.SINGLE_HOLD_CAP + 0.0001,
		"a pressured claim waited past the single control floor")
	assert_lte(float(sample["sustained_wait"]),
		MatchCadenceSheet.SINGLE_HOLD_CAP + PassVolumeConstraints.PRESSURE_WAIT_TOL,
		"sustained pressure did not cap the wait across a carry")
	assert_lte(float(sample["hard_sustained_wait"]),
		MatchCadenceSheet.RECEIPT_HOLD_CAP + PassVolumeConstraints.PRESSURE_WAIT_TOL,
		"sustained hard pressure did not cap the wait across a carry")
	var dead := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"pressure": {"margin_at_wakeup": 4.0}}))
	assert_true(_ids(dead).has(PassVolumeConstraints.ID_PRESSURE),
		"a pressure dead-zone passed the oracle")
	var one_shot := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"pressure": {"sustained_wait": 2.0}}))
	assert_true(_ids(one_shot).has(PassVolumeConstraints.ID_PRESSURE),
		"a one-shot receipt wake-up passed the oracle")
	var hard_shot := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"pressure": {"hard_sustained_wait": 1.2}}))
	assert_true(_ids(hard_shot).has(PassVolumeConstraints.ID_PRESSURE),
		"a hard-pressure one-shot wake-up passed the oracle")
	var unreachable := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"pressure": {"one_defender_4m": 0.0}}))
	assert_true(_ids(unreachable).has(PassVolumeConstraints.ID_PRESSURE),
		"an unreachable single-defender release passed the oracle")
	var eager := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"pressure": {"one_defender_5m": 0.5}}))
	assert_true(_ids(eager).has(PassVolumeConstraints.ID_PRESSURE),
		"a single defender 5 m away triggering release passed the oracle")


func test_the_cadence_facts_catch_a_loosened_upper_bound() -> void:
	var slow_open := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({
			"cadence": {"points": [5.0, 1.4, 0.4, 0.9, 2.0]}}))
	assert_true(_ids(slow_open).has(PassVolumeConstraints.ID_CADENCE),
		"an open hold past the upper bound passed the oracle")
	var flat := PassVolumeConstraints.audit_record(
		PassVolumeConstraints.from_overrides({"cadence": {"slow": 1.4, "fast": 1.4}}))
	assert_true(_ids(flat).has(PassVolumeConstraints.ID_CADENCE),
		"a flat tempo knob passed the oracle")
