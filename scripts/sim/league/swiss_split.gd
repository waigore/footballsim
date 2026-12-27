class_name SwissSplit
extends RefCounted


const SSL := "SSL"
const SCL := "SCL"
const AFTER := 33
const HALF := 6
const ROUNDS := 5
const PRE := 198


static func locked(save: LeagueSave, cid: String) -> Dictionary:
	return TwoBandSplit.locked(save, SSL)


static func clear(season: LeagueSeason) -> void:
	TwoBandSplit.clear(season, SSL)


static func settle(season: LeagueSeason) -> bool:
	return TwoBandSplit.settle(season, SSL)


static func maybe_apply(season: LeagueSeason) -> bool:
	return TwoBandSplit.maybe_apply(season, SSL)
