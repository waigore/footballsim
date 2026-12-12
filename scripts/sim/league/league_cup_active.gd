class_name LeagueCupActive
extends RefCounted


const SCOTTISH := ["SCUP", "SLC"]
const SCOTTISH_LEAGUES := ["SPL", "SCH"]


static func ids(save: LeagueSave) -> Array:
	var out := LeagueCup.active_ids(save)
	if save == null or str(save.meta.get("cups", "off")) != "on":
		return out
	var off := str(save.meta.get("cups_off", ""))
	if ("," + off + ",").find(",Scotland,") >= 0:
		return out
	var active := false
	for league_id in SCOTTISH_LEAGUES:
		if save.actives.has(league_id):
			active = true
			break
	if not active:
		return out
	for competition_id in SCOTTISH:
		if not out.has(competition_id):
			out.append(competition_id)
	return out
