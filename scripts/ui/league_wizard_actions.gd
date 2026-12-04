class_name LeagueWizardActions
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id.begins_with("wfloor:"):
		open_floor(screen, id.substr(7))
		return true
	if id.begins_with("wpick:"):
		_floor_pick(screen, id.substr(6))
		return true
	if id == "wlist:close":
		close_floor(screen)
		return true
	if id == "wuefa":
		toggle_uefa(screen)
		return true
	if id == "wconmebol":
		toggle_conmebol(screen)
		return true
	if id.begins_with("wcups:"):
		toggle_cups(screen, id.substr(6))
		return true
	if id.begins_with("start:"):
		set_season_start(screen, id.substr(6))
		return true
	if id.begins_with("mode:"):
		screen.state.wizard["calendar_mode"] = id.substr(5)
		screen.refresh()
		return true
	if id.begins_with("adv:"):
		screen.state.wizard["advance_mode"] = id.substr(4)
		screen.refresh()
		return true
	return false


static func floor_at(screen: Object, index: int) -> String:
	var options: Array = LeagueFloors.floor_choices(floor_open(screen))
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
	var floors := floors_of(screen)
	for country in LeagueRegions.countries_in(region_id):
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
	var was_uefa := uefa_live(screen)
	var was_conmebol := conmebol_live(screen)
	screen.state.wizard["floors"] = floors
	screen.state.wizard["competitions"] = LeagueFloors.floor_set(floors)
	screen.state.wizard["floor_open"] = ""
	if not uefa_live(screen):
		screen.state.wizard["uefa"] = false
	elif not was_uefa:
		screen.state.wizard["uefa"] = continental_default("europe")
	if not conmebol_live(screen):
		screen.state.wizard["conmebol"] = false
	elif not was_conmebol:
		screen.state.wizard["conmebol"] = continental_default("south_america")
	if not bool(screen.state.wizard.get("season_start_override", false)):
		screen.state.wizard["season_start"] = default_start(floors)
	screen.refresh()


static func uefa_default() -> bool:
	return continental_default("europe")


static func continental_default(region_id: String) -> bool:
	var continental := LeagueRegions.continental(region_id)
	return bool(continental.get("default_on", true))


static func default_start(floors: Dictionary) -> String:
	var europe := _tiers_in(floors, "europe")
	var south := _tiers_in(floors, "south_america")
	return "south_america" if south > europe else "europe"


static func _tiers_in(floors: Dictionary, region_id: String) -> int:
	var total := 0
	for country in LeagueRegions.countries_in(region_id):
		var floor_id := str(floors.get(country, LeagueFloors.OFF))
		if floor_id == LeagueFloors.OFF:
			continue
		var depth := LeagueTiers.tier_of(floor_id)
		total += depth + 1
	return total


static func set_season_start(screen: Object, start: String) -> void:
	if start != "europe" and start != "south_america":
		return
	screen.state.wizard["season_start"] = start
	screen.state.wizard["season_start_override"] = true
	screen.refresh()


static func season_start_default(screen: Object) -> String:
	return default_start(floors_of(screen))


static func season_start_label(screen: Object) -> String:
	var wizard: Dictionary = screen.state.wizard
	if not bool(wizard.get("season_start_override", false)):
		return "DEFAULT: %s" % ("SOUTH AMERICA" if season_start_default(screen) == "south_america"
			else "EUROPE")
	return "CUSTOM OVERRIDE"


static func _floor_pick(screen: Object, rest: String) -> void:
	var parts: PackedStringArray = rest.split(":", true, 1)
	if parts.size() != 2:
		return
	set_floor(screen, str(parts[0]), str(parts[1]))
