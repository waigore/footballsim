class_name FriendliesWindowPairing
extends RefCounted


const MASK_BITS := 31


static func fill_oneoffs(ctx: Dictionary) -> Array:
	var state := begin_fill(ctx)
	while not step_fill(ctx, state, -1):
		pass
	return state["pairs"]


static func begin_fill(ctx: Dictionary) -> Dictionary:
	var data := _prepare(ctx, ctx["clubs"], Friendlies.rng_for(int(ctx["seed"]),
		int(ctx["season_index"]), "oneoff"))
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
		var home := _neediest(ids, ties, data["rank"], exhausted)
		if home == "":
			state["done"] = true
			return true
		var attempt := int(state["attempt"])
		var chosen := _pick_opponent(ctx, home, data, ties, seen, state["links"],
			state["date_rng"], attempt)
		state["attempt"] = attempt + 1
		if chosen.is_empty():
			exhausted[home] = true
			if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
				return false
			continue
		var away := str(chosen["away"])
		var date := str(chosen["date"])
		seen[_pair_key(home, away)] = true
		seen[_pair_key(away, home)] = true
		var occupied: Dictionary = ctx["occupied"]
		var cell: Dictionary = occupied.get(date, {})
		occupied[date] = cell
		cell[home] = true
		cell[away] = true
		_clear_mask(masks_by.get(home, []), date, min_day)
		_clear_mask(masks_by.get(away, []), date, min_day)
		var day_counts: Dictionary = ctx["day_counts"]
		day_counts[date] = int(day_counts.get(date, 0)) + 1
		ties[home] = int(ties.get(home, 0)) + 1
		ties[away] = int(ties.get(away, 0)) + 1
		pairs.append({"home": home, "away": away, "date": date})
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			return false
	return true


static func _prepare(ctx: Dictionary, clubs: Array, rng: RandomNumberGenerator) -> Dictionary:
	var ids: Array = []
	var nats: Array = []
	var comps: Array = []
	var starts: Array = []
	var ends: Array = []
	var rank: Array = []
	var min_day := 1 << 30
	var max_day := 0
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("id", ""))
		var ws := str(club.get("window_start", ""))
		var we := str(club.get("window_end", ""))
		if cid == "" or ws == "" or we == "" or ws > we:
			continue
		ids.append(cid)
		nats.append(str(club.get("nation", "")))
		comps.append(str(club.get("competition_id", "")))
		starts.append(ws)
		ends.append(we)
		rank.append(rng.randi())
		var d1 := FixtureCalendar.days_from(ws)
		var d2 := FixtureCalendar.days_from(we)
		if d1 < min_day:
			min_day = d1
		if d2 > max_day:
			max_day = d2
	var chunks := maxi(1, int(ceil(float(max_day - min_day + 1) / float(MASK_BITS))))
	var blocked: Dictionary = ctx["blocked"]
	var occupied: Dictionary = ctx["occupied"]
	var masks: Array = []
	var masks_by := {}
	for i in range(ids.size()):
		var cid := str(ids[i])
		var mask: Array = []
		mask.resize(chunks)
		for c in range(chunks):
			mask[c] = 0
		var day := FixtureCalendar.days_from(str(starts[i]))
		var last := FixtureCalendar.days_from(str(ends[i]))
		while day <= last:
			var date := FixtureCalendar.date_from(day)
			if not blocked.has(date):
				var occ: Variant = occupied.get(date)
				if not occ is Dictionary or not (occ as Dictionary).has(cid):
					var g := day - min_day
					var ci := g / MASK_BITS
					mask[ci] = int(mask[ci]) | (1 << (g % MASK_BITS))
			day += 1
		masks.append(mask)
		masks_by[cid] = mask
	return {"ids": ids, "nats": nats, "comps": comps, "starts": starts, "ends": ends,
		"rank": rank, "masks": masks, "masks_by": masks_by, "min_day": min_day}


static func _neediest(ids: Array, ties: Dictionary, rank: Array,
		exhausted: Dictionary) -> String:
	var best := ""
	var best_gap := 0
	var best_rank := 0
	for i in range(ids.size()):
		var cid := str(ids[i])
		if exhausted.has(cid):
			continue
		var here := int(ties.get(cid, 0))
		if here >= Friendlies.MAX_TIES:
			continue
		var gap := Friendlies.TARGET_TIES - here
		if gap <= 0:
			continue
		var order := int(rank[i])
		if best == "" or gap > best_gap or (gap == best_gap and order < best_rank):
			best = cid
			best_gap = gap
			best_rank = order
	return best


static func _pick_opponent(ctx: Dictionary, home: String, data: Dictionary, ties: Dictionary,
		seen: Dictionary, links: Dictionary, date_rng: RandomNumberGenerator,
		attempt: int) -> Dictionary:
	var home_club: Variant = (ctx["club_by"] as Dictionary).get(home)
	if not home_club is Dictionary:
		return {}
	var home_nat := str((home_club as Dictionary).get("nation", ""))
	var home_comp := str((home_club as Dictionary).get("competition_id", ""))
	var home_start := str((home_club as Dictionary).get("window_start", ""))
	var home_end := str((home_club as Dictionary).get("window_end", ""))
	var home_mask: Variant = (data["masks_by"] as Dictionary).get(home)
	if not home_mask is Array:
		return {}
	var ids: Array = data["ids"]
	var nats: Array = data["nats"]
	var comps: Array = data["comps"]
	var starts: Array = data["starts"]
	var ends: Array = data["ends"]
	var rank: Array = data["rank"]
	var masks: Array = data["masks"]
	var best := ""
	var best_needs := 2
	var best_klass := 3
	var best_link := 2
	var best_seen := 2
	var best_gap := 0
	var best_rank := 0
	for i in range(ids.size()):
		var cid := str(ids[i])
		if cid == home:
			continue
		var here := int(ties.get(cid, 0))
		if here >= Friendlies.MAX_TIES:
			continue
		if str(ends[i]) < home_start or home_end < str(starts[i]):
			continue
		if not _mask_any(home_mask, masks[i]):
			continue
		var needs: int = 0 if Friendlies.TARGET_TIES - here > 0 else 1
		var klass := 0
		if home_nat == str(nats[i]):
			klass = 2 if home_comp == str(comps[i]) else 1
		var pair := _pair_key(home, cid)
		var linked: int = 0 if links.has(pair) else 1
		var unseen: int = 0 if not seen.has(pair) else 1
		var neg_gap := -(Friendlies.TARGET_TIES - here)
		var order := int(rank[i])
		var better := best == ""
		if not better:
			if needs != best_needs:
				better = needs < best_needs
			elif klass != best_klass:
				better = klass < best_klass
			elif linked != best_link:
				better = linked < best_link
			elif unseen != best_seen:
				better = unseen < best_seen
			elif neg_gap != best_gap:
				better = neg_gap < best_gap
			elif order != best_rank:
				better = order < best_rank
			else:
				better = cid < best
		if better:
			best = cid
			best_needs = needs
			best_klass = klass
			best_link = linked
			best_seen = unseen
			best_gap = neg_gap
			best_rank = order
	if best == "":
		return {}
	var date := _pair_date(ctx, home, best, date_rng, attempt)
	if date == "":
		return {}
	return {"away": best, "date": date}


static func _mask_any(a: Array, b: Array) -> bool:
	for c in range(a.size()):
		if (int(a[c]) & int(b[c])) != 0:
			return true
	return false


static func _clear_mask(mask: Variant, date: String, base_day: int) -> void:
	if not mask is Array or date == "":
		return
	var g := FixtureCalendar.days_from(date) - base_day
	var ci := g / MASK_BITS
	if ci >= 0 and ci < (mask as Array).size():
		(mask as Array)[ci] = int((mask as Array)[ci]) & ~(1 << (g % MASK_BITS))


static func _pair_date(ctx: Dictionary, home: String, away: String,
		rng: RandomNumberGenerator, attempt: int) -> String:
	var by: Dictionary = ctx["club_by"]
	var home_club: Dictionary = by.get(home, {})
	var away_club: Dictionary = by.get(away, {})
	if home_club.is_empty() or away_club.is_empty():
		return ""
	var low := str(home_club.get("window_start", ""))
	if str(away_club.get("window_start", "")) > low:
		low = str(away_club.get("window_start", ""))
	var high := str(home_club.get("window_end", ""))
	if str(away_club.get("window_end", "")) < high:
		high = str(away_club.get("window_end", ""))
	if low == "" or high == "" or low > high:
		return ""
	var blocked: Dictionary = ctx["blocked"]
	var occupied: Dictionary = ctx["occupied"]
	var free: Array = []
	var day := FixtureCalendar.days_from(low)
	var last := FixtureCalendar.days_from(high)
	while day <= last:
		var date := FixtureCalendar.date_from(day)
		day += 1
		if blocked.has(date):
			continue
		var cell: Variant = occupied.get(date)
		if cell is Dictionary and ((cell as Dictionary).has(home)
				or (cell as Dictionary).has(away)):
			continue
		free.append(date)
	if free.is_empty():
		return ""
	var offset := absi(rng.randi() + attempt) % free.size()
	var best := ""
	var best_count := 999999
	var counts: Dictionary = ctx["day_counts"]
	for step in range(free.size()):
		var date := str(free[(offset + step) % free.size()])
		var count := int(counts.get(date, 0))
		if count < best_count:
			best_count = count
			best = date
			if count == 0:
				break
	return best


static func _pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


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
