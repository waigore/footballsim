extends GdToolsTest


func test_the_backdrop_falls_back_to_a_flat_colour_with_no_stills() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	backdrop.settle(AppShell.SCREEN_MENU, AppShell.SCREEN_NONE, [], 0.0, null, Vector2(1600, 900))
	assert_true(backdrop._fallback.visible, "the empty-still backdrop drew nothing")
	assert_false(backdrop._still_a.visible, "the empty-still backdrop drew a still")
	backdrop.queue_free()


func test_the_backdrop_crossfades_between_two_stills() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	var a := GradientTexture2D.new()
	var b := GradientTexture2D.new()
	backdrop.settle(AppShell.SCREEN_MENU, AppShell.SCREEN_NONE, [a, b],
		MenuStills.SLOT - 0.2, null, Vector2(1600, 900))
	assert_true(backdrop._still_a.visible, "the backdrop drew no current still")
	assert_true(backdrop._still_b.visible, "the crossfade drew no incoming still")
	assert_true(backdrop._still_b.modulate.a > 0.0, "the incoming still was fully transparent")
	backdrop.settle(AppShell.SCREEN_MENU, AppShell.SCREEN_NONE, [a, b], 0.0, null,
		Vector2(1600, 900))
	assert_false(backdrop._still_b.visible, "a fresh pose kept the incoming still")
	backdrop.queue_free()


func test_a_confirm_dims_but_keeps_the_menu_backdrop() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	var still := GradientTexture2D.new()
	backdrop.settle(AppShell.SCREEN_CONFIRM, AppShell.SCREEN_MENU, [still], 0.0, null,
		Vector2(1600, 900))
	assert_true(backdrop._still_a.visible, "the confirm dropped the menu backdrop")
	assert_true(backdrop._dim.visible, "the confirm did not dim the pitch")
	backdrop.queue_free()


func test_a_confirm_over_the_match_dims_only() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	backdrop.settle(AppShell.SCREEN_CONFIRM, AppShell.SCREEN_NONE, [], 0.0, null,
		Vector2(1600, 900))
	assert_true(backdrop._dim.visible, "the match-side confirm did not dim the pitch")
	assert_false(backdrop._fallback.visible, "the match-side confirm painted a menu backdrop")
	backdrop.queue_free()


func test_the_backdrop_paints_nothing_by_hand() -> void:
	var text := FileAccess.get_file_as_string("res://scripts/ui/app_shell.gd")
	assert_false(text.is_empty(), "app_shell.gd did not load")
	assert_eq(text.find("func _draw("), -1, "the shell still owns a _draw")
	assert_eq(text.find("AppShellPaint"), -1, "the shell still references the painted backdrop")
	var backdrop := FileAccess.get_file_as_string("res://scripts/ui/app_shell_backdrop.gd")
	assert_eq(backdrop.find("func _draw("), -1, "the backdrop owns a _draw")
	assert_eq(backdrop.find("draw_rect"), -1, "the backdrop draws rectangles by hand")
