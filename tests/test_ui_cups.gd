extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var strip: CupList = null
var sheet := LeagueCupsSheet.new()


func before_all() -> void:
	strip = CupList.new()
	add_child(strip)


func after_all() -> void:
	if is_instance_valid(strip):
		strip.queue_free()


func _cup(id: String, pending: bool = true, complete: bool = false) -> Dictionary:
	return {"id": id, "name": "%s CUP" % id.to_upper(), "full": "%s Cup" % id.capitalize(),
		"complete": complete, "pending_draw": pending, "stage_name": "FIRST ROUND",
		"next_date": "2026-11-07", "clubs": 80, "winner": "Arsenal"}


func _open(vp: Vector2, cups: Array, touch: bool = false) -> Array:
	strip.position = Vector2.ZERO
	strip.size = vp
	var items: Array = sheet.cups_layout(vp, {"cups": cups, "touch": touch})
	var content: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
	strip.settle(content)
	return content


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func test_a_card_per_cup_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var content := _open(vp, [_cup("FAC"), _cup("EFLC")])
		var rects := _of_kind(content, "cup_card")
		var cards := _shown(strip._cards)
		assert_eq(cards.size(), 2, "a cup lost its card at %s" % vp)
		for i in range(2):
			var card := cards[i] as CupCard
			assert_eq(card.position, (rects[i] as Dictionary)["rect"].position,
				"card %d left its layout rect at %s" % [i, vp])
			assert_eq(card.size, (rects[i] as Dictionary)["rect"].size,
				"card %d lost its layout size at %s" % [i, vp])


func test_a_card_reads_its_cup_name_and_metadata() -> void:
	_open(DESKTOP, [_cup("FAC")])
	var card := _shown(strip._cards)[0] as CupCard
	assert_eq(card._name.text, "FAC CUP", "the card lost the cup name")
	assert_eq(card._full.text, "Fac Cup", "the card lost the long cup name")
	assert_eq(card._stage.text, "FIRST ROUND", "the card lost its stage")
	assert_true(card._line.text.contains("80 CLUBS IN"),
		"the card lost its field size: %s" % card._line.text)


func test_a_pending_draw_shows_the_reveal_chip_on_gold() -> void:
	_open(DESKTOP, [_cup("FAC", true)])
	var card := _shown(strip._cards)[0] as CupCard
	assert_eq(card._stripe.color, UiTheme.color(&"gold"), "a pending draw lost its gold stripe")
	assert_eq(card._hint.text, "THE DRAW IS READY", "a pending draw does not say the draw is ready")
	var chips := _shown(strip._chips)
	assert_eq(chips.size(), 1, "a pending draw lost its REVEAL DRAW chip")
	var chip_label := strip._chip_labels[strip._chips.find(chips[0])] as Label
	assert_eq(chip_label.text, "REVEAL DRAW", "the chip lost its label")


func test_a_settled_cup_reads_its_winner_without_a_chip() -> void:
	_open(DESKTOP, [_cup("FAC", false, true)])
	var card := _shown(strip._cards)[0] as CupCard
	assert_eq(card._stripe.color, UiTheme.color(&"panel_light"),
		"a settled cup kept the gold stripe")
	assert_true(card._line.text.contains("WINNER"),
		"a settled cup lost its winner: %s" % card._line.text)
	assert_eq(card._line.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the winner line is not gold")
	assert_eq(_shown(strip._chips).size(), 0, "a settled cup kept a reveal chip")


func test_an_empty_save_reads_the_no_cups_note() -> void:
	_open(DESKTOP, [])
	assert_true(strip._note.visible, "the no-cups note was left hidden")
	assert_true(strip._note.text.contains("no domestic cups"),
		"the note does not explain the empty save: %s" % strip._note.text)
	assert_eq(_shown(strip._cards).size(), 0, "an empty save left a card on screen")


func test_the_pool_shrinks_back_when_cups_leave() -> void:
	_open(DESKTOP, [_cup("FAC"), _cup("EFLC"), _cup("CS")])
	var pooled := strip._cards.size()
	_open(DESKTOP, [_cup("FAC")])
	assert_eq(strip._cards.size(), pooled, "the card pool was rebuilt instead of reused")
	var cards := _shown(strip._cards)
	assert_eq(cards.size(), 1, "a dropped cup kept its card")
	assert_true((cards[0] as CupCard)._name.text.begins_with("FAC"),
		"the surviving card is the wrong cup")
