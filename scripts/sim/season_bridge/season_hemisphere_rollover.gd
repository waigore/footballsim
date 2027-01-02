class_name SeasonHemisphereRollover
extends RefCounted


const KEY_INDEX := SeasonHemisphere.KEY_INDEX
const KEY_LABEL := SeasonHemisphere.KEY_LABEL


static func index_of(save: LeagueSave, hemisphere: String) -> int:
	return SeasonHemisphere.index_of(save, hemisphere)


static func label_of(save: LeagueSave, hemisphere: String) -> String:
	return SeasonHemisphere.label(save, hemisphere)


static func set_season(save: LeagueSave, hemisphere: String, index: int, label: String) -> void:
	save.put_meta(KEY_INDEX % hemisphere, str(maxi(index, 0)))
	save.put_meta(KEY_LABEL % hemisphere, label)


static func archive(season: LeagueSeason, hemisphere: String, played_index: int) -> int:
	var comps := SeasonCycleState.competitions(season, hemisphere)
	return SeasonArchive.archive_cycle(season, comps, played_index)


static func clear_fixtures(hemisphere_comps: Array) -> void:
	var binds: Array = []
	for cid in hemisphere_comps:
		binds.append([str(cid)])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	SeasonArchive.clear_match_events(hemisphere_comps)
	PLDatabase.update_many(
		"DELETE FROM job_fixture_stat WHERE fixture_id IN (SELECT id FROM league_fixture "
		+ "WHERE competition_id = ?);", binds)
	PLDatabase.update_many("DELETE FROM league_discipline WHERE competition_id = ?;", binds)
	PLDatabase.update_many("DELETE FROM league_fixture WHERE competition_id = ?;", binds)
	PLDatabase.update_many("DELETE FROM league_table WHERE competition_id = ?;", binds)
	PLDatabase.update_many("DELETE FROM league_player_stat WHERE competition_id = ?;", binds)
	for table in ["cup_tie", "cup_round"]:
		PLDatabase.update_many("DELETE FROM %s WHERE competition_id = ? AND round_id LIKE '%s%%';"
			% [table, LeagueFinalsRules.PREFIX], binds)
	PLDatabase.transaction("COMMIT;")


static func install_fixtures(season: LeagueSeason, hemisphere_comps: Array, index: int) -> int:
	var seed := int(str(season.save.meta.get("seed", "0")))
	var done := 0
	FixtureScheduler.defer_begin()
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
	FixtureScheduler.defer_end(season.save)
	return done


static func restart_cups(season: LeagueSeason, hemisphere: String, label: String) -> int:
	return SeasonRolloverCups.restart_cups(season, hemisphere, label)
