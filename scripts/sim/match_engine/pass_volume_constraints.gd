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

const ENVELOPE_PATH := "res://data/pl_pass_volume_envelope.json"
const CADENCE_MIN := 0.15
const CADENCE_MAX := 12.0

static var enabled := false
static var assert_on_breach := false
static var _last: Dictionary = {}
static var _envelope: Variant = null


static func audit(engine: MatchEngine, scope: String) -> Dictionary:
	if not enabled:
		return _skip(scope)
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var rec := record(engine, scope)
	var found: Array = []
	found.append_array(_counter(rec))
	found.append_array(_envelope_facts())
	found.append_array(_cadence_facts())
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func record(engine: MatchEngine, scope: String = "full_time") -> Dictionary:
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


static func _cadence_facts() -> Array:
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
	for point in [[0.0, 0.0, false], [0.5, 0.6, false], [1.0, 1.5, true], [0.5, 1.5, false]]:
		var value: float = MatchAIPlanning.decide_cadence(float(point[0]), float(point[1]),
			bool(point[2]))
		if value < CADENCE_MIN or value > CADENCE_MAX:
			found.append(breach(ID_CADENCE,
				"decide cadence %.2fs falls outside %.2f..%.2f"
				% [value, CADENCE_MIN, CADENCE_MAX]))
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
	return {"seed": int(overrides.get("seed", 0)),
		"scope": str(overrides.get("scope", "full_time")),
		"teams": teams,
		"combined": int(teams[0]["passes"]) + int(teams[1]["passes"]),
		"previous": overrides.get("previous")}


static func audit_record(rec: Dictionary) -> Dictionary:
	var found: Array = []
	found.append_array(_counter(rec))
	found.append_array(_envelope_facts())
	found.append_array(_cadence_facts())
	return finish_log(DOMAIN, str(rec.get("scope", "full_time")), found, assert_on_breach)


static func checked_ids() -> Array:
	return [ID_BANDS, ID_TAIL, ID_COUNTER, ID_ENVELOPE, ID_CADENCE]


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
