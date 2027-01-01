class_name LeagueConmebol
extends RefCounted


const IDS := ["LIB", "SUD", "REC"]
const GROUP_STAGE := "GS"
const QUALIFYING := ["F1", "F2", "F3"]
const KNOCKOUT := ["KOPO", "R16", "QF", "SF", "F"]


static func active_ids(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("conmebol", "off")) != "on":
		return []
	if not LeagueContinental.has_full_region(save, "south_america"):
		return []
	var out: Array = []
	for cid in IDS:
		if PLRepository.shared().competition_kind(cid) == "continental":
			out.append(cid)
	return out


static func runs(save: LeagueSave) -> bool:
	return not active_ids(save).is_empty()


static func available() -> bool:
	return not PLRepository.shared().competition("LIB").is_empty()


static func rounds(competition_id: String) -> Array:
	return CompetitionRules.rounds(competition_id)


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	return CompetitionRules.round_rule(competition_id, round_id)


static func round_ids(competition_id: String) -> Array:
	return CompetitionRules.round_ids(competition_id)


static func first_round(competition_id: String) -> String:
	return LeagueContinental.first_round(competition_id)


static func table_stage(competition_id: String) -> String:
	return GROUP_STAGE if IDS.has(competition_id) and competition_id != "REC" else ""


static func is_table_fixture(fixture: Dictionary) -> bool:
	var cid := str(fixture.get("competition_id", ""))
	return table_stage(cid) != "" and str(fixture.get("stage", "")) == table_stage(cid)


static func group_stage(competition_id: String) -> Dictionary:
	var data: Variant = LeagueCup.rules(competition_id).get("group_stage", {})
	return data if data is Dictionary else {}


static func group_count(competition_id: String) -> int:
	return int(group_stage(competition_id).get("groups", 8))


static func group_size(competition_id: String) -> int:
	return int(group_stage(competition_id).get("size", 4))


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueCup.entrants(competition_id, round_id)


static func drops(competition_id: String, round_id: String) -> Array:
	return CompetitionRules.drops(competition_id, round_id)


static func has_stage(competition_id: String, round_id: String) -> bool:
	return LeagueContinental.has_stage(competition_id, round_id, table_stage(competition_id))


static func stage_complete(competition_id: String, round_id: String) -> bool:
	return LeagueContinental.stage_complete(competition_id, round_id,
		table_stage(competition_id))


static func stage_of(competition_id: String) -> String:
	return LeagueContinental.stage_of(competition_id, table_stage(competition_id))


static func badge(round_id: String) -> String:
	return CompetitionRules.badge(round_id)


static func stage_label(competition_id: String) -> String:
	var stage := stage_of(competition_id)
	if stage == "":
		return "NOT DRAWN"
	if stage_complete(competition_id, stage):
		return badge(stage) + " · COMPLETE"
	return badge(stage)


static func alive(competition_id: String) -> int:
	var stage := stage_of(competition_id)
	if stage == "":
		return 0
	if stage == table_stage(competition_id):
		return LeagueContinental.table_stage_alive(competition_id, stage)
	return LeagueContinental.alive_from_ties(competition_id, stage)


static func next_night(save: LeagueSave, competition_id: String = "") -> String:
	return LeagueContinental.next_night(save, competition_id)


static func card(save: LeagueSave, competition_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	return {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"stage": stage_label(competition_id),
		"alive": alive(competition_id),
		"next": next_night(save, competition_id),
	}


static func tonight(save: LeagueSave) -> Array:
	return LeagueContinental.tonight_for(save, active_ids(save))


static func honours(save: LeagueSave) -> Array:
	return LeagueContinental.honours_for(save, active_ids(save), false)
