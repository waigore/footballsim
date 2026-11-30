extends GdToolsTest


func test_the_interest_card_renders_its_parts() -> void:
	var card := InterestCard.new()
	add_child(card)
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	card.show_menu(menu, Vector2(1280, 800))
	assert_true(card.visible, "the card stayed hidden while the menu was open")
	assert_eq(card._name.text, "MANCHESTER UNITED", "the card lost the club name")
	assert_true(card._door_label.text.contains("FOLLOW MUN"), "the door lost its follow label")
	assert_true(card._scrim.visible, "the card drew no scrim")
	menu.close()
	card.show_menu(menu, Vector2(1280, 800))
	assert_false(card.visible, "the card stayed up after the menu closed")
	card.queue_free()


func test_a_followed_club_reads_as_a_release() -> void:
	var card := InterestCard.new()
	add_child(card)
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", true, Vector2(400, 300))
	card.show_menu(menu, Vector2(1280, 800))
	assert_true(card._door_label.text.contains("STOP FOLLOWING"),
		"a followed club's door did not offer the release")
	card.queue_free()


func test_the_date_tooltip_places_and_hides() -> void:
	var tip := DateTooltip.new()
	add_child(tip)
	tip.show_zone({"rect": Rect2(10, 10, 60, 12), "date": "2026-08-15"}, Vector2(1600, 900))
	assert_true(tip.visible, "a weekday zone drew no tooltip")
	assert_false(tip._label.text.is_empty(), "the tooltip named no weekday")
	tip.show_zone({"rect": Rect2(10, 10, 60, 12), "date": ""}, Vector2(1600, 900))
	assert_false(tip.visible, "an empty date drew a tooltip")
	tip.queue_free()


func test_the_overlays_paint_nothing_by_hand() -> void:
	for path in ["res://scripts/ui/interest_layer.gd", "res://scripts/ui/interest_menu.gd",
			"res://scripts/ui/date_overlay.gd", "res://scripts/ui/date_hints.gd",
			"res://ui/components/interest_card.gd", "res://ui/components/date_tooltip.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
		assert_eq(text.find("draw_style_box"), -1, "%s still draws style boxes" % path)
