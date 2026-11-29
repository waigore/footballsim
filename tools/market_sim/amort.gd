extends RefCounted

## The amortisation walk: one fee over N seasons, posted at each season
## boundary, and the disposal that stops it. No deal engine, no AI and no UI is
## loaded; the schedule table and the ledger are the whole world.
##
##   godot --headless --path . --script res://tools/market_sim.gd -- amort \
##     --fee 10000001 --years 3
##
## --dispose 1 writes the player off after the first season and prints the
## remaining book value instead of slices 2..N.


static func run(options: Dictionary) -> Dictionary:
	var seed_value := int(options.get("seed", "7411"))
	var fee := int(options.get("fee", "40000000"))
	var years := maxi(int(options.get("years", "4")), 1)
	var season := LeagueSeason.create("Amortisation Sandbox", "generated", "fixture_days",
		seed_value, ["PL"], false)
	if season == null:
		return {"ok": false, "reason": "the save could not be created",
			"detail": LeagueSave.last_error}
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
	var start := season.save.current_date()
	var parts := MarketAmortisation.slices(fee, years)
	MarketSandbox.say("amort: %s over %d seasons from %s" % [
		MarketCurrency.format(fee), years, start])
	if parts.is_empty():
		season.close()
		return {"ok": fee <= 0, "reason": "no_fee", "slices": parts, "fee": fee}
	var deal := {
		"id": "deal:amort:walk:1", "to_club_id": club_id, "from_club_id": "",
		"player_id": "", "fee": fee, "years": years,
		"season_index": int(season.save.season_index()),
	}
	MarketAmortisation.schedule(deal, start)
	var dispose := str(options.get("dispose", "")) in ["1", "true", "yes"]
	var labels: Array = []
	var posted: Array = []
	var first := int(season.save.season_index())
	for offset in range(years):
		var index := first + offset
		if dispose and offset == 1:
			var written := MarketAmortisation.dispose(str(deal["id"]), start, index)
			MarketSandbox.say("  disposed after season %d, wrote off %s" % [offset, MarketCurrency.format(written)])
			posted.append(written)
			break
		MarketAmortisation.post_due(club_id, index, start)
		var line := int(PLDatabase.row(
			"SELECT COALESCE(SUM(amount), 0) AS total FROM club_ledger "
			+ "WHERE kind = ? AND deal_id = ? AND season_index = ?;",
			[MarketFinance.KIND_AMORTISATION, str(deal["id"]), index]).get("total", 0))
		posted.append(line)
		labels.append(index)
		MarketSandbox.say("  season %d posts %s" % [index, MarketCurrency.format(line)])
	var total := MarketAmortisation.posted_sum(str(deal["id"]))
	var schedule := MarketAmortisation.rows_of(str(deal["id"]))
	var only_one_shot := int((schedule as Array).size())
	var ok := true
	if not dispose:
		var expected := ""
		for value in parts:
			expected += ("" if expected == "" else " ") + str(value)
		MarketSandbox.say("  slices: %s (sum %d)" % [expected, total])
		ok = total == fee and posted.size() == years and int(posted[0]) == int(parts[0])
		if years > 1:
			ok = ok and int(posted[years - 1]) == int(parts[years - 1])
	else:
		ok = total >= fee
	MarketSandbox.say("amort: %d schedule rows; %s posted across the deal" % [
		only_one_shot, MarketCurrency.format_units(total)])
	season.close()
	return {
		"ok": ok, "fee": fee, "years": years, "slices": parts,
		"posted": posted, "seasons": labels, "rows": only_one_shot,
		"total": total, "disposed": dispose,
	}
