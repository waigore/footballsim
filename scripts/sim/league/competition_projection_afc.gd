class_name CompetitionProjectionAfc
extends RefCounted


const COUNTRY := "Australia"
const CUP := "AUC"
const ELIGIBLE := "AUS"
const ELITE := "ACLE"
const TWO := "ACL2"
const TOP := 3
const DISPLAY := "ASIAN PLACES ARE DISPLAY ONLY · NO AFC COMPETITION IS PLAYED"


static func applies(competition_id: String) -> bool:
	return LeagueTiers.country_of(competition_id) == COUNTRY \
		and LeagueTiers.tier_of(competition_id) == 0


static func entries(season: LeagueSeason, rows: Array) -> Dictionary:
	var out: Dictionary = {}
	var eligible := _eligible(rows)
	if eligible.size() > 0:
		out[eligible[0]] = pick(ELITE, "LS", "LEAGUE STAGE", "HIGHEST ELIGIBLE AUSTRALIAN CLUB")
	if eligible.size() > 1:
		out[eligible[1]] = pick(ELITE, "PO", "PLAY-OFF", "NEXT ELIGIBLE AUSTRALIAN CLUB")
	var holder := two_holder(season, eligible)
	if holder != "" and not out.has(holder):
		var why := "AUSTRALIA CUP WINNER" if holder == cup_winner(season) \
			else "PASSED DOWN THE LADDER"
		out[holder] = pick(TWO, "GS", "GROUP STAGE", why)
	return out


static func places(season: LeagueSeason, rows: Array) -> Array:
	return listed(entries(season, rows), rows)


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


static func _place(pick: Dictionary, club: String, position: int, name: String) -> Dictionary:
	return {"position": position, "club": name, "club_id": club,
		"reason": "%s %s" % [str(pick["comp"]), str(pick["round"])]}


static func two_holder(season: LeagueSeason, eligible: Array) -> String:
	var winner := cup_winner(season)
	var passed := str(eligible[TOP - 1]) if eligible.size() >= TOP else ""
	if not cup_on(season):
		return passed
	if winner == "":
		return ""
	if not _is_eligible(winner):
		return winner if _is_stub(winner) else passed
	if eligible.slice(0, TOP - 1).has(winner):
		return passed
	return winner


static func cup_on(season: LeagueSeason) -> bool:
	return CompetitionProjectionCups.cup_active(season, CUP)


static func cup_winner(season: LeagueSeason) -> String:
	return CompetitionProjectionCups.cup_winner(season, CUP)


static func acl_two_holder(order: Array, seeded: int, cups: bool, winner: String) -> String:
	var passed := str(order[seeded]) if order.size() > seeded else ""
	if not cups:
		return passed
	if winner == "":
		return ""
	return passed if order.slice(0, seeded).has(winner) else winner


static func notes(season: LeagueSeason, rows: Array) -> Array:
	var out: Array = [DISPLAY]
	for i in mini(TOP, rows.size()):
		var club := str((rows[i] as Dictionary).get("club_id", ""))
		if not _is_eligible(club):
			out.append("%s · NZL · INELIGIBLE FOR AFC" % LeagueUefa.club_name(club))
	if not cup_on(season):
		out.append("AUSTRALIA CUP OFF · ACL TWO PASSES TO THE 3RD ELIGIBLE CLUB")
		return out
	var winner := cup_winner(season)
	if winner == "":
		out.append("ACL TWO · AUSTRALIA CUP WINNER TO BE DECIDED")
	elif _is_stub(winner):
		out.append("ACL TWO · %s · AUSTRALIA CUP WINNER" % LeagueUefa.club_name(winner))
	return out


static func _eligible(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		var club := str((row as Dictionary).get("club_id", ""))
		if _is_eligible(club):
			out.append(club)
	return out


static func _is_eligible(club_id: String) -> bool:
	return str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id])
		.get("country", "")) == ELIGIBLE and not _is_stub(club_id)


static func _is_stub(club_id: String) -> bool:
	return int(PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [club_id])
		.get("stub", 0)) == 1


static func pick(comp: String, round_id: String, label: String, reason: String) -> Dictionary:
	return {"comp": comp, "round": round_id, "round_label": label, "reason": reason,
		"kind": "afc", "provisional": false}
