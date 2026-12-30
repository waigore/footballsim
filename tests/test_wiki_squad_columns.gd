extends GdToolsTest


const PREFS_FILE := "test_wiki_squad_columns_prefs.cfg"


func test_the_column_catalog_has_every_group_and_head() -> void:
	var ids := WikiSquadColumns.all_ids()
	for id in WikiSquadColumns.DEFAULT_IDS:
		assert_in(id, ids, "the catalog lost the %s column" % id)
	var groups := WikiSquadColumns.groups()
	var titles: Array = []
	for group in groups:
		titles.append(str((group as Dictionary).get("title", "")))
	assert_eq(titles, ["CORE INFO", "REGISTRATION & AVAILABILITY", "FACE ATTRIBUTES",
		"DETAILED ATTRIBUTES", "EXTRAS", "SEASON STATS", "CONTRACT"],
		"the picker groups moved")
	for key in ["crossing", "finishing", "heading_accuracy", "short_passing", "volleys",
			"dribbling", "curve", "fk_accuracy", "long_passing", "ball_control",
			"acceleration", "sprint_speed", "agility", "reactions", "balance",
			"shot_power", "jumping", "stamina", "strength", "long_shots",
			"aggression", "interceptions", "positioning", "vision", "penalties",
			"composure", "marking_awareness", "standing_tackle", "sliding_tackle",
			"gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes"]:
		assert_in(str(key), ids, "a detailed attribute column went missing: %s" % str(key))
	assert_eq(WikiSquadColumns.head_of("dribbling"), "DRB", "dribbling kept the face short")
	assert_eq(WikiSquadColumns.head_of("sprint_speed"), "SPR", "sprint speed kept the face short")
	assert_eq(WikiSquadColumns.head_of("gk_diving"), "G-DIV", "diving lost its glove prefix")
	assert_eq(WikiSquadColumns.head_of("gk_handling"), "G-HAN", "handling lost its glove prefix")
	assert_eq(WikiSquadColumns.head_of("gk_kicking"), "G-KIC", "kicking lost its glove prefix")
	assert_eq(WikiSquadColumns.head_of("gk_positioning"), "G-POS",
		"keeper positioning lost its glove prefix")
	assert_eq(WikiSquadColumns.head_of("gk_reflexes"), "G-REF", "reflexes lost its glove prefix")
	var groups_detail := WikiSquadColumns.detailed_groups()
	assert_eq(groups_detail.size(), AttrView.GROUPS.size() + 1,
		"the detailed groups lost a band or the glove band")
	assert_eq(str((groups_detail.back() as Dictionary).get("title", "")), "GLOVE",
		"the detailed groups lost the glove band")


func test_the_presets_match_the_accepted_column_lists() -> void:
	var default_ids := WikiSquadColumns.preset_columns("Default")
	assert_eq(default_ids, ["num", "player", "pos", "nat", "age", "ovr", "cond", "avg5",
		"reg", "note", "status"], "the default preset moved")
	var default_heads: Array = []
	for id in default_ids:
		default_heads.append(WikiSquadColumns.head_of(str(id)))
	assert_eq(default_heads, ["#", "PLAYER", "POS", "NAT", "AGE", "OVR", "COND", "AVG 5",
		"REG", "NOTE", "STATUS"], "the default column heads moved")
	var face := WikiSquadColumns.preset_columns("Face Stats")
	assert_eq(face.slice(0, 8), default_ids.slice(0, 8), "Face Stats changed its core columns")
	for id in ["pac", "sho", "pas", "dri", "def", "phy", "div", "han", "kic", "ref", "spd"]:
		assert_in(id, face, "Face Stats lost the face column %s" % id)
	assert_false(face.has("crossing"), "Face Stats kept a detailed attribute")
	assert_false(face.has("reg"), "Face Stats kept a registration column")
	var all_attrs := WikiSquadColumns.preset_columns("All Attributes")
	for id in ["reg", "note", "status", "pac", "crossing", "dribbling", "gk_reflexes",
			"pot", "wf", "sm", "rep"]:
		assert_in(id, all_attrs, "All Attributes lost the %s column" % id)
	for id in ["apps", "gls", "ast", "yc", "rc", "wage", "expires"]:
		assert_false(all_attrs.has(id), "All Attributes kept the opt-in %s column" % id)
	assert_eq(WikiSquadColumns.preset_names(), ["Default", "Face Stats", "All Attributes"],
		"the preset list moved")


func test_columns_persist_through_prefs_normalised() -> void:
	var path := TestScratch.file(PREFS_FILE)
	var chosen := WikiSquadColumns.normalize({"columns": ["reg", "note", "team", "player",
		"workrate"], "forced": ["note", "status", "bogus"]})
	assert_eq(chosen["columns"], ["num", "player", "reg", "note"],
		"normalize dropped the pins or kept an unknown column")
	assert_eq(chosen["forced"], ["note"], "normalize kept a forced column that is not enabled")
	assert_true(WikiSquadColumns.save(chosen, path), "the squad columns did not save")
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(path), OK, "the prefs file did not load")
	var raw: Variant = cfg.get_value("ui", "wiki_squad_columns", "")
	var stored: Variant = JSON.parse_string(str(raw))
	assert_true(stored is Dictionary, "the saved squad columns are not JSON")
	assert_eq((stored as Dictionary).get("columns", []), ["num", "player", "reg", "note"],
		"the saved column list is wrong")
	assert_eq((stored as Dictionary).get("forced", []), ["note"], "the saved forced list is wrong")
	var loaded := WikiSquadColumns.load(path)
	assert_eq(loaded["columns"], ["num", "player", "reg", "note"],
		"the load changed the column list")
	_write_raw(cfg, path, "not json")
	assert_eq(WikiSquadColumns.load(path)["columns"], WikiSquadColumns.DEFAULT_IDS,
		"malformed prefs did not fall back to Default")
	_write_raw(cfg, path, "{\"columns\":\"nope\"}")
	assert_eq(WikiSquadColumns.load(path)["columns"], WikiSquadColumns.DEFAULT_IDS,
		"a malformed columns value did not fall back to Default")
	_write_raw(cfg, path, "")
	assert_eq(WikiSquadColumns.load(path)["columns"], WikiSquadColumns.DEFAULT_IDS,
		"an empty preference did not fall back to Default")


func _write_raw(cfg: ConfigFile, path: String, raw: String) -> void:
	cfg.set_value("ui", "wiki_squad_columns", raw)
	assert_eq(cfg.save(path), OK, "the raw prefs probe did not save")


func test_presets_reset_forced_and_edits_become_custom() -> void:
	var state := WikiSquadColumns.normalize({"columns": WikiSquadColumns.DEFAULT_IDS,
		"forced": ["note", "status"]})
	assert_eq(WikiSquadColumns.preset_of(state), "CUSTOM", "a forced column still read Default")
	var preset := WikiSquadColumns.apply_preset(state, "Face Stats")
	assert_eq((preset["forced"] as Array).size(), 0, "choosing a preset kept a forced column")
	assert_eq(WikiSquadColumns.preset_of(preset), "FACE STATS", "Face Stats did not read back")
	var toggled := WikiSquadColumns.toggle(preset, "note")
	assert_true((toggled["forced"] as Array).has("note"),
		"enabling NOTE did not force it on")
	assert_eq(WikiSquadColumns.preset_of(toggled), "CUSTOM", "an edit kept the preset name")
	var off := WikiSquadColumns.toggle(toggled, "note")
	assert_false((off["columns"] as Array).has("note"), "disabling NOTE left the column on")
	assert_false((off["forced"] as Array).has("note"), "disabling NOTE left it forced")
	var pinned := WikiSquadColumns.toggle(preset, "player")
	assert_true((pinned["columns"] as Array).has("player"), "the picker removed the player pin")


func test_picker_hints_show_only_when_they_apply() -> void:
	var cache := {
		"squad": [{"id": "p1", "name": "A. Player", "number": 1, "pos": "ST", "ovr": 50,
			"age": 20, "nationality": "England"}],
		"registration": true, "show_condition": true, "conditions": {},
		"roster": {"p1": {"state": "registered", "reason": "", "u21_exempt": 0,
			"permit_state": "ok", "permit_reason": ""}},
		"summary": {"permit_floor": 0}, "competition_id": "PL", "stand_in": "", "absences": {},
		"save": true, "batches": {},
	}
	var state := WikiSquadColumns.normalize({"columns": WikiSquadColumns.DEFAULT_IDS,
		"forced": []})
	assert_eq(WikiSquadCache.hint_of("cond", cache, state), "",
		"COND showed SEASON ONLY while a season was bound")
	assert_eq(WikiSquadCache.hint_of("note", cache, state), "SHOWN WHEN PRESENT",
		"an auto-hidden NOTE column lost its hint")
	assert_eq(WikiSquadCache.hint_of("status", cache, state), "SHOWN WHEN PRESENT",
		"an auto-hidden STATUS column lost its hint")
	cache["show_condition"] = false
	assert_eq(WikiSquadCache.hint_of("cond", cache, state), "SEASON ONLY",
		"COND lost SEASON ONLY without a bound season")
	cache["show_condition"] = true
	var forced := WikiSquadColumns.normalize({"columns": WikiSquadColumns.DEFAULT_IDS,
		"forced": ["note", "status"]})
	assert_eq(WikiSquadCache.hint_of("note", cache, forced), "",
		"a forced NOTE column kept the auto-hide hint")
	assert_eq(WikiSquadCache.hint_of("status", cache, forced), "",
		"a forced STATUS column kept the auto-hide hint")
	var off := WikiSquadColumns.normalize({"columns": ["num", "player"], "forced": []})
	assert_eq(WikiSquadCache.hint_of("note", cache, off), "",
		"a disabled NOTE column kept the auto-hide hint")
	var filled := cache.duplicate(true)
	filled["roster"] = {"p1": {"state": "unlisted", "reason": "list_full", "u21_exempt": 0,
		"permit_state": "ok", "permit_reason": ""}}
	assert_eq(WikiSquadCache.hint_of("note", filled, state), "",
		"a NOTE column with content kept the auto-hide hint")
	assert_eq(WikiSquadCache.hint_of("status", filled, state), "SHOWN WHEN PRESENT",
		"an empty STATUS column lost its hint beside a filled NOTE")
	cache["registration"] = false
	assert_eq(WikiSquadCache.hint_of("note", cache, state), "",
		"a snapshot page without registration data kept the auto-hide hint")
