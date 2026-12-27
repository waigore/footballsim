class_name TestLeagueSurfaceCreateRig
extends RefCounted


const SEED := 411
const PRISTINE := "_pristine.sqlite"

var host: Node
var save_dir := ""
var cache_dir := ""
var slug := ""
var season: Variant = null
var opened: Array = []
var screen: Variant = null


func _init(owner: Node, saves: String, cache: String) -> void:
	host = owner
	save_dir = saves
	cache_dir = cache


func boot() -> bool:
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built = TestLeagueSeasonHelpers.create("Doors Season", "generated", "", SEED)
	if built == null:
		return false
	slug = built.save.slug
	TestSeasonMint.snapshot(built, save_dir, PRISTINE)
	built.close()
	screen = LeagueScreen.new()
	host.add_child(screen)
	return true


func begin() -> bool:
	season = TestSeasonMint.restore(save_dir, slug, PRISTINE, season)
	if season == null:
		return false
	opened.append(season)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.nav.clear()
	screen.busy = false
	screen.busy_door = ""
	screen.busy_work = Callable()
	screen.visible = true
	screen.refresh()
	return true


func cleanup_each() -> void:
	if screen != null:
		screen.season = null
		screen.busy = false
		screen.busy_work = Callable()
	if season != null:
		season.close()
		season = null
	TestScratch.save_dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.close()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func cleanup_all() -> void:
	for open_season in opened:
		open_season.close()
	opened.clear()
	if screen != null:
		screen.queue_free()
		screen = null
	if season != null:
		season.close()
		season = null
	TestLeagueSeasonHelpers.clear_active()
	clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func clean() -> void:
	for folder in [save_dir, cache_dir]:
		TestScratch.clear(folder)


func legacy_named(name: String) -> String:
	var copied: String = str(season.save.write_copy("Legacy Copy"))
	if copied == "":
		return ""
	var stale := LeagueSaveBoot.open(copied)
	if stale == null:
		return ""
	stale.put_meta("name", name)
	LeagueSaveBoot.close()
	if not season.save.ensure_open():
		return ""
	return copied


func catalog_size() -> int:
	return LeagueSaveCatalog.list().size()


func catalog_has(name: String, target: String) -> bool:
	return LeagueSaveCatalog.find_by_name(name).has(target)


func catalog_count(name: String) -> int:
	return LeagueSaveCatalog.find_by_name(name).size()


func open_wizard(name: String) -> void:
	screen.season = null
	screen.pages.open_wizard()
	screen.state.wizard["name"] = name
	screen.refresh()


func press_create() -> void:
	LeagueDoors.press(screen, "create")


func overwrite_open() -> bool:
	return bool(screen.overwrite.is_open())


func busy() -> bool:
	return bool(screen.busy)


func mode() -> String:
	return str(screen.mode)


func mode_wizard() -> String:
	return str(LeagueScreen.MODE_WIZARD)


func mode_hub() -> String:
	return str(LeagueScreen.MODE_HUB)


func click(id: String) -> void:
	screen.click(id)


func resolve_busy() -> void:
	LeagueBusy.run_to_end(screen)


func track_screen_season() -> void:
	opened.append(screen.season)
