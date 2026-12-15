class_name ConstraintNews
extends RefCounted


const IDS := ["C-NEWS-01", "C-NEWS-02", "C-NEWS-03", "C-NEWS-04", "C-NEWS-05"]
const BID_KINDS := ["interest_open", "bid_raised", "bid_withdrawn"]
const RESOLVED_KINDS := ["signed", "forced", "war_resolved"]


static func ids() -> Array:
	return IDS


static func check(_ctx: Dictionary) -> Array:
	if not LeagueInterestEvent.available():
		return []
	var rows := _rows()
	if rows.is_empty():
		return []
	var context := _context(rows)
	var out: Array = []
	out.append_array(_keys(rows, context))
	out.append_array(_fold(rows, context))
	out.append_array(_moves(rows, context))
	out.append_array(_render(rows, context))
	out.append_array(_dedupe(rows, context))
	return out


static func _rows() -> Array:
	var sql := "SELECT e.*, COALESCE(c.name, '') AS club_name, COALESCE(o.name, '') AS other_name, "
	sql += "COALESCE(p.name, '') AS player_name FROM interest_event e "
	sql += "LEFT JOIN club c ON c.id = e.club_id LEFT JOIN club o ON o.id = e.other_club_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id ORDER BY e.id LIMIT 2000;"
	return PLDatabase.rows(sql)


static func _context(rows: Array) -> Dictionary:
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


static func _transfer(row: Dictionary) -> bool:
	var kind := str(row.get("kind", ""))
	return kind == LeagueInterestEvent.KIND_TRANSFER or LeagueInterestEvent.is_transfer(kind)


static func _expected(row: Dictionary, context: Dictionary) -> String:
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


static func _info(key: String, context: Dictionary) -> Dictionary:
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


static func _keys(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	var moves := {}
	for raw in rows:
		var row: Dictionary = raw
		if not _transfer(row):
			continue
		var ref_kind := str(row.get("ref_kind", ""))
		var ref_id := str(row.get("ref_id", ""))
		if ref_kind == "war" and ref_id != "":
			if not (context.get("wars", {}) as Dictionary).has(ref_id):
				out.append(ConstraintCommon.breach("C-NEWS-01",
					"a war transfer names a missing war", ref_id))
		elif ref_kind == "deal" and ref_id != "":
			var deals: Dictionary = context.get("deals", {})
			var deal: Dictionary = deals.get(ref_id, {})
			if deal.is_empty():
				out.append(ConstraintCommon.breach("C-NEWS-01",
					"a deal transfer names a missing deal", ref_id))
				continue
			if str(deal.get("war_id", "")) != "":
				out.append(ConstraintCommon.breach("C-NEWS-01",
					"a deal ref sits on a war deal", ref_id))
		else:
			continue
		var key := _expected(row, context)
		var info := _info(key, context)
		if info.is_empty():
			continue
		var row_player := str(row.get("player_id", ""))
		var player := str(info.get("player", ""))
		if row_player != "" and player != "" and row_player != player:
			out.append(ConstraintCommon.breach("C-NEWS-01",
				"a saga row names another player", ref_id))
		var move := "%s|%s|%s" % [player, str(info.get("seller", "")),
			str(info.get("buyer", ""))]
		if moves.has(key) and str(moves[key]) != move:
			out.append(ConstraintCommon.breach("C-NEWS-01",
				"a saga key maps to more than one move", key))
		else:
			moves[key] = move
	return out


static func _fold(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	var resolved := {}
	var missing: Array = []
	for raw in rows:
		var row: Dictionary = raw
		if not _transfer(row):
			continue
		var key := _expected(row, context)
		if key == "":
			continue
		var subkind := str(row.get("subkind", ""))
		if RESOLVED_KINDS.has(subkind):
			resolved[key] = true
		elif subkind == "unregistered":
			missing.append({"key": key, "row": row})
	for item in missing:
		var entry: Dictionary = item
		if resolved.has(str(entry["key"])):
			continue
		var row: Dictionary = entry["row"]
		out.append(ConstraintCommon.breach("C-NEWS-02",
			"an UNREGISTERED stage has no signed or resolved stage on its saga",
			str(row.get("ref_id", ""))))
	return out


static func _moves(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	for raw in rows:
		var row: Dictionary = raw
		if not _transfer(row):
			continue
		var key := _expected(row, context)
		if key == "":
			continue
		var info := _info(key, context)
		if info.is_empty():
			continue
		var seller := str(info.get("seller", ""))
		var buyer := str(info.get("buyer", ""))
		var subkind := str(row.get("subkind", ""))
		var club := str(row.get("club_id", ""))
		var other := str(row.get("other_club_id", ""))
		var allowed: Array = []
		if seller != "":
			allowed.append(seller)
		if buyer != "":
			allowed.append(buyer)
		if BID_KINDS.has(subkind) and key.begins_with("war|"):
			var bidders: Dictionary = context.get("bidders", {})
			for bidder in bidders.get(key.substr(4), []):
				allowed.append(str(bidder))
		var bad := false
		for value in [club, other]:
			var id := str(value)
			if id != "" and not allowed.has(id):
				out.append(ConstraintCommon.breach("C-NEWS-03",
					"a saga row names a club outside its move", key))
				bad = true
				break
		if bad:
			continue
		if BID_KINDS.has(subkind):
			if seller != "" and club != "" and other != "" and club != seller \
					and other != seller:
				out.append(ConstraintCommon.breach("C-NEWS-03",
					"a bid stage does not pair the seller", key))
				continue
		elif seller != "" and buyer != "":
			if club != "" and other != "" \
					and not ((club == seller and other == buyer) \
						or (club == buyer and other == seller)):
				out.append(ConstraintCommon.breach("C-NEWS-03",
					"a saga row pairs the wrong clubs", key))
				continue
		var seller_name := _club_name(seller, context)
		var buyer_name := _club_name(buyer, context)
		var line := LeagueInterestNewsCopy.move_line(seller, seller_name, buyer, buyer_name)
		var expected := ""
		if seller != "" and buyer != "":
			expected = "%s → %s" % [
				LeagueInterestNewsCopy.club_label(seller, seller_name).to_upper(),
				LeagueInterestNewsCopy.club_label(buyer, buyer_name).to_upper()]
		elif seller != "":
			expected = LeagueInterestNewsCopy.club_label(seller, seller_name).to_upper()
		elif buyer != "":
			expected = LeagueInterestNewsCopy.club_label(buyer, buyer_name).to_upper()
		if line != expected:
			out.append(ConstraintCommon.breach("C-NEWS-03",
				"the rendered direction is not seller to buyer", key))
	return out


static func _render(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	for raw in rows:
		var row: Dictionary = raw
		for field in ["club_name", "other_name", "player_name"]:
			if str(row.get(field, "")).contains("<null>"):
				out.append(ConstraintCommon.breach("C-NEWS-04",
					"a rendered name contains <null>", str(row.get("ref_id", ""))))
		if not _transfer(row):
			continue
		var key := _expected(row, context)
		var info := _info(key, context) if key != "" else {}
		var seller := str(info.get("seller", ""))
		var buyer := str(info.get("buyer", ""))
		var player_id := str(info.get("player", row.get("player_id", "")))
		var player_name := _player_name(player_id, context)
		if player_name == "":
			player_name = LeagueInterestNewsCopy.safe_text(row.get("player_name", ""))
		var seller_name := _club_name(seller, context)
		var buyer_name := _club_name(buyer, context)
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
			if BID_KINDS.has(subkind) and actor != "":
				stage_buyer = _club_name(actor, context)
			texts.append(LeagueInterestNewsCopy.stage_line(subkind, detail, payload, stage_buyer,
				player_name))
			texts.append(LeagueInterestNewsCopy.outcome_line(subkind, detail, payload,
				stage_buyer))
		else:
			var club := str(row.get("club_id", ""))
			var other := str(row.get("other_club_id", ""))
			var club_name := _club_name(club, context)
			if club_name == "":
				club_name = LeagueInterestNewsCopy.safe_text(row.get("club_name", ""))
			var other_name := _club_name(other, context)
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
	if not BID_KINDS.has(subkind):
		return ""
	var club := str(row.get("club_id", ""))
	var other := str(row.get("other_club_id", ""))
	if seller != "" and club == seller:
		return other
	if seller != "" and other == seller:
		return club
	return other if other != "" else club


static func _club_name(club_id: String, context: Dictionary) -> String:
	if club_id == "":
		return ""
	var clubs: Dictionary = context.get("clubs", {})
	return LeagueInterestNewsCopy.club_label(club_id, str(clubs.get(club_id, "")))


static func _player_name(player_id: String, context: Dictionary) -> String:
	if player_id == "":
		return ""
	var players: Dictionary = context.get("players", {})
	if not players.has(player_id):
		return ""
	return LeagueInterestNewsCopy.safe_text(players.get(player_id, ""))


static func _dedupe(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		if not _transfer(row) or str(row.get("subkind", "")) != "unregistered":
			continue
		var ref_kind := str(row.get("ref_kind", ""))
		var ref_id := str(row.get("ref_id", ""))
		if (ref_kind != "deal" and ref_kind != "war") or ref_id == "":
			continue
		var key := _expected(row, context)
		if key == "":
			continue
		var dedupe := str(row.get("dedupe_key", ""))
		if not dedupe.contains("%s|%s" % [ref_kind, ref_id]):
			out.append(ConstraintCommon.breach("C-NEWS-05",
				"an unregistered dedupe key is not saga-scoped", ref_id))
		if seen.has(key):
			out.append(ConstraintCommon.breach("C-NEWS-05",
				"a saga carries two unregistered stages", key))
		seen[key] = true
	return out
