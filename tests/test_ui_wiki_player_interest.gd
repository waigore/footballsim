extends GdToolsTest


func _player_page(id: String) -> Dictionary:
	return {"page": WikiModel.PLAYER, "id": id}


func _team_page(id: String) -> Dictionary:
	return {"page": WikiModel.TEAM, "id": id}


func test_the_form_band_marks_green_neutral_and_red() -> void:
	assert_eq(WikiPlayer.form_band(8.0), "good", "a high rating is not green")
	assert_eq(WikiPlayer.form_band(6.5), "neutral", "a middling rating is not neutral")
	assert_eq(WikiPlayer.form_band(5.0), "poor", "a low rating is not red")


func test_the_star_door_recognises_a_player_page() -> void:
	assert_true(WikiInterest.is_player(_player_page("P-1")), "a player page is not a player")
	assert_false(WikiInterest.is_player(_team_page("ENG-MUN1")), "a team page read as a player")


func test_the_player_door_labels_star_and_clears_the_slot() -> void:
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var r := WikiInterest.rect(Vector2(660.0, 400.0), back, close)
	assert_gte(r.position.x, back.end.x + 8.0, "the star door crowds BACK")
	assert_eq(r.size.y, back.size.y, "the star door is not on the header row")
	assert_eq(WikiInterest.rect(Vector2(260.0, 400.0), back, close).size.x, 0.0,
		"a narrow sheet still placed the star door")


func test_the_player_door_carries_a_player_address() -> void:
	var page := _player_page("P-1")
	var door := WikiInterest.door(page, null, Vector2(660.0, 400.0),
		Rect2(24.0, 10.0, 104.0, 34.0), Rect2(600.0, 10.0, 44.0, 34.0))
	assert_true(door.is_empty(), "a door appeared outside a season")
	assert_eq(WikiInterest.target(page, null), "", "a page outside a season carries a door")
	assert_eq(WikiInterest.player_label(null, "P-1"), "STAR",
		"a seasonless page lost its STAR label")
	assert_false(WikiInterest.starred(null, "P-1"), "a seasonless page read as starred")
