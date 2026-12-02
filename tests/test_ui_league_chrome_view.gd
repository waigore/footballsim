extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)

var chrome := LeagueChromeView.new()
var hints := DateHints.new()


func before_all() -> void:
	add_child(chrome)


func after_all() -> void:
	if is_instance_valid(chrome):
		chrome.queue_free()


func _paint(view: Dictionary, vp: Vector2 = DESKTOP) -> void:
	var sheet := LeagueSystemSheet.new()
	hints.clear()
	chrome.size = vp
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, vp), Color(0.008, 0.014, 0.018, 0.94))
	var fonts: Dictionary = UiChrome.fonts()
	sheet.draw_chrome(chrome, vp, fonts, view, hints)
	chrome.end()


func _visible() -> Array:
	var out: Array = []
	for child in chrome.get_children():
		var node := child as Control
		if node != null and node.visible:
			out.append(node)
	return out


func _labels() -> Array:
	var out: Array = []
	for child in _visible():
		if child is Label:
			out.append((child as Label).text)
	return out


func test_the_chrome_view_emits_controls_instead_of_painting_the_canvas() -> void:
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	assert_gt(_labels().size(), 0, "the chrome emitted no top-band labels")
	assert_gt(_visible().size(), 0, "the chrome emitted no controls at all")


func test_the_header_reads_the_title_the_back_door_and_the_hairline() -> void:
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	var joined := "\n".join(PackedStringArray(_labels()))
	assert_true(joined.contains("SYSTEM"), "the header lost its title")
	assert_true(joined.contains("BACK"), "the header lost its BACK door")
	var rule := false
	for child in _visible():
		if child is ColorRect and is_equal_approx((child as ColorRect).size.y, 1.0):
			rule = true
	assert_true(rule, "the header dropped its hairline")


func test_the_back_door_is_identical_at_desktop_and_phone() -> void:
	for vp in [DESKTOP, PHONE]:
		_paint({"name": "Alpha", "date": "2026-08-15", "touch": vp == PHONE}, vp)
		assert_true("\n".join(PackedStringArray(_labels())).contains("BACK"),
			"the back door vanished at %s" % vp)


func test_the_load_sheet_covers_the_pitch_with_an_opaque_veil() -> void:
	var sheet := LeagueStartSheet.new()
	hints.clear()
	chrome.size = DESKTOP
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, DESKTOP), Color(0.008, 0.014, 0.018, 0.94))
	sheet.draw_load_chrome(chrome, DESKTOP, UiChrome.fonts(), {"touch": false}, hints)
	chrome.end()
	var veil := false
	for child in _visible():
		if child is ColorRect:
			var rect := child as ColorRect
			if rect.size.is_equal_approx(DESKTOP) and is_equal_approx(rect.color.a, 1.0):
				veil = true
	assert_true(veil, "the load sheet left the match pitch showing through")


func test_a_repaint_reuses_the_same_pooled_nodes() -> void:
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	var before := _visible().size()
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	assert_eq(_visible().size(), before, "a repeat repaint grew the control pool")
