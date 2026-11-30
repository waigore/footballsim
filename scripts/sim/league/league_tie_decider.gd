class_name LeagueTieDecider
extends RefCounted


const ET_SEED := 4177
const PEN_SEED := 7717


static func plays_extra_time(rule: Dictionary, leg: int) -> bool:
	if rule.is_empty():
		return false
	var legs := maxi(int(rule.get("legs", 1)), 1)
	if leg < legs:
		return false
	if rule.has("extra_time"):
		return bool(rule.get("extra_time"))
	return true


static func settle(seed: int, rule: Dictionary, leg: int, home: String, away: String,
		aggregate: Vector2i) -> Dictionary:
	var legs := maxi(int(rule.get("legs", 1)), 1)
	var deciding := leg >= legs
	var extra_time := false
	var extra := Vector2i.ZERO
	var pens := Vector2i(-1, -1)
	var winner := ""
	var total := aggregate
	if deciding and aggregate.x == aggregate.y and plays_extra_time(rule, leg):
		extra = extra_goals(seed + ET_SEED, home, away)
		total = Vector2i(aggregate.x + extra.x, aggregate.y + extra.y)
		extra_time = true
	if deciding and total.x == total.y:
		pens = LeagueShootout.settle(seed + PEN_SEED, home, away)
		winner = home if pens.x > pens.y else away
	elif deciding:
		winner = home if total.x > total.y else away
	return {"extra": extra, "extra_time": extra_time, "pens": pens, "winner": winner,
		"aggregate": total}


static func extra_goals(seed: int, home: String, away: String) -> Vector2i:
	var goals := PoissonModel.new(seed, home, away).expected_goals()
	return Vector2i(_poisson_draw(seed + 31, goals.x / 3.0),
		_poisson_draw(seed + 61, goals.y / 3.0))


static func _poisson_draw(seed: int, mean: float) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var u := rng.randf()
	var term := exp(-mean)
	var acc := term
	var k := 0
	while u > acc and k < 8:
		k += 1
		term *= mean / float(k)
		acc += term
	return k
