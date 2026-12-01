extends RefCounted


static func run(options: Dictionary) -> Dictionary:
	var scope := str(options.get("scope", "world"))
	var plant := str(options.get("plant", ""))
	if not MarketConstraints.SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scopes": MarketConstraints.SCOPES}
	MarketConstraints.assert_on_breach = false
	var season: LeagueSeason = MarketSandbox.open_cached("constraints", int(options.get("seed", "7591")),
		["PL"])
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var spec := MarketPlants.plant(plant)
	var monthly := bool(spec.get("month", false))
	var prize := bool(spec.get("prize", false))
	if not monthly:
		MarketSandbox.fund_wage_room()
	var deal_id := ""
	if not monthly:
		deal_id = _sign(season, options)
	if prize:
		_settle_prizes(season)
	var season_at := MarketPlants.season_index(spec)
	if season_at >= 0:
		season.save.set_season(season_at, season.save.season_label())
	var clean := MarketConstraints.scan(scope, deal_id)
	var out := _answer(scope, plant, clean, deal_id)
	if str(options.get("bench", "")).to_lower() in ["1", "true", "yes"]:
		out["bench"] = _bench(scope, deal_id)
	if str(options.get("profile", "")).to_lower() in ["1", "true", "yes"]:
		out["profile"] = profile("deal", deal_id)
		MarketSandbox.say("constraints --profile: " + JSON.stringify(out["profile"]))
	if plant != "":
		out = _planted(scope, plant, deal_id, out)
	season.close()
	return out


static func _sign(season: LeagueSeason, options: Dictionary) -> String:
	var from := str(options.get("from", "ENG-ARS1"))
	var to := str(options.get("to", "ENG-CHE1"))
	var date := str(options.get("date", "2026-08-20"))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [from]).get("id", ""))
	if player == "" or from == to:
		return ""
	var fee := int(options.get("fee", "10000001"))
	var contract := MarketDealRecords.active_contract(player)
	var wage := int(options.get("wage", str(maxi(int(contract.get("wage", 5000)), 5000))))
	var terms := {
		"fee": fee, "wage": wage, "years": maxi(int(options.get("years", "3")), 2),
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
	}
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		MarketSandbox.say("constraints: the deal could not be proposed (%s)" % str(
			opened.get("reason", "")))
		return ""
	var agreed := MarketDeals.agree(deal_id, date, {})
	if str(agreed.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING:
		MarketDeals.resolve_clearance(deal_id, str(agreed.get("clears_on", date)),
			{"clearance": "pass", "defer": true})
	var done := MarketDeals.seal(deal_id, date, {"allow_all_list": true})
	MarketSandbox.say("constraints: signed %s for %s (%s %s)" % [deal_id,
		MarketCurrency.format(fee), str(done.get("state", "")), str(done.get("reason", ""))])
	return deal_id


static func _answer(scope: String, plant: String, clean: Dictionary, deal_id: String) -> Dictionary:
	var out := {
		"ok": bool(clean.get("ok", false)), "scope": scope, "plant": plant,
		"deal": deal_id, "checked": int(clean.get("checked", 0)),
		"deferred": int(clean.get("deferred", 0)),
		"breaches": clean.get("breaches", []), "count": int(clean.get("count", 0)),
	}
	MarketSandbox.say("constraints: %d predicates, %d checked, %d deferred; %d breaches" % [
		int(clean.get("checked", 0)) + int(clean.get("deferred", 0)),
		int(clean.get("checked", 0)), int(clean.get("deferred", 0)),
		int(clean.get("count", 0))])
	return out


static func _planted(scope: String, plant: String, deal_id: String, out: Dictionary) -> Dictionary:
	if not MarketPlants.has(plant):
		out["ok"] = false
		out["reason"] = "unknown_plant"
		out["known"] = MarketPlants.names()
		MarketSandbox.say("constraints: unknown plant %s (known: %s)" % [plant,
			", ".join(PackedStringArray(MarketPlants.names()))])
		return out
	var spec := MarketPlants.plant(plant)
	var expected := MarketPlants.expected(spec)
	var plant_scope := MarketPlants.scope(spec, scope)
	var before := MarketConstraints.scan(plant_scope, deal_id)
	for item in before.get("breaches", []):
		if expected.has(str(item.get("id", ""))):
			out["ok"] = false
			out["reason"] = "dirty_save"
			out["planted"] = plant
			MarketSandbox.say("constraints: %s already reports before planting; the check did not run"
				% str(item.get("id", "")))
			return out
	if bool(spec.get("month", false)):
		_drive_month(deal_id, spec)
	if plant_scope == "rollback":
		MarketConstraints.arm_rollback()
	MarketPlants.apply_sql(spec, deal_id)
	var after: Dictionary
	if plant_scope == "rollback":
		after = MarketConstraints.after_rollback()
	else:
		after = MarketConstraints.scan(plant_scope, deal_id,
			MarketPlants.overrides(spec, deal_id))
	var first := ""
	if not expected.is_empty():
		first = str(expected[0])
	var named := false
	for item in after.get("breaches", []):
		if expected.has(str(item.get("id", ""))):
			named = true
	out["planted"] = plant
	out["expected"] = first
	out["caught"] = named
	out["after"] = after.get("breaches", [])
	if MarketPlants.miss(spec):
		out["control"] = true
		out["ok"] = not named
		MarketSandbox.say("constraints: control %s -> %s %s" % [plant, first,
			"named" if named else "held"])
		return out
	out["ok"] = named
	MarketSandbox.say("constraints: planted %s -> %s %s" % [plant, first,
		"caught" if named else "MISSED"])
	return out


static func _drive_month(_deal_id: String, spec: Dictionary) -> void:
	var club_id := str(PLDatabase.row(
		"SELECT club_id FROM club_finance ORDER BY club_id LIMIT 1;").get("club_id", ""))
	if club_id == "":
		return
	var date := str(PLDatabase.row(
		"SELECT MAX(kickoff) AS day FROM league_fixture;").get("day", ""))
	if date == "":
		date = "2026-08-31"
	if bool(spec.get("red", false)):
		PLDatabase.execute("UPDATE club_finance SET cash = -1 WHERE club_id = ?;", [club_id])
	MarketFinanceFlows.month(date)
	if bool(spec.get("silent", false)):
		PLDatabase.execute("UPDATE club_finance SET in_arrears = 0 WHERE club_id = ?;",
			[club_id])
	if bool(spec.get("gate", false)):
		PLDatabase.execute("UPDATE club_finance SET cash = -1, in_arrears = 1 "
			+ "WHERE club_id = ?;", [club_id])


static func _settle_prizes(season: LeagueSeason) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 2, "
		+ "away_goals = 1 WHERE competition_id = 'PL' AND status <> 'played';")
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	MarketFinanceFlows.season_end(season.save, season.save.season_index())


static func _bench(scope: String, deal_id: String) -> Dictionary:
	var deal_ms := 0.0
	if deal_id != "":
		MarketConstraints.scan("deal", deal_id)
		var runs: Array = []
		for _i in range(9):
			var before := Time.get_ticks_usec()
			MarketConstraints.scan("deal", deal_id)
			runs.append(float(Time.get_ticks_usec() - before) / 1000.0)
		runs.sort()
		deal_ms = float(runs[0])
		MarketSandbox.say("constraints --bench: after_deal samples %s ms" % JSON.stringify(runs))
	var world: Array = []
	for _i in range(3):
		var world_started := Time.get_ticks_usec()
		MarketConstraints.scan(scope, deal_id)
		world.append(float(Time.get_ticks_usec() - world_started) / 1000.0)
	world.sort()
	var world_ms := float(world[0])
	var ok := deal_ms <= 2.0 and world_ms <= 400.0
	MarketSandbox.say("constraints --bench: after_deal %.2f ms, %s %.2f ms" % [deal_ms, scope,
		world_ms])
	return {"ok": ok, "after_deal_ms": deal_ms, "scope_ms": world_ms,
		"deal_bound_ms": 2.0, "world_bound_ms": 400.0}


static func profile(scope: String, deal_id: String) -> Array:
	var out: Array = []
	for _pass in range(3):
		out = []
		for family in MarketConstraints.FAMILIES.get(scope, []):
			var ctx := MarketConstraints.context(scope, deal_id)
			var before := Time.get_ticks_usec()
			family.check(ctx)
			out.append({"family": str(family.resource_path.get_file()),
				"ms": float(Time.get_ticks_usec() - before) / 1000.0})
	return out
