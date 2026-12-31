class_name LeagueSaveBoot
extends RefCounted


static func create(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress",
		full: Variant = null) -> LeagueSave:
	var state := LeagueSaveBootRun.begin(name, rules, seed, competitions, status, full)
	while not LeagueSaveBootRun.step(state, -1):
		pass
	if not bool(state.get("ok", true)):
		LeagueSave.last_error = str(state.get("err", ""))
		return null
	return state["save"] as LeagueSave


static func discard(path: String) -> void:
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
	var checked := CustomClubLoadCheck.run(save)
	if not (checked["blocked"] as Array).is_empty():
		LeagueSave.last_error = "Cannot open \"%s\": %s" % [LeagueSaveMeta.display_name(save),
			CustomClubLoadCheck.message(checked["blocked"])]
		PLDatabase.reset()
		return null
	CustomClubLoadCheck.remember(save, checked["drift"])
	PLRepository.shared().invalidate()
	if version != LeagueSave.SCHEMA_VERSION:
		LeagueSaveSchema.migrate()
	save.actives = LeagueSaveSchema.valid(LeagueSaveSchema.active_from_disk())
	save.rules_by = LeagueRules.read_all()
	save.rules = save.rules_by.get(str(save.actives[0]),
		LeagueRules.read(str(save.actives[0])))
	LeagueSaveSchema.ensure_schema(save)
	PLDatabase.execute(LeagueSaveDdlDevelopment.ROSTER_INDEX)
	PlayerForm.scrub_retired()
	LeagueSave.current = save
	return save


static func attach(save: LeagueSave) -> void:
	LeagueSave.current = save


static func close() -> void:
	if LeagueSave.current != null and LeagueSave.current.path == PLDatabase.current_path():
		PLDatabase.reset()
	LeagueSave.current = null
	PLRepository.shared().invalidate()
