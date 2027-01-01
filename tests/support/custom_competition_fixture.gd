class_name TestCustomCompetitionFixture
extends RefCounted


const EXAMPLE := "res://data/custom_competition_example.json"
const CLUB := "res://data/custom_club_example.json"
const SEED := 2417

static var save_dir := ""
static var cache_dir := ""
static var customs := ""
static var clubs := ""
static var example: Dictionary = {}
static var custom_id := ""


static func setup() -> void:
	save_dir = TestScratch.dir("saves_test_custom_competition_install")
	cache_dir = TestScratch.dir("cache_test_custom_competition_install")
	customs = TestScratch.new_dir("custom_competition_install_files")
	clubs = TestScratch.new_dir("custom_competition_install_clubs")
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	LeagueSave.dir = save_dir
	CustomCompetitionStore.dir = customs
	CustomClubStore.dir = clubs
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var club_doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CLUB))
	CustomClubStore.write(club_doc)
	example = JSON.parse_string(FileAccess.get_file_as_string(EXAMPLE))
	var written := CustomCompetitionStore.write(example)
	if not bool(written.get("ok", false)):
		push_error("the example did not write: %s" % str(written))
	custom_id = CustomCompetitionInstall.internal_id(str(example["id"]))


static func teardown() -> void:
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


static func _create(name: String, comps: Array, cups: bool = false, countries: Array = [],
		placements: Array = [], selections: Array = [], seed: int = SEED):
	return TestWorldCache.open(name, "generated", "", seed, comps, cups, countries,
		false, false, "", placements, false, selections)


static func _write_doc(doc: Dictionary) -> String:
	var written := CustomCompetitionStore.write(doc)
	if not bool(written.get("ok", false)):
		return ""
	return str(doc["id"])


static func attached_case() -> Dictionary:
	var out := {"created": false, "error": LeagueSave.last_error}
	var season = _create("Custom Attached", ["NL"], false, [], [], [str(example["id"])])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	out["created"] = true
	out["active"] = season.save.actives.has(custom_id)
	out["above"] = LeagueTiers.above(custom_id)
	out["table_size"] = (season.record.standings.table(custom_id) as Array).size()
	var row: Dictionary = PLRepository.shared().competition(custom_id)
	out["name"] = str(row.get("name", ""))
	out["short"] = str(row.get("short_name", ""))
	var installed := CustomCompetitionLoadCheck.entries(season.save)
	out["installed_count"] = installed.size()
	out["installed_id"] = str((installed[0] as Dictionary).get("custom_competition_id", "")) \
		if not installed.is_empty() else ""
	out["club_entry_count"] = CustomClubLoadCheck.entries(season.save).size()
	var missing: Array = []
	for slot in ((installed[0] as Dictionary).get("club_ids", []) as Array) \
			if not installed.is_empty() else []:
		if PLRepository.shared().club(str(slot)).is_empty():
			missing.append(str(slot))
	out["missing_clubs"] = missing
	out["referenced_save"] = LeagueSaveCatalog.referencing_competition(str(example["id"])).has(
		"Custom Attached")
	out["referenced_comp"] = CustomCompetitionCatalog.referencing(str(example["id"])).has(
		"Custom Attached")
	season.close()
	return out


static func standalone_case() -> Dictionary:
	var out := {"created": false, "error": ""}
	var doc: Dictionary = example.duplicate(true)
	doc["id"] = CustomCompetitionDefaults.uuid_from("custom-competition-fixture|standalone")
	doc["identity"]["name"] = "Border Sunday"
	doc["identity"]["short"] = "Border Sunday"
	doc["identity"]["code"] = "BSD"
	doc["link"] = {"mode": "standalone"}
	doc["rules"]["promotion_places"] = 0
	doc["rules"]["relegation_places"] = 0
	for raw in doc["participants"]:
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "existing_club":
			(raw as Dictionary)["claim"] = false
	var id := _write_doc(doc)
	if id == "":
		out["error"] = "the standalone file did not write"
		return out
	var cid := CustomCompetitionInstall.internal_id(id)
	var season = _create("Standalone Custom", ["PL"], false, [], [], [id])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	out["created"] = true
	out["members"] = LeagueMembership.members(cid, "member").size()
	out["table_size"] = (season.record.standings.table(cid) as Array).size()
	var shipped_ok := true
	var listed_ok := true
	for raw in doc["participants"]:
		var slot: Dictionary = raw
		var club_id := CustomCompetitionParticipants.ref_of(slot)
		if str(slot.get("kind", "")) == "existing_club":
			if PLRepository.competition_of(club_id) == cid:
				shipped_ok = false
			if not LeagueMembership.members(cid, "member").has(club_id):
				listed_ok = false
	out["shipped_ok"] = shipped_ok
	out["listed_ok"] = listed_ok
	season.close()
	return out


static func zones_case() -> Dictionary:
	var out := {"created": false, "error": ""}
	var doc: Dictionary = example.duplicate(true)
	doc["id"] = CustomCompetitionDefaults.uuid_from("custom-competition-fixture|zones")
	doc["identity"]["name"] = "Border Regional"
	doc["identity"]["short"] = "Border Regional"
	doc["identity"]["code"] = "BRG"
	doc["link"] = {"mode": "standalone"}
	doc["rules"]["promotion_places"] = 0
	doc["rules"]["relegation_places"] = 0
	doc["rules"]["zones"] = 2
	doc["rules"]["zone_size"] = 3
	for raw in doc["participants"]:
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "existing_club":
			(raw as Dictionary)["claim"] = false
	var id := _write_doc(doc)
	if id == "":
		out["error"] = "the regional file did not write"
		return out
	var cid := CustomCompetitionInstall.internal_id(id)
	var season = _create("Regional Custom", ["PL"], false, [], [], [id])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	out["created"] = true
	out["rows"] = int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_zone WHERE competition_id = ?;", [cid]).get("n", 0))
	out["groups"] = ArgentinaSchedule.zones(cid).size()
	out["fixtures"] = int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = ?;",
		[cid]).get("n", 0))
	season.close()
	return out


static func cups_case() -> Dictionary:
	var out := {"created": false, "error": ""}
	var cup := CustomCompetitionDefaults.blank("cup", 700, "England",
		CustomCompetitionDefaults.uuid_from("custom-competition-fixture|cup"))
	var cup_id := _write_doc(cup)
	var sup := CustomCompetitionDefaults.blank("supercup", 701, "England",
		CustomCompetitionDefaults.uuid_from("custom-competition-fixture|supercup"))
	var sup_id := _write_doc(sup)
	if cup_id == "" or sup_id == "":
		out["error"] = "the cup files did not write"
		return out
	var season = _create("Custom Cups", ["PL"], true, ["England"], [], [cup_id, sup_id])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	out["created"] = true
	var cid := CustomCompetitionInstall.internal_id(cup_id)
	var sid := CustomCompetitionInstall.internal_id(sup_id)
	out["cup_active"] = LeagueCupActive.ids(season.save).has(cid)
	out["super_active"] = LeagueCupActive.ids(season.save).has(sid)
	var first_round := str(((cup["rules"]["rounds"] as Array)[0] as Dictionary)["id"])
	out["has_round"] = LeagueCup.has_round(cid, first_round)
	out["tie_count"] = LeagueCupState.tie_count(cid, first_round)
	out["entrants"] = LeagueCup.entrants(cid, first_round).size()
	out["super_ties"] = LeagueCupState.tie_count(sid, "F")
	var installed := CustomCompetitionLoadCheck.entries(season.save)
	out["installed_count"] = installed.size()
	var no_finance: Array = []
	var unseated: Array = []
	var no_row: Array = []
	for entry in installed:
		for club_id in ((entry as Dictionary).get("club_ids", []) as Array):
			if PLRepository.shared().club(str(club_id)).is_empty():
				no_row.append(str(club_id))
			if MarketFinance.club(str(club_id)).is_empty():
				no_finance.append(str(club_id))
			if CustomClubStaff.seated(str(club_id)) == "":
				unseated.append(str(club_id))
	out["no_row"] = no_row
	out["no_finance"] = no_finance
	out["unseated"] = unseated
	season.close()
	return out


static func replacement_case() -> Dictionary:
	var out := {"created": false, "error": ""}
	var rep := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, 900)
	rep["id"] = CustomCompetitionDefaults.uuid_from("custom-competition-fixture|replacement")
	rep["identity"]["name"] = "Serie B Custom"
	rep["identity"]["short"] = "Serie B Custom"
	rep["identity"]["code"] = "SBC"
	for i in range(15):
		(rep["participants"][i] as Dictionary)["claim"] = true
	for i in range(15, 20):
		rep["participants"][i] = {"kind": "inline_club",
			"club": CustomCompetitionDefaults.inline_club("modest", 900 + i, "ITA",
				"New Club %d" % (i + 1))}
	var rid := _write_doc(rep)
	if rid == "":
		out["error"] = "the replacement file did not write"
		return out
	var cid := CustomCompetitionInstall.internal_id(rid)
	var original: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'SB' ORDER BY id;"):
		original.append(str(row["id"]))
	var comps := LeagueFloors.floor_set({"Italy": "SB"})
	var season = _create("Replace SB", comps, false, [], [], [rid])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	out["created"] = true
	out["active"] = season.save.actives.has(cid)
	out["old_inactive"] = not season.save.actives.has("SB")
	out["above"] = LeagueTiers.above(cid)
	var excised: Array = []
	for club_id in original:
		if PLRepository.competition_of(str(club_id)) == cid:
			continue
		excised.append(str(club_id))
	out["excised_count"] = excised.size()
	var gone := true
	for club_id in excised:
		if not PLDatabase.row("SELECT id FROM club WHERE id = ?;", [club_id]).is_empty():
			gone = false
	out["excised_gone"] = gone
	var ci_members := LeagueMembership.members("CI", "R1") + LeagueMembership.members("CI", "PR")
	var missing_pool: Array = []
	var stale_pool: Array = []
	for club_id in LeagueMembership.members(cid, "member"):
		if not ci_members.has(club_id):
			missing_pool.append(club_id)
	for club_id in excised:
		if ci_members.has(club_id):
			stale_pool.append(club_id)
	out["missing_pool"] = missing_pool
	out["stale_pool"] = stale_pool
	out["pr"] = LeagueMembership.members("CI", "PR").size()
	out["r1"] = LeagueMembership.members("CI", "R1").size()
	out["r16"] = LeagueMembership.members("CI", "R16").size()
	var couplings: Variant = JSON.parse_string(
		str(season.save.meta.get(CustomCompetitionInstall.COUPLINGS_KEY, "[]")))
	out["couplings"] = (couplings as Array).size() if couplings is Array else 0
	out["sa_relegation"] = int(season.save.rules_for("SA").get("relegation_places", 0))
	out["custom_promotion"] = int(season.save.rules_for(cid).get("promotion_places", 0))
	season.close()
	return out


static func rollover_case() -> Dictionary:
	var out := {"created": false, "error": ""}
	var season = _create("Border Rollover", ["NL"], false, [], [], [str(example["id"])])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	TestSeasonMint.mark_finished(season)
	season.record.standings.recompute()
	var bottom: Array = season.record.standings.table(custom_id)
	var top: Array = season.record.standings.table("NL")
	var promoted: Array = []
	for i in range(4):
		promoted.append(str((bottom[i] as Dictionary)["club_id"]))
	var relegated: Array = []
	for i in range(top.size() - 4, top.size()):
		relegated.append(str((top[i] as Dictionary)["club_id"]))
	var before_bottom := PLCompetitions.clubs(custom_id)
	var before_top := PLCompetitions.clubs("NL")
	season.summary()
	var up_ok := true
	for club_id in promoted:
		if LeaguePyramid.competition_of(str(club_id)) != "NL":
			up_ok = false
	var down_ok := true
	for club_id in relegated:
		if LeaguePyramid.competition_of(str(club_id)) != custom_id:
			down_ok = false
	out["created"] = true
	out["up_ok"] = up_ok
	out["down_ok"] = down_ok
	out["bottom_before"] = before_bottom
	out["bottom_after"] = PLCompetitions.clubs(custom_id)
	out["top_before"] = before_top
	out["top_after"] = PLCompetitions.clubs("NL")
	season.close()
	return out


static func invalid_cases() -> Dictionary:
	var out := {}
	var twin := example.duplicate(true)
	twin["id"] = CustomCompetitionDefaults.uuid_from("custom-competition-fixture|twin")
	twin["identity"]["name"] = "Border Twin"
	twin["identity"]["code"] = "BDT"
	twin["participants"][0] = {"kind": "inline_club",
		"club": CustomCompetitionDefaults.inline_club("modest", 801, "ENG", "Twin Club")}
	var twin_id := _write_doc(twin)
	var job := LeagueSeasonBoot.begin_create("Twin Attach", "generated", "", SEED, ["NL"],
		false, [], false, false, "", [], false, [str(example["id"]), twin_id])
	job.run_to_end()
	out["twin_failed"] = job.failed
	out["twin_error"] = str(job.error)
	var claimant: Dictionary = example.duplicate(true)
	claimant["id"] = CustomCompetitionDefaults.uuid_from("custom-competition-fixture|claimant")
	claimant["identity"]["name"] = "Claim League"
	claimant["identity"]["code"] = "CLM"
	claimant["participants"][0] = {"kind": "inline_club",
		"club": CustomCompetitionDefaults.inline_club("modest", 802, "ENG", "Claim Club")}
	var spl: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'SPL' ORDER BY id LIMIT 5;"):
		spl.append(str(row["id"]))
	for i in range(5):
		claimant["participants"][i + 1] = {"kind": "existing_club", "club_id": spl[i],
			"claim": true}
	var claim_id := _write_doc(claimant)
	var comps := LeagueFloors.floor_set({"England": "NL", "Scotland": "SL2"})
	var made = _create("Active Claim", comps, false, [], [], [claim_id])
	out["claim_failed"] = made == null
	out["claim_error"] = LeagueSave.last_error
	out["claim_id"] = claim_id
	return out


static func exclusivity_case() -> Dictionary:
	var club_id := str((JSON.parse_string(FileAccess.get_file_as_string(CLUB)) as Dictionary)["id"])
	var placed := [{"slot_id": "ENG-ARS1", "custom_club_id": club_id}]
	var made = _create("Double Use", ["NL"], false, [], placed, [str(example["id"])])
	return {"failed": made == null, "error": LeagueSave.last_error}


static func load_case() -> Dictionary:
	var out := {"created": false, "error": ""}
	var season = _create("Load Check", ["NL"], false, [], [], [str(example["id"])])
	if season == null:
		out["error"] = LeagueSave.last_error
		return out
	var path: String = season.save.path
	season.close()
	var edited: Dictionary = example.duplicate(true)
	edited["identity"]["name"] = "Border League Edited"
	CustomCompetitionStore.write(edited)
	var opened := LeagueSaveBoot.open(path)
	if opened == null:
		out["error"] = LeagueSave.last_error
		return out
	out["created"] = true
	out["drift"] = CustomCompetitionLoadCheck.drift_for(opened)
	out["row_name"] = str(PLRepository.shared().competition(custom_id).get("name", ""))
	CustomCompetitionLoadCheck.dismiss(opened)
	out["dismissed"] = CustomCompetitionLoadCheck.drift_for(opened).is_empty()
	opened.close()
	CustomCompetitionStore.delete(str(example["id"]))
	var blocked := LeagueSaveBoot.open(path)
	out["missing_rejected"] = blocked == null
	out["missing_error"] = LeagueSave.last_error
	CustomCompetitionStore.write(example)
	return out


static func dynamic_fuzz() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var failures: Array = []
	for i in range(60):
		var parent: String = ["NL", "SD"][rng.randi_range(0, 1)]
		var places: int = rng.randi_range(1, 4)
		var case := {
			"links": [{"competition_id": "custom:F%d" % i, "mode": "attach_below",
				"parent": parent}],
			"shipped": ["PL", "CH", "L1", "L2", "NL", "SA", "SB", "SC3", "SD"],
			"rules": {parent: {"relegation_places": places},
				"custom:F%d" % i: {"promotion_places": places}},
			"clubs": [{"club_id": "C%d" % i, "competition_id": "custom:F%d" % i,
				"mode": "claim"}],
			"custom_clubs": [{"custom_club_id": "U%d" % i, "competition_id": "custom:F%d" % i}],
			"rollover": {"before": {parent: 20, "custom:F%d" % i: places},
				"after": {parent: 20, "custom:F%d" % i: places}},
		}
		var clean := LeagueSetupConstraints.scan("custom_competition",
			{"custom_install_cases": [case]})
		if _ids(clean).has("C-SETUP-13"):
			failures.append("round %d clean raised C-SETUP-13" % i)
		var broken := case.duplicate(true)
		match rng.randi_range(0, 4):
			0:
				(broken["links"] as Array).append({"competition_id": "custom:X%d" % i,
					"mode": "attach_below", "parent": parent})
			1:
				(broken["rules"][parent] as Dictionary)["relegation_places"] = places + 1
			2:
				(broken["clubs"] as Array).append({"club_id": "C%d" % i,
					"competition_id": "custom:X%d" % i, "mode": "claim"})
			3:
				broken["placements"] = [{"custom_club_id": "U%d" % i,
					"slot_id": "ENG-ARS1"}]
			4:
				(broken["rollover"]["after"] as Dictionary)["custom:F%d" % i] = places + 1
		var found := LeagueSetupConstraints.scan("custom_competition",
			{"custom_install_cases": [broken]})
		if not _ids(found).has("C-SETUP-13"):
			failures.append("round %d broken read green" % i)
	return failures


static func load_fuzz() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var failures: Array = []
	var entry := {"custom_competition_id": "comp-1", "competition_name": "Border League",
		"fingerprint": "fp"}
	for i in range(30):
		var kind: int = rng.randi_range(0, 2)
		var read := {"ok": true, "competition": {"id": "comp-1"}, "fingerprint": "fp"}
		var verdict := "clean"
		var mutated := false
		var message := ""
		if kind == 1:
			read = {"ok": false, "competition": {}, "fingerprint": "",
				"errors": ["file: missing"]}
			verdict = "blocked"
			message = CustomCompetitionLoadCheck.message([{"competition_name": "Border League",
				"path": "x", "reason": "is missing"}])
		elif kind == 2:
			read["fingerprint"] = "fp%d" % i
			verdict = "drift"
		var case := {"entry": entry, "read": read, "verdict": verdict,
			"mutated": mutated, "message": message}
		var clean := LeagueSetupConstraints.scan("custom_competition",
			{"load_cases": [case]})
		if _ids(clean).has("C-SETUP-14"):
			failures.append("load %d clean raised C-SETUP-14" % i)
		var broken := case.duplicate(true)
		broken["mutated"] = true
		if kind == 1:
			broken["message"] = "Cannot open"
		var found := LeagueSetupConstraints.scan("custom_competition",
			{"load_cases": [broken]})
		if not _ids(found).has("C-SETUP-14"):
			failures.append("load %d broken read green" % i)
	return failures


static func runtime_audit() -> Array:
	var season = _create("Runtime Audit", ["NL"], false, [], [], [str(example["id"])])
	if season == null:
		return ["the runtime audit save was not created: %s" % LeagueSave.last_error]
	var state := CustomCompetitionAudit.state_case(season.save)
	var report := LeagueSetupConstraints.scan("custom_competition", {"install_cases": [state]})
	season.close()
	return _ids(report)


static func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for raw in (report.get("breaches", []) as Array):
		out.append(str((raw as Dictionary).get("id", "")))
	return out
