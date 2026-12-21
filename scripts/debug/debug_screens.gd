class_name DebugScreens
extends RefCounted


static func current(game: Node) -> String:
	if game == null:
		return ""
	if game.get("prematch") != null and game.prematch.is_open():
		return "prematch"
	if game.get("wiki_host") != null and game.wiki_host.is_open():
		return "wiki"
	var menus = game.get("menus")
	if menus != null:
		if menus.league_active() or menus.league_holding():
			return "league:%s" % str(menus.league.screen.mode)
		if menus.shell != null and menus.shell.active():
			return "shell:%s" % str(menus.shell.screen)
	if game.get("select_open") == true:
		return "fixture_select"
	return "match"


static func target_at(game: Node, p: Vector2) -> String:
	var where := current(game)
	if where == "prematch":
		var id: String = game.prematch.screen.button_at(p / maxf(float(game.chrome_scale), 0.001))
		if id != "":
			return "prematch:%s" % id
	if where == "match" and game.get("view") != null and game.get("hud") != null:
		var door: String = game.view.button_at(p)
		if door != "":
			return "hud:%s" % door
		if game.get("engine") != null:
			var picked: int = game.view.pick(p)
			if picked >= 0:
				return "player:%d" % picked
		return "pitch"
	var hit := DebugUiTree.hit(game.get_tree().root if game.is_inside_tree() else game, p)
	if hit == null:
		return "(%d,%d)" % [int(p.x), int(p.y)]
	return DebugUiTree.describe(hit)
