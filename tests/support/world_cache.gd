class_name TestWorldCache
extends RefCounted


static var _shared_n := 0


static func open(name: String, calendar_mode: String, advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "", placements: Array = [], afc: bool = false,
		custom_competitions: Array = [], world: bool = false) -> LeagueSeason:
	var stem := _cache_stem(calendar_mode, seed, competitions, cups, cup_countries, uefa,
		conmebol, season_start, placements, afc, custom_competitions, world)
	var cached := TestSharedCache.cached(stem)
	if not cached.is_empty():
		return _adopt(cached, name)
	var boot: Script = load("res://scripts/sim/league/league_season_boot.gd")
	if boot == null:
		return null
	var built: Variant = null
	if world:
		var job: Variant = boot.begin_create(name, calendar_mode, advance_mode, seed,
			competitions, cups, cup_countries, uefa, conmebol, season_start, placements,
			afc, custom_competitions, true)
		built = job.run_to_end()
		if bool(job.failed):
			LeagueSave.last_error = str(job.error)
			built = null
	else:
		built = boot.create(name, calendar_mode, advance_mode, seed, competitions,
			cups, cup_countries, uefa, conmebol, season_start, placements, afc, custom_competitions)
	if built == null:
		return null
	built.save.ensure_open()
	PLDatabase.close()
	TestSharedCache.keep(stem, FileAccess.get_file_as_bytes(built.save.path))
	built.save.ensure_open()
	return built as LeagueSeason


static func _cache_stem(calendar_mode: String, seed: int, competitions: Array, cups: bool,
		cup_countries: Array, uefa: bool, conmebol: bool, season_start: String,
		placements: Array, afc: bool, custom_competitions: Array, world: bool) -> String:
	var spec := var_to_str([calendar_mode, seed, competitions, cups, cup_countries, uefa,
		conmebol, season_start, placements, afc, custom_competitions, world])
	return "season_%d_%d" % [seed, absi(spec.hash())]


static func _adopt(bytes: PackedByteArray, name: String) -> LeagueSeason:
	if bytes.is_empty():
		return null
	_shared_n += 1
	var slug := "shared_%d_%d" % [OS.get_process_id(), _shared_n]
	var dir := LeagueSave.dir
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var out := FileAccess.open(dir.path_join(slug + LeagueSave.EXT), FileAccess.WRITE)
	if out == null:
		return null
	out.store_buffer(bytes)
	out.close()
	LeagueSeasonCore.active = null
	PLDatabase.close()
	var season := LeagueSeason.open(slug)
	if season != null:
		var wanted := name.strip_edges() if name.strip_edges() != "" else "New League"
		if str(season.save.meta.get("name", "")) != wanted:
			season.save.put_meta("name", wanted)
	return season
