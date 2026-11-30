class_name LeagueSavePersist
extends RefCounted


static func touch(save: LeagueSave) -> bool:
	if save == null or not save.ensure_open():
		return false
	var stamp := Time.get_datetime_string_from_system(true, true)
	if not save.put_meta("saved_at", stamp):
		return false
	save.meta["saved_at"] = stamp
	return true


static func write_copy(save: LeagueSave, name: String) -> String:
	if save == null:
		return ""
	var typed := name.strip_edges()
	if typed == "" or not save.ensure_open():
		return ""
	var slug := LeagueSaveCatalog.slugify(typed)
	if slug == "" or slug == save.slug:
		return save.slug if touch(save) else ""
	DirAccess.make_dir_recursive_absolute(LeagueSave.dir)
	var target := LeagueSave.dir.path_join(slug + LeagueSave.EXT)
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(save.path)
	var out := FileAccess.open(target, FileAccess.WRITE)
	if out == null or bytes.is_empty():
		LeagueSave.last_error = "cannot write %s" % target
		save.ensure_open()
		return ""
	out.store_buffer(bytes)
	out.close()
	var copy := LeagueSave.open(target)
	if copy == null:
		save.ensure_open()
		return ""
	copy.put_meta("name", typed)
	copy.put_meta("saved_at", Time.get_datetime_string_from_system(true, true))
	save.ensure_open()
	LeagueSave.current = save
	PLRepository.shared().invalidate()
	return slug
