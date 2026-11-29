class_name WikiTeamWars
extends RefCounted


static func blocks(club_id: String) -> Array:
	if not MarketWars.available() or club_id == "":
		return []
	var rows: Array = []
	for row in PLDatabase.rows(
			"SELECT w.* FROM market_war w WHERE w.state = 'open' AND "
			+ "(w.from_club_id = ? OR EXISTS (SELECT 1 FROM market_bid b WHERE b.war_id = w.id "
			+ "AND b.buyer_id = ? AND b.state = 'active')) ORDER BY w.closes_on, w.id;",
			[club_id, club_id]):
		var war: Dictionary = row
		var seller := str(war.get("from_club_id", "")) == club_id
		var bidders := MarketWars.bids(str(war.get("id", "")), true)
		rows.append({"cells": [
			"seller" if seller else "buyer",
			str(WikiModel.repo().player(str(war.get("player_id", ""))).get("name", "")),
			str(bidders.size()),
			str(war.get("closes_on", "")),
		]})
	if rows.is_empty():
		return []
	return [
		{"k": "section", "text": "LIVE INTEREST"},
		{"k": "table", "cols": ["SIDE", "PLAYER", "BIDS", "CLOSES"],
			"widths": [0.18, 0.44, 0.16, 0.22], "text_cols": [0, 1, 2, 3], "rows": rows},
	]
