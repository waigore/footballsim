class_name MatchAIPressing
extends RefCounted


const STAMINA_FATIGUE := 0.45
const FATIGUE_PENALTY := 8.0
const ANTI_SWARM := 2


var e = null
var pq = null
var positions: MatchAIPressPositions = null
var reactions: MatchAIPressReactions = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq
	positions = MatchAIPressPositions.new(self)
	reactions = MatchAIPressReactions.new(self)


static func press_triggered(engine: Variant, t: int) -> bool:
	return MatchPressBudget.triggered(engine, t)


static func press_budget(style: Dictionary, ball_depth: float, triggered: bool) -> int:
	return MatchPressBudget.of(style, ball_depth, triggered)


func apply(plans: Dictionary = {}) -> void:
	var owner = e.ball_owner()
	var path: Dictionary = pq.ball_trajectory()
	for t in range(2):
		if owner != null and owner.team == t:
			continue
		var plan: Dictionary = plans.get(t, {})
		if plan.is_empty():
			plan = MatchAIBlock.plan(e, t)
		var in_box: bool = bool(plan.get("in_box", false))
		var ranked: Array = reactions.rank(t, plan, path, owner)
		if ranked.is_empty() and owner == null and e.ball.loose_t > 2.0:
			var nearest = reactions.nearest_outfield(t)
			if nearest != null:
				ranked.append({"p": nearest, "t": 9.9})
		if ranked.is_empty():
			continue
		if owner != null:
			_owned(t, plan, ranked, owner, in_box)
		else:
			reactions.loose(t, ranked, path, in_box)


func _owned(t: int, plan: Dictionary, ranked: Array, owner: Variant, _in_box: bool) -> void:
	var budget: int = clampi(int(plan.get("budget", 1)), 1, ANTI_SWARM)
	var presser: Variant = reactions.committed(t, ranked, owner)
	if presser == null:
		return
	positions.press(presser, owner)
	_record_presser(t, presser)
	var taken: Array = [presser]
	if budget >= 2:
		var outlet = positions.primary_outlet(owner)
		var cutter = reactions.outlet_cutter(ranked, owner, taken, outlet)
		if cutter != null:
			positions.cut_outlet(cutter, owner, outlet)
			_record_presser(t, cutter)
			taken.append(cutter)
	var cover = reactions.cover_candidate(t, taken, positions.cover_point(t))
	if cover == null:
		return
	var spot: Vector2 = positions.cover(cover, t, plan)
	_record_cover(t, cover, spot)


func _record_presser(t: int, p: Variant) -> void:
	var row: Dictionary = positions.row(t)
	row["pressers"].append(int(p.id))
	e.shape_pass["teams"][t] = row


func _record_cover(t: int, p: Variant, spot: Vector2) -> void:
	var row: Dictionary = positions.row(t)
	row["cover"] = int(p.id)
	row["cover_pos"] = spot
	e.shape_pass["teams"][t] = row
