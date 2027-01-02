extends SceneTree

## Tier-2 headless E2E for watched-match round trips through the real main scene (#3169).
## Five phases: Pre-Match Back/Skip, watched league match round trip + report + replay,
## mid-match Leave Watch resume/background finish, and a watched FA Cup Extra Time +
## penalties tie into the bracket. Run:
##   godot --headless --path . --script res://tools/e2e/watched_match_e2e.gd

const LEG := "watched-match"
const SCRIPT_PATH := "res://tools/e2e/watched_match_e2e.gd"
const MAIN_SCENE := "res://scenes/main.tscn"
const SEED := 3169
const WALL_BUDGET_SEC := 900.0
const KICK_PHASE_SEED := 3169
const KICK_RNG_OFFSET := 4146
const LEAGUE_MATCH_SEED := 30051
const LEAGUE3_MATCH_SEED := 31003
const LEAGUE4_MATCH_SEED := 31004
const KO_MATCH_SEED := 30001
const KO_FIXTURE_ID := "cup-FAC-R1-05-1"
const KO_HOME := "ENG-SOL1"
const KO_AWAY := "ENG-MNF1"
const PLAN_FIXTURES := [
	"gw01-ENG-BHA1-ENG-BRE1",
	"gw01-ENG-CHE1-ENG-ARS1",
	"gw01-ENG-FUL1-ENG-CRY1",
	"gw01-ENG-NEW1-ENG-MUN1",
]
const FAC_DATE := "2026-11-07"

var gate: E2ERuntimeGate = null
var scratch: E2EScratch = null
var scene: Node2D = null
var league = null
var screen = null
var season: LeagueSeason = null
var started_msec := 0
var closed := false
var failed := false
var phase := "boot"
var run_seed := SEED
var save_seed_label := ""
var drive_seen: Dictionary = {}
var fixture_ids: Array = []
var league_score: Array = []
var ko_score: Array = []

func _initialize() -> void:
	started_msec = Time.get_ticks_msec()
	_watched_run.call_deferred()

func _watched_run() -> void:
	run_seed = int(_arg("seed", str(SEED)))
	gate = E2ERuntimeGate.new()
	gate.attach(LEG)
	scratch = E2EScratch.new()
	scratch.setup(LEG)
	seed(run_seed)
	if not await _wm_boot_scene():
		return
	if not await _open_lean_save():
		return
	if not await _phase1_prematch():
		return
	if not await _phase2_league_roundtrip():
		return
	if not await _phase3_goal_replay():
		return
	if not await _phase4_leave_watch():
		return
	if not await _phase5_knockout():
		return
	_finish()

func _arg(name: String, fallback: String) -> String:
	var prefix := "--" + name + "="
	for raw in OS.get_cmdline_user_args():
		var text := str(raw)
		if text.begins_with(prefix):
			return text.substr(prefix.length())
	return fallback

func _wm_elapsed() -> float:
	return float(Time.get_ticks_msec() - started_msec) / 1000.0

func _await_frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _hud_shown() -> bool:
	return scene != null and scene.hud_layer != null and bool(scene.hud_layer.visible)

func _require(ok: bool, message: String) -> bool:
	if ok:
		return true
	_fail(message)
	return false

func _fail(message: String, check_runtime := true) -> void:
	if failed:
		return
	failed = true
	var text := "[%s] %s" % [phase, message]
	printerr("WATCHED_MATCH FAIL %s" % text)
	printerr("WATCHED_MATCH replay: godot --headless --path . --script %s" % SCRIPT_PATH)
	printerr("WATCHED_MATCH elapsed=%.1fs" % _wm_elapsed())
	var wrote := false
	if check_runtime and gate != null and gate.is_attached():
		wrote = not gate.check(phase)
	if not wrote:
		_wm_write_fail_file(text)
	_wm_shutdown(1)

func _wm_write_fail_file(text: String) -> void:
	if gate == null or gate.fail_file.is_empty():
		return
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": LEG,
		"script": SCRIPT_PATH,
		"phase": phase,
		"summary": text,
		"replay": "godot --headless --path . --script %s" % SCRIPT_PATH,
		"error_count": 1,
		"errors": [{"file": SCRIPT_PATH, "line": 0, "message": text, "frame": ""}],
		"missing_expected": [],
	}
	var dir := gate.fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var handle := FileAccess.open(gate.fail_file, FileAccess.WRITE)
	if handle == null:
		return
	handle.store_string(JSON.stringify(payload, "  "))
	handle.close()

func _wm_check_gate(phase_name: String) -> bool:
	if gate == null:
		return true
	if gate.check(phase_name):
		return true
	_fail("runtime gate reported an unexpected error in %s" % phase_name, false)
	return false

func _wm_shutdown(code: int) -> void:
	if closed:
		return
	closed = true
	if gate != null:
		gate.detach()
	if season != null:
		LeagueSave.close()
		season = null
	if scene != null:
		scene.queue_free()
		scene = null
	if scratch != null:
		scratch.cleanup()
	quit(code)

func _finish() -> void:
	phase = "finish"
	if not _require(_wm_elapsed() <= WALL_BUDGET_SEC, "wall budget %.1fs exceeded %.1fs" % [_wm_elapsed(), WALL_BUDGET_SEC]):
		return
	if not _wm_check_gate("finish"):
		return
	print("WATCHED_MATCH_OK phases=5 date=%s league_score=%s ko_score=%s wall=%.1fs" % [
		str(season.save.current_date()), str(league_score), str(ko_score), _wm_elapsed()])
	_wm_shutdown(0)

func _wm_boot_scene() -> bool:
	phase = "boot"
	scene = load(MAIN_SCENE).instantiate() as Node2D
	if scene == null:
		_fail("the main scene did not instantiate")
		return false
	root.add_child(scene)
	await _await_frames(6)
	if not _require(scene.menus != null and scene.menus.shell != null, "main scene has no menus"):
		return false
	scene.menus.shell.prefs_path = scratch.prefs_path
	await _await_frames(2)
	league = scene.menus.league
	if not _require(league != null, "main scene has no LeagueHost"):
		return false
	if not _require(scene.prematch != null and scene.playback != null and scene.hud != null,
			"main scene is missing pre-match, playback or HUD"):
		return false
	if not _require(league.layer != null and not league.layer.visible, "league layer open at boot"):
		return false
	return _wm_check_gate("boot")

func _open_lean_save() -> bool:
	phase = "save"
	seed(run_seed)
	season = LeagueSeason.create("Watched Match", "generated", "", run_seed,
		["PL"], true, ["England"], false, false, "europe")
	if season == null:
		_fail("lean save creation failed: %s" % LeagueSave.last_error)
		return false
	save_seed_label = str(season.save.slug)
	var chosen: Array = season.save.competition_ids()
	if not _require(chosen.size() == 1 and str(chosen[0]) == "PL",
			"save competitions are %s, expected only PL" % str(chosen)):
		return false
	for key in ["cups", "uefa", "conmebol", "afc", "world"]:
		var want := "on" if key == "cups" else "off"
		if not _require(str(season.save.meta.get(key, "")) == want,
				"save meta %s=%s, expected %s" % [key, str(season.save.meta.get(key, "")), want]):
			return false
	if not _require(season.save.detail_of("PL") == CompetitionDetail.DETAIL_FULL,
			"PL is not stored in Full detail"):
		return false
	if not _require(LeagueCup.cups_enabled(season.save)
			and LeagueCup.country_cups_enabled(season.save, "England"),
			"English domestic cups are not enabled"):
		return false
	FriendliesMint._clear()
	PLRepository.shared().invalidate()
	ConstraintBreaches.clear()
	if not _require(not Friendlies.has_any(), "pre-season friendlies were not dropped"):
		return false
	var first := PLDatabase.row(
		"SELECT kickoff, matchday FROM league_fixture WHERE competition_id = 'PL' "
		+ "ORDER BY kickoff, matchday LIMIT 1;")
	var first_date := str(first.get("kickoff", ""))
	if not _require(first_date != "", "no Premier League fixture exists"):
		return false
	season.save.set_date(first_date)
	season.save.set_matchday(int(first.get("matchday", 1)))
	if not _require(season.save.current_date() == first_date,
			"save date is %s, expected %s" % [str(season.save.current_date()), first_date]):
		return false
	scene.menus.league.show_season(season)
	await _await_frames(2)
	screen = league.screen
	if not _require(screen != null and screen.season == season, "show_season did not bind the season"):
		return false
	var setup_confirm := LeagueSetupSheet.confirm_of(screen)
	if setup_confirm != null and setup_confirm.is_open():
		screen.click("setup_no")
		await _await_frames(1)
	if str(screen.mode) == "setup":
		screen.click("setup:skip")
		await _await_frames(1)
	if str(screen.mode) != str(screen.MODE_HUB):
		screen.click("nav:fixtures")
		await _await_frames(1)
	if not _require(str(screen.mode) == str(screen.MODE_HUB)
			and league.is_open() and bool(scene.paused),
			"league did not open on MODE_HUB (mode=%s open=%s paused=%s)" % [
				str(screen.mode), str(league.is_open()), str(scene.paused)]):
		return false
	if not _require(not _hud_shown(), "HUD visible over League Hub at boot"):
		return false
	var plan: Array = season.plan()
	var picked: Array = []
	for raw in plan:
		var fx: Dictionary = raw
		if str(fx.get("competition_id", "")) == "PL" and str(fx.get("status", "")) != "played":
			picked.append(str(fx.get("id", "")))
	if not _require(picked.size() >= 4, "first PL matchday has only %d fixtures" % picked.size()):
		return false
	if run_seed == SEED:
		for i in range(PLAN_FIXTURES.size()):
			if not _require(str(picked[i]) == str(PLAN_FIXTURES[i]),
					"matchday fixture %d is %s, expected %s" % [i, str(picked[i]), str(PLAN_FIXTURES[i])]):
				return false
	fixture_ids = [str(picked[0]), str(picked[1]), str(picked[2]), str(picked[3])]
	return _wm_check_gate("save")

func _fixture_row(fixture_id: String) -> Dictionary:
	return PLDatabase.row("SELECT * FROM league_fixture WHERE id = ?;", [fixture_id])

func _arm_and_open(fixture_id: String, label: String) -> bool:
	screen.click("toggle:" + fixture_id)
	if not _require(int(_fixture_row(fixture_id).get("watched", 0)) == 1,
			"%s toggle:%s did not arm watch" % [label, fixture_id]):
		return false
	screen.click("fixture:" + fixture_id)
	await _await_frames(1)
	if not _require(scene.prematch.is_open(), "%s fixture:%s did not open Pre-Match" % [label, fixture_id]):
		return false
	if not _require(str(season.watching_fixture) == fixture_id,
			"%s watching_fixture=%s, expected %s" % [label, str(season.watching_fixture), fixture_id]):
		return false
	if not _require(bool(scene.paused), "%s Pre-Match did not pause the match scene" % label):
		return false
	if not _require(bool(scene.prematch.screen.view.get("skip", false)),
			"%s Pre-Match did not offer Skip to Auto" % label):
		return false
	return true

func _kick_watched(fixture_id: String, match_seed: int, label: String) -> bool:
	seed(KICK_PHASE_SEED)
	scene.seeded = match_seed - KICK_RNG_OFFSET
	scene.prematch.screen.click("kick")
	await _await_frames(1)
	if not _require(not scene.prematch.is_open(), "%s kick did not close Pre-Match" % label):
		return false
	if not _require(scene.engine != null, "%s kick did not create a MatchEngine" % label):
		return false
	if not _require(int(scene.engine.seed_value) == match_seed,
			"%s engine seed %d did not equal pinned %d" % [
				label, int(scene.engine.seed_value), match_seed]):
		return false
	if not _require(str(scene.home_id) == str(_fixture_row(fixture_id).get("home_club_id", "")),
			"%s home side %s does not match fixture %s" % [label, str(scene.home_id), fixture_id]):
		return false
	if not _require(not bool(scene.paused), "%s match started paused" % label):
		return false
	if not _require(not league.layer.visible, "%s league layer stayed visible under the match" % label):
		return false
	if not _require(_hud_shown(), "%s HUD is not visible in the watched match" % label):
		return false
	if not _require(not bool(scene.result_recorded) and not league.is_holding(),
			"%s match started with a recorded result" % label):
		return false
	return true

func _phase1_prematch() -> bool:
	phase = "phase1-prematch"
	var fx1 := str(fixture_ids[0])
	var before := _fixture_row(fx1)
	if not _require(str(before.get("status", "")) == "pending", "fixture %s is not pending" % fx1):
		return false
	if not await _arm_and_open(fx1, "phase1 back"):
		return false
	scene.prematch.screen.click("back")
	await _await_frames(1)
	if not _require(not scene.prematch.is_open(), "Pre-Match Back did not close Pre-Match"):
		return false
	if not _require(str(season.watching_fixture) == "", "Pre-Match Back left watching_fixture set"):
		return false
	if not _require(str(_fixture_row(fx1).get("status", "")) == "pending",
			"Pre-Match Back settled fixture %s" % fx1):
		return false
	if not _require(league.is_open() and league.layer.visible
			and str(screen.mode) == str(screen.MODE_HUB),
			"Pre-Match Back did not restore League Hub"):
		return false
	if not _require(bool(scene.paused) and not _hud_shown(),
			"Pre-Match Back left the scene live"):
		return false
	screen.click("fixture:" + fx1)
	await _await_frames(1)
	if not _require(scene.prematch.is_open(), "re-opening fixture %s did not open Pre-Match" % fx1):
		return false
	if not _require(str(season.watching_fixture) == fx1, "skip flow did not arm watching_fixture"):
		return false
	if not _require(bool(scene.prematch.screen.view.get("skip", false)),
			"re-opened Pre-Match did not offer Skip to Auto"):
		return false
	scene.prematch.screen.click("skip")
	await _await_frames(1)
	if not _require(not scene.prematch.is_open(), "Pre-Match Skip did not close Pre-Match"):
		return false
	if not _require(str(season.watching_fixture) == "", "Pre-Match Skip left watching_fixture set"):
		return false
	var row := _fixture_row(fx1)
	if not _require(str(row.get("status", "")) == "played", "Pre-Match Skip did not settle fixture %s" % fx1):
		return false
	if not _require(league.is_open() and str(screen.mode) == str(screen.MODE_HUB)
			and bool(scene.paused) and not _hud_shown(),
			"Pre-Match Skip did not restore League Hub"):
		return false
	var home_id := str(row.get("home_club_id", ""))
	var away_id := str(row.get("away_club_id", ""))
	var hg := int(row.get("home_goals", 0))
	var ag := int(row.get("away_goals", 0))
	if not _require(int(_table_row(home_id).get("played", 0)) >= 1
			and int(_table_row(away_id).get("played", 0)) >= 1,
			"Pre-Match Skip did not update standings for %s / %s" % [home_id, away_id]):
		return false
	if not _require(int(_table_row(home_id).get("gf", 0)) >= hg
			and int(_table_row(home_id).get("ga", 0)) >= ag,
			"standings totals do not include the skipped result"):
		return false
	return _wm_check_gate("phase1")

func _table_row(club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM league_table WHERE club_id = ? AND competition_id = 'PL';", [club_id])

func _num_delta(before: Dictionary, after: Dictionary, key: String) -> int:
	return int(after.get(key, 0)) - int(before.get(key, 0))

func _outcome(goals_for: int, goals_against: int) -> String:
	if goals_for > goals_against:
		return "won"
	if goals_for == goals_against:
		return "drawn"
	return "lost"

func _snapshot_clubs(clubs: Array) -> Dictionary:
	var table := {}
	for raw in clubs:
		var club := str(raw)
		table[club] = _table_row(club).duplicate(true)
	return {
		"table": table,
		"stats": _player_stats(clubs),
		"discipline": _discipline_map(clubs),
	}

func _player_stats(clubs: Array) -> Dictionary:
	var marks := PackedStringArray()
	var binds: Array = []
	for raw in clubs:
		marks.append("?")
		binds.append(str(raw))
	var rows := PLDatabase.rows(
		"SELECT player_id, apps, goals, assists, yellow, red FROM league_player_stat "
		+ "WHERE competition_id = 'PL' AND club_id IN (" + ", ".join(marks) + ");", binds)
	var out := {}
	for raw in rows:
		var row: Dictionary = raw
		var player_id := str(row.get("player_id", ""))
		out[player_id] = {
			"apps": int(row.get("apps", 0)), "goals": int(row.get("goals", 0)),
			"assists": int(row.get("assists", 0)), "yellow": int(row.get("yellow", 0)),
			"red": int(row.get("red", 0)),
		}
	return out

func _discipline_map(clubs: Array) -> Dictionary:
	var marks := PackedStringArray()
	var binds: Array = []
	for raw in clubs:
		marks.append("?")
		binds.append(str(raw))
	var rows := PLDatabase.rows(
		"SELECT player_id, yellows FROM league_discipline WHERE competition_id = 'PL' "
		+ "AND club_id IN (" + ", ".join(marks) + ");", binds)
	var out := {}
	for raw in rows:
		var row: Dictionary = raw
		out[str(row.get("player_id", ""))] = {"yellows": int(row.get("yellows", 0))}
	return out

func _absence_row(player_id: String, competition_id: String, kind: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM league_absence WHERE player_id = ? AND competition_id = ? AND kind = ?;",
		[player_id, competition_id, kind])

func _event_goals(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM match_event WHERE fixture_id = ? AND kind = 'goal' ORDER BY minute, id;",
		[fixture_id])

func _highlight_rows(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM goal_highlight WHERE fixture_id = ? ORDER BY goal_index;", [fixture_id])

func _player_club(player_id: String) -> String:
	if player_id == "":
		return ""
	return str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id]).get("club_id", ""))

func _engine_summary() -> Dictionary:
	var eng = scene.engine
	var score: Array = [int(eng.score[0]), int(eng.score[1])]
	var appeared: Array = []
	for raw in eng.appeared:
		var p = raw
		var pstats: Dictionary = p.stats
		appeared.append({
			"player_id": str(p.key),
			"club_id": str(eng.teams[int(p.team)]["id"]),
			"goals": int(pstats.get("goals", 0)),
			"assists": int(pstats.get("assists", 0)),
			"yellow": int(p.yellow),
			"red": 1 if bool(p.red) else 0,
			"injured": bool(p.injured),
		})
	return {"score": score, "appeared": appeared}

func _drive_skip_to_full_time(ko: bool) -> bool:
	drive_seen = {
		"half_time": false, "break_skip_cleared": true, "half2": false,
		"et_break_90": false, "et_break_105": false, "half3": false, "half4": false,
		"shootout": false, "score90": [], "score120": [], "full_time": false,
	}
	var engine = scene.engine
	if engine == null:
		_fail("no match engine before skip drive")
		return false
	var guard := 0
	while str(engine.phase) != "full_time":
		guard += 1
		if guard > 4000000:
			_fail("skip drive exceeded guard at %s / clock %.1f" % [
				str(engine.phase), float(engine.clock)])
			return false
		if guard % 64 == 0 and _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted during skip drive at %s / clock %.1f" % [
				str(engine.phase), float(engine.clock)])
			return false
		await process_frame
		if failed:
			return false
		engine = scene.engine
		if engine == null:
			_fail("match engine vanished during skip drive")
			return false
		var ph := str(engine.phase)
		var half := int(engine.half)
		if ph == "half_time":
			drive_seen["half_time"] = true
			if bool(scene.skip_armed):
				drive_seen["break_skip_cleared"] = false
		elif ph == "et_break":
			if bool(scene.skip_armed):
				drive_seen["break_skip_cleared"] = false
			if half == 2:
				if not bool(drive_seen["et_break_90"]):
					drive_seen["et_break_90"] = true
					drive_seen["score90"] = [int(engine.score[0]), int(engine.score[1])]
			elif half == 3:
				drive_seen["et_break_105"] = true
		elif ph == "shootout":
			if not bool(drive_seen["shootout"]):
				drive_seen["shootout"] = true
				drive_seen["score120"] = [int(engine.score[0]), int(engine.score[1])]
		if half == 2:
			drive_seen["half2"] = true
		elif half == 3:
			drive_seen["half3"] = true
		elif half == 4:
			drive_seen["half4"] = true
		if ph == "full_time":
			drive_seen["full_time"] = true
			break
		if ph in ["half_time", "et_break"]:
			continue
		if not bool(scene.skip_armed):
			scene.playback.skip()
	if ko:
		var s90: Array = drive_seen["score90"]
		var s120: Array = drive_seen["score120"]
		var level90 := s90.size() == 2 and int(s90[0]) == int(s90[1])
		var level120 := s120.size() == 2 and int(s120[0]) == int(s120[1])
		if not level90 or not level120 or not bool(drive_seen["et_break_90"]) \
				or not bool(drive_seen["shootout"]) or not bool(drive_seen["full_time"]):
			_fail("knockout seed %d did not finish level at 90' and 120' (observed 90'=%s 120'=%s phase=%s)" % [
				KO_MATCH_SEED, str(s90), str(s120), str(engine.phase)])
			return false
	var wait := 0
	while wait < 600 and not bool(scene.result_recorded):
		await process_frame
		wait += 1
	if failed:
		return false
	if not _require(bool(scene.result_recorded), "full-time result was never recorded"):
		return false
	return true

func _dismiss_result_hold() -> bool:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.physical_keycode = KEY_SPACE
	event.pressed = true
	event.echo = false
	scene._input(event)
	await _await_frames(2)
	if not _require(not league.is_holding(), "key event did not dismiss the result hold"):
		return false
	if not _require(not bool(scene.result_hold), "result_hold stayed set after dismissal"):
		return false
	if not _require(not _hud_shown(), "HUD stayed visible after the result hold"):
		return false
	if not _require(league.layer.visible, "league layer did not return after the result hold"):
		return false
	if not _require(bool(scene.paused), "scene is not paused on League Hub after the result hold"):
		return false
	if not _require(str(screen.mode) == str(screen.MODE_HUB),
			"result hold dismiss landed on %s, expected MODE_HUB" % str(screen.mode)):
		return false
	return true

func _check_table_side(label: String, side: String, before: Dictionary, after: Dictionary,
		goals_for: int, goals_against: int) -> bool:
	var outcome := _outcome(goals_for, goals_against)
	var want := {
		"played": 1,
		"won": 1 if outcome == "won" else 0,
		"drawn": 1 if outcome == "drawn" else 0,
		"lost": 1 if outcome == "lost" else 0,
		"gf": goals_for,
		"ga": goals_against,
		"points": 3 if outcome == "won" else (1 if outcome == "drawn" else 0),
	}
	for key in want.keys():
		var got := _num_delta(before, after, str(key))
		if not _require(got == int(want[key]),
				"%s %s %s delta %d, expected %d" % [label, side, str(key), got, int(want[key])]):
			return false
	return true

func _check_league_record(label: String, fixture_id: String, home: String, away: String,
		final_score: Array, appeared: Array, before: Dictionary) -> bool:
	var fx := _fixture_row(fixture_id)
	if not _require(str(fx.get("status", "")) == "played",
			"%s fixture %s status=%s in SQLite" % [label, fixture_id, str(fx.get("status", ""))]):
		return false
	if not _require(int(fx.get("home_goals", -1)) == int(final_score[0])
			and int(fx.get("away_goals", -1)) == int(final_score[1]),
			"%s SQLite score %s-%s does not match live %d-%d" % [
				label, str(fx.get("home_goals", -1)), str(fx.get("away_goals", -1)),
				int(final_score[0]), int(final_score[1])]):
		return false
	var table_before: Dictionary = before["table"]
	if not _check_table_side(label, "home", table_before.get(home, {}), _table_row(home),
			int(final_score[0]), int(final_score[1])):
		return false
	if not _check_table_side(label, "away", table_before.get(away, {}), _table_row(away),
			int(final_score[1]), int(final_score[0])):
		return false
	var stats_before: Dictionary = before["stats"]
	var stats_after := _player_stats([home, away])
	for raw in appeared:
		var line: Dictionary = raw
		var player_id := str(line["player_id"])
		var was: Dictionary = stats_before.get(player_id, {})
		var now: Dictionary = stats_after.get(player_id, {})
		if not _require(int(now.get("apps", 0)) - int(was.get("apps", 0)) == 1,
				"%s player %s apps delta %d, expected 1" % [
					label, player_id, int(now.get("apps", 0)) - int(was.get("apps", 0))]):
			return false
		for key in ["goals", "assists", "yellow", "red"]:
			var got := int(now.get(str(key), 0)) - int(was.get(str(key), 0))
			if not _require(got == int(line[key]),
					"%s player %s %s delta %d, expected %d" % [
						label, player_id, str(key), got, int(line[key])]):
				return false
	var total := int(final_score[0]) + int(final_score[1])
	var goals_rows := _event_goals(fixture_id)
	if not _require(goals_rows.size() == total,
			"%s match_event goal count %d does not match %d goals" % [
				label, goals_rows.size(), total]):
		return false
	var home_goals := 0
	var away_goals := 0
	for raw in goals_rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		if club == home:
			home_goals += 1
		elif club == away:
			away_goals += 1
		else:
			if not _require(false, "%s goal has unexpected club_id %s" % [label, club]):
				return false
		var player_id := str(row.get("player_id", ""))
		var player_club := _player_club(player_id)
		if int(row.get("own_goal", 0)) == 1:
			if not _require(player_club != "" and player_club != club,
					"%s own goal credited inconsistently (player club %s, event club %s)" % [
						label, player_club, club]):
				return false
		elif player_id != "":
			if not _require(player_club == club,
					"%s goal player %s club %s does not match event club %s" % [
						label, player_id, player_club, club]):
				return false
	if not _require(home_goals == int(final_score[0]) and away_goals == int(final_score[1]),
			"%s match_event side goals %d-%d do not match %d-%d" % [
				label, home_goals, away_goals, int(final_score[0]), int(final_score[1])]):
		return false
	var clips := _highlight_rows(fixture_id)
	if not _require(clips.size() == total,
			"%s goal_highlight rows %d do not match %d goals" % [label, clips.size(), total]):
		return false
	var discipline_before: Dictionary = before["discipline"]
	var discipline_after := _discipline_map([home, away])
	for raw in appeared:
		var line: Dictionary = raw
		var player_id := str(line["player_id"])
		var was := int((discipline_before.get(player_id, {}) as Dictionary).get("yellows", 0))
		var now := int((discipline_after.get(player_id, {}) as Dictionary).get("yellows", 0))
		var expected := int(line["yellow"])
		if not _require(now - was == expected,
				"%s player %s league_discipline yellows delta %d, expected %d" % [
					label, player_id, now - was, expected]):
			return false
		var grade := AvailabilityApply.discipline_grade(int(line["yellow"]), int(line["red"]))
		if grade != "" and not _require(not _absence_row(player_id, "PL", "suspension").is_empty(),
				"%s player %s has no suspension row for %s" % [label, player_id, grade]):
			return false
		if bool(line["injured"]) and not _require(not _absence_row(player_id, "", "injury").is_empty(),
				"%s player %s has no injury row" % [label, player_id]):
			return false
	return true

func _check_highlights_match_events(label: String, fixture_id: String, home: String,
		away: String) -> bool:
	var goals := _event_goals(fixture_id)
	var clips := _highlight_rows(fixture_id)
	if not _require(clips.size() == goals.size(),
			"%s goal_highlight rows %d do not match match_event goals %d" % [
				label, clips.size(), goals.size()]):
		return false
	for i in range(clips.size()):
		var clip: Dictionary = clips[i]
		var goal: Dictionary = goals[i]
		if not _require(int(clip.get("goal_index", -1)) == i,
				"%s goal_highlight[%d] goal_index=%d" % [label, i, int(clip.get("goal_index", -1))]):
			return false
		if not _require(int(clip.get("minute", -1)) == int(goal.get("minute", -2)),
				"%s goal_highlight[%d] minute %d != event %d" % [
					label, i, int(clip.get("minute", -1)), int(goal.get("minute", -2))]):
			return false
		if not _require(str(clip.get("club_id", "")) == str(goal.get("club_id", "")),
				"%s goal_highlight[%d] club %s != event %s" % [
					label, i, str(clip.get("club_id", "")), str(goal.get("club_id", ""))]):
			return false
		if not _require(str(clip.get("home_club_id", "")) == home
				and str(clip.get("away_club_id", "")) == away,
				"%s goal_highlight[%d] sides %s-%s do not match %s-%s" % [
					label, i, str(clip.get("home_club_id", "")),
					str(clip.get("away_club_id", "")), home, away]):
			return false
	return true

func _phase2_league_roundtrip() -> bool:
	phase = "phase2-league"
	var fx2 := str(fixture_ids[1])
	var row := _fixture_row(fx2)
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	var before := _snapshot_clubs([home, away])
	if not _require(_highlight_rows(fx2).is_empty() and _event_goals(fx2).is_empty(),
			"fixture %s already has report rows before kickoff" % fx2):
		return false
	if not await _arm_and_open(fx2, "phase2"):
		return false
	if not await _kick_watched(fx2, LEAGUE_MATCH_SEED, "phase2"):
		return false
	if not _require(str(scene.match_rules.get("decider", "")) == ""
			and not bool(scene.match_rules.get("extra_time", false)),
			"league match rules are not a league decider (%s)" % str(scene.match_rules.get("decider", ""))):
		return false
	if not _require(not bool(scene.engine.requires_winner) and not bool(scene.engine.extra_time_allowed),
			"league engine has knockout decider flags"):
		return false
	if not await _drive_skip_to_full_time(false):
		return false
	if not _require(bool(drive_seen["half_time"]), "league match never reached half_time"):
		return false
	if not _require(bool(drive_seen["break_skip_cleared"]),
			"skip_armed did not auto-clear at the break"):
		return false
	if not _require(bool(drive_seen["half2"]), "half-time timer never started the second half"):
		return false
	if not _require(bool(drive_seen["full_time"]), "league match never reached full_time"):
		return false
	var summary := _engine_summary()
	league_score = (summary["score"] as Array).duplicate()
	if not _require(int(league_score[0]) + int(league_score[1]) >= 1,
			"pinned league seed %d produced a goalless draw %s" % [LEAGUE_MATCH_SEED, str(league_score)]):
		return false
	if not _require(league.is_holding() and bool(scene.result_hold) and _hud_shown()
			and not league.layer.visible,
			"full-time result hold did not open correctly"):
		return false
	if not await _dismiss_result_hold():
		return false
	if not _require(not bool(season.finishing), "season.finishing stuck after league match"):
		return false
	if not _require(str(season.watching_fixture) == "", "watching_fixture stuck after league match"):
		return false
	screen.click("fixture:" + fx2)
	await _await_frames(1)
	if not _require(str(screen.mode) == str(screen.MODE_REPORT),
			"Match Report did not open (mode=%s)" % str(screen.mode)):
		return false
	var report: Dictionary = screen.state.report
	var report_fx: Dictionary = report.get("fixture", {})
	if not _require(str(report_fx.get("id", "")) == fx2, "Match Report is for the wrong fixture"):
		return false
	if not _require(int(report_fx.get("home_goals", -1)) == int(league_score[0])
			and int(report_fx.get("away_goals", -1)) == int(league_score[1]),
			"Match Report fixture score does not match the live score"):
		return false
	var report_score: Array = report.get("score", [])
	if not _require(report_score.size() == 2 and int(report_score[0]) == int(league_score[0])
			and int(report_score[1]) == int(league_score[1]),
			"Match Report score %s does not match %s" % [str(report_score), str(league_score)]):
		return false
	if not _check_league_record("phase2", fx2, home, away, league_score,
			summary["appeared"], before):
		return false
	if not _check_highlights_match_events("phase2", fx2, home, away):
		return false
	return _wm_check_gate("phase2")

func _fixture_sig(fixture_id: String) -> String:
	var fx := _fixture_row(fixture_id)
	return JSON.stringify({
		"status": str(fx.get("status", "")),
		"home_goals": int(fx.get("home_goals", 0)),
		"away_goals": int(fx.get("away_goals", 0)),
		"extra_time": int(fx.get("extra_time", 0)),
		"pens_home": int(fx.get("pens_home", -1)),
		"pens_away": int(fx.get("pens_away", -1)),
		"tie_winner": str(fx.get("tie_winner", "")),
	})

func _table_sig(clubs: Array) -> String:
	var rows: Array = []
	for raw in clubs:
		var club := str(raw)
		var row := _table_row(club)
		rows.append({
			"club_id": club, "played": int(row.get("played", 0)),
			"won": int(row.get("won", 0)), "drawn": int(row.get("drawn", 0)),
			"lost": int(row.get("lost", 0)), "gf": int(row.get("gf", 0)),
			"ga": int(row.get("ga", 0)), "points": int(row.get("points", 0)),
		})
	return JSON.stringify(rows)

func _phase3_goal_replay() -> bool:
	phase = "phase3-replay"
	var fx2 := str(fixture_ids[1])
	var row := _fixture_row(fx2)
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	if not _require(str(screen.mode) == str(screen.MODE_REPORT), "phase3 did not start on MODE_REPORT"):
		return false
	if not _require(screen.has_clip(0), "Match Report has no goal clip for goal:0"):
		return false
	var fixture_before := _fixture_sig(fx2)
	var table_before := _table_sig([home, away])
	var events_before := _event_goals(fx2).size()
	var clips_before := _highlight_rows(fx2).size()
	LeagueGoalDoors.press(screen, "goal:0")
	var guard := 0
	while scene.replay == null and bool(screen.clip_loading):
		guard += 1
		if guard > 200000 or _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("goal clip build did not open a replay")
			return false
		await process_frame
		if failed:
			return false
	if not _require(scene.replay != null, "goal:0 did not open a GoalReplay"):
		return false
	if not _require(not bool(screen.clip_loading), "clip_loading stayed set while the replay was open"):
		return false
	if not _require(not league.layer.visible, "league layer stayed visible during the replay"):
		return false
	if not _require(_hud_shown(), "HUD not visible during the replay"):
		return false
	if not _require(not bool(scene.paused), "replay opened paused"):
		return false
	guard = 0
	while scene.replay != null:
		guard += 1
		if guard > 2000000:
			_fail("GoalReplay did not finish naturally")
			return false
		if guard % 64 == 0 and _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted waiting for the GoalReplay to finish")
			return false
		await process_frame
		if failed:
			return false
	if not _require(scene.replay == null, "GoalReplay did not clear itself"):
		return false
	if not _require(is_zero_approx(float(scene.replay_banner)),
			"replay_banner=%s after the GoalReplay finished" % str(scene.replay_banner)):
		return false
	if not _require(bool(scene.paused), "scene not paused after the GoalReplay"):
		return false
	if not _require(not _hud_shown(), "HUD stayed visible after the GoalReplay"):
		return false
	if not _require(league.layer.visible, "league layer not restored after the GoalReplay"):
		return false
	if not _require(str(screen.mode) == str(screen.MODE_REPORT),
			"GoalReplay cleanup landed on %s, expected MODE_REPORT" % str(screen.mode)):
		return false
	if not _require(_fixture_sig(fx2) == fixture_before,
			"GoalReplay changed fixture %s" % fx2):
		return false
	if not _require(_table_sig([home, away]) == table_before,
			"GoalReplay changed the league table"):
		return false
	if not _require(_event_goals(fx2).size() == events_before
			and _highlight_rows(fx2).size() == clips_before,
			"GoalReplay duplicated report rows"):
		return false
	return _wm_check_gate("phase3")

func _to_hub() -> bool:
	if str(screen.mode) != str(screen.MODE_HUB):
		screen.click("nav:fixtures")
		await _await_frames(1)
	if not _require(str(screen.mode) == str(screen.MODE_HUB)
			and league.is_open() and league.layer.visible,
			"could not return to League Hub (mode=%s)" % str(screen.mode)):
		return false
	return true

func _advance_into_first_half(label: String) -> bool:
	var guard := 0
	while guard < 40000:
		guard += 1
		if _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("%s wall budget exhausted before the first half" % label)
			return false
		await process_frame
		if failed:
			return false
		var eng = scene.engine
		if eng == null:
			_fail("%s match engine vanished before the first half" % label)
			return false
		if str(eng.phase) == "play" and float(eng.clock) > 0.0:
			if not _require(_hud_shown() and not bool(scene.paused),
					"%s first half is not live (hud=%s paused=%s)" % [
						label, str(_hud_shown()), str(scene.paused)]):
				return false
			return true
	_fail("%s match never entered first-half play" % label)
	return false

func _phase4_leave_watch() -> bool:
	if not await _to_hub():
		return false
	if not await _phase4a_resume():
		return false
	if not await _to_hub():
		return false
	if not await _phase4b_background():
		return false
	return true

func _phase4a_resume() -> bool:
	phase = "phase4a-resume"
	var fx3 := str(fixture_ids[2])
	var row := _fixture_row(fx3)
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	var before := _snapshot_clubs([home, away])
	if not await _arm_and_open(fx3, "phase4a"):
		return false
	if not await _kick_watched(fx3, LEAGUE3_MATCH_SEED, "phase4a"):
		return false
	if not await _advance_into_first_half("phase4a"):
		return false
	scene.menus.open_menu()
	if not _require(bool(season.finishing), "Leave Watch did not set season.finishing"):
		return false
	if not _require(league.watch.settling(), "Leave Watch did not start background settling"):
		return false
	if not _require(league.layer.visible and str(screen.mode) == str(screen.MODE_HUB)
			and league.is_open(), "Leave Watch did not return to League Hub"):
		return false
	if not _require(not _hud_shown() and bool(scene.paused),
			"Leave Watch left the match HUD live"):
		return false
	if not _require(str(season.watching_fixture) == fx3, "Leave Watch cleared watching_fixture"):
		return false
	screen.click("fixture:" + fx3)
	if not _require(not bool(season.finishing), "Resume Watch did not clear season.finishing"):
		return false
	if not _require(not league.watch.settling(), "Resume Watch left background settling active"):
		return false
	if not _require(not league.layer.visible and _hud_shown() and not bool(scene.paused),
			"Resume Watch did not restore the live watched match"):
		return false
	if not _require(str(scene.engine.phase) != "full_time",
			"Resume Watch returned after full time"):
		return false
	if not await _drive_skip_to_full_time(false):
		return false
	if not _require(bool(drive_seen["half_time"]) and bool(drive_seen["full_time"]),
			"resumed match did not complete through skip"):
		return false
	var summary := _engine_summary()
	var score: Array = (summary["score"] as Array).duplicate()
	if not _require(league.is_holding() and bool(scene.result_hold),
			"resumed match full-time result hold did not open"):
		return false
	if not await _dismiss_result_hold():
		return false
	if not _require(not bool(season.finishing) and str(season.watching_fixture) == "",
			"resumed match left finishing/watching_fixture set"):
		return false
	if not _check_league_record("phase4a", fx3, home, away, score,
			summary["appeared"], before):
		return false
	return _wm_check_gate("phase4a")

func _phase4b_background() -> bool:
	phase = "phase4b-background"
	var fx4 := str(fixture_ids[3])
	var row := _fixture_row(fx4)
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	var before := _snapshot_clubs([home, away])
	if not await _arm_and_open(fx4, "phase4b"):
		return false
	if not await _kick_watched(fx4, LEAGUE4_MATCH_SEED, "phase4b"):
		return false
	if not await _advance_into_first_half("phase4b"):
		return false
	if not _require(league.watch.leave(), "Leave Watch returned false for fixture %s" % fx4):
		return false
	if not _require(bool(season.finishing) and league.watch.settling(),
			"Leave Watch did not start background finish"):
		return false
	if not _require(league.layer.visible and str(screen.mode) == str(screen.MODE_HUB),
			"Leave Watch did not land on League Hub"):
		return false
	var guard := 0
	while league.watch.settling():
		guard += 1
		if guard > 2000000:
			_fail("background finish did not settle fixture %s" % fx4)
			return false
		if guard % 64 == 0 and _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted during background finish")
			return false
		await process_frame
		if failed:
			return false
	if not _require(not bool(season.finishing), "background finish left season.finishing set"):
		return false
	if not _require(not league.watch.settling(), "background finish left watch.settling set"):
		return false
	if not _require(str(season.watching_fixture) == "", "background finish left watching_fixture set"):
		return false
	if not _require(bool(scene.result_recorded), "background finish did not record the result"):
		return false
	if not _require(not league.is_holding(), "background finish opened a result hold on the Hub"):
		return false
	if not _require(league.layer.visible and str(screen.mode) == str(screen.MODE_HUB)
			and league.is_open() and bool(scene.paused) and not _hud_shown(),
			"background finish did not stay on League Hub"):
		return false
	var summary := _engine_summary()
	var score: Array = (summary["score"] as Array).duplicate()
	if not _check_league_record("phase4b", fx4, home, away, score,
			summary["appeared"], before):
		return false
	return _wm_check_gate("phase4b")

func _wait_busy(label: String) -> bool:
	var guard := 0
	while bool(screen.busy):
		guard += 1
		if guard > 4000000:
			_fail("%s did not release the busy loop" % label)
			return false
		if guard % 256 == 0 and _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("%s wall budget exhausted in the busy loop" % label)
			return false
		await process_frame
		if failed:
			return false
	return true

func _find_ko_fixture() -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' "
		+ "AND home_club_id = ? AND away_club_id = ? AND status <> 'played' ORDER BY id LIMIT 1;",
		[KO_HOME, KO_AWAY])

func _advance_on_auto(target_date: String) -> bool:
	var guard := 0
	while str(season.save.current_date()) < target_date:
		guard += 1
		if guard > 40:
			_fail("Auto advance did not reach %s (date=%s)" % [
				target_date, str(season.save.current_date())])
			return false
		if _wm_elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted advancing to %s" % target_date)
			return false
		if NewsQuery.has_unread(season.save, ""):
			NewsQuery.mark_followed_viewed(season.save, str(season.save.current_date()))
			LeagueInterestEvent.mark_viewed(season.save, str(season.save.current_date()))
			screen.refresh()
		if not await _to_hub():
			return false
		screen.state.day = target_date
		screen.click(LeagueBusy.ADVANCE)
		if not await _wait_busy("advance to %s" % target_date):
			return false
		if str(screen.mode) == str(screen.MODE_REPORT):
			screen.click("continue")
			if not await _wait_busy("roundup dismiss"):
				return false
		if str(screen.mode) != str(screen.MODE_HUB):
			screen.click("nav:fixtures")
			await _await_frames(1)
	if not _require(str(season.save.current_date()) == target_date,
			"Auto advance landed on %s, expected %s" % [
				str(season.save.current_date()), target_date]):
		return false
	if not await _to_hub():
		return false
	return true

func _pl_table_signature() -> String:
	var rows := PLDatabase.rows(
		"SELECT club_id, played, won, drawn, lost, gf, ga, points, home_played, home_won, "
		+ "home_drawn, home_lost, home_gf, home_ga, away_played, away_won, away_drawn, "
		+ "away_lost, away_gf, away_ga FROM league_table WHERE competition_id = 'PL' "
		+ "ORDER BY club_id;")
	return JSON.stringify(rows)

func _screen_has_door(door_id: String) -> bool:
	for raw in screen.buttons:
		var item = raw
		if item is Dictionary and str((item as Dictionary).get("id", "")) == door_id:
			return true
	return false

func _phase5_knockout() -> bool:
	phase = "phase5-advance"
	var ko := _find_ko_fixture()
	if not _require(not ko.is_empty(), "no unplayed FA Cup R1 tie %s v %s exists at %s" % [
			KO_HOME, KO_AWAY, str(season.save.current_date())]):
		return false
	var fac_date := FAC_DATE if run_seed == SEED else str(ko.get("kickoff", FAC_DATE))
	if not await _advance_on_auto(fac_date):
		return false
	ko = _find_ko_fixture()
	if not _require(not ko.is_empty(), "FA Cup R1 tie %s v %s disappeared after advance" % [
			KO_HOME, KO_AWAY]):
		return false
	var ko_id := str(ko.get("id", ""))
	if run_seed == SEED:
		if not _require(ko_id == KO_FIXTURE_ID, "FA Cup tie id is %s, expected %s" % [
				ko_id, KO_FIXTURE_ID]):
			return false
	var ko_plan := false
	for raw in season.plan():
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == ko_id:
			ko_plan = true
			break
	if not _require(ko_plan, "FA Cup tie %s is not on the current matchday plan" % ko_id):
		return false
	var tie_index := LeagueTieStore.tie_index_of(ko_id)
	var level := LeagueTieStore.aggregate_level("FAC", "R1", tie_index)
	var pre_rules := MatchBenchRules.for_fixture("FAC", "R1", int(ko.get("leg", 1)), level, {}, ko)
	if not _require(str(pre_rules.get("decider", "")) == "extra_time"
			and bool(pre_rules.get("extra_time", false)),
			"FA Cup tie %s is not an extra-time tie (decider=%s)" % [
				ko_id, str(pre_rules.get("decider", ""))]):
		return false
	phase = "phase5-knockout"
	var pl_before := _pl_table_signature()
	var before := _snapshot_clubs([KO_HOME, KO_AWAY])
	if not await _arm_and_open(ko_id, "phase5"):
		return false
	if not await _kick_watched(ko_id, KO_MATCH_SEED, "phase5"):
		return false
	if not _require(str(scene.match_rules.get("decider", "")) == "extra_time",
			"knockout match_rules decider is %s" % str(scene.match_rules.get("decider", ""))):
		return false
	if not _require(bool(scene.match_rules.get("extra_time", false)), "knockout rules lack extra_time"):
		return false
	if not _require(bool(scene.engine.requires_winner) and bool(scene.engine.extra_time_allowed),
			"knockout engine flags are not extra time + winner"):
		return false
	if not await _drive_skip_to_full_time(true):
		return false
	if not _require(bool(drive_seen["half_time"]) and bool(drive_seen["break_skip_cleared"]),
			"knockout match did not break for half time cleanly"):
		return false
	if not _require(bool(drive_seen["et_break_90"]) and bool(drive_seen["half3"])
			and bool(drive_seen["half4"]) and bool(drive_seen["et_break_105"]),
			"knockout match did not traverse extra time breaks (90'=%s 120'=%s)" % [
				str(drive_seen["score90"]), str(drive_seen["score120"])]):
		return false
	if not _require(bool(drive_seen["shootout"]), "knockout match did not reach a shootout"):
		return false
	var engine = scene.engine
	var pens: Array = [int(engine.shootout_score[0]), int(engine.shootout_score[1])]
	var winner_club := str(engine.winner_club())
	var ko_120: Array = [int(engine.score[0]), int(engine.score[1])]
	ko_score = ko_120.duplicate()
	if not _require(int(pens[0]) >= 0 and int(pens[1]) >= 0 and int(pens[0]) != int(pens[1]),
			"shootout score %s is not decisive" % str(pens)):
		return false
	if not _require(winner_club != "", "shootout did not name a winner club"):
		return false
	if not _require(league.is_holding() and bool(scene.result_hold),
			"knockout full-time result hold did not open"):
		return false
	if not await _dismiss_result_hold():
		return false
	var fx := _fixture_row(ko_id)
	if not _require(str(fx.get("status", "")) == "played",
			"knockout fixture %s status=%s" % [ko_id, str(fx.get("status", ""))]):
		return false
	if not _require(int(fx.get("extra_time", 0)) == 1, "knockout fixture extra_time flag is not set"):
		return false
	if not _require(int(fx.get("pens_home", -1)) == int(pens[0])
			and int(fx.get("pens_away", -1)) == int(pens[1]),
			"knockout pens %s-%s do not match %s" % [
				str(fx.get("pens_home", -1)), str(fx.get("pens_away", -1)), str(pens)]):
		return false
	if not _require(str(fx.get("tie_winner", "")) == winner_club,
			"knockout tie_winner=%s, expected %s" % [str(fx.get("tie_winner", "")), winner_club]):
		return false
	if not _require(int(fx.get("home_goals", -1)) == int(ko_score[0])
			and int(fx.get("away_goals", -1)) == int(ko_score[1]),
			"knockout fixture score does not match the 120' score %s" % str(ko_score)):
		return false
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R1' "
		+ "AND tie_index = ?;", [tie_index])
	if not _require(not tie.is_empty(), "cup_tie row for %s is missing" % ko_id):
		return false
	if not _require(str(tie.get("winner_club_id", "")) == winner_club
			and int(tie.get("home_goals", -1)) == int(ko_score[0])
			and int(tie.get("away_goals", -1)) == int(ko_score[1])
			and int(tie.get("pens_home", -1)) == int(pens[0])
			and int(tie.get("pens_away", -1)) == int(pens[1])
			and int(tie.get("extra_time", 0)) == 1,
			"cup_tie row does not match the recorded shootout: %s" % str(tie)):
		return false
	screen.click("cup:FAC")
	await _await_frames(1)
	if not _require(str(screen.mode) == str(screen.MODE_CUP)
			and str(screen.state.cup_focus) == "FAC",
			"cup:FAC did not open the FA Cup screen (mode=%s)" % str(screen.mode)):
		return false
	screen.click("cupbracket:FAC:R1")
	await _await_frames(1)
	if not _require(str(screen.mode) == str(screen.MODE_BRACKET)
			and str(screen.state.cups_round) == "R1",
			"cupbracket:FAC:R1 did not open the R1 bracket (mode=%s round=%s)" % [
				str(screen.mode), str(screen.state.cups_round)]):
		return false
	var view: Dictionary = screen.current_view()
	var bracket_tie := {}
	for raw in view.get("ties", []):
		var item: Dictionary = raw
		if str(item.get("home", "")) == KO_HOME and str(item.get("away", "")) == KO_AWAY:
			bracket_tie = item
			break
	if not _require(not bracket_tie.is_empty(), "FA Cup bracket view has no SOL v MNF tie"):
		return false
	if not _require(bool(bracket_tie.get("played", false))
			and str(bracket_tie.get("played_fixture", "")) == ko_id
			and int(bracket_tie.get("home_goals", -1)) == int(ko_score[0])
			and int(bracket_tie.get("away_goals", -1)) == int(ko_score[1])
			and int(bracket_tie.get("pens_home", -1)) == int(pens[0])
			and int(bracket_tie.get("pens_away", -1)) == int(pens[1])
			and bool(bracket_tie.get("extra_time", false))
			and str(bracket_tie.get("winner", "")) == winner_club,
			"FA Cup bracket tie does not show the recorded result: %s" % str(bracket_tie)):
		return false
	var match_door := "cupmatch:" + ko_id
	if not _require(_screen_has_door(match_door),
			"FA Cup bracket has no %s door" % match_door):
		return false
	screen.click(match_door)
	await _await_frames(1)
	if not _require(str(screen.mode) == str(screen.MODE_REPORT),
			"cupmatch:%s did not open the Match Report (mode=%s)" % [ko_id, str(screen.mode)]):
		return false
	var report: Dictionary = screen.state.report
	var report_fx: Dictionary = report.get("fixture", {})
	var report_score: Array = report.get("score", [])
	if not _require(str(report_fx.get("id", "")) == ko_id
			and str(report_fx.get("status", "")) == "played"
			and int(report_fx.get("extra_time", 0)) == 1
			and int(report_fx.get("pens_home", -1)) == int(pens[0])
			and int(report_fx.get("pens_away", -1)) == int(pens[1])
			and str(report_fx.get("tie_winner", "")) == winner_club
			and report_score.size() == 2
			and int(report_score[0]) == int(ko_score[0])
			and int(report_score[1]) == int(ko_score[1]),
			"knockout Match Report disagrees with the recorded tie: %s" % str(report_fx)):
		return false
	if not _require(_pl_table_signature() == pl_before,
			"FA Cup tie mutated the Premier League table"):
		return false
	before.clear()
	return _wm_check_gate("phase5")
