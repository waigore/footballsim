extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_news_copy")
var CACHE_DIR := TestScratch.dir("cache_news_copy")

const KINDS := {
	"transfers": ["signed", "forced", "war_resolved", "interest_open", "bid_raised",
		"bid_withdrawn", "rumour", "failed", "blocked", "war_blocked", "war_collapsed",
		"unregistered", "loan", "loan_converted", "loan_option", "loan_recall",
		"loan_expiry", "shed", "relisted", "released", "ffp_embargo", "ffp_lift",
		"ffp_book", "ffp_clear", "link_affiliation_formed", "link_affiliation_ended",
		"link_pact_formed", "link_pact_ended", "promoted"],
	"competitions": ["match_result", "upset", "title_swing", "relegation_swing",
		"cup_final", "continental_round", "cup_draw"],
	"managers": ["sack", "appoint", "poach", "resign", "mutual", "retire", "expire",
		"review", "block", "unblock", "promote", "trophy"],
	"players": ["injury", "suspension", "milestone", "record", "streak",
		"youth_promotion"],
}
const FAMILIES := [
	["transfers", "signed"], ["transfers", "interest_open"], ["transfers", "blocked"],
	["transfers", "loan"], ["transfers", "bid_withdrawn"], ["transfers", "unregistered"],
	["competitions", "match_result"], ["competitions", "cup_draw"],
	["competitions", "cup_final"], ["competitions", "title_swing"],
	["managers", "sack"], ["managers", "trophy"], ["players", "injury"],
	["players", "milestone"], ["players", "youth_promotion"],
]
const BAD_TOKENS := ["<null>", "null", "None", "  ", " ,", "..", "{", "}", "_"]

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	assert_true(TestNewsFixture.build(SAVE_DIR, CACHE_DIR, "_news_copy_pristine"),
		"the news copy pristine was not built")
	pristine_ready = true


func after_all() -> void:
	NewsIngest.quiet = false
	for season in opened:
		season.close()
	opened.clear()
	pristine_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	assert_true(pristine_ready, "the news copy pristine was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _rich_facts() -> Dictionary:
	var f := NewsIngestFacts.blank()
	f["player_id"] = "P-1"
	f["player_name"] = "L. Test"
	f["player_pos"] = "ST"
	f["player_ovr"] = 88
	f["club_id"] = "C-HU"
	f["club_name"] = "Harbour United"
	f["club_country"] = "England"
	f["other_club_id"] = "C-RV"
	f["other_club_name"] = "Riverside FC"
	f["from_club_id"] = "C-VT"
	f["from_club_name"] = "Valley Town"
	f["to_club_id"] = "C-HU"
	f["to_club_name"] = "Harbour United"
	f["competition_id"] = "C-PL"
	f["competition_name"] = "Premier League"
	f["competition_short"] = "PL"
	f["manager_id"] = "M-1"
	f["manager_name"] = "A. Coach"
	f["fixture_id"] = "F-1"
	f["home_club_id"] = "C-HU"
	f["home_club_name"] = "Harbour United"
	f["away_club_id"] = "C-RV"
	f["away_club_name"] = "Riverside FC"
	f["home_goals"] = 2
	f["away_goals"] = 1
	f["matchday"] = 5
	f["stage"] = "F"
	f["stage_name"] = "FINAL"
	f["scorers"] = [
		{"player_id": "P-1", "player_name": "L. Test", "club_id": "C-HU",
			"club_name": "Harbour United", "minute": 12, "penalty": false,
			"own_goal": false},
		{"player_id": "P-9", "player_name": "R. Guest", "club_id": "C-RV",
			"club_name": "Riverside FC", "minute": 45, "penalty": true,
			"own_goal": false},
	]
	f["fee"] = 5_900_000
	f["ask"] = 6_500_000
	f["bid"] = 4_800_000
	f["wage"] = 80_000
	f["years"] = 4
	f["state"] = "signed"
	f["reason_code"] = "window_closed"
	f["reason_text"] = "window closed"
	f["detail"] = "first_option"
	f["detail_text"] = "first option"
	f["grade"] = "MUSCLE"
	f["days"] = 14
	f["matches"] = 3
	f["due_on"] = "2026-10-15"
	f["milestone_label"] = "20 GOALS"
	f["milestone_value"] = 20
	f["date"] = "2026-09-30"
	return f


func _article(category: String, kind: String, seed_value: int = 17, id: int = 1,
		saga_key: String = "", facts: Dictionary = {}) -> Dictionary:
	var f := _rich_facts() if facts.is_empty() else facts.duplicate(true)
	f["category"] = category
	f["kind"] = kind
	f["date"] = str(f.get("date", "2026-09-30"))
	return {
		"id": id,
		"date": str(f.get("date", "2026-09-30")),
		"category": category,
		"kind": kind,
		"saga_key": saga_key,
		"ref_kind": "",
		"ref_id": "",
		"importance": 40,
		"seed": seed_value,
		"visual_kind": "",
		"facts_json": JSON.stringify(f, "", true),
	}


func _tuned_facts(kind: String) -> Dictionary:
	var f := _rich_facts()
	if kind == "cup_draw":
		f["fixture_id"] = ""
		f["home_club_name"] = ""
		f["away_club_name"] = ""
		f["home_goals"] = 0
		f["away_goals"] = 0
		f["scorers"] = []
	if kind == "trophy":
		f["detail"] = "Manager of the Month"
		f["detail_text"] = "Manager of the Month"
	if kind == "injury":
		f["milestone_value"] = 0
	if kind == "suspension":
		f["detail"] = "red"
		f["detail_text"] = "red"
	if kind == "youth_promotion":
		f["milestone_label"] = ""
		f["milestone_value"] = 0
	return f


func _combined_text(out: Dictionary) -> String:
	var parts: Array = [str(out.get("headline", "")), str(out.get("deck", ""))]
	for para in out.get("body", []):
		parts.append(str(para))
	return " ".join(parts).to_lower()


func _check_text(text: String, label: String) -> void:
	for token in BAD_TOKENS:
		assert_false(text.find(str(token)) >= 0,
			"%s carries bad token %s: %s" % [label, str(token), text])


func _assert_article(out: Dictionary, label: String, require_facts: bool = true) -> void:
	for key in ["article_id", "category", "category_label", "kind", "date", "dateline",
			"headline", "deck", "body", "key_facts", "timeline", "visual_kind"]:
		assert_true(out.has(str(key)), "%s misses %s" % [label, str(key)])
	var headline := str(out.get("headline", ""))
	assert_true(headline != "", "%s empty headline" % label)
	assert_eq(headline, headline.to_upper(), "%s headline not uppercase" % label)
	assert_true(headline.length() <= 72, "%s headline too long" % label)
	assert_false(headline.ends_with("."), "%s headline ends in a period" % label)
	if headline != "NEWS UPDATE":
		assert_between(headline.split(" ", false).size(), 4, 14, "%s headline words" % label)
	var deck := str(out.get("deck", ""))
	assert_true(deck != "", "%s empty deck" % label)
	assert_true(deck.ends_with("."), "%s deck does not end in a period" % label)
	assert_true(deck.length() <= 160, "%s deck too long" % label)
	assert_true(str(out.get("dateline", "")) != "", "%s empty dateline" % label)
	var body: Array = out.get("body", [])
	assert_between(body.size(), 3, 5, "%s paragraph count" % label)
	var words := 0
	for para in body:
		var text := str(para)
		assert_true(text != "", "%s empty paragraph" % label)
		assert_true(text.ends_with("."), "%s paragraph missing period" % label)
		words += text.split(" ", false).size()
		_check_text(text, label)
	assert_between(words, 60, 260, "%s word count" % label)
	_check_text(headline, label)
	_check_text(deck, label)
	_check_text(str(out.get("dateline", "")), label)
	var facts: Array = out.get("key_facts", [])
	if require_facts:
		assert_true(facts.size() >= 1, "%s has no key facts" % label)
	for raw in facts:
		assert_true(raw is Dictionary, "%s key fact is not an object" % label)
		var entry: Dictionary = raw
		var label_text := str(entry.get("label", ""))
		var value := str(entry.get("value", ""))
		assert_true(label_text != "", "%s empty fact label" % label)
		assert_true(value != "", "%s empty fact value" % label)
		_check_text(label_text, label)
		_check_text(value, label)
	for raw in out.get("timeline", []):
		if raw is Dictionary:
			_check_text(str((raw as Dictionary).get("text", "")), label)


func test_every_category_and_kind_composes_clean_copy() -> void:
	for category in KINDS:
		for kind in KINDS[category]:
			var article := _article(category, str(kind), 17, 1, "", _tuned_facts(str(kind)))
			var out := NewsCopy.compose(article)
			var label := "%s/%s" % [str(category), str(kind)]
			_assert_article(out, label)
			assert_eq(str(out["category"]), str(category), "%s category drifted" % label)
			assert_eq(str(out["kind"]), str(kind), "%s kind drifted" % label)
			assert_eq(str(out["category_label"]), NewsCopy.category_label(str(category)),
				"%s category label drifted" % label)
			assert_eq(int(out["article_id"]), 1, "%s article id drifted" % label)
			assert_true(str(out["visual_kind"]) != "", "%s has no visual kind" % label)
	var unknown_kind := NewsCopy.compose(_article("transfers", "mystery_kind", 9))
	_assert_article(unknown_kind, "transfers/mystery_kind")


func test_unknown_category_returns_the_generic_news_update() -> void:
	var out := NewsCopy.compose(_article("weather", "storm", 5))
	_assert_article(out, "weather/storm", false)
	assert_eq(str(out["headline"]), "NEWS UPDATE", "unknown headline drifted")
	assert_eq(str(out["category_label"]), "NEWS", "unknown category label drifted")


func test_category_label_maps_known_and_unknown_values() -> void:
	assert_eq(NewsCopy.category_label("transfers"), "TRANSFERS", "transfers label")
	assert_eq(NewsCopy.category_label("competitions"), "COMPETITIONS", "competitions label")
	assert_eq(NewsCopy.category_label("managers"), "MANAGERS", "managers label")
	assert_eq(NewsCopy.category_label("players"), "PLAYERS", "players label")
	assert_eq(NewsCopy.category_label("other"), "NEWS", "unknown label")
	assert_eq(NewsCopy.category_label("  "), "NEWS", "blank label")


func test_compose_is_deterministic_across_calls_and_reload() -> void:
	var article := _article("transfers", "signed", 99)
	var first := JSON.stringify(NewsCopy.compose(article), "", true)
	assert_eq(JSON.stringify(NewsCopy.compose(article), "", true), first,
		"repeated compose drifted")
	var reloaded: Dictionary = JSON.parse_string(JSON.stringify(article))
	var third := JSON.stringify(NewsCopy.compose(reloaded), "", true)
	assert_eq(third, first, "compose changed after save and load")


func test_compose_leaves_the_global_rng_untouched() -> void:
	for category in KINDS:
		var kind := str(KINDS[category][0])
		seed(4242)
		var control := randi()
		seed(4242)
		NewsCopy.compose(_article(str(category), kind, 11, 1, "", _tuned_facts(kind)))
		assert_eq(randi(), control, "%s compose consumed the global RNG" % str(category))


func test_changing_the_seed_changes_the_headline_for_each_category() -> void:
	for category in KINDS:
		var kind := str(KINDS[category][0])
		var seen := {}
		for seed_value in range(0, 40):
			var out := NewsCopy.compose(_article(str(category), kind, seed_value, 1, "",
				_tuned_facts(kind)))
			seen[str(out["headline"])] = true
		assert_gt(seen.size(), 1, "%s headline never varied by seed" % str(category))


func test_every_family_has_at_least_three_headline_and_deck_variants() -> void:
	for pair in FAMILIES:
		var category := str(pair[0])
		var kind := str(pair[1])
		var heads := {}
		var decks := {}
		for seed_value in range(0, 60):
			var out := NewsCopy.compose(_article(category, kind, seed_value, 1, "",
				_tuned_facts(kind)))
			heads[str(out["headline"])] = true
			decks[str(out["deck"])] = true
		assert_true(heads.size() >= 3,
			"%s/%s has only %d headline variants" % [category, kind, heads.size()])
		assert_true(decks.size() >= 3,
			"%s/%s has only %d deck variants" % [category, kind, decks.size()])


func test_null_and_missing_fields_degrade_cleanly() -> void:
	var bad := ["<null>", "null", "None", "", "   "]
	var banned_keys := ["player_name", "from_club_name", "to_club_name", "club_name",
		"manager_name", "competition_name", "stage_name", "grade", "due_on", "reason_text",
		"reason_code", "detail_text", "detail", "milestone_label"]
	for category in KINDS:
		var facts := _rich_facts()
		facts["fixture_id"] = "F-1"
		for index in range(banned_keys.size()):
			facts[banned_keys[index]] = bad[index % bad.size()]
		facts["scorers"] = []
		facts["fee"] = 0
		facts["ask"] = 0
		facts["bid"] = 0
		facts["days"] = 0
		facts["matches"] = 0
		facts["milestone_value"] = 0
		for kind in KINDS[category]:
			var article := _article(str(category), str(kind), 23, 1, "", facts)
			var out := NewsCopy.compose(article)
			_assert_article(out, "null/%s/%s" % [str(category), str(kind)], false)
	var bare := {
		"id": 5,
		"date": "2026-09-30",
		"category": "competitions",
		"kind": "match_result",
		"seed": 3,
		"saga_key": "",
		"visual_kind": "",
		"facts_json": "{}",
	}
	var bare_out := NewsCopy.compose(bare)
	_assert_article(bare_out, "bare", false)
	assert_eq(str(bare_out["headline"]), NewsCopyText.GENERIC_HEADLINE,
		"a bare match did not fall back to the generic headline")
	var invalid: Dictionary = NewsCopy.compose({
		"id": 6,
		"date": "",
		"category": "players",
		"kind": "injury",
		"seed": 2,
		"facts_json": "{not json",
	})
	_assert_article(invalid, "invalid-json", false)
	assert_eq(str(invalid["dateline"]), "PLAYERS", "empty date dateline drifted")


func test_key_facts_follow_the_fixed_order_and_values() -> void:
	var facts := _rich_facts()
	facts["reason_text"] = "window closed"
	var article := {
		"id": 10,
		"date": "2026-09-30",
		"category": "transfers",
		"kind": "signed",
		"saga_key": "deal|9",
		"seed": 4,
		"visual_kind": "transfer",
		"facts_json": JSON.stringify(facts, "", true),
	}
	var other := article.duplicate(true)
	other["id"] = 11
	other["kind"] = "interest_open"
	var out := NewsCopy.compose(article, [article, other])
	var entries: Array = out["key_facts"]
	var labels: Array = []
	for raw in entries:
		labels.append(str((raw as Dictionary)["label"]))
	assert_eq(labels, ["PLAYER", "FROM", "TO", "FEE", "ASK", "STATUS", "REASON", "SAGA"],
		"transfer key fact order drifted")
	var values := {}
	for raw in entries:
		values[str((raw as Dictionary)["label"])] = str((raw as Dictionary)["value"])
	assert_eq(values["PLAYER"], "L. Test", "player fact drifted")
	assert_eq(values["FROM"], "Valley Town", "from fact drifted")
	assert_eq(values["TO"], "Harbour United", "to fact drifted")
	assert_eq(values["FEE"], MarketCurrency.format(5_900_000), "fee fact drifted")
	assert_eq(values["ASK"], MarketCurrency.format(6_500_000), "ask fact drifted")
	assert_eq(values["STATUS"], "SIGNED", "status fact drifted")
	assert_eq(values["SAGA"], "2 STAGES", "saga fact drifted")
	var match_facts := _rich_facts()
	match_facts["pens_home"] = 4
	match_facts["pens_away"] = 3
	match_facts["extra_time"] = 1
	var match_out := NewsCopy.compose(_article("competitions", "match_result", 4, 12, "",
		match_facts))
	var match_labels := {}
	for raw in match_out["key_facts"]:
		var entry: Dictionary = raw
		match_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(match_labels["COMPETITION"], "Premier League", "competition fact")
	assert_eq(match_labels["STAGE"], "FINAL", "stage fact")
	assert_eq(match_labels["SCORE"], "2–1 (PENS 4–3) (AET)", "score fact")
	assert_eq(match_labels["SCORERS"], "L. Test 12', R. Guest 45'", "scorers fact")
	assert_eq(match_labels["DETAIL"], "FULL SIM", "detail fact")
	var job_facts := _rich_facts()
	job_facts["reason_text"] = ""
	job_facts["reason_code"] = ""
	job_facts["detail"] = "name_clash"
	job_facts["detail_text"] = "name_clash"
	var job_out := NewsCopy.compose(_article("managers", "appoint", 4, 13, "", job_facts))
	var job_labels := {}
	for raw in job_out["key_facts"]:
		var entry: Dictionary = raw
		job_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(job_labels["MANAGER"], "A. Coach", "manager fact")
	assert_eq(job_labels["CLUB"], "Harbour United", "club fact")
	assert_eq(job_labels["FROM"], "Valley Town", "manager from fact")
	assert_eq(job_labels["REASON"], "shares the manager's name", "manager reason fact")
	var injury_facts := _rich_facts()
	injury_facts["milestone_value"] = 0
	var injury_out := NewsCopy.compose(_article("players", "injury", 4, 14, "", injury_facts))
	var injury_labels := {}
	for raw in injury_out["key_facts"]:
		var entry: Dictionary = raw
		injury_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(injury_labels["EVENT"], "INJURY · MUSCLE", "injury event fact")
	assert_eq(injury_labels["RETURN"], "15/OCT/2026",
		"injury return fact")
	assert_eq(injury_labels["PLAYER"], "L. Test", "injury player fact")
	var suspension_facts := _rich_facts()
	suspension_facts["reason_text"] = ""
	suspension_facts["reason_code"] = ""
	suspension_facts["detail"] = "red"
	suspension_facts["detail_text"] = "red"
	var suspension_out := NewsCopy.compose(_article("players", "suspension", 4, 15, "",
		suspension_facts))
	var suspension_labels := {}
	for raw in suspension_out["key_facts"]:
		var entry: Dictionary = raw
		suspension_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(suspension_labels["EVENT"], "SUSPENSION · RED", "suspension event fact")
	assert_eq(suspension_labels["MATCHES"], "3 MATCHES", "suspension matches fact")
	var gold_facts := _rich_facts()
	gold_facts["milestone_label"] = "20 GOALS"
	gold_facts["milestone_value"] = 20
	var gold_out := NewsCopy.compose(_article("players", "milestone", 4, 16, "", gold_facts))
	var gold_labels := {}
	for raw in gold_out["key_facts"]:
		var entry: Dictionary = raw
		gold_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(gold_labels["EVENT"], "20 GOALS", "milestone event fact")
	assert_eq(gold_labels["VALUE"], "20", "milestone value fact")


func test_grounding_uses_snapshot_values_and_survives_db_edits() -> void:
	var season = _fresh("grounding")
	var save = season.save
	var clubs: Array = PLDatabase.rows("SELECT id FROM club ORDER BY id LIMIT 2;")
	var players: Array = PLDatabase.rows("SELECT id FROM player ORDER BY id LIMIT 1;")
	assert_gt(clubs.size(), 1, "the fixture lacks two clubs")
	assert_gt(players.size(), 0, "the fixture lacks a player")
	var from_id := str((clubs[0] as Dictionary).get("id", ""))
	var to_id := str((clubs[1] as Dictionary).get("id", ""))
	var player_id := str((players[0] as Dictionary).get("id", ""))
	var date := str(save.current_date())
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, player_id)
	NewsIngestFacts.club(facts, "from_club_", from_id)
	NewsIngestFacts.club(facts, "to_club_", to_id)
	facts["club_id"] = to_id
	NewsIngestFacts.club(facts, "club_", to_id)
	facts["fee"] = 5_900_000
	NewsIngestFacts.seal(facts, "transfers", "signed", date)
	var player_name := str(facts.get("player_name", ""))
	assert_true(player_name != "", "the fixture player has no name")
	var id := NewsStore.ingest({
		"category": "transfers",
		"kind": "signed",
		"date": date,
		"dedupe": "copy-grounding|1",
		"facts": facts,
		"saga_key": "",
		"ref_kind": "club",
		"ref_id": to_id,
		"visual_kind": "transfer",
		"season_index": save.season_index(),
	})
	assert_gt(id, 0, "the grounding article was refused")
	var first_bundle := NewsQuery.article(save, id)
	var first := JSON.stringify(NewsCopy.compose(first_bundle["article"],
		first_bundle["saga"]), "", true)
	assert_true(first.find(player_name) >= 0, "the player name is missing from the copy")
	assert_true(first.find(MarketCurrency.format(5_900_000)) >= 0,
		"the formatted fee is missing from the copy")
	PLDatabase.execute("UPDATE player SET name = 'Later Renamed' WHERE id = ?;", [player_id])
	PLDatabase.execute("UPDATE club SET name = 'Later Club' WHERE id = ?;", [to_id])
	var second_bundle := NewsQuery.article(save, id)
	var second := JSON.stringify(NewsCopy.compose(second_bundle["article"],
		second_bundle["saga"]), "", true)
	assert_eq(second, first, "later DB edits changed the generated copy")


func test_an_eight_stage_saga_has_no_five_stage_cap_and_reads_seller_to_buyer() -> void:
	var kinds := ["interest_open", "bid_raised", "bid_withdrawn", "failed", "unregistered",
		"signed", "war_resolved", "signed"]
	var stages: Array = []
	for index in range(kinds.size()):
		var facts := _rich_facts()
		facts["date"] = "2026-09-%02d" % (index + 1)
		if kinds[index] == "bid_raised":
			facts["detail"] = "first_option"
			facts["detail_text"] = "first option"
		if kinds[index] == "failed":
			facts["reason_code"] = "wage_budget"
			facts["reason_text"] = "wage budget"
		if kinds[index] == "unregistered":
			facts["reason_code"] = "list_full"
			facts["reason_text"] = "squad list full"
		stages.append(_article("transfers", str(kinds[index]), 7 + index, index + 1,
			"war|s9", facts))
	var newest: Dictionary = stages[stages.size() - 1]
	var out := NewsCopy.compose(newest, stages)
	var timeline: Array = out["timeline"]
	assert_eq(timeline.size(), 8, "the 5-stage cap returned")
	for index in range(timeline.size()):
		var entry: Dictionary = timeline[index]
		assert_eq(str(entry["date"]), "2026-09-%02d" % (index + 1), "timeline order drifted")
		assert_eq(str(entry["kind"]), str(kinds[index]), "timeline kind drifted")
		assert_eq(bool(entry["current"]), index == timeline.size() - 1,
			"current marker drifted at stage %d" % index)
		assert_true(str(entry["date_label"]) != "", "stage %d date label missing" % index)
	var open_text := str((timeline[0] as Dictionary)["text"])
	assert_true(open_text.find("Harbour United opened the bidding for L. Test") >= 0,
		"opening stage text drifted: %s" % open_text)
	var matched := str((timeline[1] as Dictionary)["text"])
	assert_true(matched.find("matched the leading offer") >= 0,
		"first option bid text drifted: %s" % matched)
	var withdrawn := str((timeline[2] as Dictionary)["text"])
	assert_true(withdrawn.find("withdrew from the race") >= 0,
		"withdrawn stage text drifted: %s" % withdrawn)
	var failed := str((timeline[3] as Dictionary)["text"])
	assert_true(failed.find("Valley Town") >= 0 and failed.find("Harbour United") >= 0,
		"failed stage lost seller or buyer: %s" % failed)
	assert_true(failed.find("wage budget") >= 0, "failed stage lost plain reason: %s" % failed)
	var unregistered := str((timeline[4] as Dictionary)["text"])
	assert_true(unregistered.find("squad list full") >= 0,
		"unregistered stage lost registration reason: %s" % unregistered)
	assert_false(unregistered.find("list_full") >= 0,
		"unregistered stage leaked the raw code: %s" % unregistered)
	var signed := str((timeline[5] as Dictionary)["text"])
	assert_true(signed.find("L. Test joined Harbour United from Valley Town") >= 0,
		"signed stage seller to buyer direction drifted: %s" % signed)
	assert_true(signed.find(MarketCurrency.format(5_900_000)) >= 0,
		"signed stage lost the fee: %s" % signed)
	var newest_facts := {}
	for raw in out["key_facts"]:
		var fact: Dictionary = raw
		newest_facts[str(fact["label"])] = str(fact["value"])
	assert_eq(newest_facts.get("SAGA", ""), "8 STAGES", "saga stage count drifted")
	var older := NewsCopy.compose(stages[0], stages)
	var older_timeline: Array = older["timeline"]
	assert_eq(older_timeline.size(), 8, "the older stage shrank the timeline")
	assert_true(bool((older_timeline[0] as Dictionary)["current"]),
		"the older stage was not marked current")
	assert_false(bool((older_timeline[7] as Dictionary)["current"]),
		"a later stage was marked current on the older article")
	assert_eq(NewsCopy.timeline(newest, stages), timeline, "timeline delegation drifted")


func test_a_single_stage_saga_has_no_timeline() -> void:
	var one := _article("transfers", "signed", 3, 1, "deal|single")
	var out := NewsCopy.compose(one, [one])
	assert_true((out["timeline"] as Array).is_empty(),
		"a single-stage saga produced a timeline")


func test_a_fast_summary_match_reads_cleanly_without_scorers_or_shots() -> void:
	var facts := _rich_facts()
	facts["summary_only"] = true
	facts["scorers"] = []
	facts["shots"] = []
	facts["home_goals"] = 1
	facts["away_goals"] = 0
	var out := NewsCopy.compose(_article("competitions", "match_result", 17, 21, "", facts))
	_assert_article(out, "fast-summary")
	var body_text := " ".join(out["body"]).to_lower()
	assert_true(body_text.find("fast simulation") >= 0,
		"the fast summary paragraph did not mention fast simulation: %s" % body_text)
	var labels := {}
	for raw in out["key_facts"]:
		var entry: Dictionary = raw
		labels[str(entry["label"])] = str(entry["value"])
	assert_eq(labels["DETAIL"], "FAST SIM", "fast summary detail fact drifted")
	assert_eq(labels["SCORE"], "1–0", "fast summary score drifted")
	assert_false(labels.has("SCORERS"), "empty scorers still emitted a key fact")


func test_text_helpers_humanise_reasons_and_clean_values() -> void:
	assert_eq(NewsCopyText.reason("list_full"), "squad list full", "reason mapping drifted")
	assert_eq(NewsCopyText.reason("unknown_word"), "unknown word", "unknown code mapping drifted")
	assert_eq(NewsCopyText.reason(""), NewsCopyText.FALLBACK_REASON, "blank reason fallback")
	assert_eq(NewsCopyText.registration("list_full"), "squad list full",
		"registration mapping drifted")
	assert_eq(NewsCopyText.registration(""), NewsCopyText.FALLBACK_REGISTRATION,
		"blank registration fallback")
	assert_eq(NewsCopyText.clean(null), "", "null was not cleaned")
	assert_eq(NewsCopyText.clean("<null>"), "", "angle null was not cleaned")
	assert_eq(NewsCopyText.clean("null"), "", "null text was not cleaned")
	assert_eq(NewsCopyText.clean("None"), "", "None was not cleaned")
	assert_eq(NewsCopyText.clean("   "), "", "blank was not cleaned")
	assert_eq(NewsCopyText.clean("  A   B  "), "A B", "double spaces were not collapsed")


func test_saga_stage_text_covers_every_transfer_kind_and_partial_facts() -> void:
	for kind in KINDS["transfers"]:
		var key := str(kind)
		var full := NewsCopySaga.stage_text(key, _rich_facts())
		assert_true(full != "" and full.ends_with("."), "saga %s is not a sentence" % key)
		_check_text(full, "saga/%s" % key)
		var partials: Array = [
			{},
			{"to_club_name": "Harbour United"},
			{"from_club_name": "Valley Town"},
			{"from_club_name": "Valley Town", "to_club_name": "Harbour United"},
			{"player_name": "L. Test"},
			{"club_name": "Harbour United"},
			{"player_name": "L. Test", "to_club_name": "Harbour United"},
		]
		for index in range(partials.size()):
			var facts: Dictionary = partials[index]
			var text := NewsCopySaga.stage_text(key, facts)
			assert_true(text != "" and text.ends_with("."),
				"saga partial %d %s is not a sentence" % [index, key])
			_check_text(text, "saga-%d/%s" % [index, key])


func test_match_extra_time_shootout_and_summary_variants() -> void:
	var extra := _rich_facts()
	extra["extra_time"] = 1
	extra["pens_home"] = -1
	extra["pens_away"] = -1
	var extra_out := NewsCopy.compose(_article("competitions", "match_result", 6, 31, "",
		extra))
	assert_true(" ".join(extra_out["body"]).to_lower().find("extra time") >= 0,
		"extra time was not described")
	var shootout := _rich_facts()
	shootout["extra_time"] = 0
	shootout["pens_home"] = 5
	shootout["pens_away"] = 4
	var shootout_out := NewsCopy.compose(_article("competitions", "cup_final", 6, 32, "",
		shootout))
	var shootout_text := " ".join(shootout_out["body"]).to_lower()
	assert_true(shootout_text.find("penalt") >= 0 or shootout_text.find("shootout") >= 0,
		"shootout was not described")
	var fast := _rich_facts()
	fast["summary_only"] = true
	fast["scorers"] = []
	fast["pens_home"] = 4
	fast["pens_away"] = 3
	var fast_out := NewsCopy.compose(_article("competitions", "cup_final", 6, 33, "", fast))
	var fast_text := " ".join(fast_out["body"]).to_lower()
	assert_true(fast_text.find("fast simulation") >= 0, "fast shootout missed the sim label")
	assert_true(fast_text.find("penalt") >= 0 or fast_text.find("shootout") >= 0,
		"fast shootout missed the shootout text")


func test_award_player_and_text_helper_edge_cases() -> void:
	var award := _rich_facts()
	award["detail"] = ""
	award["detail_text"] = ""
	var award_out := NewsCopy.compose(_article("managers", "trophy", 9, 41, "", award))
	assert_true(" ".join(award_out["body"]).to_lower().find("a major award") >= 0,
		"award fallback was not used")
	var raw_award := _rich_facts()
	raw_award["detail"] = "manager_of_month"
	raw_award["detail_text"] = ""
	var raw_out := NewsCopy.compose(_article("managers", "trophy", 9, 42, "", raw_award))
	assert_true(JSON.stringify(raw_out).find("manager of month") >= 0,
		"raw award detail was not humanised")
	var promoted := _rich_facts()
	promoted["milestone_label"] = ""
	var promoted_out := NewsCopy.compose(_article("players", "youth_promotion", 9, 43, "",
		promoted))
	var promoted_labels := {}
	for raw in promoted_out["key_facts"]:
		var entry: Dictionary = raw
		promoted_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(promoted_labels.get("EVENT", ""), "YOUTH PROMOTION",
		"youth promotion event label drifted")
	var streak := _rich_facts()
	streak["milestone_label"] = "5 STRAIGHT WINS"
	streak["milestone_value"] = 5
	var streak_out := NewsCopy.compose(_article("players", "streak", 9, 44, "", streak))
	var streak_labels := {}
	for raw in streak_out["key_facts"]:
		var entry: Dictionary = raw
		streak_labels[str(entry["label"])] = str(entry["value"])
	assert_eq(streak_labels.get("EVENT", ""), "5 STRAIGHT WINS", "streak event drifted")
	assert_eq(streak_labels.get("VALUE", ""), "5", "streak value drifted")
	assert_eq(NewsCopyText.status_label("", ""), "TRANSFER UPDATE", "empty status fallback")
	assert_eq(NewsCopyText.status_label("mystery_kind", ""), "MYSTERY KIND",
		"unknown status fallback")
	assert_eq(NewsCopyText.detail_for({"detail": "some_code"}, "ffp_embargo"),
		NewsCopyText.FALLBACK_REGISTRATION, "ffp registration fallback drifted")
	assert_eq(NewsCopyText.detail_for({"detail": "foo_bar"}, "signed"), "foo bar",
		"transfer detail humanisation drifted")
	assert_eq(NewsCopyText.detail_for({"detail_text": "foo_bar"}, "unregistered"),
		NewsCopyText.FALLBACK_REGISTRATION, "unregistered detail fallback drifted")
	assert_eq(NewsCopyText.detail_for({"detail": "list_full"}, "ffp_embargo"),
		"squad list full", "ffp registration mapping drifted")
	assert_eq(NewsCopy._headline(""), NewsCopyText.GENERIC_HEADLINE, "empty headline fallback")
	assert_eq(NewsCopy._deck(""), NewsCopyText.GENERIC_DECK, "empty deck fallback")
	assert_eq(NewsCopy._deck("x".repeat(200)), NewsCopyText.GENERIC_DECK,
		"long deck fallback drifted")
	var many: Array = ["One sentence here.", "Two sentence here.", "Three sentence here.",
		"Four sentence here.", "Five sentence here.", "Six sentence here."]
	assert_eq(NewsCopy._body(many).size(), 5, "body cap dropped below five")
	var text_rng := RandomNumberGenerator.new()
	text_rng.seed = 3
	assert_eq(NewsCopyText.render("A {x", {"x": "B"}), "", "unclosed slot rendered")
	assert_eq(NewsCopyText.render("A {x}", {}), "", "missing slot rendered")
	assert_eq(NewsCopyText.render("A {x}", {"x": ""}), "", "empty slot rendered")
	assert_eq(NewsCopyText.choose(text_rng, [], {}), "", "empty variants rendered")
	assert_eq(NewsCopyText.choose_headline(text_rng, [], {}), "", "empty headline rendered")
	assert_eq(NewsCopyText.choose_deck(text_rng, [], {}), NewsCopyText.GENERIC_DECK,
		"empty deck variants drifted")
	assert_false(NewsCopyText.headline_ok(""), "empty headline was accepted")
	assert_false(NewsCopyText.headline_ok("SHORT"), "short headline was accepted")
	assert_false(NewsCopyText.headline_ok("A B C D."), "period headline was accepted")
	assert_false(NewsCopyText.headline_ok("A B C D E F G H I J K L M N O"),
		"long headline was accepted")
	assert_false(NewsCopyText.deck_ok(""), "empty deck was accepted")
	assert_false(NewsCopyText.deck_ok("no period"), "unfinished deck was accepted")


func test_cup_draw_and_played_matches_use_separate_templates() -> void:
	for seed_value in range(0, 40):
		var draw_out := NewsCopy.compose(_article("competitions", "cup_draw",
			seed_value, 51, "", _tuned_facts("cup_draw")))
		var draw_text := _combined_text(draw_out)
		assert_true(draw_text.find("draw") >= 0,
			"cup_draw seed %d never mentioned the draw: %s" % [seed_value, draw_text])
		for banned in ["result", "match ended", "scoreline", "thriller", "harbour united",
				"riverside fc", "goals"]:
			assert_false(draw_text.find(str(banned)) >= 0,
				"cup_draw seed %d carried match copy %s: %s" % [seed_value, str(banned), draw_text])
		for kind in ["cup_final", "title_swing", "relegation_swing", "continental_round"]:
			var played_out := NewsCopy.compose(_article("competitions", str(kind),
				seed_value, 52, "", _tuned_facts(str(kind))))
			var played_text := _combined_text(played_out)
			assert_false(played_text.find("draw") >= 0,
				"%s seed %d carried draw copy: %s" % [str(kind), seed_value, played_text])


func test_bid_withdrawn_and_unregistered_use_dedicated_copy() -> void:
	for seed_value in range(0, 40):
		var withdrawn_out := NewsCopy.compose(_article("transfers", "bid_withdrawn",
			seed_value, 61, "", _tuned_facts("bid_withdrawn")))
		var withdrawn_text := _combined_text(withdrawn_out)
		for active in ["enter race", "entered the race", "opened the bidding",
				"opened their pursuit", "raised their offer", "raised their bid",
				"step up pursuit", "draws harbour united interest", "make move for",
				"made their position clear"]:
			assert_false(withdrawn_text.find(str(active)) >= 0,
				"bid_withdrawn seed %d used active pursuit copy %s: %s" % [seed_value,
					str(active), withdrawn_text])
		assert_true(withdrawn_text.find("withdraw") >= 0
				or withdrawn_text.find("pulled out") >= 0
				or withdrawn_text.find("ended their pursuit") >= 0
				or withdrawn_text.find("step back") >= 0
				or withdrawn_text.find("no longer pursuing") >= 0,
			"bid_withdrawn seed %d lacked withdrawal copy: %s" % [seed_value, withdrawn_text])
		var unregistered_out := NewsCopy.compose(_article("transfers", "unregistered",
			seed_value, 62, "", _tuned_facts("unregistered")))
		var unregistered_text := _combined_text(unregistered_out)
		for failed in ["move to harbour united blocked", "falls through",
				"did not go through", "failed to go through", "remains with valley town",
				"stays where they are", "hits the rocks"]:
			assert_false(unregistered_text.find(str(failed)) >= 0,
				"unregistered seed %d used failed-move copy %s: %s" % [seed_value,
					str(failed), unregistered_text])
		assert_true(unregistered_text.find("registration") >= 0,
			"unregistered seed %d lost the registration block: %s" % [seed_value,
				unregistered_text])
		assert_true(unregistered_text.find("signed") >= 0
				or unregistered_text.find("signing") >= 0
				or unregistered_text.find("joins") >= 0
				or unregistered_text.find("completed the move") >= 0,
			"unregistered seed %d lost the completed signing: %s" % [seed_value,
				unregistered_text])


func test_milestone_and_record_never_use_academy_copy_and_promotion_is_separate() -> void:
	for seed_value in range(0, 40):
		for kind in ["milestone", "record", "streak"]:
			var out := NewsCopy.compose(_article("players", str(kind), seed_value, 71, "",
				_tuned_facts(str(kind))))
			var text := _combined_text(out)
			for banned in ["academy promote", "promoted by", "youth promotion",
					"first team"]:
				assert_false(text.find(str(banned)) >= 0,
					"%s seed %d used academy copy %s: %s" % [str(kind), seed_value,
						str(banned), text])
		var promoted_out := NewsCopy.compose(_article("players", "youth_promotion",
			seed_value, 72, "", _tuned_facts("youth_promotion")))
		var promoted_text := _combined_text(promoted_out)
		assert_true(promoted_text.find("promot") >= 0
				or promoted_text.find("academy") >= 0,
			"youth_promotion seed %d lost promotion copy: %s" % [seed_value,
				promoted_text])
