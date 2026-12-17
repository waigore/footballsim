class_name LeagueCupActive
extends RefCounted


const SCOTTISH := ["SCUP", "SLC"]
const SCOTTISH_LEAGUES := ["SPL", "SCH"]
const GREEK := ["GFC", "GSC"]
const GREEK_LEAGUES := ["GSL", "GSL2"]


static func ids(save: LeagueSave) -> Array:
	var out := LeagueCup.active_ids(save)
	if save == null or str(save.meta.get("cups", "off")) != "on":
		return out
	var off := str(save.meta.get("cups_off", ""))
	_attach(out, save, off, "Scotland", SCOTTISH_LEAGUES, SCOTTISH)
	_attach(out, save, off, "Greece", GREEK_LEAGUES, GREEK)
	return out


static func _attach(out: Array, save: LeagueSave, off: String, country: String,
		leagues: Array, cups: Array) -> void:
	if ("," + off + ",").find("," + country + ",") >= 0:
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
