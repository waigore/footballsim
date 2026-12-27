extends RefCounted

const U = preload("res://tools/custom_club/util.gd")


static func build() -> Dictionary:
	var db := PLDatabase.get_db()
	if db == null:
		return U.fail("catalog", "the shipped seed could not be opened", 1)
	var counts := {}
	for raw in PLDatabase.rows(
			"SELECT competition_id, COUNT(*) AS n FROM club WHERE stub = 0 GROUP BY competition_id;"):
		var row: Dictionary = raw
		counts[str(row.get("competition_id", ""))] = int(row.get("n", 0))
	var competitions: Array = []
	for raw in PLDatabase.rows(
			"SELECT id, name, short_name, country FROM competition ORDER BY id;"):
		var row: Dictionary = raw
		var cid := str(row.get("id", ""))
		competitions.append({
			"id": cid,
			"name": str(row.get("name", "")),
			"short_name": str(row.get("short_name", "")),
			"country": str(row.get("country", "")),
			"clubs": int(counts.get(cid, 0)),
		})
	var taken_names := {}
	var taken_abbrs := {}
	for raw in PLDatabase.rows("SELECT name, abbr FROM club;"):
		var row: Dictionary = raw
		var name := str(row.get("name", ""))
		var abbr := str(row.get("abbr", ""))
		if name != "":
			taken_names[name] = true
		if abbr != "":
			taken_abbrs[abbr] = true
	var names: Array = taken_names.keys()
	names.sort()
	var abbrs: Array = taken_abbrs.keys()
	abbrs.sort()
	var statures: Array = []
	for raw in CustomClubStature.levels():
		statures.append((raw as Dictionary).duplicate(true))
	var formation_ids: Array = Formations.catalogue_ids().duplicate()
	formation_ids.sort()
	var formations: Array = []
	for raw_id in formation_ids:
		var formation_id := str(raw_id)
		formations.append({"id": formation_id, "roles": Formations.jobs(formation_id)})
	var presets: Array = []
	for raw_id in CustomClubPresets.ORDER:
		var preset_id := str(raw_id)
		var spec: Dictionary = CustomClubPresets.preset(preset_id)
		presets.append({
			"id": preset_id,
			"label": CustomClubPresets.label(preset_id),
			"formation": str(spec.get("formation", Formations.DEFAULT_FORMATION)),
			"style": CustomClubPresets.style(preset_id),
		})
	var nations: Array = []
	var coded: Array = []
	for raw in MarketNationalities.rows():
		var row: Dictionary = raw
		var code := str(row.get("code", ""))
		var name := str(row.get("name", ""))
		nations.append({"code": code, "name": name,
			"display": MarketNationalities.display(code)})
		if code != "":
			coded.append(code)
	var limits := {
		"min_capacity": CustomClubSchema.MIN_CAPACITY,
		"max_capacity": CustomClubSchema.MAX_CAPACITY,
		"min_players": CustomClubPlayers.MIN_PLAYERS,
		"max_players": CustomClubPlayers.MAX_PLAYERS,
		"min_keepers": CustomClubPlayers.MIN_KEEPERS,
		"min_age": CustomClubPlayers.MIN_AGE,
		"max_age": CustomClubPlayers.MAX_AGE,
		"min_height": 160,
		"max_height": 210,
		"max_away_kits": CustomClubAwayKits.MAX,
		"abbr_pattern": CustomClubSchema.ABBR_PATTERN,
		"uuid_pattern": CustomClubSchema.UUID_PATTERN,
	}
	var data := {
		"statures": statures,
		"formations": formations,
		"canonical_roles": Formations.CANONICAL_ROLES.duplicate(),
		"default_formation": Formations.DEFAULT_FORMATION,
		"presets": presets,
		"default_preset": CustomClubPresets.DEFAULT_PRESET,
		"patterns": CustomClubSchema.PATTERNS.duplicate(),
		"mentalities": CustomClubSchema.MENTALITIES.duplicate(),
		"levers": CustomClubSchema.LEVERS.duplicate(),
		"press_triggers": CustomClubSchema.PRESS_TRIGGERS.duplicate(),
		"markings": CustomClubSchema.MARKINGS.duplicate(),
		"style_keys": CustomClubSchema.STYLE_KEYS.duplicate(),
		"personality_keys": CustomClubSchema.PERSONALITY_KEYS.duplicate(),
		"academy_keys": CustomClubSchema.ACADEMY_KEYS.duplicate(),
		"finance_keys": CustomClubSchema.FINANCE_KEYS.duplicate(),
		"sub_stat_keys": FCRatings.sub_stat_keys().duplicate(),
		"limits": limits,
		"nations": nations,
		"coded_codes": coded,
		"competitions": competitions,
		"palette_swatches": ColourPickerActions.SWATCHES.duplicate(),
		"taken": {"names": names, "abbrs": abbrs},
	}
	return U.reply("catalog", true, {"data": data})
