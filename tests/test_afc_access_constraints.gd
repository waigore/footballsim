extends GdToolsTest


const SAVE_DIR := "saves_afc_access"
const CACHE_DIR := "cache_afc_access"
const SNAP := "_afc_access.sqlite"
const PLANT_PATH := "res://data/afc_access_plants.json"
const FUZZ_ITERATIONS := 24
const FUZZ_SEED := 2293
const NEW_ZEALAND := ["NZL-WEL1", "NZL-AKL1"]

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestAfcMint.create("_afc_access_base", FUZZ_SEED)
	assert_not_null(base, "the AFC pristine was not created")
	TestAfcMint.finish(base)
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	AfcAccessConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the AFC pristine was never snapped")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _plants() -> Array:
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	return (corpus as Dictionary).get("plants", []) if corpus is Dictionary else []


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in (report.get("breaches", []) as Array):
		var id := str((item as Dictionary).get("id", ""))
		if not out.has(id):
			out.append(id)
	return out


func _quiet(scope: String, ctx: Dictionary = {}) -> Dictionary:
	AfcAccessConstraints.assert_on_breach = false
	var report := AfcAccessConstraints.scan(scope, ctx)
	AfcAccessConstraints.assert_on_breach = true
	return report


func test_registry_counts_every_predicate() -> void:
	var counts := ConstraintRegistry.counts("afc_access")
	assert_eq(int(counts.get("total", 0)), 7, "the AFC registry lost a predicate")
	assert_eq(int(counts.get("checked", 0)), 7, "an AFC predicate is not checked")
	assert_eq(AfcAccessConstraints.checked_ids().size(), 7, "the oracle skips a predicate")
	assert_true(AfcAccessConstraints.DEFERRED.is_empty(), "the oracle defers a predicate")
	assert_false(bool(AfcAccessConstraints.scan("moon").get("ok", true)),
		"an unknown scope passed")
	assert_true(AfcAccessConstraints.context().is_empty(), "the context grew a key")


func test_finished_season_audits_clean() -> void:
	_fresh("afc_access_clean")
	var audit := AfcAccessConstraints.audit()
	assert_true(bool(audit.get("ok", false)), "the finished season breached %s"
		% JSON.stringify(audit.get("breached")))
	for scope in AfcAccessConstraints.SCOPES:
		var report := AfcAccessConstraints.scan(str(scope))
		assert_true(bool(report.get("ok", false)), "%s reported %s"
			% [scope, JSON.stringify(report.get("breaches"))])
	var drops := LeagueContinentalDrops.dropped_into(LeagueAfc.TWO, LeagueAfc.GROUP_STAGE)
	assert_eq(drops.size(), 4, "the ACL Elite preliminary did not drop four clubs")


func test_every_plant_is_caught() -> void:
	_fresh("afc_access_plants")
	var plants := _plants()
	assert_eq(plants.size(), 12, "the AFC plant corpus changed size")
	for raw in plants:
		var spec: Dictionary = raw
		PLDatabase.execute("SAVEPOINT plant;")
		for step in (spec.get("sql", []) as Array):
			PLDatabase.execute(str((step as Dictionary)["sql"]))
		var ctx: Dictionary = (spec.get("overrides", {}) as Dictionary).duplicate(true)
		var found: Array = []
		if bool(spec.get("miss", false)):
			found = AfcAccessConstraints.audit(ctx).get("breached", [])
			assert_true(found.is_empty(), "%s tripped %s" % [spec["name"], found])
		else:
			found = _ids(_quiet(str(spec["scope"]), ctx))
			for id in (spec.get("expected", []) as Array):
				assert_true(found.has(str(id)), "%s did not trip %s (found %s)"
					% [spec["name"], id, found])
		PLDatabase.execute("ROLLBACK TO plant;")
		PLDatabase.execute("RELEASE plant;")
		PLDatabase.invalidate_caches()


func test_planted_breach_fails_the_audit() -> void:
	_fresh("afc_access_audit")
	PLDatabase.execute("SAVEPOINT plant;")
	PLDatabase.execute("UPDATE league_fixture SET away_club_id = home_club_id "
		+ "WHERE competition_id = 'ACLE' AND stage = 'QF';")
	AfcAccessConstraints.assert_on_breach = false
	var audit := AfcAccessConstraints.audit()
	AfcAccessConstraints.assert_on_breach = true
	PLDatabase.execute("ROLLBACK TO plant;")
	PLDatabase.execute("RELEASE plant;")
	assert_false(bool(audit.get("ok", true)), "a one-zone quarter-final passed the audit")
	assert_true((audit.get("breached", []) as Array).has("C-AFC-04"),
		"the audit did not name the Finals predicate")


func test_seeded_draws_keep_every_zone_law() -> void:
	var season = _fresh("afc_access_fuzz")
	var save = season.save
	var held := str(save.meta.get("seed", "0"))
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var members := AfcAccessReads.members()
	for iteration in range(FUZZ_ITERATIONS):
		save.meta["seed"] = str(rng.randi_range(1, 999999))
		var ctx := {"members": members, "fixtures": _drawn(save), "groups": _grouped(save)}
		for scope in ["entrants", "zones", "finals"]:
			var report := AfcAccessConstraints.scan(str(scope), ctx)
			assert_true(bool(report.get("ok", false)), "seed %s broke %s: %s"
				% [save.meta["seed"], scope, JSON.stringify(report.get("breaches"))])
	save.meta["seed"] = held


func _drawn(save) -> Array:
	var rows: Array = []
	for cid in LeagueAfc.IDS:
		rows.append_array(AfcAccessReads.pair_rows(str(cid), LeagueAfc.PRELIM,
			LeagueAfcKnockout.prelim(save, str(cid))))
	rows.append_array(AfcAccessReads.pair_rows(LeagueAfc.ELITE, "R16",
		LeagueAfcKnockout.elite_r16()))
	rows.append_array(AfcAccessReads.pair_rows(LeagueAfc.TWO, "R16",
		LeagueAfcKnockout.two_r16(save)))
	rows.append_array(AfcAccessReads.pair_rows(LeagueAfc.ELITE, "QF",
		LeagueAfcKnockout.elite_quarters(save)))
	rows.append_array(AfcAccessReads.pair_rows(LeagueAfc.TWO, LeagueAfc.FINAL,
		LeagueAfcKnockout.two_final(save)))
	for zone in LeagueAfc.ZONES:
		var pots := LeagueAfcLeaguePhase.pots(save, str(zone))
		var assoc := LeagueAfcSeeds.associations(LeagueAfcLeaguePhase.seeds(save, str(zone)))
		var days := LeagueAfcSwiss.schedule(pots, assoc,
			LeagueAfcSeeds.rng_for(save, "afc-ls|" + str(zone)))
		assert_false(days.is_empty(), "the %s Swiss draw failed" % zone)
		for day in days:
			rows.append_array(AfcAccessReads.pair_rows(LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE,
				day))
	return rows


func _grouped(save) -> Array:
	var rows: Array = []
	var size := int(LeagueAfcGroups.spec().get("size", 4))
	for zone in LeagueAfc.ZONES:
		var names := LeagueAfcGroups.letters(str(zone))
		var clubs := LeagueAfcSeeds.order(LeagueAfcSeeds.in_zone(LeagueAfcGroups.field(),
			str(zone)))
		var placed := LeagueAfcGroups.assign(LeagueAfcSeeds.pots(clubs, size), names.size(),
			LeagueAfcSeeds.associations(clubs), LeagueAfcSeeds.rng_for(save, "afc-gs|" + str(zone)))
		assert_eq(placed.size(), names.size(), "the %s group draw failed" % zone)
		rows.append_array(AfcAccessReads.group_rows(names, placed))
	return rows


func test_seeded_entrant_moves_hold_or_break() -> void:
	var season = _fresh("afc_access_moves")
	var base := AfcAccessReads.members()
	var holders := AfcAccessReads.holders(season.save)
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for iteration in range(FUZZ_ITERATIONS):
		var legal := _swap(base, holders.values(), rng)
		for scope in ["entrants", "new_zealand", "regeneration"]:
			var report := AfcAccessConstraints.scan(str(scope), {"members": legal})
			assert_true(bool(report.get("ok", false)), "a legal swap broke %s: %s"
				% [scope, JSON.stringify(report.get("breaches"))])
		var bad := _break(base, rng)
		var found := _ids(_quiet(str(bad["scope"]), {"members": bad["members"]}))
		assert_true(found.has(str(bad["id"])), "%s slipped through" % bad["kind"])


func _swap(base: Array, held: Array, rng: RandomNumberGenerator) -> Array:
	var rows := base.duplicate(true)
	var dropped := {}
	for row in rows:
		if str(row["role"]).begins_with("drop:"):
			dropped[str(row["member_id"])] = true
	var open: Array = []
	for i in range(rows.size()):
		var club := str(rows[i]["member_id"])
		if not dropped.has(club) and not held.has(club):
			open.append(i)
	var a: int = open[rng.randi_range(0, open.size() - 1)]
	for b in open:
		if b != a and str(rows[b]["country"]) == str(rows[a]["country"]):
			var club := str(rows[a]["member_id"])
			rows[a]["member_id"] = rows[b]["member_id"]
			rows[b]["member_id"] = club
			break
	return rows


func _break(base: Array, rng: RandomNumberGenerator) -> Dictionary:
	var rows := base.duplicate(true)
	var aus := rows.filter(func(row: Dictionary) -> bool: return str(row["country"]) == "AUS")
	var victim: Dictionary = aus[rng.randi_range(0, aus.size() - 1)]
	match rng.randi_range(0, 2):
		0:
			var copy: Dictionary = rows[rng.randi_range(0, rows.size() - 1)].duplicate()
			copy["competition_id"] = LeagueAfc.TWO if str(copy["competition_id"]) \
				== LeagueAfc.ELITE else LeagueAfc.ELITE
			copy["role"] = "GS" if str(copy["competition_id"]) == LeagueAfc.TWO else "LS"
			rows.append(copy)
			return {"kind": "duplicate", "scope": "regeneration", "id": "C-AFC-06",
				"members": rows}
		1:
			victim["member_id"] = NEW_ZEALAND[rng.randi_range(0, 1)]
			victim["country"] = "NZL"
			return {"kind": "new zealand", "scope": "new_zealand", "id": "C-AFC-05",
				"members": rows}
	victim["member_id"] = _stranger("AUS", rng)
	return {"kind": "unauthored", "scope": "regeneration", "id": "C-AFC-06", "members": rows}


func _stranger(iso: String, rng: RandomNumberGenerator) -> String:
	var rows := PLDatabase.rows("SELECT id FROM club WHERE country = ? AND id NOT IN "
		+ "(SELECT club_id FROM afc_club_order) ORDER BY id;", [iso])
	return str(rows[rng.randi_range(0, rows.size() - 1)]["id"])


func test_seeded_plans_keep_regeneration_laws() -> void:
	var season = _fresh("afc_access_plans")
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	var pool: Array = AfcAccessReads.authored().keys()
	var tables := {}
	for iso in LeagueAfcEntries.NATIONS.keys():
		var league := str((LeagueAfcEntries.NATIONS[iso] as Dictionary)["league"])
		tables[iso] = PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;",
			[league]).map(func(row: Dictionary) -> String: return str(row["id"]))
		pool.append_array((tables[iso] as Array).filter(func(club: String) -> bool:
			return not NEW_ZEALAND.has(club)))
	for iteration in range(FUZZ_ITERATIONS):
		var over := {"tables": {}, "cups": {}, "holders": {}}
		for iso in tables.keys():
			var ladder: Array = (tables[iso] as Array).duplicate()
			LeagueAfcSeeds.shuffle(ladder, rng)
			over["tables"][iso] = ladder
			over["cups"][iso] = "" if rng.randf() < 0.25 else str(ladder[rng.randi_range(0,
				ladder.size() - 1)])
		for cid in LeagueAfc.IDS:
			if rng.randf() < 0.85:
				over["holders"][cid] = str(pool[rng.randi_range(0, pool.size() - 1)])
		var ctx := {"members": _planned(LeagueAfcEntries.plan(season.save, over)),
			"holders": over["holders"], "active": tables.keys(), "prelim_done": false,
			"fixtures": [], "groups": []}
		for scope in ["entrants", "new_zealand", "regeneration"]:
			var report := AfcAccessConstraints.scan(str(scope), ctx)
			assert_true(bool(report.get("ok", false)), "plan %d (%s) broke %s: %s"
				% [iteration, JSON.stringify(over["holders"]), scope,
				JSON.stringify(report.get("breaches"))])


func _planned(planned: Dictionary) -> Array:
	var rows: Array = []
	var roles: Dictionary = planned.get("roles", {})
	for cid in roles.keys():
		for role in (roles[cid] as Dictionary).keys():
			for club in ((roles[cid] as Dictionary)[role] as Array):
				rows.append({"competition_id": str(cid), "member_id": str(club),
					"role": str(role), "country": LeagueAfcSeeds.association_of(str(club))})
	return rows


func test_regenerated_season_audits_clean() -> void:
	var season = _fresh("afc_access_regenerated")
	assert_true(LeagueAfcDraw.close(season, "", "2027-28", {}), "the AFC season did not close")
	season.save.set_date(LeagueAfcDraw.draw_date())
	assert_true(LeagueAfcDraw.tick(season), "the 1 August draw did not regenerate AFC")
	var audit := AfcAccessConstraints.audit()
	assert_true(bool(audit.get("ok", false)), "the regenerated field breached %s"
		% JSON.stringify(audit.get("breached")))
	var champion := LeagueAfc.holder(season.save, LeagueAfc.ELITE)
	assert_true(LeagueAfc.entrants(LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE).has(champion),
		"the ACLE holder %s lost its league-stage seat" % champion)


func test_holder_borrow_moves_one_place() -> void:
	_fresh("afc_access_borrow")
	var rows := AfcAccessReads.members().filter(func(row: Dictionary) -> bool:
		return not str(row["role"]).begins_with("drop:") and str(row["member_id"]) != "IRQ-SHO1")
	for row in rows:
		if str(row["member_id"]) == "JOR-HUS1":
			row["role"] = "LS"
		elif str(row["member_id"]) == "IRQ-QWJ1":
			row["competition_id"] = LeagueAfc.TWO
			row["role"] = "GS"
	var ok := AfcAccessConstraints.scan("regeneration", {"members": rows,
		"holders": {"ACLE": "JOR-HUS1", "ACL2": "JPN-GAM1"}})
	assert_true(bool(ok.get("ok", false)), "a legal borrow failed: %s"
		% JSON.stringify(ok.get("breaches")))
	var unheld := _quiet("regeneration", {"members": rows, "holders": {"ACL2": "JPN-GAM1"}})
	assert_true(_ids(unheld).has("C-AFC-06"), "a borrow without a holder passed")
	var unseated := _quiet("regeneration", {"members": rows,
		"holders": {"ACLE": "JOR-FAI1", "ACL2": "IRQ-SHO1"}})
	assert_gte(int(unseated.get("count", 0)), 2, "unseated holders passed")


func test_prizes_settle_idempotently() -> void:
	var season = _fresh("afc_access_prizes")
	var before := PLDatabase.row("SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total "
		+ "FROM club_ledger WHERE kind = 'prize' AND counterparty LIKE 'ACL%';")
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for _pass in range(FUZZ_ITERATIONS / 4):
		var cid := str(LeagueAfc.IDS[rng.randi_range(0, 1)])
		LeagueAfcPrize.settle(cid, season.save.current_date())
		var rounds := LeagueAfc.round_ids(cid)
		LeagueAfcPrize.round_paid(cid, str(rounds[rng.randi_range(0, rounds.size() - 1)]),
			season.save.current_date())
	var after := PLDatabase.row("SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total "
		+ "FROM club_ledger WHERE kind = 'prize' AND counterparty LIKE 'ACL%';")
	assert_eq(after, before, "settling AFC prizes again paid twice")
	assert_true(bool(AfcAccessConstraints.scan("prizes").get("ok", false)),
		"the prize ledger breached after settling")


func test_access_scope_modules_own_their_checks() -> void:
	_fresh("afc_access_scope_owners")
	var full := AfcAccessConstraints._with_reads({})
	assert_true(AfcAccessEntrantScopes.entrants(full).is_empty(),
		"a finished AFC field reported entrant breaches")
	assert_true(AfcAccessDrawScopes.zones(full).is_empty(),
		"a finished AFC field reported zone breaches")
	assert_true(AfcAccessDrawScopes.finals(full).is_empty(),
		"a finished AFC field reported final breaches")
	assert_true(AfcAccessDrawScopes.new_zealand(full).is_empty(),
		"a finished AFC field reported New Zealand breaches")
	assert_true(AfcAccessPrizeScopes.prizes(full).is_empty(),
		"a finished AFC ledger reported prize breaches")
	var broken := full.duplicate(true)
	var rows: Array = (broken["members"] as Array).duplicate(true)
	(rows[0] as Dictionary)["country"] = AfcAccessReads.INELIGIBLE
	broken["members"] = rows
	var found := AfcAccessDrawScopes.new_zealand(broken)
	assert_false(found.is_empty(), "a New Zealand entrant slipped through the scope")
	assert_eq(str((found[0] as Dictionary).get("id", "")), "C-AFC-05",
		"the New Zealand scope named another predicate")
	var report := _quiet("new_zealand", broken)
	assert_false(bool(report.get("ok", true)),
		"the facade did not dispatch new_zealand to its scope")
