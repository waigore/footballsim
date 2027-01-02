class_name LeagueNewsDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"news:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:cat:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:clear": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:clear:player": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:lens:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:open:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:pick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:pick:all": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:pick:close": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"news:pick:item:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static var ROUTES := {
	"news:lens:": func(screen: Object, rest: String) -> bool: return _lens(screen, rest),
	"news:cat:": func(screen: Object, rest: String) -> bool: return _category(screen, rest),
	"news:pick:all": func(screen: Object, _rest: String) -> bool: return _pick_all(screen),
	"news:pick:close": func(screen: Object, _rest: String) -> bool: return _pick_close(screen),
	"news:pick:item:": func(screen: Object, rest: String) -> bool: return _pick_item(screen, rest),
	"news:pick:": func(screen: Object, rest: String) -> bool: return _pick(screen, rest),
	"news:clear:player": func(screen: Object, _rest: String) -> bool:
		return _clear_player(screen),
	"news:clear": func(screen: Object, _rest: String) -> bool: return _clear(screen),
	"news:open:": func(screen: Object, rest: String) -> bool: return _open(screen, rest),
}


static func press(screen: Object, id: String) -> bool:
	if not id.begins_with("news:"):
		return false
	if not id.begins_with("news:open:") \
			and str(screen.mode) != LeagueScreen.MODE_NEWS_HUB:
		return false
	return DoorRoutes.press(ROUTES, screen, id)


static func open_hub(screen: Object, filter: Dictionary = {}) -> bool:
	LeagueNewsFilters.reset(screen.state)
	var saved: Dictionary = screen.state.news_filter as Dictionary
	for key in filter:
		if saved.has(key) and filter[key] != null and str(filter[key]) != "":
			saved[key] = filter[key]
	saved["pick"] = ""
	saved["query"] = ""
	LeagueDoors.go(screen, LeagueScreen.MODE_NEWS_HUB)
	screen.refresh()
	return true


static func leave_to_wiki(screen: Object) -> void:
	screen.wiki_return_requested.emit()


static func picker_open(screen: Object) -> bool:
	return str((screen.state.news_filter as Dictionary).get("pick", "")) != ""


static func close_picker(screen: Object) -> void:
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	filter["pick"] = ""
	filter["query"] = ""
	screen.refresh()


static func _lens(screen: Object, rest: String) -> bool:
	if rest != "world" and rest != "following":
		return false
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	if str(filter.get("lens", "world")) == rest:
		return false
	filter["lens"] = rest
	screen.refresh()
	return true


static func _category(screen: Object, rest: String) -> bool:
	var value: String = "" if rest == "all" else rest
	if not LeagueNewsFilters.CATEGORIES.has(value):
		return false
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	if str(filter.get("category", "")) == value:
		return false
	filter["category"] = value
	screen.refresh()
	return true


static func _pick(screen: Object, rest: String) -> bool:
	if rest != "competition" and rest != "club":
		return false
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	filter["pick"] = "" if str(filter.get("pick", "")) == rest else rest
	filter["query"] = ""
	screen.refresh()
	return true


static func _pick_all(screen: Object) -> bool:
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	var pick := str(filter.get("pick", ""))
	if pick == "competition":
		filter["competition_id"] = ""
	elif pick == "club":
		filter["club_id"] = ""
	else:
		return false
	filter["pick"] = ""
	filter["query"] = ""
	screen.refresh()
	return true


static func _pick_close(screen: Object) -> bool:
	if not picker_open(screen):
		return false
	close_picker(screen)
	return true


static func _pick_item(screen: Object, rest: String) -> bool:
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	var pick := str(filter.get("pick", ""))
	if pick == "competition":
		filter["competition_id"] = rest
	elif pick == "club":
		filter["club_id"] = rest
	else:
		return false
	filter["pick"] = ""
	filter["query"] = ""
	screen.refresh()
	return true


static func _clear(screen: Object) -> bool:
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	if not LeagueNewsFilters.has_entity(filter) and str(filter.get("pick", "")) == "" \
			and str(filter.get("query", "")) == "":
		return false
	filter["competition_id"] = ""
	filter["club_id"] = ""
	filter["player_id"] = ""
	filter["pick"] = ""
	filter["query"] = ""
	screen.refresh()
	return true


static func _clear_player(screen: Object) -> bool:
	var filter: Dictionary = LeagueNewsFilters.filter_of(screen.state)
	if str(filter.get("player_id", "")) == "":
		return false
	filter["player_id"] = ""
	screen.refresh()
	return true


static func _open(screen: Object, rest: String) -> bool:
	var id := int(rest)
	if id <= 0:
		return false
	var raw: Variant = screen.season
	var season: LeagueSeason = raw if raw is LeagueSeason else null
	var save: LeagueSave = season.save if season != null else null
	if save != null and save.ensure_open():
		NewsQuery.mark_viewed(save, id)
	screen.state.news_article_id = id
	LeagueDoors.go(screen, LeagueScreen.MODE_NEWS_ARTICLE)
	LeagueNewsBadge.sync(screen)
	screen.refresh()
	return true
