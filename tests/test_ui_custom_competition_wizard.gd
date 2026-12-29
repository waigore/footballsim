extends GdToolsTest


const EXAMPLE := "res://data/custom_competition_example.json"
const CLUB := "res://data/custom_club_example.json"
const DESK := Vector2(1600, 900)
const PHONES := [Vector2(913, 411), Vector2(411, 914), Vector2(400, 820)]

var folder := ""
var clubs_folder := ""
var shell: AppShell = null
var example: Dictionary = {}
var club: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	club = JSON.parse_string(FileAccess.get_file_as_string(CLUB))
	folder = TestScratch.new_dir("ui_comp_wizard")
	clubs_folder = TestScratch.new_dir("ui_comp_wizard_clubs")
	CustomCompetitionStore.dir = folder
	CustomClubStore.dir = clubs_folder
	shell = AppShell.new()
	shell.prefs_path = TestScratch.file("ui_comp_wizard.cfg")
	add_child(shell)
	shell.set_anchors_preset(Control.PRESET_TOP_LEFT)
	shell.size = DESK


func after_all() -> void:
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)
	TestScratch.release(clubs_folder)
	if is_instance_valid(shell):
		shell.queue_free()


func before_each() -> void:
	TestScratch.clear(folder)
	TestScratch.clear(clubs_folder)
	CustomClubStore.write(club)
	shell.size = DESK
	shell.ui_scale = 1.0
	shell.touch = false
	shell.state.confirm_action = "quit"
	shell.confirm.close()
	shell.nav.open_menu(false, false)


func _flow() -> CustomCompetitionWizardFlow:
	return shell.comps_flow.editor


func _new() -> CustomCompetitionDraft:
	shell.comps_flow.open()
	shell.comps_flow.press("new")
	return _flow().draft


func _edit() -> CustomCompetitionDraft:
	assert_true(CustomCompetitionStore.write(example)["ok"], "the example did not save")
	shell.comps_flow.open()
	shell.comps_flow.press("edit:" + str(example["id"]))
	return _flow().draft


func _go(name: String) -> void:
	var draft := _flow().draft as CustomCompetitionDraft
	_flow().press("step:%d" % draft.steps().find(name))


func _tap(id: String) -> void:
	var node: Control = _door(id)
	assert_true(node != null, "no door %s on %s" % [id, _flow().draft.step_name()])
	if node != null:
		shell.click(node.get_global_rect().get_center())


func _door(id: String) -> Control:
	var wizard := shell.comp_wizard
	for entry in wizard.all_doors():
		if str(entry["id"]) == id:
			return entry["node"]
	var node: Control = wizard.form.doors.get(id, null)
	if node != null:
		wizard.form.scroll = 0.0
		wizard.form.scroll_by(float(node.get_parent().get_meta("rest_y", 0.0)) - 8.0)
	return node


func _labels() -> String:
	var out: Array = []
	for row in shell.comp_wizard.form.rows:
		out.append("%s %s" % [(row as Dictionary).get("label", ""), (row as Dictionary).get("value", "")])
	return "\n".join(out)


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


func test_new_opens_a_valid_blank_league_with_seven_steps() -> void:
	var draft := _new()
	assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT, "NEW did not open the builder")
	assert_true(draft.title().begins_with("NEW COMPETITION: NEW COMPETITION"), draft.title())
	assert_eq(shell.comp_wizard.rail.size(), 7, "the league rail is not seven steps")
	assert_true(shell.comp_wizard.wide_layout(), "the desk did not use two panes")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	assert_false(shell.comp_wizard._save.disabled, "a valid blank could not save")
	assert_true(shell.comp_wizard._lines.text.contains("STRUCTURE"), "no live structure preview")
	_tap("edit:identity/code")
	for i in range(5):
		_key(KEY_BACKSPACE)
	_type("bx9")
	_key(KEY_ENTER)
	assert_eq(draft.read("identity/code"), "BX9", "the code did not upper-case")
	_key(KEY_RIGHT)
	assert_eq(draft.step_name(), "Link", "Right did not advance")
	_tap("step:6")
	assert_false(shell.comp_wizard.form.doors.has("save"), "the review kept the duplicate SAVE COMPETITION")
	assert_false(shell.comp_wizard._next.visible, "the review footer is still visible")
	assert_eq(shell.comp_wizard._next.text, "NEXT STEP  ›",
		"the hidden review footer was relabelled")
	assert_true(shell.comp_wizard._save.visible, "the header save is hidden")
	assert_false(shell.comp_wizard._save.disabled, "the header save is disabled")
	assert_eq(shell.comp_wizard._save.text, "SAVE COMPETITION", "wrong header save text")
	assert_true(_labels().contains("CHECKLIST"), "the review has no checklist")
	_tap("save")
	assert_false(draft.dirty(), "save left the draft dirty")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "save did not return to the list")
	assert_eq(shell.comps.banner_text, "✓ Saved \"New Competition\"", "no saved banner")
	assert_eq(CustomCompetitionStore.list()["competitions"].size(), 1, "save did not write")


func test_kind_and_closed_shape_skip_irrelevant_steps() -> void:
	var draft := _new()
	_tap("act:kind=cup")
	assert_eq(draft.steps(), CustomCompetitionDraft.CUP_STEPS, "a cup kept league steps")
	assert_eq(shell.comp_wizard.rail.size(), 5, "the cup rail is not five steps")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_tap("act:kind=supercup")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_tap("act:kind=league")
	_go("Format")
	_tap("act:shape=closed")
	assert_false(draft.steps().has("Pro/Rel"), "a closed league kept Pro/Rel")
	assert_eq(shell.comp_wizard.rail.size(), 6, "the rail did not drop Pro/Rel")
	_tap("act:shape=round_robin")
	assert_true(draft.steps().has("Pro/Rel"), "Pro/Rel did not come back")


func test_templates_clone_shipped_competitions_and_save() -> void:
	var draft := _new()
	var name := draft.text_of("identity/name")
	_tap("next:ui/template")
	assert_ne(str(draft.ui["template"]), "", "the template picker did not move")
	_tap("act:template")
	assert_eq(draft.text_of("identity/name"), name, "the template overwrote the name")
	assert_eq(str(draft.club["id"]), str(_flow().draft.club["id"]), "the id changed")
	_go("Clubs")
	_tap("act:generate")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	for kind in ["cup", "supercup"]:
		var fresh := _new()
		_tap("act:kind=" + kind)
		fresh.ui["template"] = str(CustomCompetitionEdits.templates(fresh)[1])
		assert_true(CustomCompetitionActions.apply(fresh, [], "act:template"), "%s template" % kind)
		CustomCompetitionActions.apply(fresh, [], "act:autofill")
		assert_true(bool(fresh.check()["ok"]), "%s: %s" % [kind, str(fresh.check()["errors"])])
		_flow().discard()


func test_every_league_archetype_validates_once_slots_are_filled() -> void:
	var draft := _new()
	_go("Format")
	for id in CustomCompetitionFormats.PRESETS:
		draft.write("ui/preset", id)
		var slots: Array = draft.club["participants"]
		slots.resize(mini(slots.size(), CustomCompetitionLeagueRules.total(draft.rules())))
		CustomCompetitionActions.apply(draft, [], "act:generate")
		var errors: Array = draft.check()["errors"]
		assert_true(errors.is_empty(), "%s: %s" % [id, str(errors)])
	assert_eq(CustomCompetitionFormats.shape(draft.rules()), "closed", "the last preset drifted")


func test_format_controls_and_advanced_options() -> void:
	var draft := _new()
	_go("Format")
	_tap("inc:rules/clubs")
	assert_eq(int(draft.rules()["clubs"]), 9, "clubs did not step")
	assert_eq(int(draft.rules()["matchdays"]), 18, "matchdays did not follow the clubs")
	_tap("act:shape=groups")
	assert_true(shell.comp_wizard.form.doors.has("inc:rules/groups"), "no group stepper")
	_tap("act:shape=zoned_ac")
	assert_true(shell.comp_wizard.form.doors.has("inc:rules/zones"), "no zone stepper")
	_tap("act:shape=round_robin")
	_tap("dec:rules/clubs")
	_tap("inc:ui/meetings")
	assert_eq(int(draft.rules()["matchdays"]), 21, "meetings did not reshape the season")
	_tap("act:more")
	_tap("act:split=2")
	assert_eq(int(draft.rules()["split_size"]), 4, "split did not band")
	_tap("act:split=3")
	assert_eq((draft.rules()["split_bands"] as Array).size(), 3, "split 3 did not band")
	_tap("act:split=0")
	_tap("act:finals")
	assert_true(draft.rules().get("finals") is Dictionary, "finals did not switch on")
	_tap("inc:rules/finals/qualifiers")
	_tap("act:tiebreak=h2h")
	assert_eq(CustomCompetitionFormats.tiebreak(draft.rules()), "h2h", "tiebreak did not change")
	_tap("act:winter")
	assert_true(draft.rules().get("winter_break") is Dictionary, "no winter break")
	_tap("next:rules/cycle")
	_tap("inc:rules/bench/named")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_tap("edit:rules/period_rounds")
	_type("1-3")
	_key(KEY_ENTER)
	assert_false(draft.errors_for(draft.step).is_empty(), "bad period rounds passed")
	assert_true(str(shell.comp_wizard.rail[draft.step].text).ends_with("!"), "rail not flagged")
	assert_true(shell.comp_wizard._save.disabled, "SAVE stayed live with errors")
	assert_false(_flow().save(), "an invalid competition saved")


func test_accent_uses_the_shared_inline_colour_picker() -> void:
	var draft := _edit()
	_go("Basics")
	assert_true(shell.comp_wizard.form.doors.has("colour:toggle:identity/accent"),
		"the Accent field is not the shared colour picker")
	_tap("colour:toggle:identity/accent")
	assert_eq(draft.colour_open, "identity/accent")
	_tap("colour:swatch:identity/accent:3")
	assert_eq(str(draft.read("identity/accent")), "#fdb913", "the accent swatch missed")
	var picker: ColourPickerPanel = null
	for raw in shell.comp_wizard.form._holders:
		var candidate := (raw as Control).get_node_or_null("ColourPicker") as ColourPickerPanel
		if candidate != null and candidate.path == "identity/accent":
			picker = candidate
	assert_not_null(picker)
	var sv := picker.get_node("Picker/SV") as Control
	var sv_rect := sv.get_global_rect()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	shell.handle_input(press, sv_rect.position + Vector2(sv_rect.size.x * 0.2,
		sv_rect.size.y * 0.8))
	var motion := InputEventMouseMotion.new()
	shell.handle_input(motion, sv_rect.position + Vector2(sv_rect.size.x * 0.7,
		sv_rect.size.y * 0.2))
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	shell.handle_input(release, sv_rect.position + Vector2(sv_rect.size.x * 0.7,
		sv_rect.size.y * 0.2))
	assert_ne(str(draft.read("identity/accent")), "#fdb913", "the accent SV drag was ignored")
	assert_true(Color.html_is_valid(str(draft.read("identity/accent"))))
	_tap("colour:done:identity/accent")
	assert_eq(draft.colour_open, "", "DONE did not close the accent picker")


func test_link_modes_preview_the_pyramid_and_couple_pro_rel() -> void:
	var draft := _new()
	_go("Link")
	_tap("act:link=attach_below")
	assert_eq(str(draft.read("link/parent")), "NL", "attach did not pick England's bottom tier")
	assert_true(_labels().contains("◆"), "the pyramid preview lacks this league")
	_go("Pro/Rel")
	var down := int(CustomCompetitionLinks.parent_rules(draft.club, draft.ctx).get(
		"relegation_places", 0))
	assert_true(_labels().contains("Mismatch"), "a 0-up link did not flag the mismatch")
	for i in range(down):
		_tap("inc:rules/promotion_places")
	assert_true(_labels().contains("Linked"), "matching counts did not read as linked")
	_tap("inc:rules/relegation_places")
	assert_false(draft.errors_for(draft.step).is_empty(), "relegation below the bottom passed")
	assert_true(str(shell.comp_wizard.rail[draft.step].text).ends_with("!"), "rail not flagged")
	_tap("dec:rules/relegation_places")
	_tap("inc:rules/promotion_playoff_places")
	assert_true(shell.comp_wizard.form.doors.has("inc:rules/promotion_skip_gap"), "no skip gap")
	_tap("next:rules/playoff_format")
	_go("Link")
	_tap("act:link=replace_tier")
	assert_ne(str(draft.read("link/replaces")), "", "replace did not pick a tier")
	_tap("next:link/replaces")
	_go("Carryover")
	assert_true(shell.comp_wizard.form.doors.has("inc:rules/ucl_places"), "no continental places")
	_go("Pro/Rel")
	assert_true(_labels().contains("sends"), "replace tier showed no coupling")
	_go("Link")
	_tap("act:link=standalone")
	_go("Carryover")
	assert_false(shell.comp_wizard.form.doors.has("inc:rules/ucl_places"), "standalone kept Europe")


func test_custom_to_custom_attach_and_carryover() -> void:
	var draft := _edit()
	assert_false(draft.dirty(), "an untouched competition reads as dirty")
	assert_true(draft.title().begins_with("EDIT COMPETITION: BORDER LEAGUE"), draft.title())
	var child := _new()
	_go("Link")
	_tap("act:link=attach_below")
	child.write("link/parent", CustomCompetitionSchema.ref_for(str(example["id"])))
	_flow().refresh()
	assert_true(_labels().contains("Border League (custom)"), "custom parent missing from preview")
	_go("Format")
	_tap("act:more")
	_tap("act:split=2")
	_go("Carryover")
	_tap("pick:rules/split_points=halved")
	assert_eq(str(child.rules()["split_points"]), "halved", "split points did not pick")
	_tap("inc:rules/promedio_years")
	assert_eq(int(child.rules()["promedio_years"]), 1, "promedio did not step")


func test_cup_round_builder_and_entrant_sources() -> void:
	var draft := _new()
	_tap("act:kind=cup")
	_go("Format")
	var rounds := (draft.rules()["rounds"] as Array).size()
	_tap("act:add_round")
	assert_eq((draft.rules()["rounds"] as Array).size(), rounds + 1, "no earlier round")
	_tap("act:drop_round")
	assert_eq((draft.rules()["rounds"] as Array).size(), rounds, "the round did not drop")
	_tap("act:groups")
	assert_true(draft.rules().has("group_stage"), "no group stage")
	_tap("inc:rules/group_stage/groups")
	_tap("act:groups")
	assert_false(draft.rules().has("group_stage"), "the group stage stayed")
	_tap("inc:rules/rounds/0/legs")
	_tap("act:flag=0/away_goals")
	assert_true(bool(draft.rules()["rounds"][0]["away_goals"]), "away goals did not flip")
	_tap("act:flag=0/extra_time")
	_tap("next:rules/rounds/0/host")
	var first := str(draft.rules()["rounds"][0]["id"])
	for kind in CustomCompetitionCupEdits.SOURCE_KINDS:
		CustomCompetitionActions.apply(draft, [], "act:source=%s/%s" % [first, kind])
	_flow().refresh()
	for kind in ["top_n_of_league", "tier_range", "cup_winner", "stub_pool"]:
		assert_true(_labels().contains(str(CustomCompetitionCupEdits.SOURCE_NAMES[kind])), kind)
	assert_true(_labels().contains("Season 1 field"), "no live Season 1 field")
	_tap("act:unsource=1")
	_go("Link")
	_tap("act:autofill")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	assert_gt(CustomCompetitionPreview.field(draft), 0, "auto-fill left no field")


func test_supercup_switches_between_two_and_four_clubs() -> void:
	var draft := _new()
	_tap("act:kind=supercup")
	_go("Format")
	_tap("act:super=4")
	assert_eq((draft.rules()["rounds"] as Array).size(), 2, "no four-club bracket")
	_go("Clubs")
	_tap("act:autofill")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_go("Format")
	_tap("act:super=2")
	_go("Clubs")
	_tap("act:autofill")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))


func test_participants_mix_saved_existing_and_generated_clubs() -> void:
	var draft := _new()
	_go("Clubs")
	_tap("act:slot=0")
	_tap("act:drop")
	assert_eq(draft.club["participants"].size(), 7, "remove did not drop the slot")
	_tap("next:ui/saved")
	_tap("act:add_saved")
	_tap("act:add_saved")
	assert_eq(draft.club["participants"].size(), 8, "a saved club was added twice or not at all")
	_tap("next:ui/league")
	_tap("next:ui/club")
	_tap("act:add_existing")
	assert_eq(draft.club["participants"].size(), 9, "the existing club was not added")
	draft.write("rules/clubs", 10)
	_flow().refresh()
	_tap("act:generate")
	assert_eq(draft.club["participants"].size(), 10, "generate did not fill the slots")
	_tap("act:slot=1")
	_tap("edit:participants/1/club/identity/name")
	_type("X")
	_key(KEY_ENTER)
	_tap("act:export")
	assert_eq(str(draft.club["participants"][1]["kind"]), "custom_club", "export did not convert")
	assert_eq(CustomClubStore.list()["clubs"].size(), 2, "export did not save the club")
	_go("Link")
	_tap("act:link=attach_below")
	_go("Clubs")
	_tap("act:slot=8")
	_tap("act:claim")
	assert_true(bool(draft.club["participants"][8]["claim"]), "claim did not flip")
	_tap("act:claim")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))
	_tap("save")
	assert_false(draft.dirty(), "save left the draft dirty")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "save did not return to the list")


func test_competition_slot_finance_overrides_apply_reset_and_export() -> void:
	var draft := _new()
	_go("Clubs")
	_tap("act:slot=0")
	assert_true(_labels().contains("FINANCES IN THIS COMPETITION"), "no finance block")
	var row := {}
	for raw in shell.comp_wizard.form.rows:
		if str((raw as Dictionary).get("path", "")) == "participants/0/finance_overrides/cash":
			row = raw
	assert_false(row.is_empty(), "no cash override field")
	assert_true(str(row.get("placeholder", "")).begins_with("Default ("),
		"the override field lost its default placeholder")
	_tap("edit:participants/0/finance_overrides/cash")
	_type("5000000")
	_key(KEY_ENTER)
	assert_eq(draft.read("participants/0/finance_overrides/cash"), 5000000)
	assert_true(CustomCompetitionClubRows.label(draft, 0).contains("custom finances"),
		"the collapsed label lost its custom-finances marker")
	_flow().refresh()
	assert_true(_labels().contains("custom finances"))
	_tap("act:export")
	assert_eq(str(draft.club["participants"][0]["kind"]), "custom_club")
	assert_eq(draft.read("participants/0/finance_overrides/cash"), 5000000,
		"export dropped the participant slot overrides")
	var saved := CustomClubStore.read(str(draft.club["participants"][0]["custom_club_id"]))
	assert_true(saved["ok"], str(saved["errors"]))
	assert_eq(int(saved["club"]["version"]), 2)
	assert_false((saved["club"] as Dictionary).has("finance_overrides"),
		"the exported custom club kept finance overrides")
	_tap("act:slot=0")
	_tap("act:slot=0")
	draft.write("participants/0/finance_overrides/reputation", 120)
	_flow().refresh()
	assert_false(draft.errors_for(draft.step).is_empty(), "an out-of-range override passed")
	assert_true(_labels().contains("finance_overrides.reputation"), _labels())
	_tap("act:reset_fin")
	_flow().refresh()
	assert_false((draft.club["participants"][0] as Dictionary).has("finance_overrides"),
		"RESET FINANCES TO DEFAULTS kept the overrides")
	assert_true(bool(draft.check()["ok"]), str(draft.check()["errors"]))


func test_cup_participants_join_and_leave_explicit_sources() -> void:
	var draft := _new()
	_tap("act:kind=cup")
	_go("Clubs")
	_tap("next:ui/saved")
	_tap("act:add_saved")
	var sources: Array = draft.club["entrant_sources"]
	assert_true(str(sources[0]["clubs"]).contains(str(club["id"])), "the club was not entered")
	_tap("act:slot=%d" % (draft.club["participants"].size() - 1))
	_tap("act:drop")
	assert_false(str(sources[0]["clubs"]).contains(str(club["id"])), "the entry stayed")
	assert_false(CustomCompetitionSlots.act(draft, "nope", ""), "an unknown verb was taken")
	assert_false(CustomCompetitionSlots.save_club(draft, -1), "a bad slot exported")


func test_leaving_a_dirty_edit_asks_to_discard() -> void:
	var draft := _edit()
	draft.write("identity/name", "Border Cup League")
	_key(KEY_ESCAPE)
	assert_eq(shell.screen, AppShell.SCREEN_CONFIRM, "a dirty leave did not ask")
	assert_eq(shell.confirm.title, "DISCARD CHANGES?", "wrong confirm")
	shell.confirm.press("cancel")
	assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT, "cancel left the builder")
	_tap("back")
	shell.confirm.press("confirm")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "discard did not return to the list")
	var stored := CustomCompetitionStore.read(str(example["id"]))
	assert_eq(stored["competition"]["identity"]["name"], "Border League", "discard wrote")


func test_every_step_keeps_doors_tappable_on_phones() -> void:
	shell.touch = true
	for vp in PHONES:
		shell.size = vp
		shell.ui_scale = ChromeDensity.scale_for(vp)
		var design: Vector2 = shell.design_vp()
		for kind in ["league", "cup"]:
			var draft := _new()
			_tap("act:kind=" + kind)
			assert_false(shell.comp_wizard.wide_layout(), "a phone used two panes")
			for step in range(draft.steps().size()):
				CustomClubActions.go(draft, step)
				draft.slot = 0
				_flow().refresh()
				assert_true(shell.comp_wizard._pane.visible, "no summary strip at step %d" % step)
				var where := "%s step %d at %s" % [kind, step + 1, vp]
				_assert_chrome(design, where)
				_assert_wizard_bands(shell.comp_wizard, design, false, where)
				_assert_form_doors(where)
				for entry in shell.comp_wizard.all_doors():
					var r: Rect2 = (entry["node"] as Control).get_global_rect()
					var tag := "%s %s" % [entry["id"], where]
					assert_gte(r.size.y, SegmentButton.HEIGHT - 0.5, "%s is under the tap floor" % tag)
					assert_gte(r.position.x, -0.5, "%s starts off-screen" % tag)
					assert_lte(r.end.x, design.x + 0.5, "%s runs off the right" % tag)
			CustomClubActions.go(draft, 0)
			_flow().refresh()
			_tap("edit:identity/name")
			assert_eq(draft.focus, "identity/name", "a phone tap did not focus")
			_flow().press("back")
			shell.confirm.press("confirm")


func test_the_wide_wizard_keeps_the_sheet_clear_of_every_band() -> void:
	shell.ui_scale = 1.0
	for vp in [DESK, Vector2(960, 900)]:
		shell.size = vp
		_edit()
		_assert_wizard_bands(shell.comp_wizard, shell.design_vp(), true, "wide %s" % vp)
		_flow_discard()


func test_the_classic_competition_editor_split_ignores_display_density() -> void:
	shell.ui_scale = 1.0
	for entry in [[DESK, true, 704.0, 680.0], [Vector2(960, 900), true, 588.0, 564.0],
			[Vector2(913, 411), false, 696.0, 680.0]]:
		var vp: Vector2 = entry[0]
		var wide: bool = bool(entry[1])
		shell.size = vp
		shell.touch = vp.y < 620.0
		_edit()
		var wizard := shell.comp_wizard
		assert_eq(wizard.wide_layout(), wide, "the 960 breakpoint drifted at %s" % vp)
		assert_almost_eq(wizard._sheet.size.x, float(entry[2]), 0.5,
			"the sheet width drifted at %s" % vp)
		if wide:
			assert_almost_eq(wizard._pane.size.x, CustomClubWizardLayout.PANE_W, 0.5,
				"the structure pane lost its 300-unit width at %s" % vp)
			assert_almost_eq(wizard._pane.get_global_rect().end.x, vp.x - 24.0, 0.5,
				"the structure pane left the right margin at %s" % vp)
			assert_almost_eq(wizard.form.size.x, float(entry[3]), 0.5,
				"the form lost its classic width at %s" % vp)
		_flow_discard()
	var seen: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var row: Array = []
		for vp in [DESK, Vector2(960, 900), Vector2(913, 411), Vector2(411, 914)]:
			shell.size = vp
			shell.touch = vp.y < 620.0
			_edit()
			var wizard := shell.comp_wizard
			var sheet: Rect2 = wizard._sheet.get_global_rect()
			var pane: Rect2 = wizard._pane.get_global_rect()
			row.append([sheet.position, sheet.size, pane.position, pane.size,
				wizard._pane.visible, wizard.wide_layout()])
			_flow_discard()
		seen.append(row)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(seen[0], seen[1], "the competition editor layout moved with display density")
	shell.touch = false
	shell.size = DESK


func _flow_discard() -> void:
	shell.comps_flow.editor.discard()


func _assert_wizard_bands(wizard: CustomClubWizard, design: Vector2, wide: bool,
		where: String) -> void:
	var rail := wizard._rail_box.get_global_rect()
	var sheet := wizard._sheet.get_global_rect()
	var pane := wizard._pane.get_global_rect()
	var form := wizard.form.get_global_rect()
	var foot_top := minf(wizard._prev.get_global_rect().position.y,
		wizard._next.get_global_rect().position.y)
	assert_eq(UiRobotAudit.check_wizard_band_clearance("custom-competition-editor", wizard).size(),
		0, "the audit caught a band-clearance finding on %s" % where)
	assert_gte(sheet.position.x, 24.0 - 0.5, "sheet outsets left on %s" % where)
	assert_lte(sheet.end.x, design.x - 24.0 + 0.5, "sheet outsets right on %s" % where)
	if wide:
		assert_almost_eq(sheet.position.y, pane.position.y, 0.5, "sheet/pane top on %s" % where)
		assert_almost_eq(sheet.end.y, pane.end.y, 0.5, "sheet/pane bottom on %s" % where)
		assert_almost_eq(sheet.position.y - rail.end.y, 12.0, 0.5, "rail gap on %s" % where)
		assert_almost_eq(form.position.x - sheet.position.x, 12.0, 0.5, "left inset on %s" % where)
		assert_almost_eq(sheet.end.x - form.end.x, 12.0, 0.5, "right inset on %s" % where)
		assert_almost_eq(form.position.y - sheet.position.y, 12.0, 0.5, "top inset on %s" % where)
		assert_almost_eq(sheet.end.y - form.end.y, 12.0, 0.5, "bottom inset on %s" % where)
	else:
		assert_almost_eq(pane.position.y - rail.end.y, 12.0, 0.5, "rail/strip gap on %s" % where)
		assert_almost_eq(sheet.position.y - pane.end.y, 12.0, 0.5, "strip/sheet gap on %s" % where)
		assert_almost_eq(form.position.x - sheet.position.x, 8.0, 0.5, "left inset on %s" % where)
		assert_almost_eq(sheet.end.x - form.end.x, 8.0, 0.5, "right inset on %s" % where)
		assert_almost_eq(form.position.y - sheet.position.y, 8.0, 0.5, "top inset on %s" % where)
		assert_almost_eq(sheet.end.y - form.end.y, 8.0, 0.5, "bottom inset on %s" % where)
	assert_almost_eq(foot_top - sheet.end.y, 12.0, 0.5, "sheet/footer gap on %s" % where)


func _assert_chrome(design: Vector2, where: String) -> void:
	var wizard := shell.comp_wizard
	var back: Rect2 = wizard._back.get_global_rect()
	var save: Rect2 = wizard._save.get_global_rect()
	var title: Rect2 = wizard._title.get_global_rect()
	var prev: Rect2 = wizard._prev.get_global_rect()
	var next: Rect2 = wizard._next.get_global_rect()
	assert_gte(back.position.x, -0.5, "back starts off-screen on %s" % where)
	assert_lte(save.end.x, design.x + 0.5, "save runs off the right on %s" % where)
	assert_gte(title.position.x, back.end.x - 0.5, "title overlaps back on %s" % where)
	assert_lte(title.end.x, save.position.x + 0.5, "title overlaps save on %s" % where)
	assert_gte(title.size.x, 80.0, "title is crushed on %s" % where)
	assert_true(wizard._title.text != "", "title is blank on %s" % where)
	assert_lte(prev.end.x, next.position.x + 0.5, "footer buttons overlap on %s" % where)


func _assert_form_doors(where: String) -> void:
	var form := shell.comp_wizard.form
	var bounds: Rect2 = form.get_global_rect()
	for id in form.doors.keys():
		var r: Rect2 = (form.doors[id] as Control).get_global_rect()
		assert_gte(r.position.x, bounds.position.x - 0.5, "%s clips left on %s" % [id, where])
		assert_lte(r.end.x, bounds.end.x + 0.5, "%s clips right on %s" % [id, where])


func test_save_returns_to_list_with_confirmation_banner_that_dismisses() -> void:
	for item in [[DESK, false], [Vector2(411, 914), true]]:
		shell.ui_scale = 1.0
		shell.touch = bool(item[1])
		shell.size = item[0]
		TestScratch.clear(folder)
		TestScratch.clear(clubs_folder)
		CustomClubStore.write(club)
		_edit()
		_go("Review")
		_tap("save")
		assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS,
			"save did not return to the list at %s" % item[0])
		var screen := shell.comps
		var expected := "✓ Saved \"Border League\""
		assert_eq(screen.banner_text, expected, "banner text at %s" % item[0])
		assert_true(screen._banner.visible, "banner hidden at %s" % item[0])
		assert_eq(screen._banner_text.text, expected, "banner label at %s" % item[0])
		assert_gte(screen._banner.size.y, 44.0, "banner under 44 tall at %s" % item[0])
		var close_rect := screen._banner_close.get_global_rect()
		assert_gte(close_rect.size.y, 43.5, "banner close under 44 tall at %s" % item[0])
		assert_gte(close_rect.size.x, 43.5, "banner close under 44 wide at %s" % item[0])
		assert_true(screen._banner.get_global_rect().encloses(close_rect),
			"banner close escaped the banner at %s" % item[0])
		assert_gte(screen.body_rect().position.y, screen._banner.get_global_rect().end.y,
			"the banner overlaps the list body at %s" % item[0])
		assert_eq(screen.button_at(close_rect.get_center()), "banner:dismiss",
			"banner close hit missed at %s" % item[0])
		var card := ""
		for id in screen.doors.keys():
			if str(id).begins_with("edit:"):
				card = str(id)
		assert_true(card != "", "no competition card after save at %s" % item[0])
		assert_eq(screen.button_at(screen.rect_for(card).get_center()), card,
			"the banner blocked the list at %s" % item[0])
		var body_y := screen.body_rect().position.y
		shell.click(close_rect.get_center())
		assert_eq(screen.banner_text, "", "dismiss kept the banner text at %s" % item[0])
		assert_false(screen._banner.visible, "dismiss kept the banner visible at %s" % item[0])
		assert_lt(screen.body_rect().position.y, body_y,
			"dismiss did not move the list up at %s" % item[0])
		assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS,
			"dismiss left the list at %s" % item[0])


func test_header_save_returns_to_list_and_actions_clear_the_banner() -> void:
	TestScratch.clear(folder)
	TestScratch.clear(clubs_folder)
	CustomClubStore.write(club)
	_edit()
	_tap("save")
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS,
		"header save did not return to the list")
	var screen := shell.comps
	assert_true(screen._banner.visible, "header save showed no banner")
	var dup := ""
	for id in screen.doors.keys():
		if str(id).begins_with("dup:"):
			dup = str(id)
	assert_true(dup != "", "no duplicate action")
	shell.click(screen.rect_for(dup).get_center())
	assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS, "duplicate left the list")
	assert_eq(screen.banner_text, "", "an action kept the banner")
	assert_false(screen._banner.visible, "an action kept the banner visible")
	assert_eq(CustomCompetitionStore.list()["competitions"].size(), 2,
		"duplicate did not add a copy")


func test_save_write_failure_keeps_editor_and_shows_error_until_edit_or_step_change() -> void:
	var blocked := TestScratch.file("blocked_comp_write.txt")
	var out := FileAccess.open(blocked, FileAccess.WRITE)
	out.store_string("x")
	out.close()
	for item in [[DESK, false], [Vector2(411, 914), true]]:
		shell.ui_scale = 1.0
		shell.touch = bool(item[1])
		shell.size = item[0]
		TestScratch.clear(folder)
		TestScratch.clear(clubs_folder)
		CustomClubStore.write(club)
		var draft := _edit()
		draft.write("identity/name", "Kept Competition")
		CustomCompetitionStore.dir = blocked
		_tap("save")
		CustomCompetitionStore.dir = folder
		assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT,
			"write failure closed the editor at %s" % item[0])
		assert_eq(_flow().draft, draft, "write failure lost the draft at %s" % item[0])
		assert_eq(draft.read("identity/name"), "Kept Competition",
			"write failure lost edits at %s" % item[0])
		assert_true(draft.save_error.begins_with("Could not save: "),
			"save error missing at %s: %s" % [item[0], draft.save_error])
		assert_true(shell.comp_wizard._pane.visible,
			"preview strip should stay visible at %s" % item[0])
		assert_eq(shell.comp_wizard._status.text, draft.save_error,
			"pane status did not mirror error at %s" % item[0])
		assert_eq(shell.comp_wizard.form.scroll, 0.0,
			"the error form is not scrolled to the top at %s" % item[0])
		var rows := shell.comp_wizard.form.rows
		assert_eq(str((rows[1] as Dictionary).get("kind", "")), "note",
			"no error row after the step head at %s" % item[0])
		assert_eq(str((rows[1] as Dictionary).get("label", "")), draft.save_error,
			"error row text wrong at %s" % item[0])
		assert_eq(str((rows[1] as Dictionary).get("tone", "")), "danger",
			"error row is not red at %s" % item[0])
		var error_rect := (shell.comp_wizard.form._holders[1] as Control).get_global_rect()
		assert_true(shell.comp_wizard.form.get_global_rect().encloses(error_rect),
			"the error is clipped at %s" % item[0])
		_tap("edit:identity/name")
		_type("X")
		assert_eq(draft.save_error, "", "editing kept the save error at %s" % item[0])
		assert_false(_labels().contains("Could not save"),
			"editing kept the error row at %s" % item[0])
		_key(KEY_ENTER)
		CustomCompetitionStore.dir = blocked
		_tap("save")
		CustomCompetitionStore.dir = folder
		assert_true(draft.save_error != "", "second failure left no error at %s" % item[0])
		_go("Clubs")
		assert_eq(draft.save_error, "", "switching steps kept the save error at %s" % item[0])
		assert_false(_labels().contains("Could not save"),
			"the stale error row stayed at %s" % item[0])
		_go("Review")
		CustomCompetitionStore.dir = blocked
		_tap("save")
		CustomCompetitionStore.dir = folder
		assert_false(shell.comp_wizard._next.visible,
			"review footer reappeared on write failure at %s" % item[0])
		assert_true(draft.save_error.begins_with("Could not save: "),
			"review write failure left no error at %s" % item[0])
		assert_eq(shell.comp_wizard._status.text, draft.save_error,
			"review pane status did not mirror error at %s" % item[0])
		assert_eq(shell.comp_wizard.form.scroll, 0.0,
			"the Review error form is not scrolled to the top at %s" % item[0])
		assert_true(shell.comp_wizard.form.get_global_rect().encloses(
			(shell.comp_wizard.form._holders[1] as Control).get_global_rect()),
			"the Review error is clipped at %s" % item[0])
		_go("Basics")
		assert_eq(draft.save_error, "", "leaving Review kept the save error at %s" % item[0])
		_flow().press("back")
		shell.confirm.press("confirm")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked))


func test_review_keeps_only_top_right_save_and_hides_inert_footer() -> void:
	for item in [[DESK, false], [Vector2(913, 411), true], [Vector2(411, 914), true],
			[Vector2(400, 820), true]]:
		shell.touch = bool(item[1])
		shell.size = item[0]
		shell.ui_scale = ChromeDensity.scale_for(item[0]) if bool(item[1]) else 1.0
		TestScratch.clear(folder)
		TestScratch.clear(clubs_folder)
		CustomClubStore.write(club)
		var draft := _edit()
		assert_true(shell.comp_wizard._next.visible, "first step footer hidden at %s" % item[0])
		assert_false(shell.comp_wizard._next.disabled,
			"first step footer disabled at %s" % item[0])
		assert_eq(shell.comp_wizard._next.text, "NEXT STEP  ›",
			"first step footer at %s" % item[0])
		assert_eq(shell.comp_wizard.button_at(
			shell.comp_wizard._next.get_global_rect().get_center()),
			"next", "first step footer hit at %s" % item[0])
		assert_true(shell.comp_wizard._prev.disabled, "first step prev enabled at %s" % item[0])
		assert_true(shell.comp_wizard._save.visible,
			"first step header save hidden at %s" % item[0])
		assert_eq(shell.comp_wizard._save.text, "SAVE COMPETITION",
			"first step header save text at %s" % item[0])
		var last := draft.steps().size() - 1
		_flow().press("step:%d" % (last - 1))
		var prev_rect: Rect2 = shell.comp_wizard._prev.get_global_rect()
		var next_rect: Rect2 = shell.comp_wizard._next.get_global_rect()
		shell.comp_wizard.set_mouse(next_rect.get_center())
		assert_true(shell.comp_wizard._next.hover,
			"step before review did not hover at %s" % item[0])
		_tap("next")
		assert_eq(draft.step, last, "next did not reach review at %s" % item[0])
		assert_true(shell.comp_wizard._save.visible, "review header save hidden at %s" % item[0])
		assert_false(shell.comp_wizard._save.disabled,
			"review header save disabled at %s" % item[0])
		assert_almost_eq(shell.comp_wizard._save.modulate.a, 1.0, 0.001,
			"review header save dimmed at %s" % item[0])
		assert_eq(shell.comp_wizard._save.text, "SAVE COMPETITION",
			"review header save text at %s" % item[0])
		assert_false(shell.comp_wizard._next.visible,
			"review footer stayed visible at %s" % item[0])
		assert_eq(shell.comp_wizard._next.text, "NEXT STEP  ›",
			"review footer was relabelled at %s" % item[0])
		assert_false(shell.comp_wizard._next.hover,
			"review footer kept hover at %s" % item[0])
		assert_true(shell.comp_wizard._prev.visible, "review prev hidden at %s" % item[0])
		assert_false(shell.comp_wizard._prev.disabled, "review prev disabled at %s" % item[0])
		assert_eq(shell.comp_wizard._prev.get_global_rect(), prev_rect,
			"review prev moved or resized at %s" % item[0])
		for probe in [next_rect.get_center(), next_rect.position + Vector2(2.0, 2.0),
				next_rect.end - Vector2(2.0, 2.0)]:
			var hit := shell.comp_wizard.button_at(probe)
			assert_ne(hit, "next", "hidden review footer hit as next at %s" % item[0])
			assert_ne(hit, "save_foot", "hidden review footer hit as save_foot at %s" % item[0])
		var has_save := false
		var has_prev := false
		for entry in shell.comp_wizard.all_doors():
			var door_id := str(entry["id"])
			assert_ne(entry["node"], shell.comp_wizard._next,
				"hidden review footer stayed in all_doors at %s" % item[0])
			assert_ne(door_id, "next", "next stayed in all_doors on review at %s" % item[0])
			assert_ne(door_id, "save_foot", "save_foot in all_doors on review at %s" % item[0])
			if door_id == "save" and entry["node"] == shell.comp_wizard._save:
				has_save = true
			if door_id == "prev" and entry["node"] == shell.comp_wizard._prev:
				has_prev = true
		assert_true(has_save, "header save missing from all_doors at %s" % item[0])
		assert_true(has_prev, "prev missing from all_doors at %s" % item[0])
		shell.comp_wizard.set_mouse(next_rect.get_center())
		assert_false(shell.comp_wizard._next.hover,
			"hidden review footer hovered at %s" % item[0])
		assert_false(_flow().press("save_foot"),
			"save_foot alias still worked at %s" % item[0])
		assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT,
			"save_foot left the editor at %s" % item[0])
		var row_save := false
		for raw in shell.comp_wizard.form.rows:
			if str((raw as Dictionary).get("id", "")) == "save":
				row_save = true
		assert_false(row_save, "the review still has an in-form save row")
		_key(KEY_RIGHT)
		assert_eq(draft.step, last, "Right arrow moved past review at %s" % item[0])
		assert_eq(shell.screen, AppShell.SCREEN_COMP_EDIT,
			"Right arrow on review left the editor at %s" % item[0])
		assert_false(shell.comp_wizard._next.visible,
			"Right arrow showed review footer at %s" % item[0])
		draft.write("identity/code", "")
		_flow().refresh()
		assert_true(shell.comp_wizard._save.disabled,
			"header save stayed live with errors at %s" % item[0])
		assert_almost_eq(shell.comp_wizard._save.modulate.a, 0.45, 0.001,
			"header save was not dimmed with errors at %s" % item[0])
		assert_false(shell.comp_wizard._next.visible,
			"review footer appeared with errors at %s" % item[0])
		for entry in shell.comp_wizard.all_doors():
			var door_id := str(entry["id"])
			assert_ne(door_id, "save", "disabled header save stayed in all_doors")
			assert_ne(door_id, "next", "hidden footer stayed in all_doors with errors")
			assert_ne(door_id, "save_foot", "save_foot appeared in all_doors with errors")
		draft.write("identity/code", str(example["identity"]["code"]))
		_flow().refresh()
		assert_false(shell.comp_wizard._save.disabled,
			"header save stayed disabled after fixing at %s" % item[0])
		assert_almost_eq(shell.comp_wizard._save.modulate.a, 1.0, 0.001,
			"header save stayed dimmed after fixing at %s" % item[0])
		assert_false(shell.comp_wizard._next.visible,
			"review footer appeared after fixing at %s" % item[0])
		_key(KEY_LEFT)
		assert_eq(draft.step, last - 1, "Left arrow did not step back at %s" % item[0])
		assert_true(shell.comp_wizard._next.visible,
			"footer did not return on step before review at %s" % item[0])
		assert_false(shell.comp_wizard._next.disabled,
			"footer stayed disabled on step before review at %s" % item[0])
		assert_eq(shell.comp_wizard._next.text, "NEXT STEP  ›",
			"step before review footer text at %s" % item[0])
		assert_eq(shell.comp_wizard.button_at(
			shell.comp_wizard._next.get_global_rect().get_center()),
			"next", "step before review footer hit at %s" % item[0])
		_tap("next")
		_tap("save")
		assert_eq(shell.screen, AppShell.SCREEN_COMPETITIONS,
			"header save did not return to list at %s" % item[0])
		assert_true(shell.comps._banner.visible,
			"header save showed no banner at %s" % item[0])
		assert_eq(shell.comps.banner_text, "✓ Saved \"Border League\"",
			"header save banner text at %s" % item[0])


func test_review_hides_footer_for_every_competition_shape() -> void:
	var cases := [
		["open_league", "league", false, 7],
		["closed_league", "league", true, 6],
		["cup", "cup", false, 5],
		["supercup", "supercup", false, 5],
	]
	for item in cases:
		var label := str(item[0])
		var kind := str(item[1])
		var closed := bool(item[2])
		var expected_steps := int(item[3])
		var draft := _new()
		if kind != "league":
			_tap("act:kind=" + kind)
		if closed:
			_go("Format")
			_tap("act:shape=closed")
		assert_eq(draft.steps().size(), expected_steps, "%s step count" % label)
		var last := expected_steps - 1
		_flow().press("step:%d" % (last - 1))
		assert_true(shell.comp_wizard._next.visible, "%s prev-to-review footer hidden" % label)
		assert_false(shell.comp_wizard._next.disabled, "%s prev-to-review footer disabled" % label)
		_tap("next")
		assert_eq(draft.step, last, "%s did not reach review" % label)
		assert_false(shell.comp_wizard._next.visible, "%s review footer stayed visible" % label)
		assert_eq(shell.comp_wizard._next.text, "NEXT STEP  ›",
			"%s review footer was relabelled" % label)
		assert_true(shell.comp_wizard._save.visible, "%s header save hidden" % label)
		assert_eq(shell.comp_wizard._save.text, "SAVE COMPETITION",
			"%s header save text" % label)
		for entry in shell.comp_wizard.all_doors():
			assert_ne(entry["node"], shell.comp_wizard._next,
				"%s review footer stayed in all_doors" % label)
		var hit := shell.comp_wizard.button_at(
			shell.comp_wizard._next.get_global_rect().get_center())
		assert_ne(hit, "next", "%s hidden footer hit as next" % label)
		assert_ne(hit, "save_foot", "%s hidden footer hit as save_foot" % label)
		_flow().discard()
