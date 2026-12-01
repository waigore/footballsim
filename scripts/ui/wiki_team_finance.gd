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
	out["blocks"].append({"k": "door", "items": currency_doors()})
	if pending > 0:
		out["blocks"].append({"k": "door", "items": [{
			"text": "CLEAR PENDING −%d" % pending, "id": "ffp_clear:" + club_id,
			"on": false}]})
	var tail := MarketFinance.ledger_tail(club_id, 5)
	if tail.is_empty():
		return
	var rows: Array = []
	for line in tail:
		rows.append({"cells": [str(line.get("date", "")), str(line.get("kind", "")).to_upper(),
			MarketCurrency.format_units(int(line.get("amount", 0)))]})
	out["blocks"].append({"k": "table", "cols": ["DATE", "KIND", "AMOUNT"],
		"widths": [0.34, 0.30, 0.36], "text_cols": [0, 1, 2], "rows": rows})


static func currency_doors() -> Array:
	var active := MarketCurrency.code_of()
	var order: Array = [MarketCurrency.default_code()]
	for code in MarketCurrency.currencies():
		if not order.has(code):
			order.append(code)
	var doors: Array = []
	for code in order:
		doors.append({"text": str(code), "id": "currency:" + str(code),
			"on": str(code) == active})
	return doors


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
