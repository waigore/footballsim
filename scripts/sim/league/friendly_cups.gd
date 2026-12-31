class_name FriendlyCups
extends RefCounted


static func install(ctx: Dictionary) -> void:
	var season: LeagueSeason = ctx["season"]
	for cid in season.save.full_actives():
		var top := str(cid)
		if LeagueTiers.tier_of(top) != 0:
			continue
		_install_nation(ctx, top)
	_install_tour(ctx, Friendlies.TOUR_AUDI, "Audi Cup", "AUDI CUP", Friendlies.FORMAT_AUDI)
	_install_tour(ctx, Friendlies.TOUR_EMIRATES, "Emirates Cup", "EMIRATES CUP",
		Friendlies.FORMAT_EMIRATES)
	_install_tour(ctx, Friendlies.TOUR_ICC, "International Champions Cup",
		"INT CHAMPIONS CUP", Friendlies.FORMAT_ICC)


static func _install_nation(ctx: Dictionary, top: String) -> void:
	var nation := LeagueTiers.country_of(top)
	if nation == "":
		return
	var clubs: Array = ctx["clubs"]
	var ties: Dictionary = ctx["ties"]
	var host := _host_club(ctx, top)
	if host.is_empty():
		return
	var style := FriendlyPairing.nation_style(int(ctx["seed"]), nation)
	var rng := Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "host|" + top)
	var guests := FriendlyPairing.select_pool(clubs, ties, 3, {
		"rng": rng, "host": str(host["id"]), "avoid_nation": nation, "games": 2,
		"distinct_nations": true,
	})
	if guests.size() < 3:
		return
	var pool: Array = [host]
	pool.append_array(guests)
	var ids := _ids(pool)
	var dates := _pick_dates(ctx, ids, 2)
	if dates.size() < 2:
		return
	var cid := Friendlies.HOSTED_PREFIX + top
	var shape := "knockout" if style == Friendlies.FORMAT_AUDI else "table"
	var rules := FriendlyCupRules.build(style, str(ctx["season"].save.season_label()), nation,
		str(host["id"]), str(host.get("stadium", "")), dates, false)
	rules["shape"] = shape
	rules["hosted"] = true
	rules["country"] = nation
	_write_competition(cid, "%s Cup" % nation, "%s CUP" % nation.to_upper(),
		season_country(top), rules)
	_install_shape(ctx, cid, style, pool, host, dates, rules, 2)
	_hold(ctx, dates, ids, pool, 2)


static func _install_tour(ctx: Dictionary, cid: String, name: String, short: String,
		style: String) -> void:
	var clubs: Array = ctx["clubs"]
	var ties: Dictionary = ctx["ties"]
	var size := 8 if style == Friendlies.FORMAT_ICC else 4
	var games := 3 if style == Friendlies.FORMAT_ICC else 2
	var rng := Friendlies.rng_for(int(ctx["seed"]), int(ctx["season_index"]), "tour|" + cid)
	var pool: Array = []
	var host: Dictionary = {}
	if style == Friendlies.FORMAT_ICC:
		pool = FriendlyPairing.select_pool(clubs, ties, size, {
			"rng": rng, "games": games, "distinct_nations": true})
	else:
		host = _pick_tour_host(ctx, clubs, ties, games, rng)
		if host.is_empty():
			return
		var guests := FriendlyPairing.select_pool(clubs, ties, size - 1, {
			"rng": rng, "host": str(host["id"]),
			"avoid_nation": FriendlyPairing.nation_of(host), "games": games,
			"distinct_nations": true,
		})
		if guests.size() < size - 1:
			return
		pool = [host]
		pool.append_array(guests)
	if pool.size() < size:
		return
	var ids := _ids(pool)
	var dates := _pick_dates(ctx, ids, games)
	if dates.size() < games:
		return
	var venue := str(host.get("stadium", "")) if not host.is_empty() else ""
	var rules := FriendlyCupRules.build(style, str(ctx["season"].save.season_label()), "",
		str(host.get("id", "")), venue, dates, true)
	rules["shape"] = "tour_table" if style == Friendlies.FORMAT_ICC else (
		"knockout" if style == Friendlies.FORMAT_AUDI else "table")
	rules["tour"] = true
	rules["teams"] = size
	_write_competition(cid, name, short, "", rules)
	_install_shape(ctx, cid, style, pool, host, dates, rules, games)
	_hold(ctx, dates, ids, pool, games)


static func _install_shape(ctx: Dictionary, cid: String, style: String, pool: Array,
		host: Dictionary, dates: Array, rules: Dictionary, _games: int) -> void:
	var season_index := int(ctx["season_index"])
	if style == Friendlies.FORMAT_AUDI:
		var pairs := FriendlyPairing.cup_shape_pairs(pool, style)
		if pairs.size() < 1:
			return
		var rule := {}
		for entry in rules.get("rounds", []):
			if entry is Dictionary and str((entry as Dictionary).get("id", "")) == "SF":
				rule = entry
				break
		_install_knockout_round(season_index, cid, "SF", 1, pairs[0], rule,
			str(host.get("stadium", "")), 1)
		return
	if style == Friendlies.FORMAT_EMIRATES:
		var pairs := FriendlyPairing.cup_shape_pairs(pool, style)
		if pairs.size() < 2:
			return
		_install_table_round(season_index, cid, "D1", 1, pairs[0], dates[0],
			str(host.get("stadium", "")), 1)
		_install_table_round(season_index, cid, "D2", 2, pairs[1], dates[1],
			str(host.get("stadium", "")), 2)
		return
	_install_icc(ctx, season_index, cid, pool, dates)


static func _install_icc(ctx: Dictionary, season_index: int, cid: String, pool: Array,
		dates: Array) -> void:
	var rng := Friendlies.rng_for(int(ctx["seed"]), season_index, "icc_pairs")
	var venues := _icc_venues(ctx)
	if venues.is_empty():
		venues = ["Neutral Ground"]
	var used := {}
	for r in range(3):
		var pairs := FriendlyPairing.pair_round(pool, rng, used)
		for pair in pairs:
			used[FriendlyPairing._pair_key(str((pair as Dictionary)["home"]),
				str((pair as Dictionary)["away"]))] = true
		var rid := "R%d" % (r + 1)
		for i in range(pairs.size()):
			var pair: Dictionary = pairs[i]
			var venue := str(venues[(r * 4 + i) % venues.size()])
			var fx_id := "fr-%s-%s-%02d" % [cid, rid.to_lower(), i]
			_write_fixture(season_index, fx_id, cid, r + 1, str(dates[r]),
				FixtureCalendar.KICKOFF_TIMES[(i + r) % FixtureCalendar.KICKOFF_TIMES.size()],
				str(pair["home"]), str(pair["away"]), rid, venue)


static func _install_table_round(season_index: int, cid: String, rid: String,
		position: int, pairs: Array, date: String, venue: String, matchday: int) -> void:
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var fx_id := "fr-%s-%s-%02d" % [cid, rid.to_lower(), i]
		_write_fixture(season_index, fx_id, cid, matchday, date,
			FixtureCalendar.KICKOFF_TIMES[(i + position) % FixtureCalendar.KICKOFF_TIMES.size()],
			str(pair["home"]), str(pair["away"]), rid, venue)


static func _install_knockout_round(season_index: int, cid: String, rid: String,
		position: int, pairs: Array, rule: Dictionary, venue: String,
		matchday: int) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, status, "
		+ "season_index) VALUES (?, ?, ?, 'open', ?);",
		[cid, rid, position, season_index])
	var tie_values: Array = []
	var tie_binds: Array = []
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		tie_values.append("(?, ?, ?, ?, ?, '', 0, 0, -1, -1, 0, ?)")
		tie_binds.append_array([cid, rid, i, home, away, season_index])
		var fx_id := "frcup-%s-%s-%02d-1" % [cid, rid, i]
		_write_fixture(season_index, fx_id, cid, matchday, str(rule.get("date", "")),
			FixtureCalendar.KICKOFF_TIMES[(i + leg_index(rule)) % FixtureCalendar.KICKOFF_TIMES.size()],
			home, away, rid, venue)
	if not tie_values.is_empty():
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
			+ "home_club_id, away_club_id, winner_club_id, home_goals, away_goals, "
			+ "pens_home, pens_away, extra_time, season_index) VALUES "
			+ ", ".join(tie_values) + ";", tie_binds)


static func leg_index(rule: Dictionary) -> int:
	return int(rule.get("legs", 1))


static func _write_fixture(season_index: int, fx_id: String, cid: String, matchday: int,
		date: String, kickoff_time: String, home: String, away: String, stage: String,
		venue: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, watch_choice, "
		+ "suggested, stage, leg, season_index, venue) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', 0, 'unset', 0, ?, 1, ?, ?);",
		[fx_id, cid, matchday, date, kickoff_time, home, away, stage, season_index, venue])


static func _write_competition(cid: String, name: String, short: String, country: String,
		rules: Dictionary) -> void:
	PLDatabase.execute(
		"INSERT INTO competition (id, name, short_name, season_label, country, rules) "
		+ "VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT(id) DO UPDATE SET name = excluded.name, "
		+ "short_name = excluded.short_name, season_label = excluded.season_label, "
		+ "country = excluded.country, rules = excluded.rules;",
		[cid, name, short, str(rules.get("season_label", "")), country, JSON.stringify(rules)])


static func _host_club(ctx: Dictionary, top: String) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var club_by: Dictionary = ctx["club_by"]
	var ties: Dictionary = ctx.get("ties", {})
	var played := season.save.season_index() - 1
	if played >= 0:
		var rows := SeasonArchive.table(played, top)
		for row in rows:
			var cid := str((row as Dictionary).get("club_id", ""))
			if int((row as Dictionary).get("position", 0)) == 1 and club_by.has(cid):
				var champion: Dictionary = club_by[cid]
				if int(ties.get(cid, 0)) + 2 <= FriendliesPool.cap_for(champion):
					return champion
	var best := {}
	for raw in ctx["clubs"]:
		var club: Dictionary = raw
		if str(club.get("competition_id", "")) != top:
			continue
		var club_id := str(club.get("id", ""))
		if int(ties.get(club_id, 0)) + 2 > FriendliesPool.cap_for(club):
			continue
		if best.is_empty() or int(club.get("capacity", 0)) > int(best.get("capacity", 0)):
			best = club
	return best


static func _pick_tour_host(ctx: Dictionary, clubs: Array, ties: Dictionary, games: int,
		rng: RandomNumberGenerator) -> Dictionary:
	var rank := {}
	var pool: Array = []
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("id", ""))
		rank[cid] = rng.randi()
		if not bool(club.get("demand", true)):
			continue
		if FriendliesPool.tier_band(club) != 0:
			continue
		if int(ties.get(cid, 0)) + games > FriendliesPool.cap_for(club):
			continue
		pool.append(club)
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(ties.get(str(a["id"]), 0))
		var tb := int(ties.get(str(b["id"]), 0))
		if ta != tb:
			return ta < tb
		if int(a.get("capacity", 0)) != int(b.get("capacity", 0)):
			return int(a.get("capacity", 0)) > int(b.get("capacity", 0))
		return int(rank.get(str(a["id"]), 0)) < int(rank.get(str(b["id"]), 0))
	)
	return pool[0] if not pool.is_empty() else {}


static func _icc_venues(ctx: Dictionary) -> Array:
	var pool: Array = ctx["venues"].duplicate() if (ctx["venues"] as Array).size() >= 2 \
		else ctx["all_venues"].duplicate()
	if pool.is_empty():
		return []
	var out: Array = []
	for venue in pool:
		if not out.has(str(venue)):
			out.append(str(venue))
		if out.size() >= 3:
			break
	return out


static func _pick_dates(ctx: Dictionary, club_ids: Array, count: int) -> Array:
	var out: Array = []
	var cursor := ""
	var dates: Array = ctx["dates"]
	var occupied: Dictionary = ctx["occupied"]
	for n in range(count):
		var found := ""
		for raw in dates:
			var date := str(raw)
			if date <= cursor:
				continue
			if _free_on(occupied, date, club_ids):
				found = date
				break
		if found == "":
			return []
		out.append(found)
		cursor = found
	return out


static func _free_on(occupied: Dictionary, date: String, club_ids: Array) -> bool:
	var cell: Dictionary = occupied.get(date, {})
	for raw in club_ids:
		if cell.has(str(raw)):
			return false
	return true


static func _hold(ctx: Dictionary, dates: Array, ids: Array, pool: Array, games: int) -> void:
	var occupied: Dictionary = ctx["occupied"]
	for raw in dates:
		var date := str(raw)
		if not occupied.has(date):
			occupied[date] = {}
		var cell: Dictionary = occupied[date]
		for cid in ids:
			cell[str(cid)] = true
	var ties: Dictionary = ctx["ties"]
	for cid in ids:
		ties[str(cid)] = int(ties.get(str(cid), 0)) + games


static func _ids(pool: Array) -> Array:
	var out: Array = []
	for raw in pool:
		var cid := str((raw as Dictionary).get("id", ""))
		if cid != "":
			out.append(cid)
	return out


static func season_country(top: String) -> String:
	return str(LeagueTiers.country_of(top))


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	var cid := str(fixture.get("competition_id", ""))
	if not Friendlies.is_friendly(cid) or Friendlies.format(cid) != Friendlies.FORMAT_AUDI:
		return
	var stage := str(fixture.get("stage", ""))
	if stage != "SF" or LeagueCup.has_round(cid, "F"):
		return
	var ties: Array = _round_ties(cid, "SF")
	if ties.size() < 2:
		return
	for tie in ties:
		if str((tie as Dictionary).get("winner_club_id", "")) == "":
			return
	var winners: Array = []
	var losers: Array = []
	for tie in ties:
		var row: Dictionary = tie
		var winner := str(row.get("winner_club_id", ""))
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		winners.append(winner)
		losers.append(away if winner == home else home)
	var season_index := season.save.season_index()
	var final_rule := LeagueCup.round_rule(cid, "F")
	var third_rule := LeagueCup.round_rule(cid, "TP")
	var venue := str(final_rule.get("venue", ""))
	_install_knockout_round(season_index, cid, "F", 2,
		[{"home": str(winners[0]), "away": str(winners[1])}], final_rule, venue, 2)
	_install_knockout_round(season_index, cid, "TP", 3,
		[{"home": str(losers[0]), "away": str(losers[1])}], third_rule, venue, 2)
	LeagueInterest.note_install()
	FixtureScheduler.settle(season.save)


static func _round_ties(cid: String, stage: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? ORDER BY tie_index;",
		[cid, stage])
