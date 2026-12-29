class_name GeometryKoreaScopes
extends RefCounted


const CTX := "korea_bracket"
const KOREA_CUP := "KORC"
const ENTRY_ROUND := "R32"
const FIELD := 32
const STUB_COUNT := 6
const SOURCES := {"": "STUB SLOT", "KL2": "K LEAGUE 2", "KL1": "K LEAGUE 1"}
const DIVISION := {"clubs": 14, "promotion_places": 1, "promotion_playoff_places": 4,
	"relegation_places": 0}
const ABOVE := {"clubs": 12, "relegation_places": 1, "relegation_playoff_places": 2}
const LADDER_LAW := {"pairs": [[4, 5], [3, "W1"]], "legs": 1, "host": "higher",
	"level_after_90": "higher", "extra_time": false, "penalties": false}
const CROSS_LAW := {"ties": [[11, 2], [10, "LADDER"]], "legs": 2,
	"first_leg_host": "lower_tier", "away_goals": false, "extra_time": true, "penalties": true,
	"foreign_cap": 4}


static func playoff_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for cid in active_leagues:
		var rules := LeagueRules.read(str(cid))
		if LeagueRulesStore.shipped(str(cid)) and KoreaPlayoff.format(rules):
			var top := LeagueTiers.above(str(cid))
			found.append_array(rule_breaches(str(cid), rules, LeagueRules.read(top), top))
	return found


static func rule_breaches(competition_id: String, rules: Dictionary, above: Dictionary,
		top: String = "") -> Array:
	var plan: Variant = rules.get("playoff", {})
	var block: Dictionary = plan if plan is Dictionary else {}
	var upper := top if top != "" else LeagueTiers.above(competition_id)
	return _differs(competition_id, rules, DIVISION) \
		+ _differs(upper, above, ABOVE) \
		+ _differs(competition_id + " ladder", block.get("ladder", {}), LADDER_LAW) \
		+ _differs(competition_id + " cross-tier", block.get("cross_tier", {}), CROSS_LAW)


static func bracket_breaches(ctx: Dictionary) -> Array:
	var raw: Variant = ctx.get(CTX, {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return []
	var bracket: Dictionary = raw
	var rounds: Array = bracket.get("rounds", [])
	var sizes := rounds.map(func(item: Dictionary) -> int:
		return (item.get("ties", []) as Array).size())
	if sizes != [2, 2]:
		return [_playoff("the K League play-off holds ties %s, not two and two" % str(sizes))]
	var ladder: Array = (rounds[0] as Dictionary)["ties"]
	var cross: Array = (rounds[1] as Dictionary)["ties"]
	var found: Array = []
	var climber := str((ladder[1] as Dictionary).get("winner_club_id", ""))
	found.append_array(_seeded(ladder[0], 4, 5, ""))
	found.append_array(_seeded(ladder[1], 3, -1,
		str((ladder[0] as Dictionary).get("winner_club_id", ""))))
	found.append_array(_seeded(cross[0], 11, 2, ""))
	found.append_array(_seeded(cross[1], 10, -1, climber))
	for tie in ladder:
		found.append_array(single_leg_faults(tie))
	var promoted: Array = []
	var relegated: Array = []
	for tie in cross:
		found.append_array(two_leg_faults(tie))
		if str(tie["winner_club_id"]) != str(tie["home"]):
			promoted.append(str(tie["winner_club_id"]))
			relegated.append(str(tie["home"]))
	if promoted != bracket.get("promoted_club_ids", []) \
			or relegated != bracket.get("relegated_club_ids", []):
		found.append(_playoff("the bracket moves %s up and %s down, the ties say %s and %s"
			% [str(bracket.get("promoted_club_ids", [])),
				str(bracket.get("relegated_club_ids", [])), str(promoted), str(relegated)]))
	return found


static func single_leg_faults(tie: Dictionary) -> Array:
	var label := str(tie.get("label", ""))
	var legs: Array = tie.get("legs", [])
	var found: Array = []
	if legs.size() != 1 or str((legs[0] as Dictionary).get("home", "")) != str(tie["home"]):
		found.append(_playoff("%s is not one leg at the higher seed" % label))
	if bool(tie.get("extra_time", false)) or int(tie.get("pens_home", -1)) >= 0:
		found.append(_playoff("%s went past 90 minutes" % label))
	var ahead := str(tie["home"]) if int(tie["home_goals"]) >= int(tie["away_goals"]) \
		else str(tie["away"])
	if str(tie.get("winner_club_id", "")) != ahead:
		found.append(_playoff("%s sent %s through, not %s" % [label,
			str(tie.get("winner_club_id", "")), ahead]))
	return found


static func two_leg_faults(tie: Dictionary) -> Array:
	var label := str(tie.get("label", ""))
	var top := str(tie["home"])
	var legs: Array = tie.get("legs", [])
	if legs.size() != 2:
		return [_playoff("%s is not two legs" % label)]
	var found: Array = []
	if str((legs[0] as Dictionary)["home"]) == top or str((legs[1] as Dictionary)["home"]) != top:
		found.append(_playoff("%s does not open at the K League 2 club" % label))
	var tally := Vector2i.ZERO
	for raw in legs:
		var leg: Dictionary = raw
		var at_top := str(leg["home"]) == top
		tally += Vector2i(int(leg["home_goals"]), int(leg["away_goals"])) if at_top \
			else Vector2i(int(leg["away_goals"]), int(leg["home_goals"]))
	if tally != Vector2i(int(tie["home_goals"]), int(tie["away_goals"])):
		found.append(_playoff("%s reads %s on aggregate, the legs say %s" % [label,
			str(Vector2i(int(tie["home_goals"]), int(tie["away_goals"]))), str(tally)]))
	var shootout := Vector2i(int(tie.get("pens_home", -1)), int(tie.get("pens_away", -1)))
	var through := top if tally.x > tally.y else str(tie["away"])
	if tally.x == tally.y:
		through = "" if shootout.x < 0 else (top if shootout.x > shootout.y else str(tie["away"]))
	if str(tie.get("winner_club_id", "")) != through:
		found.append(_playoff("%s sent %s through, aggregate and penalties say %s" % [label,
			str(tie.get("winner_club_id", "")), through]))
	return found


static func cup_breaches() -> Array:
	return pool_breaches(GeometryCupScopes.cup_rounds(KOREA_CUP),
		LeagueCupPools.reading(LeagueSave.current, KOREA_CUP))


static func split_breaches() -> Array:
	return GeometrySplitBandScopes.two_band_breaches({"cid": "KL1",
		"after": TwoBandSplit.AFTER, "pre": TwoBandSplit.PRE, "band": TwoBandSplit.HALF,
		"rounds": TwoBandSplit.HALF - 1, "legs": 1, "name": "K League 1",
		"labels": ["Final A", "Final B"], "lock": TwoBandSplit.locked})


static func pool_breaches(rounds: Dictionary, sources: Dictionary) -> Array:
	if rounds.is_empty():
		return []
	var field: Array = rounds.get(ENTRY_ROUND, [])
	var info := {}
	for row in PLDatabase.select_in("SELECT id, stub, competition_id FROM club WHERE", "id",
			field):
		info[str(row["id"])] = row
	var found: Array = []
	for key in rounds:
		if str(key) != ENTRY_ROUND:
			found.append(_cup("the Korea Cup pre-seeds %s" % str(key)))
	if field.size() != FIELD:
		found.append(_cup("the Korea Cup seeds %d clubs, not %d" % [field.size(), FIELD]))
	var entries := {}
	var stubs := 0
	for club in field:
		var key := str(club)
		entries[key] = int(entries.get(key, 0)) + 1
		if int(entries[key]) > 1:
			found.append(_cup("%s enters the Korea Cup twice" % key))
			continue
		var row: Variant = info.get(key, {})
		if not (row is Dictionary) or (row as Dictionary).is_empty():
			found.append(_cup("%s enters the Korea Cup but is not a club" % key))
			continue
		var competition_id := str((row as Dictionary).get("competition_id", ""))
		var league := ""
		if int((row as Dictionary).get("stub", 0)) == 1:
			stubs += 1
			if competition_id != KOREA_CUP:
				found.append(_cup("%s is not a Korea Cup stub" % key))
		else:
			league = competition_id
			if league != "KL1" and league != "KL2":
				found.append(_cup("%s enters the Korea Cup from %s" % [key, league]))
		if not sources.is_empty():
			var source_row: Variant = sources.get(key, {})
			var source := str((source_row as Dictionary).get("source", "")) \
				if source_row is Dictionary else ""
			if source != str(SOURCES.get(league, "")):
				found.append(_cup("%s enters the Korea Cup as %s" % [key, source]))
	if stubs != STUB_COUNT:
		found.append(_cup("the Korea Cup seeds %d stubs, not %d" % [stubs, STUB_COUNT]))
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id IN ('KL1', 'KL2') "
			+ "AND stub = 0 ORDER BY id;"):
		if int(entries.get(str(row["id"]), 0)) != 1:
			found.append(_cup("%s enters the Korea Cup %d times" % [str(row["id"]),
				int(entries.get(str(row["id"]), 0))]))
	return found


static func _seeded(tie: Dictionary, high: int, low: int, low_club: String) -> Array:
	var label := str(tie.get("label", ""))
	if int(tie.get("home_position", 0)) != high:
		return [_playoff("%s seats place %d on top, not %d" % [label,
			int(tie.get("home_position", 0)), high])]
	if low > 0 and int(tie.get("away_position", 0)) != low:
		return [_playoff("%s draws place %d, not %d" % [label,
			int(tie.get("away_position", 0)), low])]
	if low_club != "" and str(tie.get("away", "")) != low_club:
		return [_playoff("%s draws %s, not the winner %s" % [label, str(tie.get("away", "")),
			low_club])]
	return []


static func _differs(where: String, raw: Variant, law: Dictionary) -> Array:
	var block: Dictionary = raw if raw is Dictionary else {}
	var found: Array = []
	for key in law:
		if JSON.stringify(_whole(block.get(key))) != JSON.stringify(law[key]):
			found.append(_playoff("%s reads %s %s, the K League law says %s" % [where, str(key),
				str(block.get(key)), str(law[key])]))
	return found


static func _whole(value: Variant) -> Variant:
	if value is float:
		return int(value)
	if value is Array:
		return (value as Array).map(func(item: Variant) -> Variant: return _whole(item))
	return value


static func _playoff(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_KOREA_PLAYOFF, detail)


static func _cup(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_KOREA_CUP, detail)
