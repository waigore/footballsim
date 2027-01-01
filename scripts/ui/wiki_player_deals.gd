class_name WikiPlayerDeals
extends RefCounted


static func value_blocks(player: Dictionary, player_id: String) -> Array:
	if int(player.get("ovr", 0)) <= 0:
		return []
	var contract := MarketContracts.of_player(player_id)
	var pot := DevelopmentView.potential(player_id, int(player.get("ovr", 0)))
	var breakdown := MarketValuation.breakdown(player, contract, _valuation_date(), pot)
	var worth := int(breakdown.get("value", 0))
	var wage := MarketValuation.weekly_wage(int(breakdown.get("base_value", 0)),
		int(contract.get("wage", 0)))
	var items: Array = [
		["VALUE", MarketCurrency.format(worth), true],
		["WAGE ASK", MarketWages.weekly(wage), false],
	]
	items = WikiStatCues.attach_kv(items, ["player.market_value", "player.wage_ask"],
		player_id)
	var blocks: Array = [{"k": "section", "text": "VALUE"}, {"k": "kv", "items": items}]
	var note := MarketRationaleCopy.player_value_note(breakdown)
	if note != "":
		blocks.append({"k": "note", "text": note})
	return blocks


static func demand_blocks(player_id: String) -> Array:
	if not MarketWars.available():
		return []
	var war := MarketWars.live_for(player_id)
	if war.is_empty():
		return []
	var active := MarketWars.bids(str(war.get("id", "")), true)
	var out: Array = [{"k": "section", "text": "IN DEMAND"}]
	out.append({"k": "kv", "items": [
		["CLUBS", "%d IN THE RACE" % active.size(), true],
		["CLOSES", str(war.get("closes_on", "")), false],
		["SELLER", club_name(str(war.get("from_club_id", ""))), false],
	]})
	return out


static func transfer_blocks(player_id: String) -> Array:
	if not MarketDeals.available():
		return []
	var deal := MarketDealRecords.last_for(player_id)
	if deal.is_empty():
		return []
	var out: Array = [{"k": "section", "text": "TRANSFER"}]
	var state := str(deal.get("state", ""))
	var shown := MarketDealCopy.clearance(str(deal.get("clears_on", ""))) \
		if state == MarketDealRecords.CLEARANCE_PENDING else MarketDealCopy.state(state)
	var items: Array = [
		["STATE", shown, true],
		["FROM", club_name(str(deal.get("from_club_id", ""))), false],
		["TO", club_name(str(deal.get("to_club_id", ""))), false],
		["FEE", MarketCurrency.format(int(deal.get("fee", 0))), false],
	]
	items.append(["AGENT", MarketCurrency.format(int(deal.get("agent_fee", 0))), false])
	items.append(["BONUS", MarketCurrency.format(int(deal.get("signing_bonus", 0))), false])
	var extra := MarketAttribution.extras(deal)
	items.append(["SELL-ON", _sell_on_line(deal, extra.get("sell_on", {})), false])
	items.append(["SOLIDARITY", _solidarity_line(extra.get("solidarity", [])), false])
	var training: Dictionary = extra.get("training", {})
	if not training.is_empty() and int(training.get("amount", 0)) > 0:
		items.append(["TRAINING", MarketCurrency.format(int(training["amount"])), false])
	var reason := str(deal.get("reason", ""))
	if reason != "":
		items.append(["REASON", MarketDealCopy.reason(reason), false])
	out.append({"k": "kv", "items": items})
	return out


static func loan_blocks(player_id: String) -> Array:
	if not MarketLoans.available():
		return []
	var loan := MarketLoanRecords.active_for(player_id)
	if loan.is_empty():
		return []
	return [{"k": "section", "text": "LOAN"}, {"k": "kv", "items": [
		["PARENT", club_name(str(loan.get("parent_club_id", ""))), false],
		["LOANEE", club_name(str(loan.get("loanee_club_id", ""))), true],
		["WAGE SPLIT", "%s / %s" % [
			MarketWages.money(int(loan.get("wage_parent", 0))),
			MarketWages.money(int(loan.get("wage_loanee", 0)))], false],
		["ENDS", str(loan.get("end_date", "")), false],
		["BUY", buy_label(str(loan.get("option_kind", "none")),
			int(loan.get("buy_fee", 0))), false],
		["TRIGGER", trigger_label(str(loan.get("trigger_kind", "")),
			str(loan.get("trigger_value", ""))), false],
	]}]


static func buy_label(kind: String, fee: int) -> String:
	if kind == "obligation":
		return "OBLIGATION %s" % MarketWages.money(fee)
	if kind == "option":
		return "OPTION %s" % MarketWages.money(fee)
	return "NONE"


static func trigger_label(kind: String, value: String) -> String:
	if kind == "":
		return "—"
	if value == "":
		return kind.to_upper()
	return "%s %s" % [kind.to_upper(), value]


static func club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	var club := WikiModel.repo().club(club_id)
	if club.is_empty():
		return club_id
	return str(club.get("name", club_id)).to_upper()


static func _valuation_date() -> String:
	if LeagueSave.current == null:
		return ""
	return LeagueSave.current.current_date()


static func _sell_on_line(deal: Dictionary, share: Dictionary) -> String:
	if not share.is_empty() and int(share.get("amount", 0)) > 0:
		return "%s TO %s (%s)" % [MarketCurrency.format(int(share["amount"])),
			club_name(str(share.get("club_id", ""))), _percent(float(share.get("rate", 0.0)))]
	var rate := float(deal.get("sell_on", 0.0))
	if rate > 0.0:
		return "%s ON NEXT SALE" % _percent(rate)
	return "NONE"


static func _solidarity_line(rows: Array) -> String:
	var total := 0
	for row in rows:
		total += int((row as Dictionary).get("amount", 0))
	if total <= 0:
		return "NONE"
	return MarketCurrency.format(total)


static func _percent(rate: float) -> String:
	return "%d%%" % int(round(rate * 100.0))
