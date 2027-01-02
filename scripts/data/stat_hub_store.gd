class_name StatHubStore
extends RefCounted


static var _shared: StatHubStore

var _epoch := -1
var _stamp := -1
var _cache := {}
var _base := {}


static func shared() -> StatHubStore:
	if _shared == null:
		_shared = StatHubStore.new()
	return _shared


func invalidate() -> void:
	_cache.clear()
	_base.clear()
	_epoch = -1
	_stamp = -1


func sync() -> void:
	if _epoch == PLDatabase.db_epoch and _stamp == PLDatabase.write_stamp:
		return
	_cache.clear()
	_base.clear()
	_epoch = PLDatabase.db_epoch
	_stamp = PLDatabase.write_stamp


func base(key: String, loader: Callable) -> Variant:
	sync()
	if not _base.has(key):
		_base[key] = loader.call()
	return _base[key]


func cached(key: String, loader: Callable) -> Variant:
	sync()
	if not _cache.has(key):
		_cache[key] = loader.call()
	return _cache[key]


func _clubs() -> Dictionary:
	var found: Variant = base("clubs", func() -> Dictionary:
		return StatCohortReads.eligible_clubs())
	return found if found is Dictionary else {}


func _club_ids(eff: String, scope_id: String) -> Array:
	var key := "club_ids|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Array:
		return StatHubReads.scope_club_ids(_clubs(), eff, scope_id))
	return found if found is Array else []


func _competition_ids(eff: String, scope_id: String) -> Array:
	var key := "competitions|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Array:
		return StatHubReads.scope_competitions(_clubs(), _club_ids(eff, scope_id)))
	return found if found is Array else []


func _table_rows() -> Dictionary:
	var found: Variant = base("table_rows", func() -> Dictionary:
		return StatHubReads.table_rows(_clubs()))
	return found if found is Dictionary else {}


func _players(eff: String, scope_id: String) -> Dictionary:
	var key := "players|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Dictionary:
		return StatCohortPlayerReads.player_base(_club_ids(eff, scope_id),
			eff == StatMetrics.WORLD))
	return found if found is Dictionary else {}


func _contracts() -> Dictionary:
	var found: Variant = base("contracts", func() -> Dictionary:
		return StatCohortPlayerReads.contracts())
	return found if found is Dictionary else {}


func _season_stats() -> Dictionary:
	var found: Variant = base("season_stats", func() -> Dictionary:
		return StatCohortPlayerReads.season_stats())
	return found if found is Dictionary else {}


func _career_stats() -> Dictionary:
	var found: Variant = base("career_stats", func() -> Dictionary:
		return StatCohortPlayerReads.career_stats())
	return found if found is Dictionary else {}


func _forms() -> Dictionary:
	var found: Variant = base("forms", func() -> Dictionary:
		return StatCohortPlayerReads.forms())
	return found if found is Dictionary else {}


func _market_values(eff: String, scope_id: String) -> Dictionary:
	var key := "market_values|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Dictionary:
		return StatCohortPlayerReads.market_values(_players(eff, scope_id),
			_contracts(), _season_stats()))
	return found if found is Dictionary else {}


func _dev_baselines(eff: String, scope_id: String) -> Dictionary:
	var key := "dev_baseline|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Dictionary:
		return StatCohortExtraValues.ovr_baselines(_club_ids(eff, scope_id),
			eff == StatMetrics.WORLD, StatCohortExtraValues.season_start_month()))
	return found if found is Dictionary else {}


func _finance() -> Dictionary:
	var found: Variant = base("finance", func() -> Dictionary:
		return StatCohortReads.club_finance())
	return found if found is Dictionary else {}


func _wage_bill() -> Dictionary:
	var found: Variant = base("wage_bill", func() -> Dictionary:
		return StatCohortReads.club_wage_bill())
	return found if found is Dictionary else {}


func _ffp_headroom() -> Dictionary:
	var found: Variant = base("ffp_headroom", func() -> Dictionary:
		return StatCohortReads.club_ffp_headroom(_clubs()))
	return found if found is Dictionary else {}


func _flows() -> Dictionary:
	var key := "fee_flows"
	var found: Variant = base(key, func() -> Dictionary:
		var save := LeagueSave.current
		var season := save.season_index() if save != null else 0
		return StatCohortExtraValues.fee_flows(season))
	return found if found is Dictionary else {}


func _fixtures(eff: String, scope_id: String) -> Array:
	var key := "fixtures|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Array:
		return StatClubFixtures.raw(_competition_ids(eff, scope_id)))
	return found if found is Array else []


func _streaks(eff: String, scope_id: String) -> Dictionary:
	var key := "streaks|%s|%s" % [eff, scope_id]
	var found: Variant = base(key, func() -> Dictionary:
		return StatClubFixtures.scan(_competition_ids(eff, scope_id)))
	return found if found is Dictionary else {}


func _played_matches(eff: String, scope_id: String) -> int:
	var rows := _fixtures(eff, scope_id)
	var count := 0
	for raw in rows:
		if str((raw as Dictionary).get("result_kind", "")) == "":
			count += 1
	return count


func slice(full: Array, page: int, played: int,
		extra: Dictionary = {}) -> Dictionary:
	return StatHubReads.slice(full, page, played, extra)
