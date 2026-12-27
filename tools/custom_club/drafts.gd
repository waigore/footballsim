extends RefCounted

const U = preload("res://tools/custom_club/util.gd")
const Preview = preload("res://tools/custom_club/preview.gd")


static func load_draft(path: String) -> Dictionary:
	var loaded := U.read_json(path)
	if not bool(loaded["ok"]):
		return {"ok": false, "error": str(loaded["error"]), "club": {}}
	return {"ok": true, "error": "", "club": loaded["data"]}


static func schema_summary(club: Dictionary) -> Dictionary:
	var checked := CustomClubSchema.validate(club, str(club.get("id", "")))
	return {"ok": bool(checked["ok"]), "errors": (checked.get("errors", []) as Array).duplicate()}


static func validate_club(club: Dictionary, competition_id: String, clubs: int,
		result_override: Dictionary = {}) -> Dictionary:
	var schema := CustomClubSchema.validate(club, str(club.get("id", "")))
	var errors: Array = (schema.get("errors", []) as Array).duplicate()
	var draft := CustomClubDraft.new(club, false)
	var steps: Array = []
	var covered := {}
	var last_step := CustomClubDraft.STEPS.size() - 1
	for i in range(last_step):
		var step_errors: Array = draft.errors_for(i)
		for line in step_errors:
			covered[str(line)] = true
		steps.append({"index": i, "name": str(CustomClubDraft.STEPS[i]),
			"errors": step_errors})
	var review_errors: Array = []
	for line in errors:
		if not covered.has(str(line)):
			review_errors.append(str(line))
	steps.append({"index": last_step, "name": str(CustomClubDraft.STEPS[last_step]),
		"errors": review_errors})
	var ctx := Preview.constraint_ctx(club, competition_id, clubs, result_override)
	var report := LeagueSetupConstraints.scan("custom_club", ctx)
	var breaches: Array = []
	for raw in report.get("breaches", []):
		var row: Dictionary = raw
		breaches.append({"id": str(row.get("id", "")), "detail": str(row.get("detail", ""))})
	var constraint_ok := breaches.is_empty()
	return {
		"ok": bool(schema["ok"]) and constraint_ok,
		"schema_ok": bool(schema["ok"]),
		"errors": errors,
		"steps": steps,
		"constraints": {
			"ok": constraint_ok,
			"scope": "custom_club",
			"count": breaches.size(),
			"breaches": breaches,
			"checked": int(report.get("checked", 0)),
			"total": int(report.get("total", 0)),
			"deferred": int(report.get("deferred", 0)),
		},
	}


static func _target_competition(options: Dictionary) -> String:
	var cid := U.option(options, "competition", "PL").strip_edges()
	return cid if cid != "" else "PL"


static func _target_clubs(options: Dictionary, competition_id: String) -> Dictionary:
	var read := U.int_option(options, "clubs", Preview.target_clubs(competition_id))
	if not bool(read["ok"]):
		return read
	if int(read["value"]) <= 0:
		return {"ok": false, "value": 0,
			"error": "--clubs must be a positive whole number"}
	return read


static func _error(verb: String, message: String, path: String = "") -> Dictionary:
	var out := {"ok": false, "verb": verb, "error": message}
	if path != "":
		out["draft"] = path
	return out


static func init_draft(options: Dictionary) -> Dictionary:
	var path := U.draft_path(options)
	var from_id := U.option(options, "from", "").strip_edges()
	var clone_id := U.option(options, "clone", "").strip_edges()
	if from_id != "" and clone_id != "":
		return _error("init", "use either --from or --clone, not both", path)
	var mode := "create"
	var source_id := ""
	var club: Dictionary = {}
	if from_id != "" or clone_id != "":
		source_id = from_id if from_id != "" else clone_id
		var read := CustomClubStore.read(source_id)
		if not bool(read["ok"]):
			return _error("init", "cannot load saved club %s: %s" % [source_id,
				"; ".join(PackedStringArray(read.get("errors", [])))], path)
		club = (read["club"] as Dictionary).duplicate(true)
		if from_id != "":
			mode = "edit"
		else:
			mode = "clone"
			club["id"] = CustomClubSchema.new_uuid()
			if club.get("players") is Array:
				for raw in (club["players"] as Array):
					if raw is Dictionary:
						(raw as Dictionary)["id"] = CustomClubSchema.new_uuid()
			if club.get("identity") is Dictionary:
				var identity: Dictionary = club["identity"]
				identity["name"] = "%s (copy)" % str(identity.get("name", "New Club"))
	else:
		var name := U.option(options, "name", CustomClubDefaults.NAME)
		var stature := U.option(options, "stature", CustomClubStature.DEFAULT_STATURE).strip_edges()
		if not CustomClubStature.ids().has(stature):
			return _error("init", "unknown stature '%s' (valid: %s)" % [stature,
				", ".join(PackedStringArray(CustomClubStature.ids()))], path)
		var nation := U.option(options, "nation", CustomClubDefaults.NATION).strip_edges().to_upper()
		if not CustomClubSchema.nation_ok(nation):
			return _error("init", "unknown nation code '%s'" % nation, path)
		var seed_read := U.int_option(options, "seed", 0)
		if not bool(seed_read["ok"]):
			return _error("init", str(seed_read["error"]), path)
		club = CustomClubDefaults.build(name, stature, nation, int(seed_read["value"]), "")
	if options.has("name") and U.option(options, "name", "").strip_edges() != "":
		if club.get("identity") is Dictionary:
			(club["identity"] as Dictionary)["name"] = U.option(options, "name", "").strip_edges()
	var checked := schema_summary(club)
	if not bool(checked["ok"]):
		return {"ok": false, "verb": "init", "draft": path, "error": "the club draft is invalid",
			"errors": checked["errors"], "steps": validate_club(club, _target_competition(options),
				Preview.target_clubs(_target_competition(options)))["steps"]}
	var wrote := U.write_json(path, club)
	if not bool(wrote["ok"]):
		return _error("init", str(wrote["error"]), path)
	var out := {
		"ok": true,
		"verb": "init",
		"mode": mode,
		"source_id": source_id,
		"draft": path,
		"id": str(club.get("id", "")),
		"summary": U.club_summary(club),
		"players": U.players_summary(club.get("players", []) if club.get("players") is Array else []),
	}
	if U.flag(options, "full"):
		out["club"] = club
	return out


static func update_draft(options: Dictionary) -> Dictionary:
	var path := U.draft_path(options)
	var loaded := load_draft(path)
	if not bool(loaded["ok"]):
		return _error("update", str(loaded["error"]), path)
	var draft := CustomClubDraft.new(loaded["club"], false)
	var changed: Array = []
	for raw_patch in U.option_list(options, "patch"):
		var parsed := U.parse_value(str(raw_patch))
		if not bool(parsed["ok"]):
			return _error("update", str(parsed["error"]), path)
		if not parsed["value"] is Dictionary:
			return _error("update", "--patch must be a JSON object", path)
		U.deep_merge(draft.club, parsed["value"])
		changed.append("patch")
	for raw_set in U.option_list(options, "set"):
		var text := str(raw_set)
		var split := text.find("=")
		if split <= 0:
			return _error("update", "--set must be written path=value", path)
		var field_path := text.substr(0, split).strip_edges()
		var raw_value := text.substr(split + 1)
		if field_path == "":
			return _error("update", "--set must be written path=value", path)
		var parsed_value := U.parse_value(raw_value)
		if not bool(parsed_value["ok"]):
			return _error("update", str(parsed_value["error"]), path)
		var value: Variant = parsed_value["value"]
		if field_path.ends_with("/abbr") or field_path.ends_with("/nation"):
			if value is String:
				value = str(value).strip_edges().to_upper()
		if not U.write_field(draft.club, field_path, value):
			return _error("update", "unknown or unreachable path '%s'" % field_path, path)
		changed.append(field_path)
	if options.has("style"):
		var style_id := U.option(options, "style", "").strip_edges()
		if not CustomClubPresets.ORDER.has(style_id):
			return _error("update", "unknown style preset '%s' (valid: %s)" % [style_id,
				", ".join(PackedStringArray(CustomClubPresets.ORDER))], path)
		draft.apply_style(style_id)
		changed.append("style:%s" % style_id)
	if options.has("manager"):
		var manager_id := U.option(options, "manager", "").strip_edges()
		if not CustomClubPresets.ORDER.has(manager_id):
			return _error("update", "unknown manager preset '%s' (valid: %s)" % [manager_id,
				", ".join(PackedStringArray(CustomClubPresets.ORDER))], path)
		draft.apply_manager(manager_id)
		changed.append("manager:%s" % manager_id)
	if options.has("auto-colours"):
		var auto := U.bool_option(options, "auto-colours", true)
		if not bool(auto["ok"]):
			return _error("update", str(auto["error"]), path)
		draft.set_auto_colours(bool(auto["value"]))
		changed.append("auto_colours:%s" % str(bool(auto["value"])))
	if changed.is_empty():
		return _error("update",
			"no updates given (use --set, --patch, --style, --manager, or --auto-colours)", path)
	var wrote := U.write_json(path, draft.club)
	if not bool(wrote["ok"]):
		return _error("update", str(wrote["error"]), path)
	var out := {
		"ok": true,
		"verb": "update",
		"draft": path,
		"changed": changed,
		"summary": U.club_summary(draft.club),
		"validation": schema_summary(draft.club),
	}
	if U.flag(options, "full"):
		out["club"] = draft.club
	return out


static func squad_op(options: Dictionary) -> Dictionary:
	var path := U.draft_path(options)
	var loaded := load_draft(path)
	if not bool(loaded["ok"]):
		return _error("squad", str(loaded["error"]), path)
	var club: Dictionary = loaded["club"]
	var actions: Array = []
	if options.has("regenerate"):
		actions.append("regenerate")
	if options.has("add"):
		actions.append("add")
	if options.has("edit"):
		actions.append("edit")
	if options.has("remove"):
		actions.append("remove")
	if actions.size() > 1:
		return _error("squad", "choose one of --regenerate, --add, --edit, or --remove", path)
	var action := "summary" if actions.is_empty() else str(actions[0])
	var payload := {}
	if action == "summary":
		payload = {"ok": true, "club": club}
	elif action == "regenerate":
		payload = _regenerate(club, options)
	elif action == "add":
		payload = _add_player(club, options)
	elif action == "edit":
		var index_read := U.int_option(options, "edit", -1)
		if not bool(index_read["ok"]):
			return _error("squad", str(index_read["error"]), path)
		payload = _edit_player(club, int(index_read["value"]), options)
	elif action == "remove":
		var index_read := U.int_option(options, "remove", -1)
		if not bool(index_read["ok"]):
			return _error("squad", str(index_read["error"]), path)
		payload = _remove_player(club, int(index_read["value"]))
	if not bool(payload.get("ok", false)):
		var out := _error("squad", str(payload.get("error", "squad operation failed")), path)
		out["action"] = action
		if payload.has("errors"):
			out["errors"] = payload["errors"]
		return out
	club = payload["club"]
	var wrote := U.write_json(path, club)
	if not bool(wrote["ok"]):
		return _error("squad", str(wrote["error"]), path)
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var out := {
		"ok": true,
		"verb": "squad",
		"draft": path,
		"action": action,
		"players": U.players_summary(players),
		"squad": U.squad_summary(players),
		"validation": schema_summary(club),
	}
	for key in ["index", "player", "strength", "seed", "removed"]:
		if payload.has(key):
			out[key] = payload[key]
	if U.flag(options, "full"):
		out["club"] = club
	return out


static func _regenerate(club: Dictionary, options: Dictionary) -> Dictionary:
	if options.has("stature"):
		var stature := U.option(options, "stature", "").strip_edges()
		if not CustomClubStature.ids().has(stature):
			return {"ok": false, "error": "unknown stature '%s'" % stature}
		if not (club.get("identity") is Dictionary):
			club["identity"] = {}
		club["stature"] = stature
	if options.has("formation"):
		var formation := U.option(options, "formation", "").strip_edges()
		if not Formations.is_catalogue(formation):
			return {"ok": false, "error": "unknown formation '%s' (valid: %s)" % [formation,
				", ".join(PackedStringArray(Formations.catalogue_ids()))]}
		if not (club.get("tactics") is Dictionary):
			club["tactics"] = {}
		(club["tactics"] as Dictionary)["formation"] = formation
	if options.has("nation"):
		var nation := U.option(options, "nation", "").strip_edges().to_upper()
		if not CustomClubSchema.nation_ok(nation):
			return {"ok": false, "error": "unknown nation code '%s'" % nation}
		if not (club.get("identity") is Dictionary):
			club["identity"] = {}
		(club["identity"] as Dictionary)["nation"] = nation
	var seed_fallback := 0
	if club.get("squad_seed") != null and CustomClubSchema.whole(club.get("squad_seed")):
		seed_fallback = int(club["squad_seed"])
	var seed_read := U.int_option(options, "seed", seed_fallback)
	if not bool(seed_read["ok"]):
		return {"ok": false, "error": str(seed_read["error"])}
	club["squad_seed"] = int(seed_read["value"])
	var strength_fallback := CustomClubStature.strength(str(club.get("stature", "")))
	var strength_read := U.int_option(options, "strength", strength_fallback)
	if not bool(strength_read["ok"]):
		return {"ok": false, "error": str(strength_read["error"])}
	var strength := int(strength_read["value"])
	if strength < CustomClubStature.MIN_STRENGTH or strength > CustomClubStature.MAX_STRENGTH:
		return {"ok": false, "error": "--strength must be %d to %d" % [
			CustomClubStature.MIN_STRENGTH, CustomClubStature.MAX_STRENGTH]}
	var rebuilt := CustomClubDefaults.regenerate(club, strength)
	var errors := CustomClubPlayers.validate(rebuilt)
	if not errors.is_empty():
		return {"ok": false, "error": "the regenerated squad is invalid", "errors": errors}
	return {"ok": true, "club": rebuilt, "strength": strength, "seed": int(club["squad_seed"])}


static func _parse_subs(raw: String) -> Dictionary:
	var parsed := U.parse_value(raw)
	if not bool(parsed["ok"]) or not parsed["value"] is Dictionary:
		return {"ok": false, "error": "--subs must be a JSON object of sub-stat values",
			"value": {}}
	var allowed := {}
	for key in FCRatings.sub_stat_keys():
		allowed[str(key)] = true
	var clean := {}
	for raw_key in (parsed["value"] as Dictionary):
		var key := str(raw_key)
		if not allowed.has(key):
			return {"ok": false, "error": "unknown sub-stat '%s'" % key, "value": {}}
		var value: Variant = (parsed["value"] as Dictionary)[raw_key]
		if not CustomClubSchema.whole_in(value, 1, 99):
			return {"ok": false, "error": "sub-stat '%s' must be a whole number 1 to 99" % key,
				"value": {}}
		clean[key] = int(value)
	return {"ok": true, "error": "", "value": clean}


static func _next_number(players: Array) -> int:
	var used := {}
	for raw in players:
		if raw is Dictionary and CustomClubSchema.whole((raw as Dictionary).get("number")):
			used[int((raw as Dictionary)["number"])] = true
	for number in range(1, 100):
		if not used.has(number):
			return number
	return -1


static func _identity_nation(club: Dictionary) -> String:
	var identity: Dictionary = club.get("identity", {}) if club.get("identity") is Dictionary \
		else {}
	var code := str(identity.get("nation", ""))
	if MarketNationalities.known(code):
		return MarketNationalities.display(code)
	return "England"


static func _add_player(club: Dictionary, options: Dictionary) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if players.size() >= CustomClubPlayers.MAX_PLAYERS:
		return {"ok": false, "error": "squad already holds the maximum %d players"
			% CustomClubPlayers.MAX_PLAYERS}
	var name := U.option(options, "name", "New Player").strip_edges()
	if name == "":
		return {"ok": false, "error": "--name must not be empty"}
	var role := U.option(options, "role", "CB").strip_edges().to_upper()
	if not Formations.CANONICAL_ROLES.has(role):
		return {"ok": false, "error": "unknown role '%s' (valid: %s)" % [role,
			", ".join(PackedStringArray(Formations.CANONICAL_ROLES))]}
	var number := 0
	if options.has("number"):
		var number_read := U.int_option(options, "number", 0)
		if not bool(number_read["ok"]):
			return {"ok": false, "error": str(number_read["error"])}
		number = int(number_read["value"])
		if not CustomClubSchema.whole_in(number, 1, 99):
			return {"ok": false, "error": "--number must be 1 to 99"}
	else:
		number = _next_number(players)
		if number < 0:
			return {"ok": false, "error": "no free shirt number 1 to 99 is left"}
	var age_read := U.int_option(options, "age", 21)
	if not bool(age_read["ok"]):
		return {"ok": false, "error": str(age_read["error"])}
	var age := int(age_read["value"])
	if not CustomClubSchema.whole_in(age, CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE):
		return {"ok": false, "error": "--age must be %d to %d" % [CustomClubPlayers.MIN_AGE,
			CustomClubPlayers.MAX_AGE]}
	var height_read := U.int_option(options, "height", 182)
	if not bool(height_read["ok"]):
		return {"ok": false, "error": str(height_read["error"])}
	var height := int(height_read["value"])
	if not FCRatings.height_ok(height):
		return {"ok": false, "error": "--height must be 160 to 210 cm"}
	var nationality := _identity_nation(club)
	if options.has("nationality"):
		var requested := U.option(options, "nationality", "").strip_edges()
		if not MarketNationalities.known(requested):
			return {"ok": false, "error": "unknown nationality '%s'" % requested}
		nationality = MarketNationalities.display(requested)
	var stature_strength := CustomClubStature.strength(str(club.get("stature", "")))
	var ovr_read := U.int_option(options, "ovr", stature_strength)
	if not bool(ovr_read["ok"]):
		return {"ok": false, "error": str(ovr_read["error"])}
	var ovr := int(ovr_read["value"])
	if not CustomClubSchema.whole_in(ovr, 1, 99):
		return {"ok": false, "error": "--ovr must be a whole number 1 to 99"}
	var extras := {"international_reputation": 1}
	if options.has("potential"):
		var potential_read := U.int_option(options, "potential", 0)
		if not bool(potential_read["ok"]):
			return {"ok": false, "error": str(potential_read["error"])}
		if not CustomClubSchema.whole_in(int(potential_read["value"]), 1, 99):
			return {"ok": false, "error": "--potential must be a whole number 1 to 99"}
		extras["potential"] = int(potential_read["value"])
	var subs: Dictionary = FCRatings.synthesize_for(ovr, role)
	if options.has("subs"):
		var parsed_subs := _parse_subs(U.option(options, "subs", ""))
		if not bool(parsed_subs["ok"]):
			return {"ok": false, "error": str(parsed_subs["error"])}
		subs.merge(parsed_subs["value"], true)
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
		return {"ok": false, "error": "the player could not be added", "errors": errors}
	return {"ok": true, "club": club, "index": players.size() - 1,
		"player": U.player_summary(players.size() - 1, row)}


static func _row_ovr(row: Dictionary, fallback: int) -> int:
	if CustomClubSchema.whole_in(row.get("ovr"), 1, 99):
		return int(row["ovr"])
	return fallback


static func _edit_player(club: Dictionary, index: int, options: Dictionary) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if index < 0 or index >= players.size() or not players[index] is Dictionary:
		return {"ok": false, "error": "player index %d is out of range (0..%d)" % [index,
			maxi(players.size() - 1, 0)]}
	var field_names := ["name", "number", "role", "age", "nationality", "height", "ovr",
		"potential", "subs"]
	var touched := false
	for field in field_names:
		if options.has(field) and str(options[field]) != "":
			touched = true
	if not touched:
		return {"ok": false, "error": "no player fields given to edit"}
	var original: Dictionary = players[index]
	var row: Dictionary = original.duplicate(true)
	var current_role := str(row.get("role", "GK"))
	var new_role := current_role
	if options.has("role"):
		new_role = U.option(options, "role", "").strip_edges().to_upper()
		if not Formations.CANONICAL_ROLES.has(new_role):
			return {"ok": false, "error": "unknown role '%s'" % new_role}
		row["role"] = new_role
		row["pos"] = FCRatings.position_for(new_role)
	if options.has("name"):
		var name := U.option(options, "name", "").strip_edges()
		if name == "":
			return {"ok": false, "error": "--name must not be empty"}
		row["name"] = name
	if options.has("number"):
		var number_read := U.int_option(options, "number", 0)
		if not bool(number_read["ok"]):
			return {"ok": false, "error": str(number_read["error"])}
		if not CustomClubSchema.whole_in(int(number_read["value"]), 1, 99):
			return {"ok": false, "error": "--number must be 1 to 99"}
		row["number"] = int(number_read["value"])
	if options.has("age"):
		var age_read := U.int_option(options, "age", 0)
		if not bool(age_read["ok"]):
			return {"ok": false, "error": str(age_read["error"])}
		if not CustomClubSchema.whole_in(int(age_read["value"]), CustomClubPlayers.MIN_AGE,
				CustomClubPlayers.MAX_AGE):
			return {"ok": false, "error": "--age must be %d to %d" % [
				CustomClubPlayers.MIN_AGE, CustomClubPlayers.MAX_AGE]}
		row["age"] = int(age_read["value"])
		row["date_of_birth"] = CustomClubDraft.birth_for(int(row["age"]),
			str(row.get("date_of_birth", "")))
	if options.has("nationality"):
		var requested := U.option(options, "nationality", "").strip_edges()
		if not MarketNationalities.known(requested):
			return {"ok": false, "error": "unknown nationality '%s'" % requested}
		row["nationality"] = MarketNationalities.display(requested)
	if options.has("height"):
		var height_read := U.int_option(options, "height", 0)
		if not bool(height_read["ok"]):
			return {"ok": false, "error": str(height_read["error"])}
		if not FCRatings.height_ok(int(height_read["value"])):
			return {"ok": false, "error": "--height must be 160 to 210 cm"}
		row["height"] = int(height_read["value"])
	var extras: Dictionary = row.get("extras", {}) if row.get("extras") is Dictionary else {}
	if options.has("potential"):
		var potential_read := U.int_option(options, "potential", 0)
		if not bool(potential_read["ok"]):
			return {"ok": false, "error": str(potential_read["error"])}
		if not CustomClubSchema.whole_in(int(potential_read["value"]), 1, 99):
			return {"ok": false, "error": "--potential must be a whole number 1 to 99"}
		extras["potential"] = int(potential_read["value"])
	row["extras"] = extras
	var have_ovr := options.has("ovr")
	var ovr_value := 0
	if have_ovr:
		var ovr_read2 := U.int_option(options, "ovr", 0)
		if not bool(ovr_read2["ok"]):
			return {"ok": false, "error": str(ovr_read2["error"])}
		ovr_value = int(ovr_read2["value"])
		if not CustomClubSchema.whole_in(ovr_value, 1, 99):
			return {"ok": false, "error": "--ovr must be a whole number 1 to 99"}
	var have_subs := options.has("subs")
	var subs_value := {}
	if have_subs:
		var parsed_subs := _parse_subs(U.option(options, "subs", ""))
		if not bool(parsed_subs["ok"]):
			return {"ok": false, "error": str(parsed_subs["error"])}
		subs_value = parsed_subs["value"]
	var side_strength := CustomClubStature.strength(str(club.get("stature", "")))
	var role_changed := new_role != current_role
	if have_subs:
		var base_ovr := ovr_value if have_ovr else _row_ovr(row, side_strength)
		var base := FCRatings.synthesize_for(base_ovr, new_role)
		base.merge(subs_value, true)
		CustomClubPlayers.derive(row, base, new_role)
	elif have_ovr:
		CustomClubPlayers.derive(row, FCRatings.synthesize_for(ovr_value, new_role), new_role)
	elif role_changed:
		var current_subs: Variant = row.get("subs")
		if current_subs is Dictionary and not (current_subs as Dictionary).is_empty():
			CustomClubPlayers.derive(row, current_subs as Dictionary, new_role)
		else:
			var base_ovr2 := _row_ovr(row, side_strength)
			CustomClubPlayers.derive(row, FCRatings.synthesize_for(base_ovr2, new_role),
				new_role)
	if role_changed:
		row["pos"] = FCRatings.position_for(new_role)
	players[index] = row
	var errors := CustomClubPlayers.validate(club)
	if not errors.is_empty():
		players[index] = original
		return {"ok": false, "error": "the player edit is invalid", "errors": errors}
	return {"ok": true, "club": club, "index": index,
		"player": U.player_summary(index, row)}


static func _remove_player(club: Dictionary, index: int) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if index < 0 or index >= players.size() or not players[index] is Dictionary:
		return {"ok": false, "error": "player index %d is out of range" % index}
	if players.size() <= CustomClubPlayers.MIN_PLAYERS:
		return {"ok": false, "error": "cannot remove below the minimum %d players"
			% CustomClubPlayers.MIN_PLAYERS}
	var removed: Dictionary = players[index]
	players.remove_at(index)
	club["players"] = players
	var errors := CustomClubPlayers.validate(club)
	if not errors.is_empty():
		players.insert(index, removed)
		return {"ok": false, "error": "the squad would become invalid", "errors": errors}
	return {"ok": true, "club": club, "removed": U.player_summary(index, removed)}


static func validate_draft(options: Dictionary) -> Dictionary:
	var path := U.draft_path(options)
	var loaded := load_draft(path)
	if not bool(loaded["ok"]):
		return _error("validate", str(loaded["error"]), path)
	var competition_id := _target_competition(options)
	var clubs_read := _target_clubs(options, competition_id)
	if not bool(clubs_read["ok"]):
		return _error("validate", str(clubs_read["error"]), path)
	var out := validate_club(loaded["club"], competition_id, int(clubs_read["value"]))
	out["verb"] = "validate"
	out["draft"] = path
	out["competition_id"] = competition_id
	out["clubs"] = int(clubs_read["value"])
	out["club"] = U.club_summary(loaded["club"])
	return out


static func save_draft(options: Dictionary) -> Dictionary:
	var path := U.draft_path(options)
	var loaded := load_draft(path)
	if not bool(loaded["ok"]):
		return _error("save", str(loaded["error"]), path)
	var club: Dictionary = loaded["club"]
	var competition_id := _target_competition(options)
	var clubs_read := _target_clubs(options, competition_id)
	if not bool(clubs_read["ok"]):
		return _error("save", str(clubs_read["error"]), path)
	var validation := validate_club(club, competition_id, int(clubs_read["value"]))
	if not bool(validation["ok"]):
		return {"ok": false, "verb": "save", "draft": path,
			"error": "the draft has validation errors", "errors": validation["errors"],
			"steps": validation["steps"], "validation": validation}
	var id := str(club.get("id", ""))
	var saves := LeagueSaveCatalog.referencing(id)
	var drift_warning := ""
	var warnings: Array = []
	if not saves.is_empty():
		drift_warning = "Overwriting this club will show a drift notice in saved leagues: %s" \
			% ", ".join(PackedStringArray(saves))
		warnings.append(drift_warning)
	var overwrote := FileAccess.file_exists(CustomClubStore.path_for(id))
	var out_raw := U.option(options, "out", "").strip_edges()
	if out_raw != "":
		var out_path := U.output_path(out_raw, id)
		var wrote_out := U.write_json(out_path, club)
		if not bool(wrote_out["ok"]):
			return _error("save", str(wrote_out["error"]), path)
		var summary_out := {"ok": true, "verb": "save", "id": id, "path": out_path,
			"saved_to_store": false, "exported": true, "overwrote": overwrote,
			"fingerprint": CustomClubSchema.fingerprint(club),
			"saves_referencing": saves, "drift_warning": drift_warning,
			"warnings": warnings, "validation": validation, "club": U.club_summary(club)}
		if U.flag(options, "full"):
			summary_out["club_full"] = club
		return summary_out
	var leader := CustomClubStore.write(club)
	if not bool(leader["ok"]):
		return {"ok": false, "verb": "save", "error": "the club could not be written",
			"errors": leader.get("errors", []), "validation": validation}
	var written_club: Dictionary = leader.get("club", club) if leader.get("club") is Dictionary \
		else club
	var out := {"ok": true, "verb": "save", "id": id, "path": str(leader.get("path", "")),
		"saved_to_store": true, "exported": false, "overwrote": overwrote,
		"fingerprint": str(leader.get("fingerprint", "")),
		"saves_referencing": saves, "drift_warning": drift_warning, "warnings": warnings,
		"validation": validation, "club": U.club_summary(written_club)}
	if U.flag(options, "full"):
		out["club_full"] = written_club
	return out
