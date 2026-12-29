class_name LeagueMarketNotice
extends RefCounted


static func current(screen: Object, day: String) -> String:
	if screen == null:
		return ""
	var state: Variant = screen.get("state")
	if state == null or not (state is Object):
		return ""
	if (state as Object).has_method("market_notice_for"):
		return str((state as Object).call("market_notice_for", day))
	return ""


static func record(screen: Object, text: String, day: String) -> void:
	if screen == null:
		return
	var state: Variant = screen.get("state")
	if state == null or not (state is Object):
		return
	if (state as Object).has_method("set_market_notice"):
		(state as Object).call("set_market_notice", text, day)


static func clear(screen: Object) -> void:
	record(screen, "", "")
