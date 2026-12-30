extends GdToolsTest


func test_the_same_inputs_always_give_the_same_seed() -> void:
	var first := NewsSeed.of(7452, 0, "market|1|signed")
	assert_eq(first, NewsSeed.of(7452, 0, "market|1|signed"),
		"the same key did not reproduce its seed")
	assert_eq(first, 1670588676, "the pinned seed value drifted from the FNV-1a formula")
	assert_between(first, 0, 0x7fffffff, "the seed left the 31-bit range")


func test_season_save_seed_and_key_each_change_the_seed() -> void:
	var base := NewsSeed.of(7452, 0, "market|1|signed")
	assert_ne(NewsSeed.of(7453, 0, "market|1|signed"), base, "the save seed was ignored")
	assert_ne(NewsSeed.of(7452, 1, "market|1|signed"), base, "the season index was ignored")
	assert_ne(NewsSeed.of(7452, 0, "market|1|forced"), base, "the dedupe key was ignored")


func test_every_seed_stays_inside_31_bits_and_has_no_order_dependence() -> void:
	var forward: Array = []
	var keys := ["a", "b", "c", "d", "e"]
	for key in keys:
		forward.append(NewsSeed.of(99, 2, str(key)))
	var backward: Array = []
	for i in range(keys.size() - 1, -1, -1):
		backward.append(NewsSeed.of(99, 2, str(keys[i])))
	backward.reverse()
	assert_eq(forward, backward, "insert order changed the seeds")
	for value in forward:
		assert_between(int(value), 0, 0x7fffffff, "a seed left the 31-bit range")
