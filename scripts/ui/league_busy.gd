class_name LeagueBusy
extends RefCounted


const CREATE := "create"
const CONTINUE := "continue"
const BACK := "back"


static func gated(id: String) -> bool:
	return id == CREATE or id == CONTINUE or id == BACK


static func busy(screen: LeagueScreen) -> bool:
	if screen == null:
		return false
	return screen.get("busy") == true


static func claim(screen: LeagueScreen, id: String) -> bool:
	if screen == null or not gated(id) or busy(screen):
		return false
	screen.set("busy", true)
	screen.set("busy_door", id)
	screen.set("busy_work", Callable())
	return true


static func release(screen: LeagueScreen) -> void:
	if not busy(screen):
		return
	var was := str(screen.get("busy_door"))
	screen.set("busy", false)
	screen.set("busy_door", "")
	screen.set("busy_work", Callable())
	if was != "":
		screen.refresh()


static func loading(id: String) -> String:
	match id:
		CREATE:
			return "◌ CREATING"
		CONTINUE:
			return "◌ CONTINUING"
	return "◌ WAITING"


static func mark(screen: LeagueScreen, items: Array) -> void:
	if screen == null or not busy(screen):
		return
	var work = screen.get("busy_work")
	if not (work is Callable) or (work as Callable).is_null():
		return
	var door := str(screen.get("busy_door"))
	if door == "":
		return
	var text := loading(door)
	for item in items:
		if str(item.get("id", "")) != door:
			continue
		item["label"] = text
		item["disabled"] = true


static func next(screen: LeagueScreen, id: String, work: Callable) -> bool:
	if not claim(screen, id):
		return false
	screen.set("busy_work", work)
	screen.refresh()
	return true


static func hold(screen: LeagueScreen, id: String, work: Callable) -> bool:
	if not claim(screen, id):
		return false
	work.call()
	release(screen)
	return true


static func tick(screen: LeagueScreen) -> void:
	if not busy(screen):
		return
	var work = screen.get("busy_work")
	if not (work is Callable) or (work as Callable).is_null():
		return
	screen.set("busy_work", Callable())
	(work as Callable).call()
	release(screen)
