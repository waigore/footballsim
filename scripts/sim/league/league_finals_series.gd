class_name LeagueFinalsSeries
extends RefCounted


const HONOURS_KEY := "finals_honours"
const MATCHDAY_BASE := 900
const BONUS_TAG := "champions"


static func maybe_apply(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	var installed := false
	for cid in season.save.actives:
		installed = maybe_install(season, str(cid)) or installed
	return installed


static func maybe_install(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if not LeagueFinalsRules.has_finals(competition_id):
		return false
	if not season.save.actives.has(competition_id):
		return false
	var rounds := LeagueFinalsRules.rounds(competition_id)
	var first := str((rounds[0] as Dictionary).get("stage", ""))
	if LeagueCup.has_round(competition_id, first) or not regular_done(competition_id):
		return false
	return install(season, competition_id, 0)


static func regular_done(competition_id: String) -> bool:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n, SUM(CASE WHEN status = 'played' THEN 0 ELSE 1 END) AS open "
		+ "FROM league_fixture WHERE competition_id = ? AND stage = '';", [competition_id])
	return int(row.get("n", 0)) > 0 and int(row.get("open", 0)) == 0


static func install(season: LeagueSeason, competition_id: String, index: int) -> bool:
	var rounds := LeagueFinalsRules.rounds(competition_id)
	if index < 0 or index >= rounds.size():
		return false
	var round: Dictionary = rounds[index]
	var stage := str(round.get("stage", ""))
	var table: Array = season.record.standings.table(competition_id)
	var places := {}
	for row in table:
		places[str((row as Dictionary)["club_id"])] = int((row as Dictionary)["position"])
	var legs := int(round.get("legs", 1))
	var pairs: Array = []
	for raw in round.get("pairs", []):
		var sides := [_side(competition_id, table, (raw as Array)[0], places),
			_side(competition_id, table, (raw as Array)[1], places)]
		if str(sides[0]) == "" or str(sides[1]) == "":
			return false
		sides.sort_custom(func(a: String, b: String) -> bool:
			return int(places.get(a, 99)) < int(places.get(b, 99)))
		pairs.append({"home": sides[1] if legs > 1 else sides[0],
			"away": sides[0] if legs > 1 else sides[1]})
	var dates := _dates(season, competition_id, round.get("dates", []) as Array)
	LeagueTieStore.install_round(competition_id, stage, MATCHDAY_BASE + index, pairs,
		{"legs": legs, "date": dates[0], "second_leg": dates[1]}, "finals",
		season_index(season, competition_id))
	return true


static func _side(competition_id: String, table: Array, token: Variant,
		places: Dictionary) -> String:
	if token is int or token is float:
		var at := int(token) - 1
		return str((table[at] as Dictionary)["club_id"]) if at >= 0 and at < table.size() \
			else ""
	var parts := str(token).split("_")
	var winners := LeagueTieStore.winners(competition_id,
		LeagueFinalsRules.PREFIX + parts[0])
	if winners.is_empty():
		return ""
	if parts[1] == "LOW" or parts[1] == "HIGH":
		winners.sort_custom(func(a: String, b: String) -> bool:
			return int(places.get(a, 99)) < int(places.get(b, 99)))
		return str(winners[winners.size() - 1] if parts[1] == "LOW" else winners[0])
	var at := int(parts[1]) - 1
	return str(winners[at]) if at >= 0 and at < winners.size() else ""


static func _dates(season: LeagueSeason, competition_id: String, raw: Array) -> Array:
	var shift := int(str(season.save.rules_for(competition_id).get("season_end", "0")).left(4)) \
		- int(str(LeagueRulesTemplates.template(competition_id).get("season_end", "0")).left(4))
	var floor := FixtureCalendar.add_days(str(season.save.current_date()), 3)
	var first := FixtureCalendar.add_years(str(raw[0]), shift) if raw.size() > 0 else floor
	first = first if first >= floor else floor
	if raw.size() < 2:
		return [first, ""]
	var second := FixtureCalendar.add_years(str(raw[1]), shift)
	var gap := FixtureCalendar.add_days(first, 4)
	return [first, second if second >= gap else gap]


static func after_played(season: LeagueSeason, fixture: Dictionary) -> void:
	if not LeagueFinalsRules.is_fixture(fixture):
		return
	var competition_id := str(fixture.get("competition_id", ""))
	var stage := str(fixture.get("stage", ""))
	if not LeagueCup.round_complete(competition_id, stage):
		return
	var next := LeagueFinalsRules.next_stage(competition_id, stage)
	if next == "":
		crown(season, competition_id, stage)
		return
	if LeagueCup.has_round(competition_id, next):
		return
	var rounds := LeagueFinalsRules.rounds(competition_id)
	for i in range(rounds.size()):
		if str((rounds[i] as Dictionary).get("stage", "")) == next:
			install(season, competition_id, i)
			return


static func crown(season: LeagueSeason, competition_id: String, stage: String) -> void:
	var champions := LeagueTieStore.winner_of(competition_id, stage)
	var table: Array = season.record.standings.table(competition_id)
	if champions == "" or table.is_empty():
		return
	var index := season_index(season, competition_id)
	var record := {"season_index": index, "competition_id": competition_id,
		"premiers": str((table[0] as Dictionary)["club_id"]), "champions": champions,
		"runner_up": LeagueTieStore.runner_up_of(competition_id, stage)}
	var all := _stored(season.save)
	all["%d|%s" % [index, competition_id]] = record
	season.save.put_meta(HONOURS_KEY, JSON.stringify(all))
	var share := float(LeagueFinalsRules.config(competition_id).get("champions_bonus_share", 0.0))
	var prize := MarketPrize.rules()
	var pool := float((prize.get("pool", {}) as Dictionary).get(competition_id,
		prize.get("default_pool", 0)))
	MarketPrize.pay(champions, str(season.save.current_date()), int(round(pool * share)),
		MarketPrize.tag(competition_id, BONUS_TAG), MarketPrize.season_index(competition_id))


static func honours(save: LeagueSave, competition_id: String) -> Array:
	var out: Array = []
	if save == null:
		return out
	for value in _stored(save).values():
		if str((value as Dictionary).get("competition_id", "")) == competition_id:
			out.append(value)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["season_index"]) < int(b["season_index"]))
	return out


static func decorate(season: LeagueSeason, competition_id: String, section: Dictionary) -> void:
	if not LeagueFinalsRules.has_finals(competition_id):
		return
	section["premiers"] = section.get("champion", {})
	section["finals"] = bracket(competition_id)
	var index := season_index(season, competition_id)
	for value in honours(season.save, competition_id):
		if int((value as Dictionary)["season_index"]) == index:
			var club := str((value as Dictionary)["champions"])
			section["champions"] = {"club_id": club, "club": LeagueTie.club_name(club)}
			var second := str((value as Dictionary).get("runner_up", ""))
			section["finalist"] = {"club_id": second, "club": LeagueTie.club_name(second)}


static func bracket(competition_id: String) -> Array:
	var by_round := {}
	for tie in PLDatabase.rows("SELECT * FROM cup_tie WHERE competition_id = ? "
			+ "AND round_id LIKE 'FINALS_%' ORDER BY round_id, tie_index;", [competition_id]):
		var key := str(tie["round_id"])
		if not by_round.has(key):
			by_round[key] = []
		(by_round[key] as Array).append({
			"home": str(tie["home_club_id"]), "away": str(tie["away_club_id"]),
			"home_name": LeagueTie.club_name(str(tie["home_club_id"])),
			"away_name": LeagueTie.club_name(str(tie["away_club_id"])),
			"home_goals": int(tie["home_goals"]), "away_goals": int(tie["away_goals"]),
			"winner": str(tie["winner_club_id"]), "pens_home": int(tie["pens_home"]),
			"pens_away": int(tie["pens_away"]), "extra_time": int(tie["extra_time"]) == 1,
			"played": str(tie["winner_club_id"]) != ""})
	var out: Array = []
	for raw in LeagueFinalsRules.rounds(competition_id):
		var stage := str((raw as Dictionary).get("stage", ""))
		out.append({"id": stage, "name": str(LeagueFinalsRules.NAMES.get(stage, stage)),
			"legs": int((raw as Dictionary).get("legs", 1)), "ties": by_round.get(stage, [])})
	return out


static func season_index(season: LeagueSeason, competition_id: String) -> int:
	var key := "season_index_%s" % SeasonHemisphere.of(competition_id)
	if season.save.meta.has(key):
		return int(str(season.save.meta[key]))
	return season.save.season_index()


static func _stored(save: LeagueSave) -> Dictionary:
	var parsed: Variant = JSON.parse_string(str(save.meta.get(HONOURS_KEY, "{}")))
	return parsed if parsed is Dictionary else {}
