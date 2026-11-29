extends RefCounted

## The move verb: a mid-season mover keeps a stat line for both clubs.
## No AI, no news feed and no UI is loaded; the deal engine, the report ledger
## and the history module are the whole world.
##
##   godot --headless --path . --script res://tools/market_sim.gd -- move \
##     --midseason --clubs 20 --seed 7054


static func run(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "7054"))
	var wanted := mini(maxi(int(options.get("clubs", "20")), 2), 20)
	var season := LeagueSeason.create("Move Sandbox", "generated", "fixture_days", seed_value,
		["PL"], false)
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT ?;", [wanted]):
		clubs.append(str(row["id"]))
	if clubs.size() < 2:
		season.close()
		return {"ok": false, "reason": "the save has fewer than two clubs"}
	var from := str(clubs[0])
	var to := str(clubs[1])
	var player := _starter(from)
	if player == "":
		season.close()
		return {"ok": false, "reason": "no starter at %s" % from}
	var first := _play_first(season, from)
	var before := _lines(player)
	var date := str(options.get("date", "2026-08-20"))
	var contract := MarketDealRecords.active_contract(player)
	var terms := {"fee": int(options.get("fee", "5000000")),
		"wage": int(contract.get("wage", 5000)), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var opened := MarketDeals.propose(season.save, from, to, player, terms, date)
	var done := MarketDeals.force(str(opened.get("deal", "")), date)
	var moved := str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player]).get("club_id", ""))
	var second := _play_first(season, to)
	season.record.report.add_player_line(player, to,
		{"apps": 1, "goals": 0, "assists": 0, "yellow": 0, "red": 0})
	var after := _lines(player)
	var history := PLDatabase.rows(
		"SELECT club_id, from_date, to_date FROM player_history WHERE player_id = ? "
		+ "AND kind = 'spell' ORDER BY id;", [player])
	var seen := {}
	for line in after:
		if int(line.get("apps", 0)) > 0:
			seen[str(line.get("club_id", ""))] = true
	var ok := moved == to and seen.has(from) and seen.has(to) and not history.is_empty()
	print("move: %s from %s to %s on %s (%s)" % [player, from, to, date,
		str(done.get("state", ""))])
	print("before: %s" % JSON.stringify(before))
	print("after:  %s" % JSON.stringify(after))
	print("history: %s" % JSON.stringify(history))
	if not first.is_empty() or not second.is_empty():
		print("fixtures: %s / %s" % [str(first.get("id", "none")),
			str(second.get("id", "none"))])
	season.close()
	return {
		"ok": ok,
		"player": player,
		"from": from,
		"to": to,
		"moved": moved,
		"lines": after,
		"clubs": seen.keys(),
		"history": history,
	}


static func _starter(club_id: String) -> String:
	var xi := StrongestXI.pick(TeamData.get_team(club_id), "PL")
	for p in xi:
		var id := str(p.get("id", ""))
		if id != "" and not MarketDealRecords.active_contract(id).is_empty():
			return id
	return ""


static func _play_first(season: LeagueSeason, club_id: String) -> Dictionary:
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND status <> 'played' "
		+ "AND (home_club_id = ? OR away_club_id = ?) ORDER BY kickoff, id LIMIT 1;",
		[club_id, club_id])
	if fx.is_empty():
		return {}
	return LeagueSeasonSim.fixture(season, fx)


static func _lines(player_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT club_id, competition_id, season_index, apps, goals, assists FROM "
		+ "league_player_stat WHERE player_id = ? ORDER BY club_id;", [player_id])
