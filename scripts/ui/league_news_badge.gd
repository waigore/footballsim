class_name LeagueNewsBadge
extends RefCounted


const CAP := 99


static func sync(screen: Object) -> void:
	var save: LeagueSave = null
	if screen.season != null:
		save = screen.season.save
	screen.state.news_unread = NewsQuery.unread_followed_count(save) if save != null else 0
	apply(screen)


static func apply(screen: Object) -> void:
	var panel: Variant = screen.get("panel")
	if panel != null:
		panel.news_unread = int(screen.state.news_unread)
	if screen.get("overlay") != null:
		screen.overlay.queue_redraw()


static func text(count: int) -> String:
	if count <= 0:
		return ""
	if count > CAP:
		return "99+"
	return str(count)
