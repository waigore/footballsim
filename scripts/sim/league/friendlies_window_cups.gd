class_name FriendliesWindowCups
extends RefCounted


static func install_cups(ctx: Dictionary) -> void:
	for raw in ctx["top_ids"]:
		install_nation(ctx, str(raw))
	if not bool(ctx.get("tours_on", false)):
		return
	install_tour(ctx, Friendlies.TOUR_AUDI, "Audi Cup", "AUDI CUP",
		Friendlies.FORMAT_AUDI)
	install_tour(ctx, Friendlies.TOUR_EMIRATES, "Emirates Cup", "EMIRATES CUP",
		Friendlies.FORMAT_EMIRATES)
	install_tour(ctx, Friendlies.TOUR_ICC, "International Champions Cup",
		"INT CHAMPIONS CUP", Friendlies.FORMAT_ICC)


static func install_nation(ctx: Dictionary, top: String) -> void:
	var win: Dictionary = ctx["windows"].get(top, {})
	if win.is_empty() or str(win["start"]) > str(win["end"]):
		return
	var nation := LeagueTiers.country_of(top)
	if nation == "":
		return
	var host := FriendlyCups._host_club(ctx, top)
	if host.is_empty():
		return
	var host_id := str(host["id"])
	var dates := _hosted_dates(ctx, win, host_id)
	if dates.size() < 2:
		return
	var eligible := _eligible_for_dates(ctx, dates, 2)
	var rng := Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "host|" + top)
	var guests := FriendlyPairing.select_pool(eligible, ctx["ties"], 3, {
		"rng": rng, "host": host_id, "avoid_nation": nation, "games": 2,
		"distinct_nations": true})
	if guests.size() < 3:
		return
	var pool: Array = [host]
	pool.append_array(guests)
	var ids := _ids(pool)
	if not _free_on_all(ctx, dates, ids):
		return
	var style := FriendlyPairing.nation_style(int(ctx["seed"]), nation)
	var cid := Friendlies.HOSTED_PREFIX + top
	var rules := FriendlyCupRules.build(style, str((ctx["season"] as LeagueSeason).save.season_label()),
		nation, host_id, str(host.get("stadium", "")), dates, false)
	rules["shape"] = "knockout" if style == Friendlies.FORMAT_AUDI else "table"
	rules["hosted"] = true
	rules["country"] = nation
	rules["cycle"] = str(ctx["top_cycles"].get(top, ""))
	rules["season_index"] = int(ctx["season_index"])
	rules["window_start"] = str(win["start"])
	rules["window_end"] = str(win["end"])
	FriendlyCups._write_competition(cid, "%s Cup" % nation, "%s CUP" % nation.to_upper(),
		FriendlyCups.season_country(top), rules)
	FriendlyCups._install_shape(ctx, cid, style, pool, host, dates, rules, 2)
	FriendlyCups._hold(ctx, dates, ids, pool, 2)


static func _hosted_dates(ctx: Dictionary, win: Dictionary, host_id: String) -> Array:
	var day := str(win["start"])
	var last := str(win["end"])
	if day >= last:
		return []
	while day < last:
		var next := FixtureCalendar.add_days(day, 1)
		var dates: Array = [day, next]
		if not _blocked_any(ctx, dates) and _free_on_all(ctx, dates, [host_id]) \
				and _eligible_for_dates(ctx, dates, 2).size() >= 4 \
				and int((ctx["ties"] as Dictionary).get(host_id, 0)) + 2 <= Friendlies.MAX_TIES:
			return dates
		day = next
	return []


static func install_tour(ctx: Dictionary, cid: String, name: String, short: String,
		style: String) -> void:
	var size: int = 8 if style == Friendlies.FORMAT_ICC else 4
	var games: int = 3 if style == Friendlies.FORMAT_ICC else 2
	var anchor := str(ctx.get("tour_anchor", ""))
	var win: Dictionary = ctx["windows"].get(anchor, {})
	if win.is_empty():
		return
	var rng := Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "tour|" + cid)
	var start := FixtureCalendar.add_days(str(win["end"]), -(games - 1))
	while start >= str(win["start"]):
		var dates: Array = []
		for i in range(games):
			dates.append(FixtureCalendar.add_days(start, i))
		if not _blocked_any(ctx, dates):
			var eligible := _eligible_for_dates(ctx, dates, games)
			if eligible.size() >= size:
				var host: Dictionary = {}
				var pool: Array = []
				if style == Friendlies.FORMAT_ICC:
					pool = FriendlyPairing.select_pool(eligible, ctx["ties"], size, {
						"rng": rng, "games": games, "distinct_nations": true})
				else:
					host = FriendlyCups._pick_tour_host(ctx, eligible, ctx["ties"], games, rng)
					if not host.is_empty():
						var guests := FriendlyPairing.select_pool(eligible, ctx["ties"],
							size - 1, {
								"rng": rng, "host": str(host["id"]),
								"avoid_nation": FriendlyPairing.nation_of(host),
								"games": games, "distinct_nations": true})
						if guests.size() >= size - 1:
							pool = [host]
							pool.append_array(guests)
				if pool.size() >= size:
					var ids := _ids(pool)
					if _free_on_all(ctx, dates, ids):
						var venue := str(host.get("stadium", "")) if not host.is_empty() \
							else ""
						var rules := FriendlyCupRules.build(style,
							str((ctx["season"] as LeagueSeason).save.season_label()), "",
							str(host.get("id", "")), venue, dates, true)
						rules["shape"] = "tour_table" if style == Friendlies.FORMAT_ICC else (
							"knockout" if style == Friendlies.FORMAT_AUDI else "table")
						rules["tour"] = true
						rules["teams"] = size
						rules["cycle"] = str(ctx["tour_cycle"])
						rules["season_index"] = int(ctx["season_index"])
						rules["window_start"] = str(win["start"])
						rules["window_end"] = str(win["end"])
						FriendlyCups._write_competition(cid, name, short, "", rules)
						FriendlyCups._install_shape(ctx, cid, style, pool, host, dates, rules,
							games)
						FriendlyCups._hold(ctx, dates, ids, pool, games)
						return
		start = FixtureCalendar.add_days(start, -1)


static func _eligible_for_dates(ctx: Dictionary, dates: Array, games: int) -> Array:
	var out: Array = []
	if _blocked_any(ctx, dates):
		return out
	var occupied: Dictionary = ctx["occupied"]
	var ties: Dictionary = ctx["ties"]
	for raw in ctx["clubs"]:
		var club: Dictionary = raw
		var cid := str(club["id"])
		var ws := str(club.get("window_start", ""))
		var we := str(club.get("window_end", ""))
		if ws == "" or we == "" or ws > we:
			continue
		if int(ties.get(cid, 0)) + games > FriendliesPool.cap_for(club):
			continue
		var ok := true
		for raw_date in dates:
			var date := str(raw_date)
			if date < ws or date > we:
				ok = false
				break
			if (occupied.get(date, {}) as Dictionary).has(cid):
				ok = false
				break
		if ok:
			out.append(club)
	return out


static func _blocked_any(ctx: Dictionary, dates: Array) -> bool:
	var blocked: Dictionary = ctx["blocked"]
	for raw in dates:
		if blocked.has(str(raw)):
			return true
	return false


static func _free_on_all(ctx: Dictionary, dates: Array, ids: Array) -> bool:
	var occupied: Dictionary = ctx["occupied"]
	for raw_date in dates:
		var cell: Dictionary = occupied.get(str(raw_date), {})
		for raw_id in ids:
			if cell.has(str(raw_id)):
				return false
	return true


static func _ids(pool: Array) -> Array:
	var out: Array = []
	for raw in pool:
		var cid := str((raw as Dictionary).get("id", ""))
		if cid != "":
			out.append(cid)
	return out
