class_name ClubLinkSeason
extends RefCounted


static func rollover(save: LeagueSave, season_index: int, date: String) -> Dictionary:
	if save == null or not ClubLinks.available() or date == "":
		return {"ok": false, "ended": 0, "formed": 0, "paid": 0}
	var ended := renew(date)
	var formed := form(save, season_index, date)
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
	if date == "" or not ClubLinks.available():
		return 0
	var config := ClubLinkPool.cfg()
	var ai_links: Array = []
	var ids: Array = []
	for row in ClubLinks.active():
		var link: Dictionary = row
		if str(link.get("origin", "")) != "ai":
			continue
		ai_links.append(link)
		ids.append(str(link.get("parent_club_id", "")))
		ids.append(str(link.get("feeder_club_id", "")))
	if ai_links.is_empty():
		return 0
	var found := ClubLinkPool.contexts(ids, LeagueSave.current)
	var ended := 0
	for raw in ai_links:
		var link: Dictionary = raw
		var parent_id := str(link.get("parent_club_id", ""))
		var feeder_id := str(link.get("feeder_club_id", ""))
		var parent: Dictionary = found.get(parent_id, {})
		var feeder: Dictionary = found.get(feeder_id, {})
		if not _lapsed(link, parent, feeder, config):
			continue
		if not bool(ClubLinks.end(str(link.get("id", "")), date).get("ok", false)):
			continue
		MarketNewsWrite.club_link(ClubLinkPool.news_kind(str(link.get("kind", "")), false),
			parent_id, feeder_id, date)
		ended += 1
	return ended


static func _lapsed(link: Dictionary, parent: Dictionary, feeder: Dictionary,
		config: Dictionary) -> bool:
	if parent.is_empty() or feeder.is_empty():
		return true
	if str(parent.get("competition_id", "")) == str(feeder.get("competition_id", "")):
		return true
	var parent_tier := int(parent.get("tier", -1))
	var feeder_tier := int(feeder.get("tier", -1))
	if str(parent.get("country", "")) == str(feeder.get("country", "")) \
			and parent_tier >= 0 and feeder_tier >= 0 and parent_tier >= feeder_tier:
		return true
	var gap := int(parent.get("reputation", 0)) - int(feeder.get("reputation", 0))
	if gap < int(config.get("min_gap", 12)):
		return true
	if str(link.get("kind", "")) == ClubLinks.AFFILIATION \
			and int(link.get("annual_fee", 0)) > 0 \
			and int(parent.get("cash", 0)) < int(link.get("annual_fee", 0)):
		return true
	return false


static func form(save: LeagueSave, season_index: int, date: String) -> int:
	return ClubLinkAi.form(save, season_index, date)
