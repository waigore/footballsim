extends GdToolsTest


const SAVE_DIR := "saves_afc_ui"
const CACHE_DIR := "cache_afc_ui"

var save_path := ""
var opened: Array = []


class FakeWizard extends RefCounted:
	var season = null
	var touch := false
	var mode := "wizard"
	var state := LeagueUiState.new()
	var refreshes := 0

	func _init() -> void:
		state.wizard = {"competitions": ["PL"], "floors": {"England": "PL"}, "name": "",
			"calendar_mode": "generated", "uefa": true}

	func refresh() -> void:
		refreshes += 1


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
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


func _toggle(items: Array) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == "wafc":
			return item
	return {}


func test_the_wizard_offers_the_afc_toggle_under_asia_oceania() -> void:
	var continental := LeagueRegions.continental("asia_oceania")
	assert_eq(str(continental.get("label", "")), "AFC CLUB COMPETITIONS (2026/27)",
		"Asia-Oceania lost its AFC label")
	assert_eq(str(continental.get("adds", "")), "ADDS ACLE · ACL2", "the AFC toggle lost its adds")
	var view := {"floors": {"England": "PL"}, "afc": false}
	var dark := _toggle(LeagueWizardNations.layout(view, 24.0, 80.0, 1232.0, false,
		1280.0)["items"])
	assert_false(dark.is_empty(), "the wizard drew no AFC toggle")
	assert_eq(str(dark.get("region", "")), "asia_oceania", "the AFC toggle sits in another region")
	assert_true(bool(dark.get("disabled", false)), "AFC is live with no Asian nation")
	assert_eq(str(dark.get("reason", "")), "NEEDS AN ASIA-OCEANIA NATION",
		"the dark AFC toggle does not say why")
	view = {"floors": {"England": "PL", "Japan": "J1L"}, "afc": true}
	var lit := _toggle(LeagueWizardNations.layout(view, 24.0, 80.0, 1232.0, false,
		1280.0)["items"])
	assert_false(bool(lit.get("disabled", true)), "AFC stayed dark with Japan in the save")
	assert_true(bool(lit.get("selected", false)), "the AFC toggle did not read the wizard")
	var phone := LeagueWizardNations.layout(view, 24.0, 80.0, 342.0, true,
		390.0)["items"] as Array
	var rect: Rect2 = _toggle(phone)["rect"]
	assert_gte(rect.size.y, 44.0, "the AFC toggle is under a finger on a phone")
	assert_lte(rect.end.x, 24.0 + 342.0 + 0.01, "the AFC toggle runs off a phone")


func test_an_asian_nation_defaults_afc_on_independently_of_the_others() -> void:
	var screen := FakeWizard.new()
	assert_eq(LeagueWizardRegions.continental_key("asia_oceania"), "afc",
		"Asia-Oceania lost its continental key")
	assert_true(LeagueWizardRegions.continental_available("asia_oceania"),
		"the seed does not ship the AFC competitions")
	assert_false(LeagueWizardActions.continental_live(screen, "asia_oceania"),
		"AFC is live before an Asian nation joins")
	LeagueWizardActions.set_floor(screen, "Japan", "J1L")
	assert_true(bool(screen.state.wizard.get("afc", false)),
		"an Asian nation did not default AFC on")
	assert_true(LeagueWizardActions.press(screen, "wuefa"), "the UEFA toggle was not claimed")
	assert_true(bool(screen.state.wizard.get("afc", false)), "UEFA flipped the AFC toggle")
	assert_true(LeagueWizardActions.press(screen, "wafc"), "the AFC toggle was not claimed")
	assert_false(bool(screen.state.wizard.get("afc", true)), "wafc did not switch AFC off")
	assert_false(bool(screen.state.wizard.get("uefa", true)), "wafc flipped UEFA back")
	LeagueWizardActions.press(screen, "wafc")
	assert_true(bool(screen.state.wizard.get("afc", false)), "wafc did not switch AFC back on")
	LeagueWizardActions.press(screen, "wregion:asia_oceania")
	LeagueWizardActions.press(screen, "wregion:asia_oceania")
	assert_false(bool(screen.state.wizard.get("afc", true)),
		"clearing Asia-Oceania left AFC on")
	LeagueWizardActions.press(screen, "wafc")
	assert_false(bool(screen.state.wizard.get("afc", true)), "a dark AFC toggle switched on")


func test_the_wizard_hands_the_afc_flag_to_the_boot() -> void:
	var screen := FakeWizard.new()
	screen.state.wizard["name"] = "AFC Wizard"
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	LeagueWizardActions.set_floor(screen, "Japan", "J1L")
	var job: LeagueBusyJob = LeagueSaveDoors.create(screen)
	assert_not_null(job, "the wizard did not start a create job")
	job.run_to_end()
	var season = job.result
	assert_not_null(season, "the AFC wizard save was not created")
	opened.append(season)
	assert_eq(str(season.save.meta.get("afc", "")), "on", "the wizard did not switch AFC on")
	assert_eq(LeagueAfc.active_ids(season.save), ["ACLE", "ACL2"], "the save runs no AFC")
