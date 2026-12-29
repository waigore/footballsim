class_name WikiTeamFinance
extends RefCounted


static func append_blocks(out: Dictionary, club_id: String) -> void:
	var finance := MarketFinance.club(club_id)
	if finance.is_empty():
		return
	out["blocks"].append({"k": "section", "text": "FINANCES"})
	var items: Array = [
		["CASH", MarketCurrency.format(int(finance.get("cash", 0))), true],
		["WAGE BILL", MarketCurrency.format(MarketFinance.annual_wages(club_id)) + " / SEASON", false],
		["WAGE BUDGET", MarketCurrency.format(int(finance.get("wage_budget", 0))), false],
		["FFP HEADROOM", MarketCurrency.format(MarketFinance.ffp_headroom(club_id)), false],
		["REPUTATION", str(int(finance.get("reputation", 0))), false],
	]
	items = WikiStatCues.attach_kv(items, ["club.cash", "club.wage_bill",
		"club.wage_budget", "club.ffp_headroom", "club.reputation"], club_id)
	if MarketFinance.in_arrears(club_id):
		items.append(["IN ARREARS",
			MarketCurrency.format(MarketFinance.arrears_shortfall(club_id)) + " SHORT", true])
	if MarketFFPMeasure.embargoed(club_id):
		items.append(["EMBARGO",
			"HEADROOM " + MarketCurrency.format(MarketFinance.ffp_headroom(club_id)), true])
	var pending := MarketFFPSanctions.pending_points(club_id)
	if pending > 0:
		items.append(["PENDING −%d" % pending, "NEXT SEASON", true])
	out["blocks"].append({"k": "kv", "items": items})
	if pending > 0:
		out["blocks"].append({"k": "door", "items": [{
			"text": "CLEAR PENDING −%d" % pending, "id": "ffp_clear:" + club_id,
			"on": false}]})
	var tail := MarketFinance.ledger_tail(club_id, 5)
	if tail.is_empty():
		return
	var rows: Array = []
	for line in tail:
		var date_text := str(line.get("date", ""))
		var kind_text := str(line.get("kind", "")).to_upper()
		var amount := int(line.get("amount", 0))
		rows.append({"cells": [date_text, kind_text, MarketCurrency.format_units(amount)],
			"sort_keys": [date_text, kind_text, amount]})
	out["blocks"].append({"k": "table", "table_id": "team.finance",
		"cols": ["DATE", "KIND", "AMOUNT"],
		"col_ids": ["date", "kind", "amount"], "sortable": [true, true, true],
		"widths": [0.34, 0.30, 0.36], "text_cols": [0, 1, 2], "rows": rows})


static func thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out
