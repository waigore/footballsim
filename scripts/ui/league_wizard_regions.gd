class_name LeagueWizardRegions
extends RefCounted


static func toggle_continental(screen: Object, door: String) -> void:
	if door == "wconmebol":
		LeagueWizardActions.toggle_conmebol(screen)
		return
	LeagueWizardActions.toggle_uefa(screen)


static func press(screen: Object, region_id: String) -> void:
	var countries := LeagueRegions.countries_in(region_id)
	if countries.is_empty():
		return
	var floors := LeagueWizardActions.floors_of(screen)
	if LeagueFloors.region_state(floors, countries) == LeagueFloors.REGION_FULL:
		_clear(screen, region_id, floors)
	else:
		_fill(screen, region_id, floors)


static func _fill(screen: Object, region_id: String, floors: Dictionary) -> void:
	var countries := LeagueRegions.countries_in(region_id)
	for country in countries:
		var deepest := LeagueFloors.deepest_floor(str(country))
		if deepest != LeagueFloors.OFF:
			floors[str(country)] = deepest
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
	if region_id == "europe":
		return "uefa"
	return "conmebol" if region_id == "south_america" else ""


static func continental_available(region_id: String) -> bool:
	if region_id == "europe":
		return LeagueEurope.available()
	return LeagueConmebol.available() if region_id == "south_america" else false
