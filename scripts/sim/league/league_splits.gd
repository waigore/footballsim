class_name LeagueSplits
extends RefCounted


static func maybe_apply(season: LeagueSeason) -> bool:
	var spl := TwoBandSplit.maybe_apply(season, "SPL")
	var gsl := GreekSplit.maybe_apply(season)
	var cz1 := CzechSplit.maybe_apply(season)
	var abl := AustrianSplit.maybe_apply(season)
	var kl1 := TwoBandSplit.maybe_apply(season, "KL1")
	var dsl := DanishSplit.maybe_apply(season, "DSL")
	var dsl2 := DanishSplit.maybe_apply(season, "DSL2")
	var ipl := IsraeliSplit.maybe_apply(season, "IPL")
	var il2 := IsraeliSplit.maybe_apply(season, "IL2")
	var ssl := TwoBandSplit.maybe_apply(season, "SSL")
	var rules := RulesSplit.maybe_apply(season)
	var finals := LeagueFinalsSeries.maybe_apply(season)
	return spl or gsl or cz1 or abl or kl1 or dsl or dsl2 or ipl or il2 or ssl or rules \
		or finals


static func maybe_apply_for(season: LeagueSeason, competition_id: String) -> bool:
	if TwoBandSplit.CONFIG.has(competition_id):
		return TwoBandSplit.maybe_apply(season, competition_id)
	if competition_id == GreekSplit.GSL:
		return GreekSplit.maybe_apply(season)
	if competition_id == CzechSplit.CZ1:
		return CzechSplit.maybe_apply(season)
	if competition_id == AustrianSplit.ABL:
		return AustrianSplit.maybe_apply(season)
	if DanishSplit.META.has(competition_id):
		return DanishSplit.maybe_apply(season, competition_id)
	if IsraeliSplit.META.has(competition_id):
		return IsraeliSplit.maybe_apply(season, competition_id)
	var split := RulesSplit.apply(season, competition_id)
	return LeagueFinalsSeries.maybe_install(season, competition_id) or split


static func settle(season: LeagueSeason) -> bool:
	var spl := TwoBandSplit.settle(season, "SPL")
	var gsl := GreekSplit.settle(season)
	var cz1 := CzechSplit.settle(season)
	var abl := AustrianSplit.settle(season)
	var kl1 := TwoBandSplit.settle(season, "KL1")
	var danish := DanishSplit.settle(season)
	var israeli := IsraeliSplit.settle(season)
	var ssl := TwoBandSplit.settle(season, "SSL")
	var rules := RulesSplit.settle(season)
	return spl or gsl or cz1 or abl or kl1 or danish or israeli or ssl or rules


static func recover(season: LeagueSeason) -> void:
	if maybe_apply(season):
		settle(season)


static func clear(season: LeagueSeason) -> void:
	TwoBandSplit.clear(season, "SPL")
	GreekSplit.clear(season)
	CzechSplit.clear(season)
	AustrianSplit.clear(season)
	TwoBandSplit.clear(season, "KL1")
	DanishSplit.clear(season)
	IsraeliSplit.clear(season)
	TwoBandSplit.clear(season, "SSL")
	RulesSplit.clear(season)


static func clear_for(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or competition_id == "":
		return false
	var meta := LeagueStandingsLocks.meta_of(competition_id)
	if str(season.save.meta.get(meta, "")) == "":
		return false
	SplitLock.clear(season, meta)
	return true
