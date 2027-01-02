extends SceneTree

## Headless tier-2 e2e for custom knockout cups and real wizard doors (#3175):
##   godot --headless --path . --script res://tools/e2e/custom_cups_e2e.gd
##
## Boots the real main scene and drives the Custom Club Wizard and Custom
## Competition Wizard through real AppShell doors and key events, links the
## saved custom club into an 8-club knockout cup, creates a lean PL + custom cup
## save from New League, checks Cups/Search/Encyclopedia, completes Season 1
## through the final, rolls over into Season 2, reloads cleanly, checks the
## wizard-driven drift notice, and proves a deleted cup JSON blocks Load League.
## Prints CUSTOM_CUPS_E2E OK / FAIL and exits non-zero on any failure.

const SCRIPT_PATH := "res://tools/e2e/custom_cups_e2e.gd"
const LEG := "custom-cups"
const SEED := 3175
const WALL_BUDGET_SEC := 900.0
const MAIN_SCENE := "res://scenes/main.tscn"
const CLUB_NAME := "Harbour Cup Rovers"
const CLUB_NICKNAME := "The Harbour"
const CUP_NAME := "Harbour Knockout Cup"
const CUP_SHORT := "Harbour Knockout"
const CUP_CODE := "HKC"
const CUP_SHORT_EDITED := "Harbour KO Cup"
const CUP_NAME_EDITED := "Harbour Knockout Cup Edited"
const SAVE_NAME := "Custom Cups E2E"
const MAX_ADVANCES := 600
const MAX_QF_ADVANCES := 200

var gate: E2ERuntimeGate = null
var scratch: E2EScratch = null
var main: Node = null
var shell: AppShell = null
var league = null
var screen: Control = null
var wiki = null
var season = null
var save: LeagueSave = null
var started_msec := 0
var phase := "boot"
var failures: Array = []

var club_id := ""
var cup_id := ""
var cup_cid := ""
var slug := ""
var season_one_winner := ""
var season_one_runner := ""
var season_one_winner_name := ""
var season_one_dates: Array = []


func _initialize() -> void:
	started_msec = Time.get_ticks_msec()
	_run_custom_cups.call_deferred()


func _run_custom_cups() -> void:
	seed(SEED)
	gate = E2ERuntimeGate.new()
	gate.attach(LEG)
	scratch = E2EScratch.new()
	scratch.setup(LEG)
	await _cups_boot()
	if failures.is_empty():
		await _phase_a()
	if failures.is_empty():
		await _phase_b()
	if failures.is_empty():
		await _phase_c()
	if failures.is_empty():
		await _phase_d()
	if failures.is_empty():
		await _phase_e()
	_finish()


func _finish() -> void:
	var clean_runtime := gate.check(phase)
	if not clean_runtime and failures.is_empty():
		failures.append("unexpected engine error during %s" % phase)
	var code := 0
	var elapsed := _elapsed_sec()
	if failures.is_empty() and elapsed > WALL_BUDGET_SEC:
		_fail("wall budget %.0fs exceeded (%.1fs)" % [WALL_BUDGET_SEC, elapsed])
	if failures.is_empty():
		print("CUSTOM_CUPS_E2E OK elapsed=%.1fs budget=%.0fs" % [elapsed, WALL_BUDGET_SEC])
	else:
		code = 1
		printerr("CUSTOM_CUPS_E2E FAIL count=%d first=%s" % [failures.size(),
			str(failures[0])])
		_cups_write_fail_file()
	LeagueSave.close()
	if main != null:
		main.free()
		main = null
	scratch.cleanup()
	gate.detach()
	quit(code)


func _cups_write_fail_file() -> void:
	if gate == null or gate.fail_file.is_empty():
		return
	var rows: Array = []
	for msg in failures:
		rows.append({"file": SCRIPT_PATH, "line": 0, "message": str(msg), "frame": ""})
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": LEG,
		"script": SCRIPT_PATH,
		"phase": phase,
		"summary": str(failures[0]) if not failures.is_empty() else "",
		"replay": "godot --headless --path . --script %s" % SCRIPT_PATH,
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


func _elapsed_sec() -> float:
	return float(Time.get_ticks_msec() - started_msec) / 1000.0


func _over_budget() -> bool:
	return _elapsed_sec() > WALL_BUDGET_SEC


func _cups_phase(name: String) -> void:
	var clean := gate.check(phase)
	if not clean and failures.is_empty():
		_fail("unexpected engine error during %s" % phase)
	if _over_budget() and failures.is_empty():
		_fail("wall budget exceeded (%.1fs > %.0fs)" % [_elapsed_sec(), WALL_BUDGET_SEC])
	phase = name
	print("CUSTOM_CUPS_E2E phase=%s" % name)


func _fail(msg: String) -> void:
	failures.append("[%s] %s" % [phase, msg])
	printerr("CUSTOM_CUPS_E2E FAIL [%s] %s" % [phase, msg])


func _cups_check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
	return cond


func _cups_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _cups_boot() -> void:
	_cups_phase("boot")
	main = load(MAIN_SCENE).instantiate()
	root.add_child(main)
	await _cups_frames(4)
	if not _cups_check(main.get("menus") != null, "main scene has no menus"):
		return
	shell = main.menus.shell
	league = main.menus.league
	wiki = main.wiki_host
	shell.prefs_path = scratch.prefs_path
	await _cups_frames(2)
	_cups_check(shell.screen == AppShell.SCREEN_MENU, "main menu open at boot (screen=%s)"
		% str(shell.screen))
	_cups_check(not league.is_open(), "league layer closed at boot")
	_cups_check(shell.menu.rect_for("custom_clubs").size.x > 0.0,
		"custom_clubs menu door is laid out")
	_cups_check(shell.menu.rect_for("custom_competitions").size.x > 0.0,
		"custom_competitions menu door is laid out")


func _phase_a() -> void:
	_cups_phase("phase-a-custom-club-wizard")
	if not _menu_press("custom_clubs"):
		_fail("custom_clubs menu door did not respond")
		return
	await _cups_frames(2)
	if not _cups_check(shell.screen == AppShell.SCREEN_CLUBS,
			"custom_clubs opened the list (screen=%s)" % str(shell.screen)):
		return
	if not _tap("new"):
		return
	await _cups_frames(1)
	if not _cups_check(shell.screen == AppShell.SCREEN_CLUB_EDIT,
			"NEW CLUB opened the wizard (screen=%s)" % str(shell.screen)):
		return
	var draft: CustomClubDraft = shell.wizard_flow.draft
	if not _cups_check(draft != null, "the club wizard has no draft"):
		return
	_edit_field(draft, "identity/name", CLUB_NAME)
	_cups_check(str(draft.read("identity/name")) == CLUB_NAME,
		"club name typed as %s" % str(draft.read("identity/name")))
	_cups_check(draft.dirty(), "typing the club name left the draft clean")
	_tap("step:1")
	_cups_check(draft.step == 1, "step:1 did not open Colours (step=%d)" % draft.step)
	_tap("step:4")
	_cups_check(draft.step == 4, "step:4 did not open Squad (step=%d)" % draft.step)
	_cups_check(_editor_door("player:0") != null, "the squad step has no player:0 door")
	_tap("player:0")
	_cups_check(draft.player == 0, "player:0 did not select a player")
	_cups_check(shell.wizard.inspector_form.visible, "the player inspector did not open")
	_tap("act:close")
	_cups_check(draft.player == -1, "act:close did not close the player inspector")
	_cups_check(bool(draft.check()["ok"]), "the new club draft is invalid: %s"
		% str(draft.check()["errors"]))
	_cups_check(not shell.wizard._save.disabled, "save is disabled on a valid club")
	if not _tap("save"):
		return
	await _cups_frames(2)
	if not _cups_check(shell.screen == AppShell.SCREEN_CLUBS,
			"save returned to the club list (screen=%s)" % str(shell.screen)):
		return
	_cups_check(shell.clubs.banner_text == "✓ Saved \"%s\"" % CLUB_NAME,
		"saved banner is %s" % shell.clubs.banner_text)
	_cups_check(shell.clubs._banner.visible, "the saved banner did not show")
	var listed: Array = CustomClubStore.list().get("clubs", [])
	for raw in listed:
		var club: Dictionary = (raw as Dictionary).get("club", {})
		if str((club.get("identity", {}) as Dictionary).get("name", "")) == CLUB_NAME:
			club_id = str(club.get("id", ""))
	_cups_check(club_id != "", "the saved custom club is not in CustomClubStore.list()")
	if club_id == "":
		return
	if not _tap("edit:" + club_id):
		return
	await _cups_frames(1)
	if not _cups_check(shell.screen == AppShell.SCREEN_CLUB_EDIT,
			"edit:<id> opened the club wizard (screen=%s)" % str(shell.screen)):
		return
	draft = shell.wizard_flow.draft
	if not _cups_check(draft != null, "the edit club wizard has no draft"):
		return
	_cups_check(not draft.is_new, "the edit draft marks itself as new")
	_edit_field(draft, "identity/nickname", CLUB_NICKNAME)
	_cups_check(str(draft.read("identity/nickname")) == CLUB_NICKNAME,
		"nickname typed as %s" % str(draft.read("identity/nickname")))
	_cups_check(draft.dirty(), "editing the nickname left the draft clean")
	if not _tap("save"):
		return
	await _cups_frames(2)
	_cups_check(shell.screen == AppShell.SCREEN_CLUBS, "the club edit save returned to the list")
	var stored := CustomClubStore.read(club_id)
	_cups_check(bool(stored.get("ok", false)), "the edited club no longer reads: %s"
		% str(stored.get("errors", [])))
	_cups_check(str(((stored.get("club", {}) as Dictionary).get("identity", {})
		as Dictionary).get("nickname", "")) == CLUB_NICKNAME,
		"the edited nickname did not persist")
	if not _tap("back"):
		return
	await _cups_frames(1)
	_cups_check(shell.screen == AppShell.SCREEN_MENU,
		"BACK from Custom Clubs returned to the menu (screen=%s)" % str(shell.screen))


func _phase_b() -> void:
	_cups_phase("phase-b-custom-cup-wizard")
	if not _menu_press("custom_competitions"):
		_fail("custom_competitions menu door did not respond")
		return
	await _cups_frames(2)
	if not _cups_check(shell.screen == AppShell.SCREEN_COMPETITIONS,
			"custom_competitions opened the list (screen=%s)" % str(shell.screen)):
		return
	if not _tap("new"):
		return
	await _cups_frames(1)
	if not _cups_check(shell.screen == AppShell.SCREEN_COMP_EDIT,
			"NEW COMPETITION opened the wizard (screen=%s)" % str(shell.screen)):
		return
	var draft: CustomCompetitionDraft = shell.comps_flow.editor.draft
	if not _cups_check(draft != null, "the competition wizard has no draft"):
		return
	if not _tap("act:kind=cup"):
		return
	_cups_check(draft.kind() == "cup", "act:kind=cup left kind %s" % draft.kind())
	_cups_check(draft.steps() == CustomCompetitionDraft.CUP_STEPS,
		"a cup uses steps %s" % str(draft.steps()))
	_cups_check(shell.comp_wizard.rail.size() == 5, "the cup rail is not five steps")
	_edit_field(draft, "identity/name", CUP_NAME)
	_edit_field(draft, "identity/short", CUP_SHORT)
	_edit_field(draft, "identity/code", CUP_CODE)
	_cups_check(str(draft.read("identity/name")) == CUP_NAME,
		"cup name typed as %s" % str(draft.read("identity/name")))
	_cups_check(str(draft.read("identity/short")) == CUP_SHORT,
		"cup short name typed as %s" % str(draft.read("identity/short")))
	_cups_check(str(draft.read("identity/code")) == CUP_CODE,
		"cup code typed as %s" % str(draft.read("identity/code")))
	_tap("step:2")
	_cups_check(draft.step_name() == "Format", "step:2 did not open Format (%s)" % draft.step_name())
	var rounds := (draft.rules().get("rounds", []) as Array).size()
	_cups_check(rounds == 3, "the blank cup opened with %d rounds, not 3" % rounds)
	_tap("act:add_round")
	_cups_check((draft.rules().get("rounds", []) as Array).size() == 4,
		"act:add_round did not add a round")
	_cups_check(CustomCompetitionCupRules.arithmetic(draft.rules()).is_empty(),
		"the added round broke the bracket arithmetic: %s"
		% str(CustomCompetitionCupRules.arithmetic(draft.rules())))
	_tap("act:drop_round")
	_cups_check((draft.rules().get("rounds", []) as Array).size() == 3,
		"act:drop_round did not return to three rounds")
	_cups_check(CustomCompetitionCupRules.arithmetic(draft.rules()).is_empty(),
		"the dropped round broke the bracket arithmetic: %s"
		% str(CustomCompetitionCupRules.arithmetic(draft.rules())))
	var extra_before := bool((draft.rules()["rounds"][0] as Dictionary).get("extra_time", false))
	_tap("act:flag=0/extra_time")
	_cups_check(bool((draft.rules()["rounds"][0] as Dictionary).get("extra_time", false))
		!= extra_before, "act:flag=0/extra_time did not toggle")
	_tap("act:flag=0/extra_time")
	_cups_check(bool((draft.rules()["rounds"][0] as Dictionary).get("extra_time", false))
		== extra_before, "act:flag=0/extra_time did not toggle back")
	_tap("inc:rules/rounds/0/legs")
	_cups_check(int((draft.rules()["rounds"][0] as Dictionary).get("legs", 1)) == 2,
		"inc:rules/rounds/0/legs did not reach two legs")
	_cups_check(_editor_door("act:flag=0/away_goals") != null,
		"two-legged QF kept no away-goals toggle")
	_tap("dec:rules/rounds/0/legs")
	_cups_check(int((draft.rules()["rounds"][0] as Dictionary).get("legs", 1)) == 1,
		"dec:rules/rounds/0/legs did not return to one leg")
	_cups_check(_editor_door("act:flag=0/away_goals") == null,
		"one-legged QF still shows the away-goals toggle")
	_tap("step:3")
	_cups_check(draft.step_name() == "Clubs", "step:3 did not open Clubs (%s)" % draft.step_name())
	_cups_check((draft.club.get("participants", []) as Array).size() == 8,
		"the blank cup did not start with eight clubs")
	_tap("act:slot=0")
	_cups_check(draft.slot == 0, "act:slot=0 did not select the first club")
	_tap("act:drop")
	_cups_check((draft.club.get("participants", []) as Array).size() == 7,
		"act:drop did not remove the inline club")
	_tap("next:ui/saved")
	_cups_check(str(draft.ui.get("saved", "")) == club_id,
		"next:ui/saved selected %s, not %s" % [str(draft.ui.get("saved", "")), club_id])
	_tap("act:add_saved")
	var slots: Array = draft.club.get("participants", [])
	_cups_check(slots.size() == 8, "act:add_saved left %d clubs, not 8" % slots.size())
	var linked := false
	for raw in slots:
		var slot: Dictionary = raw
		if str(slot.get("kind", "")) == "custom_club" \
				and str(slot.get("custom_club_id", "")) == club_id:
			linked = true
	_cups_check(linked, "the saved custom club joined the participant list")
	var sources: Array = draft.club.get("entrant_sources", [])
	_cups_check(not sources.is_empty()
		and str((sources[0] as Dictionary).get("kind", "")) == "explicit_clubs",
		"the cup lost its explicit QF entrant source")
	if not sources.is_empty():
		_cups_check((sources[0] as Dictionary).get("clubs", []).has(club_id),
			"the saved custom club was not added to the QF entrant source")
		_cups_check(((sources[0] as Dictionary).get("clubs", []) as Array).size() == 8,
			"the QF entrant source is not eight clubs")
	_tap("step:4")
	_cups_check(draft.step_name() == "Review", "step:4 did not open Review (%s)" % draft.step_name())
	_cups_check(bool(draft.check()["ok"]), "the custom cup draft is invalid: %s"
		% str(draft.check()["errors"]))
	_cups_check(not shell.comp_wizard._save.disabled, "save is disabled on a valid cup")
	cup_id = str(draft.club.get("id", ""))
	_cups_check(cup_id != "", "the cup draft has no id")
	if not _tap("save"):
		return
	await _cups_frames(2)
	if not _cups_check(shell.screen == AppShell.SCREEN_COMPETITIONS,
			"cup save returned to the competition list (screen=%s)" % str(shell.screen)):
		return
	var card := {}
	for raw in shell.comps.competitions:
		var row: Dictionary = raw
		if str(row.get("id", "")) == cup_id:
			card = row
	_cups_check(not card.is_empty(), "the saved cup card is missing")
	if not card.is_empty():
		var detail := str(card.get("detail", ""))
		_cups_check(detail.begins_with("CUP"), "the cup card detail is %s" % detail)
		_cups_check(detail.contains("8 clubs"), "the cup card misses 8 clubs: %s" % detail)
		_cups_check(detail.contains("3 rounds"), "the cup card misses 3 rounds: %s" % detail)
	if not _tap("edit:" + cup_id):
		return
	await _cups_frames(1)
	if not _cups_check(shell.screen == AppShell.SCREEN_COMP_EDIT,
			"edit:<cup_id> opened the cup wizard (screen=%s)" % str(shell.screen)):
		return
	draft = shell.comps_flow.editor.draft
	if not _cups_check(draft != null, "the cup edit wizard has no draft"):
		return
	_edit_field(draft, "identity/short", CUP_SHORT_EDITED)
	_cups_check(draft.dirty(), "editing the cup short name left the draft clean")
	if not _tap("save"):
		return
	await _cups_frames(2)
	_cups_check(shell.screen == AppShell.SCREEN_COMPETITIONS, "the cup edit save returned to the list")
	var stored_cup := CustomCompetitionStore.read(cup_id)
	_cups_check(bool(stored_cup.get("ok", false)), "the cup no longer reads: %s"
		% str(stored_cup.get("errors", [])))
	_cups_check(str(((stored_cup.get("competition", {}) as Dictionary).get("identity", {})
		as Dictionary).get("short", "")) == CUP_SHORT_EDITED,
		"the edited cup short name did not persist")
	if not _tap("edit:" + cup_id):
		return
	await _cups_frames(1)
	draft = shell.comps_flow.editor.draft
	_cups_check(draft != null, "the dirty-leave cup draft is missing")
	if draft == null:
		return
	_edit_field(draft, "identity/name", CUP_NAME + " X")
	_cups_check(draft.dirty(), "the dirty-leave edit did not dirty the cup draft")
	_tap("back")
	await _cups_frames(1)
	if not _cups_check(shell.screen == AppShell.SCREEN_CONFIRM,
			"BACK on a dirty cup did not ask to discard (screen=%s)" % str(shell.screen)):
		return
	_cups_check(shell.confirm.title == "DISCARD CHANGES?",
		"the discard dialog title is %s" % shell.confirm.title)
	if not _confirm_press("cancel"):
		return
	await _cups_frames(1)
	_cups_check(shell.screen == AppShell.SCREEN_COMP_EDIT,
		"cancelling the discard left the editor (screen=%s)" % str(shell.screen))
	_cups_check(shell.comps_flow.editor.draft != null and shell.comps_flow.editor.draft.dirty(),
		"cancelling the discard dropped the unsaved edits")
	_tap("back")
	await _cups_frames(1)
	if not _cups_check(shell.screen == AppShell.SCREEN_CONFIRM,
			"the second BACK did not ask to discard (screen=%s)" % str(shell.screen)):
		return
	if not _confirm_press("confirm"):
		return
	await _cups_frames(2)
	_cups_check(shell.screen == AppShell.SCREEN_COMPETITIONS,
		"confirming the discard did not return to the list (screen=%s)" % str(shell.screen))
	var after_discard := CustomCompetitionStore.read(cup_id)
	_cups_check(str(((after_discard.get("competition", {}) as Dictionary).get("identity", {})
		as Dictionary).get("name", "")) == CUP_NAME,
		"discarding the edit wrote the unsaved cup name")
	if not _tap("back"):
		return
	await _cups_frames(1)
	_cups_check(shell.screen == AppShell.SCREEN_MENU,
		"BACK from Custom Competitions returned to the menu (screen=%s)" % str(shell.screen))


func _phase_c() -> void:
	_cups_phase("phase-c-new-league-and-surfaces")
	if not _menu_press("new_league"):
		_fail("new_league menu door did not respond")
		return
	await _cups_frames(3)
	screen = league.screen
	if not _cups_check(screen != null and str(screen.mode) == LeagueScreen.MODE_WIZARD,
			"New League opened the wizard (mode=%s)" % (str(screen.mode) if screen != null else "none")):
		return
	if LeagueWizardActions.cups_on(screen).has("England"):
		screen.click("wcups:England")
	for key in ["uefa", "conmebol", "afc"]:
		if bool(screen.state.wizard.get(key, false)):
			screen.click("w" + key)
	_cups_check(not LeagueWizardActions.cups_on(screen).has("England"),
		"English domestic cups stayed on for the lean save")
	for key in ["uefa", "conmebol", "afc"]:
		_cups_check(not bool(screen.state.wizard.get(key, false)),
			"%s stayed on for the lean save" % key)
	screen.click("wcustom:" + cup_id)
	_cups_check(LeagueWizardCustom.selected_ids(screen.state.wizard).has(cup_id),
		"wcustom:<cup_id> did not select the custom cup")
	var cup_ref := CustomCompetitionSchema.ref_for(cup_id)
	var comps := LeagueWizardActions.competitions_of(screen)
	_cups_check(comps.has("PL"), "the wizard lost the Premier League")
	_cups_check(comps.has(cup_ref), "the wizard competitions miss the custom cup ref %s" % cup_ref)
	screen.click("name")
	_clear_screen_text(screen.state.wizard, "name")
	_screen_type(SAVE_NAME)
	await _cups_frames(1)
	_cups_check(str(screen.state.wizard.get("name", "")) == SAVE_NAME,
		"wizard name typed as %s" % str(screen.state.wizard.get("name", "")))
	screen.state.wizard["seed"] = SEED
	await _cups_click(LeagueBusy.CREATE)
	await _cups_frames(2)
	if not _cups_check(str(screen.mode) == LeagueModes.MODE_PLACE,
			"CREATE SEASON skipped Place Custom Clubs (mode=%s)" % str(screen.mode)):
		return
	var place_view: Dictionary = screen.current_view()
	_cups_check(int(place_view.get("hidden", 0)) == 1,
		"placement hides %d participant clubs, not 1" % int(place_view.get("hidden", 0)))
	_cups_check((place_view.get("customs", []) as Array).is_empty(),
		"the participant custom club stayed available in placement")
	_cups_check(str(place_view.get("hidden_note", "")).contains("1 CLUB HIDDEN"),
		"the hidden participant note is missing: %s" % str(place_view.get("hidden_note", "")))
	_cups_check(LeaguePlaceDoors.placements_of(screen).is_empty(),
		"placements started non-empty")
	screen.click("place:skip")
	LeagueBusy.run_to_end(screen)
	await _cups_frames(2)
	if not _cups_check(screen.season != null, "the season was not created: %s"
			% str(screen.state.wizard.get("error", ""))):
		return
	if str(screen.mode) == "setup":
		await _cups_click("setup:skip")
		await _cups_frames(1)
	season = screen.season
	save = season.save
	slug = str(save.slug)
	_cups_check(str(save.meta.get("seed", "")) == str(SEED),
		"the New League save did not carry the fixed seed: %s"
		% str(save.meta.get("seed", "")))
	_cups_check(int(season.rng.seed) == SEED,
		"the season RNG seed is %d, not %d" % [int(season.rng.seed), SEED])
	_cups_check(str(screen.mode) == LeagueScreen.MODE_HUB,
		"the new save landed on the hub (mode=%s)" % str(screen.mode))
	cup_cid = CustomCompetitionInstall.internal_id(cup_id)
	_cups_check(LeagueCupActive.ids(save).has(cup_cid),
		"the custom cup %s is not active: %s" % [cup_cid, str(LeagueCupActive.ids(save))])
	var comp_row: Dictionary = PLRepository.shared().competition(cup_cid)
	_cups_check(str(comp_row.get("name", "")) == CUP_NAME,
		"the stored cup name is %s" % str(comp_row.get("name", "")))
	_cups_check(str(comp_row.get("short_name", "")) == "HKC",
		"the stored cup code is %s" % str(comp_row.get("short_name", "")))
	var double_use := CustomClubRewrite.apply(save, [{"slot_id": "ENG-ARS1",
		"custom_club_id": club_id}])
	_cups_check(not bool(double_use.get("ok", true)),
		"a participant custom club was also accepted by Place Custom Clubs")
	LeaguePanelDoors.nav(screen, "cups")
	_cups_check(str(screen.mode) == LeagueScreen.MODE_CUPS,
		"the cups screen did not open (mode=%s)" % str(screen.mode))
	var cards: Array = LeagueCupView.cups(season)
	var found_cup := false
	for raw in cards:
		if str((raw as Dictionary).get("id", "")) == cup_cid:
			found_cup = true
	_cups_check(found_cup, "LeagueCupView.cups misses %s" % cup_cid)
	screen.click("cup:" + cup_cid)
	_cups_check(str(screen.mode) == LeagueScreen.MODE_CUP,
		"cup:<cid> did not open the cup sheet (mode=%s)" % str(screen.mode))
	var cup_view: Dictionary = screen.current_view()
	_cups_check(not cup_view.is_empty(), "the cup sheet view is empty")
	screen.click("cupbracket:" + cup_cid)
	_cups_check(str(screen.mode) == LeagueScreen.MODE_BRACKET,
		"cupbracket:<cid> did not open the bracket (mode=%s)" % str(screen.mode))
	_cups_check(not screen.current_view().is_empty(), "the bracket view is empty")
	screen.click("nav:fixtures")
	await _cups_frames(1)
	_cups_check(str(screen.mode) == LeagueScreen.MODE_HUB,
		"nav:fixtures did not return to the hub (mode=%s)" % str(screen.mode))
	EntitySearch.invalidate()
	var found_search_cup := false
	for raw in EntitySearch.run(CUP_NAME):
		var row: Dictionary = raw
		if str(row.get("id", "")) == cup_cid:
			found_search_cup = true
	_cups_check(found_search_cup, "EntitySearch misses %s (%s)" % [CUP_NAME, cup_cid])
	var found_search_club := false
	for raw in EntitySearch.run(CLUB_NAME):
		var row: Dictionary = raw
		if str(row.get("type", "")) == EntitySearch.CLUB \
				and str(row.get("name", "")) == CLUB_NAME:
			found_search_club = true
	_cups_check(found_search_club, "EntitySearch misses %s" % CLUB_NAME)
	var page := WikiCup.page(cup_cid)
	_cups_check(str(page.get("title", "")) == CUP_NAME.to_upper(),
		"WikiCup title is %s" % str(page.get("title", "")))
	var facts: Dictionary = {}
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) == "kv":
			for item in (block as Dictionary).get("items", []):
				var pair: Array = item
				facts[str(pair[0])] = str(pair[1])
	_cups_check(str(facts.get("ROUNDS", "")) == "3",
		"WikiCup ROUNDS is %s, not 3" % str(facts.get("ROUNDS", "")))
	var has_bracket := false
	var has_fixtures := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section" and str(row.get("text", "")) == "BRACKET":
			has_bracket = true
		if str(row.get("k", "")) == "section" \
				and str(row.get("text", "")) == "FIXTURES AHEAD":
			has_fixtures = true
	_cups_check(has_bracket, "WikiCup misses the bracket section")
	_cups_check(has_fixtures, "WikiCup misses the fixtures-ahead section")
	var index_hit := false
	for raw in WikiCompetitions.index(cup_cid).get("items", []):
		var item: Dictionary = raw
		if str(item.get("text", "")) == "HKC":
			index_hit = true
	_cups_check(index_hit, "WikiCompetitions.index misses the custom cup code")


func _phase_d() -> void:
	_cups_phase("phase-d-season-one-and-rollover")
	save.put_meta(MarketTick.AI_KEY, "off")
	save.put_meta(JobTick.ENABLED_KEY, "off")
	var steps := 0
	while steps < MAX_ADVANCES:
		if _over_budget():
			_fail("wall budget exceeded during Season 1")
			break
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s" % str(save.current_date()))
			break
		if bool(step.get("complete", false)) or save.status() == "complete":
			break
		steps += 1
		if steps % 25 == 0:
			print("CUSTOM_CUPS_E2E season1 step=%d date=%s wall=%.1fs" % [steps,
				str(save.current_date()), _elapsed_sec()])
	save.put_meta(MarketTick.AI_KEY, "on")
	save.put_meta(JobTick.ENABLED_KEY, "on")
	print("CUSTOM_CUPS_E2E simulated %d steps to %s" % [steps, str(save.current_date())])
	if not _cups_check(save.status() == "complete", "Season 1 did not complete"):
		return
	var expected := {"QF": 4, "SF": 2, "F": 1}
	var field := {}
	for round_id in expected.keys():
		var ties := _cup_ties(cup_cid, str(round_id))
		_cups_check(ties.size() == int(expected[round_id]),
			"%s has %d ties, not %d" % [str(round_id), ties.size(),
				int(expected[round_id])])
		for raw in ties:
			var tie: Dictionary = raw
			_cups_check(str(tie.get("winner_club_id", "")) != "",
				"%s tie %s was not played" % [str(round_id), str(tie.get("tie_index", ""))])
			if str(round_id) == "QF":
				field[str(tie["home_club_id"])] = true
				field[str(tie["away_club_id"])] = true
	_cups_check(field.size() == 8, "the QF field has %d clubs, not 8" % field.size())
	season_one_winner = LeagueCupState.winner(cup_cid)
	season_one_runner = LeagueCupState.runner_up(cup_cid)
	_cups_check(season_one_winner != "" and season_one_runner != "",
		"the cup did not crown a winner and runner-up")
	_cups_check(season_one_winner != season_one_runner,
		"the winner and runner-up are the same club")
	_cups_check(field.has(season_one_winner), "the cup winner is not from the 8-club field")
	_cups_check(field.has(season_one_runner), "the runner-up is not from the 8-club field")
	var honour := LeagueCupState.honours(cup_cid)
	season_one_winner_name = str(honour.get("winner_name", ""))
	_cups_check(season_one_winner_name != "" and str(honour.get("winner", "")) == season_one_winner,
		"LeagueCupState.honours misses the winner: %s" % str(honour))
	_cups_check(str(honour.get("runner_up", "")) == season_one_runner,
		"LeagueCupState.honours misses the runner-up: %s" % str(honour))
	_cups_check(bool(LeagueCupView.card(season, cup_cid).get("complete", false)),
		"LeagueCupView.card is not complete after the final")
	var cup_page := WikiCup.page(cup_cid)
	_cups_check(str(cup_page.get("subtitle", "")) == "WINNER  ·  %s" % season_one_winner_name,
		"WikiCup subtitle is %s" % str(cup_page.get("subtitle", "")))
	for row in LeagueCup.rounds(cup_cid):
		season_one_dates.append(str((row as Dictionary).get("date", "")))
	var result: Dictionary = SeasonRollover.apply(season)
	if not _cups_check(bool(result.get("ok", false)), "the rollover refused: %s" % str(result)):
		return
	var hemisphere := str(result.get("hemisphere", ""))
	var rolled_index: int = SeasonHemisphereRollover.index_of(save, hemisphere) \
		if hemisphere != "" else save.season_index()
	_cups_check(rolled_index == 1, "the rollover landed on Season %d, not Season 2"
		% rolled_index)
	print("CUSTOM_CUPS_E2E rollover hemisphere=%s index=%d meta_index=%d" % [
		hemisphere, rolled_index, save.season_index()])
	var after_honour := LeagueCupState.honours(cup_cid)
	print("CUSTOM_CUPS_E2E after rollover honours=%s" % str(after_honour))
	var archived := _archived_cup_honour(cup_cid, season_one_winner)
	print("CUSTOM_CUPS_E2E archived honour rows=%s" % str(archived))
	_cups_check(not archived.is_empty(),
		"Season 1's custom cup winner was not archived in honours history")
	if not archived.is_empty():
		var archived_row: Dictionary = archived[archived.size() - 1]
		_cups_check(int(archived_row.get("season_index", -1)) == 0,
			"the archived honour carries season_index %s" % str(archived_row.get(
				"season_index", "")))
		_cups_check(str(archived_row.get("runner_up_club_id", "")) == season_one_runner,
			"the archived honour lost the runner-up")
	_cups_check(LeagueCupActive.ids(save).has(cup_cid),
		"the custom cup left LeagueCupActive.ids after rollover")
	var shifted: Array = []
	for raw in LeagueCup.rounds(cup_cid):
		shifted.append(str((raw as Dictionary).get("date", "")))
	_cups_check(shifted.size() == season_one_dates.size(),
		"the rollover changed the round count (%d -> %d)" % [season_one_dates.size(),
			shifted.size()])
	for i in range(mini(shifted.size(), season_one_dates.size())):
		_cups_check(_plus_one_year(str(season_one_dates[i])) == str(shifted[i]),
			"round %d date %s did not shift to %s" % [i, str(season_one_dates[i]),
				_plus_one_year(str(season_one_dates[i]))])
	var season_two_pool := LeagueCup.entrants(cup_cid, "QF")
	_cups_check(season_two_pool.size() == 8,
		"the Season 2 entrant pool has %d clubs, not 8" % season_two_pool.size())
	var qf_steps := 0
	while qf_steps < MAX_QF_ADVANCES and not LeagueCup.round_complete(cup_cid, "QF"):
		if _over_budget():
			_fail("wall budget exceeded during Season 2 QF")
			break
		var step: Dictionary = season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused in Season 2 at %s" % str(save.current_date()))
			break
		if bool(step.get("complete", false)):
			break
		qf_steps += 1
		if qf_steps % 25 == 0:
			print("CUSTOM_CUPS_E2E season2-qf step=%d date=%s wall=%.1fs" % [qf_steps,
				str(save.current_date()), _elapsed_sec()])
	_cups_check(LeagueCup.round_complete(cup_cid, "QF"),
		"Season 2 QF did not complete after %d steps" % qf_steps)
	for raw in _cup_ties(cup_cid, "QF"):
		var tie: Dictionary = raw
		_cups_check(int(tie.get("season_index", -1)) == 1,
			"a Season 2 QF tie carries season_index %s" % str(tie.get("season_index", "")))
		_cups_check(str(tie.get("winner_club_id", "")) != "",
			"a Season 2 QF tie was not played")


func _phase_e() -> void:
	_cups_phase("phase-e-reload-drift-and-delete")
	await _leave_to_menu()
	if not _menu_press("load_league"):
		_fail("load_league menu door did not respond")
		return
	await _cups_frames(2)
	if not _cups_check(str(screen.mode) == LeagueScreen.MODE_LOAD,
			"Load League opened (mode=%s)" % str(screen.mode)):
		return
	_cups_check(_load_slugs().has(slug), "the save is listed on Load League")
	await _cups_open_from_load(slug)
	if not _cups_check(screen.season != null, "a clean Season 2 save did not reopen: %s"
			% str(screen.state.load_error)):
		return
	season = screen.season
	save = season.save
	_cups_check(str(screen.state.load_error) == "", "a clean load raised a banner")
	_cups_check(_cups_drift_notice() == "", "a clean load showed a drift notice")
	_cups_check(LeagueCupActive.ids(save).has(cup_cid),
		"the clean reload lost the custom cup")
	_cups_check(_archived_cup_honour(cup_cid, season_one_winner).size() > 0,
		"the clean reload lost the archived Season 1 honour")
	await _leave_to_menu()
	var before := _cup_snapshot()
	if not _menu_press("custom_competitions"):
		_fail("custom_competitions menu door did not respond")
		return
	await _cups_frames(2)
	if not _tap("edit:" + cup_id):
		return
	await _cups_frames(1)
	var draft: CustomCompetitionDraft = shell.comps_flow.editor.draft
	if not _cups_check(draft != null, "the drift edit opened no cup draft"):
		return
	_edit_field(draft, "identity/name", CUP_NAME_EDITED)
	if not _tap("save"):
		return
	await _cups_frames(2)
	_cups_check(shell.screen == AppShell.SCREEN_COMPETITIONS,
		"the drift edit did not return to the competition list")
	var edited := CustomCompetitionStore.read(cup_id)
	_cups_check(str(((edited.get("competition", {}) as Dictionary).get("identity", {})
		as Dictionary).get("name", "")) == CUP_NAME_EDITED,
		"the wizard drift edit did not save the renamed cup")
	if not _tap("back"):
		return
	await _cups_frames(1)
	if not _menu_press("load_league"):
		_fail("Load League did not open after the drift edit")
		return
	await _cups_frames(2)
	await _cups_open_from_load(slug)
	if not _cups_check(screen.season != null, "the edited cup JSON blocked the load: %s"
			% str(screen.state.load_error)):
		return
	season = screen.season
	save = season.save
	var notice := _cups_drift_notice()
	_cups_check(notice.contains("\"%s\"" % CUP_NAME) and notice.contains("edited"),
		"no drift notice names the custom cup: %s" % notice)
	_cups_check(_cup_snapshot() == before,
		"loading an edited cup JSON mutated the save's cup data")
	screen.click("drift:dismiss")
	_cups_check(_cups_drift_notice() == "", "DISMISS kept the drift notice")
	await _leave_to_menu()
	if not _menu_press("load_league"):
		_fail("Load League did not open for the deleted-cup block")
		return
	await _cups_frames(2)
	CustomCompetitionStore.delete(cup_id)
	gate.allow_next("is missing", 4)
	await _cups_open_from_load(slug)
	var error := str(screen.state.load_error)
	_cups_check(str(screen.mode) == LeagueScreen.MODE_LOAD,
		"a blocked load left Load League (mode=%s)" % str(screen.mode))
	_cups_check(screen.season == null, "a blocked load kept a season attached")
	_cups_check(error.contains("\"%s\" is missing" % CUP_NAME),
		"the block did not name the missing competition: %s" % error)


func _editor_door(id: String) -> Control:
	var wizard: Control = null
	if shell.screen == AppShell.SCREEN_CLUB_EDIT:
		wizard = shell.wizard
	elif shell.screen == AppShell.SCREEN_COMP_EDIT:
		wizard = shell.comp_wizard
	if wizard == null:
		return null
	for entry in wizard.all_doors():
		if str(entry["id"]) == id:
			return entry["node"]
	for form in [wizard.get("inspector_form"), wizard.get("form")]:
		if form == null:
			continue
		var node: Control = form.doors.get(id, null)
		if node == null:
			continue
		form.scroll_by(-1.0e7)
		while not form._scroll_clip.get_global_rect().encloses(node.get_global_rect()) \
				and form.scroll < form.max_scroll():
			form.scroll_by(8.0)
		return node
	return null


func _door_node(id: String) -> Control:
	if shell == null:
		return null
	if shell.screen == AppShell.SCREEN_CLUBS and shell.clubs != null:
		var door: Control = shell.clubs.doors.get(id, null)
		if door != null:
			return door
		if id == "new":
			return shell.clubs._new
		if id == "back":
			return shell.clubs._back
		if id == "banner:dismiss":
			return shell.clubs._banner_close
		return null
	if shell.screen == AppShell.SCREEN_COMPETITIONS and shell.comps != null:
		var door: Control = shell.comps.doors.get(id, null)
		if door != null:
			return door
		if id == "new":
			return shell.comps._new
		if id == "back":
			return shell.comps._back
		if id == "banner:dismiss":
			return shell.comps._banner_close
		return null
	if shell.screen == AppShell.SCREEN_CLUB_EDIT or shell.screen == AppShell.SCREEN_COMP_EDIT:
		return _editor_door(id)
	return null


func _tap(id: String) -> bool:
	if shell == null:
		_fail("shell missing for tap %s" % id)
		return false
	var p := Vector2.ZERO
	if shell.screen == AppShell.SCREEN_MENU:
		var rect: Rect2 = shell.menu.rect_for(id)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			_fail("no menu door %s" % id)
			return false
		p = rect.get_center()
	elif shell.screen == AppShell.SCREEN_CONFIRM:
		var rect: Rect2 = shell.confirm.rect_for(id)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			_fail("no confirm door %s" % id)
			return false
		p = rect.get_center()
	else:
		var node := _door_node(id)
		if node == null:
			_fail("no door %s on %s" % [id, _where()])
			return false
		p = node.get_global_rect().get_center()
		if node.get_global_rect().size.x <= 0.0:
			_fail("door %s has zero size on %s" % [id, _where()])
			return false
	if not shell.click(p):
		_fail("click on door %s did not register on %s" % [id, _where()])
		return false
	return true


func _menu_press(id: String) -> bool:
	if shell == null or shell.menu == null:
		return false
	if shell.screen != AppShell.SCREEN_MENU:
		return false
	var rect: Rect2 = shell.menu.rect_for(id)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	return bool(shell.click(rect.get_center()))


func _confirm_press(id: String) -> bool:
	if shell == null or shell.confirm == null or shell.screen != AppShell.SCREEN_CONFIRM:
		return false
	var rect: Rect2 = shell.confirm.rect_for(id)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return false
	return bool(shell.click(rect.get_center()))


func _where() -> String:
	if shell == null:
		return "none"
	if shell.screen == AppShell.SCREEN_CLUB_EDIT and shell.wizard_flow.draft != null:
		return "club step %d" % shell.wizard_flow.draft.step
	if shell.screen == AppShell.SCREEN_COMP_EDIT and shell.comps_flow.editor.draft != null:
		return "cup step %d" % shell.comps_flow.editor.draft.step
	return str(shell.screen)


func _edit_field(draft: CustomClubDraft, path: String, text: String) -> void:
	if not _tap("edit:" + path):
		return
	_cups_check(draft.focus == path, "edit:%s did not focus the field (focus=%s)" % [path,
		draft.focus])
	for i in range(draft.text_of(path).length()):
		_key(KEY_BACKSPACE)
	_type(text)
	_key(KEY_ENTER)
	_cups_check(draft.focus == "", "Enter did not blur %s" % path)


func _type(text: String) -> void:
	for ch in text:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = ch.unicode_at(0)
		shell.handle_input(event, Vector2.ZERO)


func _key(code: int) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	shell.handle_input(event, Vector2.ZERO)


func _screen_type(text: String) -> void:
	for i in range(text.length()):
		screen.text_key(0, text.unicode_at(i))


func _clear_screen_text(state, key: String) -> void:
	var guard := 0
	while guard < 48:
		guard += 1
		var value = state.get(key)
		if value == null or str(value) == "":
			break
		screen.key(KEY_BACKSPACE)


func _cups_click(id: String) -> void:
	if screen == null:
		_fail("screen missing for click %s" % id)
		return
	if LeagueBusy.busy(screen):
		LeagueBusy.run_to_end(screen)
		await process_frame
	screen.click(id)
	await process_frame
	if LeagueBusy.busy(screen):
		LeagueBusy.run_to_end(screen)
		await process_frame


func _leave_to_menu() -> void:
	if main != null and main.menus != null:
		main.menus.open_menu()
		await _cups_frames(2)
	shell = main.menus.shell if main != null and main.menus != null else shell
	if shell != null:
		_cups_check(shell.screen == AppShell.SCREEN_MENU,
			"main menu open after leaving the season (screen=%s)" % str(shell.screen))


func _cups_open_from_load(target_slug: String) -> void:
	await _cups_click("open:" + target_slug)
	await _cups_frames(2)


func _load_slugs() -> Array:
	var out: Array = []
	for raw in screen.state.saves:
		out.append(str((raw as Dictionary).get("slug", "")))
	return out


func _cups_drift_notice() -> String:
	if screen == null or screen.season == null:
		return ""
	screen.mode = LeagueModes.MODE_HUB
	screen.refresh()
	return str(screen.current_view().get("drift_notice", ""))


func _cup_ties(competition_id: String, round_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "ORDER BY tie_index;", [competition_id, round_id])


func _archived_cup_honour(competition_id: String, winner_club_id: String) -> Array:
	var out: Array = []
	for raw in LeagueCupState.honours_history(competition_id):
		var row: Dictionary = raw
		if str(row.get("winner_club_id", "")) == winner_club_id:
			out.append(row)
	return out


func _cup_snapshot() -> String:
	var comps := PLDatabase.rows("SELECT * FROM competition WHERE id = ? ORDER BY id;",
		[cup_cid])
	var clubs := PLDatabase.rows(
		"SELECT * FROM club WHERE competition_id = ? ORDER BY id;", [cup_cid])
	var members := PLDatabase.rows(
		"SELECT * FROM competition_member WHERE competition_id = ? "
		+ "ORDER BY member_kind, member_id, role;", [cup_cid])
	return JSON.stringify([comps, clubs, members])


func _plus_one_year(date: String) -> String:
	var parts := date.split("-")
	if parts.size() < 3:
		return date
	return "%04d-%s-%s" % [int(parts[0]) + 1, str(parts[1]), str(parts[2])]
