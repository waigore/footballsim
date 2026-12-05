class_name SeasonStart
extends RefCounted


const EUROPE := "europe"
const SOUTH_AMERICA := "south_america"

const EUROPE_EPOCH := "2026-07-01"
const SOUTH_AMERICA_EPOCH := "2026-01-01"

const SOUTH_LEAGUES := ["BSA", "BSB", "APD", "APN"]


static func south_american(competition_id: String) -> bool:
	return SOUTH_LEAGUES.has(competition_id)


static func epoch(start: String) -> String:
	return SOUTH_AMERICA_EPOCH if start == SOUTH_AMERICA else EUROPE_EPOCH


static func valid(start: String) -> bool:
	return start == EUROPE or start == SOUTH_AMERICA


static func default_start(europe_tiers: int, south_tiers: int) -> String:
	return SOUTH_AMERICA if south_tiers > europe_tiers else EUROPE


static func apply_epoch(rules: Dictionary, competition_id: String, start: String) -> void:
	if not valid(start):
		return
	var want := epoch(start)
	var current := str(rules.get("season_start", ""))
	if current == "" or current >= want:
		return
	var years := int(want.substr(0, 4)) - int(current.substr(0, 4))
	if years <= 0:
		years = 1
	rules["season_start"] = FixtureCalendar.add_years(current, years)
	rules["season_end"] = FixtureCalendar.add_years(str(rules.get("season_end", "")), years)


static func kickoff_note(start: String, competition_id: String) -> String:
	var season := int(str(epoch(start)).substr(0, 4))
	if start == EUROPE and south_american(competition_id):
		return "SOUTH AMERICA KICKS OFF JAN %d" % (season + 1)
	if start == SOUTH_AMERICA and not south_american(competition_id):
		return "EUROPE KICKS OFF JUL %d" % season
	return ""
