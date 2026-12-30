class_name WikiTeamWars
extends RefCounted


static func blocks(club_id: String) -> Array:
	if not MarketWars.available() or club_id == "":
		return []
	var rows: Array = []
	for row in MarketWars.open_for_club(club_id):
		var war: Dictionary = row
		var seller := str(war.get("from_club_id", "")) == club_id
		var bidders := MarketWars.bids(str(war.get("id", "")), true)
		var side_text := "seller" if seller else "buyer"
		var player_text := str(WikiModel.repo().player(str(war.get("player_id", ""))).get("name", ""))
		var closes_text := str(war.get("closes_on", ""))
		rows.append({"cells": [
			side_text, player_text, str(bidders.size()), closes_text,
		], "sort_keys": [side_text, player_text, bidders.size(), closes_text]})
	if rows.is_empty():
		return []
	return [
		{"k": "section", "text": "LIVE INTEREST"},
		{"k": "table", "table_id": "team.wars", "cols": ["SIDE", "PLAYER", "BIDS", "CLOSES"],
			"col_ids": ["side", "player", "bids", "closes"],
			"sortable": [true, true, true, true], "sort_dirs": {"closes": "asc"},
			"widths": [0.18, 0.44, 0.16, 0.22], "text_cols": [0, 1, 2, 3], "rows": rows},
	]
