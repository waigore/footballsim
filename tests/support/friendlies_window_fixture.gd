class_name FriendliesWindowFixture
extends RefCounted


static func bind(save_dir: String, cache_dir: String) -> void:
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()


static func unbind() -> void:
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()


static func reset_database() -> void:
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()


static func cup_countries() -> Array:
	return LeagueCup.countries()


static func begin_epoch(name: String, mode: String, wanted: Array, cups: bool,
		countries: Array, uefa: bool, conmebol: bool, afc: bool, epoch: String,
		seed: int):
	return LeagueSeasonBoot.begin_create(name, mode, "", seed, wanted, cups, countries, uefa,
		conmebol, epoch, [], afc)


static func add_days(date: String, days: int) -> String:
	return FixtureCalendar.add_days(date, days)


static func windows(season) -> Dictionary:
	return FriendliesWindows.windows(season)


static func one_off_id(cycle: String) -> String:
	return FriendliesWindows.one_off_id(cycle)
