class_name CustomCompetitionWizardFlow
extends CustomClubWizardFlow

const ACTION_AUTHORITY_OVERRIDE := {
	"act:add": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"next": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"prev": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"save": {"category": "god", "scope": "world", "sim_entry": ["CustomCompetitionStore.write"], "god_coupled": false},
	"step:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



func _init(host: Control) -> void:
	super(host)
	wizard = host.get("comp_wizard")
	screen_id = AppShell.SCREEN_COMP_EDIT


func shelf() -> CustomClubsFlow:
	return shell.comps_flow


static func library() -> Dictionary:
	var out := {}
	for entry in CustomCompetitionStore.list().get("competitions", []):
		out[str((entry as Dictionary).get("id", ""))] = (entry as Dictionary).get("competition", {})
	return out


func open_new() -> void:
	var comp := CustomCompetitionDefaults.blank("league", randi() % 100000)
	var name: String = shell.comps_flow.next_name()
	var identity: Dictionary = comp["identity"]
	identity["name"] = name
	identity["short"] = name.substr(0, 18)
	identity["code"] = CustomCompetitionDefaults.code_of(name)
	_show(CustomCompetitionDraft.new(comp, true, library()))


func open_edit(id: String) -> void:
	var loaded := CustomCompetitionStore.read(id)
	if not bool(loaded.get("ok", false)):
		shelf().refresh()
		return
	_show(CustomCompetitionDraft.new(loaded["competition"], false, library()))


func _apply(id: String) -> bool:
	return CustomCompetitionActions.apply(draft as CustomCompetitionDraft, wizard.form.rows, id)


func _write() -> Dictionary:
	return CustomCompetitionStore.write(draft.club)
