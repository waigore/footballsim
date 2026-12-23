class_name FeederPipelineChecks
extends RefCounted


const ID_SELL_ON := "C-FEED-05"
const ID_RESIDENCY := "C-FEED-06"


static func sell_on() -> Array:
	var out: Array = []
	var books := {}
	for row in PLDatabase.rows(
			"SELECT l.deal_id, l.club_id, l.amount, d.player_id, d.from_club_id, d.to_club_id, "
			+ "d.signed_on FROM club_ledger l JOIN deal d ON d.id = l.deal_id "
			+ "WHERE l.kind = ? ORDER BY l.id;", [MarketFinance.KIND_SELL_ON]):
		var deal_id := str(row.get("deal_id", ""))
		var book: Dictionary = books.get(deal_id, {"net": 0, "payees": [], "payers": [],
			"row": row})
		var amount := int(row.get("amount", 0))
		book["net"] = int(book["net"]) + amount
		if amount > 0:
			(book["payees"] as Array).append(str(row.get("club_id", "")))
		elif amount < 0:
			(book["payers"] as Array).append(str(row.get("club_id", "")))
		books[deal_id] = book
	if books.is_empty():
		return out
	var clauses := _clauses()
	for deal_id in books.keys():
		out.append_array(_sell_on_book(str(deal_id), books[deal_id], clauses))
	return out


static func residency() -> Array:
	var out: Array = []
	if not MarketResidency.available():
		return out
	var nations := {}
	for row in PLDatabase.rows(
			"SELECT p.id, p.nationality FROM player p JOIN player_residency r "
			+ "ON r.player_id = p.id;"):
		nations[str(row.get("id", ""))] = str(row.get("nationality", ""))
	var rows := MarketResidency.rows()
	for key in rows.keys():
		var row: Dictionary = rows[key]
		var days := int(row.get("days", 0))
		var threshold := int(row.get("threshold_days", 0))
		var granted := str(row.get("granted_on", ""))
		var player_id := str(row.get("player_id", ""))
		if threshold <= 0:
			out.append(ConstraintDomain.breach(ID_RESIDENCY, "%s has no threshold" % key))
			continue
		if (granted != "") != (days >= threshold):
			out.append(ConstraintDomain.breach(ID_RESIDENCY,
				"%s holds %d of %d days but granted is '%s'" % [key, days, threshold, granted]))
		if granted != "" and granted != str(row.get("checked_on", "")):
			out.append(ConstraintDomain.breach(ID_RESIDENCY,
				"%s was granted off its check date" % key))
		if granted != "" and str(row.get("nationality", "")) == "":
			out.append(ConstraintDomain.breach(ID_RESIDENCY, "%s was granted no passport" % key))
		var rule := MarketResidency.threshold_days(str(nations.get(player_id, "")),
			str(row.get("association", "")))
		if nations.has(player_id) and rule != threshold:
			out.append(ConstraintDomain.breach(ID_RESIDENCY,
				"%s uses %d days but the rule says %d" % [key, threshold, rule]))
	return out


static func _sell_on_book(deal_id: String, book: Dictionary, clauses: Dictionary) -> Array:
	var out: Array = []
	var row: Dictionary = book["row"]
	var seller := str(row.get("from_club_id", ""))
	var buyer := str(row.get("to_club_id", ""))
	if int(book["net"]) != 0:
		out.append(ConstraintDomain.breach(ID_SELL_ON, "%s sell-on rows sum to %d" % [deal_id,
			int(book["net"])]))
	for payer in book["payers"]:
		if str(payer) != seller:
			out.append(ConstraintDomain.breach(ID_SELL_ON, "%s sell-on was paid by %s, not the seller"
				% [deal_id, str(payer)]))
	var expected := _former(clauses, str(row.get("player_id", "")), seller,
		str(row.get("signed_on", "")), deal_id)
	for payee in book["payees"]:
		if str(payee) == seller or str(payee) == buyer:
			out.append(ConstraintDomain.breach(ID_SELL_ON, "%s sell-on paid %s, a side of the deal"
				% [deal_id, str(payee)]))
		elif str(payee) != expected:
			out.append(ConstraintDomain.breach(ID_SELL_ON, "%s sell-on paid %s, not %s"
				% [deal_id, str(payee), expected]))
	return out


static func _clauses() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, player_id, from_club_id, to_club_id, signed_on FROM deal "
			+ "WHERE state = 'signed' AND sell_on > 0 AND kind IN ('permanent', 'loan_converted') "
			+ "ORDER BY signed_on, rowid;"):
		var key := str(row.get("player_id", "")) + "|" + str(row.get("to_club_id", ""))
		var list: Array = out.get(key, [])
		list.append(row)
		out[key] = list
	return out


static func _former(clauses: Dictionary, player_id: String, seller: String, signed_on: String,
		deal_id: String) -> String:
	var found := ""
	for raw in clauses.get(player_id + "|" + seller, []):
		var row: Dictionary = raw
		if str(row.get("id", "")) == deal_id or str(row.get("signed_on", "")) > signed_on:
			continue
		found = str(row.get("from_club_id", ""))
	return found
