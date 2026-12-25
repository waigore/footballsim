class_name DanishEuropePlayoff
extends RefCounted


const LEAGUE := "DSL"
const CUP := "DBP"
const ISO := "DEN"
const KEY := "europe_playoff_den"
const CHAMP_END := 6
const CLUBS := 12
const LABEL := "ECL PLAY-OFF"


static func runs(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not season.save.actives.has(LEAGUE):
		return false
	return season.record.fixtures.unplayed() == 0


static func settle(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or not season.save.actives.has(LEAGUE):
		return {}
	return build(season, LeagueCupState.winner(CUP))


static func taken(places: Array, cup_winner: String, bound: Dictionary) -> Dictionary:
	var out := {}
	var cups := {}
	if cup_winner != "":
		cups[CUP] = cup_winner
	for cid in LeagueUefa.IDS:
		var comp := str(cid)
		var rows: Variant = bound.get(comp, {})
		if not (rows is Dictionary):
			continue
		var den: Variant = (rows as Dictionary).get(ISO, {})
		if not (den is Dictionary):
			continue
		for key in (den as Dictionary).keys():
			var entry: Dictionary = (den as Dictionary)[key]
			var kind := str(entry.get("slot_kind", "place"))
			if kind == "playoff":
				continue
			for _slot in range(int(entry.get("slots", 0))):
				var pick := LeagueEuropePicks.draw(ISO, str(entry.get("round", key)),
					str(entry.get("source", "base")), kind, places, out, LEAGUE, comp, cups)
				if pick.is_empty():
					continue
				out[str(pick["club"])] = true
	return out


static func taken_for(season: LeagueSeason, places: Array, cup_winner: String) -> Dictionary:
	if season == null or season.save == null:
		return {}
	if str(season.save.meta.get("uefa", "off")) != "on":
		return {}
	var effective := season.save.season_index() + 1
	var bound := LeagueUefaAccess.binding(season.save, effective)
	if bound.is_empty():
		LeagueUefaAccess.bootstrap(season.save, effective)
		bound = LeagueUefaAccess.binding(season.save, effective)
	if bound.is_empty():
		return {}
	return taken(places, cup_winner, bound)


static func pairing(places: Array, taken: Dictionary) -> Dictionary:
	if places.size() < CLUBS:
		return {}
	var host := ""
	for i in range(mini(CHAMP_END, places.size())):
		var club := str(places[i])
		if not taken.has(club):
			host = club
			break
	var guest := ""
	for i in range(CHAMP_END, places.size()):
		var club := str(places[i])
		if not taken.has(club):
			guest = club
			break
	if guest == "":
		return {}
	return {"host": host, "guest": guest, "walkover": host == ""}


static func bands_for(order: Array, cup_winner: String, cups_on: bool = true) -> Dictionary:
	var cup_pos := 0
	for i in range(order.size()):
		if str(order[i]) == cup_winner:
			cup_pos = i + 1
			break
	var host := 4 if not cups_on or (cup_pos >= 1 and cup_pos <= 3) else 3
	var guest := 8 if cup_pos == 7 else 7
	return {"host": host, "guest": guest}


static func band_positions(season: LeagueSeason = null, cup_winner: String = "") -> Array:
	var active := season
	if active == null:
		active = LeagueSeason.active
	if active == null or active.save == null or active.record == null:
		return [] if season != null else [3, 7]
	if not active.save.actives.has(LEAGUE):
		return []
	var table: Array = active.record.standings.table(LEAGUE)
	if table.size() < CLUBS:
		return []
	var order: Array = []
	for row in table:
		order.append(str((row as Dictionary)["club_id"]))
	var winner := cup_winner
	if winner == "":
		winner = LeagueCupState.winner(CUP)
	var cups_on := LeagueCup.country_cups_enabled(active.save, "Denmark")
	var marks := bands_for(order, winner, cups_on)
	return [int(marks["host"]), int(marks["guest"])]


static func build(season: LeagueSeason, cup_winner: String) -> Dictionary:
	if not runs(season):
		return {}
	var table: Array = season.record.standings.table(LEAGUE)
	if table.size() < CLUBS:
		return {}
	var places: Array = []
	for row in table:
		places.append(str((row as Dictionary)["club_id"]))
	var uefa_on := str(season.save.meta.get("uefa", "off")) == "on"
	var marked: Dictionary = taken_for(season, places, cup_winner) if uefa_on \
		else {}
	var pair := pairing(places, marked)
	if pair.is_empty():
		return {}
	var host_id := str(pair.get("host", ""))
	var guest_id := str(pair.get("guest", ""))
	if not uefa_on:
		return _skipped(table, host_id, guest_id, "UEFA OFF")
	if not DutchEuropeanPlayoff.granted(season, ISO):
		return _skipped(table, host_id, guest_id, DutchEuropeanPlayoff.NO_SLOT_REASON)
	if host_id == "":
		return _walkover(table, guest_id)
	var host := LeagueTie.seed_by_club_id(table, host_id)
	var guest := LeagueTie.seed_by_club_id(table, guest_id)
	var tie := LeagueTie.knockout_legs(season, LEAGUE, LABEL, host, guest, 1, true, host_id)
	var winner := str(tie["winner_club_id"])
	var out := _shell([host, guest])
	out["rounds"] = [{"name": LABEL, "ties": [tie]}]
	out["winner_club_id"] = winner
	out["winner_club"] = LeagueTie.club_name(winner)
	out["runner_up_club_id"] = str(tie["loser_club_id"])
	out["text"] = "%s won the Conference League play-off" % LeagueTie.club_name(winner)
	return out


static func _seeds(table: Array, ids: Array) -> Array:
	var out: Array = []
	for raw in ids:
		var club_id := str(raw)
		if club_id == "":
			continue
		out.append(LeagueTie.seed_by_club_id(table, club_id))
	return out


static func _walkover(table: Array, guest_id: String) -> Dictionary:
	var out := _shell(_seeds(table, [guest_id]))
	out["walkover"] = true
	out["winner_club_id"] = guest_id
	out["winner_club"] = LeagueTie.club_name(guest_id)
	out["text"] = "%s took the Conference League play-off by walkover" \
		% LeagueTie.club_name(guest_id)
	return out


static func _shell(seeds: Array) -> Dictionary:
	return {
		"id": "europe_playoff:" + LEAGUE,
		"competition": LEAGUE,
		"name": "CONFERENCE LEAGUE PLAY-OFF",
		"format": "danish_europe_playoff",
		"field": seeds,
		"rounds": [],
		"winner_club_id": "",
		"winner_club": "",
		"runner_up_club_id": "",
		"text": "",
		"band": true,
		"skipped": false,
		"walkover": false,
	}


static func _skipped(table: Array, host_id: String, guest_id: String, reason: String) -> Dictionary:
	var out := _shell(_seeds(table, [host_id, guest_id]))
	out["text"] = "not played — %s" % reason
	out["skipped"] = true
	out["reason"] = reason
	return out
