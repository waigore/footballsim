class_name LeagueNewsArticleView
extends RefCounted


const WAR_LABEL := "TRANSFER NEGOTIATIONS"
const DEAL_LABEL := "DEAL"
const FIXTURE_LABEL := "MATCH REPORT"
const CLUB_LABEL := "CLUB"
const PLAYER_LABEL := "PLAYER"
const COMPETITION_LABEL := "COMPETITION"
const TARGET_KEYS := ["war_id", "deal_id", "fixture_id", "club_id", "player_id", "competition_id"]
const TARGET_PREFIXES := ["war", "deal", "match", "club", "player", "comp"]
const TARGET_LABELS := [WAR_LABEL, DEAL_LABEL, FIXTURE_LABEL, CLUB_LABEL, PLAYER_LABEL,
	COMPETITION_LABEL]


static func build(screen: Object, _state: Variant = null, _season: Variant = null) -> Dictionary:
	var touch := bool(screen.touch)
	var state: LeagueUiState = screen.state
	var raw: Variant = screen.season
	var season: LeagueSeason = raw if raw is LeagueSeason else null
	var save: LeagueSave = season.save if season != null else null
	var data := NewsQuery.article(save, int(state.news_article_id))
	var article: Dictionary = data.get("article", {}) as Dictionary
	if article.is_empty():
		return {"touch": touch, "missing": true, "article": {}, "copy": {}, "facts": {},
			"entities": [], "saga": [], "related": [], "actions": [], "caption": "",
			"date": ""}
	var saga: Array = data.get("saga", []) as Array
	var copy := NewsCopy.compose(article, saga)
	copy["article_id"] = int(article.get("id", 0))
	var entities: Array = data.get("entities", []) as Array
	var date := str(article.get("date", ""))
	var day_label := FixtureCalendar.day_label(date).to_upper()
	var caption := "%s · %s" % [str(copy.get("category_label", "")), day_label]
	var related: Array = []
	for item in data.get("related", []) as Array:
		var row: Dictionary = item as Dictionary
		var rel_copy := NewsCopy.compose(row)
		related.append({
			"id": int(row.get("id", 0)),
			"headline": str(rel_copy.get("headline", "")),
			"date_label": FixtureCalendar.day_label(str(row.get("date", ""))),
			"viewed": int(row.get("viewed", 1)),
		})
	return {
		"touch": touch,
		"missing": false,
		"date": date,
		"caption": caption,
		"article": article,
		"copy": copy,
		"facts": article.get("facts", {}) as Dictionary,
		"entities": entities,
		"saga": saga,
		"related": related,
		"actions": _actions(article, entities),
	}


static func _actions(article: Dictionary, _entities: Array) -> Array:
	var out: Array = []
	var facts: Dictionary = article.get("facts", {}) as Dictionary
	for index in range(TARGET_KEYS.size()):
		var value := _fact_id(facts, str(TARGET_KEYS[index]))
		if value == "":
			continue
		out.append({"id": "%s:%s" % [str(TARGET_PREFIXES[index]), value],
			"label": str(TARGET_LABELS[index])})
	if not out.is_empty():
		return out
	var ref_kind := str(article.get("ref_kind", ""))
	var ref_id := str(article.get("ref_id", ""))
	if ref_id == "":
		return out
	var ref_index := ["war", "deal", "fixture", "club", "player", "competition"].find(ref_kind, 0)
	if ref_index >= 0:
		out.append({"id": "%s:%s" % [str(TARGET_PREFIXES[ref_index]), ref_id],
			"label": str(TARGET_LABELS[ref_index])})
	return out


static func _fact_id(facts: Dictionary, key: String) -> String:
	var value := str(facts.get(key, "")).strip_edges()
	if value == "0":
		return ""
	return value
