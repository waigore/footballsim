class_name LeagueNewsHubView
extends RefCounted


const CATEGORY_IDS := ["", "transfers", "competitions", "managers", "players"]
const PICKER_LIMIT := 30
const NO_FOLLOWED := "NO FOLLOWED TEAMS · FOLLOW CLUBS OR PLAYERS TO SEE THEIR NEWS"
const NO_FILTER_MATCH := "NO STORIES MATCH THESE FILTERS"
const NO_FOLLOW_STORIES := "NO STORIES FOR YOUR TEAMS YET · ADVANCE A DAY"
const NO_STORIES := "NO STORIES YET · ADVANCE A DAY"


static func build(screen: Object, _state: Variant = null, _season: Variant = null) -> Dictionary:
	var touch := bool(screen.touch)
	var state: LeagueUiState = screen.state
	var raw: Variant = screen.season
	var season: LeagueSeason = raw if raw is LeagueSeason else null
	var save: LeagueSave = season.save if season != null else null
	var filter := LeagueNewsFilters.filter_of(state)
	var data := NewsQuery.front_page(save, filter)
	var unread := int(data.get("unread", 0))
	state.news_unread = unread
	var date := str(save.current_date()) if save != null else ""
	var day_label := FixtureCalendar.day_label(date).to_upper()
	var rows: Array = data.get("rows", []) as Array
	var hero := _decorate(data.get("hero", {}) as Dictionary)
	var top: Array = []
	for row in data.get("top", []) as Array:
		top.append(_decorate(row as Dictionary))
	var latest: Array = []
	for row in data.get("latest", []) as Array:
		latest.append(_latest_entry(row as Dictionary))
	var lens := str(filter.get("lens", "world"))
	var category := str(filter.get("category", ""))
	var competition_id := str(filter.get("competition_id", ""))
	var club_id := str(filter.get("club_id", ""))
	var player_id := str(filter.get("player_id", ""))
	var pick := str(filter.get("pick", ""))
	var query := str(filter.get("query", ""))
	var follows := bool(data.get("follows", false))
	var caption := "%s · %d STORIES" % [day_label, rows.size()]
	if unread > 0:
		caption += " · %d NEW" % unread
	var options: Array = []
	if pick != "":
		options = _picker_options(pick, query)
	return {
		"touch": touch,
		"date": date,
		"day_label": day_label,
		"caption": caption,
		"count": rows.size(),
		"unread": unread,
		"has_follows": follows,
		"follows": follows,
		"lens": lens,
		"category": category,
		"competition_id": competition_id,
		"club_id": club_id,
		"player_id": player_id,
		"competition_label": _competition_label(competition_id),
		"club_label": _club_label(club_id),
		"player_label": _player_label(player_id),
		"pick": pick,
		"query": query,
		"hero": hero,
		"top": top,
		"latest": latest,
		"empty": _empty(lens, category, competition_id, club_id, player_id, follows,
			rows.size()),
		"picker_options": options,
	}


static func _decorate(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	var copy := NewsCopy.compose(row)
	copy["article_id"] = int(row.get("id", 0))
	return {
		"id": int(row.get("id", 0)),
		"article": row,
		"facts": row.get("facts", {}) as Dictionary,
		"copy": copy,
		"unread": int(row.get("viewed", 1)) == 0,
	}


static func _latest_entry(row: Dictionary) -> Dictionary:
	var copy := NewsCopy.compose(row)
	var date := str(row.get("date", ""))
	return {
		"id": int(row.get("id", 0)),
		"headline": str(copy.get("headline", "")),
		"category_label": str(copy.get("category_label", "")),
		"date_label": FixtureCalendar.day_label(date),
		"viewed": int(row.get("viewed", 1)),
	}


static func _empty(lens: String, category: String, competition_id: String, club_id: String,
		player_id: String, follows: bool, count: int) -> Dictionary:
	if count > 0:
		return {}
	if lens == "following" and not follows:
		return {"text": NO_FOLLOWED, "button_label": "TEAMS OF INTEREST",
			"button_id": "nav:interest"}
	var filtered := category != "" or competition_id != "" or club_id != "" or player_id != ""
	if filtered:
		return {"text": NO_FILTER_MATCH, "button_label": "CLEAR FILTERS",
			"button_id": "news:clear"}
	if lens == "following":
		return {"text": NO_FOLLOW_STORIES, "button_label": "", "button_id": ""}
	return {"text": NO_STORIES, "button_label": "", "button_id": ""}


static func _picker_options(pick: String, query: String) -> Array:
	if pick == "competition":
		return _competition_options(query)
	if pick == "club":
		return _club_options(query)
	return []


static func _competition_options(query: String) -> Array:
	var needle := EntitySearch.fold(query.strip_edges())
	var out: Array = []
	for row in ActiveCompetitions.active():
		var entry: Dictionary = row as Dictionary
		var id := str(entry.get("id", ""))
		if id == "":
			continue
		var named := str(entry.get("name", id))
		var label := PLRepository.shared().competition_name(id)
		if needle != "" and not _matches([label, named, id], needle):
			continue
		out.append({"id": id, "label": label, "sort": named})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("sort", "")) < str(b.get("sort", "")))
	if out.size() > PICKER_LIMIT:
		out = out.slice(0, PICKER_LIMIT)
	for entry in out:
		(entry as Dictionary).erase("sort")
	return out


static func _club_options(query: String) -> Array:
	var out: Array = []
	for hit in NewsQuery.picker_clubs(query.strip_edges(), PICKER_LIMIT):
		var club := hit as Dictionary
		out.append({"id": str(club.get("id", "")),
			"label": "%s (%s)" % [str(club.get("name", "")), str(club.get("abbr", ""))]})
	return out


static func _matches(haystacks: Array, needle: String) -> bool:
	for text in haystacks:
		if EntitySearch.fold(str(text)).contains(needle):
			return true
	return false


static func _competition_label(competition_id: String) -> String:
	if competition_id == "":
		return ""
	return PLRepository.shared().competition_name(competition_id)


static func _club_label(club_id: String) -> String:
	if club_id == "":
		return ""
	return PLRepository.shared().club_abbr(club_id)


static func _player_label(player_id: String) -> String:
	if player_id == "":
		return ""
	return PLRepository.shared().player_name(player_id)
