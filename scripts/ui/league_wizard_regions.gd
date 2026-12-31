class_name LeagueWizardRegions
extends RefCounted


const EMPTY := 0

const PARTIAL := 1

const FULL := 2


static func active_counts(floors: Dictionary, countries: Array) -> Dictionary:
	var on := 0
	var playable := 0
	for country in countries:
		if LeagueTiers.chain(str(country)).is_empty():
			continue
		playable += 1
		if str(floors.get(str(country), LeagueFloors.OFF)) != LeagueFloors.OFF:
			on += 1
	return {"active": on, "playable": playable}


static func state(floors: Dictionary, countries: Array) -> int:
	var counts := active_counts(floors, countries)
	var on := int(counts["active"])
	if on == 0:
		return EMPTY
	return FULL if on == int(counts["playable"]) else PARTIAL


static func summary(floors: Dictionary, countries: Array, continental: Dictionary,
		region_id: String, on: bool) -> String:
	var counts := active_counts(floors, countries)
	var text := "%d/%d FULL" % [int(counts["active"]), int(counts["playable"])]
	if continental.is_empty():
		return text
	var continental_on := on and LeagueWizardNations.region_continental_ready(
		floors, region_id)
	return "%s · %s %s" % [text, str(continental.get("id", "")),
		"FULL" if continental_on else "FAST"]


static func initial_closed(floors: Dictionary) -> Array:
	var out: Array = []
	for record in LeagueRegions.regions():
		var region_id := str(record.get("id", ""))
		if region_id == "" or region_id == LeagueRegions.UNGROUPED:
			continue
		if state(floors, LeagueRegions.countries_in(region_id)) == EMPTY:
			out.append(region_id)
	return out


static func fold(screen: Object, region_id: String) -> void:
	if region_id == "" or LeagueRegions.countries_in(region_id).is_empty():
		return
	var raw: Variant = screen.state.wizard.get("regions_closed", [])
	var closed: Array = (raw as Array).duplicate() if raw is Array else []
	if closed.has(region_id):
		closed.erase(region_id)
	else:
		closed.append(region_id)
	screen.state.wizard["regions_closed"] = closed
	screen.state.wizard["floor_open"] = ""
	screen.refresh()


static func toggle_continental(screen: Object, door: String) -> void:
	if door == "wconmebol":
		LeagueWizardActions.toggle_conmebol(screen)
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
		var chain := LeagueTiers.chain(str(country))
		if not chain.is_empty():
			floors[str(country)] = str(chain[chain.size() - 1])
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
