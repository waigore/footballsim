class_name GeometryKoreaScopes
extends RefCounted


const CTX := "korea_bracket"
const KOREA_CUP := "KORC"
const ENTRY := {"R1": "", "R2": "KL2", "R3": "KL1", "R16": "KL1"}
const LATE_ROUND := "R16"
const LATE_SOURCE := "K LEAGUE 1 TOP 4"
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
		if KoreaPlayoff.format(rules):
			found.append_array(rule_breaches(str(cid), rules,
				LeagueRules.read(KoreaPlayoff.TOP)))
	return found


static func rule_breaches(competition_id: String, rules: Dictionary, above: Dictionary) -> Array:
	var plan: Variant = rules.get("playoff", {})
	var block: Dictionary = plan if plan is Dictionary else {}
	return _differs(competition_id, rules, DIVISION) \
		+ _differs(KoreaPlayoff.TOP, above, ABOVE) \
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


static func pool_breaches(rounds: Dictionary, sources: Dictionary) -> Array:
	if rounds.is_empty():
		return []
	var ids: Array = []
	for key in rounds:
		ids.append_array(rounds[key])
	var league_of := {}
	for row in PLDatabase.select_in("SELECT id, stub, competition_id FROM club WHERE", "id", ids):
		league_of[str(row["id"])] = "" if int(row.get("stub", 0)) == 1 \
			else str(row.get("competition_id", ""))
	var found: Array = []
	for key in rounds:
		if not ENTRY.has(str(key)):
			found.append(_cup("the Korea Cup pre-seeds %s" % str(key)))
			continue
		for club in rounds[key]:
			if str(league_of.get(str(club), "?")) != str(ENTRY[key]):
				found.append(_cup("%s enters the Korea Cup %s from %s" % [str(club), str(key),
					str(league_of.get(str(club), "?"))]))
	var entries := {}
	for key in ["R2", "R3", LATE_ROUND]:
		for club in rounds.get(key, []):
			entries[str(club)] = int(entries.get(str(club), 0)) + 1
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id IN ('KL1', 'KL2') "
			+ "AND stub = 0 ORDER BY id;"):
		if int(entries.get(str(row["id"]), 0)) != 1:
			found.append(_cup("%s enters the Korea Cup %d times" % [str(row["id"]),
				int(entries.get(str(row["id"]), 0))]))
	var late: Array = rounds.get(LATE_ROUND, [])
	if late.size() != 4:
		found.append(_cup("the Korea Cup seeds %d K League 1 clubs late, not four" % late.size()))
	for club in late:
		var row: Variant = sources.get(str(club), {})
		var source := str((row as Dictionary).get("source", "")) if row is Dictionary else ""
		if not sources.is_empty() and source != LATE_SOURCE:
			found.append(_cup("%s enters the round of 16 as %s" % [str(club), source]))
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
