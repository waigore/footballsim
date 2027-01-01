class_name StatCuratedScopes
extends RefCounted

const ID_CURATED := "C-STAT-09"
const HIDDEN_KEYS := ["potential", "ceiling", "peak_age", "peak"]
const SLOT_CAPS := {"GK": 1, "FB": 2, "CB": 2, "PIVOT": 2, "CAM": 1, "WING": 2, "ST": 1}


static func curated(ctx: Dictionary) -> Array:
	var found: Array = []
	if bool(ctx.get("bad_curated", false)):
		found.append(ConstraintDomain.breach(ID_CURATED,
			"a planted curated board broke the stat hub invariants"))
	if not StatCohortReads.available():
		return found
	var ids: Array = StatCohortIndex.shared().scope_ids("league")
	if ids.is_empty():
		return found
	var scope_id := str(ids[0])
	check_wonderkids(found, scope_id)
	check_best_xi(found, scope_id)
	check_finance(found, scope_id)
	check_wage_position(found, scope_id)
	check_streaks(found, scope_id)
	return found


static func check_wonderkids(found: Array, scope_id: String) -> void:
	var board := StatHubTalent.youngsters("league", scope_id, 1)
	var previous := 999999
	for raw in board.get("rows", []):
		var row: Dictionary = raw
		var overall := int(row.get("ovr", 0))
		var age := int(row.get("age", 0))
		if age < 1 or age > 21:
			found.append(ConstraintDomain.breach(ID_CURATED,
				"%s is %d and should not be on the U21 board" % [str(row.get("id", "")), age]))
		if overall > previous:
			found.append(ConstraintDomain.breach(ID_CURATED,
				"the U21 board is not strictly ordered by visible overall"))
		previous = overall
		for key in HIDDEN_KEYS:
			if row.has(key):
				found.append(ConstraintDomain.breach(ID_CURATED,
					"a wonderkid row exposed %s" % key))
		if found.size() >= 8:
			return


static func check_best_xi(found: Array, scope_id: String) -> void:
	var xi := StatHubBestXI.best_xi("league", scope_id)
	var seen := {}
	var slots := {}
	for raw in xi.get("rows", []):
		var row: Dictionary = raw
		var pid := str(row.get("id", ""))
		if seen.has(pid):
			found.append(ConstraintDomain.breach(ID_CURATED,
				"best XI repeated %s" % pid))
		seen[pid] = true
		for key in HIDDEN_KEYS:
			if row.has(key):
				found.append(ConstraintDomain.breach(ID_CURATED,
					"a best XI row exposed %s" % key))
		var family := str(row.get("slot_family", ""))
		slots[family] = int(slots.get(family, 0)) + 1
	if seen.size() > 11:
		found.append(ConstraintDomain.breach(ID_CURATED,
			"best XI used %d players" % seen.size()))
	for family in slots.keys():
		if int(slots[family]) > int(SLOT_CAPS.get(family, 0)):
			found.append(ConstraintDomain.breach(ID_CURATED,
				"best XI overfilled %s with %d slots" % [family, int(slots[family])]))


static func check_finance(found: Array, scope_id: String) -> void:
	var index := StatCohortIndex.shared()
	var dist := index.distribution("club.net_spend", "league", scope_id)
	if dist.is_empty():
		return
	var values: Variant = dist.get("values", {})
	if not values is Dictionary:
		return
	for raw in (values as Dictionary).keys():
		var cid := str(raw)
		var spend := index.reading("club.transfer_spend", cid, "league")
		var income := index.reading("club.transfer_income", cid, "league")
		var net := index.reading("club.net_spend", cid, "league")
		if spend.is_empty() or income.is_empty() or net.is_empty():
			continue
		var expected := float(spend.get("value", 0.0)) - float(income.get("value", 0.0))
		if absf(float(net.get("value", 0.0)) - expected) > 0.001:
			found.append(ConstraintDomain.breach(ID_CURATED,
				"%s net spend %s is not spend minus income %s" % [
					cid, str(net.get("value", 0.0)), str(expected)]))
		if found.size() >= 8:
			return


static func check_wage_position(found: Array, scope_id: String) -> void:
	var index := StatCohortIndex.shared()
	var clubs := StatCohortReads.eligible_clubs()
	var table := StatCohortReads.season_table()
	var bills := StatCohortReads.club_wage_bill()
	var ranks := wage_ranks(clubs, bills)
	for raw in clubs.keys():
		var cid := str(raw)
		if str((clubs[raw] as Dictionary).get("competition_id", "")) != scope_id:
			continue
		var row: Dictionary = table.get(cid, {})
		var played := float(row.get("played", 0.0))
		var reading := index.reading("club.wage_vs_position", cid, "league")
		if played <= 0.0:
			if not reading.is_empty():
				found.append(ConstraintDomain.breach(ID_CURATED,
					"%s has a wage delta before playing" % cid))
			continue
		var position := float(row.get("position", 0.0))
		if position <= 0.0 or not ranks.has(cid):
			continue
		var expected := float(ranks[cid]) - position
		if reading.is_empty() \
				or absf(float(reading.get("value", -999.0)) - expected) > 0.001:
			found.append(ConstraintDomain.breach(ID_CURATED,
				"%s wage delta does not equal wages rank minus table place" % cid))
		if found.size() >= 8:
			return


static func check_streaks(found: Array, scope_id: String) -> void:
	var index := StatCohortIndex.shared()
	var clubs := StatCohortReads.eligible_clubs()
	for raw in clubs.keys():
		var cid := str(raw)
		if str((clubs[raw] as Dictionary).get("competition_id", "")) != scope_id:
			continue
		var played := index.reading("club.season_played", cid, "league")
		var win := index.reading("club.win_streak", cid, "league")
		var unbeaten := index.reading("club.unbeaten_streak", cid, "league")
		if played.is_empty() or win.is_empty() or unbeaten.is_empty():
			continue
		var won := float(win.get("value", 0.0))
		var without_loss := float(unbeaten.get("value", 0.0))
		var matches := float(played.get("value", 0.0))
		if won > without_loss or without_loss > matches:
			found.append(ConstraintDomain.breach(ID_CURATED,
				"%s streak %s/%s exceeds played %s" % [
					cid, str(won), str(without_loss), str(matches)]))
		if won < 0.0 or without_loss < 0.0:
			found.append(ConstraintDomain.breach(ID_CURATED,
				"%s has a negative streak" % cid))
		if found.size() >= 8:
			return


static func wage_ranks(clubs: Dictionary, bills: Dictionary) -> Dictionary:
	var by_comp := {}
	for raw in clubs.keys():
		var cid := str(raw)
		var comp := str((clubs[raw] as Dictionary).get("competition_id", ""))
		if not by_comp.has(comp):
			by_comp[comp] = []
		(by_comp[comp] as Array).append([cid, float(bills.get(cid, 0.0))])
	var out := {}
	for comp in by_comp.keys():
		var list: Array = by_comp[comp]
		for entry in list:
			var club_id := str(entry[0])
			var bill := float(entry[1])
			var better := 0
			for other in list:
				if float(other[1]) > bill:
					better += 1
			out[club_id] = better + 1
	return out
