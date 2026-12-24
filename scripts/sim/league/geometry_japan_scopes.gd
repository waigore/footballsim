class_name GeometryJapanScopes
extends RefCounted


const ID_PLAYOFF := SeasonGeometryConstraints.ID_JAPAN_PLAYOFF
const ID_CUPS := SeasonGeometryConstraints.ID_JAPAN_CUPS
const TOP := "J1L"
const SECOND := "J2L"
const FORMAT := "japan_playoff"
const BRACKET := "japan_bracket"
const LOWER := {"clubs": 20, "matchdays": 38, "promotion_places": 2,
	"promotion_playoff_places": 4, "floor_places": 3, "relegation_places": 0}
const UPPER := {"relegation_places": 3}
const LAW := {"pairs": [[3, 6], [4, 5]], "legs": 1, "host": "higher",
	"level_after_90": "higher", "extra_time": false, "penalties": false}
const EMPEROR := "EMPC"
const LEVAIN := "LEVC"
const BYES := 4
const BYE_SOURCES := ["AFC ENTRANT", "J1 LEAGUE", "J1 1ST", "J1 2ND", "J1 3RD", "J1 4TH"]


static func playoff_breaches(active_leagues: Array) -> Array:
	var found: Array = []
	for cid in active_leagues:
		var rules := LeagueRules.read(str(cid))
		if LeagueRulesStore.shipped(str(cid)) \
				and str(rules.get("playoff_format", "")) == FORMAT:
			found.append_array(law_breaches(str(cid), rules))
	for pair in LeagueTiers.pairs(active_leagues):
		var bottom := str((pair as Array)[1])
		if not LeagueRulesStore.shipped(bottom) \
				or str(LeagueRules.read(bottom).get("playoff_format", "")) != FORMAT:
			continue
		var top := str((pair as Array)[0])
		if int(LeagueRules.read(top).get("relegation_places", 0)) != int(UPPER["relegation_places"]):
			found.append(_breach(ID_PLAYOFF, "%s does not relegate three above the %s play-off"
				% [top, bottom]))
	return found


static func law_breaches(competition_id: String, rules: Dictionary) -> Array:
	var found: Array = []
	for key in LOWER:
		if int(rules.get(str(key), 0)) != int(LOWER[key]):
			found.append(_breach(ID_PLAYOFF, "%s declares %s %d, not %d" % [competition_id,
				str(key), int(rules.get(str(key), 0)), int(LOWER[key])]))
	var law: Variant = rules.get("playoff", {})
	var block: Dictionary = law if law is Dictionary else {}
	for key in LAW:
		if _norm(block.get(str(key))) != _norm(LAW[key]):
			found.append(_breach(ID_PLAYOFF, "%s play-off %s reads %s, not %s" % [competition_id,
				str(key), str(block.get(str(key))), str(LAW[key])]))
	return found


static func bracket_breaches(ctx: Dictionary) -> Array:
	var raw: Variant = ctx.get(BRACKET, {})
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return []
	var bracket: Dictionary = raw
	var rounds: Array = bracket.get("rounds", [])
	if rounds.size() != 2:
		return [_breach(ID_PLAYOFF, "the J2 play-off holds %d rounds" % rounds.size())]
	var semis: Array = (rounds[0] as Dictionary).get("ties", [])
	var finals: Array = (rounds[1] as Dictionary).get("ties", [])
	if semis.size() != 2 or finals.size() != 1:
		return [_breach(ID_PLAYOFF, "the J2 play-off is not two semi-finals and one final")]
	var found: Array = []
	var pairs: Array = LAW["pairs"]
	for i in range(2):
		var tie: Dictionary = semis[i]
		var seeds := [int(tie.get("home_position", 0)), int(tie.get("away_position", 0))]
		if seeds != pairs[i]:
			found.append(_breach(ID_PLAYOFF, "semi-final %d is %s, not %s" % [i + 1,
				str(seeds), str(pairs[i])]))
	for tie in semis + finals:
		found.append_array(tie_breaches(tie))
	var final: Dictionary = finals[0]
	var sides := [str(final.get("home", "")), str(final.get("away", ""))]
	for tie in semis:
		if not sides.has(str((tie as Dictionary).get("winner_club_id", ""))):
			found.append(_breach(ID_PLAYOFF, "a semi-final winner is missing from the final"))
	if str(bracket.get("promoted_club_id", "")) != str(final.get("winner_club_id", "")):
		found.append(_breach(ID_PLAYOFF, "the promoted club did not win the final"))
	return found


static func tie_breaches(tie: Dictionary) -> Array:
	var found: Array = []
	var label := str(tie.get("label", ""))
	var home := str(tie.get("home", ""))
	var winner := str(tie.get("winner_club_id", ""))
	var home_goals := int(tie.get("home_goals", 0))
	var away_goals := int(tie.get("away_goals", 0))
	var legs: Array = tie.get("legs", [])
	if legs.size() != int(LAW["legs"]):
		found.append(_breach(ID_PLAYOFF, "%s is not a single leg" % label))
	if bool(tie.get("extra_time", false)) or int(tie.get("pens_home", -1)) >= 0:
		found.append(_breach(ID_PLAYOFF, "%s went past 90 minutes" % label))
	var host := str((legs[0] as Dictionary).get("home", "")) if not legs.is_empty() else home
	if int(tie.get("home_position", 0)) > int(tie.get("away_position", 0)) or host != home:
		found.append(_breach(ID_PLAYOFF, "%s is hosted by the lower seed" % label))
	var want := home if home_goals >= away_goals else str(tie.get("away", ""))
	if winner != want:
		found.append(_breach(ID_PLAYOFF, "%s sent %s through, not %s" % [label, winner, want]))
	return found


static func cup_breaches() -> Array:
	return emperor_breaches(GeometryCupScopes.cup_rounds(EMPEROR)) \
		+ levain_breaches(GeometryCupScopes.cup_rounds(LEVAIN),
			LeagueCupPools.reading(LeagueSave.current, LEVAIN))


static func emperor_breaches(rounds: Dictionary) -> Array:
	if rounds.is_empty():
		return []
	var found: Array = []
	var clubs := _clubs(rounds)
	var entry := LeagueCupPoolJapan.entry_rounds()
	var league := str(entry.back())
	for key in rounds.keys():
		if not entry.has(str(key)):
			found.append(_breach(ID_CUPS, "the Emperor's Cup pre-seeds %s" % str(key)))
			continue
		for club in rounds[key]:
			var row: Dictionary = clubs.get(str(club), {})
			if bool(row.get("stub", false)):
				continue
			if str(key) != league or not [TOP, SECOND].has(str(row.get("league", ""))):
				found.append(_breach(ID_CUPS, "%s enters the Emperor's Cup %s, not with the J1 "
					% [str(club), str(key)] + "and J2 clubs in %s" % league))
	return found


static func levain_breaches(rounds: Dictionary, sources: Dictionary) -> Array:
	if rounds.is_empty():
		return []
	var found: Array = []
	var clubs := _clubs(rounds)
	var byes: Array = rounds.get("R2", [])
	if byes.size() != BYES:
		found.append(_breach(ID_CUPS, "the Levain Cup seeds %d byes, not four" % byes.size()))
	found.append_array(_league_round(LEVAIN, "R2", byes, clubs, [TOP]))
	for club in byes:
		var row: Variant = sources.get(str(club), {})
		var source := str((row as Dictionary).get("source", "")) if row is Dictionary else ""
		if not sources.is_empty() and not BYE_SOURCES.has(source):
			found.append(_breach(ID_CUPS, "Levain bye %s reads %s, not an AFC entrant or J1 "
				% [str(club), source] + "top four"))
	for club in rounds.get("R1", []):
		var row: Dictionary = clubs.get(str(club), {})
		if not bool(row.get("stub", false)) and not [TOP, SECOND].has(str(row.get("league", ""))):
			found.append(_breach(ID_CUPS, "%s enters the Levain Cup from outside J1 and J2"
				% str(club)))
	return found


static func _league_round(cup: String, round_id: String, members: Array, clubs: Dictionary,
		leagues: Array) -> Array:
	var found: Array = []
	for club in members:
		var row: Dictionary = clubs.get(str(club), {})
		if bool(row.get("stub", false)) or not leagues.has(str(row.get("league", ""))):
			found.append(_breach(ID_CUPS, "%s enters %s %s from outside %s" % [str(club), cup,
				round_id, "/".join(PackedStringArray(leagues))]))
	return found


static func _clubs(rounds: Dictionary) -> Dictionary:
	var ids: Array = []
	for key in rounds:
		ids.append_array(rounds[key])
	var out: Dictionary = {}
	for row in PLDatabase.select_in("SELECT id, stub, competition_id FROM club WHERE", "id", ids):
		out[str(row["id"])] = {"stub": int(row.get("stub", 0)) == 1,
			"league": str(row.get("competition_id", ""))}
	return out


static func _norm(value: Variant) -> Variant:
	if value is Array:
		return (value as Array).map(func(item: Variant) -> Variant: return _norm(item))
	if value is float or value is int:
		return int(value)
	return value


static func _breach(id: String, detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(id, detail)
