class_name ConstraintNewsRender
extends RefCounted


static func check(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	for raw in rows:
		var row: Dictionary = raw
		for field in ["club_name", "other_name", "player_name"]:
			if str(row.get(field, "")).contains("<null>"):
				out.append(ConstraintCommon.breach("C-NEWS-04",
					"a rendered name contains <null>", str(row.get("ref_id", ""))))
		if not ConstraintNewsContext.transfer(row):
			continue
		var key := ConstraintNewsContext.expected(row, context)
		var info := ConstraintNewsContext.info(key, context) if key != "" else {}
		var seller := str(info.get("seller", ""))
		var buyer := str(info.get("buyer", ""))
		var player_id := str(info.get("player", row.get("player_id", "")))
		var player_name := ConstraintNewsContext.player_name(player_id, context)
		if player_name == "":
			player_name = LeagueInterestNewsCopy.safe_text(row.get("player_name", ""))
		var seller_name := ConstraintNewsContext.club_name(seller, context)
		var buyer_name := ConstraintNewsContext.club_name(buyer, context)
		if buyer_name == "":
			buyer_name = LeagueInterestNewsCopy.safe_text(row.get("club_name", ""))
		var subkind := str(row.get("subkind", ""))
		var payload := LeagueInterestNewsCopy.payload_dict(str(row.get("payload", "")))
		var detail := str(payload.get("detail", ""))
		var texts: Array = []
		var club_only := false
		if key != "":
			texts.append(LeagueInterestNewsCopy.move_line(seller, seller_name, buyer, buyer_name))
			club_only = seller == "" or buyer == ""
			var actor := _actor(row, subkind, seller)
			var stage_buyer := buyer_name
			if ConstraintNews.BID_KINDS.has(subkind) and actor != "":
				stage_buyer = ConstraintNewsContext.club_name(actor, context)
			texts.append(LeagueInterestNewsCopy.stage_line(subkind, detail, payload, stage_buyer,
				player_name))
			texts.append(LeagueInterestNewsCopy.outcome_line(subkind, detail, payload,
				stage_buyer))
		else:
			var club := str(row.get("club_id", ""))
			var other := str(row.get("other_club_id", ""))
			var club_name := ConstraintNewsContext.club_name(club, context)
			if club_name == "":
				club_name = LeagueInterestNewsCopy.safe_text(row.get("club_name", ""))
			var other_name := ConstraintNewsContext.club_name(other, context)
			if other_name == "":
				other_name = LeagueInterestNewsCopy.safe_text(row.get("other_name", ""))
			texts.append(LeagueInterestNewsCopy.detail_line(club, club_name, other, other_name))
			club_only = other == "" or other == club
			texts.append(LeagueInterestNewsCopy.stage_line(subkind, detail, payload, club_name,
				player_name))
			texts.append(LeagueInterestNewsCopy.outcome_line(subkind, detail, payload,
				club_name))
		for text in texts:
			var value := str(text)
			if _broken(value, club_only):
				out.append(ConstraintCommon.breach("C-NEWS-04",
					"a rendered detail contains <null> or a broken arrow",
					str(row.get("ref_id", ""))))
				break
	return out


static func _broken(text: String, club_only: bool) -> bool:
	if text.contains("<null>"):
		return true
	var trimmed := text.strip_edges()
	if trimmed == "→" or trimmed.begins_with("→") or trimmed.ends_with("→"):
		return true
	if text.contains("→  →") or text.contains("→ →"):
		return true
	if club_only and text.contains("→"):
		return true
	return false


static func _actor(row: Dictionary, subkind: String, seller: String) -> String:
	if not ConstraintNews.BID_KINDS.has(subkind):
		return ""
	var club := str(row.get("club_id", ""))
	var other := str(row.get("other_club_id", ""))
	if seller != "" and club == seller:
		return other
	if seller != "" and other == seller:
		return club
	return other if other != "" else club
