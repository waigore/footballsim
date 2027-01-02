class_name LeagueShootout
extends RefCounted


const ROUND := ShootoutLaw.ROUND


static func chance(sho: float) -> float:
	return ShootoutLaw.chance(sho)


static func ordered(entries: Array) -> Array:
	return ShootoutLaw.ordered(entries)


static func xi_takers(club_id: String) -> Array:
	var team := TeamData.get_team(club_id)
	var starters: Array = team.get("starters", [])
	var keeper: Variant = KeeperNomination.pick(starters)
	if keeper is Dictionary and not KeeperNomination.is_keeper(keeper):
		keeper = null
	var keeper_id := ""
	if keeper is Dictionary:
		keeper_id = str((keeper as Dictionary).get("id", ""))
	var outfield: Array = []
	for raw in starters:
		if not raw is Dictionary:
			continue
		var p: Dictionary = raw
		if keeper_id != "" and str(p.get("id", "")) == keeper_id:
			continue
		if str(p.get("pos", "")) == "GK" or str(p.get("role", "")) == "GK":
			continue
		outfield.append(p)
	var out := ordered(outfield)
	if keeper is Dictionary:
		out.append(keeper)
	return out


static func limit_for(home_takers: int, away_takers: int) -> int:
	return ShootoutLaw.limit_for(home_takers, away_takers)


static func decided(score: Array, taken: Array, limit: int) -> bool:
	return ShootoutLaw.decided(score, taken, limit)


static func winner_of(pens: Vector2i, home: String, away: String) -> String:
	return ShootoutLaw.winner_of(pens, home, away)


static func settle(seed_value: int, home: String, away: String) -> Vector2i:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7717
	var lists := [xi_takers(home), xi_takers(away)]
	if (lists[0] as Array).is_empty() or (lists[1] as Array).is_empty():
		return Vector2i(0, 0)
	var score := [0, 0]
	var taken := [0, 0]
	var limit := limit_for((lists[0] as Array).size(), (lists[1] as Array).size())
	var side := 0
	var guard := 0
	while guard < 400:
		guard += 1
		var order: Array = lists[side]
		var entry: Dictionary = order[int(taken[side]) % order.size()]
		var sho := float((entry.get("attr", {}) as Dictionary).get("sho", entry.get("sho", 50)))
		if rng.randf() <= chance(sho):
			score[side] = int(score[side]) + 1
		taken[side] = int(taken[side]) + 1
		if decided(score, taken, limit):
			break
		side = 1 - side
	return Vector2i(int(score[0]), int(score[1]))