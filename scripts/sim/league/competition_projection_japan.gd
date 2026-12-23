class_name CompetitionProjectionJapan
extends RefCounted


const TOP := "J1L"
const CUP := "EMPC"
const ELITE := "ACLE"
const ELITE_PO := "ACLE PO"
const TWO := "ACL2"
const DISPLAY := CompetitionProjectionAfc.DISPLAY


static func applies(competition_id: String) -> bool:
	return competition_id == TOP


static func places(rules: Dictionary) -> Dictionary:
	var afc: Variant = rules.get("afc", {})
	var table: Dictionary = afc if afc is Dictionary else {}
	return {"elite": int(table.get(ELITE, 3)), "play_off": int(table.get(ELITE_PO, 1))}


static func entries(season: LeagueSeason, rows: Array) -> Dictionary:
	var spec := places(season.save.rules_for(TOP) if season != null else {})
	var ids := _ids(rows)
	var elite := int(spec["elite"])
	var seeded := elite + int(spec["play_off"])
	var out: Dictionary = {}
	for i in mini(elite, ids.size()):
		out[ids[i]] = CompetitionProjectionAfc.pick(ELITE, "LS", "LEAGUE STAGE",
			"J1 TOP %d" % elite)
	for i in range(elite, mini(seeded, ids.size())):
		out[ids[i]] = CompetitionProjectionAfc.pick(ELITE, "PS", "PRELIMINARY STAGE / ACL2",
			"J1 %s · A DEFEAT DROPS TO ACL TWO" % LeagueEuropePicks.ordinal(i + 1))
	var winner := cup_winner(season)
	var holder := two_holder(ids, seeded, cup_on(season), winner)
	if holder != "" and not out.has(holder):
		var why := "EMPEROR'S CUP WINNER" if holder == winner else "PASSED DOWN THE TABLE"
		out[holder] = CompetitionProjectionAfc.pick(TWO, "GS", "GROUP STAGE", why)
	return out


static func two_holder(ids: Array, seeded: int, cups: bool, winner: String) -> String:
	return CompetitionProjectionAfc.acl_two_holder(ids, seeded, cups, winner)


static func cup_on(season: LeagueSeason) -> bool:
	return CompetitionProjectionCups.cup_active(season, CUP)


static func cup_winner(season: LeagueSeason) -> String:
	return CompetitionProjectionCups.cup_winner(season, CUP)


static func notes(season: LeagueSeason, rows: Array) -> Array:
	var out: Array = [DISPLAY]
	if not cup_on(season):
		out.append("EMPEROR'S CUP OFF · ACL TWO PASSES TO J1 5TH")
		return out
	var winner := cup_winner(season)
	if winner == "":
		out.append("ACL TWO · EMPEROR'S CUP WINNER TO BE DECIDED")
	elif not _ids(rows).has(winner):
		out.append("ACL TWO · %s · EMPEROR'S CUP WINNER" % LeagueUefa.club_name(winner))
	return out


static func _ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary).get("club_id", "")))
	return out
