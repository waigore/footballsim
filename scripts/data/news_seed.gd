class_name NewsSeed
extends RefCounted


static func of(save_seed: int, season_index: int, dedupe_key: String) -> int:
	var text := "%d|%d|%s" % [save_seed, season_index, dedupe_key]
	var h := 2166136261
	for byte in text.to_utf8_buffer():
		h = ((h ^ int(byte)) * 16777619) & 0xffffffff
	return h & 0x7fffffff
