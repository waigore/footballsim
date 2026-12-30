extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_news_query")
var CACHE_DIR := TestScratch.dir("cache_news_query")
const SEED := 7452

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	assert_true(TestNewsFixture.build(SAVE_DIR, CACHE_DIR, "_news_query_pristine"),
		"the news pristine was not built")
	pristine_ready = true


func after_all() -> void:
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
	assert_true(pristine_ready, "the news query pristine was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _day(season: Variant, offset: int = 0) -> String:
	var base := str(season.save.current_date())
	if offset == 0:
		return base
	var unix := Time.get_unix_time_from_datetime_string(base.substr(0, 10) + "T00:00:00")
	var date := Time.get_datetime_dict_from_unix_time(unix + float(offset) * 86400.0)
	return "%04d-%02d-%02d" % [int(date["year"]), int(date["month"]), int(date["day"])]


func _follow_club(club: String) -> void:
	PLDatabase.execute(
		"INSERT OR IGNORE INTO league_interest (club_id) VALUES (?);", [club])


func _follow_player(player_id: String) -> void:
	PLDatabase.execute(
		"INSERT OR IGNORE INTO player_interest (player_id) VALUES (?);", [player_id])


func _ingest(season: Variant, dedupe: String, kind: String, category: String,
		date: String, clubs: Array = [], player_id: String = "",
		competition_id: String = "", saga: String = "", ref_kind: String = "",
		ref_id: String = "") -> int:
	var facts := NewsIngestFacts.blank()
	if not clubs.is_empty():
		facts["club_id"] = str(clubs[0])
	if clubs.size() > 1:
		facts["other_club_id"] = str(clubs[1])
	facts["player_id"] = player_id
	facts["competition_id"] = competition_id
	NewsIngestFacts.seal(facts, category, kind, date)
	var id := NewsStore.ingest({"category": category, "kind": kind, "date": date,
		"dedupe": dedupe, "facts": facts, "saga_key": saga, "ref_kind": ref_kind,
		"ref_id": ref_id, "visual_kind": "transfer",
		"season_index": season.save.season_index()})
	assert_gt(id, 0, "the helper ingest %s failed" % dedupe)
	return id


func test_unread_followed_counts_only_allowed_followed_rows() -> void:
	var season = _fresh("followed")
	var save = season.save
	var date := _day(season)
	_follow_club("C-A")
	_follow_player("P-1")
	var signed := _ingest(season, "f|1", "signed", "transfers", date, ["C-A"])
	var rumour := _ingest(season, "f|2", "rumour", "transfers", date, ["C-A"])
	var world := _ingest(season, "f|3", "signed", "transfers", date, ["C-B"])
	var player := _ingest(season, "f|4", "signed", "transfers", date, [], "P-1")
	var other := _ingest(season, "f|5", "signed", "transfers", date, ["C-B"], "P-2")
	assert_eq(NewsQuery.unread_followed_ids(save, date), [signed, player],
		"the followed ids were wrong")
	assert_eq(NewsQuery.unread_followed_count(save, date), 2, "the followed count was wrong")
	assert_true(NewsQuery.has_unread(save, date), "has_unread missed the followed alerts")
	LeagueInterestAlerts.set_mask(save, "C-A",
		LeagueInterestAlerts.ALL | LeagueInterestAlerts.BIT_RUMOUR)
	assert_eq(NewsQuery.unread_followed_count(save, date), 3,
		"turning the rumour alert on did not count the rumour")
	assert_true(NewsQuery.mark_viewed(save, signed), "mark_viewed refused")
	assert_eq(NewsQuery.unread_followed_count(save, date), 2, "mark_viewed kept the row unread")
	assert_eq(NewsQuery.mark_followed_viewed(save, date), 2,
		"mark_followed_viewed counted the wrong rows")
	assert_eq(NewsQuery.unread_followed_count(save, date), 0,
		"mark_followed_viewed left rows unread")
	assert_false(NewsQuery.has_unread(save, date), "has_unread stayed true after reading")
	assert_ne(world, other, "the unfollowed inserts collided")


func test_front_page_builds_hero_top_latest_and_stays_within_budget() -> void:
	var season = _fresh("front")
	var save = season.save
	var date := _day(season)
	var ids: Array = []
	ids.append(_ingest(season, "p|0", "cup_final", "competitions", date, ["C-A"]))
	for i in range(3):
		ids.append(_ingest(season, "p|s%d" % i, "signed", "transfers", date, ["C-A"]))
	ids.append(_ingest(season, "p|i", "injury", "players", date, ["C-A"]))
	for i in range(7):
		ids.append(_ingest(season, "p|m%d" % i, "match_result", "competitions", date, ["C-A"]))
	PLDatabase.query_count = 0
	var data := NewsQuery.front_page(save, {"lens": "world"})
	assert_lte(PLDatabase.query_count, 4, "front_page ran more than four statements")
	assert_eq(int(data["rows"].size()), 12, "front_page lost rows")
	assert_eq(int((data["hero"] as Dictionary).get("id", 0)), ids[0],
		"the lead hero was not the highest importance story")
	var top: Array = data["top"]
	assert_eq(top.size(), NewsQuery.TOP_LIMIT, "the top stories did not fill to eight")
	assert_eq((data["latest"] as Array).size(), 3, "latest carried the wrong remainder")
	var latest_ids: Array = []
	for raw in data["latest"]:
		latest_ids.append(int((raw as Dictionary).get("id", 0)))
	assert_eq(latest_ids, [ids[7], ids[6], ids[5]],
		"latest was not newest id first on a date tie")
	assert_eq(int(data["unread"]), 0, "an unfollowed world page counted unread")
	assert_false(bool(data["follows"]), "a save without follows reported follows")
	PLDatabase.query_count = 0
	var reader := NewsQuery.article(save, ids[0])
	assert_lte(PLDatabase.query_count, 4, "article ran more than four statements")
	assert_eq(int((reader["article"] as Dictionary).get("id", 0)), ids[0],
		"the reader lost its article")


func test_front_page_filters_by_lens_category_and_entity() -> void:
	var season = _fresh("filters")
	var save = season.save
	var date := _day(season)
	_follow_club("C-A")
	var transfer := _ingest(season, "g|1", "signed", "transfers", date, ["C-A"], "", "CMP1")
	var competition := _ingest(season, "g|2", "match_result", "competitions", date, ["C-A"],
		"", "CMP1")
	var rumour := _ingest(season, "g|3", "rumour", "transfers", date, ["C-A"])
	var manager := _ingest(season, "g|4", "sack", "managers", date, ["C-B"])
	var player := _ingest(season, "g|5", "injury", "players", date, [], "P-1")
	assert_eq(_ids(NewsQuery.front_page(save, {"category": "transfers"})),
		[transfer, rumour], "the category filter was wrong")
	assert_eq(_ids(NewsQuery.front_page(save, {"club_id": "C-B"})), [manager],
		"the club filter was wrong")
	assert_eq(_ids(NewsQuery.front_page(save, {"player_id": "P-1"})), [player],
		"the player filter was wrong")
	assert_eq(_ids(NewsQuery.front_page(save, {"competition_id": "CMP1"})),
		[transfer, competition], "the competition filter was wrong")
	var following := NewsQuery.front_page(save, {"lens": "following"})
	assert_eq(_ids(following), [transfer, competition],
		"FOLLOWING let a disallowed rumour or unfollowed row in")
	assert_true(bool(following["follows"]), "FOLLOWING did not see the followed club")
	assert_eq(_ids(NewsQuery.front_page(save, {"lens": "following",
		"category": "transfers"})), [transfer], "the FOLLOWING category filter was wrong")
	assert_eq(int(following["unread"]), 2, "the FOLLOWING page counted unread wrongly")


func _ids(data: Dictionary) -> Array:
	var out: Array = []
	for raw in data["rows"]:
		out.append(int((raw as Dictionary).get("id", 0)))
	return out


func test_article_returns_entities_saga_and_related() -> void:
	var season = _fresh("article")
	var save = season.save
	var date := _day(season)
	var first := _ingest(season, "a|1", "signed", "transfers", _day(season, -10), ["C-A"],
		"P-1", "CMP1", "war|s1", "war", "W1")
	var second := _ingest(season, "a|2", "interest_open", "transfers", _day(season, -5),
		["C-A"], "P-1", "CMP1", "war|s1", "war", "W1")
	var third := _ingest(season, "a|3", "bid_raised", "transfers", _day(season, -1), ["C-B"],
		"P-1", "CMP1", "war|s1", "war", "W1")
	var related := _ingest(season, "a|4", "sack", "managers", date, ["C-B"], "", "CMP1")
	var unrelated := _ingest(season, "a|5", "injury", "players", date, ["C-C"], "P-9")
	var data := NewsQuery.article(save, first)
	assert_eq(int((data["article"] as Dictionary).get("id", 0)), first,
		"the article row was wrong")
	var entities: Array = data["entities"]
	assert_eq(entities.size(), 3, "the article did not list its three entities")
	var saga: Array = data["saga"]
	assert_eq(saga.size(), 3, "the saga lost its stages")
	var saga_ids: Array = []
	for raw in saga:
		saga_ids.append(int((raw as Dictionary).get("id", 0)))
	assert_eq(saga_ids, [first, second, third], "the saga did not sort date ascending")
	var related_ids: Array = []
	for raw in data["related"]:
		related_ids.append(int((raw as Dictionary).get("id", 0)))
	assert_true(related_ids.has(third), "related coverage missed the shared player")
	assert_true(related_ids.has(related), "related coverage missed the shared competition")
	assert_false(related_ids.has(unrelated), "related coverage kept an unrelated article")
	assert_false(related_ids.has(first), "related coverage included the article itself")
	PLDatabase.query_count = 0
	var missing := NewsQuery.article(save, 999999)
	assert_true((missing["article"] as Dictionary).is_empty(), "a missing article returned a row")
	assert_lte(PLDatabase.query_count, 4, "a missing article ran too many statements")


func test_war_and_deal_queries_and_read_state() -> void:
	var season = _fresh("links")
	var save = season.save
	var date := _day(season)
	var w1 := _ingest(season, "w|1", "signed", "transfers", _day(season, -3), ["C-A"], "P-1",
		"CMP1", "war|W1", "war", "W1")
	var w2 := _ingest(season, "w|2", "bid_raised", "transfers", _day(season, -2), ["C-B"],
		"P-1", "CMP1", "war|W1", "deal", "D9")
	var d1 := _ingest(season, "d|1", "signed", "transfers", _day(season, -1), ["C-C"], "P-2",
		"CMP1", "deal|D1", "deal", "D1")
	var d2 := _ingest(season, "d|2", "rumour", "transfers", date, ["C-D"], "P-2",
		"CMP1", "deal|D1", "deal", "D1")
	var war_rows := NewsQuery.for_war(save, "W1")
	assert_eq(_row_ids(war_rows), [w2, w1], "for_war did not return the saga newest first")
	assert_eq(_row_ids(NewsQuery.for_deal(save, "D1")), [d2, d1],
		"for_deal did not return the deal saga")
	assert_eq(_row_ids(NewsQuery.for_deal(save, "D9", "W1")), [w2, w1],
		"for_deal with a war id missed the war saga")
	assert_true(NewsQuery.mark_viewed(save, w1), "mark_viewed refused a real article")
	assert_true(NewsQuery.mark_viewed(save, w1), "mark_viewed refused an already read article")
	var row := PLDatabase.row("SELECT viewed FROM news_article WHERE id = ?;", [w1])
	assert_eq(int(row.get("viewed", 0)), 1, "the article stayed unread")
	assert_eq(NewsQuery.mark_followed_viewed(save, date), 0,
		"mark_followed_viewed touched unfollowed rows")
	assert_eq(NewsQuery.unread_followed_count(save, date), 0,
		"an unfollowed save reported unread follows")
	assert_false(NewsQuery.has_unread(save, date), "has_unread was true without follows")


func _row_ids(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(int((raw as Dictionary).get("id", 0)))
	return out


func test_decode_keeps_the_row_when_facts_are_broken() -> void:
	PLDatabase.execute(
		"INSERT INTO news_article (season_index, date, category, kind, saga_key, ref_kind, "
		+ "ref_id, importance, seed, facts_json, visual_kind, viewed, dedupe_key) "
		+ "VALUES (0, '2026-09-30', 'transfers', 'rumour', '', '', '', 20, 0, "
		+ "'not json', 'transfer', 0, 'broken|facts');")
	var row := PLDatabase.row(
		"SELECT * FROM news_article WHERE dedupe_key = ?;", ["broken|facts"])
	var decoded := NewsQuery.decode(row)
	assert_eq(str(decoded.get("dedupe_key", "")), "broken|facts", "decode lost the row")
	assert_true((decoded.get("facts", "x") as Dictionary).is_empty(),
		"decode kept broken facts")


func test_the_article_query_count_stays_under_four_with_filters() -> void:
	var season = _fresh("budget")
	var save = season.save
	var date := _day(season)
	_follow_club("C-A")
	_ingest(season, "b|1", "signed", "transfers", date, ["C-A"], "P-1", "CMP1", "war|B1",
		"war", "B1")
	_ingest(season, "b|2", "bid_raised", "transfers", date, ["C-A"], "P-1", "CMP1", "war|B1",
		"war", "B1")
	PLDatabase.query_count = 0
	NewsQuery.front_page(save, {"lens": "following", "category": "transfers",
		"competition_id": "CMP1", "club_id": "C-A", "player_id": "P-1"})
	assert_lte(PLDatabase.query_count, 4, "the filtered front page ran more than four statements")
	PLDatabase.query_count = 0
	NewsQuery.unread_followed_count(save, date)
	assert_eq(PLDatabase.query_count, 1, "unread_followed_count ran more than one statement")
