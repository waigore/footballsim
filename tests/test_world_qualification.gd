extends GdToolsTest


var fx := FastDetailFixture.new()


func before_all() -> void:
	fx.setup_world()
	assert_true(fx.ok, "world qualification fixture setup failed")


func after_all() -> void:
	fx.teardown()


func _world(name: String):
	var season = fx.true_world(name)
	assert_not_null(season, "world qualification save could not be restored")
	return season


func _count(sql: String, args: Array = []) -> int:
	return int(PLDatabase.row(sql, args).get("n", 0))


func _archive(season, comps: Array, played_index: int) -> int:
	return SeasonArchive.archive_cycle(season, comps, played_index)


func test_uefa_lifecycle_runs_with_toggle_off_in_world_save() -> void:
	var season = _world("world_uefa_lifecycle_off")
	var save: Variant = season.save
	save.put_meta("uefa", "off")
	save.reload()
	assert_true(LeagueUefa.active_ids(save).has("UCL"), "world save lost UEFA membership")
	var settled: Dictionary = LeagueUefaCoefficients.settle_all(save, 0)
	assert_true(bool(settled.get("ok", false)), "UEFA coefficients blocked by meta toggle")
	assert_gt(_count(
		"SELECT COUNT(*) AS n FROM uefa_club_coefficient WHERE season_index = 0;"), 0,
		"UEFA coefficient rows missing with toggle off")
	var ctx: Dictionary = UefaAccessConstraints.context(save, 0)
	assert_false(ctx.is_empty(), "UEFA access constraint context blocked by meta toggle")


func test_uefa_entries_draw_from_archive_when_toggle_off() -> void:
	var season = _world("world_uefa_entries_off")
	var save: Variant = season.save
	save.put_meta("uefa", "off")
	save.reload()
	var leagues: Array = LeagueEuropePicks.ASSOCIATION_LEAGUE.values()
	assert_gt(_archive(season, leagues, 0), 0, "UEFA league archives missing")
	var out: Dictionary = LeagueEuropeEntries.regenerate(season, 0, {})
	assert_true(bool(out.get("ok", false)), "UEFA entries blocked by meta toggle")
	var carried: Array = out.get("carried", [])
	assert_eq(carried.size(), 0, "shipped UEFA associations fell back to carried")
	var entries: Dictionary = out.get("entries", {})
	var total := 0
	for comp_id in entries.keys():
		var rows: Dictionary = entries[comp_id]
		for club_id in rows.keys():
			var entry: Dictionary = rows[club_id]
			if not LeagueEuropePicks.ASSOCIATION_LEAGUE.has(str(entry.get("association", ""))):
				continue
			total += 1
			var source := str(entry.get("source", ""))
			assert_false(source.begins_with("CARRIED OVER"),
				"%s used CARRIED OVER fallback: %s" % [str(club_id), source])
			assert_false(source.begins_with("STUB SLOT"),
				"%s used STUB SLOT fallback: %s" % [str(club_id), source])
	assert_gt(total, 0, "UEFA entries missing with toggle off")


func test_uefa_picks_block_carried_for_shipped_association() -> void:
	_world("world_uefa_picks_fallback")
	var rounds := {"GS": {"round": "GS", "slots": 1, "source": "base", "slot_kind": "place"}}
	var legacy: Array = LeagueEuropePicks.fill("ENG", "UCL", rounds, [], {}, {}, true)
	assert_eq(legacy.size(), 1, "legacy save lost the English carried fallback")
	assert_eq(str((legacy[0] as Dictionary).get("source", "")), "CARRIED OVER",
		"legacy English fallback label changed")
	var blocked: Array = LeagueEuropePicks.fill("ENG", "UCL", rounds, [], {}, {}, false)
	assert_eq(blocked.size(), 0, "shipped association kept the carried fallback")


func test_conmebol_lifecycle_runs_with_toggle_off_in_world_save() -> void:
	var season = _world("world_conmebol_off")
	var save: Variant = season.save
	save.put_meta("conmebol", "off")
	save.reload()
	assert_true(LeagueConmebol.active_ids(save).has("LIB"), "world save lost CONMEBOL membership")
	var leagues := ["BSA", "APD", "CPA", "URU1", "ECU1", "CHI1"]
	assert_gt(_archive(season, leagues, 0), 0, "CONMEBOL league archives missing")
	var out: Dictionary = LeagueConmebolEntries.regenerate(season, 0, {})
	assert_gt(int(out.get("written", 0)), 0, "CONMEBOL entries blocked by meta toggle")
	assert_true(ConmebolAccessSeasonScopes._enabled({}),
		"CONMEBOL access scope blocked by meta toggle")


func test_conmebol_shipped_associations_drop_carried_fallback() -> void:
	var season = _world("world_conmebol_fallback")
	var plan: Dictionary = LeagueConmebolEntries.plan(season, {}, {})
	var shipped_countries := {}
	for iso in LeagueConmebolEntries.PLAYABLE:
		shipped_countries[str(LeagueConmebolEntries.ASSOCIATION_NAMES[iso])] = true
	var carried_total := 0
	for comp_id in ["LIB", "SUD"]:
		var by_round: Dictionary = plan[comp_id]
		for round_id in by_round.keys():
			for row in (by_round[round_id] as Array):
				if str((row as Dictionary).get("reason", "")) != "CARRIED OVER":
					continue
				carried_total += 1
				var country := PLRepository.shared().club_country(str(row["club_id"]))
				assert_false(shipped_countries.has(country),
					"%s carried fallback for shipped %s" % [str(row["club_id"]), country])
	assert_gt(carried_total, 0, "unshipped associations lost their stub reserves")


func test_afc_shipped_nations_draw_from_archive_in_world_save() -> void:
	var season = _world("world_afc_entries")
	var save: Variant = season.save
	save.put_meta("afc", "off")
	save.reload()
	assert_true(LeagueAfc.runs(save), "world save lost AFC membership")
	var leagues := ["J1L", "KL1", "ALM"]
	assert_gt(_archive(season, leagues, 0), 0, "AFC league archives missing")
	var planned: Dictionary = LeagueAfcEntries.plan(save)
	var lists: Dictionary = planned.get("lists", {})
	for iso in LeagueAfcEntries.NATIONS.keys():
		var entries: Array = lists.get(str(iso), [])
		assert_gt(entries.size(), 0, "%s AFC entries empty with archive present" % str(iso))
	var regenerated: Dictionary = LeagueAfcEntries.regenerate(season)
	assert_gt(int(regenerated.get("written", 0)), 0, "AFC entries blocked by meta toggle")


func test_afc_shipped_nations_drop_authored_fallback() -> void:
	var season = _world("world_afc_fallback")
	var save: Variant = season.save
	var leagues := ["J1L", "KL1", "ALM"]
	assert_gt(_archive(season, leagues, 0), 0, "AFC league archives missing")
	var planned: Dictionary = LeagueAfcEntries.plan(save, {
		"tables": {"JPN": [], "KOR": [], "AUS": []},
		"holders": {LeagueAfc.ELITE: "", LeagueAfc.TWO: ""}})
	var lists: Dictionary = planned.get("lists", {})
	for iso in LeagueAfcEntries.NATIONS.keys():
		assert_eq((lists.get(str(iso), []) as Array).size(), 0,
			"%s fell back to authored entries in a world save" % str(iso))
	for iso in LeagueAfcEntries.associations():
		if LeagueAfcEntries.NATIONS.has(str(iso)):
			continue
		assert_gt((lists.get(str(iso), []) as Array).size(), 0,
			"unshipped %s lost its authored list" % str(iso))


func test_cup_pools_rebuild_with_cups_off_in_world_save() -> void:
	var season = _world("world_cup_pools_off")
	var save: Variant = season.save
	save.put_meta("cups", "off")
	save.reload()
	var leagues: Array = LeagueCupPools.TOP.values()
	assert_gt(_archive(season, leagues, 0), 0, "cup pool archives missing")
	var rebuilt: Dictionary = LeagueCupPools.rebuild(season, 0, {}, {})
	assert_true(bool(rebuilt.get("ok", false)), "cup pools skipped with cups off in world save")
	var countries: Array = rebuilt.get("countries", [])
	assert_true(countries.has("England"), "England cup pool not rebuilt with cups off")
	assert_true((rebuilt.get("entries", {}) as Dictionary).has("FAC"),
		"England cup entries missing from the rebuilt pools")


func test_country_cup_pools_rebuild_with_country_off_in_world_save() -> void:
	var season = _world("world_country_pools_off")
	var save: Variant = season.save
	save.put_meta("cups_off", "Turkey,Japan,South Korea,Australia")
	save.reload()
	assert_gt(_archive(season, ["TSL"], 0), 0, "country cup archives missing")
	var rebuilt: Dictionary = CountryCupPools.rebuild(season, "Turkey", 0, {}, {})
	assert_true(bool(rebuilt.get("ok", false)),
		"country cup pools skipped with country cups off in world save")
	assert_gt(int(rebuilt.get("written", 0)), 0, "Turkey cup entries not rebuilt from pools")


func test_uefa_world_qualification_reads_green_on_a_real_world_save() -> void:
	UefaAccessConstraints.assert_on_breach = false
	var season = _world("world_uefa_qualification_green")
	var save: Variant = season.save
	var first: Dictionary = UefaAccessWorldScopes.context(save)
	assert_true(bool(first.get("world", false)), "a world save lost its world mark")
	assert_true(bool(UefaAccessConstraints.scan("world_qualification", first).get("ok", false)),
		"season one UEFA entries read red before any archive")
	var leagues: Array = LeagueEuropePicks.ASSOCIATION_LEAGUE.values()
	assert_gt(_archive(season, leagues, 0), 0, "UEFA league archives missing")
	assert_true(bool(LeagueEuropeEntries.regenerate(season, 0, {}).get("ok", false)),
		"UEFA entries blocked")
	var ctx: Dictionary = UefaAccessWorldScopes.context(save)
	assert_gte(int(ctx.get("played", -1)), 0, "published entries carry no played season")
	assert_true(bool(UefaAccessConstraints.scan("world_qualification", ctx).get("ok", false)),
		"a world save broke the world qualification predicate")
	var broken := ctx.duplicate(true)
	(broken["carried"] as Array).append("ENG")
	assert_false(bool(UefaAccessConstraints.scan("world_qualification", broken).get("ok", true)),
		"a shipped carried association read green")
	UefaAccessConstraints.assert_on_breach = true


func test_conmebol_world_qualification_reads_green_on_a_real_world_save() -> void:
	ConmebolAccessConstraints.assert_on_breach = false
	var season = _world("world_conmebol_qualification_green")
	var save: Variant = season.save
	var leagues := ["BSA", "APD", "CPA", "URU1", "ECU1", "CHI1"]
	assert_gt(_archive(season, leagues, 0), 0, "CONMEBOL league archives missing")
	assert_gt(int(LeagueConmebolEntries.regenerate(season, 0, {}).get("written", 0)), 0,
		"CONMEBOL entries blocked")
	var carried: Dictionary = LeagueConmebolEntries.carried(save, 0)
	var ctx := {"enabled": true, "world": true, "carried": carried}
	assert_true(bool(ConmebolAccessConstraints.scan("access", ctx).get("ok", false)),
		"a world save broke the CONMEBOL access predicate")
	assert_true(bool(ConmebolAccessConstraints.scan("projection", ctx).get("ok", false)),
		"a world save broke the CONMEBOL projection predicate")
	assert_true(bool(ConmebolAccessConstraints.scan("access", {}).get("ok", false)),
		"the live CONMEBOL world reading is not green")
	var broken := ctx.duplicate(true)
	(broken["carried"] as Dictionary)["BRA"] = 2
	assert_false(bool(ConmebolAccessConstraints.scan("access", broken).get("ok", true)),
		"a shipped CONMEBOL carried fallback read green")
	ConmebolAccessConstraints.assert_on_breach = true


func test_afc_world_qualification_reads_green_on_a_real_world_save() -> void:
	AfcAccessConstraints.assert_on_breach = false
	var season = _world("world_afc_qualification_green")
	var save: Variant = season.save
	assert_gt(_archive(season, ["J1L", "KL1", "ALM"], 0), 0, "AFC league archives missing")
	assert_gt(int(LeagueAfcEntries.regenerate(season).get("written", 0)), 0,
		"AFC entries blocked")
	var ctx: Dictionary = AfcAccessConstraints._with_reads({"world": true})
	assert_true(bool(AfcAccessConstraints.scan("regeneration", ctx).get("ok", false)),
		"a world save broke the AFC regeneration predicate: %s"
		% JSON.stringify(AfcAccessConstraints.scan("regeneration", ctx).get("breaches", [])))
	var broken := ctx.duplicate(true)
	broken["shipped"] = {"JPN": []}
	assert_false(bool(AfcAccessConstraints.scan("regeneration", broken).get("ok", true)),
		"a shipped AFC authored fallback read green")
	AfcAccessConstraints.assert_on_breach = true
