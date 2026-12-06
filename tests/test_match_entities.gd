extends GdToolsTest


func test_match_player_keeps_its_surname() -> void:
	var p := MatchPlayer.new()
	p.name = "Alexis Sanchez"
	assert_eq(p.surname_text(), "SANCHEZ", "the peeled player still owns its surname")
	assert_eq(p.surname_text(), "SANCHEZ", "the surname cache stays put")


func test_match_ball_and_official_boot_empty() -> void:
	var ball := MatchBall.new()
	var ref := MatchOfficial.new()
	assert_eq(ball.owner_id, -1, "a fresh ball has no owner")
	assert_eq(ball.last_touch_id, -1, "a fresh ball has no last touch")
	assert_eq(ref.whistle, 0.0, "a fresh official is quiet")
	assert_true(ref.pos is Vector2, "a fresh official stands on the pitch")
