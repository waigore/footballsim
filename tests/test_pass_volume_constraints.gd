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


func test_the_pass_bar_is_steep_in_midfield_and_flat_in_the_final_third() -> void:
	assert_gte(MatchAIPlanning.PASS_DRIBBLE_MARGIN, 1.5,
		"the midfield pass bar dropped below the calibrated floor")
	assert_almost_eq(MatchAIPlanning.PASS_FINAL_THIRD_MARGIN, 0.0, 0.0001,
		"the final-third pass bar drifted from the pre-tuning value")


func test_the_pressure_release_threshold_has_no_dead_zone() -> void:
	assert_almost_eq(MatchPressurePlanning.RECEIPT_PRESSURE,
		MatchPressurePlanning.PASS_RELIEF_PRESSURE, 0.0001,
		"pressure wake-up and pass relief use different thresholds")
	assert_almost_eq(MatchPressurePlanning.RECEIPT_PRESSURE,
		MatchPressurePlanning.PRESSURE_RELEASE, 0.0001,
		"the pressure release threshold is not the single shared value")
	var free := _cadence_player(3, 1, Vector2(20.0, 0.0))
	var near := _cadence_player(4, 1, Vector2(4.0, 0.0))
	var closer := _cadence_player(5, 1, Vector2(3.0, 0.0))
	var at_four := MatchCadenceSheet.pressure_on(Vector2.ZERO, 0, [free, near])
	var at_three := MatchCadenceSheet.pressure_on(Vector2.ZERO, 0, [closer])
	assert_lt(at_four, MatchPressurePlanning.PRESSURE_RELEASE,
		"one defender four metres away already triggered pressure release")
	assert_gte(at_three, MatchPressurePlanning.PRESSURE_RELEASE,
		"one defender three metres away did not trigger pressure release")


func test_the_heavy_pressure_exception_is_narrow() -> void:
	var release := MatchPressurePlanning.PRESSURE_RELEASE
	assert_almost_eq(MatchPressurePlanning.receipt_wait(1.2, release - 0.01), 1.2,
		0.0001, "an unpressed receipt changed its wait")
	assert_almost_eq(MatchPressurePlanning.receipt_wait(1.2, release),
		MatchPressurePlanning.RECEIPT_HOLD_CAP, 0.0001,
		"a pressured receipt was not capped at the control floor")
	assert_almost_eq(MatchPressurePlanning.receipt_wait(0.2, release + 0.2), 0.2,
		0.0001, "the pressure cap lengthened a short receipt wait")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(release - 0.01, false, "pass"),
		MatchAIPlanning.PASS_DRIBBLE_MARGIN, 0.0001,
		"unpressed midfield play lost its pass bar")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(release, false, "pass"),
		MatchPressurePlanning.PASS_RELIEF_MARGIN, 0.0001,
		"pressure in midfield did not lower the pass bar to the relief margin")
	assert_lt(MatchPressurePlanning.PASS_RELIEF_MARGIN,
		MatchAIPlanning.PASS_DRIBBLE_MARGIN,
		"pressure relief no longer lowers the midfield pass bar")
	assert_almost_eq(MatchPressurePlanning.pass_margin_for(0.0, true, "pass"),
		MatchAIPlanning.PASS_FINAL_THIRD_MARGIN, 0.0001,
		"the final third lost its flat pass bar")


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
	sheet.players = [carrier, opponent]
	sheet.tempo = 0.1
	sheet.clock = 100.0
	var pressure := sheet.pressure(carrier)
	sheet.hold_after_receive(carrier)
	var capped := sheet.wait_left(carrier)
	opponent.pos = carrier.pos + Vector2(10.0, 0.0)
	sheet.clock = 200.0
	sheet.hold_after_receive(carrier)
	var open_wait := sheet.wait_left(carrier)
	opponent.pos = carrier.pos + Vector2(1.0, 0.0)
	sheet.clock = 200.3
	var early: bool = sheet.due(carrier)
	sheet.clock = 200.4
	var unconfirmed: bool = sheet.due(carrier)
	sheet.clock = 200.3 + MatchPressurePlanning.PRESSURE_CONFIRM + 0.01
	var late: bool = sheet.due(carrier)
	assert_gte(float(pressure), MatchPressurePlanning.RECEIPT_PRESSURE,
		"the fixture did not reach immediate pressure")
	assert_lte(float(capped), MatchPressurePlanning.RECEIPT_HOLD_CAP + 0.001,
		"a pressured claim waited past 0.35 s")
	assert_gt(float(open_wait), MatchPressurePlanning.RECEIPT_HOLD_CAP + 0.3,
		"an unpressed claim did not keep its normal wait")
	assert_false(early,
		"a carrier under pressure decided before 0.35 s since claiming")
	assert_false(unconfirmed,
		"brief pressure interrupted a carry before it was confirmed")
	assert_true(late,
		"a carrier coming under sustained pressure never got its early release")


func test_new_pressure_interrupts_an_active_carry_after_the_control_floor() -> void:
	var sheet := MatchCadenceSheet.new(4101)
	var carrier := _cadence_player(1, 0, Vector2(60.0, 34.0))
	var opponent := _cadence_player(2, 1, Vector2(90.0, 34.0))
	sheet.players = [carrier, opponent]
	sheet.tempo = 0.5
	sheet.clock = 100.0
	sheet.hold_after_receive(carrier)
	assert_gt(sheet.wait_left(carrier), 1.0,
		"an unpressed carrier did not get a normal open-play wait")
	opponent.pos = carrier.pos + Vector2(2.5, 0.0)
	sheet.clock = 100.2
	assert_false(sheet.due(carrier),
		"pressure interrupted a carry before the short control floor")
	sheet.clock = 100.2 + MatchPressurePlanning.PRESSURE_CONFIRM - 0.01
	assert_false(sheet.due(carrier),
		"brief pressure interrupted a carry before it was confirmed")
	sheet.clock = 100.2 + MatchPressurePlanning.PRESSURE_CONFIRM + 0.01
	assert_true(sheet.due(carrier),
		"confirmed pressure never interrupted the active carry cooldown")


func test_sustained_pressure_caps_the_wait_across_a_carry() -> void:
	var sheet := MatchCadenceSheet.new(4102)
	var carrier := _cadence_player(1, 0, Vector2(60.0, 34.0))
	var opponent := _cadence_player(2, 1, Vector2(62.5, 34.0))
	sheet.players = [carrier, opponent]
	sheet.tempo = 0.0
	sheet.clock = 100.0
	sheet.hold_after_receive(carrier)
	sheet.clock += MatchPressurePlanning.RECEIPT_HOLD_CAP + 0.001
	assert_true(sheet.due(carrier),
		"a pressured receipt did not use the control floor")
	var first_wait := sheet.wait_left(carrier)
	assert_lte(first_wait, MatchPressurePlanning.PRESSURE_HOLD_CAP + 0.001,
		"sustained pressure left a %0.2fs wait after the first decision" % first_wait)
	sheet.clock += first_wait + 0.001
	assert_true(sheet.due(carrier),
		"sustained pressure never freed the next decision")
	var second_wait := sheet.wait_left(carrier)
	assert_lte(second_wait, MatchPressurePlanning.PRESSURE_HOLD_CAP + 0.001,
		"sustained pressure stopped capping the wait after one decision")
	assert_gte(MatchAIPlanning.decide_cadence(0.0, 0.0, false),
		MatchPressurePlanning.PRESSURE_HOLD_CAP,
		"the fixture cadence was not long enough to exercise the pressure cap")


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
	var tail_min: int = int(envelope.get("gate", {}).get("tail_min", 1600))
	var rows: Array = []
	for i in range(40):
		var combined := 1150
		if i < 5:
			combined = 980
		rows.append({"combined": combined, "finished": true, "shots": 24, "goals": 3})
	var clean := PassVolumeCalibration.metrics(rows, tail_min)
	assert_true(PassVolumeCalibration.passes(clean, envelope),
		"a centred sample failed the envelope: %s"
		% JSON.stringify(PassVolumeCalibration.checks(clean, envelope)))
	var tailed: Array = rows.duplicate(true)
	for i in range(4):
		tailed[i]["combined"] = 1650
	var burst := PassVolumeCalibration.metrics(tailed, tail_min)
	assert_false(PassVolumeCalibration.passes(burst, envelope),
		"four high-tail matches passed the 3-of-40 cap")
	var flat: Array = []
	for i in range(40):
		flat.append({"combined": 1450 if i < 20 else 850, "finished": true})
	var u_shape := PassVolumeCalibration.metrics(flat, tail_min)
	assert_false(PassVolumeCalibration.passes(u_shape, envelope),
		"a U-shaped sample passed on its centred median")
	var unfinished: Array = rows.duplicate(true)
	unfinished[0]["finished"] = false
	assert_false(PassVolumeCalibration.passes(
		PassVolumeCalibration.metrics(unfinished, tail_min), envelope),
		"an unfinished match passed the sample gate")


func test_dribble_targets_stay_inside_the_pitch() -> void:
	var eng := MatchEngine.new(4310, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	var plan = eng.brain.on_ball
	var p = eng.outfield_of(0)[0]
	for q in eng.players:
		if q.team == 1:
			q.sent_off = true
	p.spd_max = 8.0
	plan.decide_cd[p.id] = eng.clock + 2.0
	var inset: float = MatchMovementParams.DRIBBLE_PITCH_INSET
	p.pos = Vector2(10.0, 10.0)
	plan._dribble(p, Vector2(-100.0, -100.0), 0.0)
	assert_between(p.target.x, inset, eng.L - inset, "a dribble target crossed the goal line")
	assert_between(p.target.y, inset, eng.W - inset, "a dribble target crossed the touchline")
	p.pos = Vector2(eng.L - 10.0, eng.W - 10.0)
	plan._dribble(p, Vector2(eng.L + 100.0, eng.W + 100.0), 0.0)
	assert_between(p.target.x, inset, eng.L - inset,
		"a dribble target crossed the far goal line")
	assert_between(p.target.y, inset, eng.W - inset,
		"a dribble target crossed the far touchline")
