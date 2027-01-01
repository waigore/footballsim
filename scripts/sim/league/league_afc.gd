class_name LeagueAfc
extends RefCounted


const ELITE := "ACLE"
const TWO := "ACL2"
const IDS := [ELITE, TWO]
const PRELIM := "PS"
const LEAGUE_STAGE := "LS"
const GROUP_STAGE := "GS"
const FINAL := "F"
const WEST := "west"
const EAST := "east"
const ZONES := [WEST, EAST]
const HOLDER_META := "afc_holder:%s"
const BADGE := {
	"PS": "PRELIMINARY", "LS": "LEAGUE STAGE", "GS": "GROUP STAGE", "R16": "R16",
	"QF": "QUARTER-FINAL", "SF": "SEMI-FINAL", "F": "FINAL",
}


static func active_ids(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("afc", "off")) != "on":
		return []
	if not LeagueContinental.has_full_region(save, "asia_oceania"):
		return []
	var out: Array = []
	for cid in IDS:
		if CompetitionRules.is_continental(str(cid)):
			out.append(cid)
	return out


static func runs(save: LeagueSave) -> bool:
	return not active_ids(save).is_empty()


static func available() -> bool:
	return CompetitionRules.is_continental(ELITE)


static func is_afc(competition_id: String) -> bool:
	return IDS.has(competition_id)


static func rules(competition_id: String) -> Dictionary:
	return CompetitionRules.rules(competition_id)


static func round_ids(competition_id: String) -> Array:
	return CompetitionRules.round_ids(competition_id)


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	return CompetitionRules.round_rule(competition_id, round_id)


static func first_round(competition_id: String) -> String:
	return LeagueContinental.first_round(competition_id)


static func table_stage(competition_id: String) -> String:
	if competition_id == ELITE:
		return LEAGUE_STAGE
	if competition_id == TWO:
		return GROUP_STAGE
	return ""


static func is_table_fixture(fixture: Dictionary) -> bool:
	var cid := str(fixture.get("competition_id", ""))
	return is_afc(cid) and str(fixture.get("stage", "")) == table_stage(cid)


static func entrants(competition_id: String, round_id: String) -> Array:
	return LeagueCup.entrants(competition_id, round_id)


static func drops(competition_id: String, round_id: String) -> Array:
	return CompetitionRules.drops(competition_id, round_id)


static func zone_date(rule: Dictionary, zone: String) -> String:
	var dates: Variant = rule.get("zone_dates", {})
	if dates is Dictionary and str((dates as Dictionary).get(zone, "")) != "":
		return str((dates as Dictionary)[zone])
	return str(rule.get("date", ""))


static func holder(save: LeagueSave, competition_id: String) -> String:
	if save != null and save.meta.has(HOLDER_META % competition_id):
		return str(save.meta[HOLDER_META % competition_id])
	var table: Variant = rules(ELITE).get("holders_2026", {})
	if table is Dictionary:
		return str((table as Dictionary).get(competition_id, ""))
	return ""


static func has_stage(competition_id: String, round_id: String) -> bool:
	return LeagueContinental.has_stage(competition_id, round_id, table_stage(competition_id))


static func stage_complete(competition_id: String, round_id: String) -> bool:
	return LeagueContinental.stage_complete(competition_id, round_id,
		table_stage(competition_id))


static func stage_of(competition_id: String) -> String:
	return LeagueContinental.stage_of(competition_id, table_stage(competition_id))


static func badge(round_id: String) -> String:
	return str(BADGE.get(round_id, CompetitionRules.badge(round_id)))


static func stage_label(competition_id: String) -> String:
	if LeagueAfcDraw.awaiting():
		return "DRAW " + FixtureCalendar.day_label(LeagueAfcDraw.draw_date())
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
	if stage != table_stage(competition_id):
		return LeagueContinental.alive_from_ties(competition_id, stage)
	return LeagueContinental.table_stage_alive(competition_id, stage)


static func card(save: LeagueSave, competition_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	return {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"stage": stage_label(competition_id),
		"alive": alive(competition_id),
		"next": LeagueContinental.next_night(save, competition_id),
	}


static func tonight(save: LeagueSave) -> Array:
	return LeagueContinental.tonight_for(save, active_ids(save))


static func honours(save: LeagueSave) -> Array:
	return LeagueContinental.honours_for(save, active_ids(save), true)
