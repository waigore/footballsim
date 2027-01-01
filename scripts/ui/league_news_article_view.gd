class_name LeagueNewsArticleView
extends RefCounted


const RELATED_CAP := 5


static func build(screen: Object, state: Object, season: Object = null) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var ui := state as LeagueUiState
	var data: Dictionary = NewsQuery.article(save, int(ui.news_article_id))
	var article: Dictionary = data.get("article", {})
	var touch := bool(screen.get("touch")) if screen != null else false
	if save != null:
		ui.news_unread = NewsQuery.unread_followed_count(save)
	if screen != null:
		LeagueNewsFilters.apply(screen)
	if article.is_empty():
		return {"missing": true, "article": {}, "copy": {}, "entities": [], "saga": [],
			"related": [], "actions": [], "touch": touch, "date": "", "caption": ""}
	var copy: Dictionary = NewsCopy.compose(article, data.get("saga", []))
	var entities: Array = data.get("entities", [])
	var related: Array = []
	for raw in data.get("related", []):
		if related.size() >= RELATED_CAP:
			break
		var row: Dictionary = raw
		related.append({"article": row, "copy": NewsCopy.compose(row),
			"facts": NewsCopyText.row_facts(row),
			"unread": int(row.get("viewed", 0)) == 0})
	var day := str(article.get("date", ""))
	var label := NewsCopy.category_label(str(article.get("category", "")))
	var caption := "%s · %s" % [label, FixtureCalendar.day_label(day)] if label != "" else day
	return {"missing": false, "article": article, "copy": copy, "entities": entities,
		"saga": data.get("saga", []), "related": related,
		"actions": _actions(article, entities), "touch": touch, "date": day,
		"caption": caption, "category_label": label}


static func _actions(article: Dictionary, entities: Array) -> Array:
	var facts: Dictionary = NewsCopyText.row_facts(article)
	var out: Array = []
	var war_id := str(facts.get("war_id", ""))
	var deal_id := str(facts.get("deal_id", ""))
	var fixture_id := str(facts.get("fixture_id", ""))
	if war_id != "":
		out.append({"label": "TRANSFER NEGOTIATIONS", "id": "war:" + war_id})
	if deal_id != "":
		out.append({"label": "DEAL", "id": "deal:" + deal_id})
	if fixture_id != "":
		out.append({"label": "MATCH REPORT", "id": "match:" + fixture_id})
	var club_id := str(facts.get("club_id", ""))
	if club_id == "":
		club_id = _entity(entities, "club")
	var player_id := str(facts.get("player_id", ""))
	if player_id == "":
		player_id = _entity(entities, "player")
	var competition_id := str(facts.get("competition_id", ""))
	if competition_id == "":
		competition_id = _entity(entities, "competition")
	if club_id != "":
		out.append({"label": "CLUB", "id": "club:" + club_id})
	if player_id != "":
		out.append({"label": "PLAYER", "id": "player:" + player_id})
	if competition_id != "":
		out.append({"label": "COMPETITION", "id": "comp:" + competition_id})
	return out


static func _entity(entities: Array, kind: String) -> String:
	for raw in entities:
		var row: Dictionary = raw
		if str(row.get("entity_kind", "")) == kind:
			return str(row.get("entity_id", ""))
	return ""
