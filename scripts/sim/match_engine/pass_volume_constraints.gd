class_name PassVolumeConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["half_time", "full_time"]
const DOMAIN := "pass_volume"

const ID_BANDS := "C-PASS-01"
const ID_TAIL := "C-PASS-02"
const ID_COUNTER := "C-PASS-03"
const ID_ENVELOPE := "C-PASS-04"
const ID_CADENCE := "C-PASS-05"
const ID_PRESSURE := "C-PASS-06"

const ENVELOPE_PATH := "res://data/pl_pass_volume_envelope.json"
const CADENCE_MIN := 0.15
const CADENCE_MAX := 2.5
const PRESSURE_WAIT_TOL := 0.02
const PRESSURE_SAMPLE_STEP := 0.01
const PRESSURE_SAMPLE_FIRES := 4

static var enabled := false
static var assert_on_breach := false
static var _last: Dictionary = {}
static var _envelope: Variant = null


static func audit(engine: Object, scope: String) -> Dictionary:
	if not enabled:
		return _skip(scope)
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var rec := record(engine, scope)
	var found: Array = []
	found.append_array(_counter(rec))
	found.append_array(_envelope_facts())
	found.append_array(_cadence_facts(rec))
	found.append_array(_pressure_facts(rec))
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func record(engine: Object, scope: String = "full_time") -> Dictionary:
	var key := int(engine.get_instance_id())
	var teams: Array = []
	for t in range(2):
		teams.append({
			"passes": int(engine.stats[t]["passes"]),
			"passes_ok": int(engine.stats[t]["passes_ok"]),
		})
	var previous: Variant = _last.get(key)
	if scope == "half_time":
		_last[key] = [int(teams[0]["passes"]), int(teams[1]["passes"])]
	elif scope == "full_time":
		_last.erase(key)
	return {"seed": int(engine.seed_value), "scope": scope, "teams": teams,
		"combined": int(teams[0]["passes"]) + int(teams[1]["passes"]),
		"previous": previous}


static func _counter(rec: Dictionary) -> Array:
	var found: Array = []
	var previous: Variant = rec.get("previous")
	for t in range(2):
		var body: Dictionary = (rec["teams"] as Array)[t]
		var passes: int = int(body["passes"])
		var ok: int = int(body["passes_ok"])
		if passes < 0:
			found.append(breach(ID_COUNTER, "team %d counted %d pass attempts" % [t, passes]))
		if ok > passes:
			found.append(breach(ID_COUNTER,
				"team %d completed %d of %d attempted passes" % [t, ok, passes]))
		if previous is Array:
			var before: int = int((previous as Array)[t])
			if passes < before:
				found.append(breach(ID_COUNTER,
					"team %d pass attempts fell from %d to %d" % [t, before, passes]))
	return found


static func _envelope_facts() -> Array:
	if _envelope == null:
		_envelope = _read_envelope()
	var env: Variant = _envelope
	if not (env is Dictionary) or (env as Dictionary).is_empty():
		return [breach(ID_ENVELOPE, "the pass-volume envelope is missing or unreadable")]
	var found: Array = []
	var source: Dictionary = (env as Dictionary).get("source", {})
	if not str(source.get("name", "")).strip_edges():
		found.append(breach(ID_ENVELOPE, "the envelope names no pass-count source"))
	if not str(source.get("url", "")).strip_edges():
		found.append(breach(ID_ENVELOPE, "the envelope carries no source link"))
	var bands: Dictionary = (env as Dictionary).get("bands", {}).get("combined_attempts", {})
	for key in ["p10", "p50", "p90"]:
		var band: Dictionary = bands.get(key, {})
		if not band.has("min") or not band.has("max"):
			found.append(breach(ID_ENVELOPE, "the envelope has no %s band" % key))
		elif float(band["min"]) > float(band["max"]):
			found.append(breach(ID_ENVELOPE, "the %s band is inverted" % key))
	return found


static func cadence_sample() -> Dictionary:
	var points: Array = []
	for point in [[0.0, 0.0, false], [0.5, 0.6, false], [1.0, 1.5, true],
			[0.5, 1.5, false], [0.5, 0.0, false]]:
		points.append(MatchAIPlanning.decide_cadence(float(point[0]), float(point[1]),
			bool(point[2])))
	return {
		"slow": MatchAIPlanning.decide_cadence(0.2, 0.0, false),
		"fast": MatchAIPlanning.decide_cadence(0.8, 0.0, false),
		"free": MatchAIPlanning.decide_cadence(0.5, 0.0, false),
		"pressed": MatchAIPlanning.decide_cadence(0.5, 1.2, false),
		"deep": MatchAIPlanning.decide_cadence(0.5, 0.0, true),
		"open": MatchAIPlanning.decide_cadence(0.5, 0.0, false),
		"points": points,
	}


static func _cadence_facts(rec: Dictionary = {}) -> Array:
	var found: Array = []
	var sample: Dictionary = rec.get("cadence", cadence_sample())
	var slow: float = float(sample.get("slow", 0.0))
	var fast: float = float(sample.get("fast", 0.0))
	if fast >= slow:
		found.append(breach(ID_CADENCE,
			"tempo 0.8 decides in %.2fs, not faster than tempo 0.2 in %.2fs" % [fast, slow]))
	var free: float = float(sample.get("free", 0.0))
	var pressed: float = float(sample.get("pressed", 0.0))
	if pressed >= free:
		found.append(breach(ID_CADENCE,
			"pressure 1.2 decides in %.2fs, not faster than pressure 0.0 in %.2fs"
			% [pressed, free]))
	var deep: float = float(sample.get("deep", 0.0))
	var open: float = float(sample.get("open", 0.0))
	if deep > open + 0.0001:
		found.append(breach(ID_CADENCE,
			"deep attack waits %.2fs, longer than open play at %.2fs" % [deep, open]))
	var points: Array = sample.get("points", [])
	for raw in points:
		var value: float = float(raw)
		if value < CADENCE_MIN or value > CADENCE_MAX:
			found.append(breach(ID_CADENCE,
				"decide cadence %.2fs falls outside %.2f..%.2f"
				% [value, CADENCE_MIN, CADENCE_MAX]))
	return found


static func single_defender_pressure(dist: float) -> float:
	var defender := MatchPlayer.new()
	defender.team = 1
	defender.pos = Vector2(dist, 0.0)
	return MatchCadenceSheet.pressure_on(Vector2.ZERO, 0, [defender])


static func _pressure_fires(pressure: float, cadence: float, rng_seed: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var decide_cd := {}
	var receipt_at := {}
	MatchCadenceSheet.hold_into(decide_cd, receipt_at, 0.0, 1, cadence, 0.0)
	var fires: Array = []
	var clock := 0.0
	for i in range(600):
		clock += PRESSURE_SAMPLE_STEP
		if MatchCadenceSheet.due_check(decide_cd, receipt_at, clock, 1, 0.0,
				pressure, cadence, rng):
			fires.append(clock)
			if fires.size() >= PRESSURE_SAMPLE_FIRES:
				break
	if fires.size() < PRESSURE_SAMPLE_FIRES:
		return 999.0
	var sustained := 0.0
	for i in range(1, fires.size()):
		sustained = maxf(sustained, float(fires[i]) - float(fires[i - 1]))
	return sustained


static func pressure_sample() -> Dictionary:
	var cadence: float = MatchAIPlanning.decide_cadence(0.5, 0.0, false)
	var release: float = MatchCadenceSheet.PRESSURE_RELEASE
	var hard: float = MatchCadenceSheet.HARD_PRESSURE_RELEASE
	return {
		"release": release,
		"hard_release": hard,
		"relief_margin": MatchAIPlanning.PASS_SINGLE_MARGIN,
		"hard_margin": MatchAIPlanning.PASS_PRESSURE_MARGIN,
		"free_margin": MatchAIPlanning.PASS_DRIBBLE_MARGIN,
		"margin_at_wakeup": MatchCadenceSheet.pass_margin_for(release, false, "pass"),
		"hard_margin_at_wakeup": MatchCadenceSheet.pass_margin_for(hard, false, "pass"),
		"claim_wait": MatchCadenceSheet.receipt_wait(cadence, release),
		"cap": MatchCadenceSheet.SINGLE_HOLD_CAP,
		"hard_cap": MatchCadenceSheet.RECEIPT_HOLD_CAP,
		"sustained_wait": _pressure_fires(release + 0.5, cadence, 1),
		"hard_sustained_wait": _pressure_fires(hard + 0.5, cadence, 2),
		"one_defender_3m": single_defender_pressure(3.0),
		"one_defender_4m": single_defender_pressure(4.0),
		"one_defender_5m": single_defender_pressure(5.0),
	}


static func _pressure_facts(rec: Dictionary = {}) -> Array:
	var found: Array = []
	var sample: Dictionary = rec.get("pressure", pressure_sample())
	var margin: float = float(sample.get("margin_at_wakeup", 0.0))
	var relief: float = float(sample.get("relief_margin", margin))
	var free: float = float(sample.get("free_margin", margin))
	if margin > relief + 0.0001:
		found.append(breach(ID_PRESSURE,
			"waking up under pressure kept a %.2f pass bar, above the %.2f relief"
			% [margin, relief]))
	if margin >= free - 0.0001:
		found.append(breach(ID_PRESSURE,
			"waking up under pressure did not lower the %.2f pass bar" % margin))
	var hard_margin: float = float(sample.get("hard_margin_at_wakeup", margin))
	if hard_margin > relief + 0.0001:
		found.append(breach(ID_PRESSURE,
			"hard pressure kept a %.2f pass bar, above the %.2f relief"
			% [hard_margin, relief]))
	var cap: float = float(sample.get("cap", 0.0))
	var claim: float = float(sample.get("claim_wait", 0.0))
	if claim > cap + 0.0001:
		found.append(breach(ID_PRESSURE,
			"a pressured claim waited %.2fs, past the %.2fs control floor" % [claim, cap]))
	var sustained: float = float(sample.get("sustained_wait", 999.0))
	if sustained > cap + PRESSURE_WAIT_TOL:
		found.append(breach(ID_PRESSURE,
			"sustained pressure waited %.2fs across a carry, not capped at %.2fs"
			% [sustained, cap]))
	var hard_cap: float = float(sample.get("hard_cap", cap))
	var hard_sustained: float = float(sample.get("hard_sustained_wait", 999.0))
	if hard_sustained > hard_cap + PRESSURE_WAIT_TOL:
		found.append(breach(ID_PRESSURE,
			"sustained hard pressure waited %.2fs across a carry, not capped at %.2fs"
			% [hard_sustained, hard_cap]))
	var release: float = float(sample.get("release", 0.0))
	var near3: float = float(sample.get("one_defender_3m", 0.0))
	var near4: float = float(sample.get("one_defender_4m", 0.0))
	if near3 < release or near4 < release:
		found.append(breach(ID_PRESSURE,
			"a single defender at 3 to 4 m adds %.2f / %.2f, below the %.2f release"
			% [near3, near4, release]))
	var far5: float = float(sample.get("one_defender_5m", release))
	if far5 >= release:
		found.append(breach(ID_PRESSURE,
			"a single defender 5 m away already adds %.2f, reaching the %.2f release"
			% [far5, release]))
	return found


static func _read_envelope() -> Variant:
	var f := FileAccess.open(ENVELOPE_PATH, FileAccess.READ)
	if f == null:
		return {}
	return JSON.parse_string(f.get_as_text())


static func from_overrides(overrides: Dictionary) -> Dictionary:
	var teams: Array = []
	for t in range(2):
		teams.append({
			"passes": int(overrides.get("passes_%d" % t, overrides.get("passes", 0))),
			"passes_ok": int(overrides.get("passes_ok_%d" % t, overrides.get("passes_ok", 0))),
		})
	var record := {"seed": int(overrides.get("seed", 0)),
		"scope": str(overrides.get("scope", "full_time")),
		"teams": teams,
		"combined": int(teams[0]["passes"]) + int(teams[1]["passes"]),
		"previous": overrides.get("previous")}
	var cadence: Variant = overrides.get("cadence")
	if cadence is Dictionary:
		var merged_cadence: Dictionary = cadence_sample()
		for key in (cadence as Dictionary).keys():
			merged_cadence[key] = (cadence as Dictionary)[key]
		record["cadence"] = merged_cadence
	var pressure: Variant = overrides.get("pressure")
	if pressure is Dictionary:
		var merged_pressure: Dictionary = pressure_sample()
		for key in (pressure as Dictionary).keys():
			merged_pressure[key] = (pressure as Dictionary)[key]
		record["pressure"] = merged_pressure
	return record


static func audit_record(rec: Dictionary) -> Dictionary:
	var found: Array = []
	found.append_array(_counter(rec))
	found.append_array(_envelope_facts())
	found.append_array(_cadence_facts(rec))
	found.append_array(_pressure_facts(rec))
	return finish_log(DOMAIN, str(rec.get("scope", "full_time")), found, assert_on_breach)


static func checked_ids() -> Array:
	return [ID_BANDS, ID_TAIL, ID_COUNTER, ID_ENVELOPE, ID_CADENCE, ID_PRESSURE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("pass_volume")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)
	_last.clear()


static func reset() -> void:
	_last.clear()
	_envelope = null


static func _skip(scope: String) -> Dictionary:
	return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
		"checked": 0, "deferred": 0, "total": 0}
