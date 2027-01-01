class_name MarketContracts
extends RefCounted


const TABLE := "player_contract"
const ACTIVE := "active"
const EXPIRED := "expired"
const RENEWED := "renewed"


static func bootstrap(save: LeagueSave, start_date: String = "") -> Dictionary:
	var state := MarketContractsRun.begin(save, start_date)
	while not MarketContractsRun.step(state, -1):
		pass
	return state["result"]


static func _squads_by_club() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, ovr, club_id FROM player WHERE 1" + PlayerRoster.senior()
			+ " ORDER BY club_id, id;"):
		var club_id := str(row.get("club_id", ""))
		if not out.has(club_id):
			out[club_id] = []
		(out[club_id] as Array).append(row)
	return out


static func review(save: LeagueSave, season_index: int, date: String,
		comps: Array = []) -> Dictionary:
	return MarketContractReview.run(save, season_index, date, comps)


static func decline_option(player_id: String) -> bool:
	if not available():
		return false
	return PLDatabase.execute(
		"UPDATE player_contract SET declined = 1 WHERE player_id = ? AND status = 'active';",
		[player_id])


static func exercise_option(player_id: String) -> bool:
	if not available():
		return false
	return PLDatabase.execute(
		"UPDATE player_contract SET option_years = MAX(option_years, 1) "
		+ "WHERE player_id = ? AND status = 'active';", [player_id])


static func rehome(player_id: String, club_id: String) -> int:
	if player_id == "" or club_id == "" or not available():
		return 0
	return BanScope.rehome_player(player_id, club_id)


static func active_of_player(player_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM player_contract WHERE player_id = ? AND status = 'active' "
		+ "ORDER BY start_date DESC LIMIT 1;", [player_id])


static func of_player(player_id: String) -> Dictionary:
	var row := active_of_player(player_id)
	if not row.is_empty():
		return row
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM player_contract WHERE player_id = ? "
		+ "ORDER BY end_date DESC, start_date DESC LIMIT 1;", [player_id])


static func active_by_player(club_id: String) -> Dictionary:
	if club_id == "" or not available():
		return {}
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT player_id, wage, end_date, start_date FROM player_contract "
			+ "WHERE club_id = ? AND status = 'active' "
			+ "ORDER BY player_id, start_date DESC;", [club_id]):
		var row: Dictionary = raw
		var player_id := str(row.get("player_id", ""))
		if not out.has(player_id):
			out[player_id] = row
	return out


static func active_count(club_id: String = "") -> int:
	if not available():
		return 0
	var sql := "SELECT COUNT(*) AS n FROM player_contract WHERE status = 'active';"
	var bindings: Array = []
	if club_id != "":
		sql = "SELECT COUNT(*) AS n FROM player_contract WHERE status = 'active' AND club_id = ?;"
		bindings = [club_id]
	return int(PLDatabase.row(sql, bindings).get("n", 0))


static func wage_bill(club_id: String) -> int:
	if not available():
		return 0
	return int(PLDatabase.row(
		"SELECT COALESCE(SUM(wage), 0) AS n FROM player_contract "
		+ "WHERE status = 'active' AND club_id = ?;", [club_id]).get("n", 0))


static func free_agents(limit: int = 40) -> Array:
	if not available():
		return []
	return PLDatabase.rows(
		"SELECT p.id, p.club_id, p.name, p.pos, p.ovr FROM player p "
		+ "WHERE 1" + PlayerRoster.senior()
		+ " AND NOT EXISTS (SELECT 1 FROM player_contract c "
		+ "WHERE c.player_id = p.id AND c.status = 'active') ORDER BY p.ovr DESC LIMIT ?;",
		[maxi(limit, 1)])


static func free_agent_count() -> int:
	if not available():
		return 0
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player p WHERE 1" + PlayerRoster.senior()
		+ " AND NOT EXISTS (SELECT 1 FROM player_contract c "
		+ "WHERE c.player_id = p.id AND c.status = 'active');").get("n", 0))


static func available() -> bool:
	return PLDatabase.table_exists("player_contract")


static func _insert_squad(club: Dictionary, squad: Array, wages: Dictionary, seed: int,
		start: String, potentials: Dictionary) -> int:
	var club_id := str(club.get("id", ""))
	var assoc_club := {"competition_id": str(club.get("competition_id", "")),
		"country": str(club.get("country", ""))}
	var marks: Array = []
	var values: Array = []
	var years_min := maxi(MarketRules.count("contract", "years_min", 1), 1)
	var years_span := maxi(MarketRules.count("contract", "years_max", 4) - years_min + 1, 1)
	var option_share := MarketRules.number("contract", "option_share", 0.34)
	var ends := {}
	for years in range(years_min, years_min + years_span):
		ends[years] = FixtureCalendar.add_days(FixtureCalendar.add_years(start, years), -1)
	for player in squad:
		var id := str(player["id"])
		var wage := int(wages.get(id, 0))
		var years := years_min + MarketSeed.mix(seed, id, 0) % years_span
		years = clampi(years, years_min, years_min + years_span - 1)
		var option := 1 if MarketSeed.unit(seed, id, 1) < option_share else 0
		var end := str(ends[years])
		var ovr := int(player.get("ovr", 0))
		var facts := {"id": id, "pos": str(player.get("pos", player.get("role", ""))),
			"role": str(player.get("role", "")), "ovr": ovr,
			"age": int(player.get("age", 0))}
		var potential := MarketClauses.resolve_potential(ovr, int(potentials.get(id, 0)),
			player.get("extras", null))
		var clause := MarketClauses.price(facts, assoc_club, start, end, seed, potential)
		marks.append("(?, ?, 0, ?, ?, ?, 0, 0, ?, ?, 'active', '', 0)")
		values.append_array([id, club_id, start, end, wage, clause, option])
	if marks.is_empty():
		return 0
	PLDatabase.execute(
		"INSERT INTO player_contract (player_id, club_id, season_index, start_date, end_date, "
		+ "wage, signing_bonus, agent_fee, release_clause, option_years, status, deal_id, declined) "
		+ "VALUES " + ", ".join(PackedStringArray(marks)) + ";", values)
	return squad.size()
