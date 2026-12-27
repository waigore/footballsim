class_name TestCustomClubFixture
extends RefCounted


static func use_dir(folder: String) -> void:
	LeagueSave.dir = folder


static func reset_dir() -> void:
	LeagueSave.dir = LeagueSave.DEFAULT_DIR


static func save_dir() -> String:
	return LeagueSave.dir


static func default_save_dir() -> String:
	return LeagueSave.DEFAULT_DIR


static func rules() -> Dictionary:
	return LeagueRules.defaults()


static func create(name: String, seed_value: int, comps: Array) -> LeagueSave:
	var made := LeagueSaveBoot.create(name, rules(), seed_value, comps)
	LeagueSave.current = made
	return made


static func adopt(save: LeagueSave) -> void:
	LeagueSave.current = save


static func reopen(path: String) -> LeagueSave:
	LeagueSave.close()
	return LeagueSaveBoot.open(path)


static func close() -> void:
	LeagueSave.close()


static func close_current() -> void:
	LeagueSave.close()


static func invalidate_repository() -> void:
	PLRepository.shared().invalidate()


static func stubbornness_bar(profile: Dictionary) -> float:
	return LineupPick.stubbornness_bar(profile)


static func last_error() -> String:
	return LeagueSave.last_error


static func blank(path: String = "", meta: Dictionary = {}) -> LeagueSave:
	var held := LeagueSave.new()
	held.path = path
	held.meta = meta
	return held


static func bootstrap(save: LeagueSave) -> bool:
	return bool(MarketFinance.bootstrap(save).get("ok", false))


static func finance(club_id: String) -> Dictionary:
	return MarketFinance.club(club_id)


static func club(club_id: String) -> Dictionary:
	return PLRepository.shared().club(club_id)


static func league_screen(parent: Node) -> Control:
	var screen := LeagueScreen.new()
	parent.add_child(screen)
	return screen
