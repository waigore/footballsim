class_name LeagueCupActive
extends RefCounted


const SCOTTISH := ["SCUP", "SLC"]
const SCOTTISH_LEAGUES := ["SPL", "SCH", "SL1", "SL2"]
const GREEK := ["GFC", "GSC"]
const GREEK_LEAGUES := ["GSL", "GSL2"]


static func ids(save: LeagueSave) -> Array:
	var out := LeagueCup.active_ids(save)
	if not LeagueCup.cups_enabled(save):
		return out
	_attach(out, save, "Scotland", SCOTTISH_LEAGUES, SCOTTISH)
	_attach(out, save, "Greece", GREEK_LEAGUES, GREEK)
	return out


static func _attach(out: Array, save: LeagueSave, country: String,
		leagues: Array, cups: Array) -> void:
	if not LeagueCup.country_cups_enabled(save, country):
		return
	var active := false
	for league_id in leagues:
		if save.actives.has(league_id):
			active = true
			break
	if not active:
		return
	for competition_id in cups:
		if not out.has(competition_id):
			out.append(competition_id)
