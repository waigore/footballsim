class_name WikiLinkDoors
extends RefCounted


static var picked := ""
static var notice := ""


static func press(screen: Object, rest: String) -> bool:
	var parts := rest.split(":", true, 1)
	if parts.size() < 2:
		return false
	if not act(str(parts[0]), str(parts[1]), WikiDoors.today()):
		return false
	if screen != null:
		screen.state.changed.emit("page")
	return true


static func act(verb: String, tail: String, date: String) -> bool:
	notice = ""
	match verb:
		"pick":
			picked = tail
			return true
		"forge":
			return forge(tail, date)
		"fo":
			var link := ClubLinks.read(tail)
			return _report(ClubLinks.edit(tail,
				{"first_option": 0 if int(link.get("first_option", 0)) != 0 else 1}))
		"loans":
			return _report(ClubLinks.edit(tail, {"max_pair_loans": next_loans(ClubLinks.read(tail))}))
		"end":
			return _report(ClubLinks.end(tail, date))
	return false


static func forge(tail: String, date: String) -> bool:
	var parts := tail.split(":", true, 1)
	if parts.size() < 2 or picked == "":
		return false
	var out := ClubLinks.forge(picked, str(parts[1]), str(parts[0]), {}, date, "god")
	if bool(out.get("ok", false)):
		picked = ""
	return _report(out)


static func next_loans(link: Dictionary) -> int:
	var loans := int(link.get("max_pair_loans", 0)) + 1
	return 0 if loans > ClubLinks.ceiling() else loans


static func reset() -> void:
	picked = ""
	notice = ""


static func _report(out: Dictionary) -> bool:
	if not bool(out.get("ok", false)):
		notice = str(out.get("detail", "")).to_upper()
	return true
