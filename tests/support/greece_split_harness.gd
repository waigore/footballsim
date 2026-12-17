class_name GreeceSplitHarness
extends RefCounted


static func bind_save(save: LeagueSave) -> void:
	LeagueSave.current = save


static func invalidate() -> void:
	PLRepository.shared().invalidate()
