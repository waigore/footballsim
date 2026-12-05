class_name MatchAIShapes
extends RefCounted


const REST_X_BASE := MatchMovementParams.REST_X_BASE
const REST_X_CONST := MatchMovementParams.REST_X_CONST
const REST_X_BALL := MatchMovementParams.REST_X_BALL
const REST_X_PUSH := MatchMovementParams.REST_X_PUSH
const REST_X_POSSESSION := MatchMovementParams.REST_X_POSSESSION
const REST_Y_SPREAD_BASE := MatchMovementParams.REST_Y_SPREAD_BASE
const REST_Y_SPREAD_WIDTH := MatchMovementParams.REST_Y_SPREAD_WIDTH
const BACK_Y_SPREAD := MatchMovementParams.BACK_Y_SPREAD
const BLOCK_LATERAL_COUPLE := MatchMovementParams.BLOCK_LATERAL_COUPLE
const BLOCK_LINE_COUPLE := MatchMovementParams.BLOCK_LINE_COUPLE
const BACK_X_BASE := MatchMovementParams.BACK_X_BASE
const BACK_X_CONST := MatchMovementParams.BACK_X_CONST
const BACK_X_BALL := MatchMovementParams.BACK_X_BALL
const BACK_X_PIVOT := MatchMovementParams.BACK_X_PIVOT


var brain = null
var e = null
var pq = null

var attack: MatchAIAttack = null
var defence: MatchAIDefence = null
var pressing: MatchAIPressing = null
var keeper: MatchAIKeeper = null


func _init(owner: MatchAI) -> void:
	brain = owner
	e = owner.e
	pq = owner.pq
	attack = MatchAIAttack.new(self)
	defence = MatchAIDefence.new(self)
	pressing = MatchAIPressing.new(self)
	keeper = MatchAIKeeper.new(self)


func update() -> void:
	var bt: int = e.possession_team
	var ball = e.ball
	for p in e.players:
		if p.state == "press" or p.state == "cover":
			p.state = "shape"
	var plans := {}
	for t in range(2):
		plans[t] = MatchAIDefence.plan(e, t)
	e.shape_pass = {"teams": {}, "plans": plans, "tick": e.sim_tick}
	for p in e.players:
		if p.sent_off or p.celebrate > 0.0:
			continue
		if p.is_gk:
			keeper.shape(p)
			continue
		if e.ball.owner_id == p.id:
			continue
		if p.run_until > e.clock:
			p.target = p.run_to
			p.speed_scale = 1.0
			p.state = "run"
			continue
		var plan: Dictionary = plans[p.team]
		var rest := _rest_target(p, ball, bt, plan)
		if p.team == bt:
			p.target = attack.shape(p, rest)
			p.speed_scale = 0.86
		else:
			p.target = defence.shape(p, rest, plan)
			p.speed_scale = 0.94
	pressing.apply(plans)
	if e.shape_pass is Dictionary:
		e.shape_pass["in_box"] = {0: bool(plans[0].get("in_box", false)),
			1: bool(plans[1].get("in_box", false))}
		e.shape_pass["held"] = {0: float(plans[0].get("held", 0.0)),
			1: float(plans[1].get("held", 0.0))}


func assign_marks() -> void:
	defence.assign_marks()


func _rest_target(p: Variant, ball: Variant, bt: int, plan: Dictionary = {}) -> Vector2:
	var style: Dictionary = e.style_of(p.team)
	var b: Vector2 = p.base
	var bn: Vector2 = e.to_norm(p.team, ball.pos)
	if p.team == bt:
		var tx: float = b.x * REST_X_BASE + REST_X_CONST + (bn.x - 0.5) * REST_X_BALL
		var ty: float = 0.5 + (b.y - 0.5) * (REST_Y_SPREAD_BASE + style["width"] * REST_Y_SPREAD_WIDTH)
		tx += e.push_of(p) * REST_X_PUSH
		tx += style["possession"] * REST_X_POSSESSION
		return e.to_world(p.team, Vector2(clampf(tx, 0.035, 0.96), clampf(ty, 0.035, 0.965)))
	if AttrRoles.is_defender(p.role) and not plan.is_empty():
		var depth: float = MatchAIDefence.back_depth(style, float(plan.get("ball_depth", 0.0)),
			b.x, float(plan.get("mean_base_x", b.x)))
		var back_y: float = 0.5 + (b.y - 0.5) * BACK_Y_SPREAD
		back_y += (bn.y - 0.5) * BLOCK_LATERAL_COUPLE
		return e.to_world(p.team,
			Vector2(clampf(depth / e.L, 0.035, 0.96), clampf(back_y, 0.035, 0.965)))
	var line: float = style["line"]
	var back_x: float = b.x * BACK_X_BASE + BACK_X_CONST + bn.x * BACK_X_BALL \
		- BACK_X_PIVOT + (line - 0.5) * BLOCK_LINE_COUPLE
	var back_y2: float = 0.5 + (b.y - 0.5) * BACK_Y_SPREAD
	back_y2 += (bn.y - 0.5) * BLOCK_LATERAL_COUPLE
	return e.to_world(p.team,
		Vector2(clampf(back_x, 0.035, 0.96), clampf(back_y2, 0.035, 0.965)))
