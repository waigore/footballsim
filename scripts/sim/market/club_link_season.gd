class_name ClubLinkSeason
extends RefCounted


const SOUTH_AMERICA := ["ARG", "BOL", "BRA", "CHI", "COL", "ECU", "PAR", "PER", "URU", "VEN"]


static func rollover(save: LeagueSave, season_index: int, date: String) -> Dictionary:
	if save == null or not ClubLinks.available() or date == "":
		return {"ok": false, "ended": 0, "formed": 0, "paid": 0}
	var ended := renew(date)
	var formed := form(save, date)
	var paid := pay_retainers(season_index, date)
	return {"ok": true, "ended": ended, "formed": formed, "paid": paid}


static func paid(parent: String, feeder: String, season_index: int) -> bool:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = ? AND club_id = ? "
		+ "AND counterparty = ? AND season_index = ?;",
		[MarketFinance.KIND_AFFILIATION, parent, feeder, season_index]).get("n", 0)) > 0


static func pay_retainers(season_index: int, date: String) -> int:
	var posted := 0
	for row in ClubLinks.active():
		var link: Dictionary = row
		var fee := int(link.get("annual_fee", 0))
		if str(link.get("kind", "")) != ClubLinks.AFFILIATION or fee <= 0:
			continue
		var parent := str(link.get("parent_club_id", ""))
		var feeder := str(link.get("feeder_club_id", ""))
		if paid(parent, feeder, season_index) or MarketFinance.club(parent).is_empty() \
				or MarketFinance.club(feeder).is_empty():
			continue
		PLDatabase.transaction("BEGIN TRANSACTION;")
		MarketFinance.post_in_season(parent, date, season_index, MarketFinance.KIND_AFFILIATION,
			-fee, feeder)
		MarketFinance.post_in_season(feeder, date, season_index, MarketFinance.KIND_AFFILIATION,
			fee, parent)
		PLDatabase.transaction("COMMIT;")
		posted += 1
	return posted


static func renew(date: String) -> int:
	var ended := 0
	for row in ClubLinks.active():
		var link: Dictionary = row
		if str(link.get("kind", "")) != ClubLinks.AFFILIATION or str(link.get("origin", "")) == "god":
			continue
		var parent := str(link.get("parent_club_id", ""))
		if MarketFinance.club(parent).is_empty():
			continue
		if MarketFinance.cash(parent) >= int(link.get("annual_fee", 0)):
			continue
		if bool(ClubLinks.end(str(link.get("id", "")), date).get("ok", false)):
			ended += 1
	return ended


static func form(save: LeagueSave, date: String) -> int:
	var quota := MarketRules.count("feeder", "ai_new_per_season", 0)
	if quota <= 0:
		return 0
	var parents := _candidates(save, false)
	var feeders := _candidates(save, true)
	var formed := 0
	for parent in parents:
		if formed >= quota or feeders.is_empty():
			break
		var feeder := str(feeders.pop_front())
		var out := ClubLinks.forge(str(parent), feeder, ClubLinks.PACT, {}, date, "ai")
		if bool(out.get("ok", false)):
			formed += 1
	return formed


static func _candidates(save: LeagueSave, south: bool) -> Array:
	var minimum := MarketRules.count("feeder", "ai_min_reputation", 60)
	var linked := {}
	for row in ClubLinks.active():
		linked[str(row.get("parent_club_id", ""))] = true
		linked[str(row.get("feeder_club_id", ""))] = true
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT c.id, c.country, c.competition_id, f.reputation FROM club c "
			+ "JOIN club_finance f ON f.club_id = c.id WHERE c.stub = 0 "
			+ "ORDER BY f.reputation DESC, c.id;"):
		var club_id := str(row.get("id", ""))
		if linked.has(club_id) or not save.actives.has(str(row.get("competition_id", ""))):
			continue
		if SOUTH_AMERICA.has(str(row.get("country", ""))) != south:
			continue
		if not south and int(row.get("reputation", 0)) < minimum:
			continue
		out.append(club_id)
	return out
