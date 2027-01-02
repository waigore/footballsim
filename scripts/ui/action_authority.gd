class_name ActionAuthority
extends RefCounted


const GOD := "god"
const MANAGER := "manager"
const ALL := "all"
const READ_ONLY := "read_only"

const CATEGORIES := [GOD, MANAGER, ALL, READ_ONLY]

const SCOPE_NONE := "none"
const SCOPE_WORLD := "world"
const SCOPE_CLUB := "club"
const SCOPE_PLAYER_CLUB := "player_club"
const SCOPE_LOAN_PARENT := "loan_parent"
const SCOPE_LOAN_LOANEE := "loan_loanee"
const SCOPE_FIXTURE_SIDE := "fixture_side"

const SCOPES := [SCOPE_NONE, SCOPE_WORLD, SCOPE_CLUB, SCOPE_PLAYER_CLUB,
	SCOPE_LOAN_PARENT, SCOPE_LOAN_LOANEE, SCOPE_FIXTURE_SIDE]
const ENTITY_SCOPES := [SCOPE_CLUB, SCOPE_PLAYER_CLUB, SCOPE_LOAN_PARENT,
	SCOPE_LOAN_LOANEE, SCOPE_FIXTURE_SIDE]


static func validate_table(table: Dictionary) -> Array[String]:
	var faults: Array[String] = []
	for raw_key in table:
		var key := str(raw_key)
		var entry: Variant = table[raw_key]
		if not (entry is Dictionary):
			faults.append("%s: entry must be a Dictionary" % key)
			continue
		var row: Dictionary = entry
		var category := str(row.get("category", ""))
		var scope := str(row.get("scope", ""))
		var raw_entry: Variant = row.get("sim_entry", null)
		if not CATEGORIES.has(category):
			faults.append("%s: invalid category %s" % [key, category])
		if not SCOPES.has(scope):
			faults.append("%s: invalid scope %s" % [key, scope])
		if not (raw_entry is Array):
			faults.append("%s: sim_entry must be an Array" % key)
			raw_entry = []
		var entries: Array = raw_entry
		for item in entries:
			if not (item is String):
				faults.append("%s: sim_entry %s is not Class.method" % [key, str(item)])
				continue
			var parts := str(item).split(".")
			if parts.size() != 2 or not parts[0].is_valid_identifier() \
					or not parts[1].is_valid_identifier():
				faults.append("%s: sim_entry %s is not Class.method" % [key, str(item)])
		if category == READ_ONLY:
			if scope != SCOPE_NONE:
				faults.append("%s: read_only requires scope none" % key)
			if not entries.is_empty():
				faults.append("%s: read_only requires empty sim_entry" % key)
		elif category == GOD:
			if scope == SCOPE_NONE:
				faults.append("%s: god requires a non-none scope" % key)
			if entries.is_empty():
				faults.append("%s: god requires sim_entry" % key)
		elif category == MANAGER:
			if not ENTITY_SCOPES.has(scope):
				faults.append("%s: manager requires an entity scope" % key)
			if entries.is_empty():
				faults.append("%s: manager requires sim_entry" % key)
		elif category == ALL:
			if scope != SCOPE_WORLD and scope != SCOPE_FIXTURE_SIDE:
				faults.append("%s: all requires world or fixture_side scope" % key)
			if entries.is_empty():
				faults.append("%s: all requires sim_entry" % key)
		var coupled: Variant = row.get("god_coupled", false)
		if not (coupled is bool):
			faults.append("%s: god_coupled must be a bool" % key)
		elif bool(coupled) and category != MANAGER:
			faults.append("%s: god_coupled is only valid on manager" % key)
	return faults


static func resolve(table: Dictionary, id: String) -> Dictionary:
	if table.has(id):
		var exact: Variant = table[id]
		return exact if exact is Dictionary else {}
	var best := ""
	for raw_key in table:
		var key := str(raw_key)
		if id.begins_with(key) and key.length() > best.length():
			best = key
	if best == "":
		return {}
	var found: Variant = table[best]
	return found if found is Dictionary else {}
