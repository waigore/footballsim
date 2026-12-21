class_name SeasonHemisphereRollover
extends RefCounted


const KEY_INDEX := "season_index_%s"
const KEY_LABEL := "season_label_%s"


static func index_of(save: LeagueSave, hemisphere: String) -> int:
	var key := KEY_INDEX % hemisphere
	if save.meta.has(key):
		return int(str(save.meta[key]))
	return save.season_index()


static func label_of(save: LeagueSave, hemisphere: String) -> String:
	var key := KEY_LABEL % hemisphere
	if save.meta.has(key):
		return str(save.meta[key])
	if hemisphere == SeasonHemisphere.NORWAY:
		return _calendar_label(save)
	return save.season_label()


static func _calendar_label(save: LeagueSave) -> String:
	for cid in SeasonHemisphere.CALENDAR_LEAGUES:
		if not save.actives.has(cid):
			continue
		var start := str(save.rules_for(cid).get("season_start", ""))
		if start.length() >= 4:
			return start.left(4)
	return save.season_label()


static func set_season(save: LeagueSave, hemisphere: String, index: int, label: String) -> void:
	save.put_meta(KEY_INDEX % hemisphere, str(maxi(index, 0)))
	save.put_meta(KEY_LABEL % hemisphere, label)


static func archive(season: LeagueSeason, hemisphere: String, played_index: int) -> int:
	var comps := SeasonHemisphere.competitions(season, hemisphere)
	var written := 0
	var rows: Array = []
	for row in season.record.standings.table():
		var cid := str(row.get("competition_id", ""))
		if not comps.has(cid):
			continue
		rows.append([played_index, cid, str(row.get("club_id", "")),
			str(row.get("club_name", "")), int(row.get("position", 0)),
			int(row.get("played", 0)), int(row.get("won", 0)), int(row.get("drawn", 0)),
			int(row.get("lost", 0)), int(row.get("gf", 0)), int(row.get("ga", 0)),
			int(row.get("points", 0))])
		written += 1
	PLDatabase.insert_many("season_archive", ["season_index", "competition_id", "club_id",
		"club_name", "position", "played", "won", "drawn", "lost", "gf", "ga", "points"],
		rows, "REPLACE")
	return written


static func clear_fixtures(hemisphere_comps: Array) -> void:
	var binds: Array = []
	for cid in hemisphere_comps:
		binds.append([str(cid)])
	PLDatabase.update_many("DELETE FROM league_fixture WHERE competition_id = ?;", binds)
	PLDatabase.update_many("DELETE FROM league_table WHERE competition_id = ?;", binds)


static func install_fixtures(season: LeagueSeason, hemisphere_comps: Array, index: int) -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	for cid in hemisphere_comps:
		var rules: Dictionary = season.save.rules_for(str(cid)).duplicate(true)
		rules["season_start"] = FixtureCalendar.add_years(str(rules.get("season_start", "")), 1)
		rules["season_end"] = FixtureCalendar.add_years(str(rules.get("season_end", "")), 1)
		LeagueRules.write(str(cid), rules)
		season.save.rules_by[str(cid)] = LeagueRules.normalize(rules)
		var mode := str(rules.get("calendar_mode", "generated"))
		var built := LeagueSeasonBoot.build_fixtures(mode, rules, seed + index * 7919, str(cid))
		if mode == "real":
			for fx in built:
				fx["kickoff"] = FixtureCalendar.add_years(str(fx["kickoff"]), index)
		if not built.is_empty() and season.record.fixtures.install(built, str(cid), false):
			FixtureScheduler.settle(season.save)
			done += 1
	return done


static func restart_cups(season: LeagueSeason, hemisphere: String, label: String) -> int:
	var ids := SeasonHemisphere.cups(season, hemisphere)
	if ids.is_empty():
		return 0
	var binds: Array = []
	for cid in ids:
		SeasonCalendar.shift_competition(str(cid), 1, label)
		binds.append([str(cid)])
	for table in ["cup_tie", "cup_round", "league_fixture", "league_table"]:
		PLDatabase.update_many("DELETE FROM %s WHERE competition_id = ?;" % table, binds)
	PLRepository.shared().invalidate()
	return ids.size()
