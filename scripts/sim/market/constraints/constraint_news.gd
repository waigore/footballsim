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
	var rows := ConstraintNewsContext.rows()
	if rows.is_empty():
		return []
	var context := ConstraintNewsContext.context(rows)
	var out: Array = []
	out.append_array(_keys(rows, context))
	out.append_array(_fold(rows, context))
	out.append_array(_moves(rows, context))
	out.append_array(ConstraintNewsRender.check(rows, context))
	out.append_array(_dedupe(rows, context))
	return out


static func _keys(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	var moves := {}
	for raw in rows:
		var row: Dictionary = raw
		if not ConstraintNewsContext.transfer(row):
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
		var key := ConstraintNewsContext.expected(row, context)
		var info := ConstraintNewsContext.info(key, context)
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
		if not ConstraintNewsContext.transfer(row):
			continue
		var key := ConstraintNewsContext.expected(row, context)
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
		if not ConstraintNewsContext.transfer(row):
			continue
		var key := ConstraintNewsContext.expected(row, context)
		if key == "":
			continue
		var info := ConstraintNewsContext.info(key, context)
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
		var seller_name := ConstraintNewsContext.club_name(seller, context)
		var buyer_name := ConstraintNewsContext.club_name(buyer, context)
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


static func _dedupe(rows: Array, context: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		if not ConstraintNewsContext.transfer(row) or str(row.get("subkind", "")) != "unregistered":
			continue
		var ref_kind := str(row.get("ref_kind", ""))
		var ref_id := str(row.get("ref_id", ""))
		if (ref_kind != "deal" and ref_kind != "war") or ref_id == "":
			continue
		var key := ConstraintNewsContext.expected(row, context)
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
