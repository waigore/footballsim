class_name KoreaSchedule
extends RefCounted


const TOP := "KL1"
const SECOND := "KL2"
const SPLIT_BY := "10-18"


static func handles(competition_id: String) -> bool:
	return competition_id == TOP or competition_id == SECOND


static func build(mode: String, rules: Dictionary, seed: int, competition_id: String,
		align_years: int = 0) -> Array:
	if not handles(competition_id):
		return []
	if mode == "real":
		var rows := FixtureCalendar.real_rows(competition_id, align_years)
		if not rows.is_empty():
			return FixtureRounds.pre_split(rows) if competition_id == TOP else rows
	return FixtureRounds.split_pre_split(TeamData.team_ids(competition_id),
		window(rules, competition_id), seed, competition_id)


static func window(rules: Dictionary, competition_id: String) -> Dictionary:
	var out := rules.duplicate()
	var start := str(rules.get("season_start", ""))
	if competition_id != TOP or start.length() < 4:
		return out
	var cut := "%s-%s" % [start.left(4), SPLIT_BY]
	if str(rules.get("season_end", cut)) > cut:
		out["season_end"] = cut
	return out
