class_name LeagueSaveBoot
extends RefCounted


static func create(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress") -> LeagueSave:
	if not FileAccess.file_exists(PLDatabase.SEED_PATH):
		LeagueSave.last_error = "the shipped seed is missing"
		return null
	DirAccess.make_dir_recursive_absolute(LeagueSave.dir)
	var save := LeagueSave.new()
	save.slug = LeagueSaveCatalog.unique_slug(name)
	save.path = LeagueSave.dir.path_join(save.slug + LeagueSave.EXT)
	var bytes := FileAccess.get_file_as_bytes(PLDatabase.SEED_PATH)
	var out := FileAccess.open(save.path, FileAccess.WRITE)
	if out == null or bytes.is_empty():
		LeagueSave.last_error = "cannot write %s" % save.path
		_discard(save.path)
		return null
	out.store_buffer(bytes)
	out.close()
	if not PLDatabase.open_path(save.path):
		LeagueSave.last_error = "cannot open %s" % save.path
		_discard(save.path)
		return null
	LeagueSaveSchema.migrate()
	save.meta = {}
	save.put_meta("name", name.strip_edges() if name.strip_edges() != "" else "New League")
	save.put_meta("created_at", Time.get_datetime_string_from_system(true, true))
	save.put_meta("status", status)
	save.put_meta("seed", str(seed))
	save.put_meta("matchday", "1")
	save.put_meta("db_version", str(LeagueSave.SCHEMA_VERSION))
	save.put_meta("season_index", "0")
	save.actives = LeagueSaveSchema.valid(competitions)
	save.put_meta("competitions", ",".join(PackedStringArray(save.actives)))
	for i in range(save.actives.size()):
		var cid := str(save.actives[i])
		PLDatabase.execute(
			"INSERT INTO save_competition (competition_id, active, position) VALUES (?, 1, ?) "
			+ "ON CONFLICT(competition_id) DO UPDATE SET active = 1, position = excluded.position;",
			[cid, i])
	var primary_rules := _rules_for_input(rules,
		str(save.actives[0]) if not save.actives.is_empty() else "PL")
	save.put_meta("calendar_mode", str(primary_rules["calendar_mode"]))
	for cid in save.actives:
		LeagueRules.write(str(cid), _rules_for_input(rules, str(cid)))
	save.rules_by = LeagueRules.read_all()
	save.rules = save.rules_by.get(str(save.actives[0]), primary_rules)
	var season := PLDatabase.row("SELECT value FROM metadata WHERE key = 'season_label';")
	save.put_meta("season_label", str(season.get("value", "")))
	PLRepository.shared().invalidate()
	var contracts := MarketContracts.bootstrap(save, str(primary_rules.get("season_start", "")))
	if not bool(contracts.get("ok", false)):
		LeagueSave.last_error = "the contracts could not be written"
		_discard(save.path)
		return null
	LeagueSave.current = save
	var money := MarketFinance.bootstrap(save)
	if not bool(money.get("ok", false)):
		LeagueSave.last_error = "the club finances could not be written"
		_discard(save.path)
		return null
	save.put_meta(MarketTick.AI_KEY, "on")
	save.put_meta(JobTick.ENABLED_KEY, "on")
	var start := str(primary_rules.get("season_start", ""))
	var intake := YouthIntake.apply(save, 0, start if start != "" else save.current_date(),
		save.actives)
	if not bool(intake.get("ok", false)):
		LeagueSave.last_error = "the academy intake could not be written"
		_discard(save.path)
		return null
	var development := DevelopmentBootstrap.ensure(save)
	if not bool(development.get("ok", false)):
		LeagueSave.last_error = "the player development could not be written"
		_discard(save.path)
		return null
	MarketConstraints.after_bootstrap()
	JobBootstrap.ensure(save)
	return save


static func _discard(path: String) -> void:
	PLDatabase.reset()
	if LeagueSave.current != null and LeagueSave.current.path == path:
		LeagueSave.current = null
	PLRepository.shared().invalidate()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _rules_for_input(rules: Dictionary, competition_id: String) -> Dictionary:
	if rules.has("win_points") or rules.is_empty():
		var base := LeagueRules.defaults("generated", "", competition_id)
		for key in rules.keys():
			if base.has(key):
				base[key] = rules[key]
		return LeagueRules.normalize(base)
	return LeagueRules.normalize(rules.get(competition_id, {}) as Dictionary)


static func open(slug_or_path: String) -> LeagueSave:
	LeagueSave.last_error = ""
	var file := slug_or_path
	if not file.ends_with(LeagueSave.EXT):
		file = LeagueSave.dir.path_join(slug_or_path + LeagueSave.EXT)
	if not FileAccess.file_exists(file):
		return null
	if not PLDatabase.open_path(file):
		return null
	var save := LeagueSave.new()
	save.path = file
	save.slug = file.get_file().trim_suffix(LeagueSave.EXT)
	save.meta = save.read_meta()
	if save.meta.is_empty():
		PLDatabase.reset()
		return null
	if not save.theme_ready():
		LeagueSave.last_error = LeagueSave.NEW_SAVE_MESSAGE
		PLDatabase.reset()
		return null
	var version := int(str(save.meta.get("db_version", "0")))
	if version < LeagueSave.SCHEMA_VERSION:
		LeagueSave.last_error = LeagueSave.NEW_SAVE_MESSAGE
		PLDatabase.reset()
		return null
	PLRepository.shared().invalidate()
	if version != LeagueSave.SCHEMA_VERSION:
		LeagueSaveSchema.migrate()
	save.actives = LeagueSaveSchema.valid(LeagueSaveSchema.active_from_disk())
	save.rules_by = LeagueRules.read_all()
	save.rules = save.rules_by.get(str(save.actives[0]),
		LeagueRules.read(str(save.actives[0])))
	LeagueSaveSchema.ensure_schema(save)
	PLDatabase.execute(LeagueSaveDdlDevelopment.ROSTER_INDEX)
	LeaguePlayerInterest.sweep_orphans_static()
	PlayerForm.scrub_retired()
	LeagueSave.current = save
	MarketTick.invalidate()
	MarketShortlist.reset()
	JobBootstrap.ensure(save)
	return save


static func close() -> void:
	if LeagueSave.current != null and LeagueSave.current.path == PLDatabase.current_path():
		PLDatabase.reset()
	LeagueSave.current = null
	PLRepository.shared().invalidate()
