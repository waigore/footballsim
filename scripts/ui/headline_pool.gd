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


static func _head(parent: Control, pool: Array, index: int, prefix: String) -> Label:
	while pool.size() <= index:
		var head := WikiText.label(parent, "%s%d" % [prefix, pool.size()], HEAD_PX,
			true, UiTheme.color(&"gold"))
		head.visible = false
		pool.append(head)
	return pool[index] as Label


static func _card(parent: Control, pool: Array, index: int) -> HeadlineCard:
	while pool.size() <= index:
		var card := HeadlineCard.new()
		card.name = "Headline%d" % pool.size()
		card.visible = false
		parent.add_child(card)
		pool.append(card)
	return pool[index] as HeadlineCard
