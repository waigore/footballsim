extends RefCounted

const U = preload("res://tools/custom_club/util.gd")


static func target_clubs(competition_id: String) -> int:
	var rules: Dictionary = LeagueRules.template(competition_id)
	return int(rules.get("clubs", 20))


static func capacity_range(competition_id: String) -> Array:
	if PLDatabase.get_db() == null:
		return [CustomClubSchema.MIN_CAPACITY, 100000]
	var row := PLDatabase.row(
		"SELECT MIN(capacity) AS lo, MAX(capacity) AS hi FROM club "
		+ "WHERE stub = 0 AND competition_id = ?;", [competition_id])
	var low: Variant = row.get("lo")
	var high: Variant = row.get("hi")
	if low == null or high == null or int(low) <= 0 or int(high) <= 0:
		row = PLDatabase.row(
			"SELECT MIN(capacity) AS lo, MAX(capacity) AS hi FROM club WHERE stub = 0;")
		low = row.get("lo")
		high = row.get("hi")
	if low == null or high == null or int(low) <= 0 or int(high) <= 0:
		return [CustomClubSchema.MIN_CAPACITY, 100000]
	return [int(low), int(high)]


static func file_entry(club: Dictionary) -> Dictionary:
	return {"file": "%s.json" % str(club.get("id", "")), "doc": club}


static func stature_case(club: Dictionary, competition_id: String, clubs: int,
		result: Dictionary = {}) -> Dictionary:
	var finance: Dictionary = result if not result.is_empty() \
		else CustomClubStature.finances(club, competition_id, clubs, null)
	return {"club": club, "competition_id": competition_id, "clubs": clubs,
		"overrides": null, "result": finance,
		"academy": CustomClubStature.academy(club)}


static func constraint_ctx(club: Dictionary, competition_id: String, clubs: int,
		result: Dictionary = {}) -> Dictionary:
	return {"custom_clubs": [file_entry(club)],
		"stature_cases": [stature_case(club, competition_id, clubs, result)]}


static func build(options: Dictionary) -> Dictionary:
	var path := U.draft_path(options)
	var loaded := U.read_json(path)
	if not bool(loaded["ok"]):
		return {"ok": false, "verb": "preview", "error": str(loaded["error"]),
			"draft": path}
	var club: Dictionary = loaded["data"]
	var competition_id := U.option(options, "competition", "PL").strip_edges()
	if competition_id == "":
		competition_id = "PL"
	var clubs_read := U.int_option(options, "clubs", target_clubs(competition_id))
	if not bool(clubs_read["ok"]):
		return {"ok": false, "verb": "preview", "error": str(clubs_read["error"]),
			"draft": path}
	var clubs := int(clubs_read["value"])
	if clubs <= 0:
		return {"ok": false, "verb": "preview",
			"error": "--clubs must be a positive whole number", "draft": path}
	var span := capacity_range(competition_id)
	var computed := CustomClubStature.finances(club, competition_id, clubs)
	var envelope := CustomClubStature.envelope(competition_id, clubs, int(span[0]),
		int(span[1]))
	var in_envelope := {}
	for raw_key in CustomClubSchema.FINANCE_KEYS:
		var key := str(raw_key)
		var bounds: Array = envelope.get(key, [0, 0])
		var value := int(computed.get(key, 0))
		in_envelope[key] = value >= int(bounds[0]) and value <= int(bounds[1])
	var kits := _kits(club)
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var squad := U.squad_summary(players)
	var formation := str((club.get("tactics", {}) as Dictionary).get("formation",
		Formations.DEFAULT_FORMATION) if club.get("tactics") is Dictionary \
		else Formations.DEFAULT_FORMATION)
	var formation_groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	if Formations.is_catalogue(formation):
		for job in Formations.jobs(formation):
			var group := U.guess_role_group(str(job))
			if formation_groups.has(group):
				formation_groups[group] = int(formation_groups[group]) + 1
	squad["formation"] = formation
	squad["formation_groups"] = formation_groups
	var wages := _wages(players, int(computed.get("wage_budget", 0)))
	var academy := _academy(club, players)
	var manager := _manager(club)
	var schema_check := CustomClubSchema.validate(club, str(club.get("id", "")))
	return {
		"ok": true,
		"verb": "preview",
		"draft": path,
		"valid": bool(schema_check["ok"]),
		"club": U.club_summary(club),
		"target": {"competition_id": competition_id, "clubs": clubs,
			"capacity_range": span, "capacity_used": _stadium_capacity(club)},
		"finances": {"computed": computed, "envelope": envelope,
			"in_envelope": in_envelope,
			"revenue_scale": CustomClubStature.revenue_scale(str(club.get("stature", "")))},
		"kits": kits,
		"squad": squad,
		"wages": wages,
		"academy": academy,
		"manager": manager,
	}


static func _stadium_capacity(club: Dictionary) -> int:
	var stadium: Dictionary = club.get("stadium", {}) if club.get("stadium") is Dictionary \
		else {}
	return int(stadium.get("capacity", 0)) if CustomClubSchema.whole(stadium.get("capacity")) \
		else 0


static func kits_for(club: Dictionary) -> Dictionary:
	return _kits(club)


static func _kits(club: Dictionary) -> Dictionary:
	var colours_raw: Dictionary = club.get("colours", {}) \
		if club.get("colours") is Dictionary else {}
	var primary := str(colours_raw.get("primary", "#c8102e"))
	if not Color.html_is_valid(primary):
		primary = "#c8102e"
	var shorts := str(colours_raw.get("shorts", "#ffffff"))
	if not Color.html_is_valid(shorts):
		shorts = "#ffffff"
	var keeper := str(colours_raw.get("gk", "#1f7a4c"))
	if not Color.html_is_valid(keeper):
		keeper = "#1f7a4c"
	var block := {"primary": primary, "shorts": shorts, "gk": keeper,
		"pattern": str(colours_raw.get("pattern", "solid"))}
	for raw_key in CustomClubSchema.OPTIONAL_COLOUR_KEYS:
		var key := str(raw_key)
		var value := str(colours_raw.get(key, ""))
		if Color.html_is_valid(value):
			block[key] = value
	if colours_raw.get("away_kits") is Array:
		block["away_kits"] = colours_raw["away_kits"]
	var derived := CustomClubRewrite.colours(block)
	var primary_color := Color.from_string(primary, Color("#c8102e"))
	var shorts_color := Color.from_string(shorts, Color.WHITE)
	var home_clash := Kits.clash(primary_color, shorts_color)
	var crest_second: Color = Kits.ink(primary_color) if home_clash else shorts_color
	var runtime := CustomClubAwayKits.list(block)
	var away_out: Array = []
	for i in range(runtime.size()):
		var kit: Dictionary = runtime[i]
		away_out.append({"index": i, "shirt": str(kit["shirt"]),
			"shorts": str(kit["shorts"]), "pattern": str(kit["pattern"]),
			"clashes_home": CustomClubAwayKits.clashes_with_home(block, kit)})
	return {
		"derived_colours": derived,
		"home_shirt_shorts_clash": home_clash,
		"crest_secondary": "#" + crest_second.to_html(false),
		"away_kits": away_out,
		"away_kit_count": away_out.size(),
		"automatic_change_kit": runtime.is_empty(),
	}


static func _wages(players: Array, budget: int) -> Dictionary:
	var rows: Array = []
	for raw in players:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var ovr := int(row.get("ovr", 0)) if CustomClubSchema.whole(row.get("ovr")) else 0
		rows.append({"id": str(row.get("id", "")), "ovr": ovr})
	var allocation := MarketWages.allocate(rows, budget)
	var total := 0
	var lowest := 0
	var highest := 0
	var seen := false
	for raw_id in allocation:
		var weekly := int(allocation[raw_id])
		total += weekly
		if not seen or weekly < lowest:
			lowest = weekly
		if not seen or weekly > highest:
			highest = weekly
		seen = true
	var list: Array = []
	for i in range(players.size()):
		if not players[i] is Dictionary:
			continue
		var player: Dictionary = players[i]
		var id := str(player.get("id", ""))
		var ovr := int(player.get("ovr", 0)) if CustomClubSchema.whole(player.get("ovr")) else 0
		list.append({"index": i, "id": id, "name": str(player.get("name", "")),
			"ovr": ovr, "weekly": int(allocation.get(id, 0))})
	var annual := total * 52
	return {"budget": budget, "weekly_total": total, "weekly_average": _avg_int(allocation),
		"weekly_min": lowest, "weekly_max": highest, "annual_total": annual,
		"budget_used_share": snappedf(float(annual) / maxf(float(budget), 1.0), 0.001),
		"allocation": list}


static func _avg_int(allocation: Dictionary) -> int:
	if allocation.is_empty():
		return 0
	var total := 0
	for key in allocation:
		total += int(allocation[key])
	return int(round(float(total) / float(allocation.size())))


static func _academy(club: Dictionary, players: Array) -> Dictionary:
	var grades := CustomClubStature.academy(club)
	var facilities := int(grades.get("facilities", 3))
	var coaching := int(grades.get("coaching", 3))
	var mentoring := int(grades.get("mentoring", 3))
	var effects := AcademyGradeEffects.effect_rows(grades, players, true, "",
		str(club.get("id", "draft")))
	return {
		"grades": grades,
		"multipliers": {
			"growth_env": DevelopmentCurve.env_up(facilities, coaching),
			"decline_env": DevelopmentCurve.env_down(facilities, coaching),
			"mentor_boost": DevelopmentCurve.mentor(mentoring, true),
			"baseline_growth_env": DevelopmentCurve.env_up(3, 3),
			"baseline_decline_env": DevelopmentCurve.env_down(3, 3),
			"baseline_mentor": DevelopmentCurve.MENTOR_BASE,
		},
		"effects": effects,
		"players_with_mentor": AcademyGradeEffects.players_with_mentor(players, true, "",
			str(club.get("id", "draft"))),
	}


static func _manager(club: Dictionary) -> Dictionary:
	var tactics: Dictionary = club.get("tactics", {}) if club.get("tactics") is Dictionary \
		else {}
	var manager: Dictionary = club.get("manager", {}) if club.get("manager") is Dictionary \
		else {}
	var formation := str(tactics.get("formation", Formations.DEFAULT_FORMATION))
	var profile := {}
	for raw_key in CustomClubSchema.PERSONALITY_KEYS:
		var key := str(raw_key)
		var fallback: Variant = ManagerData.DEFAULT.get(key, 0.5)
		profile[key] = float(manager.get(key, fallback)) if manager.get(key) != null \
			else float(fallback)
	profile["levers"] = (manager.get("levers", []) as Array).duplicate() \
		if manager.get("levers") is Array else []
	profile["formation"] = formation
	for key in ["mentality", "trait", "press_trigger", "marking"]:
		if manager.has(key):
			profile[key] = str(manager[key])
	if not profile.has("mentality"):
		profile["mentality"] = str(ManagerData.DEFAULT.get("mentality", "balanced"))
	if not profile.has("trait"):
		profile["trait"] = str(ManagerData.DEFAULT.get("trait", ""))
	var style := {
		"possession": float(tactics.get("style_possession", 0.5)),
		"tempo": float(tactics.get("style_tempo", 0.5)),
		"press": float(tactics.get("style_press", 0.5)),
		"line": float(tactics.get("style_line", 0.5)),
		"width": float(tactics.get("style_width", 0.5)),
		"directness": float(tactics.get("style_directness", 0.5)),
		"crossing": float(tactics.get("style_crossing", 0.5)),
		"aggression": float(tactics.get("style_aggression", 0.5)),
	}
	var model := Tactics.from_team({"formation": formation, "style": style}, profile)
	var press_trigger := model.active_press_trigger()
	var marking := model.active_marking()
	var press_value := float(style["press"])
	var press_tier := "standard"
	if press_trigger == "high" or press_value > MatchPressBudget.HIGH_PRESS:
		press_tier = "high"
	elif press_value < MatchPressBudget.LOW_PRESS:
		press_tier = "low"
	var gap := MatchCadence.tactics_gap(profile)
	return {
		"profile": profile,
		"mentality": str(profile.get("mentality", "balanced")),
		"trait": str(profile.get("trait", "")),
		"levers": profile["levers"],
		"cadence_gap_seconds": snappedf(gap, 0.1),
		"cadence_gap_minutes": snappedf(gap / 60.0, 0.1),
		"cadence_rule": {"min_gap_seconds": MatchCadence.MIN_GAP,
			"neutral_patience": MatchCadence.NEUTRAL_PATIENCE, "span": MatchCadence.SPAN},
		"stubbornness_bar": snappedf(LineupPick.stubbornness_bar(profile), 0.01),
		"press_value": press_value,
		"press_tier": press_tier,
		"press_trigger": press_trigger,
		"marking": marking,
		"press_thresholds": {"high": MatchPressBudget.HIGH_PRESS,
			"low": MatchPressBudget.LOW_PRESS,
			"high_press_trigger_floor": Tactics.HIGH_PRESS_FLOOR,
			"tight_mark_floor": Tactics.TIGHT_MARK_FLOOR},
	}
