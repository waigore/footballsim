class_name CompetitionProjectionAfcContinental
extends RefCounted


const ENTRY_ROUNDS := {"ACLE": ["LS", "PS"], "ACL2": ["GS", "PS"]}
const LABELS := {"ACLE": "AFC CHAMPIONS LEAGUE ELITE", "ACL2": "AFC CHAMPIONS LEAGUE TWO"}
const NOTES := {
	"ACLE": [
		"WEST AND EAST MEET ONLY IN THE CENTRALISED FINALS",
		"16 CLUBS IN EACH ZONE PLAY EIGHT MATCHES · TOP 8 ADVANCE",
	],
	"ACL2": [
		"WEST AND EAST MEET ONLY IN THE FINAL",
		"EIGHT GROUPS OF FOUR · TOP 2 ADVANCE",
	],
}


static func runs(season: LeagueSeason) -> bool:
	return season != null and season.save != null and LeagueAfc.runs(season.save)


static func field(season: LeagueSeason, competition_id: String) -> Array:
	var out: Array = []
	if not runs(season):
		return out
	var planned: Dictionary = LeagueAfcEntries.plan(season.save)
	var by_round: Variant = (planned.get("roles", {}) as Dictionary).get(competition_id, {})
	if not (by_round is Dictionary):
		return out
	for source in ENTRY_ROUNDS.get(competition_id, []):
		var round_id := str(source)
		for club in ((by_round as Dictionary).get(round_id, []) as Array):
			out.append({
				"club_id": str(club),
				"competition": competition_id,
				"round": round_id,
				"round_label": LeagueAfc.badge(round_id),
				"kind": "afc",
				"reason": LeagueAfcSeeds.association_of(str(club)).to_upper(),
				"provisional": false,
			})
	return out


static func notes(season: LeagueSeason, competition_id: String) -> Array:
	var out: Array = [
		"THE FIELD REBUILDS FROM ACTIVE ASIA-OCEANIA TABLES AND CUPS",
		"NO FOREIGN-PLAYER MATCHDAY CAP",
	]
	out.append_array(NOTES.get(competition_id, []))
	if not runs(season):
		out.append(CompetitionProjection.AFC_OFF)
	return out


static func rounds(competition_id: String) -> Array:
	var out: Array = []
	for source in LeagueAfc.round_ids(competition_id):
		var round_id := str(source)
		var rule: Dictionary = CompetitionRules.round_rule(competition_id, round_id)
		var phase := "knockout"
		if round_id == LeagueAfc.PRELIM:
			phase = "qualifying"
		elif round_id == LeagueAfc.LEAGUE_STAGE:
			phase = "league stage"
		elif round_id == LeagueAfc.GROUP_STAGE:
			phase = "group stage"
		out.append({
			"round": round_id,
			"label": str(rule.get("name", LeagueAfc.badge(round_id))).to_upper(),
			"entrants": LeagueAfc.entrants(competition_id, round_id).size(),
			"phase": phase,
		})
	return out


static func shape(competition_id: String) -> Dictionary:
	if competition_id == LeagueAfc.ELITE:
		var stage: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("league_stage", {})
		var elite: Dictionary = stage if stage is Dictionary else {}
		return {"clubs": int(elite.get("clubs", 32)),
			"matchdays": int(elite.get("matches", 8)), "groups": 1}
	var groups: Variant = LeagueAfc.rules(LeagueAfc.TWO).get("group_stage", {})
	var two: Dictionary = groups if groups is Dictionary else {}
	return {"clubs": int(two.get("clubs", 32)),
		"matchdays": int(two.get("matches", 6)), "groups": int(two.get("groups", 8))}
