class_name NewsIngestMarket
extends RefCounted


static func from_market(season_index: int, kind: String, market_key: String,
		extra: Dictionary = {}) -> int:
	if NewsIngest.quiet or not NewsStore.available():
		return 0
	var row := PLDatabase.row(
		"SELECT * FROM market_news WHERE dedupe_key = ?;", [market_key])
	if row.is_empty():
		return 0
	var date := str(row.get("date", ""))
	if kind == "promoted":
		return NewsIngestPeople.from_promoted(str(row.get("player_id", "")),
			str(row.get("club_id", "")), date)
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, str(row.get("player_id", "")))
	var from_id := str(row.get("from_club_id", ""))
	var to_id := str(row.get("to_club_id", ""))
	var club_id := str(row.get("club_id", ""))
	NewsIngestFacts.club(facts, "club_", club_id)
	NewsIngestFacts.club(facts, "from_club_", from_id)
	NewsIngestFacts.club(facts, "to_club_", to_id)
	if to_id != "" and to_id != club_id:
		NewsIngestFacts.club(facts, "other_club_", to_id)
	elif from_id != "" and from_id != club_id:
		NewsIngestFacts.club(facts, "other_club_", from_id)
	facts["deal_id"] = str(row.get("deal_id", ""))
	facts["war_id"] = str(row.get("war_id", ""))
	_terms(facts, extra)
	_reason(facts, kind, extra)
	var saga := ""
	var war_id := str(facts.get("war_id", ""))
	var deal_id := str(facts.get("deal_id", ""))
	if war_id != "":
		saga = "war|" + war_id
	elif deal_id != "":
		saga = "deal|" + deal_id
	var ref_kind := ""
	var ref_id := ""
	if war_id != "":
		ref_kind = "war"
		ref_id = war_id
	elif deal_id != "":
		ref_kind = "deal"
		ref_id = deal_id
	elif club_id != "":
		ref_kind = "club"
		ref_id = club_id
	NewsIngestFacts.seal(facts, "transfers", kind, date)
	return NewsStore.ingest({"category": "transfers", "kind": kind, "date": date,
		"dedupe": "market|" + market_key, "facts": facts, "saga_key": saga,
		"ref_kind": ref_kind, "ref_id": ref_id, "visual_kind": "transfer",
		"season_index": season_index})


static func _terms(facts: Dictionary, extra: Dictionary) -> void:
	var deal_id := str(facts.get("deal_id", ""))
	if deal_id != "":
		var deal := PLDatabase.row("SELECT * FROM deal WHERE id = ?;", [deal_id])
		if not deal.is_empty():
			facts["fee"] = int(deal.get("fee", 0))
			facts["wage"] = int(deal.get("wage", 0))
			facts["years"] = int(deal.get("years", 0))
			facts["state"] = str(deal.get("state", ""))
			facts["reason_code"] = str(deal.get("reason", ""))
			if str(facts.get("war_id", "")) == "":
				facts["war_id"] = str(deal.get("war_id", ""))
			if str(facts.get("player_id", "")) == "":
				NewsIngestFacts.player(facts, str(deal.get("player_id", "")))
			if str(facts.get("from_club_id", "")) == "":
				NewsIngestFacts.club(facts, "from_club_", str(deal.get("from_club_id", "")))
			if str(facts.get("to_club_id", "")) == "":
				NewsIngestFacts.club(facts, "to_club_", str(deal.get("to_club_id", "")))
	var war_id := str(facts.get("war_id", ""))
	if war_id != "":
		var war := PLDatabase.row("SELECT * FROM market_war WHERE id = ?;", [war_id])
		if not war.is_empty():
			facts["ask"] = int(war.get("ask", 0))
			if str(facts.get("state", "")) == "":
				facts["state"] = str(war.get("state", ""))
			if str(facts.get("player_id", "")) == "":
				NewsIngestFacts.player(facts, str(war.get("player_id", "")))
			if str(facts.get("from_club_id", "")) == "":
				NewsIngestFacts.club(facts, "from_club_",
					str(war.get("from_club_id", "")))
		var bid := PLDatabase.row(
			"SELECT fee FROM market_bid WHERE war_id = ? ORDER BY fee DESC, id LIMIT 1;",
			[war_id])
		facts["bid"] = int(bid.get("fee", 0))
	if extra.has("points"):
		facts["points"] = int(extra.get("points", 0))
	if extra.has("detail"):
		facts["detail"] = str(extra.get("detail", ""))


static func _reason(facts: Dictionary, kind: String, extra: Dictionary) -> void:
	var code := str(extra.get("reason_code", facts.get("reason_code", "")))
	if code != "":
		facts["reason_code"] = code
		facts["reason_text"] = LeagueInterestNewsCopy.humanize_registration(code) \
			if kind == "unregistered" else LeagueInterestNewsCopy.short_reason(code)
	var detail := str(facts.get("detail", ""))
	if detail != "" and str(facts.get("detail_text", "")) == "":
		facts["detail_text"] = LeagueInterestNewsCopy.humanize_registration(detail) \
			if kind == "unregistered" else LeagueInterestNewsCopy.short_reason(detail)
