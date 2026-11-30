class_name LeagueShootout
extends RefCounted


const ROUND := ShootoutLaw.ROUND


static func settle(seed: int, home: String, away: String) -> Vector2i:
	var home_order := order(TeamData.get_team(home).get("starters", []))
	var away_order := order(TeamData.get_team(away).get("starters", []))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 7717
	return play(rng, home_order, away_order)


static func play(rng: RandomNumberGenerator, home_order: Array, away_order: Array) -> Vector2i:
	var score := [0, 0]
	var taken := [0, 0]
	var round_no := 0
	while true:
		var side: int = round_no % 2
		var order_in: Array = home_order if side == 0 else away_order
		var taker: Dictionary = order_in[int(taken[side]) % order_in.size()] \
			if not order_in.is_empty() else {}
		if rng.randf() <= conversion_of(taker):
			score[side] = int(score[side]) + 1
		taken[side] = int(taken[side]) + 1
		round_no += 1
		if ShootoutLaw.decided(score, taken, home_order.size(), away_order.size()):
			break
	return Vector2i(int(score[0]), int(score[1]))


static func order(starters: Array) -> Array:
	var best: Array = []
	for p in starters:
		if str((p as Dictionary).get("role", "")) == "GK":
			continue
		best.append(p)
	best.sort_custom(func(x, y): return pen_score(x) > pen_score(y))
	if best.is_empty():
		for p in starters:
			if str((p as Dictionary).get("role", "")) == "GK":
				best.append(p)
	return best


static func pen_score(p: Dictionary) -> float:
	var attrs: Dictionary = p.get("attr", {})
	return ShootoutLaw.pen_score(float(attrs.get("sho", p.get("sho", 50))),
		float(attrs.get("ovr", p.get("ovr", 50))))


static func conversion_of(p: Dictionary) -> float:
	if p.is_empty():
		return 0.74
	var attrs: Dictionary = p.get("attr", {})
	return ShootoutLaw.conversion(float(attrs.get("sho", p.get("sho", 50))))


static func conversion(club_id: String) -> float:
	var team := TeamData.get_team(club_id)
	var starters: Array = team.get("starters", [])
	if starters.is_empty():
		return 0.74
	var best := 0.0
	for p in starters:
		best = maxf(best, conversion_of(p))
	return best
