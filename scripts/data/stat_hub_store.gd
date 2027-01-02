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


func base_dict(key: String, loader: Callable) -> Dictionary:
	var found: Variant = base(key, loader)
	return found if found is Dictionary else {}


func base_array(key: String, loader: Callable) -> Array:
	var found: Variant = base(key, loader)
	return found if found is Array else []


func _clubs() -> Dictionary:
	return base_dict("clubs", func() -> Dictionary:
		return StatCohortReads.eligible_clubs())


func _club_ids(eff: String, scope_id: String) -> Array:
	return base_array("club_ids|%s|%s" % [eff, scope_id], func() -> Array:
		return StatHubReads.scope_club_ids(_clubs(), eff, scope_id))


func _competition_ids(eff: String, scope_id: String) -> Array:
	return base_array("competitions|%s|%s" % [eff, scope_id], func() -> Array:
		return StatHubReads.scope_competitions(_clubs(), _club_ids(eff, scope_id)))


func _table_rows() -> Dictionary:
	return base_dict("table_rows", func() -> Dictionary:
		return StatHubReads.table_rows(_clubs()))


func _players(eff: String, scope_id: String) -> Dictionary:
	return base_dict("players|%s|%s" % [eff, scope_id], func() -> Dictionary:
		return StatCohortPlayerReads.player_base(_club_ids(eff, scope_id),
			eff == StatMetrics.WORLD))


func _contracts() -> Dictionary:
	return base_dict("contracts", func() -> Dictionary:
		return StatCohortPlayerReads.contracts())


func _season_stats() -> Dictionary:
	return base_dict("season_stats", func() -> Dictionary:
		return StatCohortPlayerReads.season_stats())


func _career_stats() -> Dictionary:
	return base_dict("career_stats", func() -> Dictionary:
		return StatCohortPlayerReads.career_stats())


func _forms() -> Dictionary:
	return base_dict("forms", func() -> Dictionary:
		return StatCohortPlayerReads.forms())


func _market_values(eff: String, scope_id: String) -> Dictionary:
	return base_dict("market_values|%s|%s" % [eff, scope_id],
		func() -> Dictionary:
			return StatCohortPlayerReads.market_values(_players(eff, scope_id),
				_contracts(), _season_stats()))


func _dev_baselines(eff: String, scope_id: String) -> Dictionary:
	return base_dict("dev_baseline|%s|%s" % [eff, scope_id],
		func() -> Dictionary:
			return StatCohortExtraValues.ovr_baselines(_club_ids(eff, scope_id),
				eff == StatMetrics.WORLD,
				StatCohortExtraValues.season_start_month()))


func _finance() -> Dictionary:
	return base_dict("finance", func() -> Dictionary:
		return StatCohortReads.club_finance())


func _wage_bill() -> Dictionary:
	return base_dict("wage_bill", func() -> Dictionary:
		return StatCohortReads.club_wage_bill())


func _ffp_headroom() -> Dictionary:
	return base_dict("ffp_headroom", func() -> Dictionary:
		return StatCohortReads.club_ffp_headroom(_clubs()))


func _flows() -> Dictionary:
	return base_dict("fee_flows", func() -> Dictionary:
		var save := LeagueSave.current
		var season := save.season_index() if save != null else 0
		return StatCohortExtraValues.fee_flows(season))


func _fixtures(eff: String, scope_id: String) -> Array:
	return base_array("fixtures|%s|%s" % [eff, scope_id], func() -> Array:
		return StatClubFixtures.raw(_competition_ids(eff, scope_id)))


func _streaks(eff: String, scope_id: String) -> Dictionary:
	return base_dict("streaks|%s|%s" % [eff, scope_id], func() -> Dictionary:
		return StatClubFixtures.scan(_competition_ids(eff, scope_id)))


func _played_matches(eff: String, scope_id: String) -> int:
	var rows := _fixtures(eff, scope_id)
	var count := 0
	for raw in rows:
		if str((raw as Dictionary).get("result_kind", "")) == "":
			count += 1
	return count
