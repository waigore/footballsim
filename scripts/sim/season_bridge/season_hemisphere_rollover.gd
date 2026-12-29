class_name SeasonHemisphereRollover
extends RefCounted


const KEY_INDEX := "season_index_%s"
const KEY_LABEL := SeasonHemisphere.KEY_LABEL


static func index_of(save: LeagueSave, hemisphere: String) -> int:
	var key := KEY_INDEX % hemisphere
	if save.meta.has(key):
		return int(str(save.meta[key]))
	return save.season_index()


static func label_of(save: LeagueSave, hemisphere: String) -> String:
	return SeasonHemisphere.label(save, hemisphere)


static func set_season(save: LeagueSave, hemisphere: String, index: int, label: String) -> void:
	save.put_meta(KEY_INDEX % hemisphere, str(maxi(index, 0)))
	save.put_meta(KEY_LABEL % hemisphere, label)


static func archive(season: LeagueSeason, hemisphere: String, played_index: int) -> int:
	var comps := SeasonHemisphere.competitions(season, hemisphere)
	var written := 0
	var rows: Array = []
	for cid in comps:
		for raw in season.record.standings.table(str(cid)):
			var row: Dictionary = raw
			rows.append([played_index, str(cid), str(row.get("club_id", "")),
				str(row.get("club_name", "")), int(row.get("position", 0)),
				int(row.get("played", 0)), int(row.get("won", 0)), int(row.get("drawn", 0)),
				int(row.get("lost", 0)), int(row.get("gf", 0)), int(row.get("ga", 0)),
				int(row.get("points", 0)), str(row.get("group", ""))])
			written += 1
	PLDatabase.insert_many("season_archive", ["season_index", "competition_id", "club_id",
		"club_name", "position", "played", "won", "drawn", "lost", "gf", "ga", "points",
		"group_id"], rows, "REPLACE")
	return written


static func clear_fixtures(hemisphere_comps: Array) -> void:
	var binds: Array = []
	for cid in hemisphere_comps:
		binds.append([str(cid)])
	PLDatabase.update_many("DELETE FROM league_fixture WHERE competition_id = ?;", binds)
	PLDatabase.update_many("DELETE FROM league_table WHERE competition_id = ?;", binds)
	for table in ["cup_tie", "cup_round"]:
		PLDatabase.update_many("DELETE FROM %s WHERE competition_id = ? AND round_id LIKE '%s%%';"
			% [table, LeagueFinalsRules.PREFIX], binds)


static func install_fixtures(season: LeagueSeason, hemisphere_comps: Array, index: int) -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	for cid in hemisphere_comps:
		var rules: Dictionary = season.save.rules_for(str(cid)).duplicate(true)
		rules["season_start"] = FixtureCalendar.add_years(str(rules.get("season_start", "")), 1)
		rules["season_end"] = FixtureCalendar.add_years(str(rules.get("season_end", "")), 1)
		LeagueRules.write(str(cid), rules)
		season.save.rules_by[str(cid)] = LeagueRules.normalize(rules)
		if LeagueGroups.regional(str(cid)):
			LeagueGroups.write_regional(str(cid), rules)
		var built := LeagueSeasonBoot.build_fixtures("generated", rules, seed + index * 7919,
			str(cid))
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
