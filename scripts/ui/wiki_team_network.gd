class_name WikiTeamNetwork
extends RefCounted


const FLOW_SEASONS := 3
const EMPTY_NOTE := "This club has no active club links yet. Clubs form affiliations and scouting pacts on their own at season rollover."


static func blocks(club_id: String) -> Array:
	if club_id == "" or not ClubLinks.available():
		return []
	var links := ClubLinks.for_club(club_id)
	var others: Array = [club_id]
	for link in links:
		others.append(partner_of(link, club_id))
	var names := ClubLinkFlows.clubs(others)
	var out: Array = [{"k": "section", "text": "NETWORK  ·  ACTIVE LINKS (%d)" % links.size()}]
	if links.is_empty():
		out.append({"k": "note", "text": EMPTY_NOTE})
	else:
		out.append(_links_table(links, club_id, names))
	out.append_array(_flow_blocks(club_id, links))
	return out


static func partner_of(link: Dictionary, club_id: String) -> String:
	var feeder := str(link.get("feeder_club_id", ""))
	return str(link.get("parent_club_id", "")) if feeder == club_id else feeder


static func role(link: Dictionary, club_id: String) -> String:
	return ClubLinkFlows.role_label(link, club_id)


static func terms(link: Dictionary) -> String:
	return ClubLinkFlows.terms_text(link)


static func _links_table(links: Array, club_id: String, names: Dictionary) -> Dictionary:
	var rows: Array = []
	for link in links:
		var other := partner_of(link, club_id)
		var role_text := role(link, club_id)
		var club_text := str((names.get(other, {}) as Dictionary).get("name", other)).to_upper()
		var kind_text := ClubLinkFlows.kind_label(str(link.get("kind", "")))
		var terms_text := terms(link)
		rows.append({"cells": [role_text, club_text, kind_text, terms_text],
			"sort_keys": [role_text, club_text, kind_text, terms_text],
			"target": {"page": WikiModel.TEAM, "id": other}})
	return {"k": "table", "table_id": "team.network",
		"cols": ["ROLE", "CLUB", "KIND", "TERMS"],
		"col_ids": ["role", "club", "kind", "terms"],
		"sortable": [true, true, true, true],
		"widths": [0.13, 0.27, 0.18, 0.42], "text_cols": [0, 1, 2, 3], "rows": rows}


static func _flow_blocks(club_id: String, links: Array) -> Array:
	var since := 0
	if LeagueSave.current != null:
		since = maxi(LeagueSave.current.season_index() - FLOW_SEASONS + 1, 0)
	var moves := ClubLinkFlows.club_moves_for(club_id, links, since)
	if moves.is_empty():
		return []
	var rows: Array = []
	for move in moves:
		var player_text := str(move.get("player_name", "")).to_upper()
		var move_text := flow_line(move, club_id)
		var fee_text := flow_fee(move)
		var partner := str(move.get("to_name", "")) \
			if str(move.get("from_club_id", "")) == club_id \
			else str(move.get("from_name", ""))
		var fee_key: Variant = null
		if str(move.get("kind", "")) != MarketDeals.LOAN and move.get("fee") != null:
			fee_key = int(move.get("fee", 0))
		rows.append({"cells": [player_text, move_text, fee_text],
			"sort_keys": [player_text, partner, fee_key],
			"target": {"page": WikiModel.PLAYER, "id": str(move.get("player_id", ""))}})
	return [
		{"k": "section", "text": "PIPELINE FLOW  ·  LAST %d SEASONS" % FLOW_SEASONS},
		{"k": "table", "table_id": "team.pipeline",
			"cols": ["PLAYER", "MOVE", "FEE"], "col_ids": ["player", "move", "fee"],
			"sortable": [true, true, true], "widths": [0.34, 0.40, 0.26],
			"text_cols": [0, 1, 2], "rows": rows},
	]


static func flow_line(move: Dictionary, club_id: String) -> String:
	if str(move.get("from_club_id", "")) == club_id:
		return "→ %s" % str(move.get("to_name", "")).to_upper()
	return "← %s" % str(move.get("from_name", "")).to_upper()


static func flow_fee(move: Dictionary) -> String:
	if str(move.get("kind", "")) == MarketDeals.LOAN:
		return "LOAN"
	var text := MarketCurrency.format(int(move.get("fee", 0)))
	var sell_on := float(move.get("sell_on", 0.0))
	if sell_on > 0.0:
		text += " + %d%%" % int(round(sell_on * 100.0))
	return text
