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
const CADENCE_MAX := 3.60
const OPEN_CADENCE_MAX := 2.50
const EPS := 0.0001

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
	found.append_array(_cadence_facts({}))
	found.append_array(_pressure_facts({}))
	found.append_array(_sample_facts(rec))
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


static func _cadence_facts(probe: Dictionary) -> Array:
	var found: Array = []
	var slow: float = MatchAIPlanning.decide_cadence(0.2, 0.0, false)
	var fast: float = MatchAIPlanning.decide_cadence(0.8, 0.0, false)
	if fast >= slow:
		found.append(breach(ID_CADENCE,
			"tempo 0.8 decides in %.2fs, not faster than tempo 0.2 in %.2fs" % [fast, slow]))
	var pressed: float = MatchAIPlanning.decide_cadence(0.5, 1.2, false)
	var free: float = MatchAIPlanning.decide_cadence(0.5, 0.0, false)
	if pressed >= free:
		found.append(breach(ID_CADENCE,
			"pressure 1.2 decides in %.2fs, not faster than pressure 0.0 in %.2fs"
			% [pressed, free]))
	var deep: float = MatchAIPlanning.decide_cadence(0.5, 0.0, true)
	var open: float = MatchAIPlanning.decide_cadence(0.5, 0.0, false)
	if deep > open + 0.0001:
		found.append(breach(ID_CADENCE,
			"deep attack waits %.2fs, longer than open play at %.2fs" % [deep, open]))
	if open > OPEN_CADENCE_MAX + EPS:
		found.append(breach(ID_CADENCE,
			"neutral open play waits %.2fs, past the %.2fs natural-rhythm bound"
			% [open, OPEN_CADENCE_MAX]))
	for point in [[0.0, 0.0, false], [0.5, 0.6, false], [1.0, 1.5, true], [0.5, 1.5, false]]:
		var value: float = MatchAIPlanning.decide_cadence(float(point[0]), float(point[1]),
			bool(point[2]))
		if value < CADENCE_MIN or value > CADENCE_MAX:
			found.append(breach(ID_CADENCE,
				"decide cadence %.2fs falls outside %.2f..%.2f"
				% [value, CADENCE_MIN, CADENCE_MAX]))
	if probe.has("cadence_max") and float(probe["cadence_max"]) > CADENCE_MAX + EPS:
		found.append(breach(ID_CADENCE,
			"the upper cadence bound %.2fs lets carriers dally past %.2fs"
			% [float(probe["cadence_max"]), CADENCE_MAX]))
	return found


static func _pressure_facts(probe: Dictionary) -> Array:
	var found: Array = []
	var wake: float = float(probe.get("wake_pressure", MatchCadenceSheet.RECEIPT_PRESSURE))
	var relief: float = float(probe.get("relief_pressure", MatchCadenceSheet.PASS_RELIEF_PRESSURE))
	if MatchCadenceSheet.PASS_RELIEF_PRESSURE > MatchCadenceSheet.RECEIPT_PRESSURE + EPS:
		found.append(breach(ID_PRESSURE,
			"pressure wake-up at %.2f leaves pass relief off until %.2f"
			% [MatchCadenceSheet.RECEIPT_PRESSURE, MatchCadenceSheet.PASS_RELIEF_PRESSURE]))
	if relief > wake + EPS:
		found.append(breach(ID_PRESSURE,
			"waking under pressure at %.2f still faces the steep bar until %.2f"
			% [wake, relief]))
	if MatchCadenceSheet.pass_margin_for(MatchCadenceSheet.PRESSURE_RELEASE, false, "pass") \
			> MatchAIPlanning.PASS_DRIBBLE_MARGIN - EPS:
		found.append(breach(ID_PRESSURE,
			"pressure at the release threshold does not lower the midfield pass bar"))
	var wait_cap: float = MatchCadenceSheet.PRESSURE_HOLD_CAP
	if probe.has("pressure_wait") and float(probe["pressure_wait"]) > wait_cap + EPS:
		found.append(breach(ID_PRESSURE,
			"sustained pressure waits %.2fs past the %.2fs cap"
			% [float(probe["pressure_wait"]), wait_cap]))
	if found.is_empty():
		found.append_array(_pressure_probe())
	return found


static func _pressure_probe() -> Array:
	var found: Array = []
	var sheet := MatchCadenceSheet.new(7421)
	sheet.players = [_probe_player(1, 0, Vector2(60.0, 34.0)),
		_probe_player(2, 1, Vector2(90.0, 34.0))]
	sheet.tempo = 0.5
	sheet.clock = 100.0
	sheet.hold_after_receive(sheet.players[0])
	(sheet.players[1] as MatchPlayer).pos = Vector2(62.5, 34.0)
	sheet.clock = 100.2
	if sheet.due(sheet.players[0]):
		found.append(breach(ID_PRESSURE,
			"pressure interrupted a carry before the short control floor"))
	sheet.clock = 100.2 + MatchCadenceSheet.PRESSURE_CONFIRM - 0.01
	if sheet.due(sheet.players[0]):
		found.append(breach(ID_PRESSURE,
			"brief pressure interrupted a carry before it was confirmed"))
	sheet.clock = 100.2 + MatchCadenceSheet.PRESSURE_CONFIRM + 0.01
	if not sheet.due(sheet.players[0]):
		found.append(breach(ID_PRESSURE,
			"confirmed pressure did not interrupt an active carry cooldown"))
	var held := MatchCadenceSheet.new(7422)
	held.players = [_probe_player(1, 0, Vector2(60.0, 34.0)),
		_probe_player(2, 1, Vector2(62.5, 34.0))]
	held.tempo = 0.0
	held.clock = 200.0
	held.hold_after_receive(held.players[0])
	held.clock = 200.0 + MatchCadenceSheet.RECEIPT_HOLD_CAP + 0.01
	if not held.due(held.players[0]):
		found.append(breach(ID_PRESSURE, "a pressured receipt missed the control floor"))
	elif held.wait_left(held.players[0]) > MatchCadenceSheet.PRESSURE_HOLD_CAP + EPS:
		found.append(breach(ID_PRESSURE,
			"sustained pressure left a %.2fs wait past the %.2fs cap"
			% [held.wait_left(held.players[0]), MatchCadenceSheet.PRESSURE_HOLD_CAP]))
	return found


static func _probe_player(id_in: int, team: int, pos: Vector2) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.id = id_in
	p.team = team
	p.pos = pos
	p.target = pos
	return p


static func _sample_facts(rec: Dictionary) -> Array:
	var raw: Variant = rec.get("sample")
	if not (raw is Array) or (raw as Array).is_empty():
		return []
	var values: Array = []
	for entry in raw:
		values.append(float(entry))
	values.sort()
	var env: Variant = _envelope
	if env == null:
		env = _read_envelope()
	var bands: Dictionary = (env as Dictionary).get("bands", {}).get("combined_attempts", {}) \
		if env is Dictionary else {}
	var found: Array = []
	for pair in [["p10", 10.0], ["p50", 50.0], ["p90", 90.0]]:
		var key: String = str(pair[0])
		var band: Dictionary = bands.get(key, {})
		var value: float = _percentile(values, float(pair[1]))
		if value < float(band.get("min", -1.0e9)) - EPS \
				or value > float(band.get("max", 1.0e9)) + EPS:
			found.append(breach(ID_BANDS, "sample %s %.0f falls outside the band" % [key, value]))
	var gate: Dictionary = (env as Dictionary).get("gate", {}) if env is Dictionary else {}
	var tail_min: float = float(gate.get("tail_min", 1600))
	var tail_count := 0
	for value in values:
		if float(value) >= tail_min:
			tail_count += 1
	if tail_count > int(gate.get("tail_max_count", 3)):
		found.append(breach(ID_TAIL,
			"%d matches reached %.0f+ combined attempts" % [tail_count, tail_min]))
	return found


static func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var k: float = float(values.size() - 1) * clampf(p, 0.0, 100.0) / 100.0
	var lo: int = int(floor(k))
	var hi: int = mini(lo + 1, values.size() - 1)
	return float(values[lo]) + (float(values[hi]) - float(values[lo])) * (k - float(lo))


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
	return {"seed": int(overrides.get("seed", 0)),
		"scope": str(overrides.get("scope", "full_time")),
		"teams": teams,
		"combined": int(teams[0]["passes"]) + int(teams[1]["passes"]),
		"previous": overrides.get("previous"),
		"probe": overrides.get("probe", {}),
		"sample": overrides.get("sample")}


static func audit_record(rec: Dictionary) -> Dictionary:
	var probe: Variant = rec.get("probe", {})
	var found: Array = []
	found.append_array(_counter(rec))
	found.append_array(_envelope_facts())
	found.append_array(_cadence_facts(probe if probe is Dictionary else {}))
	found.append_array(_pressure_facts(probe if probe is Dictionary else {}))
	found.append_array(_sample_facts(rec))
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
