class_name LeagueSplits
extends RefCounted


static func maybe_apply(season: LeagueSeason) -> bool:
	var spl := ScottishSplit.maybe_apply(season)
	var gsl := GreekSplit.maybe_apply(season)
	var cz1 := CzechSplit.maybe_apply(season)
	var abl := AustrianSplit.maybe_apply(season)
	var kl1 := KoreanSplit.maybe_apply(season)
	var finals := LeagueFinalsSeries.maybe_apply(season)
	return spl or gsl or cz1 or abl or kl1 or finals


static func maybe_apply_for(season: LeagueSeason, competition_id: String) -> bool:
	if competition_id == ScottishSplit.SPL:
		return ScottishSplit.maybe_apply(season)
	if competition_id == GreekSplit.GSL:
		return GreekSplit.maybe_apply(season)
	if competition_id == CzechSplit.CZ1:
		return CzechSplit.maybe_apply(season)
	if competition_id == AustrianSplit.ABL:
		return AustrianSplit.maybe_apply(season)
	if competition_id == KoreanSplit.KL1:
		return KoreanSplit.maybe_apply(season)
	return LeagueFinalsSeries.maybe_install(season, competition_id)


static func settle(season: LeagueSeason) -> bool:
	var spl := ScottishSplit.settle(season)
	var gsl := GreekSplit.settle(season)
	var cz1 := CzechSplit.settle(season)
	var abl := AustrianSplit.settle(season)
	var kl1 := KoreanSplit.settle(season)
	return spl or gsl or cz1 or abl or kl1


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func clear(season: LeagueSeason) -> void:
	ScottishSplit.clear(season)
	GreekSplit.clear(season)
	CzechSplit.clear(season)
	AustrianSplit.clear(season)
	KoreanSplit.clear(season)
