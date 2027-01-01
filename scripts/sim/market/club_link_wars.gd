class_name ClubLinkWars
extends RefCounted


const EVENT := "first_option"


static func holder(war: Dictionary) -> String:
	return ClubLinks.first_option_parent(str(war.get("from_club_id", "")))


static func invoke(war_id: String, buyer_id: String, date: String) -> String:
	var war := MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return ""
	var parent := holder(war)
	if parent == "" or parent == buyer_id \
			or not MarketWarRecords.active_bid(war_id, parent).is_empty():
		return ""
	var lead := _lead(war_id, parent)
	if lead <= 0 or MarketFinance.cash(parent) < lead:
		return ""
	var terms: Dictionary = MarketWarRecords.active_bid(war_id, buyer_id).duplicate()
	terms["fee"] = lead
	terms["rationale"] = MarketRationale.build(MarketRationale.FIRST_OPTION, parent,
		str(war.get("player_id", "")), date, lead, int(terms.get("wage", 0)),
		{"ask": int(war.get("ask", -1))})
	var bid_id := MarketWarRecords.add_bid(war_id, parent, terms, date)
	if bid_id == "":
		return ""
	MarketWarRecords.event(war_id, date, EVENT, parent, buyer_id)
	MarketNews.war(MarketNews.BID_RAISED, war, date, parent, EVENT)
	return bid_id


static func meet(war: Dictionary, date: String) -> void:
	var war_id := str(war.get("id", ""))
	var parent := holder(war)
	if parent == "":
		return
	var bid := MarketWarRecords.active_bid(war_id, parent)
	if bid.is_empty():
		return
	var lead := _lead(war_id, parent)
	if lead <= int(bid.get("fee", 0)) or MarketFinance.cash(parent) < lead:
		return
	MarketWarRecords.set_bid(str(bid.get("id", "")), {"fee": lead, "updated_on": date})
	MarketWarRecords.event(war_id, date, EVENT, parent, "match")


static func prioritise(war: Dictionary, rows: Array, holder_known: Variant = null) -> Array:
	if rows.size() < 2:
		return rows
	var parent := str(holder_known) if holder_known != null else holder(war)
	if parent == "":
		return rows
	var top := 0
	var pick := -1
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if str(row.get("buyer_id", "")) == parent:
			pick = i
		else:
			top = maxi(top, int(row.get("fee", 0)))
	if pick <= 0 or int((rows[pick] as Dictionary).get("fee", 0)) < top:
		return rows
	var out: Array = [rows[pick]]
	for i in range(rows.size()):
		if i != pick:
			out.append(rows[i])
	return out


static func _lead(war_id: String, skip: String) -> int:
	var lead := 0
	for row in MarketWars.bids(war_id, true):
		if str((row as Dictionary).get("buyer_id", "")) == skip:
			continue
		lead = maxi(lead, int((row as Dictionary).get("fee", 0)))
	return lead
