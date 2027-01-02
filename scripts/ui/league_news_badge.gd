class_name LeagueNewsBadge
extends RefCounted


static func sync(screen: Object) -> void:
	var count := 0
	var raw: Variant = screen.season
	var season: LeagueSeason = raw if raw is LeagueSeason else null
	var save: LeagueSave = season.save if season != null else null
	if save != null and save.ensure_open():
		count = NewsQuery.unread_followed_count(save)
	screen.state.news_unread = count
	apply(screen)


static func apply(screen: Object) -> void:
	var panel = screen.get("panel")
	if panel != null:
		panel.news_unread = int(screen.state.news_unread)
