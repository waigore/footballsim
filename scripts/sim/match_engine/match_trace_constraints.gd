class_name MatchTraceConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["perturbation", "ledger", "kinematics"]
const DOMAIN := "match-trace"

const ID_PERTURBATION := "C-TRACE-01"
const ID_LEDGER := "C-TRACE-02"
const ID_KINEMATICS := "C-TRACE-03"

const LEDGER_STATS := {"pass": "passes", "shot": "shots", "save": "saves"}
const TOLERANCE := 0.02
const MAX_TICKS := 60 * 60 * 125

static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"perturbation":
			found.append_array(_perturbation(record))
		"ledger":
			found.append_array(_ledger(record))
		"kinematics":
			found.append_array(_kinematics(record))
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)


static func _perturbation(record: Dictionary) -> Array:
	var plain: Dictionary = record.get("plain", {})
	var traced: Dictionary = record.get("traced", {})
	var found: Array = []
	var keys: Array = plain.keys()
	for key in traced.keys():
		if not keys.has(key):
			keys.append(key)
	for key in keys:
		if plain.get(key) != traced.get(key):
			found.append(breach(ID_PERTURBATION, "tracing changed %s" % str(key)))
	return found


static func _ledger(record: Dictionary) -> Array:
	var found: Array = []
	var counts: Array = [{"passes": 0, "shots": 0, "saves": 0, "goals": 0},
		{"passes": 0, "shots": 0, "saves": 0, "goals": 0}]
	var prev_tick := -1
	var prev_seq := -1
	var prev_clock := -1.0
	for raw in record.get("entries", []):
		var entry: Dictionary = raw
		var tick := int(entry.get("sim_tick", -1))
		var seq := int(entry.get("seq", -1))
		var clock := float(entry.get("clock", 0.0))
		if tick < prev_tick:
			found.append(breach(ID_LEDGER, "sim_tick went back from %d to %d" % [prev_tick, tick]))
		if seq <= prev_seq:
			found.append(breach(ID_LEDGER, "seq %d did not follow %d" % [seq, prev_seq]))
		if clock + 0.0001 < prev_clock:
			found.append(breach(ID_LEDGER, "clock went back from %.2f to %.2f" % [prev_clock, clock]))
		prev_tick = tick
		prev_seq = seq
		prev_clock = clock
		var team := int(entry.get("team", -1))
		if team < 0 or team > 1:
			continue
		var kind := str(entry.get("kind", ""))
		if LEDGER_STATS.has(kind):
			counts[team][LEDGER_STATS[kind]] += 1
		elif kind == "goal":
			counts[team]["goals"] += 1
	var stats: Array = record.get("stats", [{}, {}])
	var score: Array = record.get("score", [0, 0])
	for t in range(2):
		for key in ["passes", "shots", "saves"]:
			var want := int((stats[t] as Dictionary).get(key, 0))
			if int(counts[t][key]) != want:
				found.append(breach(ID_LEDGER, "team %d traced %d %s, stats hold %d"
					% [t, int(counts[t][key]), key, want]))
		if int(counts[t]["goals"]) != int(score[t]):
			found.append(breach(ID_LEDGER, "team %d traced %d goals, score holds %d"
				% [t, int(counts[t]["goals"]), int(score[t])]))
	return found


static func _kinematics(record: Dictionary) -> Array:
	var found: Array = []
	var every := maxi(1, int(record.get("every", MatchTrace.FRAME_EVERY)))
	var truth: Dictionary = record.get("truth", {})
	var frames: Array = record.get("frames", [])
	if frames.is_empty() and not truth.is_empty():
		return [breach(ID_KINEMATICS, "no frames were recorded")]
	var prev := -1
	for raw in frames:
		var frame: Dictionary = raw
		var tick := int(frame.get("sim_tick", -1))
		if tick % every != 0:
			found.append(breach(ID_KINEMATICS, "frame tick %d is off the %d-tick grid" % [tick, every]))
		if prev >= 0 and tick <= prev:
			found.append(breach(ID_KINEMATICS, "frame tick %d did not follow %d" % [tick, prev]))
		prev = tick
		var sample: Variant = truth.get(str(tick))
		if sample == null:
			found.append(breach(ID_KINEMATICS, "frame tick %d has no engine sample" % tick))
			continue
		found.append_array(_frame_drift(tick, frame, sample))
	return found


static func _frame_drift(tick: int, frame: Dictionary, sample: Dictionary) -> Array:
	var found: Array = []
	if _drifts(frame.get("ball", []), sample.get("ball", [])):
		found.append(breach(ID_KINEMATICS, "ball drifted at tick %d" % tick))
	var players: Dictionary = frame.get("players", {})
	var truth_players: Dictionary = sample.get("players", {})
	for id in truth_players.keys():
		if not players.has(id):
			found.append(breach(ID_KINEMATICS, "player %s missing at tick %d" % [str(id), tick]))
		elif _drifts(players[id], truth_players[id]):
			found.append(breach(ID_KINEMATICS, "player %s drifted at tick %d" % [str(id), tick]))
	return found


static func _drifts(got: Array, want: Array) -> bool:
	if got.size() < want.size():
		return true
	for i in range(want.size()):
		if absf(float(got[i]) - float(want[i])) > TOLERANCE:
			return true
	return false


static func fingerprint(e: Object) -> Dictionary:
	var positions: Array = []
	var player_stats: Array = []
	for p in e.players:
		positions.append([int(p.id), p.pos, p.vel, str(p.state)])
		player_stats.append((p.stats as Dictionary).duplicate(true))
	return {
		"rng": e.rng.state, "score": (e.score as Array).duplicate(),
		"stats": (e.stats as Array).duplicate(true), "player_stats": player_stats,
		"events": int(e.ev_seq), "event_log": (e.events as Array).hash(),
		"sim_tick": int(e.sim_tick), "clock": float(e.clock), "phase": str(e.phase),
		"ball": [e.ball.pos, e.ball.vel, float(e.ball.z)], "positions": positions,
	}


static func ledger_record(entries: Array, e: Object) -> Dictionary:
	return {"entries": entries, "stats": (e.stats as Array).duplicate(true),
		"score": (e.score as Array).duplicate()}


static func sample(e: Object) -> Dictionary:
	var players := {}
	for p in e.players:
		players[str(p.id)] = [p.pos.x, p.pos.y, p.vel.x, p.vel.y]
	return {"ball": [e.ball.pos.x, e.ball.pos.y, e.ball.z], "players": players}


static func build(seed_in: int, home: String, away: String) -> Object:
	var eng := MatchEngine.new(seed_in, home, away)
	eng.verbose = false
	eng.record_trails = false
	return eng


static func run(e: Object, ticks: int = MAX_TICKS) -> void:
	var guard := 0
	while e.phase != "full_time" and guard < ticks:
		if e.phase == "half_time":
			e.begin_second_half()
		e.tick()
		guard += 1


static func pair(seed_in: int, home: String, away: String, ticks: int = MAX_TICKS) -> Dictionary:
	var plain := build(seed_in, home, away)
	var traced := build(seed_in, home, away)
	var entries: Array = []
	traced.trace_enabled = true
	traced.trace_fired.connect(func(entry: Dictionary) -> void: entries.append(entry))
	run(plain, ticks)
	run(traced, ticks)
	return {
		"perturbation": audit("perturbation",
			{"plain": fingerprint(plain), "traced": fingerprint(traced)}),
		"ledger": audit("ledger", ledger_record(entries, traced)),
		"entries": entries.size(), "finished": traced.phase == "full_time",
	}
