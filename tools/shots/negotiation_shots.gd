extends "res://tools/shots/harness.gd"

## Evidence capture for #1309-#1313: the TRANSFER NEGOTIATIONS sheet, its header
## `···` menu with a confirm, the deal inspector's menu, the transfer hub's loan
## verbs and the same negotiation sheet at handset width.
##
## Writes `res://shots/negotiation_*.png` and prints each pose's door ids plus the
## bubble and menu rects, so the evidence page carries numbers as well as pixels.
##
##   godot --path . --resolution 1600x900 --script res://tools/shots/negotiation_shots.gd

const SEED := 1309
const FEE := 24_000_000

var league: LeagueHost = null
var season: LeagueSeason = null
var war_id := ""

func _initialize() -> void:
	boot()
	await _frames(3)
	league = scene.menus.league
	season = LeagueSeason.create("Negotiation Evidence", "generated", "fixture_days", SEED,
		["PL"], false)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	scene.menus.close()
	league.show_season(season)
	await _frames(3)
	var clubs := _clubs()
	var seller := str(clubs[0])
	var player := _top_player(seller)
	var day := season.save.current_date()
	war_id = str(MarketWars.open(season.save, str(clubs[1]), player, _terms(player, 6_000_000),
		day).get("war", ""))
	for i in range(2, 5):
		MarketWars.join(war_id, str(clubs[i]), _terms(player, 6_000_000 + i * 2_000_000), day)
	LeagueDoors.go(league.screen, LeagueScreen.MODE_TRANSFERS)
	await _shot_with("negotiation_hub", func() -> void: _report("hub"), 6)
	LeagueMarketDoors.open_war(league.screen, war_id)
	await _shot_with("negotiation_desktop", func() -> void: _report("desktop"), 6)
	LeagueMarketDoors.press(league.screen, MarketMenu.TOGGLE)
	await _shot_with("negotiation_menu", func() -> void: _report("menu"), 6)
	var leads := _bubbles()
	if not leads.is_empty():
		LeagueMarketDoors.press(league.screen, "war:pick:" + str(leads[0]))
		LeagueMarketDoors.press(league.screen, MarketMenu.TOGGLE)
		LeagueMarketDoors.press(league.screen, MarketMenu.ACT + "forcewar")
		await _shot_with("negotiation_confirm", func() -> void: _report("confirm"), 6)
		league.screen.market_confirm.cancel(league.screen)
	await _frames(2)
	var deal := _deal(str(clubs[5]), str(clubs[6]))
	if deal != "":
		LeagueMarketDoors.open_deal(league.screen, deal)
		LeagueMarketDoors.press(league.screen, MarketMenu.TOGGLE)
		await _shot_with("negotiation_deal_menu", func() -> void: _report("deal"), 6)
		LeagueMarketDoors.press(league.screen, MarketMenu.CLOSE)
	LeagueMarketDoors.open_war(league.screen, war_id)
	scene.dev.ui_scale = scene.get_viewport_rect().size.y / 411.0
	scene._sync_overlay_scale()
	league.screen.refresh()
	await _shot_with("negotiation_phone", func() -> void: _report("phone"), 6)
	scene.dev.ui_scale = 0.0
	scene._sync_overlay_scale()
	var slug := season.save.slug
	season.close()
	LeagueSaveCatalog.remove(slug)
	print("EXIT war=", war_id)
	quit()


func _clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _top_player(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _terms(player_id: String, fee: int) -> Dictionary:
	var wage := int(MarketDealRecords.active_contract(player_id).get("wage", 5000))
	return {"fee": fee, "wage": wage, "years": 3, "agent_fee": 0, "signing_bonus": 0,
		"sell_on": 0.0, "kind": MarketDeals.PERMANENT}


func _deal(from: String, to: String) -> String:
	var player := _top_player(from)
	if player == "":
		return ""
	var terms := _terms(player, FEE)
	var proposed := MarketDeals.propose(season.save, from, to, player, terms,
		season.save.current_date())
	return str(proposed.get("deal", ""))


func _bubbles() -> Array:
	var out: Array = []
	for item in league.screen.sheet_war.layout(league.screen.design_vp(),
			LeagueView.build(league.screen)):
		if str(item.get("kind", "")) == "bubble":
			out.append(str((item.get("row", {}) as Dictionary).get("id", "")))
	return out


func _report(pose: String) -> void:
	var screen := league.screen
	var vp: Vector2 = screen.design_vp()
	var items: Array = LeagueWarSheet.new().layout(vp, LeagueView.build(screen))
	var bubbles := 0
	var door := Rect2()
	for item in items:
		if str(item.get("kind", "")) == "bubble":
			bubbles += 1
		if str(item.get("id", "")) == MarketMenu.TOGGLE:
			door = item["rect"]
	print("POSE %s vp=%dx%d mode=%s bubbles=%d menu=%s title=%s" % [pose, int(vp.x), int(vp.y),
		str(screen.mode), bubbles, str(door), "TRANSFER NEGOTIATIONS"])
	print("CONFIRM open=%s verb=%s rest=%s" % [str(screen.market_confirm.is_open()),
		screen.market_confirm.verb, screen.market_confirm.rest])
