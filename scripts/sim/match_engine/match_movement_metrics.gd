class_name MatchMovementMetrics
extends RefCounted


const PROACTIVE := ["behind", "check", "overlap", "box_crash"]
const OPEN_CLEARANCE := 2.5
const SUPPORT_MIN := 8.0
const SUPPORT_MAX := 18.0
const SUPPORT_AHEAD := 4.0
const AHEAD_MIN := 6.0
const AHEAD_MAX := 36.0


var _ticks := 0
var _oop_samples := 0
var _width_sum := 0.0
var _len_sum := 0.0
var _couple_ok := 0
var _couple_total := 0
var _rest_ok := 0
var _rest_total := 0
var _runner_ticks := 0
var _run_commits := 0
var _run_passes := 0
var _support_ok := 0
var _ahead_ok := 0
var _open_total := 0
var _active_runs := {}


func reset() -> void:
	_ticks = 0
	_oop_samples = 0
	_width_sum = 0.0
	_len_sum = 0.0
	_couple_ok = 0
	_couple_total = 0
	_rest_ok = 0
	_rest_total = 0
	_runner_ticks = 0
	_run_commits = 0
	_run_passes = 0
	_support_ok = 0
	_ahead_ok = 0
	_open_total = 0
	_active_runs = {}


func sample(engine: MatchEngine) -> void:
	_ticks += 1
	var bt: int = engine.possession_team
	_sample_oop(engine, 1 - bt)
	_sample_ip(engine, bt)


func _sample_oop(engine: MatchEngine, t: int) -> void:
	var ys: Array = []
	var ds: Array = []
	var cy := 0.0
	var n := 0
	for p in engine.players:
		if p.team != t or p.is_gk or p.sent_off:
			continue
		if str(p.state) == "press" or str(p.state) == "cover":
			continue
		ys.append(p.target.y)
		ds.append(engine.attacking_x(t, p.target))
		cy += p.target.y
		n += 1
	if n < 4:
		return
	ys.sort()
	ds.sort()
	_width_sum += float(ys[ys.size() - 1]) - float(ys[0])
	_len_sum += float(ds[ds.size() - 1]) - float(ds[0])
	_oop_samples += 1
	cy /= float(n)
	if absf(engine.ball.pos.y - 34.0) > 10.0:
		_couple_total += 1
		if signf(cy - 34.0) == signf(engine.ball.pos.y - 34.0):
			_couple_ok += 1


func _sample_ip(engine: MatchEngine, t: int) -> void:
	var ball_depth: float = engine.attacking_x(t, engine.ball.pos)
	var carrier = engine.ball_owner()
	var active := 0
	for p in engine.players:
		if p.team != t or p.is_gk or p.sent_off:
			continue
		var kind := str(p.run_kind)
		if kind in PROACTIVE and engine.clock < p.run_until:
			active += 1
			_touch_run(engine, p)
		elif kind == "receive" and _active_runs.has(int(p.id)):
			_receive_run(engine, p)
	_prune_runs(engine)
	if active > 0:
		_runner_ticks += 1
	if ball_depth > engine.L * 0.66:
		_rest_total += 1
		var behind := 0
		for p in engine.players:
			if p.team == t and not p.is_gk and engine.attacking_x(t, p.target) < ball_depth - 1.0:
				behind += 1
		if behind >= 2:
			_rest_ok += 1
	if carrier == null or carrier.team != t:
		return
	_open_total += 1
	if _has_support(engine, t, carrier):
		_support_ok += 1
	if _has_ahead(engine, t, carrier):
		_ahead_ok += 1


func _touch_run(engine: MatchEngine, p: Variant) -> void:
	var id := int(p.id)
	if _active_runs.has(id):
		return
	_active_runs[id] = engine.clock
	_run_commits += 1


func _receive_run(engine: MatchEngine, p: Variant) -> void:
	var id := int(p.id)
	var started: float = float(_active_runs[id])
	_active_runs.erase(id)
	if engine.clock - started <= 3.0:
		_run_passes += 1


func _prune_runs(engine: MatchEngine) -> void:
	for raw_id in _active_runs.keys():
		var id := int(raw_id)
		var p = engine.by_id.get(id, null)
		if p == null or p.sent_off:
			_active_runs.erase(id)
			continue
		var kind := str(p.run_kind)
		if kind in PROACTIVE and engine.clock < p.run_until:
			continue
		_active_runs.erase(id)


func _has_support(engine: MatchEngine, t: int, carrier: Variant) -> bool:
	for p in engine.players:
		if p.team != t or p.is_gk or p.id == carrier.id:
			continue
		var d: float = carrier.pos.distance_to(p.pos)
		if d < SUPPORT_MIN or d > SUPPORT_MAX:
			continue
		if engine.attacking_x(t, p.pos) - engine.attacking_x(t, carrier.pos) > SUPPORT_AHEAD:
			continue
		if _clear(engine, t, p.pos):
			return true
	return false


func _has_ahead(engine: MatchEngine, t: int, carrier: Variant) -> bool:
	var carrier_ax: float = engine.attacking_x(t, carrier.pos)
	for p in engine.players:
		if p.team != t or p.is_gk or p.id == carrier.id:
			continue
		var ahead: float = engine.attacking_x(t, p.pos) - carrier_ax
		if ahead < AHEAD_MIN or ahead > AHEAD_MAX:
			continue
		if engine.attacking_x(t, p.pos) < engine.L * 0.5:
			continue
		if engine.would_be_offside(p):
			continue
		if _clear(engine, t, p.pos):
			return true
	return false


func _clear(engine: MatchEngine, t: int, pos: Vector2) -> bool:
	return engine.nearest_opponent_dist(pos, t) >= OPEN_CLEARANCE


func summary(hard_ok: bool) -> Dictionary:
	var oop := maxf(1.0, float(_oop_samples))
	var open := maxf(1.0, float(_open_total))
	var minutes: float = float(_ticks) * (1.0 / 60.0) / 60.0
	return {
		"hard_ok": hard_ok,
		"width_oop_avg": _width_sum / oop,
		"block_len_avg": _len_sum / oop,
		"coupling_ok": float(_couple_ok) / maxf(1.0, float(_couple_total)),
		"rest_defence_share": 1.0 if _rest_total == 0 \
			else float(_rest_ok) / float(_rest_total),
		"active_runner_share": float(_runner_ticks) / maxf(1.0, float(_ticks)),
		"runs_per_10min": float(_run_commits) / maxf(0.001, minutes) * 10.0,
		"run_to_pass": float(_run_passes) / maxf(1.0, float(_run_commits)),
		"support_share": float(_support_ok) / open,
		"ahead_share": float(_ahead_ok) / open,
	}
