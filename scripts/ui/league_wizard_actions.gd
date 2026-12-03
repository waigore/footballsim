class_name LeagueWizardActions
extends RefCounted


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
	if not uefa_live(screen):
		return
	screen.state.wizard["uefa"] = not bool(screen.state.wizard.get("uefa", false))
	screen.refresh()


static func uefa_live(screen: Object) -> bool:
	if not LeagueEurope.available():
		return false
	var floors := floors_of(screen)
	for country in LeagueRegions.countries_in("europe"):
		if str(floors.get(country, LeagueFloors.OFF)) != LeagueFloors.OFF:
			return true
	return false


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


static func any_cups(screen: Object) -> bool:
	return not cups_on(screen).is_empty()


static func competitions_of(screen: Object) -> Array:
	return LeagueFloors.floor_set(floors_of(screen))


static func _apply(screen: Object, floors: Dictionary) -> void:
	var was_live := uefa_live(screen)
	screen.state.wizard["floors"] = floors
	screen.state.wizard["competitions"] = LeagueFloors.floor_set(floors)
	screen.state.wizard["floor_open"] = ""
	if not uefa_live(screen):
		screen.state.wizard["uefa"] = false
	elif not was_live:
		screen.state.wizard["uefa"] = uefa_default()
	screen.refresh()


static func uefa_default() -> bool:
	var continental := LeagueRegions.continental("europe")
	return bool(continental.get("default_on", true))
