class_name LeagueAfcDraw
extends RefCounted


const PENDING := "draw"
const DRAW_DAY := "-08-01"
const CLOSING := ["", SeasonHemisphere.EUROPE]
const WINNER_META := "afc_winner:%s"


static func awaiting() -> bool:
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM cup_round WHERE competition_id = ? AND status = ?;",
		[LeagueAfc.ELITE, PENDING])
	return not row.is_empty()


static func draw_date() -> String:
	var start := str(LeagueAfc.rules(LeagueAfc.ELITE).get("season_start", ""))
	return start.left(4) + DRAW_DAY if start.length() >= 4 else ""


static func tick(season: LeagueSeason) -> bool:
	if season == null or season.save == null or not LeagueAfc.runs(season.save):
		return false
	CompetitionProjectionAfcLive.sync_bands(season.save)
	if not awaiting() or season.save.current_date() < draw_date():
		return false
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id = ? AND status = ?;",
		[LeagueAfc.ELITE, PENDING])
	LeagueAfcEntries.regenerate(season)
	LeagueAfcState.start(season)
	return true


static func close(season: LeagueSeason, hemisphere: String, label: String,
		winners: Dictionary) -> bool:
	if season == null or season.save == null:
		return false
	remember(season.save, winners)
	if not LeagueAfc.runs(season.save) or not CLOSING.has(hemisphere):
		return false
	for cid in LeagueAfc.active_ids(season.save):
		var winner := str(season.save.meta.get(WINNER_META % cid, ""))
		if winner != "":
			season.save.put_meta(LeagueAfc.HOLDER_META % cid, winner)
			season.save.put_meta(WINNER_META % cid, "")
		if hemisphere == "":
			SeasonCalendar.shift_competition(str(cid), 1, label)
		PLRepository.shared().invalidate()
		align(str(cid))
	PLRepository.shared().invalidate()
	var binds: Array = [[LeagueAfc.ELITE], [LeagueAfc.TWO]]
	for table in ["cup_tie", "cup_round", "league_fixture", "league_table"]:
		PLDatabase.update_many("DELETE FROM %s WHERE competition_id = ?;" % table, binds)
	LeagueMembership.clear_competitions(LeagueAfc.IDS)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, status, "
		+ "season_index) VALUES (?, ?, 0, ?, ?);",
		[LeagueAfc.ELITE, LeagueAfc.first_round(LeagueAfc.ELITE), PENDING,
		 season.save.season_index()])
	return true


static func remember(save: LeagueSave, winners: Dictionary) -> void:
	for iso in LeagueAfcEntries.NATIONS.keys():
		var cup := str((LeagueAfcEntries.NATIONS[iso] as Dictionary)["cup"])
		if str(winners.get(cup, "")) != "":
			save.put_meta(LeagueAfcEntries.CUP_META % cup, str(winners[cup]))


static func align(competition_id: String) -> bool:
	var rules := LeagueAfc.rules(competition_id).duplicate(true)
	var start := str(rules.get("season_start", ""))
	var finish := str(rules.get("season_end", ""))
	if start == "" or finish == "":
		return false
	for row in (rules.get("rounds", []) as Array):
		if row is Dictionary and (row as Dictionary).get("zone_dates", null) is Dictionary:
			_fit_all((row as Dictionary)["zone_dates"], start, finish)
	for key in ["league_stage", "group_stage"]:
		var stage: Variant = rules.get(key, null)
		if stage is Dictionary and (stage as Dictionary).has("matchdays"):
			_fit_all((stage as Dictionary)["matchdays"], start, finish)
	return PLDatabase.execute("UPDATE competition SET rules = ? WHERE id = ?;",
		[JSON.stringify(rules), competition_id])


static func _fit_all(dates: Variant, start: String, finish: String) -> void:
	if dates is Dictionary:
		for key in (dates as Dictionary).keys():
			var value: Variant = (dates as Dictionary)[key]
			if value is String:
				(dates as Dictionary)[key] = fit(value, start, finish)
			else:
				_fit_all(value, start, finish)
	elif dates is Array:
		for i in range((dates as Array).size()):
			(dates as Array)[i] = fit(str((dates as Array)[i]), start, finish)


static func fit(date: String, start: String, finish: String) -> String:
	var out := date
	for _i in range(8):
		if out >= start or out == "":
			break
		out = FixtureCalendar.add_years(out, 1)
	for _i in range(8):
		if out <= finish or out == "":
			break
		out = FixtureCalendar.add_years(out, -1)
	return out
