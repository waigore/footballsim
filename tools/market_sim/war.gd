extends RefCounted

## The war verb: open, join, raise, withdraw, block and eve resolve one bidding
## war, then pin the matrix signs and the fingerprint. No UI and no scenes.
##
##   godot --headless --path . --script res://tools/market_sim/cli.gd -- war


static func run(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "9131"))
	var season: LeagueSeason = MarketSandbox.open_cached("war", seed_value, ["PL"])
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var day := str(options.get("date", "2026-08-20"))
	season.save.set_date(day)
	var seller := _club_in("PL", 0)
	var player := _player_at(seller)
	var buyers := [_club_in("PL", 1), _club_in("PL", 2), _club_in("PL", 3)]
	var war := MarketWars.open(season.save, buyers[0], player,
		_terms(player, 6_000_000, day), day)
	var war_id := str(war.get("war", ""))
	var steps := [["open", _step(war)]]
	steps.append(["join", _step(MarketWars.join(war_id, buyers[1],
		_terms(player, 7_000_000, day), day))])
	steps.append(["join_two", _step(MarketWars.join(war_id, buyers[2],
		_terms(player, 7_500_000, day), day))])
	steps.append(["raise", _step(MarketWars.raise(war_id, buyers[0],
		{"fee": 9_000_000}, day))])
	steps.append(["withdraw", _step(MarketWars.withdraw(war_id, buyers[2], day, "probe"))])
	var budget_after := MarketNeeds.budget(buyers[0])
	var committed := MarketWars.committed(buyers[0])
	var closes_on := str(MarketWars.load_war(war_id).get("closes_on", day))
	var resolved := MarketWars.resolve(war_id, closes_on)
	steps.append(["resolve", _step(resolved)])
	var final := MarketWars.load_war(war_id)
	var block_war := MarketWars.open(season.save, buyers[1], _player_at(_club_in("PL", 4)),
		_terms(_player_at(_club_in("PL", 4)), 6_000_000, day), day)
	var block_id := str(block_war.get("war", ""))
	var block := MarketWars.block(block_id, day)
	var blocked := MarketWars.blocked(str(MarketWars.load_war(block_id).get("player_id", "")),
		str(MarketWars.load_war(block_id).get("window_id", "")))
	var weights := MarketWarMatrix.weights("seller")
	var fingerprint := _fingerprint()
	var ok := war_id != "" and str(final.get("state", "")) != MarketWars.OPEN \
		and block_id != "" and str(block.get("state", "")) == MarketWars.BLOCKED and blocked \
		and not weights.has("wage") and committed >= 0
	MarketSandbox.say("war: %d bidders, state %s, fingerprint %s" % [
		MarketWars.bids(war_id).size(), str(final.get("state", "")), fingerprint])
	for step in steps:
		MarketSandbox.say("  %s %s" % [str(step[0]), JSON.stringify(step[1])])
	season.close()
	return {
		"ok": ok, "war": war_id, "state": str(final.get("state", "")),
		"winner": str(final.get("winner_bid_id", "")), "steps": steps,
		"committed": committed, "budget_after": budget_after,
		"derby_eng": PreMatchCopy.derby("ENG-MUN1", "ENG-MCI1"),
		"derby_esp": PreMatchCopy.derby("ESP-RMA", "ESP-ATM"),
		"seller_weights": weights, "bidder_weights": MarketWarMatrix.weights("bidder"),
		"blocked": blocked, "fingerprint": fingerprint,
	}


static func _step(out: Dictionary) -> Dictionary:
	return {"state": str(out.get("state", "")), "action": str(out.get("action", "")),
		"reason": str(out.get("reason", "")), "bidders": int(out.get("bidders", 0))}


static func _terms(player_id: String, fee: int, day: String) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var current := int(contract.get("wage", 0))
	var player := PLRepository.shared().player(player_id)
	var base := MarketValuation.base_value(player, contract, day)
	var wage := maxi(current, MarketValuation.weekly_wage(base, current))
	return {"kind": MarketDeals.PERMANENT, "fee": fee, "wage": wage, "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
		"clause_met": 1 if MarketAttribution.clause_met(player_id, fee) else 0}


static func _fingerprint() -> String:
	var wars: Array = []
	for row in PLDatabase.rows("SELECT * FROM market_war ORDER BY id;"):
		wars.append(row)
	var bids: Array = []
	for row in PLDatabase.rows("SELECT * FROM market_bid ORDER BY id;"):
		bids.append(row)
	return str(JSON.stringify({"wars": wars, "bids": bids}).hash())


static func _club_in(competition_id: String, index: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? ORDER BY id LIMIT 1 OFFSET ?;",
		[competition_id, index]).get("id", ""))


static func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))
