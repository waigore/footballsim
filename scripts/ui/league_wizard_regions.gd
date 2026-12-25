class_name LeagueWizardRegions
extends RefCounted


const EMPTY := 0

const PARTIAL := 1

const FULL := 2


static func state(floors: Dictionary, countries: Array) -> int:
	var on := 0
	var playable := 0
	for country in countries:
		if LeagueTiers.chain(str(country)).is_empty():
			continue
		playable += 1
		if str(floors.get(str(country), LeagueFloors.OFF)) != LeagueFloors.OFF:
			on += 1
	if on == 0:
		return EMPTY
	return FULL if on == playable else PARTIAL


static func toggle_continental(screen: Object, door: String) -> void:
	if door == "wconmebol":
		LeagueWizardActions._toggle_continental(screen, "conmebol", "south_america")
		return
	if door == "wafc":
		LeagueWizardActions._toggle_continental(screen, "afc", "asia_oceania")
		return
	LeagueWizardActions.toggle_uefa(screen)


static func press(screen: Object, region_id: String) -> void:
	var countries := LeagueRegions.countries_in(region_id)
	if countries.is_empty():
		return
	var floors := LeagueWizardActions.floors_of(screen)
	if state(floors, countries) == FULL:
		_clear(screen, region_id, floors)
	else:
		_fill(screen, region_id, floors)


static func _fill(screen: Object, region_id: String, floors: Dictionary) -> void:
	var countries := LeagueRegions.countries_in(region_id)
	for country in countries:
		var options := CustomCompetitionSetup.floor_options(str(country))
		if options.size() > 1:
			floors[str(country)] = str((options[options.size() - 1] as Dictionary).get("id", ""))
	_forget_cups(screen, countries)
	var key := continental_key(region_id)
	if key != "" and continental_available(region_id):
		screen.state.wizard[key] = true
	LeagueWizardActions._apply(screen, floors)


static func _clear(screen: Object, region_id: String, floors: Dictionary) -> void:
	var countries := LeagueRegions.countries_in(region_id)
	for country in countries:
		floors[str(country)] = LeagueFloors.OFF
	_forget_cups(screen, countries)
	LeagueWizardActions._apply(screen, floors)


static func _forget_cups(screen: Object, countries: Array) -> void:
	var off: Array = (screen.state.wizard.get("cups_off", []) as Array).duplicate()
	for country in countries:
		off.erase(str(country))
	screen.state.wizard["cups_off"] = off


static func continental_key(region_id: String) -> String:
	return str(LeagueWizardActions.CONTINENTALS.find_key(region_id)) \
		if LeagueWizardActions.CONTINENTALS.values().has(region_id) else ""


static func continental_available(region_id: String) -> bool:
	if region_id == "europe":
		return LeagueEurope.available()
	if region_id == "asia_oceania":
		return LeagueAfc.available()
	return LeagueConmebol.available() if region_id == "south_america" else false
