class_name FriendliesWindowPicker
extends RefCounted


const MASK_BITS := 31


static func prepare(ctx: Dictionary, clubs: Array, rng: RandomNumberGenerator) -> Dictionary:
	var ids: Array = []
	var nats: Array = []
	var comps: Array = []
	var starts: Array = []
	var ends: Array = []
	var demands: Array = []
	var tiers: Array = []
	var rank := {}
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
		demands.append(bool(club.get("demand", true)))
		tiers.append(FriendliesPool.tier_band(club))
		rank[cid] = rng.randi()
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
		"demands": demands, "tiers": tiers, "rank": rank, "masks": masks,
		"masks_by": masks_by, "min_day": min_day}


static func neediest(ids: Array, ties: Dictionary, rank: Dictionary,
		exhausted: Dictionary) -> String:
	var best := ""
	var best_gap := 0
	var best_rank := 0
	for raw in ids:
		var cid := str(raw)
		if exhausted.has(cid):
			continue
		var here := int(ties.get(cid, 0))
		if here >= Friendlies.MAX_TIES:
			continue
		var gap := Friendlies.TARGET_TIES - here
		if gap <= 0:
			continue
		var order := int(rank.get(cid, 0))
		if best == "" or gap > best_gap or (gap == best_gap and order < best_rank):
			best = cid
			best_gap = gap
			best_rank = order
	return best


static func wants_cross(club: Dictionary, n: int, f: int) -> bool:
	if FriendliesPool.tier_band(club) == 0:
		return f < roundi(0.6 * float(n + 1))
	return n >= 3 and f == 0


static func _cross_band_ok(club: Dictionary, n: int, f: int) -> bool:
	var next_n := n + 1
	var next_f := f + 1
	if FriendliesPool.tier_band(club) == 0:
		return next_f <= roundi(0.6 * float(next_n))
	return next_f <= (0 if next_n <= 3 else 1)


static func pick_opponent(ctx: Dictionary, home: String, data: Dictionary, ties: Dictionary,
		seen: Dictionary, links: Dictionary, date_rng: RandomNumberGenerator,
		attempt: int, mix: Dictionary = {}) -> Dictionary:
	var home_club: Variant = (ctx["club_by"] as Dictionary).get(home)
	if not home_club is Dictionary:
		return {}
	var home_dict: Dictionary = home_club as Dictionary
	var home_nat := str(home_dict.get("nation", ""))
	var home_start := str(home_dict.get("window_start", ""))
	var home_end := str(home_dict.get("window_end", ""))
	var home_mask: Variant = (data["masks_by"] as Dictionary).get(home)
	if not home_mask is Array:
		return {}
	var home_mix: Variant = mix.get(home, {})
	var n_home: int = int((home_mix as Dictionary).get("n", 0)) if home_mix is Dictionary else 0
	var f_home: int = int((home_mix as Dictionary).get("f", 0)) if home_mix is Dictionary else 0
	var wants := wants_cross(home_dict, n_home, f_home)
	var home_tier := FriendliesPool.tier_band(home_dict)
	var ids: Array = data["ids"]
	var nats: Array = data["nats"]
	var starts: Array = data["starts"]
	var ends: Array = data["ends"]
	var demands: Array = data["demands"]
	var tiers: Array = data["tiers"]
	var rank: Dictionary = data["rank"]
	var masks: Array = data["masks"]
	var club_by: Dictionary = ctx["club_by"]
	var best := ""
	var best_key: Array = []
	for i in range(ids.size()):
		var cid := str(ids[i])
		if cid == home:
			continue
		var here := int(ties.get(cid, 0))
		var cap: int = Friendlies.MAX_TIES if bool(demands[i]) else Friendlies.GUEST_MAX_TIES
		if here >= cap:
			continue
		if str(ends[i]) < home_start or home_end < str(starts[i]):
			continue
		if not mask_any(home_mask, masks[i]):
			continue
		var cross := home_nat != str(nats[i])
		var category: int = 0 if cross == wants else 1
		var need_class := 1
		var cand_n := 0
		var cand_f := 0
		var cand_wanted := 0
		var band_ok := true
		if bool(demands[i]):
			need_class = 0 if Friendlies.TARGET_TIES - here > 0 else 2
			var cand_mix: Variant = mix.get(cid, {})
			cand_n = int((cand_mix as Dictionary).get("n", 0)) if cand_mix is Dictionary else 0
			cand_f = int((cand_mix as Dictionary).get("f", 0)) if cand_mix is Dictionary else 0
			var cand_club: Variant = club_by.get(cid, {})
			var cand_wants := false
			if cand_club is Dictionary:
				cand_wants = wants_cross(cand_club as Dictionary, cand_n, cand_f)
				if cross:
					band_ok = _cross_band_ok(cand_club as Dictionary, cand_n, cand_f)
			cand_wanted = 0 if cand_wants == cross else 1
		var mix_rank: int = (0 if band_ok else 2) + category
		var tier_gap := absi(home_tier - int(tiers[i]))
		var pair := pair_key(home, cid)
		var linked: int = 0 if links.has(pair) else 1
		var unseen: int = 0 if not seen.has(pair) else 1
		var neg_gap := -(Friendlies.TARGET_TIES - here)
		var key := [mix_rank, need_class, cand_wanted, tier_gap, linked, unseen,
			neg_gap, int(rank.get(cid, 0)), cid]
		if best == "" or _key_less(key, best_key):
			best = cid
			best_key = key
	if best == "":
		return {}
	var date := pair_date(ctx, home, best, date_rng, attempt)
	if date == "":
		return {}
	return {"away": best, "date": date}


static func _key_less(a: Array, b: Array) -> bool:
	for i in range(a.size()):
		if a[i] == b[i]:
			continue
		if a[i] is String or b[i] is String:
			return str(a[i]) < str(b[i])
		return int(a[i]) < int(b[i])
	return false


static func mask_any(a: Array, b: Array) -> bool:
	for c in range(a.size()):
		if (int(a[c]) & int(b[c])) != 0:
			return true
	return false


static func clear_mask(mask: Variant, date: String, base_day: int) -> void:
	if not mask is Array or date == "":
		return
	var g := FixtureCalendar.days_from(date) - base_day
	var ci := g / MASK_BITS
	if ci >= 0 and ci < (mask as Array).size():
		(mask as Array)[ci] = int((mask as Array)[ci]) & ~(1 << (g % MASK_BITS))


static func pair_date(ctx: Dictionary, home: String, away: String,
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


static func pair_key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a
