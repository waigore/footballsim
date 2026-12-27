class_name MatchBenchRules
extends RefCounted


const DEFAULT := {
	"named": 9,
	"changes": 5,
	"stoppages": 3,
	"et_extra_sub": false,
	"et_extra_opportunity": false,
}


static var pending_conditions: Dictionary = {}


static func for_fixture(competition_id: String, round_id: String, leg: int = 1,
		aggregate_level: bool = true, conditions: Dictionary = {},
		fixture: Dictionary = {}) -> Dictionary:
	var out: Dictionary = DEFAULT.duplicate(true)
	out["competition_id"] = competition_id
	out["stage"] = round_id
	out["bench_blocked"] = _bench_blocked(fixture, competition_id, round_id)
	var matchday_cap := MarketNonEu.matchday_cap(competition_id)
	if matchday_cap >= 0:
		if MarketNonEu.on_pitch(competition_id):
			out["on_pitch_non_eu_cap"] = matchday_cap
			out["on_pitch_non_eu"] = _matchday_non_eu(fixture)
		else:
			out["matchday_non_eu_cap"] = matchday_cap
			out["matchday_non_eu"] = _matchday_non_eu(fixture)
	_turkey_matchday(out, competition_id, fixture)
	_korea_matchday(out, competition_id, fixture)
	_sweden_matchday(out, competition_id, fixture)
	var rules: Dictionary = LeagueCup.rules(competition_id)
	var bench: Variant = rules.get("bench", {})
	if bench is Dictionary:
		_merge(out, bench)
	var round := LeagueCup.round_rule(competition_id, round_id)
	if round.is_empty() and LeagueUefa.is_continental(competition_id):
		round = LeagueUefa.round_rule(competition_id, round_id)
	round = LeagueFinalsRules.rule_for(round, competition_id, round_id)
	var round_bench: Variant = round.get("bench", {})
	if round_bench is Dictionary:
		_merge(out, round_bench)
	var decider := _decider(competition_id, round_id, round, leg, aggregate_level)
	var tie_index := LeagueTieStore.tie_index_of(str(fixture.get("id", "")))
	var neutral_venue := str(fixture.get("venue", ""))
	if neutral_venue == "" and LeagueCup.is_neutral(competition_id, round_id):
		neutral_venue = CupHosting.venue_for(competition_id, round_id, tie_index)
	out["neutral"] = LeagueCup.is_neutral(competition_id, round_id) \
		or str(fixture.get("venue", "")) != ""
	out["venue"] = neutral_venue if neutral_venue != "" \
		else str(round.get("venue", ""))
	out["decider"] = decider
	out["extra_time"] = decider == "extra_time"
	out["stamina"] = SeasonCondition.map_all()
	if conditions.is_empty():
		out["conditions"] = pending_conditions.duplicate(true)
		pending_conditions = {}
	else:
		out["conditions"] = conditions.duplicate(true)
	return out


static func _turkey_matchday(out: Dictionary, competition_id: String,
		fixture: Dictionary) -> void:
	if fixture.is_empty():
		return
	if MarketTurkey.matchday_cap(competition_id) < 0 \
			and competition_id != TurkeyLineupLaw.TURKEY_CUP:
		return
	var caps := {}
	var foreign := {}
	for key in ["home_club_id", "away_club_id"]:
		var club := str(fixture.get(key, ""))
		if club == "" or caps.has(club):
			continue
		if MarketWindows.country_of_club({
				"competition_id": PLRepository.competition_of(club),
				"country": PLRepository.shared().club_country(club),
			}) != MarketTurkey.ASSOCIATION:
			continue
		var cap := TurkeyLineupLaw.cap_for(competition_id, club)
		if cap < 0:
			continue
		caps[club] = cap
		foreign[club] = TurkeyLineupLaw.foreign_ids(club)
	if caps.is_empty():
		return
	out["turkey_matchday_cap"] = caps
	out["turkey_matchday_foreign"] = foreign


static func _korea_matchday(out: Dictionary, competition_id: String,
		fixture: Dictionary) -> void:
	if competition_id != MarketKorea.CUP or fixture.is_empty():
		return
	var caps := {}
	for key in ["home_club_id", "away_club_id"]:
		var club := str(fixture.get(key, ""))
		if club == "" or caps.has(club):
			continue
		var cap := MarketKorea.cup_cap(club)
		if cap >= 0:
			caps[club] = cap
	if caps.is_empty():
		return
	out["matchday_non_eu_caps"] = caps
	out["matchday_non_eu"] = _matchday_non_eu(fixture)


static func _sweden_matchday(out: Dictionary, competition_id: String,
		fixture: Dictionary) -> void:
	if fixture.is_empty():
		return
	var sheets := {}
	for key in ["home_club_id", "away_club_id"]:
		var club := str(fixture.get(key, ""))
		if club == "" or sheets.has(club):
			continue
		if not MarketSweden.applies(competition_id, club):
			continue
		sheets[club] = {
			"non_homegrown": MarketSweden.non_homegrown_ids(club),
			"min_pct": MarketSweden.min_pct(competition_id),
			"cap": MarketSweden.non_homegrown_cap(competition_id),
		}
	if sheets.is_empty():
		return
	out["sweden_matchday"] = sheets


static func _matchday_non_eu(fixture: Dictionary) -> Dictionary:
	var out := {}
	var clubs: Array[String] = []
	var associations := {}
	var query_clubs: Array = []
	for key in ["home_club_id", "away_club_id"]:
		var club := str(fixture.get(key, ""))
		if club == "" or associations.has(club):
			continue
		var association := MarketWindows.country_of_club({
			"competition_id": PLRepository.competition_of(club),
			"country": PLRepository.shared().club_country(club),
		})
		clubs.append(club)
		associations[club] = association
		if association != "":
			query_clubs.append(club)
	var nations_by_club := {}
	if not query_clubs.is_empty():
		var placeholders: Array[String] = []
		for _c in query_clubs:
			placeholders.append("?")
		var sql := "SELECT id, club_id, nationality FROM player WHERE club_id IN (%s);" \
			% ", ".join(PackedStringArray(placeholders))
		for row in PLDatabase.rows(sql, query_clubs):
			var cid := str(row.get("club_id", ""))
			if not nations_by_club.has(cid):
				nations_by_club[cid] = {}
			(nations_by_club[cid] as Dictionary)[str(row["id"])] = str(row.get("nationality", ""))
	for club in clubs:
		var association := str(associations.get(club, ""))
		var ids := {}
		if association != "":
			var nations: Dictionary = nations_by_club.get(club, {})
			var team := TeamData.get_team(club)
			for row in (team.get("starters", []) as Array) + (team.get("bench", []) as Array):
				if row is Dictionary:
					var pid := str((row as Dictionary).get("id", ""))
					if MarketEligibility.is_non_eu(str(nations.get(pid, "")), association, pid):
						ids[pid] = true
		out[club] = ids
	return out


static func _bench_blocked(fixture: Dictionary, competition_id: String,
		round_id: String) -> Dictionary:
	var out := {}
	if fixture.is_empty():
		return out
	for key in ["home_club_id", "away_club_id"]:
		var club := str(fixture.get(key, ""))
		if club == "":
			continue
		var ids := {}
		if SeasonAvailability.enabled():
			for id in SeasonAvailability.unavailable(club, competition_id):
				ids[str(id)] = true
		for id in LineupEligibility.ineligible(club, competition_id, round_id):
			ids[str(id)] = true
		if ids.is_empty():
			continue
		var list: Array = []
		for id in ids:
			list.append(str(id))
		list.sort()
		out[club] = list
	return out


static func _merge(into: Dictionary, from: Dictionary) -> void:
	for key in from.keys():
		into[key] = from[key]


static func _decider(competition_id: String, round_id: String, round: Dictionary,
		leg: int, aggregate_level: bool) -> String:
	if round.is_empty():
		return ""
	if LeagueUefa.is_continental(competition_id) and round_id == LeagueUefa.LEAGUE_STAGE:
		return ""
	if round.has("decider"):
		if not _decides(round, leg) or not aggregate_level:
			return ""
		return str(round.get("decider", ""))
	var cup := LeagueCup.is_cup(competition_id)
	var continental := LeagueUefa.is_continental(competition_id)
	if not cup and not continental:
		return ""
	if not _decides(round, leg):
		return ""
	if not aggregate_level:
		return ""
	return "extra_time" if _plays_extra_time(round, leg) else "pens"


static func _decides(round: Dictionary, leg: int) -> bool:
	var legs := maxi(int(round.get("legs", 1)), 1)
	return int(leg) >= legs


static func _plays_extra_time(round: Dictionary, leg: int) -> bool:
	if round.is_empty():
		return false
	var raw_legs := int(round.get("legs", 1))
	if raw_legs <= 0:
		return false
	if not _decides(round, leg):
		return false
	if round.has("extra_time"):
		return bool(round.get("extra_time"))
	return true
