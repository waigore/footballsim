class_name FixtureCalendar
extends RefCounted


const WEEKDAYS := ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
const MONTHS := ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT",
	"NOV", "DEC"]
const KICKOFF_TIMES := ["12:30", "15:00", "17:30"]
const SECONDS_PER_DAY := 86400


static func build(mode: String, rules: Dictionary, seed: int, competition_id: String = "PL",
		align_years: int = 0) -> Array:
	var rows: Array = []
	if mode == "real":
		rows = real_rows(competition_id, align_years)
	if rows.is_empty():
		var ids: Array = TeamData.team_ids(competition_id)
		rows = generate(ids, rules, seed, competition_id)
	return rows


static func real_rows(competition_id: String = "PL", align_years: int = 0) -> Array:
	if LeagueSave.current != null or LeagueLedger.bound():
		return []
	if not PLDatabase.table_exists("fixture"):
		return []
	var rows := PLDatabase.rows(
		"SELECT * FROM fixture WHERE competition_id = ? ORDER BY kickoff, id;", [competition_id])
	if rows.is_empty():
		return []
	var clubs := {}
	for row in rows:
		clubs[str(row["home_club_id"])] = true
		clubs[str(row["away_club_id"])] = true
	var numbers := date_rounds(rows, maxi(clubs.size() / 2, 1))
	var tag := "" if competition_id == "PL" else slug_key(competition_id) + "-"
	var out: Array = []
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var stored := int(row.get("matchday", 0))
		var kickoff := str(row["kickoff"])
		if align_years != 0:
			kickoff = add_years(kickoff, align_years)
		out.append({
			"id": "real-" + tag + str(row["id"]),
			"matchday": stored if stored > 0 else int(numbers[i]),
			"kickoff": kickoff,
			"kickoff_time": "",
			"home": str(row["home_club_id"]),
			"away": str(row["away_club_id"]),
		})
	return out

static func slug_key(text: String) -> String:
	return text.to_lower()


static func date_rounds(rows: Array, per_round: int) -> Array:
	var out: Array = []
	var round := 1
	var count := 0
	var playing := {}
	var i := 0
	while i < rows.size():
		var day := str((rows[i] as Dictionary)["kickoff"])
		var day_rows: Array = []
		while i < rows.size() and str((rows[i] as Dictionary)["kickoff"]) == day:
			day_rows.append(rows[i])
			i += 1
		var clash := false
		for row in day_rows:
			if playing.has(str(row["home_club_id"])) or playing.has(str(row["away_club_id"])):
				clash = true
		if clash or (count > 0 and count + day_rows.size() > per_round):
			round += 1
			count = 0
			playing = {}
		for row in day_rows:
			playing[str(row["home_club_id"])] = true
			playing[str(row["away_club_id"])] = true
			count += 1
			out.append(round)
	return out


static func generate(clubs: Array, rules: Dictionary, seed: int,
		competition_id: String = "PL") -> Array:
	var ids := clubs.duplicate()
	if ids.size() < 2:
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed

	shuffle(ids, rng)
	var first := pairings(ids)
	var rounds: Array = first.duplicate(true)
	for round in first:
		var mirrored: Array = []
		for pair in round:
			mirrored.append([str(pair[1]), str(pair[0])])
		rounds.append(mirrored)
	if bool(rules.get("fill_to_matchdays", false)):
		rounds.append_array(fill_rounds(first, int(rules.get("matchdays", 0)) - rounds.size(), rng))
	var dates := FixtureBreak.dates(rules, rounds.size(), int(rules.get("midweek_matchdays", 5)))
	var tag := "" if competition_id == "PL" else slug_key(competition_id) + "-"
	var out: Array = []
	for r in range(rounds.size()):
		var pairs: Array = rounds[r]
		var date: String = dates[mini(r, dates.size() - 1)]
		for k in range(pairs.size()):
			var pair: Array = pairs[k]
			out.append({
				"id": tag + "gw%02d-%s-%s" % [r + 1, str(pair[0]), str(pair[1])],
				"matchday": r + 1,
				"kickoff": date,
				"kickoff_time": KICKOFF_TIMES[k % KICKOFF_TIMES.size()],
				"home": str(pair[0]),
				"away": str(pair[1]),
			})
	return out


static func shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp


static func fill_rounds(first: Array, extra: int, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for i in range(maxi(extra, 0)):
		var flip := rng.randi_range(0, 1)
		var round: Array = []
		for k in range((first[i % first.size()] as Array).size()):
			var pair: Array = (first[i % first.size()] as Array)[k]
			round.append([str(pair[(k + flip) % 2]), str(pair[(k + flip + 1) % 2])])
		out.append(round)
	return out


static func pairings(clubs: Array) -> Array:
	var pool := clubs.duplicate()
	if pool.size() % 2 == 1:
		pool.append("BYE")
	var n := pool.size()
	var rotation := pool.duplicate()
	var rounds: Array = []
	for r in range(n - 1):
		var pairs: Array = []
		for i in range(n / 2):
			var a := str(rotation[i])
			var b := str(rotation[n - 1 - i])
			if a == "BYE" or b == "BYE":
				continue
			if (r + i) % 2 == 0:
				pairs.append([a, b])
			else:
				pairs.append([b, a])
		rounds.append(pairs)
		var rest: Array = rotation.slice(1)
		rest.push_front(rest.pop_back())
		rotation = [rotation[0]]
		rotation.append_array(rest)
	return rounds


static func round_dates(start: String, end: String, rounds: int, midweek: int) -> Array:
	var first := days_from(start)
	var last := days_from(end)
	var saturdays: Array = []
	var tuesdays: Array = []
	var d := first
	while d <= last:
		if weekday_of(d) == 6:
			saturdays.append(d)
		elif weekday_of(d) == 2:
			tuesdays.append(d)
		d += 1
	if saturdays.size() < rounds:
		return _weekend_and_midweek(saturdays, tuesdays, rounds)
	var picks: Array = []
	for i in range(rounds):
		var span: float = float(maxi(saturdays.size() - 1, 0))
		var idx: int = int(round(span * float(i) / float(maxi(rounds - 1, 1)))) if saturdays.size() > rounds else i
		picks.append(int(saturdays[mini(idx, saturdays.size() - 1)]))
	picks.sort()
	for j in range(midweek):
		var idx: int = clampi(int(round((float(j) + 0.5) * float(rounds) / float(maxi(midweek, 1)))), 0, rounds - 1)
		var wed: int = int(picks[idx]) - 3
		var floor: int = int(picks[idx - 1]) + 2 if idx > 0 else first
		if wed > floor:
			picks[idx] = wed
	for i in range(1, picks.size()):
		if int(picks[i]) <= int(picks[i - 1]):
			picks[i] = int(picks[i - 1]) + 7
	var out: Array = []
	for v in picks:
		out.append(date_from(int(v)))
	return out


static func _weekend_and_midweek(saturdays: Array, tuesdays: Array, rounds: int) -> Array:
	var picks := saturdays.duplicate()
	var extra := rounds - picks.size()
	for j in range(extra):
		if tuesdays.is_empty():
			picks.append(int(picks[picks.size() - 1]) + 1)
			continue
		var idx := clampi(int(round((float(j) + 0.5) * float(tuesdays.size())
			/ float(maxi(extra, 1)))), 0, tuesdays.size() - 1)
		picks.append(int(tuesdays[idx]))
	picks.sort()
	var out: Array = []
	var prev := 0
	for v in picks:
		prev = int(v) if int(v) > prev else prev + 1
		out.append(date_from(prev))
	return out


static func days_from(date: String) -> int:
	return CalendarArithmetic.days_from(date)

static func date_from(days: int) -> String:
	return CalendarArithmetic.date_from(days)

static func weekday_of(days: int) -> int:
	return CalendarArithmetic.weekday_of(days)

static func add_days(date: String, days: int) -> String:
	return CalendarArithmetic.add_days(date, days)


static func add_years(date: String, years: int) -> String:
	return CalendarArithmetic.add_years(date, years)


static func days_in_month(year: int, month: int) -> int:
	return CalendarArithmetic.days_in_month(year, month)


static func day_label(date: String) -> String:
	var d := _parts(date)
	if d.is_empty():
		return ""
	return "%d/%s/%d" % [int(d["day"]), MONTHS[int(d["month"]) - 1], int(d["year"])]


static func weekday_label(date: String) -> String:
	var d := _parts(date)
	if d.is_empty():
		return ""
	return WEEKDAYS[int(d["weekday"])]


static func _parts(date: String) -> Dictionary:
	if date.length() < 10:
		return {}
	return Time.get_datetime_dict_from_unix_time(days_from(date) * SECONDS_PER_DAY)
