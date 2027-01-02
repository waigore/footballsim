class_name LeagueCycles
extends RefCounted


const EUROPE := "europe"
const SOUTH_AMERICA := "south_america"
const NORWAY := "norway"
const SWEDEN := "sweden"
const AUSTRALIA := "australia"
const KOREA := "korea"

const CYCLES := [EUROPE, SOUTH_AMERICA, NORWAY, SWEDEN, AUSTRALIA, KOREA]
const CALENDAR_LEAGUES := ["ELS", "OBO", "ASV", "SUP"]
const COUNTRY_CYCLES := {"Norway": NORWAY, "Sweden": SWEDEN}
const YEAR_LEAGUES := {NORWAY: ["ELS", "OBO"], SWEDEN: ["ASV", "SUP"],
	KOREA: ["KL1", "KL2"]}
const KEY_INDEX := "season_index_%s"


static func of(competition_id: String) -> String:
	var comp := PLRepository.shared().competition(competition_id)
	var rules: Variant = comp.get("rules", {})
	if rules is Dictionary:
		var explicit := str((rules as Dictionary).get("cycle", ""))
		if CYCLES.has(explicit):
			return explicit
		if str((rules as Dictionary).get("confederation", "")) == "CONMEBOL":
			return SOUTH_AMERICA
	if str(comp.get("confederation", "")) == "CONMEBOL":
		return SOUTH_AMERICA
	var country := str(comp.get("country", ""))
	if country == "":
		country = LeagueTiers.country_of(competition_id)
	if country == "South America":
		return SOUTH_AMERICA
	if COUNTRY_CYCLES.has(country):
		var cycle := str(COUNTRY_CYCLES[country])
		return cycle if PLRepository.shared().competition_kind(competition_id) == "league" \
			or CALENDAR_LEAGUES.has(competition_id) else EUROPE
	if country != "":
		var region := LeagueRegions.region_of(country)
		var cycle := str(region.get("cycle", region.get("id", "")))
		if CYCLES.has(cycle):
			return cycle
	return EUROPE


static func index_of(save: LeagueSave, hemisphere: String) -> int:
	var key := KEY_INDEX % hemisphere
	if save.meta.has(key):
		return int(str(save.meta[key]))
	return save.season_index()


static func index_for(save: LeagueSave, competition_id: String) -> int:
	return index_of(save, of(competition_id))
