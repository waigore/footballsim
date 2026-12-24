class_name CompetitionProjectionAfc
extends RefCounted


const COUNTRY := "Australia"
const CUP := "AUC"
const ELIGIBLE := "AUS"
const ELITE := "ACLE"
const TWO := "ACL2"
const TOP := 3
const LEAGUE := "ALM"


static func applies(competition_id: String) -> bool:
	return LeagueTiers.country_of(competition_id) == COUNTRY \
		and LeagueTiers.tier_of(competition_id) == 0


static func entries(season: LeagueSeason, rows: Array) -> Dictionary:
	if CompetitionProjectionAfcLive.runs(season):
		return CompetitionProjectionAfcLive.entries(season, ELIGIBLE, rows)
	var out: Dictionary = {}
	var eligible := _eligible(rows)
	if eligible.size() > 0:
		out[eligible[0]] = CompetitionProjectionAsia.pick(ELITE, "LS", "LEAGUE STAGE",
			"HIGHEST ELIGIBLE AUSTRALIAN CLUB")
	if eligible.size() > 1:
		out[eligible[1]] = CompetitionProjectionAsia.pick(ELITE, "PO", "PLAY-OFF",
			"NEXT ELIGIBLE AUSTRALIAN CLUB")
	var holder := two_holder(season, eligible)
	if holder != "" and not out.has(holder):
		var why := "AUSTRALIA CUP WINNER" if holder == cup_winner(season) \
			else "PASSED DOWN THE LADDER"
		out[holder] = CompetitionProjectionAsia.pick(TWO, "GS", "GROUP STAGE", why)
	return out


static func places(season: LeagueSeason, rows: Array) -> Array:
	return CompetitionProjectionAsia.listed(entries(season, rows), rows)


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
	return CompetitionProjectionAsia.cup_on(season, CUP)


static func cup_winner(season: LeagueSeason) -> String:
	return CompetitionProjectionAsia.cup_winner(season, CUP)


static func notes(season: LeagueSeason, rows: Array) -> Array:
	var live := CompetitionProjectionAfcLive.runs(season)
	var out: Array = [CompetitionProjectionAsia.DISPLAY]
	if live:
		out = [CompetitionProjectionAfcLive.feeds(season, LEAGUE)]
	for i in mini(TOP, rows.size()):
		var club := str((rows[i] as Dictionary).get("club_id", ""))
		if not _is_eligible(club):
			out.append("%s · NZL · INELIGIBLE FOR AFC" % LeagueUefa.club_name(club))
	if live:
		out.append_array(CompetitionProjectionAfcLive.notes(season, ELIGIBLE, LEAGUE).slice(1))
		return out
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
	for club in CompetitionProjectionAsia.ids(rows):
		if _is_eligible(str(club)):
			out.append(str(club))
	return out


static func _is_eligible(club_id: String) -> bool:
	return str(PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id])
		.get("country", "")) == ELIGIBLE and not _is_stub(club_id)


static func _is_stub(club_id: String) -> bool:
	return int(PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [club_id])
		.get("stub", 0)) == 1
