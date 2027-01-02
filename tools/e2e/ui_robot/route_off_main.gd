class_name UiRobotRouteOffMain
extends UiRobotRoute

const ROUTE_ORDER := ["jobs", "interest", "conmebol", "afc", "podium"]
const ROUTE_TARGETS := {
	"jobs": ["league-jobs-pick"],
	"interest": ["league-interest-news", "league-news-hub", "league-news-article"],
	"conmebol": ["league-conmebol"],
	"afc": ["league-afc", "league-afc-stage"],
	"podium": ["league-podium"],
}
const CONMEBOL_RULES_DEFAULT := "conmebol"

var scratch: E2EScratch = null


func _init(driver_in: UiRobotDriver, script_map: Dictionary, deadline_msec: int,
		only_screens_in: Dictionary = {}, scratch_in: E2EScratch = null) -> void:
	super(driver_in, script_map, deadline_msec, only_screens_in)
	scratch = scratch_in


static func routes_for(only: Dictionary) -> Array:
	var out: Array = []
	for key in ROUTE_ORDER:
		if only.is_empty():
			out.append(str(key))
			continue
		for sid in ROUTE_TARGETS[key]:
			if only.has(str(sid)):
				out.append(str(key))
				break
	return out


static func off_main_targets() -> Dictionary:
	var out := {}
	for key in ROUTE_TARGETS:
		for sid in ROUTE_TARGETS[key]:
			out[str(sid)] = true
	return out


static func needs_main_visit(only: Dictionary) -> bool:
	if only.is_empty():
		return false
	var off := off_main_targets()
	for sid in only.keys():
		if not off.has(str(sid)):
			return true
	return false


func run_scoped_main() -> bool:
	if not needs_main_visit(only_screens):
		return true
	var cache_dir := _shared_cache_dir("boot_europe____")
	var cached := _cached_save_file(cache_dir)
	if cached != "":
		if not await _load_cached_region_save("main", cached):
			return false
	else:
		if not await _run_season_start():
			return false
		if not await _cache_current_save(cache_dir, "new-league"):
			return false
	await _audit_current_surface()
	await _clear_to_menu()
	return true


func run_off_main() -> bool:
	if not only_screens.is_empty() and driver.viewport_name == "phone_landscape":
		return true
	var routes := routes_for(only_screens)
	if routes.is_empty():
		return true
	for key in routes:
		if not _wall_ok():
			return false
		match str(key):
			"jobs":
				await _route_jobs_pick()
			"interest":
				await _route_interest_news()
			"conmebol":
				await _route_conmebol()
			"afc":
				await _route_afc()
			"podium":
				await _route_podium()
	await _clear_to_menu()
	if not only_screens.is_empty():
		_require_scoped_targets(routes)
	return true


func _require_scoped_targets(routes: Array) -> void:
	for key in routes:
		for sid in ROUTE_TARGETS[key]:
			if not only_screens.has(str(sid)):
				continue
			if not visited.has(str(sid)):
				_flow_fail(str(sid), "off-main sub-route '%s' did not visit target" % str(key))


func _flow_fail(screen_id: String, detail: String) -> void:
	_record(UiRobotAudit.check_flow_health(screen_id, true, detail))


func _audit_target(expected: String) -> bool:
	var sid := await _audit_current_surface()
	if sid != expected:
		_flow_fail(expected, "expected %s, landed on %s" % [expected, sid])
		return false
	return true


func _verify_screen(expected: String) -> bool:
	var sid := UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids)
	if sid != expected:
		_flow_fail(expected, "expected %s, landed on %s" % [expected, sid])
		return false
	return true


func _verify_league_mode(ls, expected: String, screen_id: String) -> bool:
	if ls == null or str(ls.mode) != expected:
		_flow_fail(screen_id, "expected mode %s, got %s" % [
			expected, str(ls.mode) if ls != null else "none"])
		return false
	return true


func _boot_england_season(prefix: String) -> bool:
	return await _boot_region_season(prefix, "europe", "", "", "", "")


func _clear_to_menu() -> void:
	await driver.wait_not_busy(120000)
	var ls = driver._league_screen()
	if ls != null and ls.season != null:
		await driver.frames(2)
	driver.scene.menus.league.detach_season()
	if driver.scene.menus.league.is_open():
		driver.scene.menus.league.close()
	driver.scene.menus.open_menu()
	await driver.frames(4)


func _switch_save_dir(dir: String) -> void:
	await _clear_to_menu()
	LeagueSave.close()
	LeagueSave.dir = dir
	await driver.frames(3)


func _nav_to(ls, nav_id: String) -> bool:
	if ls == null or ls.panel == null:
		return false
	var items: Array = ls.panel.items()
	var idx := -1
	for i in range(items.size()):
		if str((items[i] as Dictionary).get("id", "")) == nav_id:
			idx = i
			break
	if idx < 0:
		return false
	ls.panel.open()
	ls.panel.settle()
	ls.queue_redraw()
	await driver.frames(2)
	var rect: Rect2 = ls.panel.item_rect(ls.design_vp(), idx)
	await driver.click_design(rect.get_center())
	ls.panel.close()
	ls.panel.settle()
	ls.queue_redraw()
	await driver.frames(3)
	var ok := await driver.wait_not_busy(120000)
	if not ok:
		_flow_fail("drawer", "lag during nav %s" % nav_id)
	return UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) != ""


func _scroll_league_raw(ls, target_id: String) -> bool:
	if ls == null or ls.body == null:
		return false
	for raw in ls.body.content:
		var item: Dictionary = raw
		if str(item.get("id", "")) != target_id:
			continue
		var rect: Rect2 = item.get("rect", Rect2())
		var target: float = rect.position.y - float(ls.body.position.y) - float(ls.body.size.y) * 0.35
		ls.body.scroll_to(maxf(0.0, target))
		return true
	return false


func _click_league_scrolled(ls, id_exact: String, check_dead: bool = true) -> bool:
	if ls == null:
		return false
	if await _click_door_by_id(id_exact, "", check_dead):
		return true
	if _scroll_league_raw(ls, id_exact):
		await driver.frames(3)
		if await _click_door_by_id(id_exact, "", check_dead):
			return true
	var visible := _visible_league_doors(ls)
	for raw in visible:
		var d: Dictionary = raw
		if str(d.get("id", "")) == id_exact:
			var rect: Rect2 = d.get("rect", Rect2())
			await driver.click_design(rect.get_center())
			await driver.frames(4)
			return true
	var clipped := _content_click_point(ls, id_exact)
	if clipped.x >= 0.0:
		await driver.click_design(clipped)
		await driver.frames(4)
		return true
	return false


func _content_click_point(ls, id_exact: String) -> Vector2:
	if ls == null or ls.body == null:
		return Vector2(-1.0, -1.0)
	var body_rect := Rect2(ls.body.position, ls.body.size)
	for raw in ls.body.content:
		var item: Dictionary = raw
		if str(item.get("id", "")) != id_exact:
			continue
		var rect: Rect2 = item.get("rect", Rect2())
		rect.position.y -= float(ls.body.scroll)
		var hit := rect.intersection(body_rect)
		if hit.size.x > 4.0 and hit.size.y > 4.0:
			return hit.get_center()
	return Vector2(-1.0, -1.0)


func _door_ids(ls, prefix: String) -> Array:
	var out: Array = []
	if ls == null:
		return out
	for raw in _visible_league_doors(ls):
		var d: Dictionary = raw
		var id := str(d.get("id", ""))
		if id.begins_with(prefix) and not out.has(id):
			out.append(id)
	return out


func _door_selected(ls, id_exact: String) -> bool:
	if ls == null:
		return false
	for raw in ls.buttons:
		var item: Dictionary = raw
		if str(item.get("id", "")) == id_exact:
			return bool(item.get("selected", false))
	return false


func _click_floor_option(ls, country: String, option_id: String) -> bool:
	var door := "wpick:%s:%s" % [country, option_id]
	if await _click_door_by_id(door):
		await driver.frames(3)
		return true
	var list = ls.pinned.get("list")
	if list == null:
		return false
	var idx: int = (list.ids as Array).find(option_id)
	if idx < 0:
		return false
	var rect: Rect2 = list.row_rect(idx)
	if rect.size.y <= 0.0:
		list.mark = idx
		list.settle(Rect2(list.position, list.size))
		rect = list.row_rect(idx)
	if rect.size.y <= 0.0:
		return false
	await driver.click_design(rect.get_center())
	await driver.frames(4)
	return true


func _wizard_floor_off(ls, country: String) -> bool:
	if str((ls.state.wizard.get("floors", {}) as Dictionary).get(country,
			LeagueFloors.OFF)) == LeagueFloors.OFF:
		return true
	if not await _click_league_scrolled(ls, "wfloor:" + country):
		return false
	await driver.frames(3)
	if not await _click_floor_option(ls, country, LeagueFloors.OFF):
		return false
	await driver.frames(3)
	return str((ls.state.wizard.get("floors", {}) as Dictionary).get(country,
		LeagueFloors.OFF)) == LeagueFloors.OFF


func _wizard_expand(ls, region_id: String) -> void:
	var closed: Array = ls.state.wizard.get("regions_closed", [])
	if closed.has(region_id):
		await _click_league_scrolled(ls, "wfold:" + region_id)
		await driver.frames(3)


func _wizard_pick_floor(ls, country: String, floor_id: String) -> bool:
	if not await _click_league_scrolled(ls, "wfloor:" + country):
		return false
	await driver.frames(3)
	if not await _click_floor_option(ls, country, floor_id):
		return false
	await driver.frames(3)
	return str((ls.state.wizard.get("floors", {}) as Dictionary).get(country,
		LeagueFloors.OFF)) == floor_id


func _wizard_cups_off(ls, country: String) -> void:
	var door := "wcups:" + country
	if _door_selected(ls, door):
		await _click_league_scrolled(ls, door, false)
		await driver.frames(3)


func _configure_wizard(region_id: String, country: String, floor_id: String,
		continental_key: String, expect_start: String) -> bool:
	var ls = driver._league_screen()
	if ls == null:
		_flow_fail("new-league", "no league screen on wizard")
		return false
	await driver.frames(3)
	if country == "":
		await _wizard_cups_off(ls, "England")
		return true
	if not await _wizard_floor_off(ls, "England"):
		_flow_fail("new-league", "could not switch England to FAST SIM")
		return false
	await _wizard_expand(ls, region_id)
	if not await _wizard_pick_floor(ls, country, floor_id):
		_flow_fail("new-league", "could not pick floor %s:%s" % [country, floor_id])
		return false
	await _wizard_cups_off(ls, country)
	var continent_id := "w" + continental_key
	if not _door_selected(ls, continent_id):
		await _click_league_scrolled(ls, continent_id)
		await driver.frames(3)
	if not _door_selected(ls, continent_id):
		_flow_fail("new-league", "%s not selected" % continent_id)
		return false
	if expect_start != "":
		var start_id := "start:" + expect_start
		if not _door_selected(ls, start_id):
			await _click_league_scrolled(ls, start_id)
			await driver.frames(3)
		if not _door_selected(ls, start_id):
			_flow_fail("new-league", "%s not selected" % start_id)
			return false
	return true


func _boot_region_season(prefix: String, region_id: String, country: String, floor_id: String,
		continental_key: String, expect_start: String) -> bool:
	if scratch == null:
		_flow_fail("new-league", "scratch save helper unavailable")
		return false
	var cache_key := ("boot_%s_%s_%s_%s_%s" % [region_id, country, floor_id,
		continental_key, expect_start]).replace(" ", "_")
	var cache_dir := _shared_cache_dir(cache_key)
	var cached := _cached_save_file(cache_dir)
	if cached != "":
		return await _load_cached_region_save(prefix, cached)
	await _switch_save_dir(scratch.new_save_dir("%s_%s" % [driver.viewport_name, prefix]))
	if not await _click_door_by_id("new_league"):
		_flow_fail("new-league", "new_league door missing")
		return false
	await driver.frames(4)
	if not await _configure_wizard(region_id, country, floor_id, continental_key, expect_start):
		return false
	if not await _click_door_by_id("create"):
		_flow_fail("new-league", "create door missing")
		return false
	var ok := await driver.wait_not_busy(120000)
	_record(UiRobotAudit.check_flow_health("new-league", not ok, "Create Season stalled"))
	await driver.frames(4)
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "league-placement":
		if not await _click_door_by_id("place:skip"):
			_flow_fail("new-league", "place:skip door missing")
			return false
		ok = await driver.wait_not_busy(120000)
		_record(UiRobotAudit.check_flow_health("new-league", not ok, "Placement skip stalled"))
		await driver.frames(4)
	if UiRobotAudit.resolve_screen_id(driver.scene, script_to_ids) == "league-setup":
		if not await _click_door_by_id("setup:skip"):
			_flow_fail("new-league", "setup:skip door missing")
			return false
		ok = await driver.wait_not_busy(120000)
		_record(UiRobotAudit.check_flow_health("new-league", not ok, "Setup skip stalled"))
		await driver.frames(4)
	return _cache_current_save(cache_dir, "new-league")


func _load_cached_region_save(prefix: String, cached: String) -> bool:
	var dest_dir := scratch.new_save_dir("%s_%s" % [driver.viewport_name, prefix])
	await _switch_save_dir(dest_dir)
	var name := cached.get_file()
	if not _copy_file(cached, dest_dir.path_join(name)):
		_flow_fail("new-league", "could not copy cached %s save" % prefix)
		return false
	if not await _load_save_slug(name.trim_suffix(LeagueSave.EXT), "new-league", "cached %s" % prefix):
		return false
	return true


func _load_save_slug(slug: String, screen_id: String, label: String) -> bool:
	if not await _click_door_by_id("load_league"):
		_flow_fail(screen_id, "load_league door missing for %s" % label)
		return false
	await driver.frames(4)
	if not await _click_door_by_id("open:" + slug):
		_flow_fail(screen_id, "open:%s door missing for %s" % [slug, label])
		return false
	var ok := await driver.wait_not_busy(120000)
	_record(UiRobotAudit.check_flow_health(screen_id, not ok, "Load %s save stalled" % label))
	await driver.frames(5)
	var ls = driver._league_screen()
	if ls == null or ls.season == null:
		_flow_fail(screen_id, "%s save did not load a season" % label)
		return false
	return true


func _route_jobs_pick() -> bool:
	if not await _boot_england_season("jobs"):
		return false
	var ls = driver._league_screen()
	if ls == null or ls.season == null:
		return false
	var save: LeagueSave = ls.season.save
	if not save.ensure_open():
		_flow_fail("league-jobs-pick", "jobs save did not open")
		return false
	var active := ""
	for raw_cid in save.actives:
		var cid := str(raw_cid)
		if not TeamData.team_ids(cid).is_empty():
			active = cid
			break
	if active == "":
		_flow_fail("league-jobs-pick", "no active league competition in jobs save")
		return false
	var club_id := str(TeamData.team_ids(active)[0])
	var seat: Dictionary = JobSeat.row(club_id)
	if str(seat.get("state", "")) == JobSeat.SEATED:
		JobDoors.sack(save, club_id, str(save.current_date()))
	if not await _nav_to(ls, "nav:jobs"):
		_flow_fail("league-jobs-pick", "nav:jobs drawer item missing")
		return false
	if not await _verify_screen("league-jobs"):
		return false
	var jid := "jpick:" + club_id
	if not await _click_league_scrolled(ls, jid):
		_flow_fail("league-jobs-pick", "jpick door missing for %s" % club_id)
		return false
	await driver.wait_not_busy(120000)
	await driver.frames(3)
	if not await _audit_target("league-jobs-pick"):
		return false
	var view: Dictionary = ls.current_view()
	if not (view.has("shortlist") and view.has("unemployed") and view.has("employed")):
		_flow_fail("league-jobs-pick", "job pick bands missing from view")
	if _door_ids(ls, "jobpick:filter").is_empty():
		_flow_fail("league-jobs-pick", "jobpick:filter field missing")
	await _click_door_by_id("back")
	await driver.frames(4)
	return true


func _route_interest_news() -> bool:
	if not await _boot_england_season("news"):
		return false
	var ls = driver._league_screen()
	if ls == null or ls.season == null:
		return false
	var save: LeagueSave = ls.season.save
	if not save.ensure_open():
		_flow_fail("league-interest-news", "news save did not open")
		return false
	var teams: Array = TeamData.team_ids("PL")
	if teams.size() < 2:
		for raw_cid in save.actives:
			var ids: Array = TeamData.team_ids(str(raw_cid))
			if ids.size() >= 2:
				teams = ids
				break
	if teams.size() < 2:
		_flow_fail("league-interest-news", "not enough clubs to seed interest")
		return false
	var club_a := str(teams[0])
	var club_b := str(teams[1])
	var date := str(save.current_date())
	ls.season.set_interest(club_a, true)
	ls.season.set_interest(club_b, true)
	LeagueInterest.set_auto_advance(save, true)
	_seed_interest_events(save, club_a, club_b, date)
	if ls.mode != LeagueScreen.MODE_HUB and ls.mode != LeagueScreen.MODE_INTEREST_NEWS:
		await _nav_to(ls, "nav:fixtures")
	ls.set_meta("inews_filter", "")
	ls.set_meta("inews_club", "")
	LeagueDoors.go(ls, LeagueScreen.MODE_INTEREST_NEWS)
	ls.refresh()
	await driver.frames(4)
	if not await _audit_target("league-interest-news"):
		return false
	var filters := _door_ids(ls, "inews:filter:")
	var chip := ""
	for raw_filter in filters:
		var fid := str(raw_filter)
		if fid != "inews:filter:all":
			chip = fid
			break
	if chip == "" and not filters.is_empty():
		chip = str(filters[0])
	if chip != "":
		await _click_league_scrolled(ls, chip)
		await driver.frames(3)
	var card_door := ""
	var cards := _door_ids(ls, "club:")
	if cards.is_empty():
		cards = _door_ids(ls, "player:")
	if not cards.is_empty():
		card_door = str(cards[0])
	if card_door == "":
		_flow_fail("league-interest-news", "no card door on interest news")
		return false
	if not await _click_league_scrolled(ls, card_door):
		_flow_fail("league-interest-news", "card door click failed")
		return false
	await driver.frames(4)
	if not await _verify_screen("encyclopedia"):
		return false
	if not await _click_door_by_id("back"):
		await driver.key_press(KEY_ESCAPE)
		await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_INTEREST_NEWS, "league-interest-news"):
		return false
	if not await _click_door_by_id("back"):
		_flow_fail("league-interest-news", "back door missing on interest news")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_HUB, "league-interest-news"):
		return false
	return await _run_following_news(ls, save, club_a, date)


func _seed_interest_events(save: LeagueSave, club_a: String, club_b: String, date: String) -> void:
	var player_a := _top_player(club_a)
	var player_b := _top_player(club_b)
	if player_a != "":
		var due := str(FixtureCalendar.add_days(date, 21))
		LeagueInterestEvent.capture_injury(save, date, club_a, player_a, "muscle", 21, due)
		LeagueInterestEvent.capture_transfer(save, date, "interest_open", club_a, club_b, player_a,
			"", "", "Interest in the player")
	if player_b != "":
		LeagueInterestEvent.capture_suspension(save, date, club_b, player_b, "red", 2, "PL")
	var manager_b := str(JobSeat.row(club_b).get("manager_id", ""))
	if manager_b != "":
		LeagueInterestEvent.capture_job(save, date, JobNews.SACK, club_b, manager_b,
			"", "performance", 0)


func _top_player(club_id: String) -> String:
	if club_id == "":
		return ""
	var row := PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id ASC LIMIT 1;",
		[club_id])
	return str(row.get("id", ""))


func _seed_followed_story(save: LeagueSave, club_id: String, date: String) -> int:
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.club(facts, "club_", club_id)
	var player_id := _top_player(club_id)
	if player_id != "":
		NewsIngestFacts.player(facts, player_id)
	NewsIngestFacts.seal(facts, "transfers", "signed", date)
	return NewsStore.ingest({
		"category": "transfers",
		"kind": "signed",
		"date": date,
		"dedupe": "ui_playtest_followed|%s|%s|%s" % [club_id, date, driver.viewport_name],
		"facts": facts,
		"ref_kind": "club",
		"ref_id": club_id,
		"visual_kind": "transfer",
		"season_index": save.season_index(),
	}, save)


func _click_news_filter_chip(ls, id_exact: String, key: String, expected: String) -> bool:
	var filter: Dictionary = ls.state.news_filter as Dictionary
	if str(filter.get(key, "")) == expected:
		return true
	if not await _click_league_scrolled(ls, id_exact, false):
		_flow_fail("league-news-hub", "news filter chip %s missing" % id_exact)
		return false
	await driver.frames(3)
	filter = ls.state.news_filter as Dictionary
	if str(filter.get(key, "")) != expected:
		_flow_fail("league-news-hub", "news filter chip %s did not set %s=%s" % [
			id_exact, key, expected])
		return false
	return true


func _run_following_news(ls, save: LeagueSave, club_id: String, date: String) -> bool:
	var story_id := _seed_followed_story(save, club_id, date)
	if story_id <= 0:
		_flow_fail("league-news-hub", "could not seed followed story")
		return false
	if not await _click_door_by_id("continue"):
		_flow_fail("league-news-hub", "continue door missing on hub")
		return false
	var ok := await driver.wait_not_busy(120000)
	_record(UiRobotAudit.check_flow_health("league-news-hub", not ok, "CONTINUE to followed story stalled"))
	await driver.frames(4)
	if not await _audit_target("league-news-hub"):
		return false
	if not await _verify_league_mode(ls, LeagueScreen.MODE_NEWS_HUB, "league-news-hub"):
		return false
	var filter: Dictionary = ls.state.news_filter as Dictionary
	if str(filter.get("lens", "")) != "following":
		_flow_fail("league-news-hub", "CONTINUE stop did not land on FOLLOWING lens")
		return false
	var page: Dictionary = NewsQuery.front_page(save, LeagueNewsFilters.filter_of(ls.state))
	var rows: Array = page.get("rows", [])
	var found := false
	for raw_row in rows:
		if int((raw_row as Dictionary).get("id", 0)) == story_id:
			found = true
			break
	if not found:
		_flow_fail("league-news-hub", "seeded followed story missing from FOLLOWING lens")
		return false
	if not await _click_news_filter_chip(ls, "news:lens:world", "lens", "world"):
		return false
	if not await _click_news_filter_chip(ls, "news:lens:following", "lens", "following"):
		return false
	if not await _click_news_filter_chip(ls, "news:cat:transfers", "category", "transfers"):
		return false
	page = NewsQuery.front_page(save, LeagueNewsFilters.filter_of(ls.state))
	rows = page.get("rows", [])
	found = false
	for raw_row in rows:
		if int((raw_row as Dictionary).get("id", 0)) == story_id:
			found = true
			break
	if not found:
		_flow_fail("league-news-hub", "seeded story missing after TRANSFERS filter")
		return false
	var story_door := "news:open:%d" % story_id
	if not await _click_league_scrolled(ls, story_door):
		if not await _click_door_by_id("", "news:open:"):
			var _ids: Array = []
			for _raw in ls.body.content:
				var _id := str((_raw as Dictionary).get("id", ""))
				if _id.begins_with("news:"):
					_ids.append(_id)
			_flow_fail("league-news-hub", "news:open door missing")
			return false
	await driver.frames(4)
	if not await _audit_target("league-news-article"):
		return false
	if not await _verify_league_mode(ls, LeagueScreen.MODE_NEWS_ARTICLE, "league-news-article"):
		return false
	if not await _click_door_by_id("back"):
		await driver.key_press(KEY_ESCAPE)
		await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_NEWS_HUB, "league-news-hub"):
		return false
	var before_date := str(save.current_date())
	if not await _click_door_by_id("continue"):
		_flow_fail("league-news-hub", "continue door missing on FOLLOWING hub")
		return false
	ok = await driver.wait_not_busy(120000)
	_record(UiRobotAudit.check_flow_health("league-news-hub", not ok, "CONTINUE after reading stalled"))
	await driver.frames(4)
	var viewed := int(PLDatabase.row(
		"SELECT viewed FROM news_article WHERE id = ?;", [story_id]).get("viewed", 0))
	if viewed == 0:
		_flow_fail("league-news-hub", "seeded followed story stayed unread after CONTINUE")
		return false
	var after_date := str(save.current_date())
	var lens := str((ls.state.news_filter as Dictionary).get("lens", ""))
	if after_date == before_date and str(ls.mode) == LeagueScreen.MODE_NEWS_HUB and lens == "following":
		_flow_fail("league-news-hub", "CONTINUE looped on FOLLOWING news")
		return false
	return true


func _route_conmebol() -> bool:
	if not await _boot_region_season("conmebol", "south_america", "Brazil", "BSA",
			"conmebol", "south_america"):
		return false
	var ls = driver._league_screen()
	if not await _nav_to(ls, "nav:conmebol"):
		_flow_fail("league-conmebol", "nav:conmebol drawer item missing")
		return false
	if not await _audit_target("league-conmebol"):
		return false
	var cards := _door_ids(ls, "conmebol:comp:")
	if cards.is_empty():
		_flow_fail("league-conmebol", "no conmebol:comp card door")
		return false
	if not await _click_league_scrolled(ls, str(cards[0])):
		_flow_fail("league-conmebol", "conmebol:comp click failed")
		return false
	await driver.wait_not_busy(120000)
	await driver.frames(4)
	if not await _audit_target("league-conmebol"):
		return false
	if not await _verify_league_mode(ls, LeagueScreen.MODE_CONMEBOL_STAGE, "league-conmebol"):
		return false
	var rules := _door_ids(ls, "rules:competition:")
	if rules.is_empty():
		_flow_fail("league-conmebol", "rules:competition chip missing in stage")
		return false
	if not await _click_league_scrolled(ls, str(rules[0])):
		_flow_fail("league-conmebol", "rules chip click failed")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_RULES, "league-rules"):
		return false
	if not await _click_door_by_id("back"):
		_flow_fail("league-conmebol", "rules back door missing")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_CONMEBOL_STAGE, "league-conmebol"):
		return false
	if not await _click_door_by_id("back"):
		_flow_fail("league-conmebol", "stage back door missing")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_CONMEBOL, "league-conmebol"):
		return false
	if not await _click_door_by_id("continue"):
		_flow_fail("league-conmebol", "continue door missing on conmebol hub")
		return false
	var ok := await driver.wait_not_busy(120000)
	_record(UiRobotAudit.check_flow_health("league-conmebol", not ok, "conmebol CONTINUE stalled"))
	await driver.frames(4)
	return true


func _route_afc() -> bool:
	if not await _boot_region_season("afc", "asia_oceania", "Australia", "ALM", "afc", ""):
		return false
	var ls = driver._league_screen()
	if not await _nav_to(ls, "nav:afc"):
		_flow_fail("league-afc", "nav:afc drawer item missing")
		return false
	if not await _audit_target("league-afc"):
		return false
	var cards := _door_ids(ls, "afc:comp:")
	if cards.is_empty():
		_flow_fail("league-afc", "no afc:comp card door")
		return false
	if not await _click_league_scrolled(ls, str(cards[0])):
		_flow_fail("league-afc", "afc:comp click failed")
		return false
	await driver.wait_not_busy(120000)
	await driver.frames(4)
	if not await _audit_target("league-afc-stage"):
		return false
	if not await _verify_league_mode(ls, LeagueScreen.MODE_AFC_STAGE, "league-afc-stage"):
		return false
	var tabs := _door_ids(ls, "afc:tab:")
	for raw_tab in tabs:
		var tid := str(raw_tab)
		var before: Dictionary = ls.current_view()
		var suffix := tid.substr("afc:tab:".length())
		if str(before.get("tab", "")) == suffix:
			continue
		if not await _click_league_scrolled(ls, tid):
			_flow_fail("league-afc-stage", "tab %s click failed" % tid)
			return false
		await driver.frames(3)
		if not await _verify_league_mode(ls, LeagueScreen.MODE_AFC_STAGE,
				"league-afc-stage"):
			return false
		var after: Dictionary = ls.current_view()
		if str(after.get("tab", "")) != suffix:
			_flow_fail("league-afc-stage", "tab %s did not switch view" % tid)
			return false
	var stage_comps := _door_ids(ls, "afc:comp:")
	if stage_comps.size() > 1:
		var before_comp: Dictionary = ls.current_view()
		var next_comp := str(stage_comps[1])
		if str(before_comp.get("comp", "")) == next_comp.substr("afc:comp:".length()):
			next_comp = str(stage_comps[0])
		if not await _click_league_scrolled(ls, next_comp):
			_flow_fail("league-afc-stage", "comp %s click failed" % next_comp)
			return false
		await driver.frames(3)
		if not await _verify_league_mode(ls, LeagueScreen.MODE_AFC_STAGE, "league-afc-stage"):
			return false
		var after_comp: Dictionary = ls.current_view()
		if str(after_comp.get("comp", "")) == str(before_comp.get("comp", "")):
			_flow_fail("league-afc-stage", "comp switch produced no change")
			return false
	var club_doors := _door_ids(ls, "club:")
	if not club_doors.is_empty():
		if await _click_league_scrolled(ls, str(club_doors[0])):
			await driver.frames(4)
			if not await _verify_screen("encyclopedia"):
				return false
			if not await _click_door_by_id("back"):
				await driver.key_press(KEY_ESCAPE)
				await driver.frames(4)
			if not await _verify_league_mode(ls, LeagueScreen.MODE_AFC_STAGE,
					"league-afc-stage"):
				return false
	if not await _click_door_by_id("back"):
		_flow_fail("league-afc", "stage back door missing")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_AFC, "league-afc"):
		return false
	return true


func _route_podium() -> bool:
	if scratch == null:
		_flow_fail("league-podium", "scratch save helper unavailable")
		return false
	var cache_dir := _shared_cache_dir("podium_cache")
	var cached := _cached_save_file(cache_dir)
	var dest_dir := scratch.new_save_dir("%s_podium" % driver.viewport_name)
	if cached != "":
		await _switch_save_dir(dest_dir)
		var cached_name := cached.get_file()
		if not _copy_file(cached, dest_dir.path_join(cached_name)):
			_flow_fail("league-podium", "could not copy cached completed save")
			return false
		if not await _load_save_slug(cached_name.trim_suffix(LeagueSave.EXT), "league-podium",
				"podium"):
			return false
		if not await _audit_target("league-podium"):
			return false
	else:
		if not await _boot_region_season("podium", "asia_oceania", "South Korea", "KL1", "afc",
				"europe"):
			return false
		if not await _advance_to_podium(ls_of_driver(), "KL1"):
			return false
		if not await _cache_current_save(cache_dir, "league-podium"):
			return false
		if not await _audit_target("league-podium"):
			return false
	return await _podium_interact(ls_of_driver())


func ls_of_driver():
	return driver._league_screen()


func _shared_cache_dir(suffix: String) -> String:
	var run := OS.get_environment("GITHUB_RUN_ID")
	if run.is_empty():
		run = OS.get_environment("UI_PLAYTEST_SHARED_CACHE")
	if run.is_empty():
		run = "local"
	var folder := "user://e2e_ui-playtest_shared_%s_%s" % [run, suffix]
	DirAccess.make_dir_recursive_absolute(folder)
	return folder


func _cached_save_file(cache_dir: String) -> String:
	var da := DirAccess.open(cache_dir)
	if da == null:
		return ""
	for file in da.get_files():
		if file.ends_with(LeagueSave.EXT):
			return cache_dir.path_join(file)
	return ""


func _copy_file(from: String, to: String) -> bool:
	var bytes := FileAccess.get_file_as_bytes(from)
	if bytes.is_empty():
		return false
	var f := FileAccess.open(to, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	return true


func _cache_current_save(cache_dir: String, screen_id: String) -> bool:
	var ls = driver._league_screen()
	var season: LeagueSeason = ls.season if ls != null else null
	if season == null or season.save == null:
		_flow_fail(screen_id, "no active season save to cache")
		return false
	var src := str(season.save.path)
	if src == "" or not FileAccess.file_exists(src):
		_flow_fail(screen_id, "active save file missing")
		return false
	var dst := cache_dir.path_join(src.get_file())
	if not _copy_file(src, dst):
		_flow_fail(screen_id, "could not copy save to cache")
		return false
	return true


func _cycle_target(season: LeagueSeason, competition_id: String) -> String:
	var cycle := SeasonHemisphere.of(competition_id)
	var ids := SeasonCycleState.competitions(season, cycle)
	if ids.is_empty():
		return ""
	var marks := PackedStringArray()
	var bindings := []
	for raw in ids:
		marks.append("?")
		bindings.append(str(raw))
	bindings.append(CompetitionRules.TIE_STAGE)
	var row := PLDatabase.row(
		"SELECT MAX(kickoff) AS d FROM league_fixture WHERE competition_id IN (%s) AND stage <> ?;" % ",".join(marks),
		bindings)
	return str(row.get("d", ""))


func _advance_to_podium(ls, competition_id: String) -> bool:
	if ls == null or ls.season == null:
		_flow_fail("league-podium", "podium season not active")
		return false
	var season: LeagueSeason = ls.season
	season.save.ensure_open()
	var guard := 0
	while guard < 6 and str(ls.mode) != LeagueScreen.MODE_PODIUM:
		guard += 1
		if str(ls.mode) == LeagueScreen.MODE_REPORT:
			if not await _click_door_by_id("continue"):
				_flow_fail("league-podium", "roundup CONTINUE door missing")
				return false
			await driver.frames(4)
			continue
		if str(ls.mode) != LeagueScreen.MODE_CALENDAR:
			if not await _nav_to(ls, "nav:calendar"):
				_flow_fail("league-podium", "nav:calendar drawer item missing")
				return false
		if not await _verify_league_mode(ls, LeagueScreen.MODE_CALENDAR, "league-calendar"):
			return false
		var last := _cycle_target(season, competition_id)
		if last == "":
			_flow_fail("league-podium", "cycle target date missing")
			return false
		var target := FixtureCalendar.add_days(last, 1)
		if target <= str(season.save.current_date()):
			target = FixtureCalendar.add_days(str(season.save.current_date()), 1)
		var target_month := target.substr(0, 7)
		var month_guard := 0
		while str(ls.state.month) < target_month and month_guard < 24:
			month_guard += 1
			if not await _click_door_by_id("month:1"):
				_flow_fail("league-podium", "month:1 calendar door missing")
				return false
			await driver.frames(2)
		if str(ls.state.month) != target_month:
			_flow_fail("league-podium", "calendar did not reach month %s" % target_month)
			return false
		if not await _click_league_scrolled(ls, "day:" + target):
			_flow_fail("league-podium", "calendar day:%s door missing" % target)
			return false
		await driver.frames(3)
		if not await _click_league_scrolled(ls, LeagueBusy.ADVANCE):
			_flow_fail("league-podium", "ADVANCE TO DATE door missing")
			return false
		var prev_asserts := _silence_asserts()
		var ok := await driver.wait_not_busy(600000)
		_restore_asserts(prev_asserts)
		_record(UiRobotAudit.check_flow_health("league-podium", not ok, "Advance to date stalled"))
		await driver.frames(5)
	if str(ls.mode) != LeagueScreen.MODE_PODIUM:
		_flow_fail("league-podium", "expected mode podium, got %s" % str(ls.mode))
		return false
	ls.state.month = LeagueMonth.state_month(season, ls.state.month)
	ls.refresh()
	await driver.frames(3)
	return true


func _podium_interact(ls) -> bool:
	if ls == null:
		return false
	if _door_ids(ls, "season:new").is_empty() or _door_ids(ls, "menu").is_empty():
		_flow_fail("league-podium", "season:new or menu door missing")
		return false
	if not await _click_league_scrolled(ls, "table"):
		_flow_fail("league-podium", "table door missing")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_TABLE, "league-table"):
		return false
	if not await _click_door_by_id("back"):
		_flow_fail("league-podium", "table back door missing")
		return false
	await driver.frames(4)
	if not await _verify_league_mode(ls, LeagueScreen.MODE_PODIUM, "league-podium"):
		return false
	return true


func _silence_asserts() -> Dictionary:
	var prev := {}
	for key in ["geometry", "availability", "afc", "rollover", "market", "conmebol", "oracles", "report", "storyline", "lineup", "uefa", "subs"]:
		match key:
			"geometry": prev[key] = SeasonGeometryConstraints.assert_on_breach; SeasonGeometryConstraints.assert_on_breach = false
			"availability": prev[key] = AvailabilityConstraints.assert_on_breach; AvailabilityConstraints.assert_on_breach = false
			"afc": prev[key] = AfcAccessConstraints.assert_on_breach; AfcAccessConstraints.assert_on_breach = false
			"rollover": prev[key] = RolloverConstraints.assert_on_breach; RolloverConstraints.assert_on_breach = false
			"market": prev[key] = MarketConstraints.assert_on_breach; MarketConstraints.assert_on_breach = false
			"conmebol": prev[key] = ConmebolAccessConstraints.assert_on_breach; ConmebolAccessConstraints.assert_on_breach = false
			"oracles": prev[key] = ConstraintOracles.assert_on_breach; ConstraintOracles.assert_on_breach = false
			"report": prev[key] = MatchReportConstraints.assert_on_breach; MatchReportConstraints.assert_on_breach = false
			"storyline": prev[key] = StorylineConstraints.assert_on_breach; StorylineConstraints.assert_on_breach = false
			"lineup": prev[key] = LineupConstraints.assert_on_breach; LineupConstraints.assert_on_breach = false
			"uefa": prev[key] = UefaAccessConstraints.assert_on_breach; UefaAccessConstraints.assert_on_breach = false
			"subs": prev[key] = SubstitutionsConstraints.assert_on_breach; SubstitutionsConstraints.assert_on_breach = false
	return prev


func _restore_asserts(prev: Dictionary) -> void:
	SeasonGeometryConstraints.assert_on_breach = bool(prev.get("geometry", true))
	AvailabilityConstraints.assert_on_breach = bool(prev.get("availability", true))
	AfcAccessConstraints.assert_on_breach = bool(prev.get("afc", true))
	RolloverConstraints.assert_on_breach = bool(prev.get("rollover", true))
	MarketConstraints.assert_on_breach = bool(prev.get("market", true))
	ConmebolAccessConstraints.assert_on_breach = bool(prev.get("conmebol", true))
	ConstraintOracles.assert_on_breach = bool(prev.get("oracles", true))
	MatchReportConstraints.assert_on_breach = bool(prev.get("report", true))
	StorylineConstraints.assert_on_breach = bool(prev.get("storyline", true))
	LineupConstraints.assert_on_breach = bool(prev.get("lineup", true))
	UefaAccessConstraints.assert_on_breach = bool(prev.get("uefa", true))
	SubstitutionsConstraints.assert_on_breach = bool(prev.get("subs", true))
