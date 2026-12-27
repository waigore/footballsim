class_name CustomClubSquadRows
extends RefCounted

static var _names: Array = []


static func rows(draft: CustomClubDraft) -> Array:
	return CustomClubSquadTable.rows(draft)


static func nationalities() -> Array:
	if not _names.is_empty():
		return _names
	for row in MarketNationalities.rows():
		var name := str((row as Dictionary).get("name", ""))
		if MarketNationalities.known(name):
			_names.append(name)
	return _names
