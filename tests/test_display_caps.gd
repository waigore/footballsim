extends GdToolsTest


const ROOTS := ["res://scripts", "res://ui"]
const PLATFORM := "res://scripts/platform/"
const QUERIES := [
	"DisplayServer.",
	"OS.has_feature(\"mobile\")",
	"OS.has_feature('mobile')",
	"OS.get_name",
]


func test_the_adapter_answers_density_and_touch_on_this_runner() -> void:
	assert_eq(DisplayCaps.screen_scale(), DisplayServer.screen_get_scale(),
		"the adapter changed the screen scale")
	assert_eq(DisplayCaps.screen_dpi(), DisplayServer.screen_get_dpi(),
		"the adapter changed the screen dpi")
	assert_eq(typeof(DisplayCaps.touch()), TYPE_BOOL, "touch is not a bool")
	assert_eq(typeof(DisplayCaps.is_mobile()), TYPE_BOOL, "mobile is not a bool")
	assert_eq(DisplayCaps.touch(), DisplayCaps.is_mobile() or DisplayCaps.touchscreen(),
		"touch is not the union of mobile and touchscreen")
	assert_eq(DisplayCaps.window_size(), Vector2(DisplayServer.window_get_size()),
		"the adapter changed the window size")
	assert_eq(DisplayCaps.screen_size(), DisplayServer.screen_get_size(),
		"the adapter changed the screen size")


func test_display_and_touch_queries_stay_behind_the_platform_adapter() -> void:
	var sources: Array = []
	for root in ROOTS:
		_collect(str(root), sources)
	assert_gt(sources.size(), 0, "the scan found no game scripts")
	for path in sources:
		var source := str(path)
		if source.begins_with(PLATFORM):
			continue
		var text := FileAccess.get_file_as_string(source)
		assert_true(text != "", "%s is missing" % source)
		for query in QUERIES:
			assert_false(text.contains(str(query)),
				"%s reads %s outside scripts/platform" % [source, str(query)])


func _collect(folder: String, out: Array) -> void:
	var dir := DirAccess.open(folder)
	assert_true(dir != null, "%s is missing" % folder)
	if dir == null:
		return
	for name in dir.get_files():
		if name.ends_with(".gd"):
			out.append(folder.path_join(name))
	for child in dir.get_directories():
		_collect(folder.path_join(child), out)
