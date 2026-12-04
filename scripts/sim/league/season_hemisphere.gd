class_name SeasonHemisphere
extends RefCounted


const EUROPE := "europe"
const SOUTH_AMERICA := "south_america"

const SOUTH_LEAGUES := ["BSA", "BSB", "APD", "APN"]


static func of(competition_id: String) -> String:
	return SOUTH_AMERICA if SOUTH_LEAGUES.has(competition_id) else EUROPE


static func other(hemisphere: String) -> String:
	return EUROPE if hemisphere == SOUTH_AMERICA else SOUTH_AMERICA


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


static func both_continents(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	return not competitions(season, EUROPE).is_empty() \
		and not competitions(season, SOUTH_AMERICA).is_empty()


static func unplayed(season: LeagueSeason, hemisphere: String) -> int:
	var total := 0
	for cid in competitions(season, hemisphere):
		total += season.record.fixtures.unplayed(cid)
	return total


static func finished(season: LeagueSeason, hemisphere: String) -> bool:
	return unplayed(season, hemisphere) == 0


static func next_date(season: LeagueSeason, hemisphere: String) -> String:
	var earliest := ""
	for cid in competitions(season, hemisphere):
		var date := season.record.fixtures.next_date("", cid)
		if date == "":
			continue
		if earliest == "" or date < earliest:
			earliest = date
	return earliest
