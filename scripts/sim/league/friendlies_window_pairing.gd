class_name FriendliesWindowPairing
extends RefCounted


static func fill_oneoffs(ctx: Dictionary) -> Array:
	var state := begin_fill(ctx)
	while not step_fill(ctx, state, -1):
		pass
	return state["pairs"]


static func begin_fill(ctx: Dictionary) -> Dictionary:
	var demand: Array = ctx.get("demand_clubs", ctx["clubs"])
	var data := FriendliesWindowPicker.prepare(ctx, demand,
		Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "oneoff"))
	return {"data": data, "links": ClubLinks.partner_set(),
		"date_rng": Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]),
			"oneoff_dates"),
		"seen": {}, "exhausted": {}, "pairs": [], "attempt": 0,
		"done": (data["ids"] as Array).is_empty()}


static func step_fill(ctx: Dictionary, state: Dictionary, budget_usec: int = -1) -> bool:
	if bool(state.get("done", false)):
		return true
	var data: Dictionary = state["data"]
	var ids: Array = data["ids"]
	var ties: Dictionary = ctx["ties"]
	var seen: Dictionary = state["seen"]
	var exhausted: Dictionary = state["exhausted"]
	var pairs: Array = state["pairs"]
	var masks_by: Dictionary = data["masks_by"]
	var min_day := int(data["min_day"])
	var started := Time.get_ticks_usec()
	while not bool(state.get("done", false)):
		var home := FriendliesWindowPicker.neediest(ids, ties, data["rank"], exhausted)
		if home == "":
			state["done"] = true
			return true
		var attempt := int(state["attempt"])
		var chosen := FriendliesWindowPicker.pick_opponent(ctx, home, data, ties, seen,
			state["links"], state["date_rng"], attempt)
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
		pairs.append({"home": home, "away": away, "date": date})
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			return false
	return true


static func write_oneoffs(ctx: Dictionary, pairs: Array, one_off_cid: String) -> void:
	if pairs.is_empty():
		return
	var state := begin_write(ctx, pairs, one_off_cid)
	while not step_write(ctx, state, -1):
		pass


static func begin_write(ctx: Dictionary, pairs: Array, one_off_cid: String) -> Dictionary:
	var venues: Array = (ctx["venues"] as Array).duplicate() \
		if not (ctx["venues"] as Array).is_empty() else (ctx["all_venues"] as Array).duplicate()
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
		if not venues.is_empty():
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
