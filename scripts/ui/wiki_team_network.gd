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
		rows.append({"cells": [role(link, club_id),
			str((names.get(other, {}) as Dictionary).get("name", other)).to_upper(),
			ClubLinkFlows.kind_label(str(link.get("kind", ""))), terms(link)],
			"target": {"page": WikiModel.TEAM, "id": other}})
	return {"k": "table", "cols": ["ROLE", "CLUB", "KIND", "TERMS"],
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
		rows.append({"cells": [str(move.get("player_name", "")).to_upper(),
			flow_line(move, club_id), flow_fee(move)],
			"target": {"page": WikiModel.PLAYER, "id": str(move.get("player_id", ""))}})
	return [
		{"k": "section", "text": "PIPELINE FLOW  ·  LAST %d SEASONS" % FLOW_SEASONS},
		{"k": "table", "cols": ["PLAYER", "MOVE", "FEE"], "widths": [0.34, 0.40, 0.26],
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
