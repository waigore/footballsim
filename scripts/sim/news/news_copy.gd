class_name NewsCopy
extends RefCounted


const LABELS := {
	"transfers": "TRANSFERS",
	"competitions": "COMPETITIONS",
	"managers": "MANAGERS",
	"players": "PLAYERS",
}
const VISUALS := {
	"transfers": "transfer",
	"competitions": "match",
	"managers": "manager",
	"players": "milestone",
}
const PAD_PARAS := [
	"The latest news update has been recorded from the football world and is now ready for supporters to read in full.",
	"Key names and numbers from the story are held in the article's saved record so the details stay fixed over time.",
	"More coverage will follow as the season develops, with fresh stories added to the news feed for every club.",
	"Supporters can open the full article to see the key facts and follow the story through the saved timeline.",
	"The news desk will keep tracking the developments and adding confirmed details as they arrive.",
]
const UNKNOWN_HEADLINE := "NEWS UPDATE"
const UNKNOWN_DECK := "The latest update from the football world has been added to the news feed."
const UNKNOWN_BODY := [
	"The latest news update has been recorded from the football world and is now ready for supporters to read in full.",
	"Key names and numbers from the story are held in the article's saved record so the details stay fixed over time.",
	"More coverage will follow as the season develops, with fresh stories added to the news feed for every club.",
]


static func category_label(category: String) -> String:
	var key := NewsCopyText.clean(category).to_lower()
	return str(LABELS.get(key, "NEWS"))


static func timeline(article: Dictionary, stages: Array) -> Array:
	return NewsCopySaga.build(article, stages)


static func compose(article: Dictionary, stages: Array = []) -> Dictionary:
	var facts := NewsCopyText.row_facts(article)
	var category_raw := str(article.get("category", ""))
	var category := category_raw.to_lower()
	var kind_raw := str(article.get("kind", ""))
	var saga := NewsCopySaga.build(article, stages)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(article.get("seed", 0))
	var parts := _dispatch(rng, category, article, facts, saga.size())
	var label := category_label(category)
	var date := NewsCopyText.clean(article.get("date", ""))
	var dateline := label
	if date != "":
		var day := FixtureCalendar.day_label(date).to_upper()
		if day != "":
			dateline = "%s · %s" % [day, label]
	var visual := NewsCopyText.clean(article.get("visual_kind", ""))
	if visual == "":
		visual = str(VISUALS.get(category, "milestone"))
	return {
		"article_id": int(article.get("id", 0)),
		"category": category_raw,
		"category_label": label,
		"kind": kind_raw,
		"date": date,
		"dateline": dateline,
		"headline": _headline(parts.get("headline", "")),
		"deck": _deck(parts.get("deck", "")),
		"body": _body(parts.get("body", [])),
		"key_facts": NewsCopyFacts.build(category, kind_raw.to_lower(), facts, saga.size()),
		"timeline": saga,
		"visual_kind": visual,
	}


static func _dispatch(rng: RandomNumberGenerator, category: String, article: Dictionary,
		facts: Dictionary, stage_count: int) -> Dictionary:
	match category:
		"transfers":
			return NewsCopyTransfer.compose(rng, article, facts, stage_count)
		"competitions":
			return NewsCopyMatch.compose(rng, article, facts)
		"managers":
			return NewsCopyManager.compose(rng, article, facts)
		"players":
			return NewsCopyPlayer.compose(rng, article, facts)
	return {"headline": UNKNOWN_HEADLINE, "deck": UNKNOWN_DECK, "body": UNKNOWN_BODY.duplicate()}


static func _headline(value: Variant) -> String:
	var text := NewsCopyText.tidy(NewsCopyText.clean(value).to_upper()).trim_suffix(".")
	if text == "":
		return NewsCopyText.GENERIC_HEADLINE
	return text


static func _deck(value: Variant) -> String:
	var text := NewsCopyText.tidy(NewsCopyText.clean(value))
	if text == "":
		return NewsCopyText.GENERIC_DECK
	if not text.ends_with("."):
		text += "."
	if text.length() > NewsCopyText.MAX_DECK:
		return NewsCopyText.GENERIC_DECK
	return text


static func _body(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for item in raw:
			var text := NewsCopyText.tidy(NewsCopyText.clean(item))
			if text == "":
				continue
			if not text.ends_with("."):
				text += "."
			out.append(text)
	var index := 0
	while out.size() < 3:
		out.append(PAD_PARAS[index % PAD_PARAS.size()])
		index += 1
	if out.size() > 5:
		out = out.slice(0, 5)
	var words := 0
	for para in out:
		words += _words(str(para))
	var pad := 0
	while words < 60 and pad < PAD_PARAS.size():
		if out.size() < 5:
			out.append(PAD_PARAS[pad])
		else:
			out[out.size() - 1] = str(out[out.size() - 1]) + " " + PAD_PARAS[pad]
		words += _words(PAD_PARAS[pad])
		pad += 1
	return out


static func _words(text: String) -> int:
	return text.split(" ", false).size()
