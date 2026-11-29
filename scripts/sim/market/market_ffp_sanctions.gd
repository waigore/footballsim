class_name MarketFFPSanctions
extends RefCounted


static func book(club_id: String, competition_id: String, points: int, reason: String,
		date: String, season: int = -1) -> bool:
	if club_id == "" or competition_id == "" or points <= 0:
		return false
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO season_penalty (club_id, competition_id, season_index, points, "
		+ "reason, booked_on, applied) VALUES (?, ?, ?, ?, ?, ?, 0);",
		[club_id, competition_id, index, points, reason, date])


static func book_breach(club_id: String, competition_id: String, date: String,
		season: int = -1) -> bool:
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	if not MarketFFPMeasure.sanctioned(club_id, index):
		return false
	return book(club_id, competition_id, MarketFFPMeasure.deduction_points(), MarketFFP.BREACH,
		date, index + 1)


static func pending(club_id: String, competition_id: String, season: int = -1) -> Dictionary:
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	return PLDatabase.row(
		"SELECT * FROM season_penalty WHERE club_id = ? AND competition_id = ? "
		+ "AND season_index = ? AND applied = 0;", [club_id, competition_id, index])


static func apply_at_table_start(competition_id: String, season: int = -1) -> int:
	if competition_id == "":
		return 0
	var index := season
	if index < 0:
		index = MarketFFPMeasure.season_index()
	var applied := 0
	for row in PLDatabase.rows(
			"SELECT * FROM season_penalty WHERE competition_id = ? AND season_index = ? "
			+ "AND applied = 0 ORDER BY club_id;", [competition_id, index]):
		PLDatabase.execute(
			"UPDATE season_penalty SET applied = 1 WHERE club_id = ? AND competition_id = ? "
			+ "AND season_index = ?;", [str(row["club_id"]), competition_id, index])
		applied += 1
	return applied


static func apply_all(save: LeagueSave) -> int:
	if save == null:
		return 0
	var total := 0
	for competition_id in save.actives:
		if not MarketEligibility.is_domestic(str(competition_id)):
			continue
		total += apply_at_table_start(str(competition_id), save.season_index())
	return total


static func tick(save: LeagueSave, date: String) -> Dictionary:
	if save == null:
		return {"embargoed": 0, "booked": 0}
	var index := save.season_index()
	if MarketFFPMeasure.monitored(index):
		return {"embargoed": 0, "booked": 0, "monitored": true}
	var embargoed_count := 0
	var booked := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in save.actives:
		if not MarketEligibility.is_domestic(str(competition_id)):
			continue
		for row in PLDatabase.rows(
				"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
				[str(competition_id)]):
			var club_id := str(row["id"])
			if not MarketFFPMeasure.sanctioned(club_id, index):
				continue
			embargoed_count += 1
			if book_breach(club_id, str(competition_id), date, index):
				booked += 1
	PLDatabase.transaction("COMMIT;")
	return {"embargoed": embargoed_count, "booked": booked}
