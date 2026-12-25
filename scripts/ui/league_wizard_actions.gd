class_name LeagueWizardActions
extends RefCounted


const CONTINENTALS := {"uefa": "europe", "conmebol": "south_america", "afc": "asia_oceania"}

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
	"wregion:": func(screen: Object, rest: String) -> bool:
		LeagueWizardRegions.press(screen, rest)
		return true,
	"wcups:": func(screen: Object, rest: String) -> bool:
		toggle_cups(screen, rest)
		return true,
	"wreplace:": func(screen: Object, rest: String) -> bool:
		toggle_replacement(screen, rest)
		return true,
	"wcustom:": func(screen: Object, rest: String) -> bool:
		toggle_custom(screen, rest)
		return true,
	"start:": func(screen: Object, rest: String) -> bool:
		set_season_start(screen, rest)
		return true,
	"mode:": func(screen: Object, rest: String) -> bool:
		screen.state.wizard["calendar_mode"] = rest
		screen.refresh()
		return true,
}


static func press(screen: Object, id: String) -> bool:
	if ROUTES.has(id):
		return bool((ROUTES[id] as Callable).call(screen, ""))
	for token in ROUTES:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			return bool((ROUTES[token] as Callable).call(screen, id.substr(key.length())))
	return false


static func floor_at(screen: Object, index: int) -> String:
	var options: Array = CustomCompetitionSetup.floor_options(floor_open(screen))
	if index < 0 or index >= options.size():
		return ""
	return str((options[index] as Dictionary).get("id", ""))


static func floors_of(screen: Object) -> Dictionary:
	var wizard: Dictionary = screen.state.wizard
	var raw: Variant = wizard.get("floors", null)
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return (raw as Dictionary).duplicate()
	return LeagueFloors.floors_from(wizard.get("competitions", []))


static func set_floor(screen: Object, country: String, floor_id: String) -> void:
	if country == "":
		return
	var was := _live_state(screen)
	if not CustomCompetitionState.set_floor(screen.state.wizard, country, floor_id):
		return
	_apply(screen, (screen.state.wizard["floors"] as Dictionary).duplicate(), was)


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


static func toggle_replacement(screen: Object, raw_ref: String) -> void:
	var was := _live_state(screen)
	if not CustomCompetitionState.toggle_replacement(screen.state.wizard, raw_ref):
		return
	_apply(screen, (screen.state.wizard["floors"] as Dictionary).duplicate(), was)


static func toggle_custom(screen: Object, raw_ref: String) -> void:
	var was := _live_state(screen)
	if not CustomCompetitionState.toggle_custom(screen.state.wizard, raw_ref):
		return
	_apply(screen, (screen.state.wizard["floors"] as Dictionary).duplicate(), was)


static func _live_state(screen: Object) -> Dictionary:
	var out := {}
	for key in CONTINENTALS:
		out[key] = continental_live(screen, str(CONTINENTALS[key]))
	return out


static func toggle_uefa(screen: Object) -> void:
	_toggle_continental(screen, "uefa", "europe")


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
	return (screen.state.wizard.get("competitions", []) as Array).duplicate()


static func _apply(screen: Object, floors: Dictionary, was_in: Dictionary = {}) -> void:
	var was := was_in.duplicate() if not was_in.is_empty() else {}
	if was.is_empty():
		for key in CONTINENTALS:
			was[key] = continental_live(screen, str(CONTINENTALS[key]))
	screen.state.wizard["floors"] = floors
	screen.state.wizard["floor_open"] = ""
	CustomCompetitionState.reconcile(screen.state.wizard)
	floors = (screen.state.wizard["floors"] as Dictionary).duplicate()
	for key in CONTINENTALS:
		var region_id := str(CONTINENTALS[key])
		if not continental_live(screen, region_id):
			screen.state.wizard[key] = false
		elif not bool(was[key]):
			screen.state.wizard[key] = continental_default(region_id)
	if not bool(screen.state.wizard.get("season_start_override", false)):
		screen.state.wizard["season_start"] = default_start(floors)
	screen.refresh()


static func continental_default(region_id: String) -> bool:
	var continental := LeagueRegions.continental(region_id)
	return bool(continental.get("default_on", true))


static func default_start(floors: Dictionary) -> String:
	var data := CustomCompetitionSetup.offers()
	return SeasonStart.default_start(_tiers_in(floors, "europe", data),
		_tiers_in(floors, "south_america", data))


static func _tiers_in(floors: Dictionary, region_id: String,
		data: Dictionary = {}) -> int:
	var total := 0
	var offers_data := data if not data.is_empty() else CustomCompetitionSetup.offers()
	for country in LeagueRegions.countries_in(region_id):
		var floor_id := str(floors.get(country, LeagueFloors.OFF))
		if floor_id == LeagueFloors.OFF:
			continue
		total += CustomCompetitionSetup.effective_chain(str(country), floor_id, [],
			offers_data).size()
	return total


static func set_season_start(screen: Object, start: String) -> void:
	if not SeasonStart.valid(start):
		return
	screen.state.wizard["season_start"] = start
	screen.state.wizard["season_start_override"] = true
	screen.refresh()
