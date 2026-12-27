class_name SwissSchedule
extends RefCounted


const SSL := "SSL"
const SCL := "SCL"


static func handles(competition_id: String) -> bool:
	return competition_id == SSL or competition_id == SCL


static func build(mode: String, rules: Dictionary, seed: int, competition_id: String) -> Array:
	if not handles(competition_id):
		return []
	var rows: Array = []
	if mode == "real":
		rows = FixtureCalendar.real_rows(competition_id)
		if competition_id == SSL:
			rows = ScottishSchedule.pre_split(rows)
	if rows.is_empty():
		var ids := TeamData.team_ids(competition_id)
		if competition_id == SSL:
			rows = ScottishSchedule.split_pre_split(ids, rules, seed, competition_id)
		else:
			rows = ScottishSchedule.quadruple(ids, rules, seed, competition_id)
	return rows
