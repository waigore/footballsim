class_name LeagueAfcTies
extends RefCounted


const FINALS := "finals"
const ZONE_ROUNDS := {
	"ACLE": [LeagueAfc.PRELIM, "R16"],
	"ACL2": [LeagueAfc.PRELIM, "R16", "QF", "SF"],
}
const FINAL_ROUNDS := {
	"ACLE": ["QF", "SF", LeagueAfc.FINAL],
	"ACL2": [LeagueAfc.FINAL],
}


static func sections(competition_id: String, interests: Array = []) -> Array:
	var out: Array = []
	for zone in LeagueAfc.ZONES:
		out.append({"id": str(zone), "rounds": rounds(competition_id,
			ZONE_ROUNDS.get(competition_id, []), str(zone), interests)})
	out.append({"id": FINALS, "rounds": rounds(competition_id,
		FINAL_ROUNDS.get(competition_id, []), "", interests)})
	return out


static func rounds(competition_id: String, round_ids: Array, zone: String,
		interests: Array = []) -> Array:
	var out: Array = []
	for rid in round_ids:
		var round_id := str(rid)
		if not LeagueCup.has_round(competition_id, round_id):
			continue
		var ties := rows(competition_id, round_id, zone, interests)
		if ties.is_empty():
			continue
		var rule := LeagueAfc.round_rule(competition_id, round_id)
		out.append({"id": round_id,
			"title": str(rule.get("name", LeagueAfc.badge(round_id))).to_upper(),
			"date": LeagueAfc.zone_date(rule, zone), "legs": int(rule.get("legs", 1)),
			"complete": LeagueAfc.stage_complete(competition_id, round_id), "ties": ties})
	return out


static func rows(competition_id: String, round_id: String, zone: String,
		interests: Array = []) -> Array:
	var followed := InterestSet.set_of(interests)
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? ORDER BY tie_index;",
			[competition_id, round_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		if zone != "" and LeagueAfcSeeds.zone_of(home) != zone:
			continue
		var winner := str(row["winner_club_id"])
		var legs := legs(competition_id, round_id, int(row["tie_index"]))
		var played := winner != ""
		out.append({
			"index": int(row["tie_index"]), "home": home, "away": away,
			"home_name": LeagueUefa.club_name(home), "away_name": LeagueUefa.club_name(away),
			"home_goals": int(row["home_goals"]), "away_goals": int(row["away_goals"]),
			"winner": winner, "played": played, "legs": legs,
			"fixture": LeagueEuropeTies.open_leg(legs),
			"report_leg": LeagueEuropeTies.last_played(legs),
			"watched": LeagueEuropeTies.watched(legs),
			"followed": followed.has(home) or followed.has(away),
			"agg": LeagueEuropeTies.agg(home, away, int(row["home_goals"]),
				int(row["away_goals"]), played),
			"zone": LeagueAfcSeeds.zone_of(home),
		})
	return out


static func legs(competition_id: String, round_id: String, tie_index: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE id LIKE ? ORDER BY leg;",
			["%s-%s-%s-%02d-%%" % [LeagueAfcKnockout.PREFIX, competition_id, round_id, tie_index]]):
		out.append({"id": str(row["id"]), "home": str(row["home_club_id"]),
			"away": str(row["away_club_id"]), "home_goals": int(row["home_goals"]),
			"away_goals": int(row["away_goals"]), "played": str(row["status"]) == "played",
			"watched": int(row["watched"]), "leg": int(row["leg"]),
			"kickoff": str(row["kickoff"])})
	return out
