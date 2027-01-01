extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(391, 844)

var DOORS_CACHE := TestScratch.dir("cache_test_entity_doors")


func before_all() -> void:
	PLDatabase.cache_dir = DOORS_CACHE
	TestScratch.clear(DOORS_CACHE)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(DOORS_CACHE)


func test_every_seeded_country_ships_a_flag() -> void:
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/nationalities.json"))
	assert_true(parsed is Dictionary, "the nationality table is missing")
	var rows: Array = (parsed as Dictionary).get("rows", [])
	var coded := 0
	var seen := {}
	for raw in rows:
		var row: Dictionary = raw
		var code := str(row.get("code", ""))
		if code == "":
			assert_eq(EntityLabel.slug(code), "", "an uncoded row invented a slug")
			assert_eq(EntityLabel.flag(code), null, "an uncoded row invented a flag")
			continue
		coded += 1
		seen[code] = true
		var slug := EntityLabel.slug(code)
		assert_ne(slug, "", "no flag slug for %s" % code)
		assert_true(FileAccess.file_exists("res://assets/icons/flags/%s.svg" % slug),
			"no SVG flag for %s (%s)" % [code, slug])
		var tex: Texture2D = EntityLabel.flag(code)
		assert_not_null(tex, "the flag set has no icon for %s" % code)
		if tex != null:
			assert_almost_eq(float(tex.get_width()) / float(tex.get_height()), 4.0 / 3.0, 0.01,
				"%s is not a 4:3 flag" % code)
	assert_eq(coded, 169, "the coded nation count changed")
	assert_eq(EntityLabel.COUNTRY_FLAGS.size(), coded,
		"the flag map has missing or extra codes")
	for country in EntityLabel.COUNTRY_FLAGS.keys():
		assert_true(seen.has(str(country)), "the flag map has an extra code %s" % country)


func test_the_flag_helper_is_case_insensitive_and_closed() -> void:
	assert_not_null(EntityLabel.flag("eng"), "a lowercase country code lost its flag")
	assert_ne(EntityLabel.flag("ENG"), null, "ENG lost its flag")
	assert_eq(EntityLabel.flag("XXX"), null, "an unknown country invented a flag")
	assert_eq(EntityLabel.flag(""), null, "an empty country invented a flag")
	assert_eq(EntityLabel.slug("WAL"), "gb-wls", "Wales lost its own flag")
	assert_eq(EntityLabel.slug("KOS"), "xk", "Kosovo lost its own flag")


func test_every_league_country_has_a_flag_and_code_under_its_name() -> void:
	for country in LeaguePyramidLinks.chains().keys():
		var name := str(country)
		var code := MarketNationalities.code_of(name).to_upper()
		assert_ne(code, "", "%s has no nationality code" % name)
		assert_not_null(EntityLabel.country_flag(name), "no flag for %s by name" % name)
		assert_not_null(EntityLabel.flag(code), "no flag for %s code %s" % [name, code])
	assert_eq(EntityLabel.country_flag("Turkey"), EntityLabel.flag("TUR"),
		"Turkey did not resolve to the TUR flag")
	assert_eq(MarketNationalities.code_of("Turkey"), "TUR", "the Turkey alias lost its code")
	assert_eq(EntityLabel.country_flag("Atlantis"), null, "an unknown country invented a flag")
	assert_eq(EntityLabel.country_flag(""), null, "an empty country invented a flag")


func test_a_flag_box_keeps_the_flag_proportions() -> void:
	for h in [9.0, 12.0, 18.0]:
		var box := EntityLabel.flag_box(h)
		assert_almost_eq(box.y, h, 0.001, "the flag box lost its height")
		assert_almost_eq(box.x / box.y, 4.0 / 3.0, 0.001, "the flag box is not 4:3")


func test_the_entity_helpers_name_their_doors() -> void:
	var club := EntityLabel.club("ENG-MUN1", "Manchester United")
	assert_eq(str(club["id"]), "club:ENG-MUN1", "a club lost its door")
	assert_eq(str(club["name"]), "Manchester United", "a club lost its name")
	var player := EntityLabel.player("uuid-1", "A Player")
	assert_eq(str(player["id"]), "player:uuid-1", "a player lost his door")
	assert_eq(EntityLabel.door_of(player), "player:uuid-1", "the door reader disagreed")


func test_a_row_paints_its_flag_and_makes_room_for_it() -> void:
	var plain := SheetRow.new()
	add_child(plain)
	plain.show_row(Rect2(0.0, 0.0, 400.0, 34.0), "Arsenal", "", {"body": true})
	var plain_x := (plain.get_node("Left") as Label).position.x
	var with_flag := SheetRow.new()
	add_child(with_flag)
	with_flag.show_row(Rect2(0.0, 0.0, 400.0, 34.0), "Arsenal", "",
		{"body": true, "icon": EntityLabel.flag("ENG")})
	var flag := with_flag.get_node("Icon") as TextureRect
	var flag_x := (with_flag.get_node("Left") as Label).position.x
	assert_true(flag.visible, "the row hid its flag")
	assert_not_null(flag.texture, "the row painted a flag without a texture")
	assert_gt(flag.size.x, 0.0, "the row reserved no room for its flag")
	assert_gt(flag_x, plain_x, "the row kept its ink under the flag")
	assert_lte(flag.position.x + flag.size.x, (with_flag.get_node("Left") as Label).position.x,
		"the flag overlaps the name")
	plain.queue_free()
	with_flag.queue_free()


func test_the_shared_flag_slot_paints_and_hides_again() -> void:
	var panel := Panel.new()
	add_child(panel)
	var box_w: float = EntityLabel.flag_at(panel, 0, Vector2(4.0, 6.0), 12.0,
		EntityLabel.flag("ENG"))
	var icon := panel.get_node("Flag0") as TextureRect
	assert_not_null(icon, "the shared helper created no flag slot")
	assert_true(icon.visible, "the shared helper hid a live flag")
	assert_almost_eq(box_w, icon.size.x, 0.001, "the helper returned the wrong lead")
	assert_almost_eq(icon.size.x / icon.size.y, 4.0 / 3.0, 0.001, "the slot is not 4:3")
	assert_eq(EntityLabel.flag_at(panel, 1, Vector2.ZERO, 12.0, null), 0.0,
		"a missing flag still reserved ink")
	EntityLabel.settle_flags(panel, 0)
	assert_false(icon.visible, "settle_flags left a stale flag")
	panel.queue_free()


func test_the_heading_flag_helpers_keep_their_size_gap_and_cap_centring() -> void:
	var font: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	var box: Vector2 = EntityLabel.heading_flag_size(20.0)
	assert_almost_eq(box.y, 16.0, 0.001, "a 20-unit heading lost its flag height")
	assert_almost_eq(box.x / box.y, 4.0 / 3.0, 0.001, "the heading flag is not 4:3")
	assert_almost_eq(EntityLabel.heading_flag_size(8.0).y, 14.0, 0.001,
		"a small heading flag fell under the floor")
	assert_almost_eq(EntityLabel.heading_flag_size(60.0).y, 28.0, 0.001,
		"a large heading flag grew past the cap")
	assert_almost_eq(EntityLabel.heading_flag_gap(20.0), 8.0, 0.001,
		"a heading flag lost its 8-unit gap")
	assert_almost_eq(EntityLabel.heading_flag_gap(15.0), 8.0, 0.001,
		"a 15-unit heading took the compact gap")
	assert_almost_eq(EntityLabel.heading_flag_gap(14.0), 6.0, 0.001,
		"a compact sub-heading flag lost its 6-unit gap")
	assert_almost_eq(EntityLabel.icon_size(24.0).y, 9.6, 0.001,
		"the compact list-row flag size changed")
	var y: float = EntityLabel.heading_flag_y(100.0, font, 20.0, box.y)
	assert_almost_eq(y + box.y * 0.5, 100.0 - font.get_ascent(20) * 0.5, 0.001,
		"the heading flag is not centred on the uppercase ink box")
	assert_almost_eq(EntityLabel.heading_flag_y(100.0, null, 20.0, box.y),
		100.0 - 10.0 - box.y * 0.5, 0.001, "a missing font lost its cap box")
	var panel := Panel.new()
	add_child(panel)
	var lead: float = EntityLabel.heading_flag_at(panel, 0, 12.0, 100.0, font, 20.0,
		EntityLabel.flag("ENG"))
	var icon := panel.get_node_or_null("Flag0") as TextureRect
	assert_not_null(icon, "the heading flag helper created no flag slot")
	assert_true(icon.visible, "the heading flag helper hid a live flag")
	assert_almost_eq(lead, box.x + 8.0, 0.001, "the heading flag helper returned the wrong lead")
	assert_almost_eq(icon.size.x, box.x, 0.001, "the heading flag lost its box width")
	assert_almost_eq(icon.position.y, y, 0.001, "the heading flag left its cap box")
	assert_eq(EntityLabel.heading_flag_at(panel, 0, 12.0, 100.0, font, 20.0, null), 0.0,
		"a missing heading flag still reserved ink")
	assert_false(icon.visible, "a missing heading flag left the old slot visible")
	var gap_lead: float = EntityLabel.heading_flag_at(panel, 0, 12.0, 100.0, font, 20.0,
		EntityLabel.flag("ENG"), 6.0)
	assert_almost_eq(gap_lead, box.x + 6.0, 0.001, "the heading helper ignored an explicit gap")
	panel.queue_free()


func test_the_doors_read_their_kind_and_close_on_empty() -> void:
	assert_eq(EntityLabel.club_door("ENG-ARS1"), "club:ENG-ARS1", "a club door lost its kind")
	assert_eq(EntityLabel.player_door("uuid-1"), "player:uuid-1", "a player door lost its kind")
	assert_eq(EntityLabel.manager_door("uuid-2"), "manager:uuid-2", "a manager door lost its kind")
	assert_eq(EntityLabel.club_door(""), "", "an empty club invented a door")
	assert_eq(EntityLabel.player_door(""), "", "an empty player invented a door")
	assert_eq(EntityLabel.manager_door(""), "", "an empty manager invented a door")
	var zones := [{"club_id": "ENG-ARS1", "rect": Rect2(1.0, 2.0, 3.0, 4.0)},
		{"club_id": "", "rect": Rect2()}]
	var doors := EntityLabel.club_doors(zones)
	assert_eq(doors.size(), 1, "an empty zone invented a door")
	assert_eq(str(doors[0]["id"]), "club:ENG-ARS1", "the zone door lost its id")


func test_the_inline_action_strip_places_buttons_in_a_grid() -> void:
	var verbs := [
		{"verb": "forcewar", "label": "FORCE WINNER", "primary": true, "disabled": true},
		{"verb": "blockwar", "label": "BLOCK WINDOW", "disabled": false},
	]
	for vp in [DESKTOP, PHONE]:
		var lane_w: float = vp.x - 48.0
		var items: Array = []
		var bottom: float = MarketMenu.place(items, 24.0, 100.0, lane_w, true, verbs, 2)
		assert_eq(items.size(), 2, "the strip lost a verb")
		var first: Rect2 = items[0]["rect"]
		var second: Rect2 = items[1]["rect"]
		assert_eq(str(items[0]["id"]), MarketMenu.ACT + "forcewar", "the first verb lost its door")
		assert_eq(str(items[1]["id"]), MarketMenu.ACT + "blockwar", "the second verb lost its door")
		assert_eq(str(items[0]["label"]), "FORCE WINNER", "a verb lost its label")
		assert_true(bool(items[0].get("primary", false)), "FORCE WINNER lost its gold style")
		assert_true(bool(items[0].get("disabled", false)), "a disabled verb reads as live")
		assert_false(bool(items[1].get("disabled", true)), "a live verb reads as disabled")
		assert_false(bool(items[0].get("pinned", false)), "the inline strip is pinned")
		assert_almost_eq(first.size.y, 44.0, 0.01, "a touch strip button is short")
		assert_almost_eq(second.size.y, first.size.y, 0.01, "buttons differ in height")
		assert_almost_eq(second.size.x, first.size.x, 0.01, "buttons differ in width")
		assert_gte(first.size.x, MarketMenu.MIN_W, "a button is narrower than the floor")
		assert_almost_eq(second.position.x, first.end.x + MarketMenu.GAP, 0.01,
			"buttons do not keep the 8-unit gap")
		assert_gte(first.position.x, 0.0, "the strip starts left of the viewport")
		assert_lte(second.end.x, vp.x, "the strip runs past the viewport")
		assert_almost_eq(bottom, first.end.y, 0.01, "the strip returned the wrong height")
	var one_col: Array = []
	var rows_bottom: float = MarketMenu.place(one_col, 24.0, 100.0, 200.0, false, verbs, 2)
	assert_eq(one_col.size(), 2, "the narrow strip lost a verb")
	assert_gt((one_col[1]["rect"] as Rect2).position.y, (one_col[0]["rect"] as Rect2).end.y,
		"a narrow strip did not fall back to one column")
	assert_almost_eq(rows_bottom, 100.0 + MarketMenu.height(verbs, 200.0, false, 2), 0.01,
		"the narrow strip height is wrong")


func test_a_god_confirm_names_its_doors_and_cancels_cleanly() -> void:
	var confirm := MarketGodConfirm.new()
	assert_false(confirm.is_open(), "a fresh confirm is open")
	confirm.ask("forcewar", "war:1:bid:a", "FORCE THE TRANSFER?", "Arsenal signs him.", "FORCE")
	assert_true(confirm.is_open(), "the confirm did not open")
	assert_eq(confirm.verb, "forcewar", "the confirm lost its verb")
	assert_eq(confirm.rest, "war:1:bid:a", "the confirm lost its target")
	confirm.cancel(null)
	assert_false(confirm.is_open(), "cancel left the confirm open")
	assert_eq(confirm.verb, "", "cancel kept the verb")


func test_every_registered_surface_uses_the_helper() -> void:
	var text := FileAccess.get_file_as_string("res://data/entity_surfaces.json")
	assert_ne(text, "", "the entity-door registry is missing")
	var registry: Dictionary = JSON.parse_string(text)
	assert_true(registry.get("surfaces", []).size() > 0, "the registry lists no surfaces")
	for entry in registry.get("surfaces", []):
		var path := "res://" + str((entry as Dictionary).get("path", ""))
		var source := FileAccess.get_file_as_string(path)
		assert_ne(source, "", "%s is missing" % path)
		assert_true(source.contains("EntityLabel."), "%s ignores the shared helper" % path)
	var pending: Array = registry.get("pending", [])
	assert_lte(pending.size(), int(registry.get("pending_budget", 0)),
		"the pending inventory grew past its budget")
	for rel in pending:
		assert_true(FileAccess.file_exists("res://" + str(rel)),
			"the registry names a missing surface: %s" % rel)

func test_the_inline_strip_reads_its_own_ids() -> void:
	assert_true(MarketMenu.is_menu(MarketMenu.ACT + "force"), "a verb is not an action door")
	assert_false(MarketMenu.is_menu("market:menu"), "the retired toggle reads as an action door")
	assert_false(MarketMenu.is_menu("market:close"), "the retired close reads as an action door")
	assert_false(MarketMenu.is_menu("war:pick:bid:a"), "a bid pick reads as an action door")
	assert_eq(MarketMenu.verb_of(MarketMenu.ACT + "recall"), "recall", "the verb parser broke")
	assert_eq(MarketMenu.verb_of("war:more"), "", "a plain door named a verb")


func test_a_row_hides_its_flag_when_a_pose_has_none() -> void:
	var row := SheetRow.new()
	add_child(row)
	row.show_row(Rect2(0.0, 0.0, 300.0, 30.0), "A", "", {"body": true, "icon": EntityLabel.flag("ENG")})
	row.show_row(Rect2(0.0, 0.0, 300.0, 30.0), "A", "", {"body": true})
	var flag := row.get_node("Icon") as TextureRect
	assert_false(flag.visible, "a reused row kept a stale flag")
	row.queue_free()


class ConfirmHost extends Control:
	var refreshes := 0
	var touch := false
	var season = null
	var war_id := ""
	var market_view := ""
	func refresh() -> void:
		refreshes += 1
	func design_vp() -> Vector2:
		return Vector2(1280, 800)


func test_the_god_confirm_answers_and_cancels_over_the_sheet() -> void:
	var host := ConfirmHost.new()
	host.size = Vector2(1280, 800)
	add_child(host)
	var sheet := ConfirmSheet.new()
	host.add_child(sheet)
	var confirm := MarketGodConfirm.new()
	confirm.bind(sheet, host)
	assert_false(confirm.is_open(), "a fresh confirm is open")
	confirm.ask("forcewar", "war:1:bid:a", "FORCE THE TRANSFER?", "Arsenal signs him.", "FORCE")
	assert_true(confirm.is_open(), "the confirm did not open")
	assert_eq(str(sheet.button_at(sheet.rect_for("confirm").get_center())), "confirm",
		"the sheet lost its confirm door")
	assert_eq(confirm.hit(sheet.rect_for("confirm").get_center()), "market_yes",
		"confirm did not answer yes")
	assert_eq(confirm.hit(sheet.rect_for("cancel").get_center()), "market_no",
		"confirm did not answer no")
	assert_eq(confirm.hit(Vector2(-50.0, -50.0)), "", "an outside press answered the confirm")
	confirm.sync()
	sheet.confirmed.emit()
	assert_false(confirm.is_open(), "the confirm stayed open after its signal")
	assert_eq(host.refreshes, 1, "the confirm did not refresh its host")
	confirm.ask("force", "deal:1", "FORCE THE DEAL?", "Body.", "FORCE")
	sheet.cancelled.emit()
	assert_false(confirm.is_open(), "cancel left the confirm open")
	confirm.answer(host)
	assert_eq(host.refreshes, 3, "an empty confirm did not refresh its host")
	confirm.cancel(host)
	assert_eq(host.refreshes, 4, "cancel did not refresh its host")
	host.queue_free()


class FfpHost extends Control:
	var refreshes := 0
	var touch := false
	var season = null
	func refresh() -> void:
		refreshes += 1
	func design_vp() -> Vector2:
		return Vector2(1280, 800)


func test_the_ffp_clear_answers_its_own_sheet() -> void:
	var host := FfpHost.new()
	host.size = Vector2(1280, 800)
	add_child(host)
	var sheet := ConfirmSheet.new()
	host.add_child(sheet)
	var clear := WikiFfpClear.new()
	clear.bind(sheet, host)
	assert_false(clear.is_open(), "a fresh FFP clear is open")
	clear.ask("ENG-ARS1", 2)
	assert_true(clear.is_open(), "the FFP clear did not open")
	assert_eq(clear.hit(sheet.rect_for("confirm").get_center()), "ffp_clear_yes",
		"confirm did not answer the clear")
	sheet.cancelled.emit()
	assert_false(clear.is_open(), "cancelling left the FFP clear open")
	assert_eq(host.refreshes, 1, "the clear did not refresh its host")
	clear.ask("ENG-ARS1", 2)
	sheet.confirmed.emit()
	assert_false(clear.is_open(), "confirming left the FFP clear open")
	assert_eq(host.refreshes, 2, "the clear did not refresh its host twice")
	host.queue_free()


func test_a_selectable_card_puts_its_club_door_beside_it() -> void:
	var lane := MarketCardSplit.card_club(24.0, 360.0 - 24.0, 0.0, 56.0, "ENG-ARS1")
	var card: Rect2 = lane["card"]
	var club: Rect2 = lane["club"]
	assert_true(bool(lane["button"]), "a known club lost its door")
	assert_eq(club.position.x - card.end.x, 4.0, "the CLUB button is not 4 units from the card")
	assert_gte(club.size.x, 44.0, "the CLUB button is narrower than 44")
	assert_almost_eq(club.end.x, 360.0 - 24.0, 0.01, "the card and button do not fill the lane")
	assert_almost_eq(club.size.y, card.size.y, 0.01, "the CLUB button is not the card height")
	var item := MarketCardSplit.club_item("ENG-ARS1", club)
	assert_eq(str(item["id"]), "club:ENG-ARS1", "the CLUB button lost its club door")
	assert_eq(str(item["label"]), "CLUB", "the CLUB button lost its label")
	var plain := MarketCardSplit.card_club(24.0, 360.0 - 24.0, 0.0, 56.0, "")
	assert_false(bool(plain["button"]), "an unknown club grew a CLUB button")
	assert_almost_eq((plain["card"] as Rect2).size.x, 360.0 - 48.0, 0.01,
		"a card with no club did not take the full lane")
	var wide := MarketCardSplit.card_club(24.0, 1600.0 - 24.0, 0.0, 56.0, "ENG-ARS1", 460.0)
	assert_almost_eq((wide["card"] as Rect2).size.x, 460.0, 0.01,
		"a wide bid card lost its fee width")
	assert_almost_eq((wide["club"] as Rect2).position.x, 24.0 + 460.0 + 4.0, 0.01,
		"the CLUB button did not follow the wide card")
