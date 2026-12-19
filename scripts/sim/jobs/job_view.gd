class_name JobView
extends RefCounted


static func hub(screen: Object) -> Dictionary:
	var day := _date(screen)
	var season := _season(screen)
	var vacancies := vacancies(day, 8)
	var rumours := JobNews.recent([JobNews.SACK, JobNews.RESIGN, JobNews.MUTUAL,
		JobNews.REVIEW, JobNews.EXPIRE, JobNews.RETIRE, JobNews.BLOCK], 8)
	for row in rumours:
		(row as Dictionary)["vacant"] = JobSeat.is_vacant(str(row.get("club_id", "")))
	var pressure: Array = []
	if screen != null and screen.season != null and screen.season.save != null:
		pressure = WorldPulse.jobs_pressure(screen.season.save, 8)
	return {
		"date": day, "season_index": season, "touch": _touch(screen),
		"vacancies": vacancies,
		"pressure": pressure,
		"shortlists": shortlists(vacancies, 8),
		"rumours": rumours,
		"moves": JobNews.recent([JobNews.APPOINT, JobNews.POACH, JobNews.PROMOTE], 12),
		"contracts": contracts(8),
		"unemployed": unemployed(8),
		"feed": JobNews.feed(season, 100),
		"count": JobNews.count(season),
	}


static func vacancies(day: String, limit: int) -> Array:
	var out: Array = []
	for row in JobSeat.all_vacant():
		var club_id := str(row.get("club_id", ""))
		var caretaker := str(row.get("caretaker_id", ""))
		out.append({
			"club_id": club_id, "club_name": str(row.get("club_name", club_id)),
			"days": JobExitLaw.days_between(str(row.get("vacant_since", "")), day),
			"caretaker": manager_name(caretaker), "caretaker_id": caretaker,
			"episode": episode_for(club_id),
		})
		if out.size() >= limit:
			break
	return out


static func shortlists(vacancies: Array, limit: int) -> Array:
	var ids: Array = []
	for vacancy in vacancies:
		ids.append(str((vacancy as Dictionary).get("club_id", "")))
	var by_club := {}
	for row in PLDatabase.select_in(
			"SELECT s.*, m.name AS manager_name, m.reputation FROM job_shortlist s "
			+ "JOIN manager m ON m.manager_id = s.manager_id WHERE",
			"s.club_id", ids, " ORDER BY s.rank;"):
		var key := str((row as Dictionary).get("club_id", ""))
		if not by_club.has(key):
			by_club[key] = row
	var out: Array = []
	for vacancy in vacancies:
		var club_id := str((vacancy as Dictionary).get("club_id", ""))
		var row: Dictionary = by_club.get(club_id, {})
		if row.is_empty():
			continue
		out.append({
			"club_id": club_id,
			"club_name": str((vacancy as Dictionary).get("club_name", club_id)),
			"manager_id": str(row.get("manager_id", "")),
			"manager_name": str(row.get("manager_name", "")),
			"fit": float(row.get("fit", 0.0)),
			"episode": str((vacancy as Dictionary).get("episode", "")),
		})
		if out.size() >= limit:
			break
	return out


static func contracts(limit: int) -> Array:
	if not JobPeople.available():
		return []
	return PLDatabase.rows(
		"SELECT ct.*, m.name AS manager_name, c.name AS club_name FROM manager_contract ct "
		+ "JOIN manager m ON m.manager_id = ct.manager_id JOIN club c ON c.id = ct.club_id "
		+ "WHERE ct.status = 'active' ORDER BY ct.expires_on, m.name LIMIT ?;",
		[maxi(limit, 1)])


static func unemployed(limit: int) -> Array:
	var out: Array = []
	for row in JobPeople.unemployed(limit):
		var manager_id := str(row.get("manager_id", ""))
		var career := JobPeople.career(manager_id)
		var last := _last_club(manager_id)
		var record := _record(career)
		var line := "REP %d" % int(row.get("reputation", 0))
		if last != "":
			line = "LAST %s" % last
			if record != "":
				line = "LAST %s · %s" % [last, record]
		out.append({
			"manager_id": manager_id, "name": str(row.get("name", "")),
			"reputation": int(row.get("reputation", 0)),
			"last_club": last, "record": record, "line": line,
		})
	return out


static func episode(screen: Object) -> Dictionary:
	var job_id := str(screen.job_id)
	if job_id.begins_with("N"):
		return _news_episode(job_id.substr(1))
	var row := JobEpisode.one(job_id)
	if row.is_empty():
		return {"empty": true, "job_id": job_id, "touch": _touch(screen), "date": _date(screen)}
	var club_id := str(row.get("club_id", ""))
	var manager_id := str(row.get("manager_id", ""))
	var terms := JobEpisode.terms(row)
	var pairs: Array = []
	for key in terms:
		pairs.append([str(key).replace("_", " ").to_upper(), str(terms[key])])
	var state := str(row.get("state", ""))
	var shortlist: Array = []
	if state == "searching":
		shortlist = _candidates(club_id)
	return {
		"empty": false, "job_id": job_id, "date": _date(screen), "touch": _touch(screen),
		"title": "%s · %s" % [str(row.get("kind", "")).to_upper(), club_name(club_id)],
		"kind": str(row.get("kind", "")), "state": state,
		"reason": str(row.get("reason", "")), "club_id": club_id,
		"club_name": club_name(club_id), "manager_id": manager_id,
		"manager_name": manager_name(manager_id), "terms": pairs,
		"timeline": JobEpisode.timeline(row), "candidates": shortlist,
		"seated": state == "appointed", "searching": state == "searching",
	}


static func pick(screen: Object) -> Dictionary:
	var club_id := ""
	var query := ""
	if screen != null:
		club_id = str(screen.get("job_pick_club")) if screen.get("job_pick_club") != null else ""
		query = str(screen.state.job_query)
	return {
		"date": _date(screen), "touch": _touch(screen), "club_id": club_id,
		"club_name": club_name(club_id), "query": query,
		"unemployed": unemployed(8), "shortlist": _candidates(club_id),
		"employed": employed(query, club_id, 12),
	}


static func employed(query: String, skip_club: String, limit: int) -> Array:
	if not JobSeat.available():
		return []
	var q := query.strip_edges().to_lower()
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT s.club_id, s.manager_id, m.name AS manager_name, c.name AS club_name "
			+ "FROM club_seat s JOIN manager m ON m.manager_id = s.manager_id "
			+ "JOIN club c ON c.id = s.club_id WHERE s.state = ? AND s.club_id <> ? "
			+ "ORDER BY m.name, s.club_id;", [JobSeat.SEATED, skip_club]):
		if q != "" and ("%s %s" % [str(row.get("manager_name", "")),
				str(row.get("club_name", ""))]).to_lower().find(q) < 0:
			continue
		out.append({
			"manager_id": str(row.get("manager_id", "")),
			"name": str(row.get("manager_name", "")),
			"club_id": str(row.get("club_id", "")),
			"club_name": str(row.get("club_name", "")),
		})
		if out.size() >= limit:
			break
	return out


static func episode_for(club_id: String) -> String:
	var row := JobEpisode.latest(club_id, "vacancy")
	return str(row.get("id", ""))


static func manager_name(manager_id: String) -> String:
	return str(JobPeople.manager(manager_id).get("name", manager_id))


static func club_name(club_id: String) -> String:
	if club_id == "":
		return ""
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", club_id))


static func _candidates(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT s.*, m.name AS manager_name, m.reputation, m.association FROM job_shortlist s "
			+ "JOIN manager m ON m.manager_id = s.manager_id WHERE s.club_id = ? "
			+ "ORDER BY s.rank LIMIT 5;", [club_id]):
		var manager_id := str(row.get("manager_id", ""))
		out.append({
			"manager_id": manager_id, "name": str(row.get("manager_name", "")),
			"fit": float(row.get("fit", 0.0)),
			"reputation": int(row.get("reputation", 0)),
			"blocked": JobAppoint.blocked(club_id, manager_id),
		})
	return out


static func _news_episode(news_id: String) -> Dictionary:
	var row := PLDatabase.row(
		"SELECT n.*, c.name AS club_name, f.name AS from_name, m.name AS manager_name "
		+ "FROM job_news n LEFT JOIN club c ON c.id = n.club_id "
		+ "LEFT JOIN club f ON f.id = n.from_club_id "
		+ "LEFT JOIN manager m ON m.manager_id = n.manager_id WHERE n.id = ?;",
		[news_id])
	if row.is_empty():
		return {"empty": true, "job_id": "N" + news_id}
	return {
		"empty": false, "job_id": "N" + news_id, "title": JobNews.headline(row),
		"kind": str(row.get("kind", "")), "state": str(row.get("kind", "")).to_upper(),
		"reason": str(row.get("detail", "")), "date": str(row.get("date", "")),
		"club_id": str(row.get("club_id", "")), "club_name": str(row.get("club_name", "")),
		"manager_id": str(row.get("manager_id", "")),
		"manager_name": str(row.get("manager_name", "")), "terms": [],
		"timeline": ["%s  %s" % [str(row.get("date", "")), JobNews.headline(row)]],
		"candidates": [], "seated": false, "searching": false, "touch": false,
	}


static func _last_club(manager_id: String) -> String:
	var row := PLDatabase.row(
		"SELECT club_id FROM manager_spell WHERE manager_id = ? ORDER BY id DESC LIMIT 1;",
		[manager_id])
	return club_name(str(row.get("club_id", "")))


static func _record(career: Dictionary) -> String:
	if career.is_empty():
		return ""
	return "%d-%d-%d" % [int(career.get("won", 0)), int(career.get("drawn", 0)),
		int(career.get("lost", 0))]


static func _date(screen: Object) -> String:
	if screen == null or screen.season == null or screen.season.save == null:
		return ""
	return screen.season.save.current_date()


static func _season(screen: Object) -> int:
	if screen == null or screen.season == null or screen.season.save == null:
		return 0
	return screen.season.save.season_index()


static func _touch(screen: Object) -> bool:
	return bool(screen.touch) if screen != null else false
