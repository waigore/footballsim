class_name LeagueCupActive
extends RefCounted


const SCOTTISH := ["SCUP", "SLC"]
const SCOTTISH_LEAGUES := ["SPL", "SCH", "SL1", "SL2"]
const GREEK := ["GFC", "GSC"]
const GREEK_LEAGUES := ["GSL", "GSL2"]


static func ids(save: LeagueSave) -> Array:
	var out := LeagueCup.active_ids(save)
	if not LeagueCup.cups_enabled(save) and not (save != null and save.is_world()):
		return out
	_attach(out, save, "Scotland", SCOTTISH_LEAGUES, SCOTTISH)
	_attach(out, save, "Greece", GREEK_LEAGUES, GREEK)
	for cid in sourced(save):
		if not out.has(cid):
			out.append(cid)
	return out


static func sourced(save: LeagueSave) -> Array:
	var out: Array = []
	var world := save != null and save.is_world()
	if not LeagueCup.cups_enabled(save) and not world:
		return out
	if world:
		for row in PLRepository.shared().cups():
			var sourced_id := str(row.get("id", ""))
			if CupEntrantSources.owns(sourced_id):
				out.append(sourced_id)
		return out
	var full := save.full_actives()
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		if not LeagueCup.country_cups_enabled(save, str(row.get("country", ""))):
			continue
		if CupEntrantSources.active(full, cid):
			out.append(cid)
	return out


static func _attach(out: Array, save: LeagueSave, country: String,
		leagues: Array, cups: Array) -> void:
	if not LeagueCup.country_cups_enabled(save, country):
		return
	var full := save.full_actives()
	var active := false
	for league_id in leagues:
		if full.has(league_id):
			active = true
			break
	if not active:
		return
	for competition_id in cups:
		if not out.has(competition_id):
			out.append(competition_id)
