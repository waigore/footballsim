extends SceneTree

const PREFIX := "issue-970"

var scene = null


func _initialize() -> void:
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	var league: LeagueHost = scene.menus.league
	var season := LeagueSeason.create("%s Evidence" % PREFIX, "generated", "fixture_days", 970)
	if season == null:
		print("EXIT could not create a season")
		quit()
		return
	league.show_season(season)
	_measure(league, "pending-open")
	await _shot("hub-pending-1600")
	for i in range(8):
		season.advance()
	var played := _played_day(season)
	print("PLAYED day=", played)
	if played == "":
		print("EXIT no played day")
		quit()
		return
	season.save.set_date(played)
	season.record.report.memo.clear()
	league.screen.refresh()
	await _frames(3)
	_measure(league, "played")
	await _shot("hub-played-1600")
	league.screen.click("calendar")
	await _frames(3)
	await _shot("calendar-played-1600")
	league.screen.click("back")
	LeagueBusy.tick(league.screen)
	await _frames(3)
	league.screen.click("europe")
	await _frames(3)
	await _shot("europe")
	_measure_europe(league)
	print("EXIT")
	quit()


func _played_day(season: LeagueSeason) -> String:
	var best := ""
	for date in season.record.fixtures.dates():
		var played := 0
		for fx in season.record.fixtures.on(date):
			if str(fx["status"]) == "played":
				played += 1
		if played >= 8:
			best = str(date)
	return best


func _measure(league: LeagueHost, tag: String) -> void:
	var strip: PlanRowStrip = league.screen.hub.strip
	print("MEASURE ", tag, " vp=", league.screen.design_vp(), " lead=", strip._lead,
		" trail=", strip._trail)
	for i in range(strip._rows.size()):
		var row := strip._rows[i] as PlanRow
		if not row.visible:
			continue
		print("  planrow ", i, " kind=", row.kind, " kick=", row._kick.text,
			" vis=", row._kick.visible, " x=", row._kick.position.x,
			" w=", row._kick.size.x, " home_x=", row._home.position.x,
			" head_x=", row._home_head.position.x)
		break
	for i in range(strip._cards.size()):
		var card := strip._cards[i] as PlanCompactCard
		if not card.visible:
			continue
		print("  card ", i, " home_x=", card._home.position.x,
			" score_x=", card._score.position.x)
		break


func _measure_europe(league: LeagueHost) -> void:
	var strip: PlanRowStrip = league.screen.sheet_europe.body.strip
	print("EUROPE vp=", league.screen.design_vp(), " lead=", strip._lead)
	for i in range(strip._rows.size()):
		var row := strip._rows[i] as PlanRow
		if not row.visible:
			continue
		print("  euro row ", i, " kind=", row.kind, " kick=", row._kick.text,
			" vis=", row._kick.visible, " x=", row._kick.position.x,
			" w=", row._kick.size.x, " home_x=", row._home.position.x)
		break
	for i in range(strip._cards.size()):
		var card := strip._cards[i] as PlanCompactCard
		if not card.visible:
			continue
		print("  euro card ", i, " home_x=", card._home.position.x)
		break


func _frames(count: int) -> void:
	for i in range(count):
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	RenderingServer.force_draw(false)
	var tex: ViewportTexture = scene.get_viewport().get_texture()
	if tex == null:
		print("SHOT %s skipped" % name)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("SHOT %s skipped" % name)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	var file := "%s-%s-%d" % [PREFIX, name, img.get_width()]
	img.save_png(ProjectSettings.globalize_path("res://shots/%s.png" % file))
	print("SHOT ", file, " ", img.get_size(), " hash=", hash(img.get_data()))
