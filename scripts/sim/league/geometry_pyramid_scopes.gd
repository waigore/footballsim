class_name GeometryPyramidScopes
extends RefCounted


static func balance_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for pair in LeagueTiers.pairs(active_leagues):
		var top := str((pair as Array)[0])
		var bottom := str((pair as Array)[1])
		if is_spain_pair(top, bottom) or is_italy_pair(top, bottom):
			continue
		var lower := LeagueRules.read(bottom)
		var top_rules := LeagueRules.read(top)
		var down := int(top_rules.get("relegation_places", 0)) \
			* maxi(int(top_rules.get("groups", 1)), 1)
		if str(lower.get("playoff_format", "")) == "":
			var up_direct := int(lower.get("promotion_places", 0)) \
				* maxi(int(lower.get("groups", 1)), 1)
			if (up_direct > 0 or down > 0) and up_direct != down:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_BALANCE,
					"%s promotes %d but %s relegates %d" % [bottom, up_direct, top, down]))
			continue
		if DutchNacompetitie.format(lower) or FrenchLigue2Ladder.format(lower) \
				or PortugalPlayoff.format(lower) or BelgiumPlayoff.format(lower) \
				or LeagueLadderPlayoff.format(lower) or CzechBarrage.format(lower) \
				or KoreaPlayoff.format(lower) or ScottishLowerPlayoff.format(lower) \
				or SwissBarrage.format(lower):
			found.append_array(conditional_balance(top, bottom, lower, down))
			continue
		var up := (int(lower.get("promotion_places", 0)) + 1) \
			* maxi(int(lower.get("groups", 1)), 1)
		if up != down:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_BALANCE,
				"%s promotes %d but %s relegates %d" % [bottom, up, top, down]))
	found.append_array(period_breaches(active_leagues))
	found.append_array(spain_breaches(active_leagues))
	found.append_array(italy_breaches(active_leagues))
	found.append_array(filial_breaches(active_leagues))
	found.append_array(ladder_breaches(active_leagues))
	found.append_array(closed_breaches(active_leagues))
	return found


const CLOSED_ZERO := ["promotion_places", "promotion_playoff_places", "relegation_places",
	"relegation_playoff_places", "playout_places", "floor_places"]
const CLOSED_ROUNDS := [["FINALS_EF", 1, [[3, 6], [4, 5]]], ["FINALS_SF", 2, []],
	["FINALS_GF", 1, []]]


static func closed_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for cid in active_leagues:
		found.append_array(closed_rule_breaches(str(cid), LeagueRules.read(str(cid))))
	for pair in LeagueTiers.pairs(active_leagues):
		for cid in pair:
			if bool(LeagueRules.read(str(cid)).get("closed", false)):
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CLOSED,
					"closed league %s joins a promotion pair" % str(cid)))
	return found


static func closed_rule_breaches(cid: String, rules: Dictionary) -> Array:
	var found: Array = []
	if not bool(rules.get("closed", false)):
		return found
	for key in CLOSED_ZERO:
		if int(rules.get(str(key), 0)) != 0:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CLOSED,
				"closed league %s declares %s" % [cid, str(key)]))
	if LeagueTiers.chain(LeagueTiers.country_of(cid)).size() != 1:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CLOSED,
			"closed league %s shares its country chain" % cid))
	if not _finals_shape(rules.get("finals", {})):
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_CLOSED,
			"%s is not the six-club single-leg, two-leg, single-leg finals" % cid))
	return found


static func _finals_shape(finals: Variant) -> bool:
	if not (finals is Dictionary) or int((finals as Dictionary).get("qualifiers", 0)) != 6:
		return false
	var rounds: Variant = (finals as Dictionary).get("rounds", [])
	if not (rounds is Array) or (rounds as Array).size() != CLOSED_ROUNDS.size():
		return false
	for i in CLOSED_ROUNDS.size():
		var want: Array = CLOSED_ROUNDS[i]
		var have: Dictionary = (rounds as Array)[i] if (rounds as Array)[i] is Dictionary else {}
		if str(have.get("stage", "")) != str(want[0]) or int(have.get("legs", 0)) != int(want[1]):
			return false
		if not (want[2] as Array).is_empty() and not _same_pairs(have.get("pairs", []), want[2]):
			return false
	return true


static func _same_pairs(have: Variant, want: Array) -> bool:
	if not (have is Array) or (have as Array).size() != want.size():
		return false
	for i in want.size():
		var cell: Variant = (have as Array)[i]
		if not (cell is Array) or (cell as Array).size() != 2:
			return false
		if int((cell as Array)[0]) != int(want[i][0]) or int((cell as Array)[1]) != int(want[i][1]):
			return false
	return true


const LADDERS := {
	"turkey_playoff": {"id": "C-GEOM-13",
		"lower": {"clubs": 20, "matchdays": 38, "promotion_places": 2,
			"promotion_playoff_places": 5, "floor_places": 4, "relegation_places": 0},
		"upper": {},
		"text": "%s is not the 20-club two-plus-five ladder with a four-place floor"},
	"norway_step_ladder": {"id": "C-GEOM-14",
		"lower": {"clubs": 16, "matchdays": 30, "promotion_places": 2,
			"promotion_playoff_places": 4, "floor_places": 2, "relegation_places": 0},
		"upper": {"relegation_places": 2, "relegation_playoff_places": 1},
		"text": "%s is not the 16-club two-plus-four step ladder under a two-plus-one drop"},
	"poland_pl1": {"id": "C-GEOM-15",
		"lower": {"clubs": 18, "matchdays": 34, "promotion_places": 2,
			"promotion_playoff_places": 4, "floor_places": 3, "relegation_places": 0},
		"upper": {"relegation_places": 3},
		"text": "%s is not the 18-club two-plus-four single-leg play-off under a three-club drop"},
	"scottish_lower_playoff": {"id": "C-GEOM-30",
		"lower": {"clubs": 10, "matchdays": 36, "promotion_places": 1,
			"promotion_playoff_places": 3},
		"upper": {"relegation_places": 1, "relegation_playoff_places": 1},
		"text": "%s is not the 10-club lower play-off tier under a one-plus-one drop"},
}


static func ladder_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for pair in LeagueTiers.pairs(active_leagues):
		var bottom := str((pair as Array)[1])
		if not LeagueRulesStore.shipped(bottom):
			continue
		var lower := LeagueRules.read(bottom)
		var spec: Dictionary = LADDERS.get(str(lower.get("playoff_format", "")), {})
		if spec.is_empty():
			continue
		var upper := LeagueRules.read(str((pair as Array)[0]))
		if not _declares(lower, spec["lower"]) or not _declares(upper, spec["upper"]):
			found.append(SeasonGeometryConstraints.breach(str(spec["id"]),
				str(spec["text"]) % bottom))
	return found


static func _declares(rules: Dictionary, want: Dictionary) -> bool:
	for key in want.keys():
		if int(rules.get(str(key), 0)) != int(want[key]):
			return false
	return true


static func is_spain_pair(top: String, bottom: String) -> bool:
	return (top == "LL2" and bottom == "LL3") or (top == "LL3" and bottom == "LL4")


static func spain_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for pair in [["LL2", "LL3"], ["LL3", "LL4"]]:
		var top := str(pair[0])
		var bottom := str(pair[1])
		if not active_leagues.has(top) or not active_leagues.has(bottom):
			continue
		var top_rules := LeagueRules.read(top)
		var down := int(top_rules.get("relegation_places", 0)) \
			* maxi(int(top_rules.get("groups", 1)), 1)
		var lower := LeagueRules.read(bottom)
		var up := (int(lower.get("promotion_places", 0)) + 1) \
			* maxi(int(lower.get("groups", 1)), 1)
		if str(lower.get("playoff_format", "")) in [
				LeagueSpainLadder.PRIMERA, LeagueSpainLadder.SEGUNDA]:
			if up != down:
				found.append(SeasonGeometryConstraints.breach(
					SeasonGeometryConstraints.ID_SPAIN,
					"%s promotes %d but %s relegates %d" % [bottom, up, top, down]))
	return found


static func is_italy_pair(top: String, bottom: String) -> bool:
	return (top == "SA" and bottom == "SB") or (top == "SB" and bottom == "SC3") \
		or (top == "SC3" and bottom == "SD")


static func italy_breaches(active_leagues: Array) -> Array:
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


static func filial_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT id, competition_id, reserve_of FROM club WHERE reserve_of <> '' AND stub = 0;", []):
		var filial := str(row["id"])
		var tier := str(row["competition_id"])
		if not active_leagues.has(tier):
			continue
		var senior_id := str(row["reserve_of"])
		if LeagueTiers.country_of(tier) == "Italy" and tier == "SA":
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_FILIAL,
				"%s is an Italian reserve side in Serie A" % filial))
			continue
		var senior_tier := PLRepository.competition_of(senior_id)
		if senior_tier == "":
			continue
		if senior_tier == tier:
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_FILIAL,
				"%s shares %s with its senior %s" % [filial, tier, senior_id]))
			continue
		var filial_rank := LeagueTiers.tier_of(tier)
		var senior_rank := LeagueTiers.tier_of(senior_tier)
		if filial_rank >= 0 and senior_rank >= 0 and filial_rank <= senior_rank:
			found.append(SeasonGeometryConstraints.breach(
				SeasonGeometryConstraints.ID_FILIAL,
				"%s sits at or above its senior %s (%s vs %s)"
				% [filial, senior_id, tier, senior_tier]))
	return found


static func conditional_balance(top: String, bottom: String, lower: Dictionary,
		down: int) -> Array:
	var found: Array = []
	var barrages: int = 1
	if CzechBarrage.format(lower):
		barrages = int(lower.get("promotion_playoff_places", 0))
	elif KoreaPlayoff.format(lower):
		barrages = KoreaPlayoff.crossings(lower)
	var up: int = int(lower.get("promotion_places", 0)) + barrages
	var down_total := down + int(LeagueRules.read(top).get("relegation_playoff_places", 0))
	if up != down_total:
		found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_BALANCE,
			"%s promotes %d but %s drops %d (direct plus the play-off)"
			% [bottom, up, top, down_total]))
	return found


static func period_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for cid in active_leagues:
		var rules := LeagueRules.read(str(cid))
		if str(rules.get("period_rounds", "")) == "":
			continue
		var spans := DutchPeriods.breaks(str(cid))
		if spans.is_empty():
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_PERIODS,
				"%s declares period_rounds but reads none" % str(cid)))
			continue
		var clubs := DutchEurope.seven_club_entrants(
			str(cid), int(rules.get("promotion_places", 0)))
		var unique := {}
		var final_rows := _final_table(str(cid))
		var held := 0
		for club in clubs:
			if unique.has(club):
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_PERIODS,
					"%s entered the period pool twice" % club))
			if _is_filial(club):
				found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_PERIODS,
					"%s is a Jong side with a period place" % club))
			unique[club] = true
			held += 1
		var want := spans.size() + 2
		if held != want:
			found.append(SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_PERIODS,
				"%s holds %d period entrants, the four periods plus two by place say %d"
				% [str(cid), held, want]))
	return found


static func _final_table(competition_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT t.club_id AS club_id FROM league_table t JOIN club c ON c.id = t.club_id "
		+ "WHERE t.competition_id = ? ORDER BY t.points DESC, (t.gf - t.ga) DESC, "
		+ "t.gf DESC, c.name ASC;", [competition_id])


static func _is_filial(club_id: String) -> bool:
	return ReserveBTeams.is_filial(club_id)
