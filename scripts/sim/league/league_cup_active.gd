class_name LeagueCupActive
extends RefCounted


const SCOTTISH := ["SCUP", "SLC"]
const SCOTTISH_LEAGUES := ["SPL", "SCH"]
const CZECH := ["CZC"]
const CZECH_LEAGUES := ["CZ1", "CZ2"]


static func ids(save: LeagueSave) -> Array:
	var out := LeagueCup.active_ids(save)
	if save == null or str(save.meta.get("cups", "off")) != "on":
		return out
	_append_country(out, save, "Scotland", SCOTTISH_LEAGUES, SCOTTISH)
	_append_country(out, save, "Czechia", CZECH_LEAGUES, CZECH)
	return out


static func _append_country(out: Array, save: LeagueSave, country: String,
		leagues: Array, cups: Array) -> void:
	var off := str(save.meta.get("cups_off", ""))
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
