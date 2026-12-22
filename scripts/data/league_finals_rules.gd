class_name LeagueFinalsRules
extends RefCounted


const PREFIX := "FINALS_"
const BYE := "finals_bye"
const ZONE := "finals"
const NAMES := {
	"FINALS_EF": "ELIMINATION FINAL", "FINALS_SF": "SEMI-FINAL", "FINALS_GF": "GRAND FINAL",
}


static func config(competition_id: String) -> Dictionary:
	var row: Variant = LeagueRulesTemplatesCalendar.TEMPLATES.get(competition_id, {})
	if not row is Dictionary:
		return {}
	var finals: Variant = (row as Dictionary).get("finals", {})
	return finals if finals is Dictionary else {}


static func has_finals(competition_id: String) -> bool:
	return not config(competition_id).is_empty()


static func zone(position: int, rules: Dictionary) -> String:
	var finals: Variant = rules.get("finals", {})
	if not finals is Dictionary or position < 1 \
			or position > int((finals as Dictionary).get("qualifiers", 0)):
		return ""
	return BYE if position <= byes(finals) else ZONE


static func byes(finals: Dictionary) -> int:
	var list: Variant = finals.get("rounds", [])
	if not list is Array or (list as Array).is_empty():
		return 0
	var pairs: Variant = ((list as Array)[0] as Dictionary).get("pairs", [])
	var played := (pairs as Array).size() * 2 if pairs is Array else 0
	return maxi(int(finals.get("qualifiers", 0)) - played, 0)


static func bands(rules: Dictionary) -> Array:
	var finals: Variant = rules.get("finals", {})
	if not finals is Dictionary or (finals as Dictionary).is_empty():
		return []
	return [BYE, ZONE] if byes(finals) > 0 else [ZONE]


static func is_stage(stage: String) -> bool:
	return stage.begins_with(PREFIX)


static func is_fixture(fixture: Dictionary) -> bool:
	return is_stage(str(fixture.get("stage", "")))


static func rounds(competition_id: String) -> Array:
	var list: Variant = config(competition_id).get("rounds", [])
	return list if list is Array else []


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	if not is_stage(round_id):
		return {}
	var finals := config(competition_id)
	for raw in rounds(competition_id):
		var row: Dictionary = raw
		if str(row.get("stage", "")) != round_id:
			continue
		return {"id": round_id, "legs": int(row.get("legs", 1)),
			"extra_time": bool(finals.get("extra_time", true)),
			"away_goals": bool(finals.get("away_goals", false)), "decider": "extra_time"}
	return {}


static func rule_for(found: Dictionary, competition_id: String, round_id: String) -> Dictionary:
	return found if not found.is_empty() else round_rule(competition_id, round_id)


static func next_stage(competition_id: String, round_id: String) -> String:
	var all := rounds(competition_id)
	for i in range(all.size() - 1):
		if str((all[i] as Dictionary).get("stage", "")) == round_id:
			return str((all[i + 1] as Dictionary).get("stage", ""))
	return ""
