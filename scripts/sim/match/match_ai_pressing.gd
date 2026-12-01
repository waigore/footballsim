class_name MatchAIPressing
extends RefCounted


var e = null
var pq = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e
	pq = owner.pq


func apply() -> void:
	var bt: int = e.possession_team
	var path: Dictionary = pq.ball_trajectory()
	for t in range(2):
		if t == bt and e.ball.owner_id >= 0:
			continue
		var ranks := _ranks(t, path)
		var presser = ranks["presser"]
		if presser == null:
			continue
		var owner = e.ball_owner()
		_press(presser, t, ranks["best_t"], owner, path)
		var deep: bool = e.attacking_x(t, e.ball.pos) < e.L * 0.36
		_cover(ranks["second"], ranks["second_t"], t, owner, deep)
		if deep:
			_press_third(t, presser, ranks["second"], path)


func _ranks(t: int, path: Dictionary) -> Dictionary:
	var presser = null
	var best_t := 99.0
	var second = null
	var second_t := 99.0
	for p in e.players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		var rt: float = pq.reach_time_on(p, path)
		if rt < best_t:
			second_t = best_t
			second = presser
			best_t = rt
			presser = p
		elif rt < second_t:
			second_t = rt
			second = p
	return {"presser": presser, "best_t": best_t, "second": second, "second_t": second_t}


func _press(presser: Variant, t: int, best_t: float, owner: Variant, path: Dictionary) -> void:
	var style: Dictionary = e.style_of(t)
	var max_press: float = 20.0 + style["press"] * 26.0 + (7.0 if style["press_trigger"] == "high" else 0.0)
	if t == e.home_team:
		max_press += 2.5
	if best_t >= 9.0:
		return
	if e.ball.owner_id >= 0 and e.ball.pos.distance_to(presser.pos) >= max_press:
		return
	var target: Vector2
	if owner != null and owner.team != t:
		target = owner.pos + owner.vel * 0.20
		target += (e.own_goal_pos(t) - owner.pos).normalized() * 0.5
	else:
		target = pq.intercept_on(presser, path)
	target.x = clampf(target.x, 0.5, e.L - 0.5)
	target.y = clampf(target.y, 0.5, e.W - 0.5)
	presser.target = target
	presser.speed_scale = 1.0
	presser.state = "press"


func _cover(second: Variant, second_t: float, t: int, owner: Variant, deep: bool) -> void:
	if second == null or second_t >= 9.0:
		return
	if owner != null and (deep or e.attacking_x(t, e.ball.pos) < e.L * 0.42):
		second.target = owner.pos + owner.vel * 0.16
		second.speed_scale = 1.0
		second.state = "press"
		return
	var cover: Vector2 = e.ball.pos.lerp(e.own_goal_pos(t), 0.18)
	second.target = cover
	second.speed_scale = 0.95


func _press_third(t: int, presser: Variant, second: Variant, path: Dictionary) -> void:
	var third = null
	var third_t := 99.0
	for p in e.players:
		if p.team != t or p.sent_off or p.is_gk or p == presser or p == second:
			continue
		var rt: float = pq.reach_time_on(p, path)
		if rt < third_t:
			third_t = rt
			third = p
	if third != null and third_t < 3.0:
		third.target = e.ball.pos + e.ball.vel * 0.10
		third.speed_scale = 1.0
