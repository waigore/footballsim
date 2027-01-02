extends SceneTree

## Deterministic tier-2 headless e2e for the 64-league Full/Fast world save (#3170):
##   godot --headless --path . --script res://tools/e2e/world_rollover_e2e.gd -- --seed=3170
##
## Boots a real 64-league world save with PL and FL in Full detail, queues and
## cancels detail switches through the Simulation Detail UI doors (BL Fast->Full,
## FL Full->Fast, SA cancel), advances Season 1 day by day across the automatic
## Fast hemisphere rollovers, triggers Europe's Full Season Rollover through the
## Season Podium, advances Season 2 past 30 days and the opening PL/BL/FL
## matchdays, verifies FL's summary-only Fast path vs PL/BL Full rows, and reloads
## the save. Prints WORLD_ROLLOVER_E2E OK / FAIL.

const LEG := "world-rollover"
const SEED_DEFAULT := 3170
const WALL_BUDGET_SEC := 900.0
const MAX_SEASON1_STEPS := 450
const MAX_SEASON2_STEPS := 140
const REQUIRED_FAST_CYCLES := ["south_america", "norway", "sweden", "korea"]
const ANY_FAST_CYCLES := ["south_america", "norway", "sweden", "australia", "korea"]
const ALL_CYCLES := ["europe", "south_america", "norway", "sweden", "australia", "korea"]
const UEFA_IDS := ["UCL", "UEL", "UECL"]

var run_seed := SEED_DEFAULT
var started := 0
var failed := false
var gate_reported := false
var phase := "boot"
var scratch: E2EScratch = null
var gate: E2ERuntimeGate = null
var screen: LeagueScreen = null
var season: LeagueSeason = null

var boot_labels := {}
var expected_next_labels := {}
var boot_conmebol := false
var boot_afc := false
var rolled_cycles := {}
var pre_rollover_cycles := {}
var post_rollover_cycles := {}
var pre_fl_clubs: Array = []
var pre_fl_contracts: Array = []


func _initialize() -> void:
	started = Time.get_ticks_msec()
	run_seed = _parse_seed()
	seed(run_seed)
	CompetitionDetail.fast_non_league = true
	LeagueSeasonAdvance.force_fast_fixtures = true
	gate = E2ERuntimeGate.new()
	gate.attach(LEG)
	scratch = E2EScratch.new()
	scratch.setup(LEG, false, false)
	RolloverConstraints.assert_on_breach = true
	AvailabilityConstraints.assert_on_breach = true
	FixturesConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	_wr_drive.call_deferred()


func _wr_drive() -> void:
	if not await _mount_screen():
		_finish()
		return
	if not _boot_world():
		_finish()
		return
	if not await _open_on_screen():
		_finish()
		return
	if not _check_topology():
		_finish()
		return
	if not _phase_detail():
		_finish()
		return
	if not _phase_season1():
		_finish()
		return
	if not _phase_rollover():
		_finish()
		return
	LeagueSeasonAdvance.force_fast_fixtures = true
	if not _phase_season2():
		_finish()
		return
	if not _check_reload():
		_finish()
		return
	_finish()


func _parse_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		var raw := str(arg).strip_edges()
		if raw.begins_with("--seed="):
			var value := raw.substr(7).strip_edges()
			if value.is_valid_int():
				return int(value)
	return SEED_DEFAULT


func _mount_screen() -> bool:
	phase = "mount"
	screen = LeagueScreen.new()
	root.add_child(screen)
	await process_frame
	_wr_expect(screen.pages != null, "LeagueScreen did not finish booting (no pages)")
	if not failed:
		_wr_log("mounted LeagueScreen")
	return not failed


func _boot_world() -> bool:
	phase = "boot"
	if not _budget_ok("boot"):
		return false
	var job := LeagueSeasonBoot.begin_create("World Rollover E2E", "generated", "",
		run_seed, ["PL", "FL"], true, [], true, true, "europe", [], true, [], true)
	var created: Variant = job.run_to_end()
	if job.failed:
		_fail("world boot failed: %s" % str(job.error))
		return false
	season = created as LeagueSeason
	if season == null:
		_fail("world boot returned no season")
		return false
	if not _budget_ok("boot"):
		return false
	if not failed:
		_wr_log("booted 64-league world save %s" % str(season.save.slug))
	return not failed


func _open_on_screen() -> bool:
	phase = "open"
	var save := season.save
	screen.pages.open_season(season, false)
	await process_frame
	var setup_confirm := LeagueSetupSheet.confirm_of(screen)
	if setup_confirm != null and setup_confirm.is_open():
		screen.click("setup_no")
		await process_frame
	if str(screen.mode) == "setup" or not LeagueInterest.setup_done(save):
		screen.click("setup:skip")
		await process_frame
	if str(screen.mode) != LeagueScreen.MODE_HUB:
		screen.click("nav:fixtures")
		await process_frame
	_wr_expect(str(screen.mode) == LeagueScreen.MODE_HUB,
		"LeagueScreen is on %s, expected MODE_HUB" % str(screen.mode))
	_wr_expect(screen.season == season, "LeagueScreen did not bind the created season")
	_wr_expect(LeagueInterest.setup_done(save), "initial setup was not dismissed")
	_wr_expect(save.status() == "in_progress",
		"save status is %s, expected in_progress" % save.status())
	var watched := _count("SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;")
	_wr_expect(watched == 0, "%d watched fixture(s) at boot, expected 0" % watched)
	_wr_expect(LeagueInterest.count(save) == 0,
		"the boot followed %d club(s), expected 0" % LeagueInterest.count(save))
	if not failed:
		_wr_log("opened save on MODE_HUB at %s" % save.current_date())
	return not failed


func _check_topology() -> bool:
	phase = "topology"
	var save := season.save
	_wr_expect(save.is_world(), "the boot save is not a Full/Fast world save")
	_wr_expect(save.actives.size() == 64,
		"world actives = %d, expected 64 leagues" % save.actives.size())
	var full: Array = []
	var fast: Array = []
	var seen_fast := false
	for raw in save.actives:
		var cid := str(raw)
		if save.detail_of(cid) == CompetitionDetail.DETAIL_FULL:
			full.append(cid)
			if seen_fast:
				_wr_expect(false, "Full league %s follows a Fast league in actives" % cid)
		else:
			seen_fast = true
			fast.append(cid)
	_wr_expect(full.size() == 2 and full.has("PL") and full.has("FL"),
		"Full leagues = %s, expected PL and FL only" % str(full))
	_wr_expect(fast.size() == 62, "Fast leagues = %d, expected 62" % fast.size())
	var cycles := SeasonHemisphere.cycles(season)
	for cycle in SeasonHemisphere.CYCLES:
		_wr_expect(cycles.has(cycle),
			"hemisphere cycle %s is missing (cycles=%s)" % [str(cycle), str(cycles)])
	_wr_expect(cycles.size() == SeasonHemisphere.CYCLES.size(),
		"cycles = %s, expected all %d cycles" % [str(cycles), SeasonHemisphere.CYCLES.size()])
	var cup_ids: Array = LeagueCupActive.ids(save)
	_wr_expect(not cup_ids.is_empty(), "no domestic cups are active in the world save")
	_wr_expect(_country_cups_active(save, cup_ids, "England"),
		"English domestic cups are not active (cups=%s)" % str(cup_ids))
	_wr_expect(_country_cups_active(save, cup_ids, "France"),
		"French domestic cups are not active (cups=%s)" % str(cup_ids))
	var uefa: Array = LeagueUefa.active_ids(save)
	for cid in UEFA_IDS:
		_wr_expect(uefa.has(cid), "UEFA %s is not active (uefa=%s)" % [cid, str(uefa)])
	boot_conmebol = not LeagueConmebol.active_ids(save).is_empty()
	boot_afc = not LeagueAfc.active_ids(save).is_empty()
	for cycle in ALL_CYCLES:
		boot_labels[cycle] = SeasonHemisphere.label(save, cycle)
		expected_next_labels[cycle] = SeasonHemisphere.next_rollover_label(str(cycle),
			str(boot_labels[cycle]))
	if not failed:
		_wr_log("topology 64 leagues full=%s fast=%d cups=%d conmebol=%s afc=%s labels=%s" % [
			str(full), fast.size(), cup_ids.size(), str(boot_conmebol), str(boot_afc),
			str(boot_labels)])
	return _check_clean("topology")


func _country_cups_active(save: LeagueSave, cup_ids: Array, country: String) -> bool:
	if not LeagueCup.country_cups_enabled(save, country):
		return false
	for row in PLRepository.shared().cups():
		var record: Dictionary = row
		if str(record.get("country", "")) != country:
			continue
		if cup_ids.has(str(record.get("id", ""))):
			return true
	return false


func _phase_detail() -> bool:
	phase = "detail"
	var save := season.save
	screen.click("detail:open")
	_wr_expect(str(screen.mode) == LeagueModes.MODE_DETAIL,
		"detail:open landed on %s, expected MODE_DETAIL" % str(screen.mode))
	_wr_expect(int(SimulationDetail.summary(save).get("pending_count", -1)) == 0,
		"pending_count is not 0 before queueing")
	_wr_expect(save.detail_of("SA") == CompetitionDetail.DETAIL_FAST, "SA is not Fast at boot")
	screen.click("detail:floor:Italy")
	_wr_expect(LeagueDetailDoors.floor_open(screen) == "Italy",
		"Italy's floor picker did not open (open=%s)" % LeagueDetailDoors.floor_open(screen))
	screen.click("wpick:Italy:SA")
	_wr_expect(save.pending_detail_of("SA") == CompetitionDetail.DETAIL_FULL,
		"SA pending is %s, expected full" % save.pending_detail_of("SA"))
	_wr_expect(int(SimulationDetail.summary(save).get("pending_count", -1)) == 1,
		"pending_count after queueing SA is not 1")
	screen.click("detail:cancel:Italy")
	_wr_expect(save.pending_detail_of("SA") == "",
		"cancel left SA pending %s" % save.pending_detail_of("SA"))
	_wr_expect(int(SimulationDetail.summary(save).get("pending_count", -1)) == 0,
		"pending_count after cancelling Italy is not 0")
	screen.click("detail:floor:Germany")
	screen.click("wpick:Germany:BL")
	_wr_expect(save.detail_of("BL") == CompetitionDetail.DETAIL_FAST,
		"BL is not Fast before its upgrade")
	_wr_expect(save.pending_detail_of("BL") == CompetitionDetail.DETAIL_FULL,
		"BL pending is %s, expected full" % save.pending_detail_of("BL"))
	var view := LeagueDetailView.build(screen)
	_wr_expect(_nation_kind(view, "Germany") == "to_full",
		"Germany detail kind is %s, expected to_full" % _nation_kind(view, "Germany"))
	screen.click("detail:floor:France")
	screen.click("wpick:France:")
	_wr_expect(save.detail_of("FL") == CompetitionDetail.DETAIL_FULL,
		"FL is not Full before its downgrade")
	_wr_expect(save.pending_detail_of("FL") == CompetitionDetail.DETAIL_FAST,
		"FL pending is %s, expected fast" % save.pending_detail_of("FL"))
	view = LeagueDetailView.build(screen)
	_wr_expect(_nation_kind(view, "France") == "to_fast",
		"France detail kind is %s, expected to_fast" % _nation_kind(view, "France"))
	_wr_expect(int(SimulationDetail.summary(save).get("pending_count", -1)) == 2,
		"pending_count is %d, expected 2" % int(
			SimulationDetail.summary(save).get("pending_count", 0)))
	screen.click("nav:fixtures")
	_wr_expect(str(screen.mode) == LeagueScreen.MODE_HUB,
		"nav:fixtures left mode %s, expected MODE_HUB" % str(screen.mode))
	if not failed:
		_wr_log("queued BL fast->full and FL full->fast; cancelled SA")
	return _check_clean("detail")


func _nation_kind(view: Dictionary, country: String) -> String:
	for raw_region in view.get("regions", []):
		var region: Dictionary = raw_region
		for raw_nation in region.get("nations", []):
			var nation: Dictionary = raw_nation
			if str(nation.get("country", "")) == country:
				return str(nation.get("kind", ""))
	return ""


func _phase_season1() -> bool:
	phase = "season1"
	var save := season.save
	var steps := 0
	var completed := false
	while steps < MAX_SEASON1_STEPS:
		if not _budget_ok("season1"):
			return false
		var before := save.current_date()
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s (Season 1 step %d)" % [before, steps + 1])
			return false
		var pending: Array = step.get("pending", [])
		if not pending.is_empty():
			_fail("%d fixture(s) waited for a watch at %s in Season 1" % [pending.size(), before])
			return false
		var after := save.current_date()
		_wr_expect(after >= before, "clock moved backward from %s to %s" % [before, after])
		_wr_expect(SeasonHemisphere.index_of(save, "europe") == 0,
			"europe index moved to %d during Season 1 at %s" % [
				SeasonHemisphere.index_of(save, "europe"), after])
		_observe_fast_rollovers()
		if not _check_clean("season1"):
			return false
		if bool(step.get("complete", false)) or save.status() == "complete":
			completed = true
			steps += 1
			break
		_wr_expect(FixtureCalendar.days_from(after) - FixtureCalendar.days_from(before) >= 1,
			"Continue did not advance the clock past %s in Season 1" % before)
		steps += 1
		if steps % 25 == 0:
			_wr_log("season1 step %d date=%s rolled=%s" % [steps, after, str(rolled_cycles.keys())])
		if failed:
			return false
	if not completed:
		_fail("Season 1 did not reach the Season Podium inside %d Continues" % MAX_SEASON1_STEPS)
		return false
	if not failed:
		_wr_expect(save.status() == "complete",
			"Season 1 ended with status %s, expected complete" % save.status())
		_wr_expect(SeasonCycleState.finished_cycle(season) == "europe",
			"finished cycle is %s, expected europe" % SeasonCycleState.finished_cycle(season))
		_wr_expect(SeasonHemisphere.index_of(save, "europe") == 0,
			"europe index is %d at the Season Podium, expected 0" % SeasonHemisphere.index_of(save, "europe"))
		for raw_cycle in REQUIRED_FAST_CYCLES:
			var cycle := str(raw_cycle)
			_wr_expect(SeasonHemisphere.index_of(save, cycle) == 1,
				"%s index is %d at the Season Podium, expected 1" % [
					cycle, SeasonHemisphere.index_of(save, cycle)])
			_wr_expect(rolled_cycles.has(cycle),
				"%s did not roll over automatically during Season 1" % cycle)
		pre_rollover_cycles = {}
		for cycle in ANY_FAST_CYCLES:
			pre_rollover_cycles[cycle] = _cycle_pair(save, str(cycle))
		pre_fl_clubs = _column("SELECT id FROM club WHERE competition_id = 'FL' ORDER BY id;")
		pre_fl_contracts = _pairs(
			"SELECT player_id, start_date FROM player_contract WHERE club_id IN "
			+ "(SELECT id FROM club WHERE competition_id = 'FL') ORDER BY player_id, start_date;")
		if not failed:
			_wr_log("podium at %s steps=%d cycles=%s fl_clubs=%d fl_contracts=%d" % [
				save.current_date(), steps, str(pre_rollover_cycles), pre_fl_clubs.size(),
				pre_fl_contracts.size()])
	return _check_clean("season1_end")


func _observe_fast_rollovers() -> void:
	var save := season.save
	for raw_cycle in ANY_FAST_CYCLES:
		var cycle := str(raw_cycle)
		if rolled_cycles.has(cycle):
			continue
		if SeasonHemisphere.index_of(save, cycle) <= 0:
			continue
		_validate_fast_rollover(cycle)
		rolled_cycles[cycle] = true
		if failed:
			return


func _validate_fast_rollover(cycle: String) -> void:
	var save := season.save
	var index := SeasonHemisphere.index_of(save, cycle)
	_wr_expect(index == 1, "%s cycle index is %d after its Fast rollover, expected 1" % [cycle, index])
	var label := SeasonHemisphere.label(save, cycle)
	_wr_expect(label == str(expected_next_labels.get(cycle, "")),
		"%s cycle label is %s, expected %s" % [cycle, label,
			str(expected_next_labels.get(cycle, ""))])
	var trace := _meta_array(save, SeasonHemisphere.trace_key(cycle))
	_wr_expect(trace == RolloverConstraints.fast_steps(),
		"%s rollover trace %s does not match fast_steps %s" % [
			cycle, str(trace), str(RolloverConstraints.fast_steps())])
	_wr_expect(SeasonCycleState.unplayed(season, cycle) > 0,
		"%s cycle has no fresh next-season fixture" % cycle)
	_check_fast_squads(cycle)
	var europe_expected := 1 if phase == "season2" else 0
	_wr_expect(SeasonHemisphere.index_of(save, "europe") == europe_expected,
		"europe index moved to %d during the %s Fast rollover" % [
			SeasonHemisphere.index_of(save, "europe"), cycle])
	if not failed:
		_wr_log("%s Fast rollover at %s index=%d label=%s" % [
			cycle, save.current_date(), index, label])


func _check_fast_squads(cycle: String) -> void:
	var comps := SeasonCycleState.competitions(season, cycle)
	if comps.is_empty():
		_wr_expect(false, "%s cycle has no active competitions" % cycle)
		return
	var marks := ConstraintCommon.marks(comps.size())
	var binds: Array = []
	for raw in comps:
		binds.append(str(raw))
	var rows := PLDatabase.rows(
		"SELECT c.id AS club_id, "
		+ "(SELECT COUNT(*) FROM player p WHERE p.club_id = c.id" + PlayerRoster.senior()
		+ ") AS senior, "
		+ "(SELECT COUNT(*) FROM player p WHERE p.club_id = c.id AND p.role = 'GK'"
		+ PlayerRoster.senior() + ") AS gk "
		+ "FROM club c WHERE c.stub = 0 AND c.competition_id IN (" + marks + ");", binds)
	if rows.is_empty():
		_wr_expect(false, "%s cycle has no non-stub clubs" % cycle)
		return
	for raw in rows:
		var row: Dictionary = raw
		var club_id := str(row.get("club_id", ""))
		_wr_expect(int(row.get("senior", 0)) >= FastSquadMint.MIN_SENIOR,
			"%s Fast club %s fields %d seniors, under %d" % [
				cycle, club_id, int(row.get("senior", 0)), FastSquadMint.MIN_SENIOR])
		_wr_expect(int(row.get("gk", 0)) >= FastSquadMint.MIN_GK,
			"%s Fast club %s fields %d goalkeepers, under %d" % [
				cycle, club_id, int(row.get("gk", 0)), FastSquadMint.MIN_GK])
		if failed:
			return


func _phase_rollover() -> bool:
	phase = "rollover"
	var save := season.save
	if not _budget_ok("rollover"):
		return false
	screen.refresh()
	screen.click("podium")
	_wr_expect(str(screen.mode) == LeagueScreen.MODE_PODIUM,
		"podium door landed on %s, expected MODE_PODIUM" % str(screen.mode))
	if failed:
		return false
	screen.click("season:new")
	var brief_guard := 0
	while str(screen.mode) == LeagueScreen.MODE_PLAYER_BRIEF and brief_guard < 3:
		screen.click("pbrief:continue")
		brief_guard += 1
	if str(screen.mode) != LeagueScreen.MODE_HUB:
		screen.click("nav:fixtures")
	_wr_expect(str(screen.mode) == LeagueScreen.MODE_HUB,
		"after the Season Podium rollover mode is %s, expected MODE_HUB" % str(screen.mode))
	_wr_expect(save.status() == "in_progress",
		"post-rollover status is %s, expected in_progress" % save.status())
	var europe_index := SeasonHemisphere.index_of(save, "europe")
	_wr_expect(europe_index == 1, "europe index is %d after rollover, expected 1" % europe_index)
	var europe_label := SeasonHemisphere.label(save, "europe")
	_wr_expect(europe_label == str(expected_next_labels.get("europe", "")),
		"europe label is %s, expected %s" % [
			europe_label, str(expected_next_labels.get("europe", ""))])
	var steps := RolloverConstraints.steps()
	var world_trace := _meta_array(save, SeasonHemisphere.trace_key("europe"))
	_wr_expect(world_trace == steps,
		"europe rollover trace %s does not match steps %s" % [str(world_trace), str(steps)])
	var oracle_trace := _meta_array(save, ConstraintOracles.TRACE_KEY)
	_wr_expect(oracle_trace == steps,
		"rollover oracle trace %s does not match steps %s" % [str(oracle_trace), str(steps)])
	for raw_cycle in ANY_FAST_CYCLES:
		var cycle := str(raw_cycle)
		var pair := _cycle_pair(save, cycle)
		_wr_expect(pair == str(pre_rollover_cycles.get(cycle, "")),
			"%s cycle changed across the Europe rollover: %s -> %s" % [
				cycle, str(pre_rollover_cycles.get(cycle, "")), pair])
	_wr_expect(save.detail_of("PL") == CompetitionDetail.DETAIL_FULL,
		"PL detail is %s after rollover, expected full" % save.detail_of("PL"))
	_wr_expect(save.detail_of("BL") == CompetitionDetail.DETAIL_FULL,
		"BL detail is %s after rollover, expected full" % save.detail_of("BL"))
	_wr_expect(save.pending_detail_of("BL") == "",
		"BL pending detail is %s after rollover" % save.pending_detail_of("BL"))
	_wr_expect(save.detail_of("FL") == CompetitionDetail.DETAIL_FAST,
		"FL detail is %s after rollover, expected fast" % save.detail_of("FL"))
	_wr_expect(save.pending_detail_of("FL") == "",
		"FL pending detail is %s after rollover" % save.pending_detail_of("FL"))
	var full_ids := save.full_actives()
	_wr_expect(full_ids.size() == 2 and full_ids.has("PL") and full_ids.has("BL"),
		"Full leagues after rollover = %s, expected PL and BL only" % str(full_ids))
	_wr_expect(int(SimulationDetail.summary(save).get("pending_count", -1)) == 0,
		"pending_count after rollover is not 0")
	_check_full_order(save)
	_check_upgraded_bl(save)
	_check_downgraded_fl(save)
	_check_continental_continuity(false)
	if not failed:
		post_rollover_cycles = {}
		for cycle in ALL_CYCLES:
			post_rollover_cycles[cycle] = _cycle_pair(save, str(cycle))
		_wr_log("europe rollover into %s at %s full=%s" % [
			europe_label, save.current_date(), str(save.full_actives())])
	return _check_clean("rollover")


func _check_full_order(save: LeagueSave) -> void:
	var seen_fast := false
	for raw in save.actives:
		var cid := str(raw)
		if save.detail_of(cid) == CompetitionDetail.DETAIL_FAST:
			seen_fast = true
		elif seen_fast:
			_wr_expect(false, "Full league %s follows a Fast league after rollover" % cid)
			return


func _check_upgraded_bl(save: LeagueSave) -> void:
	var clubs := PLDatabase.rows(
		"SELECT id, formation FROM club WHERE stub = 0 AND competition_id = 'BL' ORDER BY id;")
	_wr_expect(not clubs.is_empty(), "BL has no non-stub clubs after the upgrade")
	for raw in clubs:
		var club: Dictionary = raw
		var club_id := str(club.get("id", ""))
		_wr_expect(_count("SELECT COUNT(*) AS n FROM club_finance WHERE club_id = ?;",
			[club_id]) > 0, "upgraded BL club %s has no club_finance row" % club_id)
		_wr_expect(_count("SELECT COUNT(*) AS n FROM club_academy WHERE club_id = ?;",
			[club_id]) > 0, "upgraded BL club %s has no club_academy row" % club_id)
		_wr_expect(_count("SELECT COUNT(*) AS n FROM club_seat WHERE club_id = ?;",
			[club_id]) > 0, "upgraded BL club %s has no club_seat row" % club_id)
		var missing_dev := _count(
			"SELECT COUNT(*) AS n FROM player p LEFT JOIN player_development d "
			+ "ON d.player_id = p.id WHERE p.club_id = ? AND d.player_id IS NULL"
			+ PlayerRoster.senior() + ";", [club_id])
		_wr_expect(missing_dev == 0,
			"upgraded BL club %s has %d senior player(s) without development rows" % [
				club_id, missing_dev])
		_wr_expect(_count(
			"SELECT COUNT(*) AS n FROM player_registration WHERE club_id = ? "
			+ "AND competition_id = 'BL';", [club_id]) > 0,
			"upgraded BL club %s has no player_registration rows" % club_id)
		_wr_expect(_count(
			"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND squad = 'starters';",
			[club_id]) > 0, "upgraded BL club %s seeded no starters" % club_id)
		_wr_expect(str(club.get("formation", "")) != "",
			"upgraded BL club %s has no chosen formation" % club_id)
		if failed:
			return
	_wr_expect(season.record.fixtures.unplayed("BL") > 0,
		"BL has no Season 2 league fixtures after the upgrade")
	_wr_expect(CompetitionDetail._cup_detail(save, "DFBP") == CompetitionDetail.DETAIL_FULL,
		"the German domestic cup is not Full after the BL upgrade")
	_wr_expect(LeagueCup.country_cups_enabled(save, "Germany"),
		"German domestic cups are excluded after the BL upgrade")
	_wr_expect(LeagueCupActive.ids(save).has("DFBP"),
		"the German domestic cup is not active after the BL upgrade")
	var friendly_ids := Friendlies.competition_ids()
	_wr_expect(not friendly_ids.is_empty(), "no friendly competition exists for Season 2")
	if not friendly_ids.is_empty() and not failed:
		var marks := ConstraintCommon.marks(friendly_ids.size())
		var binds: Array = []
		for raw in friendly_ids:
			binds.append(str(raw))
		binds.append("BL")
		binds.append("BL")
		var bl_friendlies := _count(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id IN (" + marks
			+ ") AND (home_club_id IN (SELECT id FROM club WHERE competition_id = ?) "
			+ "OR away_club_id IN (SELECT id FROM club WHERE competition_id = ?));", binds)
		_wr_expect(bl_friendlies > 0, "BL clubs received no Season 2 pre-season friendlies")


func _check_downgraded_fl(save: LeagueSave) -> void:
	var fl_clubs := _column("SELECT id FROM club WHERE competition_id = 'FL' ORDER BY id;")
	_wr_expect(fl_clubs.size() == pre_fl_clubs.size(),
		"FL club count changed from %d to %d across the downgrade" % [
			pre_fl_clubs.size(), fl_clubs.size()])
	for raw in pre_fl_clubs:
		var club_id := str(raw)
		_wr_expect(not PLDatabase.row("SELECT id FROM club WHERE id = ?;", [club_id]).is_empty(),
			"downgraded FL club %s disappeared" % club_id)
		if failed:
			return
	var archive_ids := _column(
		"SELECT DISTINCT club_id FROM season_archive WHERE competition_id = 'FL' "
		+ "AND season_index = 0 ORDER BY club_id;")
	_wr_expect(archive_ids == pre_fl_clubs,
		"FL Season 1 archive rows %s do not match its Season 1 clubs %s" % [
			str(archive_ids), str(pre_fl_clubs)])
	var vanished := 0
	for raw_key in pre_fl_contracts:
		var parts := str(raw_key).split("|", true, 1)
		if parts.size() < 2:
			continue
		var held := _count(
			"SELECT COUNT(*) AS n FROM player_contract WHERE player_id = ? "
			+ "AND start_date = ?;", [parts[0], parts[1]])
		if held > 0:
			continue
		if _count("SELECT COUNT(*) AS n FROM player WHERE id = ?;", [parts[0]]) > 0:
			vanished += 1
	_wr_expect(vanished == 0,
		"%d FL contract row(s) for non-retired players disappeared across the downgrade"
		% vanished)
	var fl_contracts_now := _count(
		"SELECT COUNT(*) AS n FROM player_contract WHERE club_id IN "
		+ "(SELECT id FROM club WHERE competition_id = 'FL');")
	_wr_expect(fl_contracts_now > 0, "FL clubs have no contracts after the downgrade")
	_wr_expect(season.record.fixtures.unplayed("FL") > 0,
		"FL has no Season 2 league fixtures after the downgrade")


func _check_continental_continuity(after_advance: bool) -> void:
	var save := season.save
	var uefa := LeagueUefa.active_ids(save)
	for raw in UEFA_IDS:
		var cid := str(raw)
		if not uefa.has(cid):
			continue
		_wr_expect(_continental_populated(cid) > 0,
			"UEFA %s has no Season 2 rounds or fixtures (counts=%s)" % [
				cid, str(_continental_counts(cid))])
	if boot_conmebol:
		for raw in ["LIB", "SUD", "REC"]:
			var cid := str(raw)
			_wr_expect(_continental_populated(cid) > 0,
				"CONMEBOL %s has no Season 2 entries or fixtures (counts=%s)" % [
					cid, str(_continental_counts(cid))])
	if boot_afc:
		if after_advance:
			_wr_expect(not LeagueAfcDraw.awaiting(), "the AFC draw is still pending after Season 2")
			for raw in ["ACLE", "ACL2"]:
				var cid := str(raw)
				_wr_expect(_continental_populated(cid) > 0,
					"AFC %s has no Season 2 entries or fixtures after the draw (counts=%s)" % [
						cid, str(_continental_counts(cid))])
		else:
			_wr_expect(LeagueAfcDraw.awaiting() or _continental_populated("ACLE") > 0,
				"AFC has no pending Season 2 draw or entries")


func _continental_counts(cid: String) -> Dictionary:
	return {
		"rounds": _count("SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = ?;", [cid]),
		"ties": _count("SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ?;", [cid]),
		"fixtures": _count("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ?;",
			[cid]),
		"members": _count("SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = ?;",
			[cid]),
	}


func _continental_populated(cid: String) -> int:
	var counts := _continental_counts(cid)
	var total := 0
	for key in counts:
		total += int(counts[key])
	return total


func _phase_season2() -> bool:
	phase = "season2"
	var save := season.save
	var s2_start := save.current_date()
	var steps := 0
	var stopped := false
	var pl_full_done := false
	var bl_full_done := false
	while steps < MAX_SEASON2_STEPS:
		if not _budget_ok("season2"):
			return false
		var before := save.current_date()
		var need_pl_full := not pl_full_done and _count(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL' "
			+ "AND status = 'pending' AND stage = '' AND kickoff = ?;", [before]) > 0
		var need_bl_full := not bl_full_done and _count(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'BL' "
			+ "AND status = 'pending' AND stage = '' AND kickoff = ?;", [before]) > 0
		LeagueSeasonAdvance.force_fast_fixtures = not (need_pl_full or need_bl_full)
		var step: Dictionary = season.advance()
		if need_pl_full and season.record.fixtures.played("PL") > 0:
			pl_full_done = true
		if need_bl_full and season.record.fixtures.played("BL") > 0:
			bl_full_done = true
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s (Season 2 step %d)" % [before, steps + 1])
			return false
		var pending: Array = step.get("pending", [])
		if not pending.is_empty():
			_fail("%d fixture(s) waited for a watch at %s in Season 2" % [pending.size(), before])
			return false
		var after := save.current_date()
		_wr_expect(after >= before, "clock moved backward from %s to %s" % [before, after])
		_wr_expect(SeasonHemisphere.index_of(save, "europe") == 1,
			"europe index moved to %d during Season 2 at %s" % [
				SeasonHemisphere.index_of(save, "europe"), after])
		_observe_fast_rollovers()
		if not _check_clean("season2"):
			return false
		if bool(step.get("complete", false)) or save.status() == "complete":
			_wr_expect(false, "Season 2 completed at %s before PL/BL/FL league fixtures settled" % after)
			return false
		var elapsed_days := FixtureCalendar.days_from(after) - FixtureCalendar.days_from(s2_start)
		if elapsed_days >= 30 and season.record.fixtures.played("PL") >= 1 \
				and season.record.fixtures.played("BL") >= 1 \
				and season.record.fixtures.played("FL") >= 1:
			stopped = true
			break
		_wr_expect(FixtureCalendar.days_from(after) - FixtureCalendar.days_from(before) >= 1,
			"Continue did not advance the clock past %s in Season 2" % before)
		steps += 1
		if steps % 20 == 0:
			_wr_log("season2 step %d date=%s pl=%d bl=%d fl=%d" % [
				steps, after, season.record.fixtures.played("PL"),
				season.record.fixtures.played("BL"), season.record.fixtures.played("FL")])
		if failed:
			return false
	if not stopped:
		_fail("Season 2 did not reach 30 days and PL/BL/FL league fixtures inside %d Continues"
			% MAX_SEASON2_STEPS)
		return false
	_wr_expect(FixtureCalendar.days_from(save.current_date())
		- FixtureCalendar.days_from(s2_start) >= 30,
		"Season 2 advanced fewer than 30 days from %s to %s" % [s2_start, save.current_date()])
	for raw_cycle in post_rollover_cycles.keys():
		var cycle := str(raw_cycle)
		if cycle == "australia":
			continue
		var pair := _cycle_pair(save, cycle)
		_wr_expect(pair == str(post_rollover_cycles[cycle]),
			"%s cycle changed during Season 2: %s -> %s" % [
				cycle, str(post_rollover_cycles[cycle]), pair])
	if rolled_cycles.has("australia"):
		_wr_expect(SeasonHemisphere.index_of(save, "australia") == 1,
			"australia index is %d after its Season 2 rollover" % SeasonHemisphere.index_of(save, "australia"))
	else:
		_wr_expect(_cycle_pair(save, "australia") == str(post_rollover_cycles.get("australia", "")),
			"australia cycle changed without a rollover during Season 2")
	_check_season2_execution(save)
	_check_continental_continuity(true)
	if not failed:
		_wr_log("season 2 stopped at %s after %d Continues (start=%s) pl=%d bl=%d fl=%d" % [
			save.current_date(), steps + 1, s2_start, season.record.fixtures.played("PL"),
			season.record.fixtures.played("BL"), season.record.fixtures.played("FL")])
	return _check_clean("season2_end")


func _check_season2_execution(save: LeagueSave) -> void:
	_wr_expect(season.record.fixtures.played("FL") >= 1, "FL played no Season 2 league fixture")
	_wr_expect(season.record.fixtures.played("BL") >= 1, "BL played no Season 2 league fixture")
	_wr_expect(season.record.fixtures.played("PL") >= 1, "PL played no Season 2 league fixture")
	for raw in ["PL", "BL", "FL"]:
		var cid := str(raw)
		_wr_expect(_count("SELECT COALESCE(SUM(played), 0) AS n FROM league_table "
			+ "WHERE competition_id = ?;", [cid]) > 0,
			"%s standings were not updated in Season 2" % cid)
		_wr_expect(_count("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
			+ "AND status = 'played';", [cid]) > 0,
			"%s has no played Season 2 fixture rows" % cid)
	var fl_events := _count(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id IN "
		+ "(SELECT id FROM league_fixture WHERE competition_id = 'FL');")
	var fl_goals := _count(
		"SELECT COUNT(*) AS n FROM goal_highlight WHERE fixture_id IN "
		+ "(SELECT id FROM league_fixture WHERE competition_id = 'FL');")
	_wr_expect(fl_events == 0,
		"downgraded FL (Fast) wrote %d match_event rows in Season 2, expected 0" % fl_events)
	_wr_expect(fl_goals == 0,
		"downgraded FL (Fast) wrote %d goal_highlight rows in Season 2, expected 0" % fl_goals)
	for raw in ["PL", "BL"]:
		var cid := str(raw)
		var events := _count(
			"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id IN "
			+ "(SELECT id FROM league_fixture WHERE competition_id = ?);", [cid])
		var stats := _count(
			"SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = ?;", [cid])
		_wr_expect(events > 0, "%s (Full) wrote no match_event rows in Season 2" % cid)
		_wr_expect(stats > 0, "%s (Full) wrote no league_player_stat rows in Season 2" % cid)
	if not failed:
		_wr_log("season 2 execution FL fast=0 events PL/BL full rows verified")


func _check_reload() -> bool:
	phase = "reload"
	var save := season.save
	var slug := str(save.slug)
	var before := _world_state(season)
	season.close()
	var reopened := LeagueSeason.open(slug)
	if reopened == null:
		_fail("save %s did not reopen (%s)" % [slug, str(LeagueSave.last_error)])
		return false
	season = reopened
	var after := _world_state(season)
	var save2 := season.save
	_wr_expect(save2.actives.size() == 64,
		"reloaded actives = %d, expected 64 leagues" % save2.actives.size())
	_wr_expect(save2.detail_of("PL") == CompetitionDetail.DETAIL_FULL,
		"reloaded PL detail is %s, expected full" % save2.detail_of("PL"))
	_wr_expect(save2.detail_of("BL") == CompetitionDetail.DETAIL_FULL,
		"reloaded BL detail is %s, expected full" % save2.detail_of("BL"))
	_wr_expect(save2.detail_of("FL") == CompetitionDetail.DETAIL_FAST,
		"reloaded FL detail is %s, expected fast" % save2.detail_of("FL"))
	_wr_expect(int(SimulationDetail.summary(save2).get("pending_count", -1)) == 0,
		"reloaded pending_count is not 0")
	_wr_expect(JSON.stringify(after) == JSON.stringify(before),
		"reloaded world state drifted:\nbefore=%s\nafter=%s" % [
			JSON.stringify(before), JSON.stringify(after)])
	if not failed:
		_wr_log("reloaded save %s with matching actives, detail, cycles and Season 2 tables" % slug)
	return _check_clean("reload")


func _world_state(season_obj: LeagueSeason) -> Dictionary:
	var save := season_obj.save
	var details: Array = []
	for raw in save.actives:
		var cid := str(raw)
		details.append("%s:%s" % [cid, save.detail_of(cid)])
	var tables := {}
	for cid in ["PL", "BL", "FL"]:
		tables[cid] = PLDatabase.rows(
			"SELECT club_id, played, won, drawn, lost, gf, ga, points FROM league_table "
			+ "WHERE competition_id = ? ORDER BY club_id;", [cid])
	return {
		"actives": save.actives.duplicate(),
		"details": details,
		"pending": int(SimulationDetail.summary(save).get("pending_count", -1)),
		"cycles": _cycle_pairs(save),
		"tables": tables,
	}


func _cycle_pair(save: LeagueSave, cycle: String) -> String:
	return "%d|%s" % [SeasonHemisphere.index_of(save, cycle),
		SeasonHemisphere.label(save, cycle)]


func _cycle_pairs(save: LeagueSave) -> Dictionary:
	var out := {}
	for cycle in ALL_CYCLES:
		out[cycle] = _cycle_pair(save, str(cycle))
	return out


func _check_clean(tag: String) -> bool:
	if not _budget_ok(tag):
		return false
	var breaches: Dictionary = ConstraintBreaches.breaches()
	if not breaches.is_empty():
		var first: Variant = null
		for key in breaches:
			first = breaches[key]
			break
		_fail("constraint breach during %s: %s" % [tag, str(first)])
		return false
	if not gate.unexpected().is_empty():
		if not gate_reported:
			gate.check(tag)
			gate_reported = true
		failed = true
		return false
	return not failed


func _budget_ok(tag: String) -> bool:
	var elapsed := _wr_elapsed()
	if elapsed <= WALL_BUDGET_SEC:
		return true
	_fail("wall budget %.0fs exceeded during %s (%.1fs)" % [WALL_BUDGET_SEC, tag, elapsed])
	return false


func _message_array(raw: Variant) -> Array:
	if raw is Array:
		return raw
	if not raw is String or str(raw) == "":
		return []
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed is Array else []


func _meta_array(save: LeagueSave, key: String) -> Array:
	return _message_array(save.meta.get(key, ""))


func _column(sql: String, binds: Array = []) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(sql, binds):
		var record: Dictionary = row
		for key in record.keys():
			out.append(str(record[key]))
			break
	return out


func _pairs(sql: String, binds: Array = []) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(sql, binds):
		var record: Dictionary = row
		var keys: Array = record.keys()
		keys.sort()
		var parts := PackedStringArray()
		for key in keys:
			parts.append(str(record[key]))
		out.append("|".join(parts))
	return out


func _count(sql: String, binds: Array = []) -> int:
	var row := PLDatabase.row(sql, binds)
	return int(row.get("n", 0))


func _wr_expect(ok: bool, message: String) -> void:
	if not ok:
		_fail(message)


func _fail(message: String) -> void:
	failed = true
	printerr("WORLD_ROLLOVER_E2E FAIL: %s" % message)


func _wr_elapsed() -> float:
	return float(Time.get_ticks_msec() - started) / 1000.0


func _wr_log(message: String) -> void:
	print("WORLD_ROLLOVER_E2E %s wall=%.1fs" % [message, _wr_elapsed()])


func _finish() -> void:
	if screen != null:
		screen.visible = false
		screen.set_process(false)
		if screen.is_inside_tree():
			root.remove_child(screen)
		screen.queue_free()
		screen = null
	if season != null:
		season.close()
		season = null
	LeagueSaveBoot.close()
	LeagueSeasonAdvance.force_fast_fixtures = false
	CompetitionDetail.fast_non_league = false
	var elapsed := _wr_elapsed()
	if elapsed > WALL_BUDGET_SEC:
		_fail("wall budget %.0fs exceeded on exit (%.1fs)" % [WALL_BUDGET_SEC, elapsed])
	var clean := true
	if not gate_reported:
		clean = gate.check("finished")
	else:
		clean = false
	scratch.cleanup()
	gate.detach()
	failed = failed or not clean
	print("WORLD_ROLLOVER_E2E %s wall=%.1fs seed=%d" % [
		"FAIL" if failed else "OK", elapsed, run_seed])
	quit(1 if failed else 0)
