class_name LeagueNewsHubView
extends RefCounted


const CATEGORY_CHIPS := [["", "ALL"], ["transfers", "TRANSFERS"],
	["competitions", "COMPETITIONS"], ["managers", "MANAGERS"], ["players", "PLAYERS"]]
const OPTION_CAP := 30
const FOLLOWING_EMPTY := "NO FOLLOWED TEAMS · FOLLOW CLUBS OR PLAYERS TO SEE THEIR NEWS"
const FOLLOWING_NO_ROWS := "NO STORIES FOR YOUR TEAMS YET · ADVANCE A DAY"
const FILTERS_EMPTY := "NO STORIES MATCH THESE FILTERS"
const WORLD_EMPTY := "NO STORIES YET · ADVANCE A DAY"


static func build(screen: Object, state: Object, season: Object = null) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var filter: Dictionary = (state as LeagueUiState).news_filter
	var page: Dictionary = NewsQuery.front_page(save, filter)
	var hero := _entry(page.get("hero", {}))
	var top: Array = []
	for row in page.get("top", []):
		top.append(_entry(row))
	var latest: Array = []
	for row in page.get("latest", []):
		latest.append(_entry(row))
	var count: int = (0 if hero.is_empty() else 1) + top.size() + latest.size()
	var lens: String = "following" if str(filter.get("lens", "world")) == "following" else "world"
	var category := LeagueNewsFilters.category_of(filter)
	var competition_id := str(filter.get("competition_id", ""))
	var club_id := str(filter.get("club_id", ""))
	var player_id := str(filter.get("player_id", ""))
	var pick := str(filter.get("pick", ""))
	var query := str(filter.get("query", ""))
	var day := ""
	if save != null:
		day = str(save.current_date())
	var unread := int(page.get("unread", 0))
	var follows := bool(page.get("follows", false))
	if screen != null:
		(screen.get("state") as LeagueUiState).news_unread = unread
		LeagueNewsFilters.apply(screen)
	var empty: bool = count == 0
	var empty_note := ""
	var empty_button := ""
	if empty:
		if category != "" or competition_id != "" or club_id != "" or player_id != "":
			empty_note = FILTERS_EMPTY
			empty_button = "news:clear"
		elif lens == "following":
			if not follows:
				empty_note = FOLLOWING_EMPTY
				empty_button = "nav:interest"
			else:
				empty_note = FOLLOWING_NO_ROWS
		else:
			empty_note = WORLD_EMPTY
	return {
		"date": day,
		"day_label": FixtureCalendar.day_label(day),
		"caption": _caption(day, count, unread),
		"touch": bool(screen.get("touch")) if screen != null else false,
		"filter": filter.duplicate(true),
		"lens": lens,
		"category": category,
		"competition_id": competition_id,
		"club_id": club_id,
		"player_id": player_id,
		"competition_label": _competition_label(competition_id),
		"club_label": _club_label(club_id),
		"player_label": _player_label(player_id),
		"hero": hero,
		"top": top,
		"latest": latest,
		"unread": unread,
		"has_follows": follows,
		"follows": follows,
		"pick": pick,
		"query": query,
		"picker_options": _picker_options(pick, query),
		"empty": empty,
		"count": count,
		"empty_note": empty_note,
		"empty_button": empty_button,
	}


static func _entry(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	return {
		"article": row,
		"copy": NewsCopy.compose(row),
		"facts": NewsCopyText.row_facts(row),
		"unread": int(row.get("viewed", 0)) == 0,
	}


static func _caption(day: String, count: int, unread: int) -> String:
	var label := FixtureCalendar.day_label(day)
	var noun: String = "STORY" if count == 1 else "STORIES"
	var out: String = "%d %s" % [count, noun]
	if label != "":
		out = "%s · %s" % [label, out]
	if unread > 0:
		out += " · %d NEW" % unread
	return out


static func _picker_options(pick: String, query: String) -> Array:
	var out: Array = []
	if pick == "competition":
		var needle := query.to_lower()
		var rows: Array = []
		for row in ActiveCompetitions.active():
			var label := str(row.get("short_name", row.get("name", ""))).strip_edges()
			if needle != "" and not label.to_lower().contains(needle):
				continue
			rows.append({"id": str(row.get("id", "")), "label": label})
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return str(a.get("label", "")) < str(b.get("label", "")))
		for row in rows:
			if out.size() >= OPTION_CAP:
				break
			out.append(row)
	elif pick == "club":
		for row in EntitySearch.clubs(query, [], OPTION_CAP):
			var abbr := str(row.get("abbr", ""))
			var name := str(row.get("name", ""))
			out.append({"id": str(row.get("id", "")),
				"label": ("%s · %s" % [abbr, name]) if abbr != "" else name})
	return out


static func _competition_label(id: String) -> String:
	if id == "":
		return ""
	var row: Dictionary = PLRepository.shared().competition(id)
	return str(row.get("short_name", row.get("name", id)))


static func _club_label(id: String) -> String:
	if id == "":
		return ""
	var abbr: String = str(PLRepository.shared().club_abbr(id))
	return abbr if abbr != "" else id


static func _player_label(id: String) -> String:
	if id == "":
		return ""
	return LeagueMarketView.player_name(id)
