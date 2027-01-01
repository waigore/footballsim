class_name LeagueNewsDoors
extends RefCounted


static var ROUTES := {
	"news:lens:": func(screen: Object, rest: String) -> bool:
		return _lens(screen, rest),
	"news:cat:": func(screen: Object, rest: String) -> bool:
		return _category(screen, rest),
	"news:pick:item:": func(screen: Object, rest: String) -> bool:
		return _pick_item(screen, rest),
	"news:pick:all": func(screen: Object, _rest: String) -> bool:
		return _pick_all(screen),
	"news:pick:close": func(screen: Object, _rest: String) -> bool:
		return _pick_close(screen),
	"news:pick:": func(screen: Object, rest: String) -> bool:
		return _toggle_pick(screen, rest),
	"news:clear:player": func(screen: Object, _rest: String) -> bool:
		return _clear_player(screen),
	"news:clear": func(screen: Object, _rest: String) -> bool:
		return _clear(screen),
	"news:open-hub:": func(screen: Object, rest: String) -> bool:
		return _open_hub_tail(screen, rest),
	"news:open-hub": func(screen: Object, _rest: String) -> bool:
		return open_hub(screen, {}),
	"news:open:": func(screen: Object, rest: String) -> bool:
		return open_article(screen, rest),
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func open_hub(screen: Object, filter: Dictionary = {}) -> bool:
	LeagueNewsFilters.reset(screen.state)
	if not filter.is_empty():
		LeagueNewsFilters.merge(screen.state, filter)
	screen.state.news_article_id = 0
	LeagueDoors.go(screen, LeagueScreen.MODE_NEWS_HUB)
	screen.refresh()
	return true


static func open_article(screen: Object, rest: String) -> bool:
	var article_id := int(rest)
	if article_id <= 0:
		return false
	screen.state.news_article_id = article_id
	var save: LeagueSave = _save(screen)
	if save != null:
		NewsQuery.mark_viewed(save, article_id)
	LeagueNewsFilters.sync(screen)
	LeagueDoors.go(screen, LeagueScreen.MODE_NEWS_ARTICLE)
	screen.refresh()
	return true


static func leave_to_wiki(screen: Object) -> void:
	if (screen.state.news_return as Dictionary).is_empty():
		return
	screen.wiki_return_requested.emit()


static func _save(screen: Object) -> LeagueSave:
	if screen.season != null and screen.season.save != null:
		return screen.season.save
	return LeagueSave.current


static func _filter(screen: Object) -> Dictionary:
	return (screen.state.news_filter as Dictionary).duplicate(true)


static func _store(screen: Object, filter: Dictionary, changed: bool) -> bool:
	if not changed:
		return false
	screen.state.news_filter = filter
	screen.refresh()
	return true


static func _lens(screen: Object, rest: String) -> bool:
	var filter := _filter(screen)
	var value := "following" if rest == "following" else "world"
	if str(filter.get("lens", "")) == value:
		return false
	filter["lens"] = value
	return _store(screen, filter, true)


static func _category(screen: Object, rest: String) -> bool:
	var filter := _filter(screen)
	var value: String = rest if LeagueNewsFilters.CATEGORIES.has(rest) else "all"
	if value == "all":
		value = ""
	if str(filter.get("category", "")) == value:
		return false
	filter["category"] = value
	filter["pick"] = ""
	filter["query"] = ""
	return _store(screen, filter, true)


static func _toggle_pick(screen: Object, rest: String) -> bool:
	if rest != "competition" and rest != "club":
		return false
	var filter := _filter(screen)
	var pick := str(filter.get("pick", ""))
	filter["pick"] = "" if pick == rest else rest
	filter["query"] = ""
	return _store(screen, filter, true)


static func _pick_all(screen: Object) -> bool:
	var filter := _filter(screen)
	var pick := str(filter.get("pick", ""))
	var changed := false
	if pick == "competition" and str(filter.get("competition_id", "")) != "":
		filter["competition_id"] = ""
		changed = true
	elif pick == "club" and str(filter.get("club_id", "")) != "":
		filter["club_id"] = ""
		changed = true
	if pick != "" or str(filter.get("query", "")) != "":
		filter["pick"] = ""
		filter["query"] = ""
		changed = true
	return _store(screen, filter, changed)


static func _pick_item(screen: Object, rest: String) -> bool:
	var pick := str((screen.state.news_filter as Dictionary).get("pick", ""))
	if (pick != "competition" and pick != "club") or rest == "":
		return false
	var filter := _filter(screen)
	filter[pick + "_id"] = rest
	filter["pick"] = ""
	filter["query"] = ""
	return _store(screen, filter, true)


static func _pick_close(screen: Object) -> bool:
	var filter := _filter(screen)
	var pick := str(filter.get("pick", ""))
	if pick == "" and str(filter.get("query", "")) == "":
		return false
	filter["pick"] = ""
	filter["query"] = ""
	return _store(screen, filter, true)


static func _clear_player(screen: Object) -> bool:
	var filter := _filter(screen)
	if str(filter.get("player_id", "")) == "":
		return false
	filter["player_id"] = ""
	return _store(screen, filter, true)


static func _clear(screen: Object) -> bool:
	var filter := _filter(screen)
	var changed := false
	for key in ["competition_id", "club_id", "player_id", "pick", "query"]:
		if str(filter.get(key, "")) != "":
			filter[key] = ""
			changed = true
	return _store(screen, filter, changed)


static func _open_hub_tail(screen: Object, rest: String) -> bool:
	var filter: Dictionary = {}
	if rest == "following":
		filter["lens"] = "following"
	elif rest == "transfers":
		filter["category"] = "transfers"
	elif rest.begins_with("club:"):
		filter["club_id"] = rest.substr(5)
	elif rest.begins_with("player:"):
		filter["player_id"] = rest.substr(7)
	elif rest.begins_with("competition:"):
		filter["competition_id"] = rest.substr(12)
	return open_hub(screen, filter)
