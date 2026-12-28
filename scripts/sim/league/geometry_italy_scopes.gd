class_name GeometryItalyScopes
extends RefCounted


static func is_pair(top: String, bottom: String) -> bool:
	return (top == "SA" and bottom == "SB") or (top == "SB" and bottom == "SC3") \
		or (top == "SC3" and bottom == "SD")


static func pyramid_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	if not active_leagues.has("SA"):
		return found
	var sa := LeagueRules.read("SA")
	if int(sa.get("clubs", 0)) != 20:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ITALY,
			"Serie A declares %d clubs, not 20" % int(sa.get("clubs", 0))))
	var comps := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		comps[str(row["id"])] = str(row["competition_id"])
	var sb := LeagueRules.read("SB")
	if active_leagues.has("SB"):
		if int(sb.get("clubs", 0)) != 20:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ITALY,
				"Serie B declares %d clubs, not 20" % int(sb.get("clubs", 0))))
		var down := int(sa.get("relegation_places", 0))
		var up := int(sb.get("promotion_places", 0)) + 1
		if down != up:
			_italy_balance(found,
				"Serie B promotes %d plus the play-off but Serie A relegates %d"
				% [int(sb.get("promotion_places", 0)), down])
	if active_leagues.has("SC3"):
		var sc3 := LeagueRules.read("SC3")
		if int(sc3.get("clubs", 0)) != 20 or int(sc3.get("groups", 0)) != 3 \
				or int(sc3.get("matchdays", 0)) != 38:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ITALY,
				"Serie C is not 3 groups of 20 over 38 matchdays"))
		if active_leagues.has("SB"):
			var sb_down: int = int(sb.get("relegation_places", 0)) \
				+ (1 if int(sb.get("playout_places", 0)) > 0 else 0)
			var sc3_up: int = int(sc3.get("groups", 0)) \
				* int(sc3.get("promotion_places", 0)) \
				+ (1 if str(sc3.get("playoff_format", "")) == LeagueItalyLadder.FORMAT else 0)
			if sb_down != sc3_up:
				_italy_balance(found,
					"Serie C promotes %d but Serie B relegates %d" % [sc3_up, sb_down])
		found.append_array(_italy_groups("SC3", sc3, comps))
	if active_leagues.has("SD"):
		var sd := LeagueRules.read("SD")
		if int(sd.get("clubs", 0)) != 18 or int(sd.get("groups", 0)) != 9 \
				or int(sd.get("matchdays", 0)) != 34:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ITALY,
				"Serie D is not 9 groups of 18 over 34 matchdays"))
		if int(sd.get("relegation_places", 0)) != 0 or int(sd.get("floor_places", 0)) != 2:
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_DEEPEST,
				"Serie D is not the closed floor of two"))
		if active_leagues.has("SC3"):
			var sc3b := LeagueRules.read("SC3")
			var sc3_down := int(sc3b.get("groups", 0)) \
				* (int(sc3b.get("relegation_places", 0)) \
					+ int(sc3b.get("playout_places", 0)) / 2)
			var sd_up := int(sd.get("groups", 0)) * int(sd.get("promotion_places", 0))
			if sc3_down != sd_up:
				_italy_balance(found,
					"Serie D promotes %d but Serie C relegates %d" % [sd_up, sc3_down])
		found.append_array(_italy_groups("SD", sd, comps))
	return found


static func _italy_balance(found: Array, detail: String) -> void:
	found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_BALANCE, detail))
	found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ITALY, detail))


static func _italy_groups(competition_id: String, rules: Dictionary,
		comps: Dictionary) -> Array:
	var found: Array = []
	var want_groups := int(rules.get("groups", 1))
	var per := int(rules.get("clubs", 0))
	var groups := LeagueGroups.groups_of(competition_id)
	if groups.size() != want_groups:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ITALY,
			"%s holds %d groups, not %d" % [competition_id, groups.size(), want_groups]))
	var seen := {}
	for group in groups:
		var members := LeagueGroups.members(competition_id, str(group))
		if members.size() != per:
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_ITALY,
				"%s group %s holds %d clubs, not %d" % [competition_id, str(group),
					members.size(), per]))
		for club in members:
			var key := str(club)
			if seen.has(key):
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_ITALY,
					"%s sits in two %s groups" % [key, competition_id]))
			seen[key] = true
			if str(comps.get(key, "")) != competition_id:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_ITALY,
					"%s sits in %s group %s but plays in %s" % [key, competition_id,
						str(group), str(comps.get(key, ""))]))
	var active := 0
	for value in comps.values():
		if str(value) == competition_id:
			active += 1
	if active != seen.size() or active != want_groups * per:
		found.append(SeasonGeometryConstraints.breach(
			SeasonGeometryConstraints.ID_ITALY,
			"%s holds %d active clubs over %d group seats" % [competition_id, active,
				want_groups * per]))
	return found


static func cup_breaches() -> Array:
	var found: Array = []
	var rounds := GeometryCupScopes.cup_rounds("CI")
	if rounds.is_empty():
		return found
	var preliminary: Array = rounds.get("PR", [])
	if preliminary.size() != 8:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"the Coppa Italia preliminary round holds %d entrants, not 8"
			% preliminary.size()))
	var sb := 0
	var sc3 := 0
	var info := {}
	for row in PLDatabase.select_in(
			"SELECT id, competition_id, reserve_of FROM club WHERE", "id", preliminary):
		info[str(row["id"])] = row
	for raw in preliminary:
		var club := str(raw)
		var row: Dictionary = info.get(club, {})
		if str(row.get("reserve_of", "")) != "":
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
				"reserve side %s enters the Coppa Italia preliminary round" % club))
		var cid := str(row.get("competition_id", ""))
		if cid == "SB":
			sb += 1
		elif cid == "SC3":
			sc3 += 1
		else:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
				"Coppa Italia preliminary entrant %s is not Serie B or Serie C" % club))
	if sb != 4 or sc3 != 4:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"the Coppa Italia preliminary round is not four Serie B plus four Serie C clubs"))
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'CI' AND stub = 1;"):
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"Coppa Italia stub %s remains" % str(row["id"])))
	var total := 0
	for role in rounds.keys():
		total += (rounds[role] as Array).size()
	if total != 44:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CUP,
			"the Coppa Italia holds %d entrants, not 44" % total))
	return found
