class_name SeasonHemisphere
extends RefCounted


const EUROPE := "europe"
const SOUTH_AMERICA := "south_america"
const NORWAY := "norway"
const SWEDEN := "sweden"
const AUSTRALIA := "australia"
const KOREA := "korea"

const CYCLES := [EUROPE, SOUTH_AMERICA, NORWAY, SWEDEN, AUSTRALIA, KOREA]
const SPLIT_YEAR := [EUROPE, AUSTRALIA]
const ROLLOVER_DAY := {AUSTRALIA: "06-15"}

const CALENDAR_LEAGUES := ["ELS", "OBO", "ASV", "SUP"]
const COUNTRY_CYCLES := {"Norway": NORWAY, "Sweden": SWEDEN}
const YEAR_LEAGUES := {NORWAY: ["ELS", "OBO"], SWEDEN: ["ASV", "SUP"],
	KOREA: ["KL1", "KL2"]}
const KEY_LABEL := "season_label_%s"
const KEY_INDEX := "season_index_%s"


static func of(competition_id: String) -> String:
	return _cycle_for(competition_id)


static func cup_cycle(competition_id: String) -> String:
	return _cycle_for(competition_id)


static func _cycle_for(competition_id: String) -> String:
	var comp := PLRepository.shared().competition(competition_id)
	var rules: Variant = comp.get("rules", {})
	if rules is Dictionary:
		var explicit := str((rules as Dictionary).get("cycle", ""))
		if CYCLES.has(explicit):
			return explicit
		if str((rules as Dictionary).get("confederation", "")) == LeagueContinental.CONMEBOL:
			return SOUTH_AMERICA
	if str(comp.get("confederation", "")) == LeagueContinental.CONMEBOL:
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


static func split_year(hemisphere: String) -> bool:
	return SPLIT_YEAR.has(hemisphere)


static func next_label(season: LeagueSeason, played: String) -> String:
	if cycles(season) == [KOREA] and played.length() >= 4:
		return str(int(played.left(4)) + 1)
	return SeasonCalendar.next_label(played)


static func next_season_label(save: LeagueSave, cycle: String) -> String:
	return next_rollover_label(cycle, label(save, cycle))


static func next_rollover_label(hemisphere: String, played: String) -> String:
	if split_year(hemisphere) or played.length() < 4:
		return SeasonCalendar.next_label(played)
	return str(int(played.left(4)) + 1)


static func year_label(save: LeagueSave, hemisphere: String) -> String:
	for cid in YEAR_LEAGUES.get(hemisphere, []):
		if not save.actives.has(cid):
			continue
		var start := str(save.rules_for(cid).get("season_start", ""))
		if start.length() >= 4:
			return start.left(4)
	return ""


static func landing(season: LeagueSeason, hemisphere: String, next: String) -> String:
	var cycle := hemisphere
	if cycle == "":
		var all := cycles(season)
		cycle = str(all[0]) if all.size() == 1 else ""
	if not ROLLOVER_DAY.has(cycle) or next.length() < 4:
		return next
	var anchor := "%s-%s" % [next.left(4), str(ROLLOVER_DAY[cycle])]
	return anchor if anchor < next else next


static func trace_key(hemisphere: String) -> String:
	return "rollover_trace_%s" % hemisphere


static func cups(season: LeagueSeason, hemisphere: String) -> Array:
	var out: Array = []
	for cid in cup_ids(season):
		if cup_cycle(str(cid)) == hemisphere and not out.has(str(cid)):
			out.append(str(cid))
	return out


static func cup_ids(season: LeagueSeason) -> Array:
	if season == null or season.save == null:
		return []
	var ids: Array = LeagueCupActive.ids(season.save)
	ids.append_array(LeagueUefa.active_ids(season.save))
	ids.append_array(LeagueConmebol.active_ids(season.save))
	ids.append_array(LeagueAfc.active_ids(season.save))
	return ids


static func cycles(season: LeagueSeason) -> Array:
	var seen := {}
	if season == null or season.save == null:
		return []
	for cid in season.save.actives:
		seen[of(str(cid))] = true
	for cid in cup_ids(season):
		seen[cup_cycle(str(cid))] = true
	var out: Array = []
	for cycle in CYCLES:
		if seen.has(cycle):
			out.append(cycle)
	return out


static func index_of(save: LeagueSave, hemisphere: String) -> int:
	var key := KEY_INDEX % hemisphere
	if save.meta.has(key):
		return int(str(save.meta[key]))
	return save.season_index()


static func label(save: LeagueSave, hemisphere: String) -> String:
	var key := KEY_LABEL % hemisphere
	if save.meta.has(key):
		return str(save.meta[key])
	var year := year_label(save, hemisphere)
	return year if year != "" else save.season_label()


static func competitions(season: LeagueSeason, hemisphere: String) -> Array:
	return SeasonCycleState.competitions(season, hemisphere)


static func multi_cycle(season: LeagueSeason) -> bool:
	return SeasonCycleState.multi_cycle(season)


static func finished_cycle(season: LeagueSeason, only_fast: bool = false) -> String:
	return SeasonCycleState.finished_cycle(season, only_fast)


static func scoped(season: LeagueSeason, comps: Array, fn: Callable) -> Variant:
	return SeasonCycleState.scoped(season, comps, fn)
