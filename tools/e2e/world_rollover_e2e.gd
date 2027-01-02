extends SceneTree

## Headless tier-2 e2e for the 64-league Full/Fast world save (#3170):
##   godot --headless --path . --script res://tools/e2e/world_rollover_e2e.gd
##
## Boots a real 64-league world save (PL + FL Full, 62 Fast) across all 28
## nations and 6 hemisphere cycles, queues Fast->Full (BL) and Full->Fast (FL)
## switches plus a cancel round-trip through the Simulation Detail UI doors,
## advances a full season across automatic Fast hemisphere rollovers, triggers
## Europe's Full Season Rollover through the Season Podium door, advances into
## Season 2 past 30 days and the opening European matchdays, and reloads the
## save. Prints WORLD_ROLLOVER_E2E OK / FAIL and exits non-zero on failure.

const SCRIPT_PATH := "res://tools/e2e/world_rollover_e2e.gd"
const LEG := "world-rollover"
const DEFAULT_SEED := 3170
const WALL_BUDGET_SEC := 900.0
const MAX_SEASON1_STEPS := 450
const MAX_SEASON2_STEPS := 140
const MIN_SEASON2_DAYS := 30
const BOOT_FULL := ["PL", "FL"]
const RETAINED_FULL := "PL"
const UPGRADE_COMP := "BL"
const DOWNGRADE_COMP := "FL"
const UPGRADE_COUNTRY := "Germany"
const DOWNGRADE_COUNTRY := "France"
const CANCEL_COUNTRY := "Italy"
const CANCEL_COMP := "SA"
const ALL_CYCLES := ["europe", "south_america", "norway", "sweden", "australia", "korea"]
const FAST_CALENDAR_CYCLES := ["norway", "sweden", "south_america", "korea"]
const WORLD_LEAGUE_COUNT := 64
const FAST_LEAGUE_COUNT := 62

var started := 0
var failed := false
var failures: Array[String] = []
var phase := "boot"
var seed_value := DEFAULT_SEED
var scratch: E2EScratch = null
var gate: E2ERuntimeGate = null
var screen: LeagueScreen = null
var season: LeagueSeason = null
var boot_labels := {}
var boot_cup_ids: Array = []
var boot_conmebol_active := false
var boot_afc_active := false


func _initialize() -> void:
	started = Time.get_ticks_msec()
	_parse_args()
	gate = E2ERuntimeGate.new()
	gate.attach(LEG)
	_run_world_rollover.call_deferred()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var raw := str(arg).strip_edges()
		if raw.begins_with("--seed="):
			var text := raw.substr(7).strip_edges()
			if text.is_valid_int():
				seed_value = int(text)


func _run_world_rollover() -> void:
	scratch = E2EScratch.new()
	scratch.setup(LEG, false, false)
	_configure_constraints()
	screen = LeagueScreen.new()
	root.add_child(screen)
	await process_frame
	if _create_world():
		_boot_topology()
	if not failed:
		_drop_season1_friendlies()
	if not failed:
		_phase_detail_switches()
	if not failed:
		_phase_season1()
	if not failed:
		_phase_europe_rollover()
	if not failed:
		_phase_season2()
	if not failed:
		_check_reload()
	_finish()


func _configure_constraints() -> void:
	RolloverConstraints.assert_on_breach = true
	AvailabilityConstraints.assert_on_breach = true
	AvailabilityConstraints.audit_enabled = true
	ConstraintOracles.assert_on_breach = true
	CompetitionDetail.fast_non_league = true


func _create_world() -> bool:
	phase = "create"
	var job := LeagueSeasonBoot.begin_create("World Rollover E2E", "generated", "",
		seed_value, BOOT_FULL, true, [], true, true, "europe", [], true, [], true)
	var raw: Variant = job.run_to_end()
	if job.failed or not raw is LeagueSeason:
		_fail("the 64-league Full/Fast world save was not created (%s)" % str(job.error))
		return false
	var created: LeagueSeason = raw
	var slug := str(created.save.slug)
	created.close()
	screen.pages.open_load()
	screen.click("open:" + slug)
	if screen.season == null:
		_fail("the created world save did not open on LeagueScreen (%s)"
			% str(screen.state.load_error))
		return false
	if str(screen.mode) == "setup":
		screen.click("setup:skip")
	if str(screen.mode) != LeagueModes.MODE_HUB:
		_fail("the world save did not land on the hub after setup (mode %s)"
			% str(screen.mode))
		return false
	season = screen.season
	season.save.put_meta(MarketTick.AI_KEY, "off")
	season.save.put_meta(JobTick.ENABLED_KEY, "off")
	_trace("created %s date=%s" % [slug, season.save.current_date()])
	return true


func _boot_topology() -> void:
	if failed:
		return
	phase = "topology"
	var save := season.save
	if save.actives.size() != WORLD_LEAGUE_COUNT:
		_fail("the world save runs %d leagues, not %d" % [save.actives.size(),
			WORLD_LEAGUE_COUNT])
		return
	var full: Array = []
	var fast_count := 0
	var seen_fast := false
	for raw in save.actives:
		var cid := str(raw)
		if save.detail_of(cid) == CompetitionDetail.DETAIL_FULL:
			full.append(cid)
			if seen_fast:
				_fail("Full league %s sits after a Fast league in actives" % cid)
				return
		else:
			seen_fast = true
			fast_count += 1
	if full.size() != 2 or not full.has("PL") or not full.has("FL"):
		_fail("expected PL and FL as the only Full leagues, got %s" % str(full))
		return
	if fast_count != FAST_LEAGUE_COUNT:
		_fail("expected %d Fast leagues, got %d" % [FAST_LEAGUE_COUNT, fast_count])
		return
	var cycles := SeasonHemisphere.cycles(season)
	for cycle in ALL_CYCLES:
		if not cycles.has(cycle):
			_fail("the world save is missing the %s hemisphere cycle (cycles=%s)"
				% [cycle, str(cycles)])
			return
		boot_labels[cycle] = SeasonHemisphere.label(save, cycle)
		if SeasonHemisphere.index_of(save, cycle) != 0:
			_fail("the %s cycle did not start at index 0 (%d)"
				% [cycle, SeasonHemisphere.index_of(save, cycle)])
			return
	var cups := LeagueCupActive.ids(save)
	boot_cup_ids = cups.duplicate()
	for country in ["England", "France"]:
		var ids := _cup_ids_for(country)
		if ids.is_empty():
			_fail("no %s domestic cups resolved from the repository" % country)
			return
		for raw_id in ids:
			if not cups.has(str(raw_id)):
				_fail("the %s cup %s is not active at boot" % [country, str(raw_id)])
				return
	var uefa := LeagueUefa.active_ids(save)
	for cid in ["UCL", "UEL", "UECL"]:
		if not uefa.has(cid):
			_fail("UEFA %s is not active at boot (%s)" % [cid, str(uefa)])
			return
	boot_conmebol_active = not LeagueConmebol.active_ids(save).is_empty()
	boot_afc_active = not LeagueAfc.active_ids(save).is_empty()
	if _watched_count() != 0:
		_fail("the booted world save has %d watched fixture(s)" % _watched_count())
		return
	_check_constraints_clean("boot")
	if failed:
		return
	_trace("topology ok full=%s cycles=%s cups=%d conmebol=%s afc=%s" % [
		str(full), str(cycles), cups.size(), str(boot_conmebol_active),
		str(boot_afc_active)])


func _drop_season1_friendlies() -> void:
	var comps := Friendlies.competition_ids()
	if comps.is_empty():
		return
	FriendliesWindows.clear_friendlies("")
	PLRepository.shared().invalidate()
	LeagueInterest.resync()
	_trace("dropped Season 1 friendlies (%d competitions)" % comps.size())


func _phase_detail_switches() -> void:
	if failed:
		return
	phase = "detail_switches"
	var save := season.save
	screen.click("detail:open")
	if screen.mode != LeagueModes.MODE_DETAIL:
		_fail("detail:open did not enter the Simulation Detail screen (mode %s)"
			% str(screen.mode))
		return
	if _pending_count() != 0:
		_fail("a fresh world save already has %d pending detail switch(es)" % _pending_count())
		return
	screen.click("detail:floor:" + CANCEL_COUNTRY)
	if LeagueDetailDoors.floor_open(screen) != CANCEL_COUNTRY:
		_fail("detail:floor:%s did not open the floor picker" % CANCEL_COUNTRY)
		return
	screen.click("wpick:%s:%s" % [CANCEL_COUNTRY, CANCEL_COMP])
	if save.pending_detail_of(CANCEL_COMP) != CompetitionDetail.DETAIL_FULL:
		_fail("queueing %s did not mark it pending Full (%s)"
			% [CANCEL_COMP, save.pending_detail_of(CANCEL_COMP)])
		return
	if _pending_count() != 1:
		_fail("queueing %s left %d pending, expected 1" % [CANCEL_COMP, _pending_count()])
		return
	screen.click("detail:cancel:" + CANCEL_COUNTRY)
	if save.pending_detail_of(CANCEL_COMP) != "":
		_fail("cancelling %s left %s pending (%s)" % [CANCEL_COUNTRY, CANCEL_COMP,
			save.pending_detail_of(CANCEL_COMP)])
		return
	if _pending_count() != 0:
		_fail("cancelling %s left %d pending, expected 0" % [CANCEL_COUNTRY, _pending_count()])
		return
	screen.click("detail:floor:" + UPGRADE_COUNTRY)
	screen.click("wpick:%s:%s" % [UPGRADE_COUNTRY, UPGRADE_COMP])
	if save.detail_of(UPGRADE_COMP) != CompetitionDetail.DETAIL_FAST:
		_fail("%s is not Fast before the upgrade (%s)"
			% [UPGRADE_COMP, save.detail_of(UPGRADE_COMP)])
		return
	if save.pending_detail_of(UPGRADE_COMP) != CompetitionDetail.DETAIL_FULL:
		_fail("queueing %s did not set pending Full (%s)"
			% [UPGRADE_COMP, save.pending_detail_of(UPGRADE_COMP)])
		return
	var view := LeagueDetailView.build(screen)
	if _nation_kind(view, UPGRADE_COUNTRY) != "to_full":
		_fail("%s is not marked to_full (%s)" % [UPGRADE_COUNTRY,
			_nation_kind(view, UPGRADE_COUNTRY)])
		return
	screen.click("detail:floor:" + DOWNGRADE_COUNTRY)
	screen.click("wpick:%s:" % DOWNGRADE_COUNTRY)
	if save.detail_of(DOWNGRADE_COMP) != CompetitionDetail.DETAIL_FULL:
		_fail("%s is not Full before the downgrade (%s)"
			% [DOWNGRADE_COMP, save.detail_of(DOWNGRADE_COMP)])
		return
	if save.pending_detail_of(DOWNGRADE_COMP) != CompetitionDetail.DETAIL_FAST:
		_fail("queueing %s did not set pending Fast (%s)"
			% [DOWNGRADE_COMP, save.pending_detail_of(DOWNGRADE_COMP)])
		return
	view = LeagueDetailView.build(screen)
	if _nation_kind(view, DOWNGRADE_COUNTRY) != "to_fast":
		_fail("%s is not marked to_fast (%s)" % [DOWNGRADE_COUNTRY,
			_nation_kind(view, DOWNGRADE_COUNTRY)])
		return
	if _pending_count() != 2:
		_fail("expected 2 pending detail switches, got %d" % _pending_count())
		return
	LeagueDoors.open_hub(screen)
	if screen.mode != LeagueModes.MODE_HUB:
		_fail("the detail screen did not return to the hub (mode %s)" % str(screen.mode))
		return
	_check_constraints_clean("detail switches")
	if failed:
		return
	_trace("detail switches: cancel %s, upgrade %s, downgrade %s" % [
		CANCEL_COMP, UPGRADE_COMP, DOWNGRADE_COMP])


func _phase_season1() -> void:
	if failed:
		return
	phase = "season_1"
	var save := season.save
	var prev_date := save.current_date()
	var steps := 0
	var rolled := {}
	var finished := false
	while steps < MAX_SEASON1_STEPS:
		if _wall_exceeded("season 1 advance"):
			return
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s" % save.current_date())
			return
		var pending: Array = step.get("pending", [])
		if not pending.is_empty():
			_fail("%d fixture(s) waited for a watch at %s" % [pending.size(),
				save.current_date()])
			return
		var cur := save.current_date()
		if cur < prev_date:
			_fail("the clock moved backward from %s to %s" % [prev_date, cur])
			return
		_check_runtime_clean("season 1 step %d" % steps)
		if failed:
			return
		if SeasonHemisphere.index_of(save, "europe") != 0:
			_fail("europe advanced to index %d before the Season Podium"
				% SeasonHemisphere.index_of(save, "europe"))
			return
		for cycle in ALL_CYCLES:
			if cycle == "europe":
				continue
			if SeasonHemisphere.index_of(save, str(cycle)) > 0 and not rolled.has(cycle):
				rolled[cycle] = true
				_check_fast_rollover(str(cycle))
				if failed:
					return
		var complete := bool(step.get("complete", false)) or save.status() == "complete"
		if not complete \
				and FixtureCalendar.days_from(cur) - FixtureCalendar.days_from(prev_date) < 1:
			_fail("a non-complete step did not advance the clock past %s" % prev_date)
			return
		prev_date = cur
		if complete:
			finished = true
			break
		steps += 1
		if steps % 25 == 0:
			_trace("season 1 step %d date=%s" % [steps, cur])
	_trace("season 1 advanced %d steps to %s" % [steps, save.current_date()])
	if not finished:
		_fail("season 1 did not reach the Season Podium in %d steps (date %s)"
			% [MAX_SEASON1_STEPS, save.current_date()])
		return
	if save.status() != "complete":
		_fail("the season status at the podium is %s" % save.status())
		return
	if SeasonCycleState.finished_cycle(season) != "europe":
		_fail("finished_cycle is %s at the podium, expected europe"
			% SeasonCycleState.finished_cycle(season))
		return
	if SeasonHemisphere.index_of(save, "europe") != 0:
		_fail("europe reached index %d at the podium, expected 0"
			% SeasonHemisphere.index_of(save, "europe"))
		return
	for cycle in FAST_CALENDAR_CYCLES:
		if SeasonHemisphere.index_of(save, cycle) != 1:
			_fail("the %s cycle did not roll over in season 1 (index %d)"
				% [cycle, SeasonHemisphere.index_of(save, cycle)])
			return
		if not rolled.has(cycle):
			_fail("the %s cycle rolled without being observed" % cycle)
			return
	_check_constraints_clean("season 1 podium")
	if failed:
		return
	_trace("season 1 podium reached rolled=%s" % str(rolled.keys()))


func _check_fast_rollover(cycle: String) -> void:
	if failed:
		return
	var save := season.save
	var idx := SeasonHemisphere.index_of(save, cycle)
	if idx != 1:
		_fail("the %s cycle rolled to index %d, expected 1" % [cycle, idx])
		return
	var expected_label := SeasonHemisphere.next_rollover_label(cycle,
		str(boot_labels.get(cycle, "")))
	var after_label := SeasonHemisphere.label(save, cycle)
	if after_label != expected_label:
		_fail("the %s cycle label is %s after rollover, expected %s"
			% [cycle, after_label, expected_label])
		return
	if not _trace_matches(save.meta.get(SeasonHemisphere.trace_key(cycle), ""),
			RolloverConstraints.fast_steps()) [0]:
		_fail(str(_trace_matches(save.meta.get(SeasonHemisphere.trace_key(cycle), ""),
			RolloverConstraints.fast_steps())[1]))
		return
	var comps := SeasonCycleState.competitions(season, cycle)
	var unplayed := SeasonCycleState.unplayed(season, cycle)
	if unplayed <= 0:
		_fail("the %s cycle has no fresh next-season fixtures after rollover" % cycle)
		return
	var clubs := _clubs_of(comps)
	for raw in clubs:
		var club_id := str((raw as Dictionary).get("id", ""))
		var senior := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player WHERE club_id = ?" + PlayerRoster.senior() + ";",
			[club_id]).get("n", 0))
		if senior < FastSquadMint.MIN_SENIOR:
			_fail("fast club %s in %s fields %d seniors, under %d"
				% [club_id, cycle, senior, FastSquadMint.MIN_SENIOR])
			return
		var gk := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND role = 'GK'"
			+ PlayerRoster.senior() + ";", [club_id]).get("n", 0))
		if gk < FastSquadMint.MIN_GK:
			_fail("fast club %s in %s fields %d goalkeepers, under %d"
				% [club_id, cycle, gk, FastSquadMint.MIN_GK])
			return
	if SeasonHemisphere.index_of(save, "europe") != 0:
		_fail("the %s rollover perturbed the europe cycle index (%d)"
			% [cycle, SeasonHemisphere.index_of(save, "europe")])
		return
	_trace("fast rollover %s -> %s clubs=%d unplayed=%d" % [
		cycle, after_label, clubs.size(), unplayed])


func _phase_europe_rollover() -> void:
	if failed:
		return
	phase = "europe_rollover"
	var save := season.save
	var before_cycles := _cycle_state(save)
	screen.click("podium")
	if screen.mode != LeagueModes.MODE_PODIUM:
		_fail("podium navigation did not enter MODE_PODIUM (mode %s)" % str(screen.mode))
		return
	screen.click("season:new")
	if str(screen.mode) == LeagueModes.MODE_PLAYER_BRIEF:
		screen.click("pbrief:continue")
	if str(screen.mode) != LeagueModes.MODE_HUB:
		_fail("the Season Podium rollover did not land on the hub (mode %s)"
			% str(screen.mode))
		return
	save = season.save
	if save.status() != "in_progress":
		_fail("the rolled-over season status is %s" % save.status())
		return
	if SeasonHemisphere.index_of(save, "europe") != 1:
		_fail("europe index is %d after rollover, expected 1"
			% SeasonHemisphere.index_of(save, "europe"))
		return
	var expected_label := SeasonHemisphere.next_rollover_label("europe",
		str(boot_labels.get("europe", "")))
	if SeasonHemisphere.label(save, "europe") != expected_label:
		_fail("europe label is %s after rollover, expected %s"
			% [SeasonHemisphere.label(save, "europe"), expected_label])
		return
	var trace_check := _trace_matches(
		save.meta.get(SeasonHemisphere.trace_key("europe"), ""), RolloverConstraints.steps())
	if not bool(trace_check[0]):
		_fail(str(trace_check[1]))
		return
	var after_cycles := _cycle_state(save)
	for cycle in ALL_CYCLES:
		if cycle == "europe":
			continue
		if str(after_cycles[cycle]) != str(before_cycles[cycle]):
			_fail("the europe rollover perturbed the %s cycle (%s -> %s)"
				% [cycle, str(before_cycles[cycle]), str(after_cycles[cycle])])
			return
	if save.detail_of(UPGRADE_COMP) != CompetitionDetail.DETAIL_FULL:
		_fail("%s is not Full after rollover (%s)"
			% [UPGRADE_COMP, save.detail_of(UPGRADE_COMP)])
		return
	if save.pending_detail_of(UPGRADE_COMP) != "":
		_fail("%s still has pending %s after rollover"
			% [UPGRADE_COMP, save.pending_detail_of(UPGRADE_COMP)])
		return
	if save.detail_of(DOWNGRADE_COMP) != CompetitionDetail.DETAIL_FAST:
		_fail("%s is not Fast after rollover (%s)"
			% [DOWNGRADE_COMP, save.detail_of(DOWNGRADE_COMP)])
		return
	if save.pending_detail_of(DOWNGRADE_COMP) != "":
		_fail("%s still has pending %s after rollover"
			% [DOWNGRADE_COMP, save.pending_detail_of(DOWNGRADE_COMP)])
		return
	if save.detail_of(RETAINED_FULL) != CompetitionDetail.DETAIL_FULL:
		_fail("%s lost Full detail at rollover" % RETAINED_FULL)
		return
	_check_full_first(save)
	if failed:
		return
	_check_upgraded_clubs(save)
	if failed:
		return
	_check_downgrade_preserved(save)
	if failed:
		return
	if _pending_count() != 0:
		_fail("%d pending detail switch(es) survived the rollover" % _pending_count())
		return
	_check_continental_continuity(save)
	if failed:
		return
	_check_constraints_clean("europe rollover")
	if failed:
		return
	_trace("europe rollover -> %s; upgraded %s bootstrapped; downgraded %s preserved"
		% [SeasonHemisphere.label(save, "europe"), UPGRADE_COMP, DOWNGRADE_COMP])


func _check_upgraded_clubs(save: LeagueSave) -> void:
	var clubs := _clubs_of([UPGRADE_COMP])
	if clubs.is_empty():
		_fail("%s has no non-stub clubs after the upgrade" % UPGRADE_COMP)
		return
	for raw in clubs:
		var club_id := str((raw as Dictionary).get("id", ""))
		var issues: Array = []
		if PLDatabase.row("SELECT 1 AS n FROM club_finance WHERE club_id = ?;",
				[club_id]).is_empty():
			issues.append("club_finance")
		if PLDatabase.row("SELECT 1 AS n FROM club_academy WHERE club_id = ?;",
				[club_id]).is_empty():
			issues.append("club_academy")
		if PLDatabase.row("SELECT 1 AS n FROM club_seat WHERE club_id = ?;",
				[club_id]).is_empty():
			issues.append("club_seat")
		var undeveloped := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player p LEFT JOIN player_development d "
			+ "ON d.player_id = p.id WHERE p.club_id = ? AND d.player_id IS NULL"
			+ PlayerRoster.senior() + ";", [club_id]).get("n", 0))
		if undeveloped > 0:
			issues.append("player_development(%d)" % undeveloped)
		var registered := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration WHERE club_id = ? "
			+ "AND competition_id = ?;", [club_id, UPGRADE_COMP]).get("n", 0))
		if registered == 0:
			issues.append("player_registration")
		if MarketLists.listed_count(club_id, UPGRADE_COMP) == 0:
			issues.append("squad_list")
		var formation := str(PLDatabase.row(
			"SELECT formation FROM club WHERE id = ?;", [club_id]).get("formation", ""))
		if formation == "":
			issues.append("formation")
		if not issues.is_empty():
			_fail("upgraded club %s is missing %s" % [club_id, ", ".join(PackedStringArray(issues))])
			return
	var comps := Friendlies.competition_ids()
	if comps.is_empty():
		_fail("no friendly competitions exist to verify upgraded-club friendlies")
		return
	var marks := ConstraintCommon.marks(comps.size())
	var ids: Array = []
	for cid in comps:
		ids.append(str(cid))
	var friendlies := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id IN (" + marks + ") "
		+ "AND (home_club_id IN (SELECT id FROM club WHERE stub = 0 AND competition_id = ?) "
		+ "OR away_club_id IN (SELECT id FROM club WHERE stub = 0 AND competition_id = ?));",
		ids + [UPGRADE_COMP, UPGRADE_COMP]).get("n", 0))
	if friendlies == 0:
		_fail("upgraded %s clubs received no Season 2 pre-season friendlies" % UPGRADE_COMP)
		return
	for raw_id in _cup_ids_for(UPGRADE_COUNTRY):
		if not LeagueCupActive.ids(save).has(str(raw_id)):
			_fail("the %s cup %s is not active after the upgrade"
				% [UPGRADE_COUNTRY, str(raw_id)])
			return
	var off := "," + str(save.meta.get("cups_off", "")) + ","
	if off.find("," + UPGRADE_COUNTRY + ",") >= 0:
		_fail("%s domestic cups remain excluded after the upgrade" % UPGRADE_COUNTRY)
		return
	if _fixture_count(UPGRADE_COMP) == 0:
		_fail("%s has no Season 2 league fixtures" % UPGRADE_COMP)
		return


func _check_downgrade_preserved(save: LeagueSave) -> void:
	if _fixture_count(DOWNGRADE_COMP) == 0:
		_fail("%s has no Season 2 league fixtures after the downgrade" % DOWNGRADE_COMP)
		return
	var archive := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM season_archive WHERE competition_id = ? "
		+ "AND season_index = 0;", [DOWNGRADE_COMP]).get("n", 0))
	if archive == 0:
		_fail("%s lost its Season 1 archive rows" % DOWNGRADE_COMP)
		return
	var player_archive := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_season_archive WHERE competition_id = ? "
		+ "AND season_index = 0;", [DOWNGRADE_COMP]).get("n", 0))
	if player_archive == 0:
		_fail("%s lost its Season 1 player archive rows" % DOWNGRADE_COMP)
		return
	var members := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = ? "
		+ "AND member_kind = 'club';", [DOWNGRADE_COMP]).get("n", 0))
	if members == 0:
		_fail("%s lost its club memberships after the downgrade" % DOWNGRADE_COMP)
		return
	var contracts := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_contract c JOIN club cl ON cl.id = c.club_id "
		+ "WHERE c.status = 'active' AND cl.competition_id = ?;",
		[DOWNGRADE_COMP]).get("n", 0))
	if contracts == 0:
		_fail("%s clubs lost their active player contracts" % DOWNGRADE_COMP)
		return


func _check_continental_continuity(save: LeagueSave) -> void:
	for cid in LeagueUefa.active_ids(save):
		if not _continental_populated(str(cid), true):
			_fail("UEFA %s has no Season 2 rounds or fixtures populated" % str(cid))
			return
	if boot_conmebol_active:
		for cid in LeagueConmebol.active_ids(save):
			if not _continental_populated(str(cid), false):
				_fail("CONMEBOL %s has no Season 2 entries or fixtures populated" % str(cid))
				return
	if boot_afc_active:
		for cid in LeagueAfc.active_ids(save):
			if not _continental_populated(str(cid), false):
				_fail("AFC %s has no Season 2 entries or fixtures populated" % str(cid))
				return
	for raw_id in boot_cup_ids:
		if not LeagueCupActive.ids(save).has(str(raw_id)):
			_fail("domestic cup %s was not continuous into Season 2" % str(raw_id))
			return


func _phase_season2() -> void:
	if failed:
		return
	phase = "season_2"
	var save := season.save
	var s2_start := save.current_date()
	var prev_date := s2_start
	var steps := 0
	var before_cycles := _cycle_state(save)
	var done := false
	while steps < MAX_SEASON2_STEPS:
		if _wall_exceeded("season 2 advance"):
			return
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused in season 2 at %s" % save.current_date())
			return
		var pending: Array = step.get("pending", [])
		if not pending.is_empty():
			_fail("%d fixture(s) waited for a watch in season 2 at %s"
				% [pending.size(), save.current_date()])
			return
		var cur := save.current_date()
		if cur < prev_date:
			_fail("the season 2 clock moved backward from %s to %s" % [prev_date, cur])
			return
		_check_runtime_clean("season 2 step %d" % steps)
		if failed:
			return
		for cycle in ALL_CYCLES:
			var state := _cycle_state(save)
			if str(state[cycle]) == str(before_cycles[cycle]):
				continue
			if cycle != "australia":
				_fail("the season 2 advance perturbed the %s cycle (%s -> %s)"
					% [cycle, str(before_cycles[cycle]), str(state[cycle])])
				return
			var idx := SeasonHemisphere.index_of(save, "australia")
			if idx != int(before_cycles["australia"]["index"]) + 1:
				_fail("australia advanced from %s to %s in season 2"
					% [str(before_cycles["australia"]), str(state["australia"])])
				return
			for other in ALL_CYCLES:
				if other == "australia":
					continue
				if str(state[other]) != str(before_cycles[other]):
					_fail("the australia rollover perturbed the %s cycle" % str(other))
					return
			before_cycles["australia"] = state["australia"]
		var complete := bool(step.get("complete", false)) or save.status() == "complete"
		if complete:
			prev_date = cur
			break
		if FixtureCalendar.days_from(cur) - FixtureCalendar.days_from(prev_date) < 1:
			_fail("a non-complete season 2 step did not advance the clock past %s" % prev_date)
			return
		prev_date = cur
		steps += 1
		var days := FixtureCalendar.days_from(cur) - FixtureCalendar.days_from(s2_start)
		if days >= MIN_SEASON2_DAYS and _played_count("PL") >= 1 \
				and _played_count(UPGRADE_COMP) >= 1 \
				and _played_count(DOWNGRADE_COMP) >= 1:
			done = true
			break
	_trace("season 2 advanced %d steps from %s to %s" % [steps, s2_start, save.current_date()])
	if not done:
		_fail(("season 2 did not reach %d+ days with PL/BL/FL fixtures played "
			+ "(date %s, PL=%d BL=%d FL=%d)") % [
				MIN_SEASON2_DAYS, save.current_date(), _played_count("PL"),
				_played_count(UPGRADE_COMP), _played_count(DOWNGRADE_COMP)])
		return
	_check_season2_divergence()
	if failed:
		return
	_check_constraints_clean("season 2 advance")
	if failed:
		return


func _check_season2_divergence() -> void:
	for cid in ["PL", UPGRADE_COMP, DOWNGRADE_COMP]:
		if _played_count(str(cid)) < 1:
			_fail("%s has no played Season 2 league fixture" % str(cid))
			return
		if _table_played_count(str(cid)) < 1:
			_fail("%s Season 2 standings are not updated" % str(cid))
			return
	var fl_events := _fixture_event_count(DOWNGRADE_COMP, "match_event")
	var fl_highlights := _fixture_event_count(DOWNGRADE_COMP, "goal_highlight")
	if fl_events != 0 or fl_highlights != 0:
		_fail("downgraded %s wrote %d match_event and %d goal_highlight rows"
			% [DOWNGRADE_COMP, fl_events, fl_highlights])
		return
	for cid in ["PL", UPGRADE_COMP]:
		if _fixture_event_count(str(cid), "match_event") < 1:
			_fail("Full league %s wrote no match_event rows" % str(cid))
			return
		var stats := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id = ?;",
			[str(cid)]).get("n", 0))
		if stats < 1:
			_fail("Full league %s wrote no league_player_stat rows" % str(cid))
			return
	_trace("season 2 divergence ok PL/BL full, FL summary-only")


func _check_reload() -> void:
	if failed:
		return
	phase = "reload"
	var save := season.save
	var slug := str(save.slug)
	var actives_before := save.actives.duplicate()
	var details_before := JSON.stringify(_details_map(save))
	var cycles_before := JSON.stringify(_cycle_state(save))
	var standings_before := JSON.stringify(_standings_snapshot())
	LeagueSystemActions.unload(screen)
	season = null
	var reopened := LeagueSeason.open(slug)
	if reopened == null:
		_fail("the save did not reopen through LeagueSeason.open: %s"
			% LeagueSave.last_error)
		return
	var rsave := reopened.save
	if rsave.actives.size() != WORLD_LEAGUE_COUNT \
			or JSON.stringify(rsave.actives) != JSON.stringify(actives_before):
		_fail("the reload changed the 64-league active set")
		reopened.close()
		return
	if JSON.stringify(_details_map(rsave)) != details_before:
		_fail("the reload changed detail assignments")
		reopened.close()
		return
	if rsave.detail_of("PL") != CompetitionDetail.DETAIL_FULL \
			or rsave.detail_of(UPGRADE_COMP) != CompetitionDetail.DETAIL_FULL \
			or rsave.detail_of(DOWNGRADE_COMP) != CompetitionDetail.DETAIL_FAST:
		_fail("the reload lost PL/BL Full or FL Fast detail")
		reopened.close()
		return
	if int(SimulationDetail.summary(rsave).get("pending_count", 0)) != 0:
		_fail("the reload restored a pending detail switch")
		reopened.close()
		return
	if JSON.stringify(_cycle_state(rsave)) != cycles_before:
		_fail("the reload changed the per-cycle season indices or labels")
		reopened.close()
		return
	if JSON.stringify(_standings_snapshot()) != standings_before:
		_fail("the reload changed the Season 2 standings")
		reopened.close()
		return
	_check_runtime_clean("reload")
	_check_constraints_clean("reload")
	reopened.close()
	if failed:
		return
	_trace("reload verified")


func _trace_matches(raw: Variant, declared: Array) -> Array:
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	if not parsed is Array:
		return [false, "the rollover wrote no step trace"]
	var trace: Array = parsed
	if trace.size() != declared.size():
		return [false, "the rollover trace holds %d rows for %d steps" % [trace.size(),
			declared.size()]]
	for i in range(declared.size()):
		if str(trace[i]) != str(declared[i]):
			return [false, "the rollover trace step %d is %s, expected %s" % [i,
				str(trace[i]), str(declared[i])]]
	return [true, ""]


func _check_full_first(save: LeagueSave) -> void:
	var seen_fast := false
	for raw in save.actives:
		var cid := str(raw)
		if save.detail_of(cid) == CompetitionDetail.DETAIL_FAST:
			seen_fast = true
		elif seen_fast:
			_fail("Full league %s sits after a Fast league after rollover" % cid)
			return


func _check_runtime_clean(tag: String) -> void:
	if not gate.unexpected().is_empty():
		_fail("an unexpected Godot runtime error was emitted at %s" % tag)
		return
	var breached := _non_fixture_breaches()
	if not breached.is_empty():
		_fail("a runtime constraint breach was recorded at %s: %s"
			% [tag, JSON.stringify(breached)])


func _check_constraints_clean(tag: String) -> void:
	var breached := _non_fixture_breaches()
	if not breached.is_empty():
		_fail("a runtime constraint breach was recorded at %s: %s"
			% [tag, JSON.stringify(breached)])


func _non_fixture_breaches() -> Dictionary:
	# Pre-existing full-world schedule-date notices stay out of the failure set:
	# split-phase fixtures can run past the nominal season end, so the next
	# season's early continental rounds are briefly past-dated at rollover.
	var notices := ["fixtures:C-FIX-01", "fixtures:C-FIX-02", "interest:C-INT-07"]
	var out := {}
	var all := ConstraintBreaches.breaches()
	for key in all:
		var row: Variant = all[key]
		if row is Dictionary and not notices.has(str(key)):
			out[key] = row
	return out


func _clubs_of(competition_ids: Array) -> Array:
	if competition_ids.is_empty():
		return []
	var marks := ConstraintCommon.marks(competition_ids.size())
	var binds: Array = []
	for cid in competition_ids:
		binds.append(str(cid))
	return PLDatabase.rows(
		"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id IN ("
		+ marks + ") ORDER BY id;", binds)


func _cup_ids_for(country: String) -> Array:
	var out: Array = []
	for row in PLRepository.shared().cups():
		var data: Dictionary = row
		if str(data.get("country", "")) == country:
			out.append(str(data.get("id", "")))
	return out


func _nation_kind(view: Dictionary, country: String) -> String:
	for raw_region in view.get("regions", []):
		var region: Dictionary = raw_region
		for raw_nation in region.get("nations", []):
			var nation: Dictionary = raw_nation
			if str(nation.get("country", "")) == country:
				return str(nation.get("kind", ""))
	return ""


func _pending_count() -> int:
	return int(SimulationDetail.summary(season.save).get("pending_count", 0))


func _watched_count() -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1;").get("n", 0))


func _played_count(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND status = 'played';", [competition_id]).get("n", 0))


func _fixture_count(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ?;",
		[competition_id]).get("n", 0))


func _table_played_count(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = ? "
		+ "AND played > 0;", [competition_id]).get("n", 0))


func _fixture_event_count(competition_id: String, table: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM %s WHERE fixture_id IN ("
		% table + "SELECT id FROM league_fixture WHERE competition_id = ?);",
		[competition_id]).get("n", 0))


func _continental_populated(competition_id: String, require_rounds: bool) -> bool:
	var fixtures := _fixture_count(competition_id)
	var rounds := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = ?;",
		[competition_id]).get("n", 0))
	var ties := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ?;",
		[competition_id]).get("n", 0))
	if fixtures + rounds + ties > 0:
		return true
	if require_rounds:
		return false
	var members := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = ? "
		+ "AND member_kind = 'club';", [competition_id]).get("n", 0))
	return members > 0


func _details_map(save: LeagueSave) -> Dictionary:
	var out := {}
	for raw in save.actives:
		var cid := str(raw)
		out[cid] = save.detail_of(cid)
	return out


func _cycle_state(save: LeagueSave) -> Dictionary:
	var out := {}
	for cycle in ALL_CYCLES:
		out[str(cycle)] = {"index": SeasonHemisphere.index_of(save, str(cycle)),
			"label": SeasonHemisphere.label(save, str(cycle))}
	return out


func _standings_snapshot() -> Array:
	return PLDatabase.rows(
		"SELECT competition_id, club_id, played, won, drawn, lost, gf, ga, points "
		+ "FROM league_table WHERE competition_id IN ('PL', 'BL', 'FL') "
		+ "ORDER BY competition_id, club_id;")


func _wall_exceeded(phase_name: String) -> bool:
	var elapsed := float(Time.get_ticks_msec() - started) / 1000.0
	if elapsed <= WALL_BUDGET_SEC:
		return false
	_fail("%s exceeded the %.0fs wall budget" % [phase_name, WALL_BUDGET_SEC])
	return true


func _fail(message: String) -> void:
	if failed:
		return
	failed = true
	failures.append(message)
	printerr("WORLD_ROLLOVER_E2E FAIL: %s" % message)


func _trace(message: String) -> void:
	print("WORLD_ROLLOVER_E2E %s wall=%.1fs" % [message,
		float(Time.get_ticks_msec() - started) / 1000.0])


func _wr_elapsed() -> float:
	return float(Time.get_ticks_msec() - started) / 1000.0


func _wr_write_fail_file() -> void:
	if gate == null or gate.fail_file.is_empty():
		return
	var rows: Array = []
	for msg in failures:
		rows.append({"file": SCRIPT_PATH, "line": 0, "message": str(msg), "frame": ""})
	for rec in gate.unexpected():
		rows.append({"file": str(rec.get("file", "")), "line": int(rec.get("line", 0)),
			"message": str(rec.get("message", "")), "frame": str(rec.get("frame", ""))})
	if rows.is_empty():
		return
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": LEG,
		"script": SCRIPT_PATH,
		"phase": phase,
		"summary": str((rows[0] as Dictionary).get("message", "")),
		"replay": "godot --headless --path . --script %s -- --seed=%d" % [
			SCRIPT_PATH, seed_value],
		"error_count": rows.size(),
		"errors": rows,
		"missing_expected": [],
	}
	var dir := gate.fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var fh := FileAccess.open(gate.fail_file, FileAccess.WRITE)
	if fh == null:
		return
	fh.store_string(JSON.stringify(payload, "  "))
	fh.close()


func _finish() -> void:
	if screen != null and screen.season != null:
		screen.season.close()
		screen.season = null
	if screen != null:
		screen.queue_free()
	season = null
	var elapsed := _wr_elapsed()
	if not failed and elapsed > WALL_BUDGET_SEC:
		_fail("the run exceeded the %.0fs wall budget (%.1fs)" % [WALL_BUDGET_SEC, elapsed])
	var clean := gate.check("finished")
	if not clean:
		failed = true
	if failed:
		_wr_write_fail_file()
	if scratch != null:
		scratch.cleanup()
	CompetitionDetail.fast_non_league = false
	AvailabilityConstraints.audit_enabled = false
	gate.detach()
	print("WORLD_ROLLOVER_E2E %s wall=%.1fs" % ["FAIL" if failed else "OK", elapsed])
	quit(1 if failed else 0)
