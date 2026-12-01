class_name LeagueCupTie
extends RefCounted


static func simulate(season: LeagueSeason, fixture: Dictionary) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := _tie_index(str(fixture.get("id", "")))
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	var rule := LeagueCup.round_rule(competition_id, round_id)
	var seed := LeagueSeasonSim.seed_for(season, str(fixture.get("id", "")))
	var home := str(fixture.get("home_club_id", ""))
	var away := str(fixture.get("away_club_id", ""))
	var score := _model(competition_id, round_id, seed, home, away).sample()
	var goals_home := int(tie.get("home_goals", 0))
	var goals_away := int(tie.get("away_goals", 0))
	if home == str(tie.get("home_club_id", "")):
		goals_home += score.x
		goals_away += score.y
	else:
		goals_home += score.y
		goals_away += score.x
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := false
	var extra := Vector2i.ZERO
	var pens := Vector2i(-1, -1)
	var winner := ""
	if last:
		if goals_home == goals_away and bool(rule.get("extra_time", true)):
			var et := _extra(seed + 4177, home, away, competition_id, round_id)
			score += et
			extra = et
			if home == str(tie.get("home_club_id", "")):
				goals_home += et.x
				goals_away += et.y
			else:
				goals_home += et.y
				goals_away += et.x
			extra_time = true
		if goals_home == goals_away:
			var tie_home := str(tie.get("home_club_id", ""))
			var tie_away := str(tie.get("away_club_id", ""))
			pens = LeagueShootout.settle(seed + 7717, tie_home, tie_away)
			winner = tie_home if pens.x > pens.y else tie_away
		else:
			winner = str(tie.get("home_club_id", "")) if goals_home > goals_away \
				else str(tie.get("away_club_id", ""))
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, pens.x, pens.y, 1 if extra_time else 0,
		 competition_id, round_id, tie_index])
	return {
		"score": score, "extra": extra, "pens": pens, "extra_time": extra_time,
		"winner": winner,
	}


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		engine: MatchEngine) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := tie_index_of(str(fixture.get("id", "")))
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	var rule := LeagueCup.round_rule(competition_id, round_id)
	var home := str(fixture.get("home_club_id", ""))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var goals_home := int(tie.get("home_goals", 0))
	var goals_away := int(tie.get("away_goals", 0))
	var leg_home := int(engine.score[0])
	var leg_away := int(engine.score[1])
	if home == tie_home:
		goals_home += leg_home
		goals_away += leg_away
	else:
		goals_home += leg_away
		goals_away += leg_home
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := engine.extra_time_played()
	var pens := engine.shootout_pens()
	if pens.x >= 0 and home != tie_home:
		pens = Vector2i(pens.y, pens.x)
	var winner := ""
	if last:
		if goals_home == goals_away:
			winner = engine.winner_club()
			if winner != tie_home and winner != tie_away:
				winner = ""
			if winner == "" and pens.x >= 0:
				winner = LeagueShootout.winner_of(pens, tie_home, tie_away)
		else:
			winner = tie_home if goals_home > goals_away else tie_away
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, pens.x, pens.y, 1 if extra_time else 0,
		 competition_id, round_id, tie_index])
	return {
		"pens": pens, "extra_time": extra_time, "winner": winner,
		"extra": engine.extra_time_goals(),
	}


static func record_auto(season: LeagueSeason, fixture: Dictionary,
		home_goals: int, away_goals: int) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := tie_index_of(str(fixture.get("id", "")))
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	var rule := LeagueCup.round_rule(competition_id, round_id)
	var seed := LeagueSeasonSim.seed_for(season, str(fixture.get("id", "")))
	var home := str(fixture.get("home_club_id", ""))
	var tie_home := str(tie.get("home_club_id", ""))
	var tie_away := str(tie.get("away_club_id", ""))
	var goals_home := int(tie.get("home_goals", 0))
	var goals_away := int(tie.get("away_goals", 0))
	if home == tie_home:
		goals_home += home_goals
		goals_away += away_goals
	else:
		goals_home += away_goals
		goals_away += home_goals
	var last := int(fixture.get("leg", 1)) >= int(rule.get("legs", 1))
	var extra_time := false
	var pens := Vector2i(-1, -1)
	if last and goals_home == goals_away and bool(rule.get("extra_time", true)):
		var et := _extra(seed + 4177, home, str(fixture.get("away_club_id", "")),
			competition_id, round_id)
		if home == tie_home:
			goals_home += et.x
			goals_away += et.y
		else:
			goals_home += et.y
			goals_away += et.x
		extra_time = true
	if last and goals_home == goals_away:
		pens = LeagueShootout.settle(seed + 7717, tie_home, tie_away)
	var winner := ""
	if last:
		if goals_home == goals_away:
			winner = LeagueShootout.winner_of(pens, tie_home, tie_away)
		else:
			winner = tie_home if goals_home > goals_away else tie_away
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[goals_home, goals_away, winner, pens.x, pens.y, 1 if extra_time else 0,
		 competition_id, round_id, tie_index])
	return {"pens": pens, "extra_time": extra_time, "winner": winner}


static func one(competition_id: String, round_id: String, tie_index: int) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? AND tie_index = ?;",
		[competition_id, round_id, tie_index])


static func winner_of(competition_id: String, round_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '' ORDER BY tie_index DESC LIMIT 1;",
		[competition_id, round_id])
	return str(row.get("winner_club_id", ""))


static func runner_up_of(competition_id: String, round_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT home_club_id, away_club_id, winner_club_id FROM cup_tie "
		+ "WHERE competition_id = ? AND round_id = ? LIMIT 1;",
		[competition_id, round_id])
	if row.is_empty():
		return ""
	var winner := str(row.get("winner_club_id", ""))
	if winner == "" or winner == str(row.get("home_club_id", "")):
		return str(row.get("away_club_id", ""))
	return str(row.get("home_club_id", ""))


static func winners(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT winner_club_id FROM cup_tie WHERE competition_id = ? AND round_id = ? "
			+ "AND winner_club_id <> '' ORDER BY tie_index;", [competition_id, round_id]):
		out.append(str(row["winner_club_id"]))
	return out


static func install_round(competition_id: String, round_id: String, position: int,
		pairs: Array, rule: Dictionary, id_prefix: String, season_index: int = 0) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, status, "
		+ "season_index) VALUES (?, ?, ?, 'open', ?);",
		[competition_id, round_id, position, season_index])
	var first_date := str(rule.get("date", ""))
	var second_date := str(rule.get("second_leg", ""))
	var legs := int(rule.get("legs", 1))
	var venue := str(rule.get("venue", "")) if str(rule.get("host", "draw")) == "neutral" else ""
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
			+ "home_club_id, away_club_id, winner_club_id, home_goals, away_goals, "
			+ "pens_home, pens_away, extra_time, venue, season_index) "
			+ "VALUES (?, ?, ?, ?, ?, '', 0, 0, -1, -1, 0, ?, ?);",
			[competition_id, round_id, i, home, away, venue, season_index])
		for leg in range(1, legs + 1):
			_install_leg(competition_id, round_id, position, i, leg, home, away,
				first_date, second_date, id_prefix, venue, season_index)
	LeagueInterest.note_install()
	LeagueInterest.resync()
	FixturesConstraints.scan("fixtures")


static func _install_leg(competition_id: String, round_id: String, position: int,
		tie_index: int, leg: int, home: String, away: String, first_date: String,
		second_date: String, id_prefix: String, venue: String = "",
		season_index: int = 0) -> void:
	var fixture_home := home if leg == 1 else away
	var fixture_away := away if leg == 1 else home
	var date := _leg_date(first_date, second_date, leg)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index, venue) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', 0, 0, ?, ?, ?, ?);",
		["%s-%s-%s-%02d-%d" % [id_prefix, competition_id, round_id, tie_index, leg],
		 competition_id, position, date,
		 FixtureCalendar.KICKOFF_TIMES[(tie_index + leg) % FixtureCalendar.KICKOFF_TIMES.size()],
		 fixture_home, fixture_away, round_id, leg, season_index, venue])


static func _leg_date(first_date: String, second_date: String, leg: int) -> String:
	if leg <= 1:
		return first_date
	if second_date != "":
		return second_date
	return FixtureCalendar.add_days(first_date, 7 * (leg - 1))


static func _tie_index(fixture_id: String) -> int:
	return tie_index_of(fixture_id)


static func tie_index_of(fixture_id: String) -> int:
	var parts := fixture_id.split("-")
	if parts.size() < 2:
		return -1
	return int(parts[parts.size() - 2])


static func aggregate_level(competition_id: String, round_id: String, tie_index: int) -> bool:
	if competition_id == "" or round_id == "" or tie_index < 0:
		return true
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return true
	return int(tie.get("home_goals", 0)) == int(tie.get("away_goals", 0))


static func _extra(seed: int, home: String, away: String,
		competition_id: String = "", round_id: String = "") -> Vector2i:
	var goals := _model(competition_id, round_id, seed, home, away).expected_goals()
	return Vector2i(_poisson_draw(seed + 31, goals.x / 3.0),
		_poisson_draw(seed + 61, goals.y / 3.0))


static func _model(competition_id: String, round_id: String, seed: int, home: String,
		away: String) -> PoissonModel:
	var mods := neutral_modifiers(competition_id, round_id)
	return PoissonModel.new(seed, home, away, "clear", mods)


static func neutral_modifiers(competition_id: String, round_id: String) -> Dictionary:
	if competition_id == "" or round_id == "":
		return {}
	if not LeagueCup.is_neutral(competition_id, round_id):
		return {}
	return {"home": neutral_factor("home"), "away": neutral_factor("away")}


static func neutral_factor(side: String) -> float:
	var neutral := (PoissonModel.HOME_XG + PoissonModel.AWAY_XG) * 0.5
	if side == "home":
		return neutral / PoissonModel.HOME_XG
	return neutral / PoissonModel.AWAY_XG


static func _poisson_draw(seed: int, mean: float) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var u := rng.randf()
	var term := exp(-mean)
	var acc := term
	var k := 0
	while u > acc and k < 8:
		k += 1
		term *= mean / float(k)
		acc += term
	return k
