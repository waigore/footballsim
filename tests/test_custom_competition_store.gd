extends GdToolsTest


const EXAMPLE := "res://data/custom_competition_example.json"
const CLUB := "res://data/custom_club_example.json"
const CHILD := "6e8a0c2d-4f6b-4d8e-9a1c-3e5a7c9e1b24"

var folder := ""
var clubs_folder := ""
var example: Dictionary = {}
var ctx: Dictionary = {}


func before_all() -> void:
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	var club: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CLUB))
	ctx = {"custom_clubs": {str(club["id"]): true}}
	folder = TestScratch.new_dir("custom_competitions_store")
	clubs_folder = TestScratch.new_dir("custom_competitions_clubs")
	CustomCompetitionStore.dir = folder
	CustomClubStore.dir = clubs_folder


func after_all() -> void:
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)
	TestScratch.release(clubs_folder)


func before_each() -> void:
	TestScratch.clear(folder)
	TestScratch.clear(clubs_folder)


func _comp() -> Dictionary:
	return example.duplicate(true)


func _write_raw(name: String, text: String) -> void:
	var out := FileAccess.open(folder.path_join(name), FileAccess.WRITE)
	out.store_string(text)
	out.close()


func _child() -> Dictionary:
	var child := _comp()
	child["id"] = CHILD
	child["link"] = {"mode": "attach_below", "parent": "custom:" + str(example["id"])}
	child["rules"]["promotion_places"] = 0
	return child


func test_write_then_read_round_trips_with_a_stable_fingerprint() -> void:
	var comp := _comp()
	comp["mod_notes"] = "hand made"
	var written := CustomCompetitionStore.write(comp, ctx)
	assert_true(written["ok"], str(written["errors"]))
	var back := CustomCompetitionStore.read(str(comp["id"]), ctx)
	assert_true(back["ok"], str(back["errors"]))
	assert_eq(str(back["competition"]["mod_notes"]), "hand made")
	assert_eq(str(back["fingerprint"]), str(written["fingerprint"]))
	assert_eq(str(written["fingerprint"]).length(), 64)
	assert_false(DirAccess.get_files_at(folder).has(".%s.json.tmp" % str(comp["id"])))


func test_write_refuses_an_invalid_competition() -> void:
	var comp := _comp()
	comp["rules"]["clubs"] = 99
	var written := CustomCompetitionStore.write(comp, ctx)
	assert_false(written["ok"])
	assert_false(FileAccess.file_exists(CustomCompetitionStore.path_for(str(comp["id"]))))


func test_list_separates_valid_files_from_unreadable_ones() -> void:
	assert_true(CustomCompetitionStore.write(_comp(), ctx)["ok"])
	_write_raw("broken.json", "{ nope")
	_write_raw("empty.json", "")
	var renamed := _comp()
	_write_raw("%s.json" % CHILD, JSON.stringify(renamed))
	_write_raw("notes.txt", "ignored")
	var listed := CustomCompetitionStore.list(ctx)
	assert_eq(listed["competitions"].size(), 1)
	assert_eq(listed["invalid"].size(), 3)
	var errors := {}
	for row in listed["invalid"]:
		errors[str(row["file"])] = " ".join(row["errors"])
	assert_true(str(errors["broken.json"]).contains("not readable JSON"))
	assert_true(str(errors["empty.json"]).contains("empty file"))
	assert_true(str(errors["%s.json" % CHILD]).contains("does not match the file name"))
	assert_false(CustomCompetitionStore.read("0f0e0d0c-0b0a-4908-8706-050403020100", ctx)["ok"])


func test_a_saved_child_needs_its_saved_parent() -> void:
	assert_false(CustomCompetitionStore.write(_child(), ctx)["ok"],
		"a child saved before its parent")
	assert_true(CustomCompetitionStore.write(_comp(), ctx)["ok"])
	assert_true(CustomCompetitionStore.write(_child(), ctx)["ok"])
	var listed := CustomCompetitionStore.list(ctx)
	assert_eq(listed["competitions"].size(), 2)
	assert_eq(str(listed["competitions"][0]["competition"]["identity"]["name"]), "Border League")
	assert_true(CustomCompetitionStore.delete(str(example["id"])))
	var orphaned := CustomCompetitionStore.list(ctx)
	assert_eq(orphaned["competitions"].size(), 0)
	assert_true(" ".join(orphaned["invalid"][0]["errors"]).contains("not a saved custom league"))


func test_duplicate_gives_fresh_ids_to_the_competition_and_inline_clubs() -> void:
	var cup := CustomCompetitionDefaults.blank("cup", 21)
	assert_true(CustomCompetitionStore.write(cup, ctx)["ok"])
	var copy := CustomCompetitionStore.duplicate_competition(str(cup["id"]), ctx)
	assert_true(copy["ok"], str(copy["errors"]))
	var fresh: Dictionary = copy["competition"]
	assert_ne(str(fresh["id"]), str(cup["id"]))
	assert_eq(str(fresh["identity"]["name"]), "%s (copy)" % str(cup["identity"]["name"]))
	var old_clubs := (cup["participants"] as Array).map(func(s): return str(s["club"]["id"]))
	var old_players := {}
	for slot in cup["participants"]:
		for player in slot["club"]["players"]:
			old_players[str(player["id"])] = true
	var entered: Array = fresh["entrant_sources"][0]["clubs"]
	for slot in fresh["participants"]:
		assert_false(old_clubs.has(str(slot["club"]["id"])), "an inline club kept its id")
		assert_true(entered.has(str(slot["club"]["id"])), "a source lost its club")
		for player in slot["club"]["players"]:
			assert_false(old_players.has(str(player["id"])), "a player kept its id")
	assert_eq(CustomCompetitionStore.list(ctx)["competitions"].size(), 2)
	assert_false(CustomCompetitionStore.duplicate_competition(CHILD, ctx)["ok"])


func test_delete_only_touches_named_competition_files() -> void:
	assert_true(CustomCompetitionStore.write(_comp(), ctx)["ok"])
	_write_raw("broken.json", "{")
	assert_false(CustomCompetitionStore.delete_file("../prefs.cfg"))
	assert_false(CustomCompetitionStore.delete_file("nested/x.json"))
	assert_true(CustomCompetitionStore.delete_file("broken.json"))
	assert_true(CustomCompetitionStore.delete(str(example["id"])))
	assert_false(CustomCompetitionStore.delete(str(example["id"])))
	assert_eq(CustomCompetitionStore.list(ctx)["invalid"].size(), 0)
