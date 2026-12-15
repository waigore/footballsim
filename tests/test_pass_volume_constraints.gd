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


func test_the_cadence_reads_the_live_style_tempo() -> void:
	var eng := MatchEngine.new(4100, "ENG-MUN1", "ENG-MCI1")
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_true(carrier != null, "the engine fielded no carrier")
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.live_style[0]["tempo"] = 0.9
	eng.brain.on_ball.hold_after_receive(carrier)
	var fast: float = float(eng.brain.on_ball.decide_cd[carrier.id]) - eng.clock
	eng.clock += 10.0
	eng.live_style[0]["tempo"] = 0.1
	eng.brain.on_ball.hold_after_receive(carrier)
	var slow: float = float(eng.brain.on_ball.decide_cd[carrier.id]) - eng.clock
	assert_true(fast < slow, "the receipt hold ignored the live tempo knob")


func test_a_deep_receipt_does_not_hold_the_attack_up() -> void:
	var eng := MatchEngine.new(4101, "ENG-MUN1", "ENG-MCI1")
	var carrier = null
	for p in eng.players:
		if p.team == 0 and not p.is_gk:
			carrier = p
			break
	assert_true(carrier != null, "the engine fielded no carrier")
	carrier.pos = eng.to_world(0, Vector2(0.82, 0.5))
	eng.ball.pos = carrier.pos
	eng.ball.owner_id = carrier.id
	eng.possession_team = 0
	eng.brain.on_ball.hold_after_receive(carrier)
	assert_lte(float(eng.brain.on_ball.decide_cd[carrier.id]), eng.clock + 0.001,
		"a deep receipt kept the carrier waiting before it could shoot or pass")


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
	var eng := MatchEngine.new(4200, "ENG-MUN1", "ENG-MCI1")
	eng.stats[0]["passes"] = 300
	eng.stats[0]["passes_ok"] = 240
	eng.stats[1]["passes"] = 280
	eng.stats[1]["passes_ok"] = 220
	var half := PassVolumeConstraints.audit(eng, "half_time")
	assert_true(bool(half.get("ok", false)),
		"a clean half time reported %s" % JSON.stringify(_ids(half)))
	eng.stats[0]["passes"] = 460
	eng.stats[0]["passes_ok"] = 370
	eng.stats[1]["passes"] = 430
	eng.stats[1]["passes_ok"] = 340
	var full := PassVolumeConstraints.audit(eng, "full_time")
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
		var combined := 800
		if i < 5:
			combined = 760
		elif i >= 34:
			combined = 999
		rows.append({"combined": combined, "finished": true, "shots": 24, "goals": 3})
	var clean := PassVolumeCalibration.metrics(rows, 1000)
	assert_true(PassVolumeCalibration.passes(clean, envelope),
		"a centred sample failed the envelope: %s"
		% JSON.stringify(PassVolumeCalibration.checks(clean, envelope)))
	var tailed: Array = rows.duplicate(true)
	for i in range(4):
		tailed[i]["combined"] = 1100
	var burst := PassVolumeCalibration.metrics(tailed, 1000)
	assert_false(PassVolumeCalibration.passes(burst, envelope),
		"four high-tail matches passed the 3-of-40 cap")
	var flat: Array = []
	for i in range(40):
		flat.append({"combined": 1100 if i < 20 else 500, "finished": true})
	var u_shape := PassVolumeCalibration.metrics(flat, 1000)
	assert_false(PassVolumeCalibration.passes(u_shape, envelope),
		"a U-shaped sample passed on its centred median")
	var unfinished: Array = rows.duplicate(true)
	unfinished[0]["finished"] = false
	assert_false(PassVolumeCalibration.passes(
		PassVolumeCalibration.metrics(unfinished, 1000), envelope),
		"an unfinished match passed the sample gate")
