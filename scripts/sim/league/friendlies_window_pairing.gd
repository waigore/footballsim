class_name FriendliesWindowPairing
extends RefCounted


static func fill_oneoffs(ctx: Dictionary) -> Array:
	var state := begin_fill(ctx)
	while not step_fill(ctx, state, -1):
		pass
	return state["pairs"]


static func begin_fill(ctx: Dictionary) -> Dictionary:
	var demand_ids: Array = []
	var demand_clubs: Array = ctx.get("demand_clubs", [])
	if demand_clubs.is_empty():
		for raw in ctx["clubs"]:
			var club: Dictionary = raw
			if bool(club.get("demand", true)):
				demand_clubs.append(club)
	for raw in demand_clubs:
		var cid := str((raw as Dictionary).get("id", ""))
		if cid != "":
			demand_ids.append(cid)
	var data := FriendliesWindowPicker.prepare(ctx, ctx["clubs"],
		Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "oneoff"))
	return {"data": data, "demand_ids": demand_ids, "links": ClubLinks.partner_set(),
		"date_rng": Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]),
			"oneoff_dates"),
		"seen": {}, "exhausted": {}, "pairs": [], "attempt": 0, "mix": {},
		"done": demand_ids.is_empty() or (data["ids"] as Array).is_empty()}


static func step_fill(ctx: Dictionary, state: Dictionary, budget_usec: int = -1) -> bool:
	if bool(state.get("done", false)):
		return true
	var data: Dictionary = state["data"]
	var demand_ids: Array = state["demand_ids"]
	var ties: Dictionary = ctx["ties"]
	var seen: Dictionary = state["seen"]
	var exhausted: Dictionary = state["exhausted"]
	var pairs: Array = state["pairs"]
	var masks_by: Dictionary = data["masks_by"]
	var min_day := int(data["min_day"])
	var mix: Dictionary = state["mix"]
	var started := Time.get_ticks_usec()
	while not bool(state.get("done", false)):
		var home := FriendliesWindowPicker.neediest(demand_ids, ties, data["rank"], exhausted)
		if home == "":
			state["pairs"] = _orient(ctx, pairs)
			state["done"] = true
			return true
		var attempt := int(state["attempt"])
		var chosen := FriendliesWindowPicker.pick_opponent(ctx, home, data, ties, seen,
			state["links"], state["date_rng"], attempt, mix)
		state["attempt"] = attempt + 1
		if chosen.is_empty():
			exhausted[home] = true
			if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
				return false
			continue
		var away := str(chosen["away"])
		var date := str(chosen["date"])
		seen[FriendliesWindowPicker.pair_key(home, away)] = true
		seen[FriendliesWindowPicker.pair_key(away, home)] = true
		var occupied: Dictionary = ctx["occupied"]
		var cell: Dictionary = occupied.get(date, {})
		occupied[date] = cell
		cell[home] = true
		cell[away] = true
		FriendliesWindowPicker.clear_mask(masks_by.get(home, []), date, min_day)
		FriendliesWindowPicker.clear_mask(masks_by.get(away, []), date, min_day)
		var day_counts: Dictionary = ctx["day_counts"]
		day_counts[date] = int(day_counts.get(date, 0)) + 1
		ties[home] = int(ties.get(home, 0)) + 1
		ties[away] = int(ties.get(away, 0)) + 1
		var club_by: Dictionary = ctx["club_by"]
		var home_club: Dictionary = club_by.get(home, {})
		var away_club: Dictionary = club_by.get(away, {})
		var cross := str(home_club.get("nation", "")) != str(away_club.get("nation", ""))
		for raw_club in [home_club, away_club]:
			var club: Dictionary = raw_club
			if not bool(club.get("demand", true)):
				continue
			var cid := str(club.get("id", ""))
			if cid == "":
				continue
			var entry: Dictionary = mix.get(cid, {"n": 0, "f": 0})
			entry["n"] = int(entry.get("n", 0)) + 1
			if cross:
				entry["f"] = int(entry.get("f", 0)) + 1
			mix[cid] = entry
		pairs.append({"a": home, "b": away, "driver": home, "date": date})
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			return false
	return true


static func _orient(ctx: Dictionary, pairs: Array) -> Array:
	var out := _greedy_orient(ctx, pairs)
	if not _skewed(ctx, out):
		return out
	return _euler_orient(ctx, pairs)


static func _greedy_orient(ctx: Dictionary, pairs: Array) -> Array:
	var club_by: Dictionary = ctx["club_by"]
	var homes := {}
	var aways := {}
	var out: Array = []
	for raw in pairs:
		var pair: Dictionary = raw
		var a := str(pair["a"])
		var b := str(pair["b"])
		var driver := str(pair["driver"])
		var club_a: Dictionary = club_by.get(a, {})
		var club_b: Dictionary = club_by.get(b, {})
		var demand_a := bool(club_a.get("demand", true))
		var demand_b := bool(club_b.get("demand", true))
		var h_a := int(homes.get(a, 0))
		var w_a := int(aways.get(a, 0))
		var h_b := int(homes.get(b, 0))
		var w_b := int(aways.get(b, 0))
		var home := a
		var away := b
		if demand_a and demand_b:
			var score_ab := absi(h_a + 1 - w_a) + absi(h_b - (w_b + 1))
			var score_ba := absi(h_a - (w_a + 1)) + absi(h_b + 1 - w_b)
			var a_home: bool = score_ab <= score_ba if driver == a else score_ab < score_ba
			if not a_home:
				home = b
				away = a
		elif demand_a:
			var a_home := h_a <= w_a
			if not a_home:
				home = b
				away = a
		elif demand_b:
			var b_home := h_b <= w_b
			if b_home:
				home = b
				away = a
		else:
			if driver == b:
				home = b
				away = a
		homes[home] = int(homes.get(home, 0)) + 1
		aways[away] = int(aways.get(away, 0)) + 1
		out.append(_oriented(ctx, pair, home, away))
	return out


static func _skewed(ctx: Dictionary, oriented: Array) -> bool:
	var club_by: Dictionary = ctx["club_by"]
	var homes := {}
	var aways := {}
	for raw in oriented:
		var pair: Dictionary = raw
		var home := str(pair["home"])
		var away := str(pair["away"])
		if bool((club_by.get(home, {}) as Dictionary).get("demand", true)):
			homes[home] = int(homes.get(home, 0)) + 1
		if bool((club_by.get(away, {}) as Dictionary).get("demand", true)):
			aways[away] = int(aways.get(away, 0)) + 1
	for raw in [homes, aways]:
		for club in (raw as Dictionary).keys():
			if absi(int(homes.get(str(club), 0)) - int(aways.get(str(club), 0))) > 1:
				return true
	return false


static func _euler_orient(ctx: Dictionary, pairs: Array) -> Array:
	var club_by: Dictionary = ctx["club_by"]
	var ends: Array = []
	var adj := {}
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var a := str(pair["a"])
		var b := str(pair["b"])
		var da := bool((club_by.get(a, {}) as Dictionary).get("demand", true))
		var db := bool((club_by.get(b, {}) as Dictionary).get("demand", true))
		var u: String = a if da else "__S__"
		var v: String = b if db else "__S__"
		ends.append([u, v])
		if not adj.has(u):
			adj[u] = []
		if not adj.has(v):
			adj[v] = []
		if u != v:
			(adj[u] as Array).append(i)
			(adj[v] as Array).append(i)
	var vertices: Array = adj.keys()
	vertices.sort()
	var odd: Array = []
	for raw in vertices:
		if ((adj[raw] as Array).size() % 2) == 1:
			odd.append(str(raw))
	var extra := pairs.size()
	for i in range(0, odd.size() - 1, 2):
		var u := str(odd[i])
		var v := str(odd[i + 1])
		ends.append([u, v])
		(adj[u] as Array).append(extra)
		(adj[v] as Array).append(extra)
		extra += 1
	for raw in adj.keys():
		(adj[raw] as Array).sort()
	var used := {}
	var from := {}
	for raw in vertices:
		var start := str(raw)
		if _has_unused(adj[start], used):
			_walk(start, adj, ends, used, from)
	var out: Array = []
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var a := str(pair["a"])
		var b := str(pair["b"])
		var da := bool((club_by.get(a, {}) as Dictionary).get("demand", true))
		var db := bool((club_by.get(b, {}) as Dictionary).get("demand", true))
		var home := a
		var away := b
		var origin := str(from.get(i, str(ends[i][0])))
		if da and db:
			if origin == b:
				home = b
				away = a
		elif da:
			if origin != a:
				home = b
				away = a
		elif db:
			if origin == b:
				home = b
				away = a
		out.append(_oriented(ctx, pair, home, away))
	return out


static func _has_unused(list: Array, used: Dictionary) -> bool:
	for raw in list:
		if not used.has(int(raw)):
			return true
	return false


static func _walk(v: String, adj: Dictionary, ends: Array, used: Dictionary,
		from: Dictionary) -> void:
	for raw in adj.get(v, []):
		var edge := int(raw)
		if used.has(edge):
			continue
		used[edge] = true
		from[edge] = v
		var u := str(ends[edge][0])
		var w := str(ends[edge][1])
		var other: String = w if u == v else u
		_walk(other, adj, ends, used, from)


static func _oriented(ctx: Dictionary, pair: Dictionary, home: String, away: String) -> Dictionary:
	var club_by: Dictionary = ctx["club_by"]
	var top_h := FriendliesPool.tier_band(club_by.get(home, {})) == 0
	var top_a := FriendliesPool.tier_band(club_by.get(away, {})) == 0
	var cross := str((club_by.get(home, {}) as Dictionary).get("nation", "")) \
		!= str((club_by.get(away, {}) as Dictionary).get("nation", ""))
	return {"home": home, "away": away, "date": str(pair["date"]),
		"neutral": top_h and top_a and cross}


static func write_oneoffs(ctx: Dictionary, pairs: Array, one_off_cid: String) -> void:
	if pairs.is_empty():
		return
	var state := begin_write(ctx, pairs, one_off_cid)
	while not step_write(ctx, state, -1):
		pass


static func begin_write(ctx: Dictionary, pairs: Array, one_off_cid: String) -> Dictionary:
	var venues: Array = (ctx["venues"] as Array).duplicate()
	return {"pairs": pairs, "one_off_cid": one_off_cid, "index": 0, "done": pairs.is_empty(),
		"rng": Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "oneoff_venues"),
		"venues": venues, "start_day": FixtureCalendar.days_from(str(ctx["start"])),
		"cycle": str(ctx.get("cycle", "")), "season_index": int(ctx["season_index"])}


static func step_write(_ctx: Dictionary, state: Dictionary, batch: int = 240) -> bool:
	if bool(state.get("done", false)):
		return true
	var pairs: Array = state["pairs"]
	var start := int(state["index"])
	if start >= pairs.size():
		state["done"] = true
		return true
	var stop: int = pairs.size() if batch < 0 else mini(start + batch, pairs.size())
	var rng: RandomNumberGenerator = state["rng"]
	var venues: Array = state["venues"]
	var start_day := int(state["start_day"])
	var cycle := str(state["cycle"])
	var season_index := int(state["season_index"])
	var one_off_cid := str(state["one_off_cid"])
	var rows: Array = []
	for i in range(start, stop):
		var pair: Dictionary = pairs[i]
		var date := str(pair["date"])
		var matchday := FixtureCalendar.days_from(date) - start_day + 1
		var venue := ""
		if bool(pair.get("neutral", false)) and not venues.is_empty():
			venue = str(venues[(i + absi(rng.randi())) % venues.size()])
		var fx_id := ""
		if cycle == "":
			fx_id = "fr-%d-%04d" % [season_index, i]
		else:
			fx_id = "fr-%s-%d-%04d" % [cycle, season_index, i]
		rows.append([fx_id, one_off_cid, matchday, date,
			str(FixtureCalendar.KICKOFF_TIMES[i % 3]), str(pair["home"]),
			str(pair["away"]), "pending", 0, "unset", 0, "", 0, season_index, venue])
	if not rows.is_empty():
		PLDatabase.insert_many("league_fixture",
			["id", "competition_id", "matchday", "kickoff", "kickoff_time", "home_club_id",
			"away_club_id", "status", "watched", "watch_choice", "suggested", "stage", "leg",
			"season_index", "venue"], rows, "REPLACE")
	state["index"] = stop
	if stop >= pairs.size():
		state["done"] = true
		return true
	return false
