class_name FriendlyPairing
extends RefCounted


static func nation_style(seed: int, country: String) -> String:
	var h := Friendlies.stable_hash("%s|%d" % [country, seed])
	return Friendlies.FORMAT_AUDI if h % 2 == 0 else Friendlies.FORMAT_EMIRATES


static func nation_of(club: Dictionary) -> String:
	return str(club.get("nation", ""))


static func league_of(club: Dictionary) -> String:
	return str(club.get("competition_id", ""))


static func select_pool(clubs: Array, ties: Dictionary, count: int, opts: Dictionary) -> Array:
	var rng: RandomNumberGenerator = opts.get("rng", RandomNumberGenerator.new())
	var host := str(opts.get("host", ""))
	var avoid_nation := str(opts.get("avoid_nation", ""))
	var games := int(opts.get("games", 2))
	var distinct_nations := bool(opts.get("distinct_nations", true))
	var rank := {}
	for club in clubs:
		rank[str((club as Dictionary).get("id", ""))] = rng.randi()
	var picked: Array = []
	var chosen_nations := {}
	var pool: Array = []
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("id", ""))
		if cid == "" or cid == host:
			continue
		pool.append(club)
	while picked.size() < count and not pool.is_empty():
		pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return _rank(a, b, ties, games, avoid_nation, chosen_nations,
				distinct_nations, rank)
		)
		var chosen: Dictionary = pool.pop_front()
		picked.append(chosen)
		if distinct_nations:
			chosen_nations[nation_of(chosen)] = true
	return picked


static func _rank(a: Dictionary, b: Dictionary, ties: Dictionary, games: int,
		avoid_nation: String, chosen_nations: Dictionary, distinct_nations: bool,
		rank: Dictionary) -> bool:
	var ka := _sort_key(a, ties, games, avoid_nation, chosen_nations, distinct_nations, rank)
	var kb := _sort_key(b, ties, games, avoid_nation, chosen_nations, distinct_nations, rank)
	for i in range(ka.size()):
		if ka[i] != kb[i]:
			return ka[i] < kb[i]
	return str(a.get("id", "")) < str(b.get("id", ""))


static func _sort_key(club: Dictionary, ties: Dictionary, games: int,
		avoid_nation: String, chosen_nations: Dictionary, distinct_nations: bool,
		rank: Dictionary) -> Array:
	var cid := str(club.get("id", ""))
	var nation := nation_of(club)
	var here := int(ties.get(cid, 0))
	var cross := 0 if avoid_nation == "" or nation != avoid_nation else 1
	var fit := 0 if here + games <= Friendlies.MAX_TIES else 1
	var unique := 0
	if distinct_nations and chosen_nations.has(nation):
		unique = 1
	var fresh := 0 if here == 0 else 1
	return [fit, cross, unique, fresh, here, int(rank.get(cid, 0))]


static func fill_oneoffs(clubs: Array, ties_in: Dictionary, seed: int,
		season_index: int, links: Dictionary = {}) -> Dictionary:
	var ties: Dictionary = {}
	for raw in clubs:
		var cid := str((raw as Dictionary).get("id", ""))
		ties[cid] = int(ties_in.get(cid, 0))
	var by_id := {}
	for raw in clubs:
		by_id[str((raw as Dictionary).get("id", ""))] = raw
	var rng := Friendlies.rng_for(seed, season_index, "oneoff")
	var rank := {}
	for cid in by_id.keys():
		rank[str(cid)] = rng.randi()
	var seen := {}
	var pairs: Array = []
	while true:
		var home := _neediest(clubs, ties, rank)
		if home == "":
			break
		var opponent := _pick_opponent(home, clubs, ties, by_id, seen, rank, links)
		if opponent == "":
			break
		var key := _pair_key(home, opponent)
		seen[key] = true
		pairs.append({"home": home, "away": opponent})
		if int(ties.get(home, 0)) < Friendlies.TARGET_TIES:
			ties[home] = int(ties.get(home, 0)) + 1
		else:
			ties[home] = int(ties.get(home, 0)) + 1
		ties[opponent] = int(ties.get(opponent, 0)) + 1
	return {"pairs": pairs, "ties": ties}


static func _pick_opponent(home: String, clubs: Array, ties: Dictionary, by_id: Dictionary,
		seen: Dictionary, rank: Dictionary, links: Dictionary = {}) -> String:
	var a: Dictionary = by_id[home]
	var home_nation := nation_of(a)
	var home_league := league_of(a)
	var best := ""
	var best_key: Array = []
	var any_needs := _has_needs(clubs, ties)
	var others_filled := _all_need_filled(clubs, ties, home)
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("id", ""))
		if cid == home:
			continue
		var here := int(ties.get(cid, 0))
		if here >= Friendlies.MAX_TIES:
			continue
		var needs := Friendlies.TARGET_TIES - here > 0
		if not needs and not any_needs:
			needs = true
		if not needs and not others_filled:
			continue
		var nation := nation_of(club)
		var league := league_of(club)
		var klass := 0
		if nation == home_nation:
			klass = 1 if league != home_league else 2
		var key := [
			0 if needs else 1,
			klass,
			0 if links.has(_pair_key(home, cid)) else 1,
			0 if not seen.has(_pair_key(home, cid)) else 1,
			-(Friendlies.TARGET_TIES - here),
			int(rank.get(cid, 0)),
			cid,
		]
		if best == "" or _key_less(key, best_key):
			best = cid
			best_key = key
	return best


static func _neediest(clubs: Array, ties: Dictionary, rank: Dictionary) -> String:
	var best := ""
	var best_gap := 0
	var best_rank := 0
	for raw in clubs:
		var cid := str((raw as Dictionary).get("id", ""))
		var gap := Friendlies.TARGET_TIES - int(ties.get(cid, 0))
		if gap <= 0:
			continue
		var order := int(rank.get(cid, 0))
		if best == "" or gap > best_gap or (gap == best_gap and order < best_rank):
			best = cid
			best_gap = gap
			best_rank = order
	return best


static func _has_needs(clubs: Array, ties: Dictionary) -> bool:
	for raw in clubs:
		var cid := str((raw as Dictionary).get("id", ""))
		if Friendlies.TARGET_TIES - int(ties.get(cid, 0)) > 0:
			return true
	return false


static func _all_need_filled(clubs: Array, ties: Dictionary, except_id: String) -> bool:
	for raw in clubs:
		var cid := str((raw as Dictionary).get("id", ""))
		if cid == except_id:
			continue
		if Friendlies.TARGET_TIES - int(ties.get(cid, 0)) > 0:
			return false
	return true


static func _key_less(a: Array, b: Array) -> bool:
	for i in range(a.size()):
		if a[i] == b[i]:
			continue
		return str(a[i]) < str(b[i]) if a[i] is String else int(a[i]) < int(b[i])
	return false


static func _pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func pair_round(pool: Array, rng: RandomNumberGenerator, used: Dictionary) -> Array:
	var ids: Array = []
	for raw in pool:
		ids.append(str((raw as Dictionary).get("id", "")))
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = swap
	var best := {"pairs": [], "score": 999999}
	_search_round(ids, pool, used, [], best)
	return best["pairs"]


static func _search_round(remaining: Array, pool: Array, used: Dictionary, pairs: Array,
		best: Dictionary) -> void:
	if remaining.is_empty():
		var score := _round_score(pairs, pool, used)
		if score < int(best["score"]):
			best["score"] = score
			best["pairs"] = pairs.duplicate()
		return
	if _round_lower_bound(pairs, pool, used, remaining) >= int(best["score"]):
		return
	var first := str(remaining[0])
	for i in range(1, remaining.size()):
		var second := str(remaining[i])
		var rest: Array = []
		for j in range(1, remaining.size()):
			if j != i:
				rest.append(remaining[j])
		var next: Array = pairs.duplicate()
		next.append({"home": first, "away": second})
		_search_round(rest, pool, used, next, best)


static func _round_lower_bound(pairs: Array, pool: Array, used: Dictionary,
		remaining: Array) -> int:
	var score := _round_score(pairs, pool, used)
	return score


static func _round_score(pairs: Array, pool: Array, used: Dictionary) -> int:
	var nations := {}
	for raw in pool:
		var club: Dictionary = raw
		nations[str(club.get("id", ""))] = nation_of(club)
	var score := 0
	for pair in pairs:
		var a := str((pair as Dictionary).get("home", ""))
		var b := str((pair as Dictionary).get("away", ""))
		if nations.get(a, "") == nations.get(b, ""):
			score += 3
		if used.has(_pair_key(a, b)):
			score += 1
	return score


static func cup_shape_pairs(pool: Array, style: String) -> Array:
	var out: Array = []
	if pool.size() < 4:
		return out
	if style == Friendlies.FORMAT_EMIRATES:
		out.append([{"home": str((pool[0] as Dictionary)["id"]),
			"away": str((pool[1] as Dictionary)["id"])},
			{"home": str((pool[2] as Dictionary)["id"]),
			"away": str((pool[3] as Dictionary)["id"])}])
		out.append([{"home": str((pool[0] as Dictionary)["id"]),
			"away": str((pool[2] as Dictionary)["id"])},
			{"home": str((pool[1] as Dictionary)["id"]),
			"away": str((pool[3] as Dictionary)["id"])}])
		return out
	out.append([{"home": str((pool[0] as Dictionary)["id"]),
		"away": str((pool[1] as Dictionary)["id"])},
		{"home": str((pool[2] as Dictionary)["id"]),
		"away": str((pool[3] as Dictionary)["id"])}])
	return out
