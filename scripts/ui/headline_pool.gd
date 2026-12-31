class_name HeadlinePool
extends RefCounted


const HEAD_PX := 10


static func settle(item: Dictionary, used: Dictionary, parent: Control,
		heads: Array, cards: Array, head_prefix: String) -> bool:
	var kind := str(item.get("kind", ""))
	var rect: Rect2 = item["rect"]
	match kind:
		"headline_head":
			var head := _head(parent, heads, int(used["hl_head"]), head_prefix)
			used["hl_head"] = int(used["hl_head"]) + 1
			head.position = rect.position
			head.size = rect.size
			head.visible = true
			head.text = str(item.get("label", ""))
			_style_head(head)
			return true
		"headline":
			var card := _card(parent, cards, int(used["headline"]))
			used["headline"] = int(used["headline"]) + 1
			card.position = rect.position
			card.size = rect.size
			card.visible = true
			card.show_entry(item["entry"], bool(item.get("hub", false)),
				item.get("home_ink", UiTheme.color(&"text")) as Color,
				item.get("away_ink", UiTheme.color(&"text")) as Color,
				bool(item.get("touch", false)))
			return true
	return false


static func name_zones(cards: Array) -> Array:
	var out: Array = []
	for node in cards:
		var card := node as HeadlineCard
		if not card.visible:
			continue
		for zone in card.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + card.position, rect.size)})
	return out


static func _style_head(head: Label) -> void:
	head.add_theme_font_override("font", UiTheme.bold())
	head.add_theme_font_size_override("font_size", UiTypography.resolve(HEAD_PX))


static func _head(parent: Control, pool: Array, index: int, prefix: String) -> Label:
	var out := WikiNodePool.borrow(pool, parent, prefix, index, func() -> Control:
		return WikiText.new_label(HEAD_PX, true, UiTheme.color(&"gold"))) as Label
	out.visible = false
	return out


static func _card(parent: Control, pool: Array, index: int) -> HeadlineCard:
	var out := WikiNodePool.borrow(pool, parent, "Headline", index,
		func() -> Control: return HeadlineCard.new()) as HeadlineCard
	out.visible = false
	return out
