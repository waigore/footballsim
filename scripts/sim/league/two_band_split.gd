class_name TwoBandSplit
extends RefCounted


const AFTER := 33
const HALF := 6
const ROUNDS := 5
const PRE := 198
const CONFIG := {
	"KL1": {"meta": "kl1_split_lock", "prefix": "kl1-sp", "fallback": "2026-10-24"},
	"SSL": {"meta": "ssl_split_lock", "prefix": "ssl-sp", "fallback": "2027-04-25"},
	"SPL": {"meta": "spl_split_lock", "prefix": "spl-sp", "fallback": "2027-01-01"},
}


static func locked(save: LeagueSave, competition_id: String) -> Dictionary:
	return SplitLock.locked(save, str(CONFIG[competition_id]["meta"]), competition_id,
		competition_id)


static func clear(season: LeagueSeason, competition_id: String) -> void:
	SplitLock.clear(season, str(CONFIG[competition_id]["meta"]))


static func settle(season: LeagueSeason, competition_id: String) -> bool:
	return SplitLock.settle(season, str(CONFIG[competition_id]["meta"]))


static func maybe_apply(season: LeagueSeason, competition_id: String) -> bool:
	var cfg: Dictionary = CONFIG[competition_id]
	var spec := {"meta": str(cfg["meta"]), "competition_id": competition_id, "after": AFTER,
		"pre": PRE, "clubs": 12, "prefix": str(cfg["prefix"])}
	return SplitLock.apply_bands(season, spec, {"top": HALF, "bottom": HALF}, 1,
		str(cfg["fallback"]))
