class_name CompetitionRules
extends RefCounted


const LEAGUE_STAGE := "LP"
const TIE_STAGE := "TIE"

const CONFEDERATION_IDS := {
	"UEFA": ["UCL", "UEL", "UECL"],
	"CONMEBOL": ["LIB", "SUD", "REC"],
	"AFC": ["ACLE", "ACL2"],
}

const BADGE := {
	"Q1": "Q1", "Q2CH": "Q2", "Q2LP": "Q2", "Q2MP": "Q2",
	"Q3CH": "Q3", "Q3LP": "Q3", "Q3MP": "Q3", "PO": "PLAY-OFF",
	"POCH": "PLAY-OFF", "POLP": "PLAY-OFF", "POMP": "PLAY-OFF",
	"LP": "LEAGUE PHASE", "KOPO": "KO PLAY-OFF", "R16": "R16",
	"QF": "QUARTER-FINAL", "SF": "SEMI-FINAL", "F": "FINAL",
}


static func rules(competition_id: String) -> Dictionary:
	var row := PLRepository.shared().competition(competition_id)
	var data: Variant = row.get("rules", {})
	return data if data is Dictionary else {}


static func kind(competition_id: String) -> String:
	return str(rules(competition_id).get("kind", "league"))


static func is_cup(competition_id: String) -> bool:
	var cup_kind := kind(competition_id)
	return cup_kind == "cup" or cup_kind == "supercup"


static func is_cup_fixture(fixture: Dictionary) -> bool:
	return is_cup(str(fixture.get("competition_id", ""))) \
		and str(fixture.get("stage", "")) != ""


static func is_knockout_tie(competition_id: String, stage: String) -> bool:
	if stage == "" or stage == LEAGUE_STAGE or stage == "GS" or stage == "LS":
		return false
	return is_cup(competition_id) or kind(competition_id) == "continental"


static func is_continental(competition_id: String) -> bool:
	return kind(competition_id) == "continental"


static func confederation(competition_id: String) -> String:
	for confederation in CONFEDERATION_IDS:
		if (CONFEDERATION_IDS[confederation] as Array).has(competition_id):
			return str(confederation)
	return str(rules(competition_id).get("confederation", ""))


static func rounds(competition_id: String) -> Array:
	var list: Variant = rules(competition_id).get("rounds", [])
	return list if list is Array else []


static func round_ids(competition_id: String) -> Array:
	var out: Array = []
	for row in rounds(competition_id):
		out.append(str((row as Dictionary).get("id", "")))
	return out


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	for row in rounds(competition_id):
		if str((row as Dictionary).get("id", "")) == round_id:
			return row
	return {}


static func round_index(competition_id: String, round_id: String) -> int:
	var all := rounds(competition_id)
	for i in range(all.size()):
		if str((all[i] as Dictionary).get("id", "")) == round_id:
			return i
	return -1


static func next_round(competition_id: String, round_id: String) -> String:
	var index := round_index(competition_id, round_id)
	var all := rounds(competition_id)
	if index < 0 or index + 1 >= all.size():
		return ""
	return str((all[index + 1] as Dictionary).get("id", ""))


static func countries() -> Array:
	var out: Array = []
	for row in PLRepository.shared().cups():
		var country := str(row.get("country", ""))
		if country == "" or out.has(country):
			continue
		if not LeagueTiers.countries().has(country):
			continue
		out.append(country)
	return out


static func knockout_position(competition_id: String, round_id: String) -> int:
	var ids := round_ids(competition_id)
	var at := ids.find(round_id)
	if at < 0:
		return 1
	var base := at + 1
	var rules_data := rules(competition_id)
	var stage_index := -1
	for i in range(ids.size()):
		var row := round_rule(competition_id, str(ids[i]))
		if int(row.get("legs", 1)) == 0:
			stage_index = i
			break
	if stage_index < 0 or at <= stage_index:
		return base
	var matches := 0
	for key in ["league_stage", "league_phase", "group_stage"]:
		var phase: Variant = rules_data.get(key, {})
		if phase is Dictionary and not (phase as Dictionary).is_empty():
			matches = int((phase as Dictionary).get("matches", 0))
			if matches <= 0:
				var days: Variant = (phase as Dictionary).get("matchdays", [])
				if days is Array:
					matches = (days as Array).size()
			if matches > 0:
				break
	if matches <= 0:
		return base
	return maxi(base, matches + (at - stage_index))


static func league_phase(competition_id: String) -> Dictionary:
	var data: Variant = rules(competition_id).get("league_phase", {})
	return data if data is Dictionary else {}


static func league_clubs(competition_id: String) -> int:
	return int(league_phase(competition_id).get("clubs", 36))


static func league_matches(competition_id: String) -> int:
	return int(league_phase(competition_id).get("matches", 8))


static func pots(competition_id: String) -> int:
	return int(league_phase(competition_id).get("pots", 4))


static func drops(competition_id: String, round_id: String) -> Array:
	var table: Variant = rules(competition_id).get("drops", {})
	if not (table is Dictionary):
		return []
	var list: Variant = (table as Dictionary).get(round_id, [])
	return list if list is Array else []


static func tier(competition_id: String) -> String:
	var table: Variant = rules(competition_id).get("tier", "")
	return str(table) if table is String else ""


static func badge(round_id: String) -> String:
	return str(BADGE.get(round_id, round_id))
