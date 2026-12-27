extends RefCounted

const U = preload("res://tools/custom_club/util.gd")


static func competition_clubs(competition_id: String) -> int:
	if PLDatabase.get_db() == null:
		return 20
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[competition_id])
	var value := int(row.get("n", 0))
	return value if value > 0 else 20


static func capacity_range() -> Array:
	if PLDatabase.get_db() == null:
		return [CustomClubSchema.MIN_CAPACITY, CustomClubSchema.MAX_CAPACITY]
	var row := PLDatabase.row(
		"SELECT MIN(capacity) AS lo, MAX(capacity) AS hi FROM club WHERE stub = 0;")
	var low: Variant = row.get("lo")
	var high: Variant = row.get("hi")
	if low == null or high == null or int(low) <= 0 or int(high) <= 0:
		return [CustomClubSchema.MIN_CAPACITY, CustomClubSchema.MAX_CAPACITY]
	return [int(low), int(high)]


static func target_for(options: Dictionary) -> Dictionary:
	var cid := U.option(options, "competition", "PL").strip_edges()
	if cid == "":
		cid = "PL"
	if PLDatabase.get_db() == null:
		return {"ok": false, "error": "the shipped seed could not be opened", "code": 1,
			"competition_id": cid, "clubs": 0}
	if PLDatabase.row("SELECT id FROM competition WHERE id = ?;", [cid]).is_empty():
		return {"ok": false, "error": "competition '%s' not found" % cid, "code": 3,
			"competition_id": cid, "clubs": 0}
	var read := U.int_option(options, "clubs", competition_clubs(cid))
	if not bool(read["ok"]):
		return {"ok": false, "error": str(read["error"]), "code": 2, "competition_id": cid,
			"clubs": 0}
	var clubs := int(read["value"])
	if clubs <= 0:
		return {"ok": false, "error": "--clubs must be a positive whole number", "code": 2,
			"competition_id": cid, "clubs": 0}
	return {"ok": true, "error": "", "code": 0, "competition_id": cid, "clubs": clubs}


static func run(options: Dictionary) -> Dictionary:
	var draft := U.draft_arg(options, "preview")
	if not bool(draft["ok"]):
		return draft["outcome"]
	var path := str(draft["path"])
	var loaded := U.load_draft(path)
	if not bool(loaded["ok"]):
		return U.fail("preview", str(loaded["error"]), int(loaded["code"]))
	var club: Dictionary = loaded["club"]
	var target := target_for(options)
	if not bool(target["ok"]):
		return U.fail("preview", str(target["error"]), int(target["code"]))
	var checked := CustomClubSchema.validate(club, str(club.get("id", "")))
	if not bool(checked["ok"]):
		return U.reply("preview", false, {"valid": false, "draft": U.globalize(path)},
			(checked.get("errors", []) as Array).duplicate(), [], 1)
	var fields := compute(club, str(target["competition_id"]), int(target["clubs"]))
	fields["draft"] = U.globalize(path)
	fields["valid"] = true
	return U.reply("preview", true, fields)


static func kits_for(club: Dictionary) -> Dictionary:
	return _colours(club)


static func constraint_ctx(club: Dictionary, competition_id: String, clubs: int,
		result_override: Dictionary = {}) -> Dictionary:
	var result: Dictionary = result_override if not result_override.is_empty() \
		else CustomClubStature.finances(club, competition_id, clubs)
	return {
		"custom_clubs": [{"file": "%s.json" % str(club.get("id", "")), "doc": club}],
		"stature_cases": [{"club": club, "competition_id": competition_id, "clubs": clubs,
			"result": result, "academy": CustomClubStature.academy(club)}],
	}


static func compute(club: Dictionary, competition_id: String, clubs: int) -> Dictionary:
	var span := capacity_range()
	var computed := CustomClubStature.finances(club, competition_id, clubs)
	var envelope := CustomClubStature.envelope(competition_id, clubs, int(span[0]),
		int(span[1]))
	var within := {}
	for raw_key in CustomClubSchema.FINANCE_KEYS:
		var key := str(raw_key)
		var bounds: Array = envelope.get(key, [0, 0])
		var value := int(computed.get(key, 0))
		within[key] = value >= int(bounds[0]) and value <= int(bounds[1])
	var stadium: Dictionary = club.get("stadium", {}) if club.get("stadium") is Dictionary \
		else {}
	var capacity_used := int(stadium.get("capacity", 0)) \
		if CustomClubSchema.whole(stadium.get("capacity")) else 0
	var finances := {
		"computed": computed,
		"envelope": envelope,
		"within_envelope": within,
	}
	var colours := _colours(club)
	var squad := _squad(club, int(computed.get("wage_budget", 0)))
	var academy := _academy(club)
	var manager := _manager(club)
	return {
		"target": {"competition_id": competition_id, "clubs": clubs,
			"capacity_range": span, "capacity_used": capacity_used},
		"finances": finances,
		"colours": colours,
		"squad": squad,
		"academy": academy,
		"manager": manager,
	}


static func _colours(club: Dictionary) -> Dictionary:
	var raw: Dictionary = club.get("colours", {}) if club.get("colours") is Dictionary else {}
	var block: Dictionary = raw.duplicate(true)
	var derived := CustomClubRewrite.colours(block)
	var primary := Color.from_string(str(block.get("primary", "#c8102e")), Color("#c8102e"))
	var shorts := Color.from_string(str(block.get("shorts", "#ffffff")), Color("#ffffff"))
	var home_clash := Kits.clash(primary, shorts)
	var crest: Color = Kits.ink(primary) if home_clash else shorts
	var away: Array = []
	var kits := CustomClubAwayKits.list(block)
	for i in range(kits.size()):
		var kit: Dictionary = kits[i]
		var clash := CustomClubAwayKits.clashes_with_home(block, kit)
		var entry := {
			"index": i,
			"shirt": str(kit.get("shirt", "")),
			"shorts": str(kit.get("shorts", "")),
			"pattern": str(kit.get("pattern", "solid")),
			"clashes_with_home": clash,
			"warning": "",
		}
		if clash:
			entry["warning"] = ("Away %d shirt clashes with your home shirt. Matches wear the "
				+ "first configured away kit that does not clash.") % (i + 1)
		away.append(entry)
	return {
		"derived": derived,
		"crest_second": "#" + crest.to_html(false),
		"home_clash": home_clash,
		"away_kits": away,
	}


static func _squad(club: Dictionary, wage_budget: int) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var tactics: Dictionary = club.get("tactics", {}) if club.get("tactics") is Dictionary \
		else {}
	var formation := str(tactics.get("formation", Formations.DEFAULT_FORMATION))
	var groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	var formation_groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	var bands := {"GROWING": 0, "PEAK": 0, "DECLINING": 0}
	var ages: Array = []
	for raw in players:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var role := str(row.get("role", ""))
		var group := MarketNeeds.group_of(role)
		if groups.has(group):
			groups[group] = int(groups[group]) + 1
		var band := DevelopmentCurve.band(float(int(row.get("age", 0))),
			DevelopmentSeed.mean_peak_age(role))
		if bands.has(band):
			bands[band] = int(bands[band]) + 1
		if CustomClubSchema.whole(row.get("age")):
			ages.append(int(row["age"]))
	if Formations.is_catalogue(formation):
		for job in Formations.jobs(formation):
			var job_group := MarketNeeds.group_of(str(job))
			if formation_groups.has(job_group):
				formation_groups[job_group] = int(formation_groups[job_group]) + 1
	var age_info := {"min": 0, "max": 0, "average": 0.0}
	if not ages.is_empty():
		var low := int(ages[0])
		var high := int(ages[0])
		var total := 0
		for age in ages:
			low = mini(low, int(age))
			high = maxi(high, int(age))
			total += int(age)
		age_info = {"min": low, "max": high,
			"average": snappedf(float(total) / float(ages.size()), 0.1)}
	var allocation := MarketWages.allocate(players, wage_budget)
	var weekly_total := 0
	var weekly_min := 0
	var weekly_max := 0
	var seen := false
	for key in allocation:
		var weekly := int(allocation[key])
		weekly_total += weekly
		if not seen or weekly < weekly_min:
			weekly_min = weekly
		if not seen or weekly > weekly_max:
			weekly_max = weekly
		seen = true
	var by_player: Array = []
	var top_name := ""
	var top_weekly := 0
	for i in range(players.size()):
		if not players[i] is Dictionary:
			continue
		var player: Dictionary = players[i]
		var id := str(player.get("id", ""))
		var weekly := int(allocation.get(id, 0))
		by_player.append({
			"id": id,
			"name": str(player.get("name", "")),
			"role": str(player.get("role", "")),
			"ovr": int(player.get("ovr", 0)) if CustomClubSchema.whole(player.get("ovr")) else 0,
			"weekly": weekly,
		})
		if top_name == "" or weekly > top_weekly:
			top_name = str(player.get("name", ""))
			top_weekly = weekly
	return {
		"count": players.size(),
		"keepers": CustomClubPlayers.keeper_count(club),
		"groups": groups,
		"formation_groups": formation_groups,
		"average_ovr": CustomClubPlayers.average_ovr(club),
		"age": age_info,
		"growth_bands": bands,
		"wages": {
			"budget": wage_budget,
			"weekly_total": weekly_total,
			"weekly_min": weekly_min,
			"weekly_max": weekly_max,
			"top_earner": {"name": top_name, "weekly": top_weekly},
			"by_player": by_player,
		},
	}


static func _academy(club: Dictionary) -> Dictionary:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var grades := CustomClubStature.academy(club)
	var facilities := int(grades.get("facilities", 3))
	var coaching := int(grades.get("coaching", 3))
	var mentoring := int(grades.get("mentoring", 3))
	var club_id := str(club.get("id", ""))
	return {
		"grades": grades,
		"growth_multiplier": DevelopmentCurve.env_up(facilities, coaching),
		"decline_multiplier": DevelopmentCurve.env_down(facilities, coaching),
		"mentor_multiplier": DevelopmentCurve.mentor(mentoring, true),
		"growth_speed": AcademyGradeEffects.growth_speed(grades),
		"decline_after_peak": AcademyGradeEffects.decline_after_peak(grades),
		"new_youth_potential": AcademyGradeEffects.new_youth_potential(grades),
		"mentor_boost": AcademyGradeEffects.mentor_boost(grades),
		"players_with_mentor": AcademyGradeEffects.players_with_mentor(players, true, "",
			club_id),
	}


static func _manager(club: Dictionary) -> Dictionary:
	var tactics: Dictionary = club.get("tactics", {}) if club.get("tactics") is Dictionary \
		else {}
	var manager: Dictionary = club.get("manager", {}) if club.get("manager") is Dictionary \
		else {}
	var cadence := MatchCadence.tactics_gap(manager)
	var bar := LineupPick.stubbornness_bar(manager)
	var press := float(tactics.get("style_press", 0.5))
	var trigger := str(manager.get("press_trigger", "standard"))
	if trigger == "":
		trigger = "standard"
	var tier := "standard"
	if press < MatchPressBudget.LOW_PRESS and trigger != "high":
		tier = "low"
	elif press > MatchPressBudget.HIGH_PRESS or trigger == "high":
		tier = "high"
	var anti := MatchPressBudget.of({"press": press, "press_trigger": trigger},
		MatchPressBudget.DEEP_ZONE, true) == MatchPressBudget.ANTI_SWARM
	return {
		"cadence_seconds": cadence,
		"stubbornness_bar": bar,
		"pressing": {
			"press": press,
			"press_trigger": trigger,
			"tier": tier,
			"anti_swarm_at_deep_zone": anti,
		},
	}
