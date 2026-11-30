class_name LeagueCupTie
extends RefCounted


static func simulate(season: LeagueSeason, fixture: Dictionary) -> Dictionary:
	var where := context(season, fixture)
	if where.is_empty():
		return {}
	var rule: Dictionary = where["rule"]
	var seed: int = where["seed"]
	var home: String = where["home"]
	var away: String = where["away"]
	var leg: int = where["leg"]
	var score := PoissonModel.new(seed, home, away).sample()
	var decided := decision(seed, rule, leg, where, leg_score(where, score))
	_store(where, decided)
	var extra: Vector2i = decided["extra"]
	return {
		"score": score + to_fixture(where, extra), "extra": to_fixture(where, extra),
		"pens": decided["pens"], "extra_time": decided["extra_time"],
		"winner": decided["winner"],
	}


static func record_engine(season: LeagueSeason, fixture: Dictionary,
		home_goals: int, away_goals: int) -> Dictionary:
	var where := context(season, fixture)
	if where.is_empty():
		return {}
	var decided := decision(where["seed"], where["rule"], where["leg"], where,
		leg_score(where, Vector2i(home_goals, away_goals)))
	_store(where, decided)
	return {"pens": decided["pens"], "extra_time": decided["extra_time"],
		"winner": decided["winner"], "extra": to_fixture(where, decided["extra"])}


static func record_engine_result(season: LeagueSeason, fixture: Dictionary,
		total: Vector2i, extra_time: bool, pens: Vector2i, winner: String) -> Dictionary:
	var where := context(season, fixture)
	if where.is_empty():
		return {}
	var tie_pens := _tie_pens(where, pens)
	var aggregate := _plus(where, leg_score(where, total))
	var resolved := winner
	if resolved == "" and aggregate.x != aggregate.y:
		resolved = str(where["tie"].get("home_club_id", "")) if aggregate.x > aggregate.y \
			else str(where["tie"].get("away_club_id", ""))
	var decided := {
		"extra": Vector2i.ZERO, "extra_time": extra_time, "pens": tie_pens,
		"winner": resolved, "aggregate": aggregate,
	}
	_store(where, decided)
	return {"pens": tie_pens, "extra_time": extra_time, "winner": resolved,
		"extra": Vector2i.ZERO}


static func _tie_pens(where: Dictionary, fixture_pens: Vector2i) -> Vector2i:
	if fixture_pens.x < 0:
		return fixture_pens
	if str(where["home"]) == str(where["tie"].get("home_club_id", "")):
		return fixture_pens
	return Vector2i(fixture_pens.y, fixture_pens.x)


static func context(season: LeagueSeason, fixture: Dictionary) -> Dictionary:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie_index := _tie_index(str(fixture.get("id", "")))
	var tie := one(competition_id, round_id, tie_index)
	if tie.is_empty():
		return {}
	return {
		"competition_id": competition_id, "round_id": round_id, "tie_index": tie_index,
		"tie": tie, "rule": LeagueCup.round_rule(competition_id, round_id),
		"seed": LeagueSeasonSim.seed_for(season, str(fixture.get("id", ""))),
		"home": str(fixture.get("home_club_id", "")),
		"away": str(fixture.get("away_club_id", "")),
		"leg": int(fixture.get("leg", 1)),
		"fixture_id": str(fixture.get("id", "")),
	}


static func decision(seed: int, rule: Dictionary, leg: int, where: Dictionary,
		leg_goals: Vector2i) -> Dictionary:
	var tie_home := str(where["tie"].get("home_club_id", ""))
	var tie_away := str(where["tie"].get("away_club_id", ""))
	return LeagueTieDecider.settle(seed, rule, leg, tie_home, tie_away, _plus(where, leg_goals))


static func leg_score(where: Dictionary, fixture_goals: Vector2i) -> Vector2i:
	if str(where["home"]) == str(where["tie"].get("home_club_id", "")):
		return fixture_goals
	return Vector2i(fixture_goals.y, fixture_goals.x)


static func to_fixture(where: Dictionary, tie_goals: Vector2i) -> Vector2i:
	return leg_score(where, tie_goals)


static func _plus(where: Dictionary, tie_leg: Vector2i) -> Vector2i:
	var tie: Dictionary = where["tie"]
	return Vector2i(int(tie.get("home_goals", 0)) + tie_leg.x,
		int(tie.get("away_goals", 0)) + tie_leg.y)


static func _store(where: Dictionary, decided: Dictionary) -> void:
	var pens: Vector2i = decided["pens"]
	var aggregate: Vector2i = decided["aggregate"]
	var extra_on: int = 1 if bool(decided["extra_time"]) else 0
	PLDatabase.execute(
		"UPDATE cup_tie SET home_goals = ?, away_goals = ?, winner_club_id = ?, "
		+ "pens_home = ?, pens_away = ?, extra_time = ? WHERE competition_id = ? "
		+ "AND round_id = ? AND tie_index = ?;",
		[aggregate.x, aggregate.y, str(decided["winner"]), pens.x, pens.y, extra_on,
		 str(where["competition_id"]), str(where["round_id"]), int(where["tie_index"])])
	var fixture_id := str(where.get("fixture_id", ""))
	if fixture_id != "":
		var fixture_pens := to_fixture(where, pens) if pens.x >= 0 else pens
		PLDatabase.execute(
			"UPDATE league_fixture SET extra_time = ?, tie_winner = ?, pens_home = ?, "
			+ "pens_away = ? WHERE id = ?;",
			[extra_on, str(decided["winner"]), fixture_pens.x, fixture_pens.y, fixture_id])


static func carry_for(fixture: Dictionary) -> Array:
	var competition_id := str(fixture.get("competition_id", ""))
	var round_id := str(fixture.get("stage", ""))
	var tie := one(competition_id, round_id, _tie_index(str(fixture.get("id", ""))))
	if tie.is_empty():
		return [0, 0]
	var home := str(fixture.get("home_club_id", ""))
	var prior_home := int(tie.get("home_goals", 0))
	var prior_away := int(tie.get("away_goals", 0))
	if home == str(tie.get("home_club_id", "")):
		return [prior_home, prior_away]
	return [prior_away, prior_home]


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
	for i in range(pairs.size()):
		var pair: Dictionary = pairs[i]
		var home := str(pair["home"])
		var away := str(pair["away"])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, "
			+ "home_club_id, away_club_id, winner_club_id, home_goals, away_goals, "
			+ "pens_home, pens_away, extra_time, season_index) "
			+ "VALUES (?, ?, ?, ?, ?, '', 0, 0, -1, -1, 0, ?);",
			[competition_id, round_id, i, home, away, season_index])
		for leg in range(1, legs + 1):
			_install_leg(competition_id, round_id, position, i, leg, home, away,
				first_date, second_date, id_prefix, season_index)
	FixturesConstraints.scan("fixtures")


static func _install_leg(competition_id: String, round_id: String, position: int,
		tie_index: int, leg: int, home: String, away: String, first_date: String,
		second_date: String, id_prefix: String, season_index: int = 0) -> void:
	var fixture_home := home if leg == 1 else away
	var fixture_away := away if leg == 1 else home
	var date := _leg_date(first_date, second_date, leg)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', 0, 0, ?, ?, ?);",
		["%s-%s-%s-%02d-%d" % [id_prefix, competition_id, round_id, tie_index, leg],
		 competition_id, position, date,
		 FixtureCalendar.KICKOFF_TIMES[(tie_index + leg) % FixtureCalendar.KICKOFF_TIMES.size()],
		 fixture_home, fixture_away, round_id, leg, season_index])


static func _leg_date(first_date: String, second_date: String, leg: int) -> String:
	if leg <= 1:
		return first_date
	if second_date != "":
		return second_date
	return FixtureCalendar.add_days(first_date, 7 * (leg - 1))


static func _tie_index(fixture_id: String) -> int:
	var parts := fixture_id.split("-")
	if parts.size() < 2:
		return -1
	return int(parts[parts.size() - 2])
