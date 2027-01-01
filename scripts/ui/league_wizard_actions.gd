class_name LeagueWizardActions
extends RefCounted

const ACTION_AUTHORITY := {
	"mode:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"start:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wafc": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wconmebol": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wcups:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wcustom:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wcustom_replace:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wfloor:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"wfold:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"wlist:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"wpick:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wplace": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"wregion:": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
	"wuefa": {"category": "god", "scope": "world", "sim_entry": ["LeagueSeasonBoot.begin_create"], "god_coupled": false},
}



const CONTINENTALS := {"uefa": "europe", "conmebol": "south_america", "afc": "asia_oceania"}
const CALENDAR_CYCLES := [SeasonHemisphere.SOUTH_AMERICA, SeasonHemisphere.KOREA,
	SeasonHemisphere.NORWAY, SeasonHemisphere.SWEDEN]

static var ROUTES := {
	"wfloor:": func(screen: Object, rest: String) -> bool:
		open_floor(screen, rest)
		return true,
	"wpick:": func(screen: Object, rest: String) -> bool:
		var parts: PackedStringArray = rest.split(":", true, 1)
		if parts.size() == 2:
			set_floor(screen, str(parts[0]), str(parts[1]))
		return true,
	"wlist:close": func(screen: Object, _rest: String) -> bool:
		close_floor(screen)
		return true,
	"wuefa": func(screen: Object, _rest: String) -> bool:
		LeagueWizardRegions.toggle_continental(screen, "wuefa")
		return true,
	"wconmebol": func(screen: Object, _rest: String) -> bool:
		LeagueWizardRegions.toggle_continental(screen, "wconmebol")
		return true,
	"wafc": func(screen: Object, _rest: String) -> bool:
		LeagueWizardRegions.toggle_continental(screen, "wafc")
		return true,
	"wfold:": func(screen: Object, rest: String) -> bool:
		LeagueWizardRegions.fold(screen, rest)
		return true,
	"wregion:": func(screen: Object, rest: String) -> bool:
		LeagueWizardRegions.press(screen, rest)
		return true,
	"wcups:": func(screen: Object, rest: String) -> bool:
		toggle_cups(screen, rest)
		return true,
	"start:": func(screen: Object, rest: String) -> bool:
		set_season_start(screen, rest)
		return true,
	"mode:": func(screen: Object, rest: String) -> bool:
		screen.state.wizard["calendar_mode"] = rest
		screen.refresh()
		return true,
	"wcustom:": func(screen: Object, rest: String) -> bool:
		LeagueWizardCustom.toggle_custom(screen, rest)
		return true,
	"wcustom_replace:": func(screen: Object, rest: String) -> bool:
		LeagueWizardCustom.toggle_custom(screen, rest)
		return true,
	"wplace": func(screen: Object, _rest: String) -> bool:
		LeaguePlaceDoors.divert(screen)
		return true,
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func floor_at(screen: Object, index: int) -> String:
	return LeagueWizardCustom.floor_at(screen, index)


static func floors_of(screen: Object) -> Dictionary:
	var wizard: Dictionary = screen.state.wizard
	var raw: Variant = wizard.get("floors", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return (raw as Dictionary).duplicate()
	return LeagueFloors.floors_from(wizard.get("competitions", []))


static func set_floor(screen: Object, country: String, floor_id: String) -> void:
	if country == "":
		return
	var floors := floors_of(screen)
	if not floors.has(country) and LeagueTiers.country_of(str(floor_id)) == "":
		return
	floors[country] = floor_id
	_apply(screen, floors)


static func open_floor(screen: Object, country: String) -> void:
	if country == "" or not screen.state.wizard.has("floors"):
		return
	screen.state.wizard["floor_open"] = country
	screen.refresh()


static func close_floor(screen: Object) -> void:
	if str(screen.state.wizard.get("floor_open", "")) == "":
		return
	screen.state.wizard["floor_open"] = ""
	screen.refresh()


static func floor_open(screen: Object) -> String:
	return str(screen.state.wizard.get("floor_open", ""))


static func toggle_cups(screen: Object, country: String) -> void:
	if country == "" or not cup_country(screen, country):
		return
	var off: Array = (screen.state.wizard.get("cups_off", []) as Array).duplicate()
	if off.has(country):
		off.erase(country)
	else:
		off.append(country)
	screen.state.wizard["cups_off"] = off
	screen.refresh()


static func toggle_uefa(screen: Object) -> void:
	_toggle_continental(screen, "uefa", "europe")


static func toggle_conmebol(screen: Object) -> void:
	_toggle_continental(screen, "conmebol", "south_america")


static func _toggle_continental(screen: Object, key: String, region_id: String) -> void:
	if not continental_live(screen, region_id):
		return
	screen.state.wizard[key] = not bool(screen.state.wizard.get(key, false))
	screen.refresh()


static func uefa_live(screen: Object) -> bool:
	return continental_live(screen, "europe")


static func conmebol_live(screen: Object) -> bool:
	return continental_live(screen, "south_america")


static func continental_live(screen: Object, region_id: String) -> bool:
	if region_id == "europe" and not LeagueEurope.available():
		return false
	if region_id == "asia_oceania" and not LeagueAfc.available():
		return false
	return LeagueFloors.region_live(floors_of(screen), region_id)


static func cup_country(screen: Object, country: String) -> bool:
	return LeagueFloors.cups_eligible(country, floors_of(screen))


static func cup_countries(screen: Object) -> Array:
	var out: Array = []
	var floors := floors_of(screen)
	for country in LeagueCup.countries():
		if not LeagueFloors.cups_eligible(str(country), floors):
			continue
		out.append({"id": str(country), "label": "DOMESTIC CUPS — %s" % str(country).to_upper()})
	return out


static func cups_on(screen: Object) -> Array:
	return LeagueFloors.cups_on(floors_of(screen), screen.state.wizard.get("cups_off", []))


static func competitions_of(screen: Object) -> Array:
	return LeagueWizardCustom.competitions_for(screen.state.wizard, floors_of(screen))


static func _apply(screen: Object, floors: Dictionary) -> void:
	var was := {}
	for key in CONTINENTALS:
		was[key] = continental_live(screen, str(CONTINENTALS[key]))
	screen.state.wizard["floors"] = floors
	screen.state.wizard["competitions"] = LeagueWizardCustom.competitions_for(
		screen.state.wizard, floors)
	screen.state.wizard["floor_open"] = ""
	for key in CONTINENTALS:
		var region_id := str(CONTINENTALS[key])
		if not continental_live(screen, region_id):
			screen.state.wizard[key] = false
		elif not bool(was[key]):
			screen.state.wizard[key] = continental_default(region_id)
	if not bool(screen.state.wizard.get("season_start_override", false)):
		screen.state.wizard["season_start"] = default_start(floors,
			screen.state.wizard.get("competitions", []))
	screen.state.wizard["kickoff_note"] = kickoff_note_for(
		screen.state.wizard.get("competitions", []),
		str(screen.state.wizard.get("season_start", "europe")))
	screen.refresh()


static func continental_default(region_id: String) -> bool:
	var continental := LeagueRegions.continental(region_id)
	return bool(continental.get("default_on", true))


static func default_start(floors: Dictionary, competitions: Array = []) -> String:
	var active := competitions
	if active.is_empty():
		active = LeagueWizardCustom.competitions_for(
			{"floors": floors, "custom_selected": []}, floors)
	var calendar := 0
	var split := 0
	for raw in active:
		var cycle := cycle_of(str(raw))
		if cycle == "":
			continue
		if CALENDAR_CYCLES.has(cycle):
			calendar += 1
		else:
			split += 1
	return SeasonStart.default_start(calendar, split)


static func cycle_of(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var own := CustomCompetitionSchema.custom_id(competition_id)
	if own != "":
		var docs := LeagueWizardCustom.docs()
		var doc: Dictionary = docs.get(own, {})
		if doc.is_empty() or str(doc.get("kind", "")) != "league":
			return ""
		var anchor := CustomCompetitionLinks.anchor(doc, LeagueWizardCustom.context(docs))
		if anchor == "":
			return ""
		return SeasonHemisphere.of(anchor)
	if CompetitionRules.kind(competition_id) != "league":
		return ""
	return SeasonHemisphere.of(competition_id)


static var _note_cache := {}


static func kickoff_note_for(competitions: Array, start: String) -> String:
	var ids: Array = competitions.duplicate()
	ids.sort()
	var key := "%s|%s" % [start, ",".join(ids)]
	if _note_cache.has(key):
		return str(_note_cache[key])
	var text := SeasonStart.midseason_note(start, ids)
	_note_cache[key] = text
	return text


static func set_season_start(screen: Object, start: String) -> void:
	if not SeasonStart.valid(start):
		return
	screen.state.wizard["season_start"] = start
	screen.state.wizard["season_start_override"] = true
	screen.state.wizard["kickoff_note"] = kickoff_note_for(
		screen.state.wizard.get("competitions", []), start)
	screen.refresh()
