class_name ConstraintNewsContext
extends RefCounted


static func rows() -> Array:
	var sql := "SELECT e.*, COALESCE(c.name, '') AS club_name, COALESCE(o.name, '') AS other_name, "
	sql += "COALESCE(p.name, '') AS player_name FROM interest_event e "
	sql += "LEFT JOIN club c ON c.id = e.club_id LEFT JOIN club o ON o.id = e.other_club_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id ORDER BY e.id LIMIT 2000;"
	return PLDatabase.rows(sql)


static func context(rows: Array) -> Dictionary:
	var keys: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var ref_kind := str(row.get("ref_kind", ""))
		var ref_id := str(row.get("ref_id", ""))
		if (ref_kind == "deal" or ref_kind == "war") and ref_id != "":
			var key := "%s|%s" % [ref_kind, ref_id]
			if not keys.has(key):
				keys.append(key)
	var context: Dictionary = LeagueInterestEvent.saga_context(keys)
	var deals: Dictionary = context.get("deals", {})
	var extra: Array = []
	for id in deals:
		var war_id := str((deals[id] as Dictionary).get("war_id", ""))
		if war_id != "" and not (context.get("wars", {}) as Dictionary).has(war_id) \
				and not extra.has("war|" + war_id):
			extra.append("war|" + war_id)
	if not extra.is_empty():
		var more := LeagueInterestEvent.saga_context(extra)
		_merge_map(context, more, "wars")
		_merge_map(context, more, "clubs")
		_merge_map(context, more, "players")
	var bidders := {}
	var wars: Dictionary = context.get("wars", {})
	var war_ids: Array = wars.keys()
	if not war_ids.is_empty() and PLDatabase.table_exists("market_bid"):
		var sql := "SELECT war_id, buyer_id FROM market_bid WHERE war_id IN ("
		sql += ConstraintCommon.marks(war_ids.size()) + ");"
		for raw in PLDatabase.rows(sql, war_ids):
			var bid: Dictionary = raw
			var war_id := str(bid.get("war_id", ""))
			var buyer_id := str(bid.get("buyer_id", ""))
			if buyer_id == "":
				continue
			if not bidders.has(war_id):
				bidders[war_id] = []
			if not (bidders[war_id] as Array).has(buyer_id):
				(bidders[war_id] as Array).append(buyer_id)
	context["bidders"] = bidders
	return context


static func _merge_map(context: Dictionary, more: Dictionary, key: String) -> void:
	var target: Dictionary = context.get(key, {})
	var source: Dictionary = more.get(key, {})
	for id in source:
		if not target.has(id) or str(target[id]) == "":
			target[id] = source[id]
	context[key] = target


static func transfer(row: Dictionary) -> bool:
	var kind := str(row.get("kind", ""))
	return kind == LeagueInterestEvent.KIND_TRANSFER or LeagueInterestEvent.is_transfer(kind)


static func expected(row: Dictionary, context: Dictionary) -> String:
	var ref_kind := str(row.get("ref_kind", ""))
	var ref_id := str(row.get("ref_id", ""))
	if ref_kind == "war" and ref_id != "":
		return "war|" + ref_id
	if ref_kind == "deal" and ref_id != "":
		var deals: Dictionary = context.get("deals", {})
		var deal: Dictionary = deals.get(ref_id, {})
		var war_id := str(deal.get("war_id", ""))
		if war_id != "":
			return "war|" + war_id
		return "deal|" + ref_id
	return ""


static func info(key: String, context: Dictionary) -> Dictionary:
	var cut := key.find("|")
	if cut <= 0:
		return {}
	var kind := key.substr(0, cut)
	var ref_id := key.substr(cut + 1)
	if kind == "war":
		var wars: Dictionary = context.get("wars", {})
		var war: Dictionary = wars.get(ref_id, {})
		if war.is_empty():
			return {}
		return {"seller": str(war.get("from_club_id", "")),
			"buyer": str(war.get("buyer_id", "")),
			"player": str(war.get("resolved_player_id", war.get("player_id", "")))}
	if kind == "deal":
		var deals: Dictionary = context.get("deals", {})
		var deal: Dictionary = deals.get(ref_id, {})
		if deal.is_empty():
			return {}
		return {"seller": str(deal.get("from_club_id", "")),
			"buyer": str(deal.get("to_club_id", "")),
			"player": str(deal.get("player_id", ""))}
	return {}


static func club_name(club_id: String, context: Dictionary) -> String:
	if club_id == "":
		return ""
	var clubs: Dictionary = context.get("clubs", {})
	return LeagueInterestNewsCopy.club_label(club_id, str(clubs.get(club_id, "")))


static func player_name(player_id: String, context: Dictionary) -> String:
	if player_id == "":
		return ""
	var players: Dictionary = context.get("players", {})
	if not players.has(player_id):
		return ""
	return LeagueInterestNewsCopy.safe_text(players.get(player_id, ""))
