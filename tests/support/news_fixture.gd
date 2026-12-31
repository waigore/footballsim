class_name TestNewsFixture
extends RefCounted


const SEED := 7452


static func build(save_dir: String, cache_dir: String, stem: String) -> bool:
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	return TestSeasonMint._build_pristine(stem, SEED, ["PL"], save_dir)


static func snapshot(season: Variant, save_dir: String, name: String) -> void:
	TestSeasonMint.snapshot(season, save_dir, name)


static func restore(save_dir: String, target: String, name: String):
	return TestSeasonMint.restore(save_dir, target, name)
