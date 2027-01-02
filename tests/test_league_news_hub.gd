extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_league_news_hub")
var CACHE_DIR := TestScratch.dir("cache_league_news_hub")
const SEED := 7452
const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	assert_true(TestNewsFixture.build(SAVE_DIR, CACHE_DIR, "_league_news_hub_pristine"),
		"the news pristine was not built")
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	pristine_ready = false
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fresh(name: String):
	assert_true(pristine_ready, "the news pristine was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _date(season: Variant) -> String:
	return str(season.save.current_date())


func _clubs(season: Variant) -> Array:
	return PLDatabase.rows("SELECT id, name, abbr FROM club ORDER BY id LIMIT 4;")


func _club_of(season: Variant, index: int = 0) -> String:
	var rows := _clubs(season)
	if index >= rows.size():
		return ""
	return str((rows[index] as Dictionary).get("id", ""))


func _player_of(club: String) -> String:
	return str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? LIMIT 1;",
		[club]).get("id", ""))


func _follow(club: String) -> void:
	PLDatabase.execute("INSERT OR IGNORE INTO league_interest (club_id) VALUES (?);", [club])


func _ingest(season: Variant, dedupe: String, kind: String, category: String,
		clubs: Array = [], player_id: String = "", competition_id: String = "",
		war_id: String = "", saga_key: String = "") -> int:
	var facts := NewsIngestFacts.blank()
	if not clubs.is_empty():
		facts["club_id"] = str(clubs[0])
	if clubs.size() > 1:
		facts["other_club_id"] = str(clubs[1])
	facts["player_id"] = player_id
	facts["competition_id"] = competition_id
	if war_id != "":
		facts["war_id"] = war_id
	NewsIngestFacts.seal(facts, category, kind, _date(season))
	var id := NewsStore.ingest({"category": category, "kind": kind, "date": _date(season),
		"dedupe": dedupe, "facts": facts, "saga_key": saga_key,
		"ref_kind": "war" if war_id != "" else "", "ref_id": war_id,
		"visual_kind": "transfer", "season_index": season.save.season_index()})
	assert_gt(id, 0, "the helper ingest %s failed" % dedupe)
	return id


func _screen(season: Variant, mode: String) -> Variant:
	return TestLeagueNewsRig.screen(self, season, mode)


func _ingest_named(season: Variant, dedupe: String, kind: String, category: String,
		club: String, player: String, visual: String) -> int:
	var facts := NewsIngestFacts.blank()
	facts["club_id"] = club
	NewsIngestFacts.club(facts, "club_", club)
	facts["competition_id"] = "PL"
	NewsIngestFacts.competition(facts, "PL")
	NewsIngestFacts.player(facts, player)
	if visual == "transfer":
		facts["from_club_id"] = club
		NewsIngestFacts.club(facts, "from_club_", club)
		facts["to_club_id"] = club
		NewsIngestFacts.club(facts, "to_club_", club)
		facts["fee"] = 25000000
		facts["state"] = "signed"
	NewsIngestFacts.seal(facts, category, kind, _date(season))
	var id := NewsStore.ingest({"category": category, "kind": kind, "date": _date(season),
		"dedupe": dedupe, "facts": facts, "saga_key": "", "ref_kind": "player",
		"ref_id": player, "visual_kind": visual, "season_index": season.save.season_index()})
	assert_gt(id, 0, "the named ingest %s failed" % dedupe)
	return id


func _fold(vp: Vector2) -> float:
	var usable: float = ChromeRhythm.usable_bottom(vp, 0.0)
	var content: float = StatusBarLayout.content_bottom(vp, 0.0, UiTheme.medium(), true)
	var reserved := usable - content
	return LeagueBody.TOP + maxf(usable - LeagueBody.TOP - reserved, 1.0)


func _item(items: Array, id: String) -> Dictionary:
	for i in items:
		if str((i as Dictionary).get("id", "")) == id:
			return i as Dictionary
	return {}


func _kinds(items: Array) -> Array:
	var out: Array = []
	for i in items:
		out.append(str((i as Dictionary).get("kind", "")))
	return out


func _all_buttons(screen: Variant) -> Array:
	var out: Array = []
	for i in screen.buttons:
		out.append(str((i as Dictionary).get("id", "")))
	return out


func _has_note(items: Array, text: String) -> bool:
	for i in items:
		var item: Dictionary = i
		if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == text:
			return true
	return false


func test_the_war_and_deal_sheets_show_related_news_or_the_empty_note() -> void:
	var season = _fresh("war_deal_news")
	var club := _club_of(season)
	var id := _ingest(season, "wd|1", "signed", "transfers", [club], "", "PL", "WAR-9",
		"war|WAR-9")
	var row: Dictionary = NewsQuery.article(season.save, id).get("article", {})
	assert_false(row.is_empty(), "the related news story was not stored")
	var war := {"empty": false, "player_id": "", "player_name": "Probe Player",
		"timeline": [], "news": [row], "state": "settled", "opens_on": "2026-08-01",
		"fee": 1000000, "ask": 1000000, "can_act": false}
	var war_items: Array = LeagueWarSheet.new().layout(DESKTOP, war)
	assert_false(_item(war_items, "news:open:%d" % id).is_empty(),
		"the war sheet lost its related news row")
	war["news"] = []
	assert_true(_has_note(LeagueWarSheet.new().layout(DESKTOP, war), "NO NEWS COVERAGE YET"),
		"the war sheet lost its empty related-news note")
	var deal := {"empty": false, "player_id": "", "player": "Probe Player", "state": "signed",
		"date": "2026-08-01", "terms": [], "checks": [], "timeline": [], "news": [row],
		"can_act": false, "window": {"open": false}}
	var deal_items: Array = LeagueDealSheet.new().layout(DESKTOP, deal)
	assert_false(_item(deal_items, "news:open:%d" % id).is_empty(),
		"the deal sheet lost its related news row")
	deal["news"] = []
	assert_true(_has_note(LeagueDealSheet.new().layout(DESKTOP, deal), "NO NEWS COVERAGE YET"),
		"the deal sheet lost its empty related-news note")


func test_the_hub_view_layers_hero_top_latest_and_story_count() -> void:
	var season = _fresh("hub_view")
	var club := _club_of(season)
	_follow(club)
	var ids: Array = []
	ids.append(_ingest(season, "h|1", "signed", "transfers", [club], "", "PL"))
	for i in range(9):
		ids.append(_ingest(season, "h|c%d" % i, "signed", "transfers", [club], "", "PL"))
	ids.append(_ingest(season, "h|p", "injury", "players", [club], "", "PL"))
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	var view := LeagueNewsHubView.build(screen)
	assert_false((view["hero"] as Dictionary).is_empty(), "the hub drew no lead hero")
	assert_eq((view["top"] as Array).size(), 8, "the hub did not fill eight top cards")
	assert_eq((view["latest"] as Array).size(), 2,
		"the hub latest rows were wrong: %d" % (view["latest"] as Array).size())
	assert_eq(int(view["count"]), 11, "the story count was wrong")
	assert_eq(int(view["unread"]), 11, "the unread count was wrong")
	assert_true(bool(view["follows"]) and bool(view["has_follows"]), "the hub forgot the follows")
	assert_true(str(view["caption"]).contains("11 STORIES"), "the caption lost its count")
	assert_eq(str(view["lens"]), "world", "the default lens drifted")
	var sheet := LeagueNewsHubSheet.new()
	var items := sheet.layout(DESKTOP, view)
	assert_false(_item(items, "continue").is_empty(), "the hub lost its CONTINUE door")
	assert_false(_item(items, "news:lens:world").is_empty(), "the hub lost its WORLD chip")
	assert_true(bool(_item(items, "news:lens:world").get("selected", false)),
		"WORLD was not selected")
	assert_false(_item(items, "news:open:%d" % int(ids[0])).is_empty(),
		"the hero did not open its story")
	assert_true(_kinds(items).has("news_hero"), "the hub drew no hero control")
	assert_true(_kinds(items).has("news_card"), "the hub drew no TOP cards")
	assert_true(_kinds(items).has("news_row"), "the hub drew no LATEST rows")
	items.append({"id": "", "kind": "title", "label": "PAINTED TITLE", "align": "right",
		"rect": Rect2(0.0, 0.0, 200.0, 20.0)})
	items.append({"id": "", "kind": "button", "label": "OFF", "disabled": true,
		"primary": true, "rect": Rect2(0.0, 0.0, 120.0, 30.0)})
	sheet.settle(items, DESKTOP)
	(sheet.board as Node).free()
	screen.queue_free()


func test_the_hub_view_reports_empty_followed_and_no_stories() -> void:
	var season = _fresh("hub_empty")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	var view := LeagueNewsHubView.build(screen)
	assert_false(bool(view["follows"]), "a fresh save reported follows")
	assert_true(LeagueNewsDoors.press(screen, "news:lens:following"), "FOLLOWING was refused")
	view = LeagueNewsHubView.build(screen)
	var empty: Dictionary = view["empty"] as Dictionary
	assert_false(empty.is_empty(), "the hub drew no empty note")
	assert_eq(str(empty.get("button_id", "")), "nav:interest",
		"the no-follows note named another door")
	var sheet := LeagueNewsHubSheet.new()
	var items := sheet.layout(DESKTOP, view)
	assert_true(_kinds(items).has("note"), "the hub drew no empty note item")
	assert_false(_item(items, "nav:interest").is_empty(), "the hub lost its TEAMS OF INTEREST door")
	sheet.settle(items, DESKTOP)
	(sheet.board as Node).free()
	screen.queue_free()


func test_the_hub_filters_pickers_search_and_clear() -> void:
	var season = _fresh("hub_filter")
	var club := _club_of(season)
	var other := _club_of(season, 1)
	_follow(club)
	var transfer := _ingest(season, "f|1", "signed", "transfers", [club], "", "PL")
	_ingest(season, "f|2", "match_result", "competitions", [other], "", "PL")
	_ingest(season, "f|3", "injury", "players", [other], _player_of(other), "PL")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_true(LeagueNewsDoors.press(screen, "news:cat:transfers"), "cat:transfers was refused")
	assert_eq(str(screen.state.news_filter["category"]), "transfers", "the category chip did not set")
	var view := LeagueNewsHubView.build(screen)
	assert_eq(int(view["count"]), 1, "the transfers filter kept other stories")
	assert_eq(int((view["hero"] as Dictionary).get("id", 0)), transfer, "the transfers hero was wrong")
	assert_true(LeagueNewsDoors.press(screen, "news:lens:following"), "lens:following was refused")
	assert_eq(str(screen.state.news_filter["lens"]), "following", "the lens did not switch")
	assert_true(LeagueNewsDoors.press(screen, "news:cat:all"), "cat:all was refused")
	assert_eq(str(screen.state.news_filter["category"]), "", "ALL kept a category")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:competition"), "pick:competition was refused")
	view = LeagueNewsHubView.build(screen)
	assert_eq(str(view["pick"]), "competition", "the picker did not open")
	assert_gt((view["picker_options"] as Array).size(), 0, "the competition picker had no options")
	var table := LeagueNewsHubSheet.new().layout(DESKTOP, view)
	assert_false(_item(table, "news:pick:query").is_empty(), "the picker drew no search field")
	assert_false(_item(table, "news:pick:all").is_empty(), "the picker drew no ALL row")
	assert_false(_item(table, "news:pick:item:PL").is_empty(), "the picker drew no competition row")
	assert_false(_item(table, "news:pick:close").is_empty(), "the picker drew no CLOSE door")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:item:PL"), "pick:item:PL was refused")
	assert_eq(str(screen.state.news_filter["competition_id"]), "PL",
		"the picker did not set the competition")
	assert_eq(str(screen.state.news_filter["pick"]), "", "the picker stayed open")
	assert_eq(str(LeagueNewsHubView.build(screen)["competition_label"]),
		"PREMIER LEAGUE", "the competition label was wrong")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused")
	assert_true(TestLeagueNewsRig.typed(screen, 0, "a"), "the picker search refused a type")
	assert_eq(str(screen.state.news_filter["query"]), "a", "the search text did not reach the filter")
	assert_true(TestLeagueNewsRig.typed(screen, KEY_BACKSPACE, ""),
		"the picker search refused a backspace")
	assert_eq(str(screen.state.news_filter["query"]), "", "the backspace did not clear the search")
	assert_true(TestLeagueNewsRig.can_back(screen), "BACK could not close the open picker")
	TestLeagueNewsRig.back(screen)
	assert_eq(str(screen.state.news_filter["pick"]), "", "BACK left the picker open")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused again")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:close"), "pick:close was refused")
	assert_eq(str(screen.state.news_filter["pick"]), "", "CLOSE left the picker open")
	assert_false(LeagueNewsDoors.press(screen, "news:pick:close"),
		"CLOSE fired with the picker already shut")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:competition"),
		"pick:competition was refused again")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:all"), "pick:all was refused")
	assert_eq(str(screen.state.news_filter["competition_id"]), "", "ALL kept the competition")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused after ALL")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:close"), "pick:close was refused after ALL")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:competition"),
		"pick:competition was refused after ALL")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:item:PL"), "pick:item:PL was refused")
	assert_true(LeagueNewsDoors.press(screen, "news:clear"), "news:clear was refused")
	assert_false(LeagueNewsDoors.press(screen, "news:clear"),
		"news:clear fired with no filter set")
	assert_eq(str(screen.state.news_filter["competition_id"]), "",
		"CLEAR FILTERS kept the competition")
	assert_true(LeagueNewsDoors.press(screen, "news:lens:world"), "lens:world was refused")
	assert_eq(int(LeagueNewsHubView.build(screen)["count"]), 3, "CLEAR FILTERS kept a filter")
	assert_false(LeagueNewsDoors.press(screen, "news:lens:cup"), "an unknown lens was accepted")
	assert_false(LeagueNewsDoors.press(screen, "news:cat:cup"), "an unknown category was accepted")
	screen.queue_free()


func test_the_picker_search_field_takes_focus_and_text() -> void:
	var season = _fresh("hub_pick_focus")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused")
	assert_eq(LeagueFieldFocus.kind_of("news:pick:query"), LeagueFieldFocus.NEWS_PICK,
		"the picker search field lost its focus kind")
	LeagueFieldFocus.press(screen, LeagueFieldFocus.NEWS_PICK)
	assert_eq(str(screen.focus.kind), LeagueFieldFocus.NEWS_PICK,
		"the picker search field did not take focus")
	assert_true(screen.text_key(0, "P".unicode_at(0)), "the picker did not take a typed letter")
	assert_eq(str(screen.state.news_filter.get("query", "")), "p",
		"the typed letter did not reach the filter")
	assert_true(screen.key(KEY_BACKSPACE), "the picker did not take a backspace")
	assert_eq(str(screen.state.news_filter.get("query", "")), "",
		"the backspace did not clear the search")
	screen.queue_free()


func test_the_first_story_opens_the_article_and_the_badge_tracks_reading() -> void:
	var season = _fresh("hub_open")
	var club := _club_of(season)
	var player := _player_of(club)
	_follow(club)
	var war_id := _ingest(season, "o|w", "signed", "transfers", [club], player, "PL", "WAR-1")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_eq(int(screen.state.news_unread), 1, "the hub did not seed the unread count")
	assert_eq(screen.panel.news_unread, 1, "the badge did not take the hub unread count")
	assert_true(LeagueNewsDoors.press(screen, "news:open:%d" % war_id), "news:open was refused")
	assert_eq(screen.mode, TestLeagueNewsRig.MODE_NEWS_ARTICLE, "opening a story left the hub mode")
	assert_eq(int(screen.state.news_article_id), war_id, "the article id did not reach the state")
	var row := PLDatabase.row("SELECT viewed FROM news_article WHERE id = ?;", [war_id])
	assert_eq(int(row.get("viewed", 0)), 1, "opening the story did not mark it read")
	assert_eq(screen.panel.news_unread, 0, "the drawer badge did not clear after reading")
	var view := LeagueNewsArticleView.build(screen)
	assert_false(bool(view["missing"]), "the opened story read as missing")
	var copy: Dictionary = view["copy"] as Dictionary
	assert_eq(str(copy.get("kind", "")), "signed", "the reader copy lost its kind")
	var actions: Array = view["actions"] as Array
	assert_false(actions.is_empty(), "the article lost its action targets")
	assert_eq(str((actions[0] as Dictionary).get("id", "")), "war:WAR-1",
		"the action target drifted: %s" % str(actions[0]))
	assert_eq(str((actions[0] as Dictionary).get("label", "")), "TRANSFER NEGOTIATIONS",
		"the action label drifted")
	var items := LeagueNewsArticleSheet.new().layout(DESKTOP, view)
	assert_true(_kinds(items).has("news_reader"), "the reader drew no hero")
	assert_true(_kinds(items).has("news_title"), "the reader drew no headline")
	assert_true(_kinds(items).has("news_deck"), "the reader drew no deck")
	assert_true(_kinds(items).has("news_para"), "the reader drew no body paragraph")
	assert_true(_kinds(items).has("news_fact"), "the reader drew no key facts")
	assert_false(_item(items, "war:WAR-1").is_empty(), "the reader lost its action button")
	assert_false(_item(items, "back").is_empty(), "the reader lost BACK")
	TestLeagueNewsRig.back(screen)
	assert_eq(screen.mode, TestLeagueNewsRig.MODE_NEWS_HUB, "BACK did not return to the hub")
	screen.queue_free()


func test_the_nav_stack_keeps_the_hub_filter_across_the_article_and_back() -> void:
	var season = _fresh("hub_nav")
	var club := _club_of(season)
	_follow(club)
	var article := _ingest(season, "n|1", "signed", "transfers", [club], "", "PL")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_true(LeagueNewsDoors.press(screen, "news:lens:following"), "lens failed")
	assert_true(LeagueNewsDoors.press(screen, "news:cat:transfers"), "category failed")
	assert_true(LeagueNewsDoors.press(screen, "news:open:%d" % article), "open failed")
	assert_eq(screen.nav.entries.size(), 1, "opening a story pushed no nav entry")
	TestLeagueNewsRig.back(screen)
	assert_eq(screen.mode, TestLeagueNewsRig.MODE_NEWS_HUB, "BACK did not return to the hub")
	assert_eq(str(screen.state.news_filter["lens"]), "following", "BACK lost the lens")
	assert_eq(str(screen.state.news_filter["category"]), "transfers", "BACK lost the category")
	screen.queue_free()


func test_the_hub_returns_to_its_wiki_overlay_before_popping_nav() -> void:
	var season = _fresh("hub_wiki")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.state.news_return = {"mode": TestLeagueNewsRig.MODE_HUB, "nav": []}
	var seen := {"wiki": false}
	screen.wiki_return_requested.connect(func() -> void: seen["wiki"] = true)
	assert_true(TestLeagueNewsRig.can_back(screen), "the wiki return was not backable")
	TestLeagueNewsRig.back(screen)
	assert_true(bool(seen["wiki"]), "BACK did not leave for the wiki")
	assert_eq(screen.mode, TestLeagueNewsRig.MODE_NEWS_HUB, "the hub changed mode on a wiki return")
	screen.queue_free()


func test_continue_on_the_hub_marks_followed_news_read() -> void:
	var season = _fresh("hub_continue")
	var club := _club_of(season)
	_follow(club)
	_ingest(season, "c|1", "signed", "transfers", [club], "", "PL")
	var date := _date(season)
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_true(NewsQuery.has_unread(season.save, date), "the followed story was not unread")
	screen.click("continue")
	LeagueBusy.stop(screen)
	LeagueBusy.run_to_end(screen)
	assert_false(NewsQuery.has_unread(season.save, date),
		"CONTINUE left the followed story unread")
	assert_eq(screen.panel.news_unread, 0, "CONTINUE left the drawer badge wrong")
	screen.queue_free()


func test_the_hub_labels_entity_filters_and_wraps_chips_on_narrow_screens() -> void:
	var season = _fresh("hub_entities")
	var club := _club_of(season)
	var other := _club_of(season, 1)
	var player := _player_of(club)
	_ingest(season, "e|1", "signed", "transfers", [club], player, "PL")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_false(LeagueNewsDoors.press(screen, "news:lens:world"),
		"the same lens fired twice")
	assert_true(LeagueNewsDoors.press(screen, "news:cat:transfers"), "cat:transfers was refused")
	assert_false(LeagueNewsDoors.press(screen, "news:cat:transfers"),
		"the same category fired twice")
	assert_false(LeagueNewsDoors.press(screen, "news:pick:unknown"),
		"an unknown picker was accepted")
	assert_false(LeagueNewsDoors.press(screen, "news:pick:all"),
		"pick:all fired with no picker open")
	assert_false(LeagueNewsDoors.press(screen, "news:pick:item:PL"),
		"pick:item fired with no picker open")
	assert_false(LeagueNewsDoors.press(screen, "news:open:0"), "news:open:0 was accepted")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:competition"),
		"pick:competition was refused")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:item:PL"), "pick:item:PL was refused")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:item:%s" % other),
		"pick:item:club was refused")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused again")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:all"), "pick:all was refused for clubs")
	assert_eq(str(screen.state.news_filter["club_id"]), "", "pick:all kept the club")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:club"), "pick:club was refused after ALL")
	assert_true(LeagueNewsDoors.press(screen, "news:pick:item:%s" % club),
		"pick:item:club was refused after ALL")
	screen.state.news_filter["player_id"] = player
	screen.refresh()
	var view := LeagueNewsHubView.build(screen)
	assert_eq(str(view["competition_label"]), "PREMIER LEAGUE", "the competition label drifted")
	var club_row := PLDatabase.row("SELECT abbr FROM club WHERE id = ?;", [club])
	assert_eq(str(view["club_label"]), str(club_row.get("abbr", "")), "the club label drifted")
	var player_row := PLDatabase.row("SELECT name FROM player WHERE id = ?;", [player])
	assert_eq(str(view["player_label"]), str(player_row.get("name", "")),
		"the player label drifted")
	assert_eq(int(view["count"]), 1, "the entity filters dropped the story")
	var sheet := LeagueNewsHubSheet.new()
	var narrow := sheet.layout(Vector2(560, 800), view)
	assert_false(_item(narrow, "news:clear:player").is_empty(), "the player chip was not drawn")
	assert_false(_item(narrow, "news:clear").is_empty(), "CLEAR FILTERS was not drawn")
	sheet.settle(narrow, Vector2(560, 800))
	(sheet.board as Node).free()
	assert_true(LeagueNewsDoors.press(screen, "news:clear:player"), "clear player was refused")
	assert_false(LeagueNewsDoors.press(screen, "news:clear:player"),
		"clear player fired with no player filter")
	var article := _screen(season, TestLeagueNewsRig.MODE_NEWS_ARTICLE)
	assert_false(LeagueNewsDoors.press(article, "news:lens:world"),
		"a lens press fired outside the hub")
	article.queue_free()
	screen.queue_free()


func test_the_article_reader_draws_saga_timeline_related_and_missing_notes() -> void:
	var season = _fresh("hub_saga")
	var club := _club_of(season)
	var other := _club_of(season, 1)
	var player := _player_of(club)
	var first := _ingest(season, "saga|1", "interest_open", "transfers", [club, other],
		player, "PL", "WAR-8", "war|WAR-8")
	var second := _ingest(season, "saga|2", "signed", "transfers", [club], player, "PL",
		"WAR-8", "war|WAR-8")
	_ingest(season, "saga|3", "injury", "players", [club], player, "PL")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_ARTICLE)
	screen.state.news_article_id = first
	screen.refresh()
	var view := LeagueNewsArticleView.build(screen)
	assert_false(bool(view["missing"]), "the saga story read as missing")
	assert_gt((view["related"] as Array).size(), 0, "the story lost its related coverage")
	var timeline: Array = (view["copy"] as Dictionary).get("timeline", []) as Array
	assert_eq(timeline.size(), 2, "the saga timeline did not reach the reader")
	var sheet := LeagueNewsArticleSheet.new()
	var items := sheet.layout(DESKTOP, view)
	assert_true(_kinds(items).has("news_stage"), "the reader drew no saga stages")
	var stage: Dictionary = {}
	for item in items:
		var row := item as Dictionary
		if str(row.get("kind", "")) == "news_stage":
			stage = row
			break
	assert_true(bool(stage.get("current", false)), "the saga lost its current stage")
	assert_false(_item(items, "news:open:%d" % second).is_empty(),
		"the reader lost its related coverage rows")
	sheet.settle(items, DESKTOP)
	var narrow := sheet.layout(Vector2(360, 800), view)
	var narrow_fact := false
	for item in narrow:
		var row := item as Dictionary
		if str(row.get("kind", "")) == "news_fact" and bool(row.get("narrow", false)):
			narrow_fact = true
	assert_true(narrow_fact, "a phone reader did not stack its key facts")
	sheet.settle(narrow, Vector2(360, 800))
	(sheet.board as Node).free()
	screen.state.news_article_id = 999999
	var missing := LeagueNewsArticleView.build(screen)
	assert_true(bool(missing["missing"]), "a missing story did not report missing")
	var missing_sheet := LeagueNewsArticleSheet.new()
	var missing_items := missing_sheet.layout(DESKTOP, missing)
	assert_false(_item(missing_items, "back").is_empty(), "the missing story lost BACK")
	assert_true(_kinds(missing_items).has("note"), "the missing story drew no note")
	missing_sheet.settle(missing_items, DESKTOP)
	(missing_sheet.board as Node).free()
	screen.queue_free()


func test_the_article_reader_falls_back_to_its_reference_actions() -> void:
	var season = _fresh("hub_refs")
	var facts := NewsIngestFacts.blank()
	facts["club_id"] = "0"
	NewsIngestFacts.seal(facts, "competitions", "match_result", _date(season))
	var ref_id := NewsStore.ingest({"category": "competitions", "kind": "match_result",
		"date": _date(season), "dedupe": "refs|fixture", "facts": facts, "saga_key": "",
		"ref_kind": "fixture", "ref_id": "FX-9", "visual_kind": "match",
		"season_index": season.save.season_index()})
	assert_gt(ref_id, 0, "the fixture reference ingest failed")
	var bare := NewsStore.ingest({"category": "competitions", "kind": "match_result",
		"date": _date(season), "dedupe": "refs|bare", "facts": NewsIngestFacts.blank(),
		"saga_key": "", "ref_kind": "", "ref_id": "", "visual_kind": "match",
		"season_index": season.save.season_index()})
	assert_gt(bare, 0, "the bare ingest failed")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_ARTICLE)
	screen.state.news_article_id = ref_id
	var view := LeagueNewsArticleView.build(screen)
	var actions: Array = view["actions"] as Array
	assert_eq(actions.size(), 1, "the fallback actions were wrong")
	assert_eq(str((actions[0] as Dictionary).get("id", "")), "match:FX-9",
		"the fixture reference action drifted")
	screen.state.news_article_id = bare
	var bare_view := LeagueNewsArticleView.build(screen)
	assert_true((bare_view["actions"] as Array).is_empty(), "a bare article invented actions")
	screen.queue_free()


func test_the_competition_picker_filters_by_query_and_caps_at_the_limit() -> void:
	var season = _fresh("hub_comp_query")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	screen.refresh()
	assert_true(LeagueNewsDoors.press(screen, "news:pick:competition"),
		"pick:competition was refused")
	assert_true(TestLeagueNewsRig.typed(screen, 0, "p"), "the competition search refused a type")
	assert_eq(str(screen.state.news_filter.get("query", "")), "p",
		"the typed letter did not reach the competition query")
	var typed_view := LeagueNewsHubView.build(screen)
	var typed_options: Array = typed_view["picker_options"] as Array
	assert_gt(typed_options.size(), 0, "the competition search dropped every match")
	assert_lte(typed_options.size(), LeagueNewsHubView.PICKER_LIMIT,
		"the competition picker exceeded its cap")
	for raw in typed_options:
		var entry: Dictionary = raw as Dictionary
		var label := str(entry.get("label", "")).to_lower()
		var entry_id := str(entry.get("id", "")).to_lower()
		assert_true(label.contains("p") or entry_id.contains("p"),
			"the competition search kept an unmatched row: %s" % str(entry))
	screen.state.news_filter["query"] = "premier"
	screen.refresh()
	var premier_options: Array = LeagueNewsHubView.build(screen)["picker_options"] as Array
	var found := false
	for raw in premier_options:
		var entry: Dictionary = raw as Dictionary
		if str(entry.get("id", "")) == "PL":
			found = true
		assert_true(str(entry.get("label", "")).to_lower().contains("premier"),
			"the premier search kept an unmatched row: %s" % str(entry))
	assert_true(found, "the premier search lost the Premier League")
	screen.state.news_filter["query"] = "zzzz-no-such"
	screen.refresh()
	assert_eq((LeagueNewsHubView.build(screen)["picker_options"] as Array).size(), 0,
		"the competition search kept rows for a missing name")
	screen.state.news_filter["query"] = ""
	screen.refresh()
	var all_options: Array = LeagueNewsHubView.build(screen)["picker_options"] as Array
	assert_lte(all_options.size(), LeagueNewsHubView.PICKER_LIMIT,
		"the full competition picker exceeded its cap")
	screen.queue_free()


func test_the_hub_sheet_registers_hero_and_card_club_and_player_name_zones() -> void:
	var season = _fresh("hub_names")
	var club := _club_of(season)
	var other := _club_of(season, 1)
	var player := _player_of(club)
	_ingest_named(season, "names|H", "injury", "players", club, player, "medical")
	_ingest_named(season, "names|C", "signed", "transfers", other, player, "transfer")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	var view := LeagueNewsHubView.build(screen)
	assert_false((view["hero"] as Dictionary).is_empty(), "the hub lost its lead hero")
	assert_eq((view["top"] as Array).size(), 1, "the hub lost its top card")
	var sheet := LeagueNewsHubSheet.new()
	var items := sheet.layout(DESKTOP, view)
	sheet.settle(items, DESKTOP)
	var kinds := {}
	var player_zone: Dictionary = {}
	for raw in sheet.names.zones:
		var zone: Dictionary = raw as Dictionary
		var zone_id := str(zone.get("id", ""))
		kinds[zone_id] = str(zone.get("kind", ""))
		if zone_id == player and player_zone.is_empty():
			player_zone = zone
	assert_eq(str(kinds.get(club, "")), InterestNames.CLUB,
		"the hero club name zone was missing")
	assert_eq(str(kinds.get(other, "")), InterestNames.CLUB,
		"the card club name zone was missing")
	assert_eq(str(kinds.get(player, "")), InterestNames.PLAYER,
		"the player name zone was missing")
	var hit: Dictionary = sheet.names.entity_at((player_zone["rect"] as Rect2).get_center())
	assert_eq(str(hit.get("id", "")), player, "the player name zone did not hit its player")
	assert_eq(str(hit.get("kind", "")), InterestNames.PLAYER,
		"the player name zone lost its kind")
	(sheet.board as Node).free()
	screen.queue_free()


func test_the_hub_lead_hero_fits_its_headline_and_deck_above_the_fold() -> void:
	var season = _fresh("hub_fold")
	var club := _club_of(season)
	var id := _ingest(season, "fold|1", "signed", "transfers", [club], "", "PL")
	var screen := _screen(season, TestLeagueNewsRig.MODE_NEWS_HUB)
	var view := LeagueNewsHubView.build(screen)
	var sheet := LeagueNewsHubSheet.new()
	for vp: Vector2 in [DESKTOP, Vector2(1280, 720)]:
		var hero := _item(sheet.layout(vp, view), "news:open:%d" % id)
		assert_false(hero.is_empty(), "the hub lost its lead hero at %s" % vp)
		var rect: Rect2 = hero["rect"] as Rect2
		assert_lte(rect.end.y, _fold(vp),
			"the lead hero pushed its headline and deck below the fold at %s" % vp)
	(sheet.board as Node).free()
	screen.queue_free()
