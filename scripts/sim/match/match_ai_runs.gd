class_name MatchAIRuns
extends RefCounted


const PROACTIVE := ["behind", "check", "overlap", "box_crash"]
const RUN_SUPPORT_FLOOR := 20.0
const RUN_COMMIT_GAP := 29.0


var e = null
var pq = null
var brain = null
var commit_at := [-1.0e9, -1.0e9]


func _init(owner: MatchAI) -> void:
	brain = owner
	e = owner.e
	pq = owner.pq


func advance() -> void:
	var bt: int = e.possession_team
	var owner = e.ball_owner()
	for p in e.players:
		_cancel_if_stale(p, bt, owner)
	if owner == null or owner.is_gk:
		return
	_commit(bt, owner)


func _cancel_if_stale(p: Variant, bt: int, owner: Variant) -> void:
	if p.run_kind == "" or p.run_kind == "receive":
		return
	if p.team != bt or owner == null or owner.team != bt:
		_clear(p)
		return
	if e.clock >= p.run_until:
		_clear(p)
		return
	if p.pos.distance_to(p.run_to) <= MatchMovementParams.RUN_ARRIVE:
		_clear(p)
		return
	var line: float = pq.offside_line(p.team)
	if line < e.attacking_x(p.team, p.run_to) - 1.0:
		_clear(p)


func _clear(p: Variant) -> void:
	if e.trace_enabled and p.run_kind != "":
		e._trace("run_end", {"player": p.id, "team": p.team, "variant": p.run_kind, "pos": p.pos,
			"run_to": p.run_to})
	p.run_until = 0.0
	p.run_kind = ""


func _commit(bt: int, owner: Variant) -> void:
	if _active(bt) >= MatchMovementParams.RUN_BUDGET:
		return
	if e.clock - float(commit_at[bt]) < RUN_COMMIT_GAP:
		return
	var onb = brain.on_ball
	if onb != null and onb.decision_eta(owner) > MatchMovementParams.RUN_SYNC_WINDOW:
		return
	var style: Dictionary = e.style_of(bt)
	var ball_ax: float = e.attacking_x(bt, e.ball.pos)
	if ball_ax < RUN_SUPPORT_FLOOR:
		return
	var candidates: Array = []
	for p in e.outfield_of(bt):
		if p.id == owner.id:
			continue
		if p.run_kind != "" or p.run_cooldown > e.clock:
			continue
		if _is_rest_defence(p, bt):
			continue
		candidates.append(p)
	candidates.sort_custom(func(a, b): return e.push_of(a) > e.push_of(b))
	var ball_wide: bool = absf(e.ball.pos.y - 34.0) > 16.0
	var used: Array = []
	for p in candidates:
		if _active(bt) >= MatchMovementParams.RUN_BUDGET:
			return
		var kind := _best_kind(p, bt, style, ball_wide)
		if kind == "" or used.has(kind):
			continue
		used.append(kind)
		_launch(p, bt, kind)
		commit_at[bt] = e.clock
		return


func _active(bt: int) -> int:
	var n := 0
	for p in e.players:
		if p.team == bt and p.run_kind in PROACTIVE and e.clock < p.run_until:
			n += 1
	return n


func _is_rest_defence(p: Variant, bt: int) -> bool:
	if AttrRoles.is_defender(p.role):
		if p.role in ["RB", "LB", "RWB", "LWB"] \
				and e.attacking_x(bt, p.pos) < e.attacking_x(bt, e.ball.pos) - 2.0:
			return false
		return true
	return p.role in ["RDM", "LDM", "CDM"]


func _best_kind(p: Variant, bt: int, style: Dictionary, ball_wide: bool) -> String:
	var directness: float = float(style.get("directness", 0.5))
	var ball_ax: float = e.attacking_x(bt, e.ball.pos)
	var my_ax: float = e.attacking_x(bt, p.pos)
	if p.role in ["CAM", "CM"] and _pocket_open(p, bt):
		return "check"
	if p.role in ["RB", "LB", "RWB", "LWB"] and ball_wide \
			and my_ax < ball_ax - 2.0:
		return "overlap"
	if ball_wide and ball_ax > e.L * 0.72 and _is_box_target(p):
		return "box_crash"
	if AttrRoles.is_forward(p.role) and my_ax > ball_ax - 2.0 \
			and my_ax < pq.offside_line(bt) - MatchMovementParams.RUN_BEHIND_SPACE_MIN \
			and _space_behind(p, bt) > MatchMovementParams.RUN_BEHIND_SPACE_MIN \
			and directness > 0.45:
		return "behind"
	return ""


func _is_box_target(p: Variant) -> bool:
	return AttrRoles.is_forward(p.role) or p.role == "CAM"

func _space_behind(p: Variant, bt: int) -> float:
	return pq.space_behind(bt, p)


func _pocket_open(p: Variant, bt: int) -> bool:
	var line: float = pq.offside_line(bt)
	var ax: float = e.attacking_x(bt, p.pos)
	return ax < line - 4.0 and ax > e.L * 0.45


func _launch(p: Variant, bt: int, kind: String) -> void:
	var target := _target_for(p, bt, kind)
	if target == Vector2.ZERO:
		return
	var cap: float = pq.offside_line(bt) - MatchMovementParams.RUN_OFFSIDE_MARGIN
	target.x = e.pitch_x(bt, minf(e.attacking_x(bt, target), cap))
	if not _onside(bt, target):
		return
	p.run_kind = kind
	p.run_to = target
	p.run_until = e.clock + e.rng.randf_range(MatchMovementParams.RUN_LIFE_MIN,
		MatchMovementParams.RUN_LIFE_MAX)
	p.run_cooldown = e.clock + MatchMovementParams.RUN_COOLDOWN
	if e.trace_enabled:
		e._trace("run_start", {"player": p.id, "team": p.team, "variant": kind, "pos": p.pos,
			"run_to": target, "until": p.run_until})


func _target_for(p: Variant, bt: int, kind: String) -> Vector2:
	match kind:
		"behind":
			var line: float = pq.offside_line(bt)
			var depth: float = line - MatchMovementParams.RUN_OFFSIDE_MARGIN
			return Vector2(e.pitch_x(bt, depth), clampf(p.pos.y, 8.0, e.W - 8.0))
		"check":
			var drop: float = e.rng.randf_range(MatchMovementParams.RUN_CHECK_DROP_MIN,
				MatchMovementParams.RUN_CHECK_DROP_MAX)
			return Vector2(e.pitch_x(bt, e.attacking_x(bt, p.pos) - drop), p.pos.y)
		"overlap":
			return Vector2(e.pitch_x(bt, e.attacking_x(bt, e.ball.pos) + 6.0),
				p.pos.y)
		"box_crash":
			var y: float = 34.0 + e.rng.randf_range(-9.0, 9.0)
			return Vector2(e.pitch_x(bt, e.L - 12.0), y)
	return Vector2.ZERO


func _onside(bt: int, target: Vector2) -> bool:
	return e.attacking_x(bt, target) <= pq.offside_line(bt) + MatchMovementParams.RUN_OFFSIDE_MARGIN
