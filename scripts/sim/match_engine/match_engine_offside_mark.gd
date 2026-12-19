extends "res://scripts/sim/match_engine/match_engine_separation.gd"


var offside_phase_team := -1
var offside_phases := 0
var offside_whistles := 0
var offside_active := false

var _offside_xs := [[], []]
var _offside_xs_tick := [-1, -1]
var _offside_xs_rev := [-1, -1]

func offside_xs(t: int) -> Array:
	if _offside_xs_tick[t] != sim_tick or _offside_xs_rev[t] != _squad_rev:
		var xs: Array = _offside_xs[t]
		xs.clear()
		for q in players:
			if q.team == t or q.sent_off:
				continue
			xs.append(attacking_x(t, q.pos))
		xs.sort()
		xs.reverse()
		_offside_xs_tick[t] = sim_tick
		_offside_xs_rev[t] = _squad_rev
	return _offside_xs[t]


func _mark_offside_at_kick(p: MatchPlayer, stop_runs: bool = true) -> void:
	if phase != "play":
		return
	var t := p.team
	offside_phase_team = t
	offside_phases += 1
	offside_active = false
	for q in players:
		q.offside_flag = false
	var defenders := offside_xs(t)
	if defenders.size() < 2:
		return
	var ax_ball := attacking_x(t, ball.pos)
	var line := float(defenders[1])
	for q in players:
		if q.team != t or q.id == p.id or q.sent_off or q.is_gk:
			continue
		var ax := attacking_x(t, q.pos)
		q.offside_flag = ax > ax_ball + 0.35 and ax > L * 0.5 and ax > line + 0.45
		if q.offside_flag:
			offside_active = true
			if stop_runs:
				q.run_until = 0.0
	MatchPhaseOffside.audit(self, "mark", {"kicker": p.id})


func _clear_offside() -> void:
	for q in players:
		q.offside_flag = false
	offside_phase_team = -1
	offside_active = false


func offside_snapshot() -> Dictionary:
	var flags: Array = []
	for q in players:
		if bool(q.offside_flag):
			flags.append(int(q.id))
	return {"phase_team": int(offside_phase_team), "flags": flags}


func offside_keep_snapshot() -> Dictionary:
	if not MatchPhaseOffside.enabled or offside_phase_team < 0:
		return {}
	return offside_snapshot()
