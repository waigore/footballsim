extends RefCounted


static func build() -> Dictionary:
	var competitions: Array = []
	var db_error := ""
	if PLDatabase.get_db() == null:
		db_error = "the shipped seed could not be opened"
	else:
		for row in PLDatabase.rows(
				"SELECT id, name, short_name, rules FROM competition ORDER BY id;"):
			var record: Dictionary = row
			var kind := "league"
			var rules_raw: Variant = record.get("rules", "{}")
			if rules_raw is String:
				var parsed: Variant = JSON.parse_string(str(rules_raw))
				if parsed is Dictionary:
					kind = str((parsed as Dictionary).get("kind", "league"))
			elif rules_raw is Dictionary:
				kind = str((rules_raw as Dictionary).get("kind", "league"))
			competitions.append({"id": str(record.get("id", "")),
				"name": str(record.get("name", "")),
				"short_name": str(record.get("short_name", "")),
				"kind": kind})
	var statures: Array = []
	for raw in CustomClubStature.levels():
		var level: Dictionary = raw
		statures.append({
			"id": str(level.get("id", "")),
			"label": str(level.get("label", "")),
			"capacity": int(level.get("capacity", 0)),
			"strength": int(level.get("strength", 0)),
			"academy": int(level.get("academy", 3)),
			"revenue_scale": float(level.get("revenue_scale", 1.0)),
		})
	var formations: Array = []
	var formation_ids: Array = Formations.catalogue_ids().duplicate()
	formation_ids.sort()
	for raw_id in formation_ids:
		var formation_id := str(raw_id)
		var roles: Array = Formations.jobs(formation_id)
		var positions: Array = []
		for shirt in Formations.shirts(formation_id):
			var row: Dictionary = shirt
			var pos: Vector2 = row.get("pos", Vector2.ZERO)
			positions.append({"role": str(row.get("job", "")), "x": snappedf(pos.x, 0.01),
				"y": snappedf(pos.y, 0.01)})
		formations.append({"id": formation_id, "roles": roles, "positions": positions})
	var presets: Array = []
	for raw_preset in CustomClubPresets.ORDER:
		var preset_id := str(raw_preset)
		var spec: Dictionary = CustomClubPresets.preset(preset_id)
		var personality: Dictionary = {}
		for key in CustomClubSchema.PERSONALITY_KEYS:
			personality[str(key)] = float(spec.get(str(key), 0.5))
		var entry := {
			"id": preset_id,
			"label": CustomClubPresets.label(preset_id),
			"formation": str(spec.get("formation", Formations.DEFAULT_FORMATION)),
			"mentality": str(spec.get("mentality", "balanced")),
			"levers": (spec.get("levers", []) as Array).duplicate(),
			"trait": str(spec.get("trait", "")),
			"style": CustomClubPresets.style(preset_id),
			"personality": personality,
		}
		for key in ["press_trigger", "marking"]:
			if spec.has(key):
				entry[key] = str(spec[key])
		presets.append(entry)
	var levers: Array = []
	for raw_lever in CustomClubSchema.LEVERS:
		var lever := str(raw_lever)
		levers.append({"id": lever, "label": ManagerProfileCopy.lever_label(lever),
			"effect": ManagerProfileCopy.lever_effect(lever)})
	var nation_codes: Array = []
	for row in MarketNationalities.rows():
		var code := str((row as Dictionary).get("code", ""))
		if CustomClubSchema.nation_ok(code):
			nation_codes.append({"code": code, "name": str((row as Dictionary).get("name", ""))})
	var out := {
		"ok": true,
		"statures": statures,
		"formations": formations,
		"presets": presets,
		"badge_patterns": CustomClubSchema.PATTERNS.duplicate(),
		"mentalities": CustomClubSchema.MENTALITIES.duplicate(),
		"levers": levers,
		"press_triggers": CustomClubSchema.PRESS_TRIGGERS.duplicate(),
		"markings": CustomClubSchema.MARKINGS.duplicate(),
		"style_keys": CustomClubSchema.STYLE_KEYS.duplicate(),
		"personality_keys": CustomClubSchema.PERSONALITY_KEYS.duplicate(),
		"academy_keys": CustomClubSchema.ACADEMY_KEYS.duplicate(),
		"finance_keys": CustomClubSchema.FINANCE_KEYS.duplicate(),
		"nation_codes": nation_codes,
		"competitions": competitions,
		"palette_swatches": ColourPickerPanel.SWATCHES.duplicate(),
		"defaults": {
			"stature": CustomClubStature.DEFAULT_STATURE,
			"formation": Formations.DEFAULT_FORMATION,
			"preset": CustomClubPresets.DEFAULT_PRESET,
			"colours": CustomClubDefaults.COLOURS.duplicate(),
			"manager_name": "Club Manager",
			"nation": CustomClubDefaults.NATION,
		},
	}
	if db_error != "":
		out["warning"] = db_error
	return out
