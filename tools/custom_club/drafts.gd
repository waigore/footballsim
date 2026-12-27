extends RefCounted

const U = preload("res://tools/custom_club/util.gd")
const Preview = preload("res://tools/custom_club/preview.gd")
const LEGACY_NOTICE := "Saved finance overrides were cleared — set overrides when placing " \
	+ "this club in a league or custom competition."


static func _validation(club: Dictionary, competition_id: String, clubs: int) -> Dictionary:
	var id := str(club.get("id", ""))
	var schema := CustomClubSchema.validate(club, id)
	var schema_errors: Array = (schema.get("errors", []) as Array).duplicate()
	var draft := CustomClubDraft.new(club, false)
	var steps: Array = []
	for i in range(CustomClubDraft.STEPS.size()):
		draft.step = i
		steps.append({"index": i, "name": str(CustomClubDraft.STEPS[i]),
			"errors": draft.errors_for(i)})
	var ctx := {
		"custom_clubs": [{"file": "%s.json" % id, "doc": club}],
		"stature_cases": [{"club": club, "competition_id": competition_id, "clubs": clubs,
			"result": CustomClubStature.finances(club, competition_id, clubs),
			"academy": CustomClubStature.academy(club)}],
	}
	var report := LeagueSetupConstraints.scan("custom_club", ctx)
	var errors: Array = schema_errors.duplicate()
	for raw in report.get("breaches", []):
		var breach: Dictionary = raw
		errors.append("%s: %s" % [str(breach.get("id", "")), str(breach.get("detail", ""))])
	var valid := bool(schema.get("ok", false)) and int(report.get("count", 0)) == 0
	return {
		"valid": valid,
		"schema_ok": bool(schema.get("ok", false)),
		"errors": errors,
		"steps": steps,
		"constraints": report,
	}


static func init_draft(options: Dictionary) -> Dictionary:
	var verb := "init"
	if options.has("edit") and options.has("clone"):
		return U.fail(verb, "use either --edit or --clone, not both", 2)
	var edit_id := U.option(options, "edit", "").strip_edges()
	var clone_id := U.option(options, "clone", "").strip_edges()
	if options.has("edit") and edit_id == "":
		return U.fail(verb, "--edit requires a club id", 2)
	if options.has("clone") and clone_id == "":
		return U.fail(verb, "--clone requires a club id", 2)
	var warnings: Array = []
	var club: Dictionary = {}
	if edit_id != "" or clone_id != "":
		var source_id := edit_id if edit_id != "" else clone_id
		var read := CustomClubStore.read(source_id)
		if not bool(read.get("ok", false)):
			if not FileAccess.file_exists(CustomClubStore.path_for(source_id)):
				return U.fail(verb, "saved club %s not found" % source_id, 3)
			return U.reply(verb, false, {}, (read.get("errors", []) as Array).duplicate(), [],
				1)
		club = (read["club"] as Dictionary).duplicate(true)
		if edit_id != "":
			if bool(read.get("legacy_finance_overrides", false)):
				warnings.append(LEGACY_NOTICE)
		else:
			club["id"] = CustomClubSchema.new_uuid()
			if club.get("players") is Array:
				for raw in (club["players"] as Array):
					if raw is Dictionary:
						(raw as Dictionary)["id"] = CustomClubSchema.new_uuid()
			if club.get("identity") is Dictionary:
				var identity: Dictionary = club["identity"]
				identity["name"] = "%s (copy)" % str(identity.get("name", "New Club"))
		if clone_id != "" and options.has("name") \
				and U.option(options, "name", "").strip_edges() != "":
			if club.get("identity") is Dictionary:
				(club["identity"] as Dictionary)["name"] = U.option(options, "name", "").strip_edges()
	else:
		var name := U.option(options, "name", CustomClubsFlow.unique_name(
			CustomClubDefaults.NAME, CustomClubsFlow.rows(CustomClubStore.list())))
		var stature := U.option(options, "stature",
			CustomClubStature.DEFAULT_STATURE).strip_edges()
		if not CustomClubStature.ids().has(stature):
			return U.fail(verb, "stature: must be one of %s" % ", ".join(
				PackedStringArray(CustomClubStature.ids())), 1)
		var nation := U.option(options, "nation", CustomClubDefaults.NATION).strip_edges().to_upper()
		if not CustomClubSchema.nation_ok(nation):
			return U.fail(verb, "identity.nation: must be a known 3-letter country code", 1)
		var seed_read := U.int_option(options, "seed", randi() % 100000)
		if not bool(seed_read["ok"]):
			return U.fail(verb, str(seed_read["error"]), 2)
		var club_id := ""
		if options.has("id"):
			club_id = U.option(options, "id", "").strip_edges()
			if not CustomClubSchema.is_uuid(club_id):
				return U.fail(verb, "id: must be a lowercase UUID v4", 1)
		else:
			club_id = CustomClubSchema.new_uuid()
		club = CustomClubDefaults.build(name, stature, nation, int(seed_read["value"]), club_id)
	var path := ""
	if options.has("draft") and U.option(options, "draft", "").strip_edges() != "":
		path = U.normalize_draft(U.option(options, "draft", ""))
	else:
		path = U.DRAFTS_DIR.path_join("%s.json" % str(club.get("id", "")))
	if FileAccess.file_exists(path) and not U.flag(options, "force"):
		return U.fail(verb, "draft already exists: %s (pass --force to overwrite)"
			% U.globalize(path), 1)
	var validation := _validation(club, "PL", Preview.competition_clubs("PL"))
	if not bool(validation["valid"]):
		return U.reply(verb, false, {"draft": U.globalize(path), "club_id": str(club.get("id", "")),
			"valid": false}, (validation["errors"] as Array).duplicate(), warnings, 1)
	var problem := U.write_draft(path, club)
	if problem != "":
		return U.fail(verb, problem, 1, {"draft": U.globalize(path),
			"club_id": str(club.get("id", ""))}, warnings)
	var summary := U.summary(club, true)
	return U.reply(verb, true, {
		"draft": U.globalize(path),
		"club_id": str(club.get("id", "")),
		"valid": true,
		"summary": summary,
	}, [], warnings)


static func update_draft(options: Dictionary) -> Dictionary:
	var verb := "update"
	var draft_arg := U.draft_arg(options, verb)
	if not bool(draft_arg["ok"]):
		return draft_arg["outcome"]
	var path := str(draft_arg["path"])
	var loaded := U.load_draft(path)
	if not bool(loaded["ok"]):
		return U.fail(verb, str(loaded["error"]), int(loaded["code"]))
	var has_json := options.has("json")
	var has_sets := options.has("set")
	var has_style := options.has("style-preset")
	var has_manager := options.has("manager-preset")
	var has_auto := options.has("auto-colours")
	if not (has_json or has_sets or has_style or has_manager or has_auto):
		return U.fail(verb, "no update flags given (use --json, --set, --style-preset, "
			+ "--manager-preset, or --auto-colours)", 2)
	var draft := CustomClubDraft.new(loaded["club"], false)
	var club: Dictionary = draft.club
	if has_json:
		var parsed := U.parse_json_object(U.option(options, "json", ""))
		if not bool(parsed["ok"]):
			return U.fail(verb, "--json: %s" % str(parsed["error"]), 2)
		U.deep_merge(club, parsed["value"] as Dictionary)
	if has_sets:
		for raw_set in U.option_list(options, "set"):
			var text := str(raw_set)
			var split := text.find("=")
			if split <= 0:
				return U.fail(verb, "--set must be written <path>=<value>", 2)
			var field_path := text.substr(0, split).strip_edges()
			var raw_value := text.substr(split + 1)
			if field_path == "":
				return U.fail(verb, "--set must be written <path>=<value>", 2)
			var set_result := U.set_dotted(club, field_path, raw_value)
			if not bool(set_result["ok"]):
				return U.fail(verb, str(set_result["error"]), int(set_result.get("code", 2)))
	if has_style:
		var style_id := U.option(options, "style-preset", "").strip_edges()
		if not CustomClubPresets.ORDER.has(style_id):
			return U.fail(verb, "unknown style preset '%s' (valid: %s)" % [style_id,
				", ".join(PackedStringArray(CustomClubPresets.ORDER))], 2)
		draft.apply_style(style_id)
	if has_manager:
		var manager_id := U.option(options, "manager-preset", "").strip_edges()
		if not CustomClubPresets.ORDER.has(manager_id):
			return U.fail(verb, "unknown manager preset '%s' (valid: %s)" % [manager_id,
				", ".join(PackedStringArray(CustomClubPresets.ORDER))], 2)
		draft.apply_manager(manager_id)
	if has_auto:
		var auto_text := U.option(options, "auto-colours", "").strip_edges().to_lower()
		if auto_text != "on" and auto_text != "off":
			return U.fail(verb, "--auto-colours must be on or off", 2)
		draft.set_auto_colours(auto_text == "on")
	club = draft.club
	var problem := U.write_draft(path, club)
	if problem != "":
		return U.fail(verb, problem, 1, {"draft": U.globalize(path)})
	var checked := CustomClubSchema.validate(club, str(club.get("id", "")))
	var valid := bool(checked.get("ok", false))
	return U.reply(verb, true, {
		"draft": U.globalize(path),
		"valid": valid,
		"summary": U.summary(club, valid),
	}, (checked.get("errors", []) as Array).duplicate(), [], 0)


static func squad_op(options: Dictionary) -> Dictionary:
	var verb := "squad"
	var draft_arg := U.draft_arg(options, verb)
	if not bool(draft_arg["ok"]):
		return draft_arg["outcome"]
	var path := str(draft_arg["path"])
	var loaded := U.load_draft(path)
	if not bool(loaded["ok"]):
		return U.fail(verb, str(loaded["error"]), int(loaded["code"]))
	var modes: Array = []
	for key in ["regenerate", "add", "edit", "remove"]:
		if options.has(key):
			modes.append(key)
	if modes.size() != 1:
		return U.fail(verb, "choose exactly one of --regenerate, --add, --edit, or --remove", 2)
	var mode := str(modes[0])
	if mode == "add":
		if not options.has("name"):
			return U.fail(verb, "--add requires --name <text>", 2)
		if U.option(options, "name", "").strip_edges() == "":
			return U.fail(verb, "players.name: must not be empty", 1)
	var club: Dictionary = loaded["club"]
	var payload := {}
	if mode == "regenerate":
		payload = _regenerate(club, options)
	elif mode == "add":
		payload = _add_player(club, options)
	elif mode == "edit":
		var index_read := U.int_option(options, "edit", -1)
		if not bool(index_read["ok"]):
			return U.fail(verb, str(index_read["error"]), 2)
		payload = _edit_player(club, int(index_read["value"]), options)
	else:
		var index_read2 := U.int_option(options, "remove", -1)
		if not bool(index_read2["ok"]):
			return U.fail(verb, str(index_read2["error"]), 2)
		payload = _remove_player(club, int(index_read2["value"]))
	if not bool(payload.get("ok", false)):
		var code := int(payload.get("code", 1))
		var errors: Array = []
		if payload.has("errors"):
			errors = (payload["errors"] as Array).duplicate()
		else:
			errors = [str(payload.get("error", "squad operation failed"))]
		return U.reply(verb, false, {"draft": U.globalize(path)}, errors, [], code)
	club = payload["club"]
	var problem := U.write_draft(path, club)
	if problem != "":
		return U.fail(verb, problem, 1, {"draft": U.globalize(path)})
	var checked := CustomClubSchema.validate(club, str(club.get("id", "")))
	var valid := bool(checked.get("ok", false))
	var fields := {
		"draft": U.globalize(path),
		"valid": valid,
		"summary": U.summary(club, valid),
		"action": mode,
		"players": U.players_list(club),
	}
	for key in ["index", "player", "removed", "seed"]:
		if payload.has(key):
			fields[key] = payload[key]
	return U.reply(verb, true, fields, (checked.get("errors", []) as Array).duplicate(), [])


static func _regenerate(club: Dictionary, options: Dictionary) -> Dictionary:
	var previous: Variant = club.get("squad_seed")
	var old_valid: bool = previous != null and CustomClubSchema.whole(previous)
	var seed_value := 0
	if options.has("seed"):
		var seed_read := U.int_option(options, "seed", 0)
		if not bool(seed_read["ok"]):
			return {"ok": false, "code": 2, "error": str(seed_read["error"])}
		seed_value = int(seed_read["value"])
	elif old_valid:
		seed_value = (int(previous) + 1 + randi() % 99999) % 100000
	else:
		seed_value = randi() % 100000
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var tactics: Dictionary = club.get("tactics", {}) if club.get("tactics") is Dictionary \
		else {}
	var strength := CustomClubStature.strength(str(club.get("stature", "")))
	var generated := CustomClubSquad.generate(strength, str(identity.get("nation", "")),
		str(tactics.get("formation", Formations.DEFAULT_FORMATION)), seed_value)
	club["squad_seed"] = seed_value
	club["players"] = generated
	var errors := CustomClubPlayers.validate(club)
	if not errors.is_empty():
		return {"ok": false, "code": 1, "error": "the regenerated squad is invalid",
			"errors": errors}
	return {"ok": true, "club": club, "seed": seed_value}


static func _identity_nation(club: Dictionary) -> String:
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var code := str(identity.get("nation", ""))
	if MarketNationalities.known(code):
		return MarketNationalities.display(code)
	return "England"


static func _next_number(players: Array) -> int:
	var used := {}
	for raw in players:
		if raw is Dictionary and CustomClubSchema.whole((raw as Dictionary).get("number")):
			used[int((raw as Dictionary)["number"])] = true
	for number in range(1, 100):
		if not used.has(number):
			return number
	return -1


static func _add_player(club: Dictionary, options: Dictionary) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if players.size() >= CustomClubPlayers.MAX_PLAYERS:
		return {"ok": false, "code": 1,
			"error": "squad already holds the maximum %d players" % CustomClubPlayers.MAX_PLAYERS}
	var name := U.option(options, "name", "").strip_edges()
	if name == "":
		return {"ok": false, "code": 1, "error": "players.name: must not be empty"}
	var role := U.option(options, "role", "CB").strip_edges().to_upper()
	if not U.role_ok(role):
		return {"ok": false, "code": 2, "error": "unknown role '%s' (valid: %s)" % [role,
			", ".join(PackedStringArray(Formations.CANONICAL_ROLES))]}
	var number := 0
	if options.has("number"):
		var number_read := U.int_option(options, "number", 0)
		if not bool(number_read["ok"]):
			return {"ok": false, "code": 2, "error": str(number_read["error"])}
		number = int(number_read["value"])
		if not CustomClubSchema.whole_in(number, 1, 99):
			return {"ok": false, "code": 1, "error": "players.number: must be 1 to 99"}
	else:
		number = _next_number(players)
		if number < 0:
			return {"ok": false, "code": 1, "error": "no free shirt number 1 to 99 is left"}
	var age_read := U.int_option(options, "age", 21)
	if not bool(age_read["ok"]):
		return {"ok": false, "code": 2, "error": str(age_read["error"])}
	var age := int(age_read["value"])
	if not CustomClubSchema.whole_in(age, CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE):
		return {"ok": false, "code": 1, "error": "players.age: must be %d to %d" % [
			CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE]}
	var height_read := U.int_option(options, "height", 182)
	if not bool(height_read["ok"]):
		return {"ok": false, "code": 2, "error": str(height_read["error"])}
	var height := int(height_read["value"])
	if not FCRatings.height_ok(height):
		return {"ok": false, "code": 1, "error": "players.height: must be 160 to 210 cm"}
	var nationality := _identity_nation(club)
	if options.has("nationality"):
		var requested := U.option(options, "nationality", "").strip_edges()
		if not MarketNationalities.known(requested):
			return {"ok": false, "code": 1,
				"error": "players.nationality: must be a known nationality"}
		nationality = MarketNationalities.display(requested)
	var stature_strength := CustomClubStature.strength(str(club.get("stature", "")))
	var ovr_read := U.int_option(options, "ovr", stature_strength)
	if not bool(ovr_read["ok"]):
		return {"ok": false, "code": 2, "error": str(ovr_read["error"])}
	var ovr := int(ovr_read["value"])
	if not CustomClubSchema.whole_in(ovr, 1, 99):
		return {"ok": false, "code": 1, "error": "players.ovr: must be a whole number 1 to 99"}
	var extras := {"international_reputation": 1}
	if options.has("potential"):
		var potential_read := U.int_option(options, "potential", 0)
		if not bool(potential_read["ok"]):
			return {"ok": false, "code": 2, "error": str(potential_read["error"])}
		if not CustomClubSchema.whole_in(int(potential_read["value"]), 1, 99):
			return {"ok": false, "code": 1,
				"error": "players.potential: must be a whole number 1 to 99"}
		extras["potential"] = int(potential_read["value"])
	var subs := FCRatings.synthesize_for(ovr, role, 0)
	if options.has("subs"):
		var parsed_subs := U.player_subs(U.option(options, "subs", ""))
		if not bool(parsed_subs["ok"]):
			return {"ok": false, "code": int(parsed_subs["code"]),
				"error": str(parsed_subs["error"])}
		subs.merge(parsed_subs["value"], true)
		var subs_problem := U.complete_subs(subs)
		if subs_problem != "":
			return {"ok": false, "code": 1, "error": subs_problem}
	var row := {
		"id": CustomClubSchema.new_uuid(),
		"name": name,
		"number": number,
		"role": role,
		"pos": FCRatings.position_for(role),
		"age": age,
		"date_of_birth": CustomClubDraft.birth_for(age, ""),
		"nationality": nationality,
		"height": height,
		"extras": extras,
	}
	CustomClubPlayers.derive(row, subs, role)
	players.append(row)
	club["players"] = players
	var errors := CustomClubPlayers.validate(club)
	if not errors.is_empty():
		players.pop_back()
		return {"ok": false, "code": 1, "error": "the player could not be added",
			"errors": errors}
	return {"ok": true, "club": club, "index": players.size() - 1,
		"player": U.players_list(club)[players.size() - 1]}


static func _edit_player(club: Dictionary, index: int, options: Dictionary) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if index < 0 or index >= players.size() or not players[index] is Dictionary:
		return {"ok": false, "code": 3, "error": "player index %d not found" % index}
	var fields := ["name", "number", "role", "age", "nationality", "height", "ovr",
		"potential", "subs"]
	var touched := false
	for field in fields:
		if options.has(field):
			touched = true
	if not touched:
		return {"ok": false, "code": 2, "error": "no player fields given to edit"}
	var original: Dictionary = players[index]
	var row: Dictionary = original.duplicate(true)
	var current_role := str(row.get("role", "GK"))
	var new_role := current_role
	if options.has("name"):
		var name := U.option(options, "name", "").strip_edges()
		if name == "":
			return {"ok": false, "code": 1, "error": "players.name: must not be empty"}
		row["name"] = name
	if options.has("number"):
		var number_read := U.int_option(options, "number", 0)
		if not bool(number_read["ok"]):
			return {"ok": false, "code": 2, "error": str(number_read["error"])}
		if not CustomClubSchema.whole_in(int(number_read["value"]), 1, 99):
			return {"ok": false, "code": 1, "error": "players.number: must be 1 to 99"}
		row["number"] = int(number_read["value"])
	if options.has("nationality"):
		var requested := U.option(options, "nationality", "").strip_edges()
		if not MarketNationalities.known(requested):
			return {"ok": false, "code": 1,
				"error": "players.nationality: must be a known nationality"}
		row["nationality"] = MarketNationalities.display(requested)
	if options.has("height"):
		var height_read := U.int_option(options, "height", 0)
		if not bool(height_read["ok"]):
			return {"ok": false, "code": 2, "error": str(height_read["error"])}
		if not FCRatings.height_ok(int(height_read["value"])):
			return {"ok": false, "code": 1, "error": "players.height: must be 160 to 210 cm"}
		row["height"] = int(height_read["value"])
	if options.has("age"):
		var age_read := U.int_option(options, "age", 0)
		if not bool(age_read["ok"]):
			return {"ok": false, "code": 2, "error": str(age_read["error"])}
		if not CustomClubSchema.whole_in(int(age_read["value"]), CustomClubPlayers.MIN_AGE,
				CustomClubPlayers.MAX_AGE):
			return {"ok": false, "code": 1, "error": "players.age: must be %d to %d" % [
				CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE]}
		row["age"] = int(age_read["value"])
		row["date_of_birth"] = CustomClubDraft.birth_for(int(row["age"]),
			str(row.get("date_of_birth", "")))
	if options.has("role"):
		new_role = U.option(options, "role", "").strip_edges().to_upper()
		if not U.role_ok(new_role):
			return {"ok": false, "code": 2, "error": "unknown role '%s' (valid: %s)" % [new_role,
				", ".join(PackedStringArray(Formations.CANONICAL_ROLES))]}
		row["role"] = new_role
		row["pos"] = FCRatings.position_for(new_role)
	var extras: Dictionary = row.get("extras", {}) if row.get("extras") is Dictionary else {}
	if options.has("potential"):
		var potential_read := U.int_option(options, "potential", 0)
		if not bool(potential_read["ok"]):
			return {"ok": false, "code": 2, "error": str(potential_read["error"])}
		if not CustomClubSchema.whole_in(int(potential_read["value"]), 1, 99):
			return {"ok": false, "code": 1,
				"error": "players.potential: must be a whole number 1 to 99"}
		extras["potential"] = int(potential_read["value"])
	row["extras"] = extras
	var subs_value: Dictionary = {}
	if options.has("subs"):
		var parsed_subs := U.player_subs(U.option(options, "subs", ""))
		if not bool(parsed_subs["ok"]):
			return {"ok": false, "code": int(parsed_subs["code"]),
				"error": str(parsed_subs["error"])}
		var existing: Dictionary = row.get("subs", {}) if row.get("subs") is Dictionary else {}
		subs_value = existing.duplicate(true)
		subs_value.merge(parsed_subs["value"], true)
		var subs_problem := U.complete_subs(subs_value)
		if subs_problem != "":
			return {"ok": false, "code": 1, "error": subs_problem}
	elif options.has("ovr"):
		var ovr_read := U.int_option(options, "ovr", 0)
		if not bool(ovr_read["ok"]):
			return {"ok": false, "code": 2, "error": str(ovr_read["error"])}
		if not CustomClubSchema.whole_in(int(ovr_read["value"]), 1, 99):
			return {"ok": false, "code": 1, "error": "players.ovr: must be a whole number 1 to 99"}
		subs_value = FCRatings.synthesize_for(int(ovr_read["value"]), new_role, 0)
	else:
		var existing2: Dictionary = row.get("subs", {}) if row.get("subs") is Dictionary else {}
		subs_value = existing2.duplicate(true)
	CustomClubPlayers.derive(row, subs_value, new_role)
	players[index] = row
	var errors := CustomClubPlayers.validate(club)
	if not errors.is_empty():
		players[index] = original
		return {"ok": false, "code": 1, "error": "the player edit is invalid", "errors": errors}
	return {"ok": true, "club": club, "index": index,
		"player": U.players_list(club)[index]}


static func _remove_player(club: Dictionary, index: int) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if index < 0 or index >= players.size() or not players[index] is Dictionary:
		return {"ok": false, "code": 3, "error": "player index %d not found" % index}
	if players.size() <= CustomClubPlayers.MIN_PLAYERS:
		return {"ok": false, "code": 1,
			"error": "cannot remove below the minimum %d players" % CustomClubPlayers.MIN_PLAYERS}
	var removed: Dictionary = players[index]
	players.remove_at(index)
	club["players"] = players
	var errors := CustomClubPlayers.validate(club)
	if not errors.is_empty():
		players.insert(index, removed)
		return {"ok": false, "code": 1, "error": "the squad would become invalid",
			"errors": errors}
	return {"ok": true, "club": club, "removed": U.players_list({"players": [removed]})[0]}


static func validate_draft(options: Dictionary) -> Dictionary:
	var verb := "validate"
	var draft_arg := U.draft_arg(options, verb)
	if not bool(draft_arg["ok"]):
		return draft_arg["outcome"]
	var path := str(draft_arg["path"])
	var loaded := U.load_draft(path)
	if not bool(loaded["ok"]):
		return U.fail(verb, str(loaded["error"]), int(loaded["code"]))
	var target := Preview.target_for(options)
	if not bool(target["ok"]):
		return U.fail(verb, str(target["error"]), int(target["code"]))
	var result := _validation(loaded["club"], str(target["competition_id"]),
		int(target["clubs"]))
	return U.reply(verb, bool(result["valid"]), {
		"draft": U.globalize(path),
		"valid": bool(result["valid"]),
		"steps": result["steps"],
		"constraints": result["constraints"],
	}, (result["errors"] as Array).duplicate(), [], 0 if bool(result["valid"]) else 1)


static func save_draft(options: Dictionary) -> Dictionary:
	var verb := "save"
	var draft_arg := U.draft_arg(options, verb)
	if not bool(draft_arg["ok"]):
		return draft_arg["outcome"]
	var path := str(draft_arg["path"])
	var dry_run := U.flag(options, "dry-run")
	var out_raw := U.option(options, "out", "").strip_edges()
	var has_out := options.has("out")
	if has_out and out_raw == "":
		return U.fail(verb, "--out must not be empty", 2)
	if dry_run and has_out:
		return U.fail(verb, "use either --dry-run or --out, not both", 2)
	var loaded := U.load_draft(path)
	if not bool(loaded["ok"]):
		return U.fail(verb, str(loaded["error"]), int(loaded["code"]))
	var club: Dictionary = loaded["club"]
	var target := Preview.target_for({})
	if not bool(target["ok"]):
		return U.fail(verb, str(target["error"]), int(target["code"]))
	var validation := _validation(club, str(target["competition_id"]),
		int(target["clubs"]))
	var id := str(club.get("id", ""))
	if not bool(validation["valid"]):
		return U.reply(verb, false, {
			"written": false,
			"stored": false,
			"id": id,
			"path": "",
			"fingerprint": "",
			"warnings": [],
		}, (validation["errors"] as Array).duplicate(), [], 1)
	var warnings: Array = []
	for raw_name in LeagueSaveCatalog.referencing(id):
		var name := str(raw_name)
		warnings.append("Save \"%s\" uses this club; opening it after the club file changes shows the \"edited since this save started\" notice and keeps its saved copy."
			% name)
	var fingerprint := str(CustomClubSchema.fingerprint(club))
	if dry_run:
		return U.reply(verb, true, {
			"written": false,
			"stored": false,
			"id": id,
			"path": CustomClubStore.path_for(id),
			"fingerprint": fingerprint,
			"warnings": warnings,
		}, [], warnings)
	if has_out:
		var out_path := U.normalize_output(out_raw, id)
		var folder := out_path.get_base_dir()
		if folder == "":
			folder = "user://"
		var problem := CustomClubStore.atomic_write(folder, out_path,
			JSON.stringify(CustomClubSchema.canonical(club), "  ", true))
		if problem != "":
			return U.fail(verb, problem, 1, {"written": false, "stored": false, "id": id,
				"path": out_path, "fingerprint": fingerprint, "warnings": warnings}, warnings)
		return U.reply(verb, true, {
			"written": true,
			"stored": false,
			"id": id,
			"path": out_path,
			"fingerprint": fingerprint,
			"warnings": warnings,
		}, [], warnings)
	var wrote := CustomClubStore.write(club)
	if not bool(wrote.get("ok", false)):
		return U.reply(verb, false, {
			"written": false,
			"stored": false,
			"id": id,
			"path": str(wrote.get("path", "")),
			"fingerprint": "",
			"warnings": warnings,
		}, (wrote.get("errors", []) as Array).duplicate(), warnings, 1)
	U.delete_file(path)
	return U.reply(verb, true, {
		"written": true,
		"stored": true,
		"id": id,
		"path": str(wrote.get("path", "")),
		"fingerprint": str(wrote.get("fingerprint", "")),
		"warnings": warnings,
	}, [], warnings)
