class_name CompetitionProjectionAsia
extends RefCounted


const DISPLAY := "ASIAN PLACES ARE DISPLAY ONLY · NO AFC COMPETITION IS PLAYED"


static func applies(competition_id: String) -> bool:
	return CompetitionProjectionAfc.applies(competition_id) \
		or CompetitionProjectionJapan.applies(competition_id) \
		or CompetitionProjectionKorea.applies(competition_id)


static func entries(season: LeagueSeason, competition_id: String, rows: Array) -> Dictionary:
	if CompetitionProjectionAfc.applies(competition_id):
		return CompetitionProjectionAfc.entries(season, rows)
	if CompetitionProjectionJapan.applies(competition_id):
		return CompetitionProjectionJapan.entries(season, rows)
	if CompetitionProjectionKorea.applies(competition_id):
		return CompetitionProjectionKorea.entries(season, rows)
	return {}


static func notes(season: LeagueSeason, competition_id: String, rows: Array) -> Array:
	if CompetitionProjectionAfc.applies(competition_id):
		return CompetitionProjectionAfc.notes(season, rows)
	if CompetitionProjectionJapan.applies(competition_id):
		return CompetitionProjectionJapan.notes(season, rows)
	if CompetitionProjectionKorea.applies(competition_id):
		return CompetitionProjectionKorea.notes(season, rows)
	return []


static func places(season: LeagueSeason, competition_id: String, rows: Array) -> Array:
	if not applies(competition_id):
		return []
	return listed(entries(season, competition_id, rows), rows)


static func pick(comp: String, round_id: String, label: String, reason: String) -> Dictionary:
	return {"comp": comp, "round": round_id, "round_label": label, "reason": reason,
		"kind": "afc", "provisional": false}


static func ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary).get("club_id", "")))
	return out


static func cup_on(season: LeagueSeason, cup: String) -> bool:
	return season != null and LeagueCupActive.ids(season.save).has(cup)


static func cup_winner(season: LeagueSeason, cup: String) -> String:
	return LeagueCupState.winner(cup) if cup_on(season, cup) else ""


static func pass_down(ids_list: Array, seeded: int, cups: bool, winner: String) -> String:
	var next_place := str(ids_list[seeded]) if ids_list.size() > seeded else ""
	if not cups:
		return next_place
	if winner == "":
		return ""
	return next_place if ids_list.slice(0, seeded).has(winner) else winner


static func seeded_entries(order: Array, elite: int, playoff: int, top_reason: String,
		prefix: String) -> Dictionary:
	var out: Dictionary = {}
	var seeded := elite + playoff
	for place in range(mini(elite, order.size())):
		out[order[place]] = pick("ACLE", "LS", "LEAGUE STAGE", top_reason)
	for place in range(elite, mini(seeded, order.size())):
		out[order[place]] = pick("ACLE", "PS", "PRELIMINARY STAGE / ACL2",
			"%s %s · A DEFEAT DROPS TO ACL TWO" % [prefix, ordinal(place + 1)])
	return out


static func listed(chosen: Dictionary, rows: Array) -> Array:
	var picks := chosen.duplicate()
	var out: Array = []
	for row in rows:
		var club := str((row as Dictionary).get("club_id", ""))
		if picks.has(club):
			out.append(_place(picks[club], club, int((row as Dictionary).get("position", 0)),
				str((row as Dictionary).get("club_name", ""))))
			picks.erase(club)
	for club in picks:
		out.append(_place(picks[club], str(club), 0, LeagueTie.club_name(str(club))))
	return out


static func _place(pick_row: Dictionary, club: String, position: int, name: String) -> Dictionary:
	return {"position": position, "club": name, "club_id": club,
		"reason": "%s %s" % [str(pick_row["comp"]), str(pick_row["round"])]}


static func ordinal(place: int) -> String:
	return LeagueEuropePicks.ordinal(place)
