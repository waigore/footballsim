class_name MatchAIPasses
extends RefCounted


const CROSS_PULL_BASE := -0.72
const CROSS_PULL_SPAN := 2.0


var owner: MatchAIPlanning = null
var e = null
var pq = null
var pass_chain = [[], []]
var chain_team := -1


func _init(plan: MatchAIPlanning) -> void:
	owner = plan
	e = plan.e
	pq = plan.pq


static func cross_pull(style: Dictionary) -> float:
	return CROSS_PULL_BASE + clampf(float(style.get("crossing", 0.5)), 0.0, 1.0) * CROSS_PULL_SPAN


func reset() -> void:
	pass_chain = [[], []]
	chain_team = -1


func remember(p: Variant) -> void:
	if chain_team != p.team:
		chain_team = p.team
		pass_chain[p.team] = []
	pass_chain[p.team].append(p.id)
	if pass_chain[p.team].size() > 3:
		pass_chain[p.team].pop_front()


func recycle_break(p: Variant, pressure: float, style: Dictionary) -> Variant:
	if pressure < 1.0:
		return null
	var chain: Array = pass_chain[p.team]
	if chain.size() < 2:
		return null
	if not chain.has(int(p.id)):
		return null
	var best = null
	var best_score := 0.0
	for q in e.teammates_of(p):
		if q.id == p.id or q.is_gk:
			continue
		var d: float = p.pos.distance_to(q.pos)
		if d < 6.0 or d > 34.0:
			continue
		var open: float = minf(10.0, e.nearest_opponent_dist(q.pos, p.team))
		if open < open_min_for_break(pressure):
			continue
		var lane: float = pq.lane_risk(p.pos, q.pos, p.team)
		var forward: float = e.attacking_x(p.team, q.pos) - e.attacking_x(p.team, p.pos)
		var score: float = open * 0.30 - lane * 1.6 + clampf(forward, -10.0, 10.0) * 0.04
		score += Attrs.escape_skill(p) * 0.35
		score += (1.0 - float(style.get("directness", 0.5))) * 0.10
		if score > best_score:
			best_score = score
			best = q
	if best == null or best_score < 0.55:
		return null
	return best.pos + best.vel * 0.25


static func open_min_for_break(pressure: float) -> float:
	return clampf(2.5 + pressure * 1.5, 2.5, 5.5)


func best_pass(p: Variant, style: Dictionary) -> Dictionary:
	var best = null
	var best_s := -1e9
	var best_point: Vector2 = Vector2.ZERO
	var best_kind := "pass"
	var best_loft := false
	var goal: Vector2 = e.target_goal_pos(p.team)
	for q in e.teammates_of(p):
		if q.is_gk and p.pos.distance_to(goal) > 34.0:
			continue
		var d: float = p.pos.distance_to(q.pos)
		if d < 2.6 or d > 48.0:
			continue


		if e.would_be_offside(q) and e.rng.randf() < 0.55 + Attrs.dribble_decision(p) * 0.40:
			continue
		var flight: float = d / 14.0
		var lead: Vector2 = q.vel * clampf(flight, 0.15, 1.1)
		var pt: Vector2 = q.pos + lead
		var lane: float = pq.lane_risk(p.pos, pt, p.team)
		var open: float = minf(10.0, e.nearest_opponent_dist(q.pos, p.team))
		var prog: float = (e.attacking_x(p.team, q.pos) - e.attacking_x(p.team, p.pos)) / 38.0
		var dpen: float = maxf(0.0, d - 12.0) * 0.045
		var s: float = -lane * 2.40 + open * 0.26 + prog * (0.55 + style["directness"] * 0.35) - dpen
		if d < 16.0:
			s += 0.20
		s += e.push_of(q) * 0.18
		if prog < -0.25:
			s -= 0.35
		if d > 34.0:
			s -= 0.25
		if absf(q.pos.y - p.pos.y) > 26.0 and open > 7.0 and d < 42.0:
			s += 0.38

		var runner_pt: Variant = run_lead(q, flight)
		if runner_pt != null:
			s += MatchMovementParams.RUN_PASS_BONUS
			if s > best_s:
				best_s = s
				best = q
				best_point = runner_pt
				best_kind = "through"
				best_loft = false
			continue

		if prog > 0.18 and e.push_of(q) > 0.6 and d < 24.0:
			var space_behind: float = pq.space_behind(p.team, q)
			if space_behind > 4.0:
				var thru: Vector2 = q.pos + Vector2(e.attacking_dir(p.team) * clampf(space_behind * 0.5, 4.0, 9.0), q.vel.y * 0.15)
				var tlane: float = pq.lane_risk(p.pos, thru, p.team)
				var ts: float = s + 0.20 - tlane * 1.2
				if ts > best_s:
					best_s = ts
					best = q
					best_point = thru
					best_kind = "through"
					best_loft = false


		var wide: bool = absf(p.pos.y - 34.0) > 18.0
		var in_box: bool = e.attacking_x(p.team, q.pos) > e.L - 18.0 and absf(q.pos.y - 34.0) < 13.0
		if wide and in_box and d > 11.0 and d < 32.0:
			var cross_pt: Vector2 = q.pos + Vector2(e.attacking_dir(p.team) * 2.2, 0.0)
			var cs: float = s + cross_pull(style)
			if cs > best_s:
				best_s = cs
				best = q
				best_point = cross_pt
				best_kind = "cross"
				best_loft = true
		if s > best_s:
			best_s = s
			best = q
			best_point = pt
			best_kind = "pass"
			best_loft = d > 30.0 or lane > 0.75
	return {"mate": best, "score": best_s, "point": best_point, "kind": best_kind, "loft": best_loft}


func run_lead(q: Variant, flight: float) -> Variant:
	if str(q.run_kind) == "" or str(q.run_kind) == "receive":
		return null
	if e.clock >= q.run_until:
		return null
	var lead: Vector2 = (q.run_to - q.pos).normalized() * minf(
		q.pos.distance_to(q.run_to), MatchMovementParams.RUN_PASS_REACH)
	var point: Vector2 = q.pos + lead + q.vel * clampf(flight, 0.1, 0.6)
	if e.attacking_x(q.team, point) > pq.offside_line(q.team) + MatchMovementParams.RUN_OFFSIDE_MARGIN:
		return null
	return point
