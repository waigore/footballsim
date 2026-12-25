extends RefCounted


class custom_competition_shots extends "res://tools/shots/scenario.gd":

	const SEED := 2420
	const EXAMPLE_CLUB := "res://data/custom_club_example.json"
	const DESKTOP := Vector2i(1600, 900)
	const PHONE := Vector2i(411, 914)
	const SHOT_NAMES := [
		"issue2420_new_league_desktop_top",
		"issue2420_new_league_desktop_customs",
		"issue2420_placement_desktop",
		"issue2420_new_league_phone_top",
		"issue2420_new_league_phone_customs",
		"issue2420_placement_phone_customs",
		"issue2420_placement_phone_league",
		"issue2420_hub_drift_desktop",
		"issue2420_hub_drift_phone",
		"issue2420_load_block_desktop",
		"issue2420_load_block_phone",
	]

	var folders: Array = []
	var league: LeagueHost = null
	var sunday: Dictionary = {}
	var sunday_ref := ""
	var city: Dictionary = {}
	var city_id := ""
	var replace_id := ""
	var cup_id := ""
	var club: Dictionary = {}
	var season: LeagueSeason = null

	func _initialize() -> void:
		_scratch()
		boot()
		await _frames(3)
		scene.paused = true
		if scene.arena != null:
			scene.arena.visible = false
		league = scene.menus.league
		if not _seed():
			_finish()
			return
		await _set_viewport(DESKTOP, false)
		await _new_league_shots("desktop")
		await _placement_desktop()
		await _set_viewport(PHONE, true)
		await _new_league_shots("phone")
		await _placement_phone()
		if not await _create_season():
			_finish()
			return
		await _set_viewport(DESKTOP, false)
		await _hub_drift("desktop")
		await _set_viewport(PHONE, true)
		await _hub_drift("phone")
		await _set_viewport(DESKTOP, false)
		await _load_block("desktop")
		await _set_viewport(PHONE, true)
		await _load_block("phone")
		_finish()

	func _scratch() -> void:
		var pid := OS.get_process_id()
		for base in ["saves", "cache", "comps", "clubs"]:
			var path := "user://custom_competition_shots_%s_%d" % [base, pid]
			DirAccess.make_dir_recursive_absolute(path)
			folders.append(path)
		LeagueSave.dir = str(folders[0])
		PLDatabase.cache_dir = str(folders[1])
		CustomCompetitionStore.dir = str(folders[2])
		CustomClubStore.dir = str(folders[3])
		PLDatabase.reset()
		PLRepository.shared().invalidate()

	func _seed() -> bool:
		var wrote_club: Dictionary = CustomClubStore.write(JSON.parse_string(
			FileAccess.get_file_as_string(EXAMPLE_CLUB)))
		club = wrote_club.get("club", {})
		if club.is_empty():
			return false
		CustomClubStore.write(CustomClubDefaults.build("Harbour Rovers", "modest"))
		sunday = _write_sunday()
		city = _write_city()
		city_id = str(city.get("id", ""))
		var rep := CustomCompetitionTemplates.from_competition("SB",
			{"mode": "replace_tier", "replaces": "SB"}, SEED)
		rep["id"] = CustomClubSchema.new_uuid()
		rep["identity"]["name"] = "Serie B Custom"
		rep["identity"]["short"] = "Serie B Custom"
		rep["identity"]["code"] = "SBC"
		CustomCompetitionStore.write(rep)
		replace_id = str(rep["id"])
		var rival := CustomCompetitionTemplates.from_competition("SB",
			{"mode": "replace_tier", "replaces": "SB"}, SEED + 10)
		rival["id"] = CustomClubSchema.new_uuid()
		rival["identity"]["name"] = "Serie B Rival"
		rival["identity"]["short"] = "Serie B Rival"
		rival["identity"]["code"] = "SBR"
		CustomCompetitionStore.write(rival)
		var cup := CustomCompetitionDefaults.blank("cup", SEED + 20, "England")
		cup["id"] = CustomClubSchema.new_uuid()
		cup["identity"]["name"] = "Border Shield"
		cup["identity"]["short"] = "Border Shield"
		cup["identity"]["code"] = "BSH"
		CustomCompetitionStore.write(cup)
		cup_id = str(cup["id"])
		return not sunday.is_empty() and not city.is_empty()

	func _write_sunday() -> Dictionary:
		var doc := CustomCompetitionDefaults.blank("league", SEED, "England")
		doc["id"] = CustomClubSchema.new_uuid()
		doc["identity"]["name"] = "Sunday Premier"
		doc["identity"]["short"] = "Sunday Premier"
		doc["identity"]["code"] = "SUN"
		doc["link"] = {"mode": "attach_below", "parent": "NL"}
		var rules: Dictionary = doc["rules"]
		rules["clubs"] = 6
		rules["matchdays"] = 10
		rules["promotion_places"] = 2
		rules["promotion_playoff_places"] = 0
		rules["relegation_places"] = 0
		rules["relegation_playoff_places"] = 0
		rules["playout_places"] = 0
		rules["ucl_places"] = 0
		rules["uel_places"] = 0
		rules["uecl_places"] = 0
		rules["europe_playoff_places"] = 0
		rules["promotion_skip_gap"] = 0
		var inline_a: Dictionary = (doc["participants"][0] as Dictionary)["club"]
		var inline_b: Dictionary = (doc["participants"][1] as Dictionary)["club"]
		doc["participants"] = [
			{"kind": "custom_club", "custom_club_id": str(club["id"])},
			{"kind": "inline_club", "club": inline_a},
			{"kind": "inline_club", "club": inline_b},
			{"kind": "existing_club", "club_id": "SCO-PAR1", "claim": true},
			{"kind": "existing_club", "club_id": "SCO-LIV1", "claim": true},
			{"kind": "existing_club", "club_id": "SCO-DFA1", "claim": true},
		]
		CustomCompetitionStore.write(doc)
		sunday_ref = CustomCompetitionSchema.ref_for(str(doc["id"]))
		return doc

	func _write_city() -> Dictionary:
		var doc := CustomCompetitionDefaults.blank("league", SEED + 1, "England")
		doc["id"] = CustomClubSchema.new_uuid()
		doc["identity"]["name"] = "City League"
		doc["identity"]["short"] = "City League"
		doc["identity"]["code"] = "CTY"
		doc["link"] = {"mode": "standalone"}
		var rules: Dictionary = doc["rules"]
		rules["clubs"] = 6
		rules["matchdays"] = 10
		rules["promotion_places"] = 0
		rules["relegation_places"] = 0
		var slots: Array = []
		for row in PLDatabase.rows(
				"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 6;"):
			slots.append({"kind": "existing_club", "club_id": str(row["id"]), "claim": false})
		doc["participants"] = slots
		CustomCompetitionStore.write(doc)
		return doc

	func _set_viewport(size: Vector2i, touch: bool) -> void:
		if root.size != size:
			root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
			root.size = size
			DisplayServer.window_set_size(size)
			await _frames(5)
		scene.touch = touch
		scene.chrome_scale = 1.0
		scene.dev.ui_scale = 1.0 if touch else 0.0
		if league != null and league.screen != null:
			league.screen.ui_scale = 1.0
			league.screen.touch = touch
		await _frames(3)

	func _open_custom_wizard() -> void:
		scene.menus.close()
		if scene.arena != null:
			scene.arena.visible = false
		league.open_wizard()
		await _frames(3)
		var screen = league.screen
		var scot := LeagueFloors.floor_choices("Scotland")
		var deep := str((scot[scot.size() - 1] as Dictionary)["id"])
		screen.state.wizard["floors"] = {"England": sunday_ref, "Scotland": deep}
		screen.state.wizard["competitions"] = LeagueWizardCustom.competitions_for(
			screen.state.wizard, screen.state.wizard["floors"])
		LeagueWizardCustom.toggle_custom(screen, replace_id)
		LeagueWizardCustom.toggle_custom(screen, city_id)
		LeagueWizardCustom.toggle_custom(screen, cup_id)
		screen.state.wizard["name"] = "Custom Competition Shots"
		screen.refresh()
		await _frames(3)

	func _scroll_to(screen, label: String, offset: float) -> void:
		await _frames(2)
		var y := 0.0
		var found := false
		for raw in screen.body.content:
			var item: Dictionary = raw
			if str(item.get("label", "")) == label:
				y = (item["rect"] as Rect2).position.y
				found = true
				break
		if found:
			screen.body.scroll_to(maxf(0.0, y - offset))
			await _frames(3)

	func _new_league_shots(tag: String) -> void:
		await _open_custom_wizard()
		var screen = league.screen
		screen.body.scroll_to(0.0)
		await _frames(3)
		await _shot("issue2420_new_league_%s_top" % tag, 4)
		await _scroll_to(screen, "CUSTOM COMPETITIONS", 120.0)
		await _shot("issue2420_new_league_%s_customs" % tag, 4)

	func _placement_desktop() -> void:
		var screen = league.screen
		if not LeaguePlaceDoors.divert(screen):
			print("SKIP placement desktop")
			return
		LeaguePlaceDoors.show_league(screen, sunday_ref)
		screen.refresh()
		await _frames(4)
		await _shot("issue2420_placement_desktop", 4)

	func _placement_phone() -> void:
		await _open_custom_wizard()
		var screen = league.screen
		if not LeaguePlaceDoors.divert(screen):
			print("SKIP placement phone")
			return
		LeaguePlaceDoors.show_tab(screen, "customs")
		screen.refresh()
		await _frames(4)
		await _shot("issue2420_placement_phone_customs", 4)
		LeaguePlaceDoors.show_tab(screen, "league")
		LeaguePlaceDoors.show_league(screen, sunday_ref)
		screen.refresh()
		await _frames(4)
		await _shot("issue2420_placement_phone_league", 4)

	func _create_season() -> bool:
		league.close()
		await _frames(2)
		var clean_floors := {"England": sunday_ref}
		var clean_wizard := {"floors": clean_floors, "custom_selected": [city_id]}
		var comps := LeagueWizardCustom.competitions_for(clean_wizard, clean_floors)
		season = LeagueSeasonBoot.create("Custom Competition Shots", "generated",
			"fixture_days", SEED, comps, false, [], false, false, "europe", [],
			false, [sunday_ref, city_id]) as LeagueSeason
		if season == null:
			print("SKIP season: %s" % LeagueSave.last_error)
			return false
		var edited: Dictionary = sunday.duplicate(true)
		(edited["identity"] as Dictionary)["name"] = "Sunday Premier Edited"
		CustomCompetitionStore.write(edited)
		var slug := str(season.save.slug)
		season.close()
		season = LeagueSeason.open(slug)
		if season == null:
			print("SKIP reopen: %s" % LeagueSave.last_error)
			return false
		league.show_season(season)
		await _frames(4)
		return true

	func _hub_drift(tag: String) -> void:
		if league.screen == null or league.screen.season == null:
			return
		league.screen.mode = LeagueModes.MODE_HUB
		league.screen.body.scroll_to(0.0)
		league.screen.refresh()
		await _frames(4)
		await _shot("issue2420_hub_drift_%s" % tag, 4)

	func _load_block(tag: String) -> void:
		var slug := str(season.save.slug) if season != null else ""
		CustomCompetitionStore.delete(str(sunday["id"]))
		if league.screen != null:
			LeagueSystemActions.unload(league.screen)
		league.open_load()
		await _frames(3)
		var screen = league.screen
		if slug == "":
			var saves: Array = screen.state.saves
			if not saves.is_empty():
				slug = str((saves[0] as Dictionary).get("slug", ""))
		if slug != "":
			screen.click("open:" + slug)
		await _frames(4)
		await _shot("issue2420_load_block_%s" % tag, 4)

	func _finish() -> void:
		if season != null:
			season.close()
		LeagueSaveBoot.close()
		PLDatabase.reset()
		LeagueSave.dir = LeagueSave.DEFAULT_DIR
		PLDatabase.cache_dir = PLDatabase.CACHE_DIR
		CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
		CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
		for folder in folders:
			for name in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))
		print("EXIT custom_competition_shots")
		quit()
