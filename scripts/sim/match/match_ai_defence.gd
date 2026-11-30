class_name MatchAIDefence
extends RefCounted


var e = null
var pq = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq


func shape(p: Variant, fallback: Vector2, dlines: Dictionary = {}) -> Vector2:
	var own: Vector2 = e.own_goal_pos(p.team)
	var dist_to_own: float = e.ball.pos.distance_to(own)
	var is_back: bool = AttrRoles.is_defender(p.role)
	var is_holder: bool = p.role in ["RDM", "LDM", "CDM"]
	if dist_to_own < 21.0 and is_back:
		return _goal_side(p, own)
	var target: Vector2 = fallback
	if dist_to_own < 34.0 and (is_back or is_holder):
		target = _box(p, own, dist_to_own, is_back)
	var threat = _threat(p)
	if threat != null and (is_back or is_holder or p.role in ["RM", "LM", "CM"]):
		target = _mark(threat, own, dist_to_own, target)
	if dist_to_own < 26.0 and target.distance_to(own) > dist_to_own + 3.5:
		target = own + (target - own).normalized() * (dist_to_own + 3.5)
	if is_back:
		target = _hold_line(p, target, dlines)
	return target


func assign_marks() -> void:
	for t in range(2):
		var attackers := _attackers_of(t)
		attackers.sort_custom(func(a, b): return e.attacking_x(t, a.pos) > e.attacking_x(t, b.pos))
		var defenders := _defenders_of(t)
		for a in attackers:
			_pair(a, defenders, t)


func _goal_side(p: Variant, own: Vector2) -> Vector2:
	var axis_w: Vector2 = (e.ball.pos - own).normalized()
	if axis_w.length() < 0.1:
		axis_w = Vector2(1, 0)
	var perp_w: Vector2 = Vector2(-axis_w.y, axis_w.x)
	var lat: float = (p.base.y - 0.5) * 2.0
	return own + axis_w * 4.6 + perp_w * (lat * 8.5)


func _box(p: Variant, own: Vector2, dist_to_own: float, is_back: bool) -> Vector2:
	var to_ball: Vector2 = e.ball.pos - own
	if to_ball.length() < 0.1:
		to_ball = Vector2(1, 0)
	var axis: Vector2 = to_ball.normalized()
	var perp: Vector2 = Vector2(-axis.y, axis.x)
	var lateral: float = (p.base.y - 0.5) * 2.0
	var depth: float = dist_to_own - (4.5 if is_back else 7.5)
	depth = clampf(depth, 1.6, 30.0)
	var spread: float = (8.0 if is_back else 11.0) * lateral
	return own + axis * depth + perp * spread


func _threat(p: Variant) -> Variant:
	if p.mark_id >= 0:
		var marked = e.by_id.get(p.mark_id, null)
		if marked != null and not marked.sent_off and marked.team != p.team:
			return marked
	var best := 1e9
	var found = null
	for q in e.players:
		if q.team == p.team or q.sent_off or q.is_gk:
			continue
		var ax: float = e.attacking_x(p.team, q.pos)
		if ax < e.L * 0.45:
			continue
		var dq: float = p.pos.distance_to(q.pos)
		if dq > 16.0:
			continue
		var score: float = dq - ax * 0.12
		if score < best:
			best = score
			found = q
	return found


func _mark(threat: Variant, own: Vector2, dist_to_own: float, target: Vector2) -> Vector2:
	var goal_side: Vector2 = (own - threat.pos).normalized()
	var mark: Vector2 = threat.pos + goal_side * 1.15
	if mark.distance_to(own) < dist_to_own + 2.5:
		return mark
	return target


func _hold_line(p: Variant, target: Vector2, dlines: Dictionary) -> Vector2:
	if not dlines.has(p.team):
		dlines[p.team] = pq.defensive_line(p.team)
	var defensive_line: Vector2 = dlines[p.team]
	var ax: float = e.attacking_x(p.team, target)
	var line_ax: float = e.attacking_x(p.team, defensive_line)
	ax = clampf(ax, line_ax - 11.0, line_ax + 1.5)
	var out := target
	out.x = ax if e.teams[p.team]["dir"] == 1 else e.L - ax
	return out


func _attackers_of(t: int) -> Array:
	var out: Array = []
	for p in e.players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		out.append(p)
	return out


func _defenders_of(t: int) -> Array:
	var out: Array = []
	for p in e.players:
		if p.team == t or p.sent_off or p.is_gk:
			continue
		if not (AttrRoles.is_defender(p.role) or p.role in ["RDM", "LDM", "CDM"]):
			continue
		out.append(p)
		p.mark_id = -1
	return out


func _pair(a: Variant, defenders: Array, t: int) -> void:
	var best = null
	var bd := 1e9
	for d in defenders:
		if d.mark_id >= 0:
			continue
		var dist: float = d.pos.distance_to(a.pos)
		if dist < bd:
			bd = dist
			best = d
	if best != null and bd < MatchMarking.band(e.style_of(1 - t)):
		best.mark_id = a.id
