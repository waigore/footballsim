extends RefCounted

## The deal verb: one permanent move through the engine on the fixed clock.
## No AI, no news feed and no UI is loaded; the money, contract, registration
## and history modules are the whole world.
##
##   godot --headless --path . --script res://tools/market_sim.gd -- deal \
##     --from ENG-ARS1 --to ESP-ALA1 --fee 5000000 --inject clearance
##
## --inject  none | list | clearance | fault | pre_signed | registration
##
## --wage  (no value) runs the wage-budget probe instead of a normal move: the
## buyer's bill is put one week past its budget, the deal must refuse with
## `wage_budget`, and god force must sign it with a `wage_budget_override`
## stamped inside the commit. `--wage 9000` still sets a weekly wage.


static func run(options: Dictionary) -> Dictionary:
	var season: LeagueSeason = MarketSandbox.open_cached("deal", int(options.get("seed", "7043")), ["PL"])
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var from := str(options.get("from", "ENG-ARS1"))
	var to := str(options.get("to", "ENG-CHE1"))
	var date := str(options.get("date", "2026-08-20"))
	var player := str(options.get("player", ""))
	if player == "":
		player = str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;",
			[from]).get("id", ""))
	if _wage_gate(options):
		var probed := _probe_wage_gate(season, from, to, player, date)
		season.close()
		return probed
	MarketSandbox.fund_wage_room()
	var terms := terms_for(player, options)
	var index := int(options.get("season-index", str(season.save.season_index())))
	if index != season.save.season_index():
		LeagueSaveMeta.set_season(season.save, index, LeagueSaveMeta.season_label(season.save))
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var deal_id := str(opened.get("deal", ""))
	MarketSandbox.say("proposed %s: %s -> %s for %s on %s" % [deal_id, from, to,
		MarketCurrency.format(int(terms["fee"])), date])
	var inject := str(options.get("inject", ""))
	var mode := {}
	if inject == "list":
		mode["list"] = "refuse"
	var agreed := MarketDeals.agree(deal_id, date, mode)
	MarketSandbox.say("agreed: %s (%s)" % [str(agreed.get("state", "")),
		str(agreed.get("reason", ""))])
	if str(agreed.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING and inject != "clearance":
		agreed = MarketDeals.resolve_clearance(deal_id, str(agreed.get("clears_on", date)),
			{"clearance": "pass", "defer": true})
		MarketSandbox.say("cleared: %s" % str(agreed.get("state", "")))
	var done := {}
	match inject:
		"clearance":
			done = MarketDeals.resolve_clearance(deal_id, str(agreed.get("clears_on", date)),
				{"clearance": "fail"})
		"fault":
			done = MarketDeals.seal(deal_id, date, {"fault": "contract"})
		"pre_signed":
			done = MarketDeals.seal(deal_id, date, {"fault": "pre_signed"})
		"registration":
			done = MarketDeals.seal(deal_id, date, {"registration": "refuse"})
		_:
			done = MarketDeals.seal(deal_id, date, mode)
	var buyer := MarketDealRules.club_row(to)
	var registration := MarketDealRecords.registration(player, str(buyer.get("competition_id", "")))
	MarketSandbox.say("signed: %s; cash %s; registration %s" % [str(done.get("state", "")),
		MarketCurrency.format(int(done.get("cash", 0))), str(registration.get("state", "none"))])
	MarketSandbox.say("market_sim deal: " + JSON.stringify(done))
	season.close()
	return done


static func terms_for(player_id: String, options: Dictionary) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var wage := int(options.get("wage", str(contract.get("wage", 5000))))
	var fee := int(options.get("fee", "5000000"))
	return {
		"fee": fee, "wage": wage, "years": int(options.get("years", "4")),
		"agent_fee": int(options.get("agent", str(maxi(int(round(fee * 0.05)), 0)))),
		"signing_bonus": int(options.get("bonus", "0")),
		"sell_on": 0.0,
	}


static func _wage_gate(options: Dictionary) -> bool:
	if not options.has("wage"):
		return false
	var value := str(options.get("wage", "")).to_lower()
	return value == "1" or value == "true" or value == "gate"


static func _probe_wage_gate(season: LeagueSeason, from: String, to: String,
		player: String, date: String) -> Dictionary:
	var out := {"ok": false, "refused": "", "forced": "", "override": false}
	var room := MarketDealRules.wage_headroom(to, player)
	if player == "" or room < 0:
		out["reason"] = "no_wage_budget_to_probe"
		return out
	var current := int(MarketDealRecords.active_contract(player).get("wage", 0))
	var weekly := maxi(room / 52 + 10, current + 10)
	var terms := {"fee": 0, "wage": weekly, "years": 1, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var refused_id := str(opened.get("deal", ""))
	if refused_id == "":
		out["reason"] = "could_not_propose"
		return out
	var agreed := MarketDeals.agree(refused_id, date, {})
	out["refused"] = str(agreed.get("reason", ""))
	MarketSandbox.say("wage gate: agree -> %s (%s)" % [str(agreed.get("state", "")),
		out["refused"]])
	var again := MarketDeals.propose(season.save, from, to, player, terms, date)
	var forced_id := str(again.get("deal", ""))
	if forced_id == "":
		out["reason"] = "could_not_propose_forced"
		return out
	var signed := MarketDeals.force(forced_id, date)
	out["forced"] = str(signed.get("state", ""))
	MarketSandbox.say("wage gate: force -> %s" % out["forced"])
	var stamp := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM deal_event WHERE deal_id = ? "
		+ "AND reason = 'wage_budget_override';", [forced_id])
	out["override"] = int(stamp.get("n", 0)) == 1
	out["ok"] = out["refused"] == MarketDealRules.WAGE_BUDGET \
		and out["forced"] == MarketDealRecords.SIGNED and bool(out["override"])
	return out
