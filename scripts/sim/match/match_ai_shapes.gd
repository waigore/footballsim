class_name MatchAIShapes
extends RefCounted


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
	var dlines := {}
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
		var rest := _rest_target(p, ball, bt)
		if p.team == bt:
			p.target = attack.shape(p, rest)
			p.speed_scale = 0.86
		else:
			p.target = defence.shape(p, rest, dlines)
			p.speed_scale = 0.94
	pressing.apply()


func assign_marks() -> void:
	defence.assign_marks()


func _rest_target(p: Variant, ball: Variant, bt: int) -> Vector2:
	var style: Dictionary = e.style_of(p.team)
	var b: Vector2 = p.base
	var bn: Vector2 = e.to_norm(p.team, ball.pos)
	if p.team == bt:
		var tx: float = b.x * 0.90 + 0.115 + (bn.x - 0.5) * 0.16
		var ty: float = 0.5 + (b.y - 0.5) * (0.82 + style["width"] * 0.42)
		tx += e.push_of(p) * 0.055
		tx += style["possession"] * 0.03
		return e.to_world(p.team, Vector2(clampf(tx, 0.035, 0.96), clampf(ty, 0.035, 0.965)))
	var line: float = style["line"]
	var back_x: float = b.x * 0.88 + 0.055 + bn.x * 0.30 - 0.12 - (line - 0.5) * 0.10
	var back_y: float = 0.5 + (b.y - 0.5) * 0.78
	back_y -= (bn.y - 0.5) * 0.10
	return e.to_world(p.team, Vector2(clampf(back_x, 0.035, 0.96), clampf(back_y, 0.035, 0.965)))
