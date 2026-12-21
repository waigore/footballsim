class_name SeasonHemisphere
extends RefCounted


const EUROPE := "europe"
const SOUTH_AMERICA := "south_america"
const NORWAY := "norway"

const CYCLES := [EUROPE, SOUTH_AMERICA, NORWAY]

const SOUTH_LEAGUES := ["BSA", "BSB", "APD", "APN"]
const CALENDAR_LEAGUES := ["ELS", "OBO"]
const SOUTH_CUPS := ["CDB", "SCB", "CAR", "SCA", "LIB", "SUD", "REC"]
const KEY_LABEL := "season_label_%s"


static func of(competition_id: String) -> String:
	if SOUTH_LEAGUES.has(competition_id):
		return SOUTH_AMERICA
	if CALENDAR_LEAGUES.has(competition_id):
		return NORWAY
	return EUROPE


static func cup_cycle(competition_id: String) -> String:
	return SOUTH_AMERICA if SOUTH_CUPS.has(competition_id) else EUROPE


static func trace_key(hemisphere: String) -> String:
	return "rollover_trace_%s" % hemisphere


static func competitions(season: LeagueSeason, hemisphere: String) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	for cid in season.save.actives:
		if of(str(cid)) == hemisphere:
			out.append(str(cid))
	return out


static func cups(season: LeagueSeason, hemisphere: String) -> Array:
	var out: Array = []
	for cid in _cup_ids(season):
		if cup_cycle(str(cid)) == hemisphere and not out.has(str(cid)):
			out.append(str(cid))
	return out


static func _cup_ids(season: LeagueSeason) -> Array:
	if season == null or season.save == null:
		return []
	var ids: Array = LeagueCupActive.ids(season.save)
	ids.append_array(LeagueUefa.active_ids(season.save))
	ids.append_array(LeagueConmebol.active_ids(season.save))
	return ids


static func cycles(season: LeagueSeason) -> Array:
	var seen := {}
	if season == null or season.save == null:
		return []
	for cid in season.save.actives:
		seen[of(str(cid))] = true
	for cid in _cup_ids(season):
		seen[cup_cycle(str(cid))] = true
	var out: Array = []
	for cycle in CYCLES:
		if seen.has(cycle):
			out.append(cycle)
	return out


static func multi_cycle(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	return cycles(season).size() > 1


static func unplayed(season: LeagueSeason, hemisphere: String) -> int:
	var total := 0
	for cid in competitions(season, hemisphere):
		total += season.record.fixtures.unplayed(cid)
	return total


static func finished(season: LeagueSeason, hemisphere: String) -> bool:
	if not competitions(season, hemisphere).is_empty():
		return unplayed(season, hemisphere) == 0
	return cups_done(season, hemisphere)


static func cups_done(season: LeagueSeason, hemisphere: String) -> bool:
	for cid in cups(season, hemisphere):
		var rounds := LeagueCup.rounds(str(cid))
		if rounds.is_empty():
			continue
		var first := str((rounds[0] as Dictionary).get("id", ""))
		var last := str((rounds[rounds.size() - 1] as Dictionary).get("id", ""))
		if LeagueCup.has_round(str(cid), first) and not LeagueCup.round_complete(str(cid), last):
			return false
	return true


static func finished_cycle(season: LeagueSeason) -> String:
	if not multi_cycle(season):
		return ""
	for cycle in cycles(season):
		if finished(season, str(cycle)):
			return str(cycle)
	return ""


static func cycle_over(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if season.record.fixtures.unplayed() == 0:
		return true
	return finished_cycle(season) != ""


static func next_date(season: LeagueSeason, hemisphere: String) -> String:
	var earliest := ""
	for cid in competitions(season, hemisphere):
		var date := season.record.fixtures.next_date("", cid)
		if date == "":
			continue
		if earliest == "" or date < earliest:
			earliest = date
	return earliest


static func next_date_outside(season: LeagueSeason, hemisphere: String) -> String:
	var earliest := ""
	for cycle in CYCLES:
		if cycle == hemisphere:
			continue
		var date := next_date(season, str(cycle))
		if date != "" and (earliest == "" or date < earliest):
			earliest = date
	return earliest


static func scoped(season: LeagueSeason, comps: Array, fn: Callable) -> Variant:
	var actives: Array = season.save.actives
	season.save.actives = comps.duplicate()
	season.record.fixtures.scope = comps.duplicate()
	var out: Variant = fn.call()
	season.save.actives = actives
	season.record.fixtures.scope = []
	return out


static func label(save: LeagueSave, hemisphere: String) -> String:
	var key := KEY_LABEL % hemisphere
	if save.meta.has(key):
		return str(save.meta[key])
	if hemisphere == NORWAY:
		for cid in CALENDAR_LEAGUES:
			if not save.actives.has(cid):
				continue
			var start := str(save.rules_for(cid).get("season_start", ""))
			if start.length() >= 4:
				return start.left(4)
	return save.season_label()
