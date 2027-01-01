extends Control

const ACTION_AUTHORITY := {
	"away_next": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"away_prev": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cancel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"chips_next": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"chips_prev": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"confirm": {"category": "all", "scope": "world", "sim_entry": ["MatchEngine._init"], "god_coupled": false},
	"home_next": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"home_prev": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"league": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"league:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"random": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"team_away": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"team_home": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"win:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



signal confirmed(home_id: String, away_id: String)
signal cancelled()

signal browse(page: String, id: String)

const C_PANEL := UiChrome.C_PANEL
const C_PANEL_LIGHT := UiChrome.C_PANEL_LIGHT
const C_BORDER := UiChrome.C_BORDER
const C_TEXT := UiChrome.C_TEXT
const C_DIM := UiChrome.C_DIM
const C_GOLD := UiChrome.C_GOLD

var ids: Array = []

var league_filter := ""
var chip_first := 0
var home_idx := 0
var away_idx := 1

var ui_scale := 1.0
var touch := false
var mouse := Vector2(-1000, -1000)
var buttons: Array = []

var back_to_menu := false

var interest := InterestHold.new()
var menu_layer: InterestLayer = null

var followed := {}

var winner_mode := "draw"

var view: PickerView = null

var _last_vp := Vector2(-1, -1)
var _dirty := true
var _catalog_ids: Array = []
var _competition_of := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view = PickerView.new(self)
	add_child(view)
	_load_catalog()
	ids = _active_ids(_catalog_ids)
	interest.club_at = func(p: Vector2) -> String:
		var id := button_at(p)
		if id == "team_home":
			return home_id()
		if id == "team_away":
			return away_id()
		return ""
	interest.season_of = func(): return LeagueSeason.active
	interest.on_changed = func(): _dirty = true
	menu_layer = InterestLayer.new()
	menu_layer.hold = interest
	menu_layer.screen = self
	add_child(menu_layer)


func setup(home_id: String, away_id: String) -> void:
	if league_filter == "":
		if _catalog_ids.is_empty():
			_load_catalog()
		ids = _active_ids(_catalog_ids)
	elif ids.is_empty():
		ids = TeamData.team_ids(league_filter)
		ids.sort()
	home_idx = maxi(0, ids.find(home_id))
	away_idx = maxi(0, ids.find(away_id))
	if away_idx == home_idx:
		away_idx = (home_idx + 1) % ids.size()
	mouse = Vector2(-1000, -1000)
	_dirty = true


func set_league(competition_id: String) -> void:
	if competition_id == league_filter:
		return
	var home := home_id()
	var away := away_id()
	league_filter = competition_id
	_follow_chip()
	if league_filter == "":
		if _catalog_ids.is_empty():
			_load_catalog()
		ids = _active_ids(_catalog_ids)
	else:
		ids = TeamData.team_ids(league_filter)
		ids.sort()
	if ids.is_empty():
		return
	home_idx = maxi(0, ids.find(home))
	away_idx = maxi(0, ids.find(away))
	if away_idx == home_idx:
		away_idx = (home_idx + 1) % ids.size()
	_dirty = true


func _load_catalog() -> void:
	_catalog_ids = TeamData.team_ids()
	_catalog_ids.sort()
	_competition_of = PLRepository.shared().competitions_of_clubs(_catalog_ids)


func _active_ids(base: Array) -> Array:
	var season = LeagueSeason.active
	if season == null or season.save == null:
		return base.duplicate()
	var allowed: Array = season.save.competition_ids()
	if allowed.is_empty() or _competition_of.is_empty():
		return base.duplicate()
	var out: Array = []
	for id in base:
		if allowed.has(str(_competition_of.get(id, ""))):
			out.append(id)
	return out if not out.is_empty() else base.duplicate()


func step_chips(dir: int) -> void:
	if not is_inside_tree():
		return
	var count: int = LeagueCompetitionLabels.competition_rows().size()
	var page := LeagueChromePicker.picker_chip_page(design_vp(), count)
	chip_first = LeagueChromePicker.picker_chip_first(chip_first + dir * page, page, count)
	_dirty = true


func _follow_chip() -> void:
	if not is_inside_tree():
		return
	var rows: Array = LeagueCompetitionLabels.competition_rows()
	var index := -1
	for i in range(rows.size()):
		if str(rows[i]["id"]) == league_filter:
			index = i
	var page := LeagueChromePicker.picker_chip_page(design_vp(), rows.size())
	chip_first = LeagueChromePicker.picker_chip_first(chip_first, page, rows.size(), index)


func home_id() -> String:
	return str(ids[home_idx]) if not ids.is_empty() else "ENG-MUN1"


func away_id() -> String:
	return str(ids[away_idx]) if not ids.is_empty() else "ENG-MCI1"


func cycle(side: int, dir: int) -> void:
	if ids.size() < 2:
		return
	var index: int = home_idx if side == 0 else away_idx
	index = posmod(index + dir, ids.size())
	if index == (away_idx if side == 0 else home_idx):
		index = posmod(index + dir, ids.size())
	if side == 0:
		home_idx = index
	else:
		away_idx = index
	_dirty = true


func randomize_fixture() -> void:
	if ids.size() < 2:
		return
	home_idx = randi() % ids.size()
	away_idx = randi() % ids.size()
	if away_idx == home_idx:
		away_idx = (home_idx + 1) % ids.size()
	_dirty = true


func confirm() -> void:
	confirmed.emit(home_id(), away_id())


func click(id: String) -> void:
	if interest.click(id):
		_dirty = true
		return
	if id == "back" or id == "cancel":
		cancelled.emit()
	elif id == "home_prev":
		cycle(0, -1)
	elif id == "home_next":
		cycle(0, 1)
	elif id == "away_prev":
		cycle(1, -1)
	elif id == "away_next":
		cycle(1, 1)
	elif id == "random":
		randomize_fixture()
	elif id == "confirm":
		confirm()
	elif id == "league":
		browse.emit(WikiModel.LEAGUE, "")
	elif id.begins_with("league:"):
		set_league(id.substr(7))
	elif id == "chips_prev" or id == "chips_next":
		step_chips(-1 if id == "chips_prev" else 1)
	elif id.begins_with("win:"):
		winner_mode = id.substr(4)
		_dirty = true
	elif id == "team_home":
		browse.emit(WikiModel.TEAM, home_id())
	elif id == "team_away":
		browse.emit(WikiModel.TEAM, away_id())


func key(code: int, shift := false) -> bool:
	if code == KEY_LEFT or code == KEY_A:
		cycle(0, -1)
	elif code == KEY_RIGHT or code == KEY_D:
		cycle(0, 1)
	elif code == KEY_UP or code == KEY_W:
		cycle(1, -1)
	elif code == KEY_DOWN or code == KEY_S:
		cycle(1, 1)
	elif code == KEY_TAB:
		randomize_fixture()
	elif code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE:
		confirm()
	elif code == KEY_ESCAPE:
		cancelled.emit()
	elif code == KEY_L:
		browse.emit(WikiModel.LEAGUE, "")
	elif code >= KEY_1 and code <= KEY_9:
		var row := LeagueCompetitionLabels.league_key_row(code, LeagueCompetitionLabels.competition_rows(), shift)
		if row.is_empty():
			return false
		set_league(str(row["id"]))
	else:
		return false
	return true


func button_at(p: Vector2) -> String:
	if interest.is_open():
		return interest.menu.hit(p, design_vp())
	if view == null:
		return ""
	return view.hit(p)


func refresh() -> void:
	_last_vp = Vector2(-1, -1)
	_dirty = true
	_sync_view()


func _process(d: float) -> void:
	if interest.tick(d):
		_dirty = true
	_sync_view()


func _sync_view() -> void:
	if view == null:
		return
	var vp := design_vp()
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	if vp == _last_vp and not _dirty:
		return
	_last_vp = vp
	_dirty = false
	season_interests()
	var ctx := StatusContext.season_context(LeagueSeason.active)
	if ctx.is_empty():
		ctx = StatusContext.snapshot_context()
	view.context = ctx
	view.settle(vp)
	buttons = view.all_buttons()


func season_interests() -> void:
	var season = LeagueSeason.active
	followed = LeagueInterestMark.set_of(season.state().get("interests", [])) \
		if season != null else {}


func header_line() -> String:
	if league_filter != "":
		return clubs_line(ids.size(),
			PLRepository.shared().competition_name(league_filter))
	var rows: Array = LeagueCompetitionLabels.competition_rows()
	return all_line(ids.size(), maxi(rows.size() - 1, 0))


static func all_line(club_count: int, competition_count: int) -> String:
	var clubs := "CLUB" if club_count == 1 else "CLUBS"
	var comps := "COMPETITION" if competition_count == 1 else "COMPETITIONS"
	return "%d %s · %d %s" % [club_count, clubs, competition_count, comps]


static func clubs_line(count: int, competition_name: String) -> String:
	var clubs := "CLUB" if count == 1 else "CLUBS"
	if competition_name == "":
		return "%d %s" % [count, clubs]
	return "%d %s · %s" % [count, clubs, competition_name.to_upper()]


func design_vp() -> Vector2:
	return get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)


func back_rect(vp: Vector2) -> Rect2:
	return Rect2(24.0, 12.0, 116.0, 44.0)
