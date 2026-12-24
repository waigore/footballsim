class_name CompetitionProjectionJapan
extends RefCounted


const TOP := "J1L"
const CUP := "EMPC"
const ELITE := "ACLE"
const ELITE_PO := "ACLE PO"
const TWO := "ACL2"
const DISPLAY := CompetitionProjectionAsia.DISPLAY


static func applies(competition_id: String) -> bool:
	return competition_id == TOP


static func places(rules: Dictionary) -> Dictionary:
	var afc: Variant = rules.get("afc", {})
	var table: Dictionary = afc if afc is Dictionary else {}
	return {"elite": int(table.get(ELITE, 3)), "play_off": int(table.get(ELITE_PO, 1))}


static func entries(season: LeagueSeason, rows: Array) -> Dictionary:
	if CompetitionProjectionAfcLive.runs(season):
		return CompetitionProjectionAfcLive.entries(season, "JPN", rows)
	var spec := places(season.save.rules_for(TOP) if season != null else {})
	var ids := CompetitionProjectionAsia.ids(rows)
	var elite := int(spec["elite"])
	var seeded := elite + int(spec["play_off"])
	var out := CompetitionProjectionAsia.seeded_entries(ids, elite, int(spec["play_off"]),
		"J1 TOP %d" % elite, "J1")
	var winner := cup_winner(season)
	var holder := two_holder(ids, seeded, cup_on(season), winner)
	if holder != "" and not out.has(holder):
		var why := "EMPEROR'S CUP WINNER" if holder == winner else "PASSED DOWN THE TABLE"
		out[holder] = CompetitionProjectionAsia.pick(TWO, "GS", "GROUP STAGE", why)
	return out


static func two_holder(ids: Array, seeded: int, cups: bool, winner: String) -> String:
	return CompetitionProjectionAsia.pass_down(ids, seeded, cups, winner)


static func cup_on(season: LeagueSeason) -> bool:
	return CompetitionProjectionAsia.cup_on(season, CUP)


static func cup_winner(season: LeagueSeason) -> String:
	return CompetitionProjectionAsia.cup_winner(season, CUP)


static func notes(season: LeagueSeason, rows: Array) -> Array:
	if CompetitionProjectionAfcLive.runs(season):
		return CompetitionProjectionAfcLive.notes(season, "JPN", TOP)
	var out: Array = [DISPLAY]
	if not cup_on(season):
		out.append("EMPEROR'S CUP OFF · ACL TWO PASSES TO J1 5TH")
		return out
	var winner := cup_winner(season)
	if winner == "":
		out.append("ACL TWO · EMPEROR'S CUP WINNER TO BE DECIDED")
	elif not CompetitionProjectionAsia.ids(rows).has(winner):
		out.append("ACL TWO · %s · EMPEROR'S CUP WINNER" % LeagueUefa.club_name(winner))
	return out


static func rule_notes(competition_id: String, rules: Dictionary) -> Array:
	if LeagueTiers.country_of(competition_id) != "Japan":
		return []
	var out: Array = ["J.LEAGUE HEAD-TO-HEAD · ONLY ONCE BOTH MEETINGS ARE PLAYED"]
	if str(rules.get("playoff_format", "")) == JapanPlayoff.FORMAT:
		out.append("J2 · 3RD–6TH SINGLE-LEG PLAY-OFFS · HIGHER SEED HOSTS "
			+ "· LEVEL AFTER 90 → HIGHER SEED · NO EXTRA TIME OR PENALTIES")
	return out
