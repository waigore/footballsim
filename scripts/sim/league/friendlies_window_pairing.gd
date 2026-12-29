class_name FriendliesWindowPairing
extends RefCounted


static func fill_oneoffs(ctx: Dictionary) -> Array:
	var clubs: Array = ctx["clubs"]
	if clubs.is_empty():
		return []
	var ties: Dictionary = ctx["ties"]
	var links := ClubLinks.partner_set()
	var rng := Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "oneoff")
	var date_rng := Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]),
		"oneoff_dates")
	var rank := {}
	for raw in clubs:
		rank[str((raw as Dictionary)["id"])] = rng.randi()
	var seen := {}
	var exhausted := {}
	var pairs: Array = []
	var attempt := 0
	while true:
		var home := _neediest(clubs, ties, rank, exhausted)
		if home == "":
			break
		var chosen := _pick_opponent(ctx, home, clubs, ties, rank, seen, links, date_rng,
			attempt)
		attempt += 1
		if chosen.is_empty():
			exhausted[home] = true
			continue
		var away := str(chosen["away"])
		var date := str(chosen["date"])
		seen[_pair_key(home, away)] = true
		seen[_pair_key(away, home)] = true
		var occupied: Dictionary = ctx["occupied"]
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		cell[home] = true
		cell[away] = true
		var day_counts: Dictionary = ctx["day_counts"]
		day_counts[date] = int(day_counts.get(date, 0)) + 1
		ties[home] = int(ties.get(home, 0)) + 1
		ties[away] = int(ties.get(away, 0)) + 1
		pairs.append({"home": home, "away": away, "date": date})
	return pairs


static func _neediest(clubs: Array, ties: Dictionary, rank: Dictionary,
		exhausted: Dictionary) -> String:
	var best := ""
	var best_gap := 0
	var best_rank := 0
	for raw in clubs:
		var cid := str((raw as Dictionary).get("id", ""))
		if cid == "" or exhausted.has(cid):
			continue
		if int(ties.get(cid, 0)) >= Friendlies.MAX_TIES:
			continue
		var gap := Friendlies.TARGET_TIES - int(ties.get(cid, 0))
		if gap <= 0:
			continue
		var order := int(rank.get(cid, 0))
		if best == "" or gap > best_gap or (gap == best_gap and order < best_rank):
			best = cid
			best_gap = gap
			best_rank = order
	return best


static func _pick_opponent(ctx: Dictionary, home: String, clubs: Array, ties: Dictionary,
		rank: Dictionary, seen: Dictionary, links: Dictionary, date_rng: RandomNumberGenerator,
		attempt: int) -> Dictionary:
	var home_club := _club_of(clubs, home)
	if home_club.is_empty():
		return {}
	var candidates: Array = []
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("id", ""))
		if cid == "" or cid == home:
			continue
		if int(ties.get(cid, 0)) >= Friendlies.MAX_TIES:
			continue
		var key := _candidate_key(home, home_club, club, ties, rank, seen, links)
		candidates.append({"id": cid, "key": key})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _key_less(a["key"], b["key"])
	)
	for raw in candidates:
		var away := str(raw["id"])
		var date := _pair_date(ctx, home, away, date_rng, attempt)
		if date != "":
			return {"away": away, "date": date}
	return {}


static func _candidate_key(home: String, home_club: Dictionary, club: Dictionary,
		ties: Dictionary, rank: Dictionary, seen: Dictionary, links: Dictionary) -> Array:
	var cid := str(club.get("id", ""))
	var here := int(ties.get(cid, 0))
	var needs := Friendlies.TARGET_TIES - here > 0
	var same_nation := FriendlyPairing.nation_of(home_club) == FriendlyPairing.nation_of(club)
	var same_league := str(home_club.get("competition_id", "")) \
		== str(club.get("competition_id", ""))
	var klass := 2
	if not same_nation:
		klass = 0
	elif not same_league:
		klass = 1
	var pair := _pair_key(home, cid)
	return [0 if needs else 1, klass, 0 if links.has(pair) else 1,
		0 if not seen.has(pair) else 1, -(Friendlies.TARGET_TIES - here),
		int(rank.get(cid, 0)), cid]


static func _pair_date(ctx: Dictionary, home: String, away: String,
		rng: RandomNumberGenerator, attempt: int) -> String:
	var home_club := _club_of(ctx["clubs"], home)
	var away_club := _club_of(ctx["clubs"], away)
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
	var dates: Array = []
	var day := low
	while day <= high:
		dates.append(day)
		day = FixtureCalendar.add_days(day, 1)
	if dates.is_empty():
		return ""
	var blocked: Dictionary = ctx["blocked"]
	var occupied: Dictionary = ctx["occupied"]
	var free: Array = []
	for raw in dates:
		var date := str(raw)
		if blocked.has(date):
			continue
		var cell: Dictionary = occupied.get(date, {})
		if cell.has(home) or cell.has(away):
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


static func _key_less(a: Array, b: Array) -> bool:
	for i in range(a.size()):
		if a[i] == b[i]:
			continue
		if a[i] is String:
			return str(a[i]) < str(b[i])
		return int(a[i]) < int(b[i])
	return false


static func _club_of(clubs: Array, club_id: String) -> Dictionary:
	for raw in clubs:
		if str((raw as Dictionary).get("id", "")) == club_id:
			return raw as Dictionary
	return {}


static func write_oneoffs(ctx: Dictionary, pairs: Array, one_off_cid: String) -> void:
	if pairs.is_empty():
		return
	var season_index := int(ctx["season_index"])
	var rng := Friendlies.rng_for(int(ctx["seed"]), season_index, "oneoff_venues")
	var venues: Array = (ctx["venues"] as Array).duplicate() \
		if not (ctx["venues"] as Array).is_empty() else (ctx["all_venues"] as Array).duplicate()
	var start := str(ctx["start"])
	var cycle := str(ctx.get("cycle", ""))
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var date := str(pair["date"])
		var matchday := FixtureCalendar.days_from(date) - FixtureCalendar.days_from(start) + 1
		var venue := ""
		if not venues.is_empty():
			venue = str(venues[(i + absi(rng.randi())) % venues.size()])
		var fx_id := ""
		if cycle == "":
			fx_id = "fr-%d-%04d" % [season_index, i]
		else:
			fx_id = "fr-%s-%d-%04d" % [cycle, season_index, i]
		var fx := {
			"id": fx_id, "competition_id": one_off_cid, "matchday": matchday,
			"kickoff": date, "kickoff_time": FixtureCalendar.KICKOFF_TIMES[i % 3],
			"home": str(pair["home"]), "away": str(pair["away"]), "stage": "",
			"venue": venue,
		}
		FriendliesMint._write_oneoff(fx, season_index)
