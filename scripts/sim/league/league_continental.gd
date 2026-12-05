class_name LeagueContinental
extends RefCounted


const UEFA := "UEFA"
const CONMEBOL := "CONMEBOL"

const EUROPE_IDS := ["UCL", "UEL", "UECL"]
const CONMEBOL_IDS := ["LIB", "SUD", "REC"]


static func confederation_of(competition_id: String) -> String:
	if EUROPE_IDS.has(competition_id):
		return UEFA
	if CONMEBOL_IDS.has(competition_id):
		return CONMEBOL
	var rules := LeagueCup.rules(competition_id)
	return str(rules.get("confederation", ""))


static func is_continental(competition_id: String) -> bool:
	return LeagueCup.kind(competition_id) == "continental"


static func ids_of(confederation: String) -> Array:
	if confederation == CONMEBOL:
		return CONMEBOL_IDS.duplicate()
	return EUROPE_IDS.duplicate()


static func active_ids(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueUefa.active_ids(save):
		if confederation_of(str(cid)) == UEFA:
			out.append(str(cid))
	for cid in LeagueConmebol.active_ids(save):
		if confederation_of(str(cid)) == CONMEBOL:
			out.append(str(cid))
	return out


static func active_ids_of(save: LeagueSave, confederation: String) -> Array:
	var out: Array = []
	for cid in active_ids(save):
		if confederation_of(str(cid)) == confederation:
			out.append(str(cid))
	return out


static func honours(save: LeagueSave) -> Array:
	var out: Array = LeagueEurope.honours(save)
	out.append_array(LeagueConmebol.honours(save))
	return out


static func tonight(save: LeagueSave) -> Array:
	var out: Array = LeagueEurope.tonight(save)
	out.append_array(LeagueConmebol.tonight(save))
	return out


static func stage_label(competition_id: String) -> String:
	if confederation_of(competition_id) == CONMEBOL:
		return LeagueConmebol.stage_label(competition_id)
	return LeagueEurope.stage_label(competition_id)
