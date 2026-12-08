extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_news_452")
var CACHE_DIR := TestScratch.dir("cache_news_452")
const SEED := 7452
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_news_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the news pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String, seed_value: int = SEED) -> LeagueSeason:
	assert_true(pristine_ready, "the news pristine season was never snapped")
	assert_eq(seed_value, SEED, "news tests only mint the shared seed")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(index: int = 0, lowest: bool = false) -> String:
	var order := "DESC" if not lowest else "ASC"
	return str(PLDatabase.row(
		"SELECT club_id FROM club_finance ORDER BY reputation %s, club_id LIMIT 1 OFFSET ?;"
		% order, [index]).get("club_id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _terms(player_id: String, fee: int = 5_000_000) -> Dictionary:
	return {"fee": fee,
		"wage": int(MarketDealRecords.active_contract(player_id).get("wage", 5000)),
		"years": 3, "agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}


func _propose(season: LeagueSeason, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> String:
	return str(MarketDeals.propose(season.save, from, to, player, terms, date).get("deal", ""))


func _count(kind: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE kind = ?;", [kind]).get("n", 0))


func test_a_negotiating_deal_at_five_million_writes_one_rumour() -> void:
	var season := _fresh("News Rumour")
	var from := _club(0, true)
	var to := _club(1, true)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	MarketDeals.negotiate(deal, DATE)
	assert_eq(_count(MarketNews.RUMOUR), 1, "the deal wrote no rumour")
	var item: Dictionary = MarketNews.feed(-1, 10)[0]
	assert_eq(str(item.get("kind", "")), MarketNews.RUMOUR, "the feed lost the rumour")
	assert_eq(str(item.get("deal_id", "")), deal, "the rumour names another deal")


func test_a_quiet_low_fee_deal_writes_no_rumour() -> void:
	var season := _fresh("News Quiet")
	var from := _club(0, true)
	var to := _club(1, true)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player, 250_000))
	MarketDeals.negotiate(deal, DATE)
	assert_eq(_count(MarketNews.RUMOUR), 0, "a quiet deal raised a rumour")


func test_a_top_six_club_raises_a_rumour_at_any_fee() -> void:
	var season := _fresh("News Top Six")
	var from := _club(0)
	var to := _club(1)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player, 250_000))
	MarketDeals.negotiate(deal, DATE)
	assert_eq(_count(MarketNews.RUMOUR), 1, "a top-six deal stayed quiet")


func test_signed_blocked_failed_and_forced_each_write_one_item() -> void:
	var season := _fresh("News Kinds")
	var from := _club(0, true)
	var to := _club(1, true)
	var player := _player_at(from)
	var signed := _propose(season, from, to, player, _terms(player, 100_000))
	MarketDeals.agree(signed, DATE)
	MarketDeals.seal(signed, DATE)
	assert_eq(_count(MarketNews.SIGNED), 1, "a signing wrote no news")

	var blocked_from := _club(2, true)
	var blocked := _propose(season, blocked_from, _club(3, true), _player_at(blocked_from),
		_terms(_player_at(blocked_from), 100_000))
	MarketDeals.block(blocked, DATE)
	assert_eq(_count(MarketNews.BLOCKED), 1, "a block wrote no news")

	var failed_from := _club(4, true)
	var failed := _propose(season, failed_from, _club(5, true), _player_at(failed_from),
		_terms(_player_at(failed_from), 100_000), CLOSED)
	MarketDeals.agree(failed, CLOSED)
	assert_eq(_count(MarketNews.FAILED), 1, "a failed deal wrote no news")

	var forced_from := _club(6, true)
	var forced := _propose(season, forced_from, _club(7, true), _player_at(forced_from),
		_terms(_player_at(forced_from), 100_000))
	MarketDeals.force(forced, DATE)
	assert_eq(_count(MarketNews.FORCED), 1, "a forced deal wrote no forced news")
	assert_eq(_count(MarketNews.SIGNED), 1, "a forced deal was also read as a plain signing")


func test_the_same_deal_and_kind_never_appears_twice() -> void:
	var season := _fresh("News Dedupe")
	var deal := {"id": "dup:1", "season_index": 0, "player_id": "p", "to_club_id": "c"}
	assert_true(MarketNews.create(MarketNews.SIGNED, deal, DATE), "the first item was refused")
	MarketNews.create(MarketNews.SIGNED, deal, DATE)
	assert_eq(_count(MarketNews.SIGNED), 1, "the feed duplicated a deal and kind")
	MarketNews.create(MarketNews.FORCED, deal, DATE)
	assert_eq(_count(MarketNews.FORCED), 1, "a different kind was refused")


func test_a_season_never_exceeds_the_cap_and_the_oldest_are_pruned() -> void:
	var season := _fresh("News Cap")
	for i in range(520):
		MarketNews.create(MarketNews.SIGNED, {"id": "cap:%d" % i, "season_index": 0,
			"player_id": "p", "to_club_id": "c"}, DATE)
	assert_eq(MarketNews.count(0), MarketNews.CAP, "the feed passed its cap")
	assert_true(PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;",
		["cap:0|signed"]).is_empty(), "the oldest item survived the prune")
	assert_false(PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;",
		["cap:519|signed"]).is_empty(), "the newest item was pruned")


func test_every_item_links_to_its_deal_player_and_clubs() -> void:
	var season := _fresh("News Links")
	var from := _club(0, true)
	var to := _club(1, true)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player, 100_000))
	MarketDeals.agree(deal, DATE)
	MarketDeals.seal(deal, DATE)
	var item: Dictionary = MarketNews.feed(-1, 1)[0]
	assert_false(MarketDealRecords.load(str(item["deal_id"])).is_empty(), "the deal link is dead")
	assert_false(PLDatabase.row("SELECT id FROM player WHERE id = ?;",
		[str(item["player_id"])]).is_empty(), "the player link is dead")
	assert_true(str(item.get("to_name", "")) != "", "the item names no buying club")
	assert_true(str(item.get("headline", "")) != "", "the item has no headline")


func test_the_day_digest_lives_on_the_transfer_hub_not_results() -> void:
	var season := _fresh("News Digest")
	var from := _club(0, true)
	var to := _club(1, true)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player, 100_000))
	MarketDeals.agree(deal, DATE)
	MarketDeals.seal(deal, DATE)
	var digest := MarketNews.digest(DATE)
	assert_false(digest.is_empty(), "the day's deals left no digest")
	var fixture := {"id": "f1", "kickoff": DATE, "competition_id": "PL", "matchday": 1,
		"home_club_id": from, "away_club_id": to, "home_goals": 1, "away_goals": 0,
		"status": "played", "home_name": "Home", "away_name": "Away"}
	var items: Array = LeagueReportSheet.new().layout(Vector2(1600, 900), {
		"roundup": [{"fixture": fixture, "events": [], "score": [1, 0], "played": true}],
		"day": DATE,
	})
	var has_continue := false
	for item in items:
		if str(item["id"]) == "continue":
			has_continue = true
		assert_ne(str(item.get("kind", "")), "news", "RESULTS still draws transfer news")
	assert_true(has_continue, "RESULTS lost CONTINUE")
	var hub: Array = LeagueTransferSheet.new().layout(Vector2(1600, 900), {
		"date": DATE, "windows": [], "any_open": false, "news": digest,
		"free_agents": [], "movers": [], "wars": [], "recent_wars": [], "loans": [],
		"touch": false,
	})
	var news_rows := 0
	for item in hub:
		if str(item.get("kind", "")) == "market_row":
			news_rows += 1
		if str(item.get("id", "")) == "transfer:news":
			news_rows += 1
	assert_gt(news_rows, 0, "the transfer hub drew no news")


func test_the_isolated_news_run_builds_every_kind_and_repeats() -> void:
	var script: Script = load("res://tools/market_sim/news.gd")
	var first: Dictionary = script.run({"deals": "20", "inject": "blocked", "seed": "7061"})
	assert_true(bool(first.get("ok", false)), "the isolated news run refused")
	var kinds: Dictionary = first.get("kinds", {})
	assert_true(kinds.has(MarketNews.BLOCKED), "the scripted veto wrote no blocked news")
	assert_true(kinds.has(MarketNews.SIGNED), "the scripted run wrote no signing")
	assert_true(kinds.has(MarketNews.RUMOUR), "the scripted run wrote no rumour")
	assert_true(kinds.has(MarketNews.FAILED), "the scripted run wrote no failure")
	var second: Dictionary = script.run({"deals": "20", "inject": "blocked", "seed": "7061"})
	assert_true(bool(second.get("ok", false)), "the repeated news run refused")
	assert_eq(JSON.stringify(second.get("kinds", {})), JSON.stringify(kinds),
		"a repeated run changed its feed")


func test_a_starred_item_leads_the_digest_and_never_drops() -> void:
	var season := _fresh("Star Digest")
	var from := _club(0, true)
	var to := _club(1, true)
	var player := _player_at(from)
	season.set_player_interest(player, true)
	var deal := _propose(season, from, to, player, _terms(player, 100_000))
	MarketDeals.agree(deal, DATE)
	MarketDeals.seal(deal, DATE)
	var starred := MarketPin.starred_set(season.record.player_interest.list())
	var digest := MarketNews.digest(DATE, starred)
	assert_false(digest.is_empty(), "the starred digest is empty")
	assert_eq(str((digest[0] as Dictionary).get("player_id", "")), player,
		"the starred item did not lead the digest")
	season.set_player_interest(player, false)


func test_the_paged_news_band_surfaces_a_starred_item_beyond_the_cap() -> void:
	var season := _fresh("Star Band")
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM player ORDER BY id LIMIT 40;"):
		ids.append(str(row["id"]))
	assert_gt(ids.size(), 20, "the save holds too few players for the band")
	var late := str(ids[ids.size() - 1])
	var rows: Array = []
	for i in range(ids.size()):
		rows.append({"id": i + 1, "player_id": str(ids[i]), "date": DATE})
	var starred := {late: true}
	var pinned := MarketPin.partition(rows, starred, "player_id")
	var page := MarketPin.page(pinned, 0, 8)
	var found := false
	for item in page["rows"]:
		if str((item as Dictionary).get("player_id", "")) == late:
			found = true
	assert_true(found, "a starred item outside the top eight never surfaced on page one")
