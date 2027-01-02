class_name LeagueAfcPrize
extends RefCounted


const KEY := "afc"
const REACH := ["R16", "QF", "SF"]


static func rule(competition_id: String) -> Dictionary:
	var data: Variant = MarketPrize.rules().get(KEY, {})
	if not data is Dictionary:
		return {}
	var row: Variant = (data as Dictionary).get(competition_id, {})
	return row if row is Dictionary else {}


static func amount(competition_id: String, payment: String) -> int:
	var table := rule(competition_id)
	if REACH.has(payment):
		var knockout: Variant = table.get("knockout", {})
		return int((knockout as Dictionary).get(payment, 0)) if knockout is Dictionary else 0
	return int(table.get(payment, 0))


static func _pay(club_id: String, competition_id: String, payment: String, where: String,
		date: String) -> bool:
	return MarketPrize.pay(club_id, date, amount(competition_id, payment),
		MarketPrize.tag(competition_id, where), MarketPrize.season_index(competition_id))


static func fixture(competition_id: String, row: Dictionary, date: String) -> int:
	if str(row.get("status", "")) != "played":
		return 0
	var fixture_id := str(row.get("id", ""))
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	var stage := str(row.get("stage", ""))
	if stage == LeagueAfc.PRELIM:
		return 1 if _pay(away, competition_id, "prelim_travel", "travel:" + fixture_id, date) else 0
	if stage != LeagueAfc.table_stage(competition_id):
		return 0
	var hg := int(row.get("home_goals", 0))
	var ag := int(row.get("away_goals", 0))
	if hg == ag:
		return 0
	return 1 if _pay(home if hg > ag else away, competition_id, "win_bonus",
		"win:" + fixture_id, date) else 0


static func round_paid(competition_id: String, round_id: String, date: String) -> int:
	var posted := 0
	if round_id == LeagueAfc.table_stage(competition_id):
		for club in _stage_clubs(competition_id, round_id):
			if _pay(str(club), competition_id, "participation", "participation", date):
				posted += 1
		return posted
	if REACH.has(round_id):
		for club in _tie_clubs(competition_id, round_id):
			if _pay(str(club), competition_id, round_id, round_id, date):
				posted += 1
		return posted
	if round_id == LeagueAfc.FINAL and LeagueAfc.stage_complete(competition_id, round_id):
		var winner := LeagueTieStore.winner_of(competition_id, round_id)
		var runner := LeagueTieStore.runner_up_of(competition_id, round_id)
		if _pay(winner, competition_id, "champion", "champion", date):
			posted += 1
		if _pay(runner, competition_id, "runner_up", "runner_up", date):
			posted += 1
	return posted


static func settle(competition_id: String, date: String) -> int:
	var posted := 0
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id, home_goals, away_goals, stage, status "
			+ "FROM league_fixture WHERE competition_id = ? AND status = 'played' "
			+ "AND stage IN (?, ?);",
			[competition_id, LeagueAfc.PRELIM, LeagueAfc.table_stage(competition_id)]):
		posted += fixture(competition_id, row, date)
	for rid in LeagueAfc.round_ids(competition_id):
		if LeagueAfc.has_stage(competition_id, str(rid)):
			posted += round_paid(competition_id, str(rid), date)
	return posted


static func total(club_id: String, competition_id: String) -> int:
	return LeagueContinental.prize(club_id, competition_id)


static func _stage_clubs(competition_id: String, stage: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id AS c FROM league_fixture WHERE competition_id = ? AND stage = ? "
			+ "UNION SELECT away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "AND stage = ? ORDER BY c;", [competition_id, stage, competition_id, stage]):
		out.append(str(row["c"]))
	return out


static func _tie_clubs(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM cup_tie WHERE competition_id = ? "
			+ "AND round_id = ? ORDER BY tie_index;", [competition_id, round_id]):
		for key in ["home_club_id", "away_club_id"]:
			if not out.has(str(row[key])):
				out.append(str(row[key]))
	return out
